"""Several GOTM water columns in one process.

Each column has its own configuration (a ``gotm.yaml`` file or a
:class:`~gotm.Config`): position, depth, initial profiles, forcing. The columns
step together: at each time step, every column takes the step in turn, so that
something between the steps (later: exchanges between columns, an atmosphere)
sees all columns at the same time::

    import gotm

    configs = []
    for lat, lon, depth in points:
        cfg = gotm.Config.load("gotm.yaml")
        cfg["location/latitude"] = lat
        cfg["location/longitude"] = lon
        cfg["location/depth"] = depth
        configs.append(cfg)
    cols = gotm.Columns(configs)
    cols.run()

All columns as arrays in MBW's layout (level, 1, column), e.g. for a host, for
output or for vectorised work across columns::

    temp = cols.gather("temp")        # (nlev+1, 1, ncols), a copy
    temp[1:, 0, :] += 0.1
    cols.scatter("temp", temp)        # back into the columns

How it works: each column is set up by GOTM's own initialisation, after which
the modules' state (arrays, input objects, scalars) is set up in the column's
own memory (``column_begin``/``column_capture`` in ``gotm.F90``); selecting a
column points the modules at its state, without copying. Results are bit-identical with a single
simulation of the same configuration.

Requirements and limitations:

- the Python road (Python reads the inputs and writes the output);
- configuration that is not part of a column's state is shared: the time
  settings, the number of layers, the methods and parameters of the model must
  be the same in all columns (checked); a column may differ in its location,
  its input settings (files, constants) and its initial profiles;
- not supported yet: FABM, CVMix, seagrass, SPM, restart files.
"""

import logging
import os
from pathlib import Path
from typing import Callable, Iterable, List, Mapping, Optional, Sequence, Union

import numpy as np

from . import _gotm
from . import simulation as _simulation
from .component import Component, HookTable
from .config import Config
from .input import InputManager, InputSource, InputVariable
from .output import OutputManager
from .simulation import Field, _julian_to_datetime

#: Settings that may differ between columns (prefixes of setting paths). Input
#: settings (sections with ``method``/``file``/``constant_value``) may differ too.
PER_COLUMN_SETTINGS = ("location/", "title", "surface/ice/H", "surface/ice/ocean_ice_flux")

_INPUT_KEYS = {"method", "file", "column", "constant_value", "scale_factor", "offset", "type"}


def _flatten(d, prefix=""):
    out = {}
    if isinstance(d, Mapping):
        for k, v in d.items():
            out.update(_flatten(v, f"{prefix}{k}/"))
    else:
        out[prefix.rstrip("/")] = d
    return out


def _is_input_setting(path: str, data: Mapping) -> bool:
    """True if `path` is a key of an input setting (a section with method and file/constant_value)."""
    *parent, key = path.split("/")
    if key not in _INPUT_KEYS:
        return False
    node = data
    for p in parent:
        if not isinstance(node, Mapping) or p not in node:
            return False
        node = node[p]
    return isinstance(node, Mapping) and "method" in node and ("file" in node or "constant_value" in node)


def check_shared_settings(configs: Sequence[Config]) -> None:
    """Raise ValueError if the configurations differ in a setting that columns share."""
    ref = _flatten(configs[0].data)
    for i, cfg in enumerate(configs[1:], start=1):
        flat = _flatten(cfg.data)
        for key in sorted(set(ref) | set(flat)):
            if ref.get(key) == flat.get(key):
                continue
            if key.startswith(PER_COLUMN_SETTINGS) or key in PER_COLUMN_SETTINGS:
                continue
            if _is_input_setting(key, configs[0].data) or _is_input_setting(key, cfg.data):
                continue
            raise ValueError(
                f"Column {i} differs from column 0 in '{key}' ({flat.get(key)!r} vs {ref.get(key)!r}):"
                " this setting is shared by all columns (it is not part of a column's state)"
            )


