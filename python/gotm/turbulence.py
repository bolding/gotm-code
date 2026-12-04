"""GOTM's turbulence closure for many water columns, for host models.

A host model (a 3D model, or Python code) computes the mean flow itself and asks
GOTM for turbulent mixing. Every column has its own turbulence state, so columns
do not influence each other; the configuration is shared.

:class:`Turbulence` holds the columns in arrays of shape (ncols, nlev+1)::

    tm = gotm.turbulence.Turbulence(nlev=50, ncols=1000, yaml_file="gotm.yaml")
    for step in ...:
        tm.step(dt, h, D, u_taus, u_taub, z0s, z0b, NN, SS)   # optionally xP=, mask=
        nuh = tm.nuh                                        # (ncols, nlev+1)

Arrays per level have shape (ncols, nlev+1): ``h`` with index 0 unused (layer
thicknesses of layers 1..nlev), ``NN``, ``SS`` and ``xP`` at the interfaces 0..nlev.
Arrays per column have shape (ncols,).

Only a few arrays carry information from one step to the next (:attr:`state_names`):
``tke``, ``eps``, ``L``, ``num`` and ``nuh``, plus ``kb`` and ``epsb`` for
second-order closures. Only these are kept per
column; everything else the closure needs is recomputed in every step, in one work
set shared by all columns. So the state is small, and a host that saves these arrays
(restarts) or exchanges them (halos) has all of it. In :class:`Turbulence` they are
GOTM's own arrays (attributes, no copies), which can also be set before a step.

:class:`Turbulence3D` works on the arrays of a 3D host as they are, in C order
(level, y, x), and has a column at every water point::

    tm = gotm.turbulence.Turbulence3D(nlev, mask, yaml_file="gotm.yaml", log=logger)
    state = {name: host_array(name) for name in tm.state_names}
    tm.fill_initial(**state)
    for step in ...:
        tm.step(dt, h, D, u_taus, u_taub, z0s, z0b, NN, SS, **state)

A column may have fewer layers than ``nlev``: ``kbot`` (ny, nx) layers at the
bottom of the host's arrays are not part of it (z-coordinates; an ensemble of
columns of different depths as (nlev, 1, ncols) arrays). Such a column gives the
same results as the column alone with ``nlev - kbot`` layers.

What GOTM writes (configuration, warnings) goes to the logger ``log`` (default:
``logging.getLogger("gotm.turbulence")``).

The turbulence configuration is module-wide in Fortran: only one of these is active
in a process at a time, and not together with a :class:`gotm.Simulation`. Creating
a new one finishes the previous one (whose arrays then become invalid; a
:class:`Turbulence3D` keeps no state of its own, so nothing is lost).
"""

import logging
from typing import Optional

import numpy as np

from . import _gotm
from . import simulation as _simulation
from ._output import FortranOutput

_active = None

NAMES = ("tke", "eps", "L", "num", "nuh")
EXTRA = ("kb", "epsb")


def _f64(a, shape, name):
    a = np.ascontiguousarray(a, dtype=np.float64)
    if a.shape != shape:
        raise ValueError(f"{name} must have shape {shape}, not {a.shape}")
    return a


def _yaml_path(yaml_file) -> str:
    path = "" if yaml_file is None else str(yaml_file)
    if path.lower().endswith(".nml"):
        raise ValueError(f"{path}: GOTM reads YAML only; convert the namelist with "
                         f"'gotm-py nml2yaml {path} -o turbulence.yaml' (or gotm.nml2yaml.convert_file)")
    return path


