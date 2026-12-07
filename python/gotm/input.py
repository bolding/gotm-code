"""Forcing and observation input read by Python (the Python road).

These readers reproduce the Fortran input manager (``src/input/input.F90``)
operation by operation, so that results are bit-identical:

* time series files: lines ``yyyy-mm-dd hh:mm:ss v1 v2 ...``; values are scaled
  and offset when read, then interpolated linearly in time and clipped to the two
  bracketing values;
* profile files: blocks with a header ``yyyy-mm-dd hh:mm:ss N up_down`` followed by
  ``N`` lines ``depth v1 v2 ...``; each profile is interpolated onto the model grid
  when it is read (``gridinterpol``), then the profiles are interpolated linearly in
  time. A file with a single profile is used throughout the simulation.

Lines are truncated to 128 characters and lines starting with ``#`` or ``!`` are
skipped, as in Fortran.
"""

import re
from pathlib import Path
from typing import Dict, List, Mapping, Optional, Sequence

import numpy as np

LINE_LENGTH = 128  # Fortran reads lines with format (A128)
_SEP = re.compile(r"[\s,]+")


class InputError(RuntimeError):
    """An input file or source that cannot be read, or a value outside its limits."""


def julian_day(yyyy: int, mm: int, dd: int) -> int:
    """GOTM's julian day (``time.F90:julian_day``), including its single precision
    arithmetic, so that the result is identical."""
    igreg = 15 + 31 * (10 + 12 * 1582)
    jy = yyyy
    if jy < 0:
        jy += 1
    if mm > 2:
        jm = mm + 1
    else:
        jy -= 1
        jm = mm + 13
    f32 = np.float32
    julian = int(np.floor(f32(365.25) * f32(jy))) + int(np.floor(f32(30.6001) * f32(jm))) + dd + 1720995
    if dd + 31 * (mm + 12 * yyyy) >= igreg:
        ja = int(f32(0.01) * f32(jy))
        julian = julian + 2 - ja + int(f32(0.25) * f32(ja))
    return julian


def time_diff(jul1: int, secs1: int, jul2: int, secs2: int) -> float:
    """``time.F90:time_diff``: (jul1, secs1) - (jul2, secs2) in seconds."""
    return 86400.0 * (jul1 - jul2) + 1.0 * (secs1 - secs2)


def _data_lines(path: Path):
    """Yield (line number, text) of the data lines, as the Fortran readers see them."""
    with open(path, errors="replace") as f:
        for i, raw in enumerate(f, start=1):
            line = raw.rstrip("\n")[:LINE_LENGTH]
            if not line.strip() or line[0] in "#!":
                continue
            yield i, line


def _parse_time(line: str):
    # Fortran format (i4,a1,i2,a1,i2,1x,i2,a1,i2,a1,i2)
    try:
        return (int(line[0:4]), int(line[5:7]), int(line[8:10]), int(line[11:13]), int(line[14:16]), int(line[17:19]))
    except ValueError:
        raise ValueError(f"cannot read a date and time from {line[:19]!r}")


def _numbers(text: str, n: int, what: str):
    parts = [p for p in _SEP.split(text.strip()) if p]
    if len(parts) < n:
        raise ValueError(f"expected {n} {what}, found {len(parts)}")
    return [float(p.replace("d", "e").replace("D", "e")) for p in parts[:n]]


class InputVariable:
    """One GOTM input that Python provides: where to read it and where to put it.

    ``target`` is the array that receives the value: a length-1 view of the scalar
    input's ``value``, or a view of the profile input's ``data(0:nlev)``.
    """

    def __init__(self, name, path, index, target, scale_factor=1.0, add_offset=0.0,
                 minimum=-np.inf, maximum=np.inf):
        self.name = name
        self.path = Path(path)
        self.index = int(index)
        self.target = target
        self.scale_factor = float(scale_factor)
        self.add_offset = float(add_offset)
        self.minimum = float(minimum)
        self.maximum = float(maximum)

    def __repr__(self):
        return f"<InputVariable {self.name}: {self.path} column {self.index}>"


