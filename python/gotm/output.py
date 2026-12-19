"""Output written by Python (the Python road).

:class:`NetCDFOutput` writes NetCDF files with the same layout as GOTM's Fortran
output manager (flexout): dimensions ``time, z, zi, lat, lon``, variables stored as
single precision, ``time`` in seconds since the reference time, and the same rules
for when a record is written:

* ``time_unit: dt``: every ``time_step`` model time steps, counted from the first
  save (the initial state);
* ``second``, ``hour``, ``day``, ``month``, ``year``: at ``time_start + k * time_step``
  units (``time_start`` defaults to the start of the simulation).

``time_method`` is ``point`` (instantaneous), ``mean`` or ``integrated``.
Variables are selected as in ``gotm.yaml``: by name, or a whole category with
``category/*`` (``/*`` or ``*`` for everything), up to an output level.

:class:`OutputManager` builds the files from the ``output`` section of a
configuration. :class:`Recorder` keeps selected variables in memory instead
(``recorder.to_xarray()``), e.g. for notebooks and calibration.
"""

import datetime
import math
from pathlib import Path
from typing import Dict, Iterable, List, Mapping, Optional, Sequence

import numpy as np

from .component import Component
from .input import julian_day


def _julian_seconds(t: datetime.datetime):
    return julian_day(t.year, t.month, t.day), t.hour * 3600 + t.minute * 60 + t.second

#: flexout output levels (field_manager.F90)
OUTPUT_LEVEL = {"none": 0, "required": 2, "default": 8, "debug": 32}
UNITS = ("second", "hour", "day", "month", "year", "dt")


def _parse_time(s) -> Optional[datetime.datetime]:
    if s in (None, ""):
        return None
    if isinstance(s, datetime.datetime):
        return s
    return datetime.datetime.strptime(str(s), "%Y-%m-%d %H:%M:%S")


def select_fields(fields: Mapping[str, "object"], sources: Sequence[Mapping], default_level: int = 8) -> List:
    """Fields selected by ``variables`` entries of an output file (``source`` with
    optional ``name``, ``output_level``, ``prefix``, ``postfix``). Returns a list of
    (output name, field). Explicit names take priority over wildcards."""
    chosen: Dict[str, object] = {}
    used = set()
    for spec in sources:
        src = str(spec["source"])
        if not src.endswith("*"):
            if src not in fields:
                raise KeyError(f"output variable {src!r} does not exist")
            name = str(spec.get("name", src))
            chosen[name] = fields[src]
            used.add(src)
    for spec in sources:
        src = str(spec["source"])
        if not src.endswith("*"):
            continue
        category = src[:-1].strip("/")
        raw = spec.get("output_level", default_level)
        level: int = OUTPUT_LEVEL[raw] if isinstance(raw, str) else int(raw)
        prefix, postfix = str(spec.get("prefix", "")), str(spec.get("postfix", ""))
        for fname, f in fields.items():
            if fname in used or fname in ("lon", "lat"):
                continue
            path = getattr(f, "category", "").strip("/")
            if category and not (path == category or path.startswith(category + "/")):
                continue
            if getattr(f, "output_level", 8) > level:
                continue
            chosen.setdefault(prefix + fname + postfix, f)
    return list(chosen.items())


