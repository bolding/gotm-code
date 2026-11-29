"""GOTM, the General Ocean Turbulence Model, driven from Python.

The numerics are GOTM's Fortran code; Python runs the time loop, stage by stage,
and lets components (:mod:`gotm.component`) act between the stages.
"""

from ._version import __version__
from .component import Component, HookTable, HOOKS, STAGES
from .config import Config
from .simulation import Field, Simulation

__all__ = ["Simulation", "Config", "Field", "Component", "HookTable", "HOOKS", "STAGES", "__version__"]
