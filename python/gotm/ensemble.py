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

Each member writes its own output (use ``output_id`` to keep the files apart), and
what it writes to the screen (GOTM's messages, on stdout and stderr) goes to a log file
of its own, ``gotm<output_id>.log`` in its working directory (``log_file`` sets another
name; ``run_ensemble(..., log_files=False)`` leaves the messages on the screen). A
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
        log_file: file (relative to ``workdir``) for what the member writes to stdout
            and stderr (default with ``run_ensemble(log_files=True)``:
            ``gotm<output_id>.log``, or ``gotm_member<n>.log`` without ``output_id``)
    """

    config: Union[str, os.PathLike, Config] = "gotm.yaml"
    workdir: Optional[Union[str, os.PathLike]] = None
    output_id: str = ""
    python_io: bool = False
    components: Sequence[Any] = field(default_factory=tuple)
    log_file: Optional[Union[str, os.PathLike]] = None


def _run_member(args):
    member, collect = args
    previous = os.getcwd()
    saved = None
    try:
        if member.workdir is not None:
            os.chdir(member.workdir)
        if member.log_file is not None:
            # Redirect the file descriptors, not only sys.stdout/sys.stderr: GOTM's Fortran
            # code writes to them directly.
            sys.stdout.flush()
            sys.stderr.flush()
            log = os.open(member.log_file, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)
            saved = (os.dup(1), os.dup(2))
            os.dup2(log, 1)
            os.dup2(log, 2)
            os.close(log)
        from .simulation import Simulation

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
        if saved is not None:
            sys.stdout.flush()
            sys.stderr.flush()
            os.dup2(saved[0], 1)
            os.dup2(saved[1], 2)
            os.close(saved[0])
            os.close(saved[1])
        os.chdir(previous)


def run_ensemble(
    members: Sequence[Member],
    processes: Optional[int] = None,
    collect: Optional[Callable[[Any], Any]] = None,
    log_files: bool = True,
) -> List[Any]:
    """Run the members in ``processes`` worker processes (default: number of CPUs).

    Returns the values of ``collect(sim)`` per member (None without ``collect``), in
    the order of ``members``. With ``log_files`` (default), each member writes its
    messages to its log file (:attr:`Member.log_file`) instead of the screen.
    """
    members = list(members)
    for i, m in enumerate(members):
        if m.workdir is not None:
            m.workdir = str(Path(m.workdir).resolve())
        if log_files and m.log_file is None:
            m.log_file = f"gotm{m.output_id}.log" if m.output_id else f"gotm_member{i:03d}.log"
    processes = min(processes or os.cpu_count() or 1, len(members)) or 1
    # "spawn": every worker starts with fresh Fortran state, independent of the parent;
    # one member per worker process, so nothing is left over from an earlier member
    # (Python >= 3.11). A worker that dies (e.g. a Fortran runtime error) raises
    # BrokenProcessPool instead of leaving the call waiting.
    ctx = multiprocessing.get_context("spawn")
    fresh = {"max_tasks_per_child": 1} if sys.version_info >= (3, 11) else {}
    # gfortran buffers its output to a file until the program ends; unbuffered, a member's
    # log is complete when the member is (the workers inherit the environment)
    unbuffered = os.environ.get("GFORTRAN_UNBUFFERED_PRECONNECTED")
    os.environ["GFORTRAN_UNBUFFERED_PRECONNECTED"] = "y"
    try:
        with concurrent.futures.ProcessPoolExecutor(processes, mp_context=ctx, **fresh) as pool:
            return list(pool.map(_run_member, [(m, collect) for m in members]))
    finally:
        if unbuffered is None:
            del os.environ["GFORTRAN_UNBUFFERED_PRECONNECTED"]
        else:
            os.environ["GFORTRAN_UNBUFFERED_PRECONNECTED"] = unbuffered