class Column:
    """One column of :class:`Columns`. Components get this object as ``sim``: it has
    the interface of :class:`~gotm.Simulation` that components use (fields, time, step)."""

    def __init__(self, parent: "Columns", index: int, config: Config):
        self._parent = parent
        #: position of the column in :attr:`Columns.columns`
        self.index = index
        #: the configuration of this column
        self.config = config
        self.inputs = InputManager()
        self._known_inputs = set()
        self._ninputs = 0
        self.fields: Mapping[str, Field] = {}
        self._components: List[Component] = []
        self.hooks: Optional[HookTable] = None
        self.log = parent.log

    # The interface of Simulation used by components ----------------------
    def __getitem__(self, name: str) -> np.ndarray:
        return self.fields[name].values

    def fluxes_for_sst(self, sst: float) -> dict:
        """As :meth:`gotm.Simulation.fluxes_for_sst`, for this column (in its hooks)."""
        return _gotm.fluxes_for_sst(sst)

    def __contains__(self, name: str) -> bool:
        return name in self.fields

    @property
    def n(self) -> int:
        """The time step in progress during the hooks, the last completed step otherwise
        (shared by all columns)."""
        return self._parent.n

    @property
    def first_step(self) -> int:
        """Number of the first time step of the simulation."""
        return self._parent.first_step

    @property
    def last_step(self) -> int:
        """Number of the last time step of the simulation."""
        return self._parent.last_step

    @property
    def nsteps(self) -> int:
        """Total number of time steps of the simulation."""
        return self._parent.nsteps

    @property
    def dt(self) -> float:
        """Model time step (s)."""
        return self._parent.dt

    @property
    def time(self):
        """Current model time (shared by all columns)."""
        return self._parent.time

    @property
    def julian_time(self):
        """Current model time as GOTM holds it: (julianday, secondsofday, fsecondsofday)."""
        return self._parent.julian_time

    def __repr__(self):
        loc = self.config.get("location", {}) or {}
        return f"Column({self.index}, lat={loc.get('latitude')}, lon={loc.get('longitude')}, depth={loc.get('depth')})"

    # Inputs (the callback of do_input, while this column is current) -----
    def _update_inputs(self, jul: int, secs: int, z):
        n = _gotm.input_count()
        if n != self._ninputs:
            self._ninputs = n
            self._sync_inputs()
        self.inputs.update(jul, secs, z)

    def _sync_inputs(self):
        for spec in _gotm.inputs():
            if spec["method"] != 2:  # only inputs read from file
                continue
            key = spec["target"].__array_interface__["data"][0]
            if key in self._known_inputs:
                continue
            self._known_inputs.add(key)
            var = InputVariable(spec["name"], spec["path"], spec["index"], spec["target"],
                                spec["scale_factor"], spec["add_offset"], spec["minimum"], spec["maximum"])
            if spec["kind"] == "scalar":
                self.inputs.add_scalar(var)
            else:
                self.inputs.add_profile(var)


