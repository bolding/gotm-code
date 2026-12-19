"""The GOTM simulation, driven from Python."""

import datetime
import logging
import os
from pathlib import Path
from typing import Iterable, Mapping, Optional, Union

import numpy as np

from . import _gotm
from .component import Component, HookTable
from .config import Config
from .input import InputManager, InputSource, InputVariable
from .output import OutputManager

# GOTM keeps its state in Fortran module variables: one simulation at a time per
# process. Simulations can follow each other (finish() returns GOTM to its initial
# state); use separate processes to run several at once (see gotm.Ensemble).
_active = None


class Field:
    """A variable registered by GOTM. :attr:`values` is a view of GOTM's memory."""

    __slots__ = ("name", "units", "long_name", "ndim", "values", "standard_name", "category", "dimension",
                 "output_level")

    def __init__(self, name, units, long_name, ndim, values, standard_name="", category="", dimension="",
                 output_level=8):
        self.name = name
        self.units = units
        self.long_name = long_name
        self.ndim = ndim
        self.values = values
        self.standard_name = standard_name
        #: category path, e.g. "/turbulence"
        self.category = category
        #: vertical dimension: "z" (layer centres), "zi" (interfaces) or "" (scalar)
        self.dimension = dimension
        #: flexout output level (8 = default, 32 = debug)
        self.output_level = output_level

    @property
    def value(self) -> float:
        """The value of a scalar field."""
        if self.ndim != 0:
            raise TypeError(f"{self.name} is a profile, not a scalar; use .values")
        return float(self.values[0])

    def __repr__(self):
        shape = "scalar" if self.ndim == 0 else f"{self.values.size} values"
        return f"<Field {self.name} [{self.units}] {self.long_name}, {shape}>"


def _julian_to_datetime(julianday: int, fsecondsofday: float) -> datetime.datetime:
    # GOTM's julian day: day 2440588 is 1970-01-01
    epoch = datetime.datetime(1970, 1, 1)
    return epoch + datetime.timedelta(days=julianday - 2440588, seconds=fsecondsofday)


def output_settings(config: Config) -> dict:
    """The output settings: output.yaml in the working directory if it is there (as in the
    Fortran output manager, it takes priority), else the section output of ``config``."""
    if Path("output.yaml").is_file():
        return Config.load("output.yaml").data
    return config.get("output", {}) or {}