class _File:
    def __init__(self, path: Path):
        self.path = path
        self.variables: List[InputVariable] = []
        self.jul1 = self.secs1 = self.jul2 = self.secs2 = 0
        self._lines = None
        self.line = 0

    @property
    def ncols(self):
        return max(v.index for v in self.variables)

    def _next_line(self):
        if self._lines is None:
            if not self.path.is_file():
                raise InputError(f'Unable to open "{self.path}" for reading')
            self._lines = _data_lines(self.path)
        try:
            self.line, text = next(self._lines)
        except StopIteration:
            return None
        return text

    def _check(self, values, var, when):
        if np.any(values < var.minimum):
            raise InputError(f"{self.path}: {var.name} at {when} lies below prescribed minimum of {var.minimum}.")
        if np.any(values > var.maximum):
            raise InputError(f"{self.path}: {var.name} at {when} exceeds the prescribed maximum of {var.maximum}.")


class TimeSeriesFile(_File):
    """A GOTM time series file (``timeseries_file_update`` in input.F90)."""

    def update(self, jul: int, secs: int):
        """Read ahead as far as needed and set the variables' targets to the values
        interpolated linearly in time to (``jul``, ``secs``), kept within the values of the two records around it."""
        if not hasattr(self, "obs2"):
            self.obs1 = np.zeros(self.ncols)
            self.obs2 = np.zeros(self.ncols)
            self.alpha = np.zeros(self.ncols)
            self.n = 0
        if time_diff(self.jul2, self.secs2, jul, secs) < 0:
            while True:
                self.jul1, self.secs1 = self.jul2, self.secs2
                self.obs1 = self.obs2.copy()
                text = self._next_line()
                if text is None:
                    raise InputError(f"End of file reached while attempting to read new data from {self.path}. "
                                     "Does this file span the entire simulated period?")
                try:
                    yy, mm, dd, hh, mi, ss = _parse_time(text)
                    obs = np.array(_numbers(text[19:], self.ncols, "values"))
                except ValueError as e:
                    raise InputError(f"Error reading time series from {self.path} at line {self.line}: {e}")
                for v in self.variables:
                    i = v.index - 1
                    obs[i] = v.scale_factor * obs[i] + v.add_offset
                    self._check(obs[i], v, f"{yy:04d}-{mm:02d}-{dd:02d} {hh:02d}:{mi:02d}:{ss:02d}")
                self.obs2 = obs
                self.n += 1
                self.jul2 = julian_day(yy, mm, dd)
                self.secs2 = hh * 3600 + mi * 60 + ss
                if time_diff(self.jul2, self.secs2, jul, secs) > 0:
                    break
            if self.n == 1:
                raise InputError(f"Simulation starts before time of first observation in {self.path}.")
            dt = time_diff(self.jul2, self.secs2, self.jul1, self.secs1)
            self.alpha = (self.obs2 - self.obs1) / dt
        t = time_diff(jul, secs, self.jul1, self.secs1)
        for v in self.variables:
            i = v.index - 1
            o1, o2 = self.obs1[i], self.obs2[i]
            v.target[0] = min(max(o1, o2), max(min(o1, o2), o1 + t * self.alpha[i]))


def gridinterpol(obs_z: np.ndarray, obs_prof: np.ndarray, model_z: np.ndarray, out: np.ndarray):
    """``util/gridinterpol.F90``: interpolate profiles given at depths ``obs_z(1:N)`` onto
    the model levels ``model_z(1:nlev)``. Arrays use Fortran's 0-based slot 0 as unused,
    as the Fortran routine does: ``obs_z[1:]``, ``obs_prof[1:, :]``, ``out[1:, :]``.

    Vectorised, with the same arithmetic per element as the Fortran loops, so the
    result is identical. Like the Fortran code, it assumes increasing ``obs_z``."""
    n = obs_z.size - 1
    ztop, zbot = obs_z[n], obs_z[1]
    mz = model_z[1:]
    o = out[1:]
    o[mz >= ztop, :] = obs_prof[n, :]
    o[mz <= zbot, :] = obs_prof[1, :]
    inner = (mz < ztop) & (mz > zbot)
    if not inner.any():
        return
    zi = mz[inner]
    # first ii >= 1 with obs_z(ii) > z (the Fortran search loop)
    ii = np.searchsorted(obs_z[1 : n + 1], zi, side="right") + 1
    rat = (zi - obs_z[ii - 1]) / (obs_z[ii] - obs_z[ii - 1])
    o[inner, :] = (1 - rat)[:, None] * obs_prof[ii - 1, :] + rat[:, None] * obs_prof[ii, :]