class Columns:
    """Several GOTM water columns in one process, stepping together.

    Args:
        configs: one configuration per column (paths of gotm.yaml files or
            :class:`~gotm.Config` objects)
        components: a function ``components(column) -> list of components`` called
            for every column (components keep per-column state, so each column needs
            its own instances)
        output: write each column's output as configured (file names get the
            column's ``output_id``); False: no output files
        output_ids: per column, appended to the output file names (default
            ``_0000``, ``_0001``, ...)
        workdir: working directory (relative paths in the configurations are
            resolved against it)
        input_sources: a function ``input_sources(column) -> {name: InputSource}``:
            inputs provided from memory (see :class:`gotm.input.InputSource`)
    """

    def __init__(
        self,
        configs: Sequence[Union[str, os.PathLike, Config]],
        components: Optional[Callable[[Column], Iterable[Component]]] = None,
        output: bool = True,
        output_ids: Optional[Sequence[str]] = None,
        workdir: Optional[Union[str, os.PathLike]] = None,
        log: Optional[logging.Logger] = None,
        input_sources: Optional[Callable[[Column], Mapping[str, InputSource]]] = None,
    ):
        from . import turbulence as _turbulence

        if _simulation._active is not None or _turbulence._active is not None:
            raise RuntimeError("Another GOTM model is active in this process; finish() it first")
        if len(configs) == 0:
            raise ValueError("No columns")
        self.log = log or logging.getLogger("gotm")
        self._previous_cwd = None
        if workdir is not None:
            self._previous_cwd = os.getcwd()
            os.chdir(workdir)
        try:
            configs = [c if isinstance(c, Config) else Config.load(c) for c in configs]
            check_shared_settings(configs)
        except BaseException:
            if self._previous_cwd is not None:
                os.chdir(self._previous_cwd)
            raise
        if output_ids is None:
            output_ids = [f"_{i:04d}" for i in range(len(configs))]

        _simulation._active = self
        self._finished = False
        self.columns: List[Column] = []
        self._current: Optional[Column] = None
        _gotm.set_input_function(self._update_inputs)
        yaml_file = None
        try:
            for i, cfg in enumerate(configs):
                col = Column(self, i, cfg)
                if input_sources is not None:
                    col.inputs = InputManager(input_sources(col))
                self._current = col
                yaml_file = str(cfg.write(f"gotm_column_config_{i}.yaml"))
                _gotm.column_begin()
                _gotm.configure(yaml_file, output_id=output_ids[i], external_input=True, external_output=True)
                _gotm.initialize()
                _gotm._raise_callback_error()
                reason = _gotm.column_check()
                if reason:
                    raise RuntimeError(f"Column {i}: {reason}")
                col.fields = {f[0]: Field(*f, *m) for f, m in zip(_gotm.fields(), _gotm.field_meta())}
                rng = _gotm.time_range()
                if i == 0:
                    self.first_step, self.last_step = rng
                elif rng != (self.first_step, self.last_step):
                    raise RuntimeError(f"Column {i} has a different time range")
                _gotm.column_capture()
                Path(yaml_file).unlink(missing_ok=True)
                # as Simulation: the user's components first, then the output (output.yaml first)
                if components is not None:
                    col._components += list(components(col))
                if output:
                    col._components += OutputManager.from_config(
                        _simulation.output_settings(cfg), output_id=output_ids[i],
                        title=str(cfg.get("title", "GOTM simulation")))
                self.columns.append(col)
        except BaseException:
            if yaml_file is not None:
                Path(yaml_file).unlink(missing_ok=True)
            self._release()
            raise
        self._current = None
        self.dt = float(configs[0].get("time/dt", 3600.0))
        self.n = self.first_step - 1
        self._started = False

    def _update_inputs(self, jul, secs, z):
        assert self._current is not None
        self._current._update_inputs(jul, secs, z)

    def __len__(self):
        return len(self.columns)

    def __getitem__(self, i) -> Column:
        return self.columns[i]

    def __iter__(self):
        return iter(self.columns)

    @property
    def nsteps(self) -> int:
        """Total number of time steps of the simulation."""
        return self.last_step - self.first_step + 1

    @property
    def time(self):
        """Current model time."""
        jul, _, fsecs = _gotm.get_time()
        return _julian_to_datetime(jul, fsecs)

    @property
    def julian_time(self):
        """Current model time as GOTM holds it: (julianday, secondsofday, fsecondsofday)."""
        return _gotm.get_time()

    def _field_shape(self, name: str):
        field = self.columns[0].fields.get(name)
        if field is None:
            raise KeyError(f"No field {name!r}")
        return field, (1,) if field.ndim == 0 else (field.values.size,)

    def gather(self, name: str, out: Optional[np.ndarray] = None) -> np.ndarray:
        """The field ``name`` of all columns as one array in MBW's layout:
        (nlev+1, 1, ncols) for a profile (index 0 as in GOTM: the bottom interface,
        unused for layer centres), (1, ncols) for a scalar. Returns a copy (or fills
        ``out``)."""
        field, shape = self._field_shape(name)
        full = shape + (1, len(self.columns)) if field.ndim else (1, len(self.columns))
        if out is None:
            out = np.empty(full)
        elif out.shape != full:
            raise ValueError(f"out must have shape {full}, not {out.shape}")
        if field.ndim:
            for col in self.columns:
                out[:, 0, col.index] = col.fields[name].values
        else:
            for col in self.columns:
                out[0, col.index] = col.fields[name].values[0]
        return out

    def scatter(self, name: str, values) -> None:
        """Write ``values`` (shape as :meth:`gather` returns) into the field ``name``
        of all columns."""
        field, shape = self._field_shape(name)
        full = shape + (1, len(self.columns)) if field.ndim else (1, len(self.columns))
        values = np.asarray(values, dtype=float)
        if values.shape != full:
            raise ValueError(f"values must have shape {full}, not {values.shape}")
        if field.ndim:
            for col in self.columns:
                col.fields[name].values[:] = values[:, 0, col.index]
        else:
            for col in self.columns:
                col.fields[name].values[0] = values[0, col.index]

    def select(self, col: Column):
        """Make `col` the current column (the stage routines work on it)."""
        _gotm.column_select(col.index)
        self._current = col

    # ------------------------------------------------------------------
    def start(self):
        """Call the components' ``start`` hooks, column by column."""
        if self._started:
            return
        self._started = True
        for col in self.columns:
            col.hooks = HookTable(col._components)
            self.select(col)
            for f in col.hooks.start:
                f(col)
            _gotm.start()

    def advance(self) -> bool:
        """Take one time step in every column. Returns False once the run is complete."""
        if not self._started:
            self.start()
        if self.n >= self.last_step:
            return False
        n = self.n = self.n + 1
        for col in self.columns:
            self.select(col)
            h = col.hooks
            assert h is not None
            for f in h.before_step:
                f(col)
            _gotm.step_prepare(n)
            for f in h.after_prepare:
                f(col)
            _gotm.step_surface()
            for f in h.after_surface:
                f(col)
            _gotm.step_meanflow()
            for f in h.after_meanflow:
                f(col)
            _gotm.step_biogeochemistry(n)
            for f in h.after_biogeochemistry:
                f(col)
            _gotm.step_turbulence()
            for f in h.after_turbulence:
                f(col)
            _gotm.step_diagnostics()
            for f in h.after_diagnostics:
                f(col)
            _gotm.step_output(n)
            for f in h.after_output:
                f(col)
        return True

    def run(self, progress: bool = True):
        """Run to the end and finish."""
        self.start()
        report = max(self.nsteps // 10, 1)
        while self.advance():
            if progress and (self.n - self.first_step + 1) % report == 0:
                done = 100 * (self.n - self.first_step + 1) // self.nsteps
                self.log.info(f"{done:3d} % ({self.time:%Y-%m-%d %H:%M:%S})")
        self.finish()

    def finish(self):
        """Call the components' ``finish`` hooks, then release all columns."""
        if self._finished:
            return
        if self._started:
            for col in self.columns:
                self.select(col)
                for f in col.hooks.finish:
                    f(col)
        self._release()

    def _release(self):
        for col in self.columns:
            col.fields = {}
        _gotm.columns_free()
        _gotm.set_input_function(None)
        self._finished = True
        _simulation._active = None
        if self._previous_cwd is not None:
            os.chdir(self._previous_cwd)
            self._previous_cwd = None

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.finish()