class _Base:
    def _start(self, log):
        global _active
        if _simulation._active is not None:
            raise RuntimeError("A GOTM simulation is active in this process")
        self.log = log or logging.getLogger("gotm.turbulence")
        if _active is not None:
            # e.g. hosts that create models one after another without finish()
            self.log.info("Finishing the previous turbulence model of this process")
            _active.finish()
        self._output = FortranOutput(self.log)
        self._finished = False
        _active = self

    #: Names of the arrays that carry information from one step to the next: ``tke``,
    #: ``eps``, ``L``, ``num``, ``nuh`` and, for second-order closures, ``kb`` and
    #: ``epsb``
    state_names: tuple = NAMES

    def _poison(self, on: bool = True):
        # Testing: fill the shared work set with NaN before every column's step
        _gotm.turbulence_poison(on)

    def initial_profile(self, name: str) -> np.ndarray:
        """Profile (nlev+1) of the state array ``name`` after initialisation."""
        self._check()
        return _gotm.turbulence_initial_profile(name, self.nlev)

    def _check(self):
        if self._finished:
            raise RuntimeError("finish() was called")

    def finish(self):
        """Release the columns and the closure."""
        global _active
        if self._finished:
            return
        self._release()
        with self._output():
            _gotm.turbulence_finalize()
        self._output.close()
        self._finished = True
        _active = None

    def _release(self):
        pass

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.finish()


class Turbulence(_Base):
    """Turbulence closure for ``ncols`` columns of ``nlev`` layers.

    Args:
        nlev: number of layers
        ncols: number of columns
        yaml_file: GOTM configuration whose ``turbulence`` section is used (default:
            GOTM's default turbulence settings)
        log: logger for GOTM's output
    """

    def __init__(self, nlev: int, ncols: int, yaml_file: Optional[str] = None,
                 log: Optional[logging.Logger] = None):
        yaml_path = _yaml_path(yaml_file)
        self._start(log)
        self.nlev = int(nlev)
        self.ncols = int(ncols)
        with self._output():
            _gotm.turbulence_initialize(self.nlev, self.ncols, yaml_path)
        self.state_names = _gotm.turbulence_state_names()
        for name in NAMES + EXTRA:
            setattr(self, name, _gotm.turbulence_array(name, self.nlev, self.ncols) if name in self.state_names else None)
        self._all = np.ones(self.ncols, dtype=np.int32)

    def step(self, dt: float, h, D, u_taus, u_taub, z0s, z0b, NN, SS, xP=None, mask=None):
        """Advance the turbulence closure by ``dt`` seconds in all columns (or those
        with ``mask`` != 0)."""
        self._check()
        lev = (self.ncols, self.nlev + 1)
        col = (self.ncols,)
        args = [_f64(h, lev, "h")]
        args += [_f64(x, col, n) for x, n in ((D, "D"), (u_taus, "u_taus"), (u_taub, "u_taub"), (z0s, "z0s"), (z0b, "z0b"))]
        args += [_f64(NN, lev, "NN"), _f64(SS, lev, "SS")]
        m = self._all if mask is None else np.ascontiguousarray(mask, dtype=np.int32)
        if m.shape != col:
            raise ValueError(f"mask must have shape {col}")
        with self._output():
            _gotm.turbulence_step(float(dt), m, *args, xP=None if xP is None else _f64(xP, lev, "xP"))

    def _release(self):
        for name in NAMES + EXTRA:
            setattr(self, name, None)