class _Schedule:
    """When to write a record (flexout's set_next_output / output_manager_save)."""

    def __init__(self, time_unit="day", time_step=1, time_start=None, time_stop=None):
        if time_unit not in UNITS:
            raise ValueError(f"time_unit must be one of {UNITS}")
        self.unit = time_unit
        self.step = int(time_step)
        self.start = _parse_time(time_start)
        self.stop = _parse_time(time_stop)
        self.first_index = None
        self.next = None

    def _advance(self, t: datetime.datetime) -> datetime.datetime:
        s = self.step
        if self.unit == "second":
            return t + datetime.timedelta(seconds=s)
        if self.unit == "hour":
            return t + datetime.timedelta(hours=s)
        if self.unit == "day":
            return t + datetime.timedelta(days=s)
        months = t.month - 1 + (s if self.unit == "month" else 12 * s)
        # A day that the target month does not have rolls over into the next month
        # (31 January + 1 month = 3 March in a common year), as in the Fortran output
        # manager, whose julian_day accepts such dates
        first = t.replace(year=t.year + months // 12, month=months % 12 + 1, day=1)
        return first + datetime.timedelta(days=t.day - 1)

    def in_window(self, t):
        return (self.start is None or t >= self.start) and (self.stop is None or t <= self.stop)

    def required(self, t: datetime.datetime, n: int) -> bool:
        if self.unit == "dt":
            if self.first_index is None:
                self.first_index = n
            return (n - self.first_index) % self.step == 0
        if self.next is None:
            self.next = self.start or t
            while self.next < t:
                self.next = self._advance(self.next)
        if t >= self.next:
            self.next = self._advance(self.next)
            return True
        return False


class NetCDFOutput(Component):
    """A NetCDF output file written from Python, laid out like GOTM's Fortran output.

    Args:
        path: file name (``.nc`` is appended if missing)
        variables: list of ``{"source": ...}`` entries as in ``gotm.yaml``
            (default: everything at the default output level)
        time_unit, time_step, time_method, time_start, time_stop, time_reference:
            as in ``gotm.yaml``
    """

    def __init__(self, path, variables: Optional[Sequence[Mapping]] = None, time_unit="day", time_step=1,
                 time_method="point", time_start=None, time_stop=None, time_reference=None, title="GOTM",
                 levels: Optional[Mapping[str, Mapping[str, int]]] = None):
        self.path = Path(path if str(path).endswith(".nc") else f"{path}.nc")
        self.name = f"output:{self.path.name}"
        self.variables_spec = list(variables or [{"source": "/*"}])
        if time_method not in ("point", "mean", "integrated"):
            raise ValueError("time_method must be point, mean or integrated")
        self.time_method = time_method
        self.schedule = _Schedule(time_unit, time_step, time_start, time_stop)
        self.time_reference = _parse_time(time_reference)
        self.title = title
        #: level selection per dimension, as flexout's k_start/k_stop/k_stride (z) and
        #: k1_start/k1_stop/k1_stride (zi): {"z": {"start": 300}, ...}, 1-based, inclusive
        self.levels = dict(levels or {})
        self.nc = None

    # -- hooks ---------------------------------------------------------
    def start(self, sim):
        """Create the file and its variables, and save the initial state if it falls in the
        output window."""
        import netCDF4

        self.sim = sim
        self.items = select_fields(sim.fields, self.variables_spec)
        ref = self.time_reference or self.schedule.start or sim.time
        self.reference = ref
        nc = self.nc = netCDF4.Dataset(self.path, "w")
        nc.title = self.title
        nc.createDimension("time", None)
        nc.createDimension("lon", 1)
        nc.createDimension("lat", 1)
        nlev = sim["temp"].size if "temp" in sim.fields else None
        dims = {}
        self.slices = {}
        for _, f in self.items:
            d = getattr(f, "dimension", None) or ("zi" if nlev and f.values.size == nlev + 1 else "z" if f.ndim else None)
            dims[f.name] = d
            if d and d not in self.slices:
                sel = self.levels.get(d, {})
                n = f.values.size
                start, stop, stride = int(sel.get("start", 1)), int(sel.get("stop", n)), int(sel.get("stride", 1))
                self.slices[d] = slice(max(start, 1) - 1, stop, stride)
                nc.createDimension(d, len(range(n)[self.slices[d]]))
        t = nc.createVariable("time", "f8", ("time",))
        t.long_name = "time"
        t.units = f"seconds since {ref:%Y-%m-%d %H:%M:%S}"
        t.calendar = "standard"
        for c in ("lon", "lat"):
            if c in sim.fields:
                f = sim.fields[c]
                v = nc.createVariable(c, "f4", (c,))
                v.units, v.long_name = f.units, f.long_name
                v.axis = "X" if c == "lon" else "Y"
                v[:] = f.values[0]
        self.vars = []
        for oname, f in self.items:
            d = dims[f.name]
            shape = ("time", d, "lat", "lon") if d else ("time", "lat", "lon")
            v = nc.createVariable(oname, "f4", shape)
            v.setncattr("units", f.units)
            v.setncattr("long_name", f.long_name)
            if getattr(f, "standard_name", ""):
                v.setncattr("standard_name", f.standard_name)
            v.setncattr("path", getattr(f, "category", ""))
            self.vars.append((v, f))
        self.acc = [np.zeros(f.values.shape) for _, f in self.vars]
        self.count = 0
        self.record = 0
        # Records are buffered and written in blocks: writing record by record costs
        # far more time in netCDF4 than the model itself.
        self.buffer_time = np.empty(self.buffer_size)
        self.var_slices = [self.slices[dims[f.name]] if dims[f.name] else slice(None) for _, f in self.vars]
        self.buffers = [np.empty((self.buffer_size, len(range(f.values.size)[sl])), dtype=np.float32)
                        for (_, f), sl in zip(self.vars, self.var_slices)]
        jul, secs = _julian_seconds(ref)
        self.ref_julian, self.ref_seconds = jul, secs
        self.nbuffered = 0
        self._save(sim, initial=True)

    #: number of records kept in memory before they are written
    buffer_size = 256

    def after_output(self, sim):
        """Accumulate (for mean or integrated output) and save a record when one is due."""
        self._save(sim)

    def _flush(self):
        n = self.nbuffered
        if n == 0 or self.nc is None:
            return
        r0 = self.record  # records already in the file
        self.nc["time"][r0 : r0 + n] = self.buffer_time[:n]
        for (v, _), buf in zip(self.vars, self.buffers):
            if v.ndim == 4:
                v[r0 : r0 + n, :, 0, 0] = buf[:n, :]
            else:
                v[r0 : r0 + n, 0, 0] = buf[:n, 0]
        self.record += n
        self.nbuffered = 0

    def finish(self, sim):
        """Write the buffered records and close the file."""
        if self.nc is not None:
            self._flush()
            self.nc.close()
            self.nc = None

    # -- writing -------------------------------------------------------
    def _save(self, sim, initial=False):
        t = sim.time
        if not self.schedule.in_window(t):
            return
        n = sim.n if not initial else sim.first_step - 1
        if self.time_method != "point":
            for a, (_, f) in zip(self.acc, self.vars):
                a += f.values
            self.count += 1
        if not self.schedule.required(t, n):
            return
        k = self.nbuffered
        # as flexout: (julianday - ref)*86400 + secondsofday - ref_seconds + microseconds*1e-6,
        # with GOTM's int(fsecondsofday) and int(mod(fsecondsofday, 1)*1e6)
        jul, _, fsecs = sim.julian_time
        secs = int(fsecs)
        micro = int(math.fmod(fsecs, 1.0) * 1000000)
        self.buffer_time[k] = (jul - self.ref_julian) * 86400.0 + secs - self.ref_seconds + micro * 1.0e-6
        for i, (_, f) in enumerate(self.vars):
            if self.time_method == "point":
                data = f.values
            elif self.time_method == "mean":
                data = self.acc[i] / max(self.count, 1)
            else:
                data = self.acc[i] * sim.dt
            self.buffers[i][k, :] = data[self.var_slices[i]]
        self.nbuffered += 1
        if self.nbuffered == self.buffer_size:
            self._flush()
        for a in self.acc:
            a[:] = 0
        self.count = 0


class OutputManager:
    """The output files of the ``output`` section of a GOTM configuration, as Python
    components."""

    @staticmethod
    def from_config(output: Mapping, output_id: str = "", title: str = "GOTM") -> List[NetCDFOutput]:
        """One :class:`NetCDFOutput` per file in the ``output`` section; ``output_id`` is
        appended to each file name."""
        files = []
        for path, s in (output or {}).items():
            s = s or {}
            files.append(
                NetCDFOutput(
                    f"{path}{output_id}",
                    variables=s.get("variables"),
                    time_unit=s.get("time_unit", "day"),
                    time_step=s.get("time_step", 1),
                    time_method=s.get("time_method", "point"),
                    time_start=s.get("time_start"),
                    time_stop=s.get("time_stop"),
                    time_reference=s.get("time_reference"),
                    title=title,
                    levels={
                        dim: {k: s[f"{it}_{k}"] for k in ("start", "stop", "stride") if f"{it}_{k}" in s}
                        for dim, it in (("z", "k"), ("zi", "k1"))
                    },
                )
            )
        return files


class Recorder(Component):
    """Keep selected variables in memory, at every ``interval``-th time step.

    ``recorder.to_xarray()`` returns an :class:`xarray.Dataset`.
    """

    def __init__(self, variables: Iterable[str], interval: int = 1, name: str = "recorder"):
        self.names = list(variables)
        self.interval = int(interval)
        self.name = name
        self.times: List[datetime.datetime] = []
        self.data: Dict[str, list] = {v: [] for v in self.names}

    def start(self, sim):
        """Keep the initial state."""
        self._store(sim)

    def after_output(self, sim):
        """Keep the state at every ``interval``-th time step."""
        if (sim.n - sim.first_step + 1) % self.interval == 0:
            self._store(sim)

    def _store(self, sim):
        self.times.append(sim.time)
        for v in self.names:
            self.data[v].append(np.array(sim[v], copy=True))
        self.sim_fields = {v: sim.fields[v] for v in self.names}

    def to_xarray(self):
        """The recorded variables as an :class:`xarray.Dataset` with a time coordinate; profiles
        have the dimension ``<name>_level``."""
        import xarray as xr

        ds = xr.Dataset(coords={"time": np.array(self.times, dtype="datetime64[ns]")})
        for v in self.names:
            f = self.sim_fields[v]
            arr = np.array(self.data[v])
            dims = ("time",) if f.ndim == 0 else ("time", f"{v}_level")
            ds[v] = (dims, arr[:, 0] if f.ndim == 0 else arr)
            ds[v].attrs.update(units=f.units, long_name=f.long_name)
        return ds