class Simulation:
    """A GOTM water column, configured by a ``gotm.yaml`` file or a :class:`~gotm.Config`.

    The numerics run in Fortran, stage by stage, exactly as in the ``gotm``
    executable; results are bit-identical. Python components can run between the
    stages (see :mod:`gotm.component`).

    Relative paths in the configuration are resolved against the current working
    directory, as with the executable. Pass ``workdir`` to change to that directory
    for the lifetime of the simulation.

    Example::

        sim = gotm.Simulation("gotm.yaml")
        sim.run()

    or step by step::

        sim = gotm.Simulation("gotm.yaml")
        sim.start()
        while sim.advance():
            print(sim.time, sim["temp"][-1])
        sim.finish()
    """

    #: Name of the file a :class:`~gotm.Config` is written to before GOTM reads it
    #: (in the working directory, so relative paths in the configuration still work).
    config_file_name = "gotm_python_config.yaml"

    def __init__(
        self,
        yaml_file: Union[str, os.PathLike, Config] = "gotm.yaml",
        components: Iterable[Component] = (),
        output_id: str = "",
        ignore_unknown_config: bool = False,
        python_io: bool = False,
        workdir: Optional[Union[str, os.PathLike]] = None,
        config_file_name: Optional[str] = None,
        log: Optional[logging.Logger] = None,
        input_sources: Optional[Mapping[str, InputSource]] = None,
    ):
        global _active
        from . import turbulence as _turbulence

        if _turbulence._active is not None:
            raise RuntimeError("A gotm.turbulence.Turbulence model is active in this process; finish() it first")
        if _active is not None:
            raise RuntimeError(
                "Another GOTM simulation is active in this process: GOTM keeps its state in Fortran"
                " module variables, so only one can run at a time. Call finish() on it first, or"
                " use separate processes (gotm.Ensemble) to run simulations side by side."
            )
        self.log = log or logging.getLogger("gotm")
        self._components = list(components)
        self._previous_cwd = None
        self._written_config = None  # the configuration file written here, removed by finish()
        self._initialized = False
        if workdir is not None:
            self._previous_cwd = os.getcwd()
            os.chdir(workdir)
        try:
            if isinstance(yaml_file, Config):
                self.config = yaml_file
                self.yaml_file = str(yaml_file.write(config_file_name or self.config_file_name))
                self._written_config = self.yaml_file
            else:
                self.yaml_file = str(yaml_file)
                if not Path(self.yaml_file).exists():
                    raise FileNotFoundError(f"Configuration file {self.yaml_file} not found in {os.getcwd()}")
                #: the configuration (read-only: changing it after initialisation has no effect)
                self.config = Config.load(self.yaml_file)
            _active = self
            #: True on the Python road: Python reads the input files and writes the output
            self.python_io = python_io
            self.inputs = InputManager(input_sources)
            self._known_inputs = set()
            self._ninputs = 0
            _gotm.configure(self.yaml_file, output_id=output_id, ignore_unknown_config=ignore_unknown_config,
                            external_input=python_io, external_output=python_io)
            if python_io:
                _gotm.set_input_function(self._update_inputs)
            # Errors of Python callbacks are raised when initialize() returns, after GOTM's
            # own initialisation: from here on finalize() is needed to release GOTM's state
            self._initialized = True
            _gotm.initialize()
            self.fields: Mapping[str, Field] = {
                f[0]: Field(*f, *m) for f, m in zip(_gotm.fields(), _gotm.field_meta())
            }
            if python_io:
                self._components += self._output_components(output_id)
            self.first_step, self.last_step = _gotm.time_range()
        except BaseException:
            self._release()
            raise
        self.n = self.first_step - 1  # last completed time step (the step in progress during its hooks)
        self.hooks: Optional[HookTable] = None
        self._finished = False

    # ------------------------------------------------------------------
    def _update_inputs(self, jul: int, secs: int, z):
        """Called by GOTM (do_input) on the Python road: read and interpolate the inputs."""
        n = _gotm.input_count()
        if n != self._ninputs:  # inputs were registered since the last call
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

    def _output_components(self, output_id: str):
        return OutputManager.from_config(output_settings(self.config), output_id=output_id,
                                         title=str(self.config.get("title", "GOTM simulation")))

    def add_component(self, component: Component):
        """Add a component. Only possible before :meth:`start`."""
        if self.hooks is not None:
            raise RuntimeError("Components must be added before start()")
        self._components.append(component)

    def fluxes_for_sst(self, sst: float) -> dict:
        """The bulk surface fluxes for sea surface temperature ``sst`` (degC) and the
        current meteorological inputs, without changing the model state. Use it after
        the prepare stage (hook ``after_prepare``). Returns sensible, latent, longwave
        (W/m2, positive into the ocean), taux, tauy (Pa) and evaporation (m/s)."""
        return _gotm.fluxes_for_sst(sst)

    def __getitem__(self, name: str) -> np.ndarray:
        """The values of a registered variable, as a view of GOTM's memory (valid until
        :meth:`finish`)."""
        return self.fields[name].values

    def __contains__(self, name: str) -> bool:
        return name in self.fields

    @property
    def time(self) -> datetime.datetime:
        """Current model time."""
        jul, _, fsecs = _gotm.get_time()
        return _julian_to_datetime(jul, fsecs)

    @property
    def julian_time(self):
        """Current model time as GOTM holds it: (julianday, secondsofday, fsecondsofday)."""
        return _gotm.get_time()

    @property
    def dt(self) -> float:
        """Model time step (s)."""
        return float(self.config.get("time/dt", 3600.0))

    @property
    def nsteps(self) -> int:
        """Total number of time steps of the simulation."""
        return self.last_step - self.first_step + 1

    # ------------------------------------------------------------------
    def start(self):
        """Freeze the components, call their ``start`` hooks and save the initial state."""
        if self.hooks is not None:
            return
        self.hooks = HookTable(self._components)
        for f in self.hooks.start:
            f(self)
        _gotm.start()

    def advance(self) -> bool:
        """Take one time step. Returns False (and does nothing) once the simulation is complete."""
        if self.hooks is None:
            self.start()
        if self.n >= self.last_step:
            return False
        n = self.n = self.n + 1  # during its hooks, sim.n is the step in progress
        hooks = self.hooks
        assert hooks is not None
        for f in hooks.before_step:
            f(self)
        _gotm.step_prepare(n)
        for f in hooks.after_prepare:
            f(self)
        _gotm.step_surface()
        for f in hooks.after_surface:
            f(self)
        _gotm.step_meanflow()
        for f in hooks.after_meanflow:
            f(self)
        _gotm.step_biogeochemistry(n)
        for f in hooks.after_biogeochemistry:
            f(self)
        _gotm.step_turbulence()
        for f in hooks.after_turbulence:
            f(self)
        _gotm.step_diagnostics()
        for f in hooks.after_diagnostics:
            f(self)
        _gotm.step_output(n)
        for f in hooks.after_output:
            f(self)
        return True

    def run(self, progress: bool = True):
        """Run to the end and finish (also when a step or a hook raises)."""
        try:
            self.start()
            report = max(self.nsteps // 10, 1)
            while self.advance():
                if progress and (self.n - self.first_step + 1) % report == 0:
                    done = 100 * (self.n - self.first_step + 1) // self.nsteps
                    self.log.info(f"{done:3d} % ({self.time:%Y-%m-%d %H:%M:%S})")
        finally:
            self.finish()

    def finish(self):
        """Call the components' ``finish`` hooks, then close all files and release memory
        (also when a hook raises). Arrays taken from the simulation (``sim[name]``,
        ``Field.values``) are views of GOTM's memory: do not use them after this."""
        if self._finished:
            return
        try:
            if self.hooks is not None:
                for f in self.hooks.finish:
                    f(self)
        finally:
            self._release()

    def _release(self):
        global _active
        self.fields = {}
        if self._initialized:
            if self.python_io:
                _gotm.set_input_function(None)
            _gotm.finalize()
            self._initialized = False
        self._finished = True
        if _active is self:
            _active = None
        if self._written_config is not None:
            Path(self._written_config).unlink(missing_ok=True)
            self._written_config = None
        if self._previous_cwd is not None:
            os.chdir(self._previous_cwd)
            self._previous_cwd = None

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.finish()