class Turbulence3D(_Base):
    """Turbulence closure for a 3D host: a column of ``nlev`` layers at every point
    where ``mask`` != 0.

    Arrays are in C order: per layer (nlev, ny, nx) (``h``, layer 0 at the bottom),
    at the interfaces (nlev+1, ny, nx) (interface 0 at the bottom), per column
    (ny, nx). The state arrays (:attr:`state_names`) are the host's: they are read
    before and written after each column's step. GOTM keeps no state of its own, so
    the host's restarts and halo exchanges cover the whole state. The results equal
    those of the same columns in :class:`Turbulence`. Points outside ``mask`` are not
    touched.

    With ``kbot``, the column at (j, i) has the layers ``kbot[j, i]..nlev-1`` and
    the interfaces ``kbot[j, i]..nlev`` (bottom to surface); the arrays below are not
    touched, and ``D`` must be the depth of the column's own layers. The results equal
    those of the column alone with ``nlev - kbot[j, i]`` layers. An ensemble of
    columns is a 3D host with ny = 1: arrays (nlev, 1, ncols), as in MBW.

    Args:
        nlev: number of layers
        mask: (ny, nx); points that get a column (!= 0), e.g. the water points of
            the subdomain without its halos
        yaml_file: GOTM configuration whose ``turbulence`` section is used (default:
            GOTM's default turbulence settings)
        log: logger for GOTM's output
        kbot: (ny, nx); number of layers at the bottom that are not part of the column
            (default 0: all columns have ``nlev`` layers); points with fewer than 2
            layers (``kbot > nlev - 2``) have no column
    """

    def __init__(self, nlev: int, mask, yaml_file: Optional[str] = None,
                 log: Optional[logging.Logger] = None, kbot=None):
        mask = np.ascontiguousarray(np.asarray(mask) != 0, dtype=np.int32)
        if mask.ndim != 2:
            raise ValueError("mask must be 2D (ny, nx)")
        if kbot is None:
            kbot = np.zeros(mask.shape, dtype=np.int32)
        kbot = np.ascontiguousarray(kbot, dtype=np.int32)
        if kbot.shape != mask.shape:
            raise ValueError(f"kbot must have the shape of mask {mask.shape}, not {kbot.shape}")
        if (kbot < 0).any():
            raise ValueError("kbot must not be negative")
        yaml_path = _yaml_path(yaml_file)
        self._start(log)
        self.nlev = int(nlev)
        self.ny, self.nx = mask.shape
        #: (ny, nx): number of layers at the bottom that are not part of the column
        self.kbot = kbot
        #: (ny, nx): points that have a column
        self.mask = (mask != 0) & (self.nlev - kbot >= 2)
        self.ncols = int(self.mask.sum())
        with self._output():
            _gotm.turbulence_initialize_3d(self.nlev, mask, kbot, yaml_path)
        self.state_names = _gotm.turbulence_state_names()

    def fill_initial(self, **arrays):
        """Fill the given host arrays (keyword: name, value: array (nlev+1, ny, nx))
        with the initial profiles, at all points. (GOTM's initial profiles are
        uniform, so a column with ``kbot`` > 0 starts as a column of its own number of
        layers.)"""
        for name, a in arrays.items():
            a[...] = self.initial_profile(name)[:, np.newaxis, np.newaxis]

    def step(self, dt: float, h, D, u_taus, u_taub, z0s, z0b, NN, SS, tke, eps, L, num, nuh, xP=None,
             kb=None, epsb=None):
        """Advance the turbulence closure by ``dt`` seconds in all columns. The state
        arrays (all of :attr:`state_names`, C-contiguous float64) are updated in
        place."""
        self._check()
        lay = (self.nlev, self.ny, self.nx)
        lev = (self.nlev + 1, self.ny, self.nx)
        col = (self.ny, self.nx)
        args = [_f64(h, lay, "h")]
        args += [_f64(x, col, n) for x, n in ((D, "D"), (u_taus, "u_taus"), (u_taub, "u_taub"), (z0s, "z0s"), (z0b, "z0b"))]
        args += [_f64(NN, lev, "NN"), _f64(SS, lev, "SS")]
        state = dict(tke=tke, eps=eps, L=L, num=num, nuh=nuh, kb=kb, epsb=epsb)
        for n, a in state.items():
            if n not in self.state_names:
                state[n] = None
            elif not (isinstance(a, np.ndarray) and a.dtype == np.float64 and a.flags.c_contiguous and a.shape == lev):
                raise ValueError(f"{n} must be a C-contiguous float64 array of shape {lev}")
        with self._output():
            _gotm.turbulence_step_3d(float(dt), *args, **state, xP=None if xP is None else _f64(xP, lev, "xP"))