class ProfileFile(_File):
    """A GOTM profile file (``profile_file_update`` in input.F90)."""

    one_profile = False

    def _read_profile(self, model_z):
        text = self._next_line()
        if text is None:
            return None
        try:
            yy, mm, dd, hh, mi, ss = _parse_time(text)
            n, up_down = (int(x) for x in _numbers(text[19:], 2, "header values (N, up_down)"))
        except ValueError as e:
            raise InputError(f"Error reading profiles from {self.path} at line {self.line}: {e}")
        depth = np.zeros(n + 1)
        profs = np.zeros((n + 1, self.ncols))
        order = range(1, n + 1) if up_down == 1 else range(n, 0, -1)
        for i in order:
            text = self._next_line()
            if text is None:
                raise InputError(f"Error reading profiles from {self.path} at line {self.line}: premature end of file")
            try:
                values = _numbers(text, self.ncols + 1, "values")
            except ValueError as e:
                raise InputError(f"Error reading profiles from {self.path} at line {self.line}: {e}")
            depth[i] = values[0]
            profs[i, :] = values[1:]
        out = np.zeros((model_z.size, self.ncols))
        gridinterpol(depth, profs, model_z, out)
        return (yy, mm, dd, hh, mi, ss), out

    def update(self, jul: int, secs: int, z: np.ndarray):
        """Read ahead as far as needed and set the variables' targets to the profiles,
        interpolated to the model grid ``z`` and linearly in time to (``jul``, ``secs``).
        A file with a single profile gives that profile at all times."""
        if not hasattr(self, "prof2"):
            shape = (z.size, self.ncols)
            self.prof1 = np.zeros(shape)
            self.prof2 = np.zeros(shape)
            self.alpha = np.zeros(shape)
            self.nprofiles = 0
        if self.one_profile:
            return
        if time_diff(self.jul2, self.secs2, jul, secs) < 0:
            while True:
                self.jul1, self.secs1 = self.jul2, self.secs2
                self.prof1 = self.prof2.copy()
                result = self._read_profile(z)
                if result is None:
                    if self.nprofiles == 1:
                        self.one_profile = True
                        for v in self.variables:
                            v.target[:] = self.prof1[:, v.index - 1]
                        return
                    raise InputError(f"End of file reached while attempting to read new data from {self.path}. "
                                     "Does this file span the entire simulated period?")
                (yy, mm, dd, hh, mi, ss), prof = result
                for v in self.variables:
                    i = v.index - 1
                    prof[:, i] = v.scale_factor * prof[:, i] + v.add_offset
                    self._check(prof[:, i], v, f"{yy:04d}-{mm:02d}-{dd:02d} {hh:02d}:{mi:02d}:{ss:02d}")
                self.prof2 = prof
                self.nprofiles += 1
                self.jul2 = julian_day(yy, mm, dd)
                self.secs2 = hh * 3600 + mi * 60 + ss
                if time_diff(self.jul2, self.secs2, jul, secs) > 0:
                    break
            if self.nprofiles == 1:
                raise InputError(f"Simulation starts before time of first observation in {self.path}.")
            dt = time_diff(self.jul2, self.secs2, self.jul1, self.secs1)
            self.alpha = (self.prof2 - self.prof1) / dt
        t = time_diff(jul, secs, self.jul1, self.secs1)
        for v in self.variables:
            i = v.index - 1
            v.target[:] = self.prof1[:, i] + t * self.alpha[:, i]


