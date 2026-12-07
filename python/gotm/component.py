"""Pluggable components: Python code that runs at fixed points of the GOTM time step.

A component subclasses :class:`Component` and overrides only the hooks it needs.
:class:`HookTable` collects, per hook, the bound methods of the components that
override it. The simulation loops over those tuples; a hook nobody overrides is
an empty tuple and costs nothing. This is Python's equivalent of the ``#ifdef``
blocks in the Fortran driver, and the same design as MBW's ``mbw.component``.

The time step of GOTM has these stages (see ``integrate_gotm`` in
``src/gotm/gotm.F90``); each is followed by the hook of the same name:

========================  ================================================
stage                     what it does
========================  ================================================
``prepare``               model time, output preparation, forcing, observations, Stokes drift
``surface``               air-sea (or ice) fluxes of momentum, heat, water and salt
``meanflow``              grid, velocities, temperature, salinity, density, shear, stratification
``biogeochemistry``       FABM (and SPM)
``turbulence``            turbulence closure (GOTM or CVMix/KPP)
``diagnostics``           variances and diagnostic quantities
``output``                writing output
========================  ================================================

Hooks receive the :class:`gotm.Simulation`; its :attr:`~gotm.Simulation.fields`
are views of GOTM's memory, so a component can read and change the model state.
"""

from typing import Callable, Iterable, Tuple, TYPE_CHECKING

if TYPE_CHECKING:
    from .simulation import Simulation

#: The stages of a time step, in order.
STAGES = ("prepare", "surface", "meanflow", "biogeochemistry", "turbulence", "diagnostics", "output")

#: All hooks, in the order they are called.
HOOKS = (
    "start",  # after initialisation, before the initial state is saved
    "before_step",  # start of each time step
    *(f"after_{s}" for s in STAGES),
    "finish",  # after the last time step, before finalisation
)


class Component:
    """Base class for components. Override any of the hook methods."""

    #: Unique name of the component within a simulation.
    name: str = ""
    #: Names of components whose hooks must run before this one's.
    after: Tuple[str, ...] = ()

    def start(self, sim: "Simulation") -> None:
        """Called once after initialisation, before the initial state is saved."""

    def before_step(self, sim: "Simulation") -> None:
        """Called at the start of each time step, before the ``prepare`` stage."""

    def after_prepare(self, sim: "Simulation") -> None:
        """Called after the ``prepare`` stage: time, forcing, observations, Stokes drift."""

    def after_surface(self, sim: "Simulation") -> None:
        """Called after the ``surface`` stage: air-sea (or ice) fluxes."""

    def after_meanflow(self, sim: "Simulation") -> None:
        """Called after the ``meanflow`` stage: velocities, temperature, salinity, density."""

    def after_biogeochemistry(self, sim: "Simulation") -> None:
        """Called after the ``biogeochemistry`` stage (FABM, SPM)."""

    def after_turbulence(self, sim: "Simulation") -> None:
        """Called after the ``turbulence`` stage: diffusivities and viscosities."""

    def after_diagnostics(self, sim: "Simulation") -> None:
        """Called after the ``diagnostics`` stage."""

    def after_output(self, sim: "Simulation") -> None:
        """Called after the ``output`` stage, at the end of the time step."""

    def finish(self, sim: "Simulation") -> None:
        """Called once at the end of the simulation."""

    def __repr__(self):
        return f"<{type(self).__name__} {self.name!r}>"


def _sorted(components):
    """Order components so that each comes after the ones it names in ``after``."""
    by_name = {}
    for c in components:
        if not c.name:
            c.name = type(c).__name__
        if c.name in by_name:
            raise ValueError(f"Two components are named {c.name!r}")
        by_name[c.name] = c
    ordered, state = [], {}

    def visit(c, path):
        if state.get(c.name) == "done":
            return
        if state.get(c.name) == "busy":
            raise ValueError("Cycle in component ordering: " + " -> ".join(path + [c.name]))
        state[c.name] = "busy"
        for dep in c.after:
            if dep in by_name:
                visit(by_name[dep], path + [c.name])
        state[c.name] = "done"
        ordered.append(c)

    for c in components:
        visit(c, [])
    return ordered


class HookTable:
    """For each hook, the tuple of bound methods of the components that override it."""

    start: Tuple[Callable, ...]
    before_step: Tuple[Callable, ...]
    after_prepare: Tuple[Callable, ...]
    after_surface: Tuple[Callable, ...]
    after_meanflow: Tuple[Callable, ...]
    after_biogeochemistry: Tuple[Callable, ...]
    after_turbulence: Tuple[Callable, ...]
    after_diagnostics: Tuple[Callable, ...]
    after_output: Tuple[Callable, ...]
    finish: Tuple[Callable, ...]

    def __init__(self, components: Iterable[Component] = ()):
        self.components = tuple(_sorted(list(components)))
        for hook in HOOKS:
            base = getattr(Component, hook)
            bound = tuple(
                getattr(c, hook) for c in self.components if getattr(type(c), hook, base) is not base
            )
            setattr(self, hook, bound)

    def __getitem__(self, name: str) -> Component:
        for c in self.components:
            if c.name == name:
                return c
        raise KeyError(name)

    def summary(self) -> str:
        """One line per hook in use: the hook and the names of its components, in calling order."""
        lines = []
        for hook in HOOKS:
            subscribers = getattr(self, hook)
            if subscribers:
                lines.append(f"{hook}: " + ", ".join(f.__self__.name for f in subscribers))
        return "\n".join(lines) or "(no hooks in use)"
