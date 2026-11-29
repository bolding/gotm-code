"""GOTM's turbulence closure for many water columns, for host models.

A host model (a 3D model, or Python code) computes the mean flow itself and asks
GOTM for turbulent mixing. Every column has its own turbulence state, so columns
do not influence each other; the configuration is shared::

    tm = gotm.turbulence.Turbulence(nlev=50, ncols=1000, yaml_file="gotm.yaml")
    for step in ...:
        tm.step(dt, h, D, u_taus, u_taub, z0s, z0b, NN, SS)   # optionally xP=, mask=
        nuh = tm.nuh                                        # (ncols, nlev+1)

Arrays per level have shape (ncols, nlev+1): ``h`` with index 0 unused (layer
thicknesses of layers 1..nlev), ``NN``, ``SS`` and ``xP`` at the interfaces 0..nlev.
Arrays per column have shape (ncols,). :attr:`tke`, :attr:`eps`, :attr:`L`,
:attr:`num` and :attr:`nuh` are GOTM's own arrays (no copies): they can also be
set, e.g. from a restart, before a step.

The turbulence configuration is module-wide in Fortran: this cannot be used in the
same process as a :class:`gotm.Simulation` at the same time.
"""

from typing import Optional

import numpy as np

from . import _gotm
from . import simulation as _simulation

_active = None


def _f64(a, shape, name):
    a = np.ascontiguousarray(a, dtype=np.float64)
    if a.shape != shape:
        raise ValueError(f"{name} must have shape {shape}, not {a.shape}")
    return a


class Turbulence:
    """Turbulence closure for ``ncols`` columns of ``nlev`` layers.

    Args:
        nlev: number of layers
        ncols: number of columns
        yaml_file: GOTM configuration whose ``turbulence`` section is used (default:
            GOTM's default turbulence settings)
    """

    def __init__(self, nlev: int, ncols: int, yaml_file: Optional[str] = None):
        global _active
        if _active is not None or _simulation._active is not None:
            raise RuntimeError("Another GOTM simulation or turbulence model is active in this process")
        self.nlev = int(nlev)
        self.ncols = int(ncols)
        _gotm.turbulence_initialize(self.nlev, self.ncols, str(yaml_file or ""))
        _active = self
        for name in ("tke", "eps", "L", "num", "nuh"):
            setattr(self, name, _gotm.turbulence_array(name, self.nlev, self.ncols))
        self._all = np.ones(self.ncols, dtype=np.int32)
        self._finished = False

    def step(self, dt: float, h, D, u_taus, u_taub, z0s, z0b, NN, SS, xP=None, mask=None):
        """Advance the turbulence closure by ``dt`` seconds in all columns (or those
        with ``mask`` != 0)."""
        if self._finished:
            raise RuntimeError("finish() was called")
        lev = (self.ncols, self.nlev + 1)
        col = (self.ncols,)
        args = [_f64(h, lev, "h")]
        args += [_f64(x, col, n) for x, n in ((D, "D"), (u_taus, "u_taus"), (u_taub, "u_taub"), (z0s, "z0s"), (z0b, "z0b"))]
        args += [_f64(NN, lev, "NN"), _f64(SS, lev, "SS")]
        m = self._all if mask is None else np.ascontiguousarray(mask, dtype=np.int32)
        if m.shape != col:
            raise ValueError(f"mask must have shape {col}")
        _gotm.turbulence_step(float(dt), m, *args, xP=None if xP is None else _f64(xP, lev, "xP"))

    def finish(self):
        """Release the columns and the closure (the arrays become invalid)."""
        global _active
        if self._finished:
            return
        for name in ("tke", "eps", "L", "num", "nuh"):
            setattr(self, name, None)
        _gotm.turbulence_finalize()
        self._finished = True
        _active = None

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.finish()