class InputSource:
    """Inputs provided from memory instead of a file.

    In the configuration, an input names the source as its file (``method: file``,
    ``file: <source name>``); the source is passed to :class:`~gotm.Simulation` (or
    :class:`~gotm.Columns`) as ``input_sources={name: source}``. Subclasses implement
    :meth:`values`; scale factor, offset and limits of the input settings apply as for
    files.
    """

    def __init__(self):
        self.variables: List[InputVariable] = []

    def add(self, var: InputVariable):
        """Provide the input ``var`` from this source."""
        self.variables.append(var)

    def values(self, jul: int, secs: int, names: Sequence[str], z: Optional[np.ndarray]) -> Mapping[str, object]:
        """The values at the given time for the inputs ``names`` (GOTM's input names,
        e.g. ``surface/u10``): a scalar per scalar input, an array on ``z`` per profile."""
        raise NotImplementedError

    def update(self, jul: int, secs: int, z: Optional[np.ndarray] = None):
        """Set the variables' targets from :meth:`values`, with scale factor, offset and limits
        applied."""
        values = self.values(jul, secs, [v.name for v in self.variables], z)
        for v in self.variables:
            x = v.scale_factor * np.asarray(values[v.name], dtype=float) + v.add_offset
            if np.any(x < v.minimum) or np.any(x > v.maximum):
                raise InputError(f"{type(self).__name__}: {v.name} = {x} outside [{v.minimum}, {v.maximum}]")
            v.target[...] = x


class InputManager:
    """All inputs that Python reads; :meth:`update` is called whenever GOTM updates its
    inputs (``do_input``), including during initialisation.

    ``sources`` maps names used as file paths in the configuration to
    :class:`InputSource` objects that provide those inputs from memory."""

    def __init__(self, sources: Optional[Mapping[str, InputSource]] = None):
        self.timeseries: List[TimeSeriesFile] = []
        self.profiles: List[ProfileFile] = []
        self.sources: Mapping[str, InputSource] = dict(sources or {})
        self._used_sources: List[InputSource] = []

    def _add_to_source(self, var: InputVariable) -> bool:
        source = self.sources.get(str(var.path))
        if source is None:
            return False
        source.add(var)
        if all(s is not source for s in self._used_sources):
            self._used_sources.append(source)
        return True

    @staticmethod
    def _add(files, cls, var):
        # As in input.F90: variables share a file reader only while it has not started
        # reading; a variable registered later gets its own reader for the same file.
        for f in files:
            if f.path == var.path and f._lines is None:
                f.variables.append(var)
                return
        f = cls(var.path)
        f.variables.append(var)
        files.append(f)

    def add_scalar(self, var: InputVariable):
        """Register a scalar input: read from its time series file, or from a source."""
        if not self._add_to_source(var):
            self._add(self.timeseries, TimeSeriesFile, var)

    def add_profile(self, var: InputVariable):
        """Register a profile input: read from its profile file, or from a source."""
        if not self._add_to_source(var):
            self._add(self.profiles, ProfileFile, var)

    @property
    def variables(self) -> List[InputVariable]:
        """All registered inputs, files and sources."""
        return [v for f in (*self.timeseries, *self.profiles, *self._used_sources) for v in f.variables]

    def update(self, jul: int, secs: int, z: Optional[np.ndarray] = None):
        """Update all inputs to the time (``jul``, ``secs``), in the order of ``do_input``:
        profile files (interpolated to the grid ``z``), time series files, then sources."""
        # Same order as do_input: profile files first, then time series files
        if self.profiles and z is None:
            raise InputError("profile inputs need the model grid (z)")
        for f in self.profiles:
            assert z is not None
            f.update(jul, secs, z)
        for f in self.timeseries:
            f.update(jul, secs)
        for s in self._used_sources:
            s.update(jul, secs, z)
