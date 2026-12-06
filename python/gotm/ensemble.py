"""Run several GOTM simulations side by side, in worker processes.

GOTM keeps its state in Fortran module variables, so one process runs one
simulation at a time. Each member runs in a fresh worker process (Python 3.11 and
later), so no Fortran state is left over from an earlier member; ``processes``
members run at the same time::

    import gotm
    from gotm.ensemble import Member, run_ensemble

    members = []
    for i, k_min in enumerate([1e-6, 1e-7, 1e-8]):
        cfg = gotm.Config.load("gotm.yaml")
        cfg["turbulence/turb_param/k_min"] = k_min
        members.append(Member(cfg, output_id=f"_{i}"))
    results = run_ensemble(members, processes=3)

Each member writes its own output (use ``output_id`` to keep the files apart). A
``collect`` function (a module-level function, so that it can be sent to the
workers) can return results directly: it is called with the simulation after its
last time step, before it is finished.
"""

import concurrent.futures
import multiprocessing
import os
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable, List, Optional, Sequence, Union

from .config import Config


@dataclass
class Member:
    """One ensemble member.

    Args:
        config: path of a gotm.yaml file, or a :class:`~gotm.Config`
        workdir: working directory (default: the current directory)
        output_id: appended to the output file names
        python_io: run on the Python road (Python reads input and writes output)
        components: components for this member (must be picklable)
    """

    config: Union[str, os.PathLike, Config] = "gotm.yaml"
    workdir: Optional[Union[str, os.PathLike]] = None
    output_id: str = ""
    python_io: bool = False
    components: Sequence[Any] = field(default_factory=tuple)


def _run_member(args):
    member, collect = args
    from .simulation import Simulation

    previous = os.getcwd()
    try:
        if member.workdir is not None:
            os.chdir(member.workdir)
        name = f"gotm_python_config{member.output_id}.yaml" if member.output_id else None
        sim = Simulation(member.config, components=list(member.components), output_id=member.output_id,
                         python_io=member.python_io, config_file_name=name)
        sim.start()
        while sim.advance():
            pass
        result = collect(sim) if collect is not None else None
        sim.finish()
        return result
    finally:
        os.chdir(previous)


def run_ensemble(
    members: Sequence[Member],
    processes: Optional[int] = None,
    collect: Optional[Callable[[Any], Any]] = None,
) -> List[Any]:
    """Run the members in ``processes`` worker processes (default: number of CPUs).

    Returns the values of ``collect(sim)`` per member (None without ``collect``), in
    the order of ``members``.
    """
    members = list(members)
    for m in members:
        if m.workdir is not None:
            m.workdir = str(Path(m.workdir).resolve())
    processes = min(processes or os.cpu_count() or 1, len(members)) or 1
    # "spawn": every worker starts with fresh Fortran state, independent of the parent;
    # one member per worker process, so nothing is left over from an earlier member
    # (Python >= 3.11). A worker that dies (e.g. a Fortran runtime error) raises
    # BrokenProcessPool instead of leaving the call waiting.
    ctx = multiprocessing.get_context("spawn")
    fresh = {"max_tasks_per_child": 1} if sys.version_info >= (3, 11) else {}
    with concurrent.futures.ProcessPoolExecutor(processes, mp_context=ctx, **fresh) as pool:
        return list(pool.map(_run_member, [(m, collect) for m in members]))
