"""GOTM, the General Ocean Turbulence Model, driven from Python.

The numerics are GOTM's Fortran code; Python runs the time loop, stage by stage,
and lets components (:mod:`gotm.component`) act between the stages.
"""

from ._version import __version__
from .component import Component, HookTable, HOOKS, STAGES
from .config import Config
from .simulation import Field, Simulation
from .columns import Column, Columns
from .ensemble import Ensemble

__all__ = ["Simulation", "Columns", "Column", "Ensemble", "Config", "Field", "Component", "HookTable", "HOOKS", "STAGES", "__version__"]
