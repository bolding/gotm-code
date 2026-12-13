"""Model runs through the Python front end.

GOTM allows one simulation per process, so each test runs in a subprocess.
The cases come from a gotm-cases checkout: pytest --cases DIR, or GOTM_CASES, or git
config gotm.cases, else ../gotm-cases next to the repository (conftest.py). The
bit-for-bit test also needs the Fortran executable: pytest --exe EXE, or GOTM_EXE
(default build/gotm).
"""

import os
import shutil
import subprocess
import sys
import textwrap
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
CASES = Path(os.environ.get("GOTM_CASES", ROOT.parent / "gotm-cases"))
EXE = Path(os.environ.get("GOTM_EXE", ROOT / "build" / "gotm"))

pytestmark = pytest.mark.skipif(not (CASES / "couette").is_dir(), reason=f"gotm-cases not found at {CASES}")


@pytest.fixture
def couette(tmp_path):
    work = tmp_path / "couette"
    shutil.copytree(CASES / "couette", work)
    return work


def run_python(code, cwd):
    proc = subprocess.run(
        [sys.executable, "-c", textwrap.dedent(code)], cwd=cwd, capture_output=True, text=True
    )
    assert proc.returncode == 0, proc.stdout[-3000:] + proc.stderr[-3000:]
    return [line[2:] for line in proc.stdout.splitlines() if line.startswith("> ")]


def test_run_with_component(couette):
    out = run_python(
        """
        import gotm

        class Probe(gotm.Component):
            name = "probe"
            def __init__(self):
                self.calls = []
            def start(self, sim):
                self.calls.append("start")
            def before_step(self, sim):
                self.calls.append("step")
            def after_turbulence(self, sim):
                assert sim["num"].size == 101
            def finish(self, sim):
                self.calls.append("finish")

        probe = Probe()
        sim = gotm.Simulation("gotm.yaml", components=[probe])
        print(">", sim.nsteps, sim.fields["u_taus"].ndim, sim["temp"].size)
        sim.run(progress=False)
        print(">", probe.calls[0], probe.calls.count("step"), probe.calls[-1])
        """,
        couette,
    )
    nsteps, ndim, nlev = out[0].split()
    assert int(ndim) == 0 and int(nlev) == 100
    first, nstep_calls, last = out[1].split()
    assert (first, last) == ("start", "finish") and nstep_calls == nsteps


def test_state_can_be_changed_from_python(couette):
    # A component that sets the surface velocity to zero after every mean-flow
    # update must change the result.
    out = run_python(
        """
        import gotm

        class Stop(gotm.Component):
            def after_meanflow(self, sim):
                sim["u"][:] = 0.0

        sim = gotm.Simulation("gotm.yaml", components=[Stop()])
        sim.run(progress=False)
        print("> done")
        """,
        couette,
    )
    assert out == ["done"]
    import netCDF4

    with netCDF4.Dataset(couette / "couette.nc") as nc:
        assert abs(nc["u"][-1, :]).max() == 0.0


def test_simulations_in_sequence(couette):
    # GOTM returns to its initial state on finish(): a second simulation in the same
    # process gives exactly the same result as the first; two at once are refused.
    out = run_python(
        """
        import numpy as np, gotm
        cfg = gotm.Config.load("gotm.yaml")
        cfg["time/stop"] = "2005-01-01 06:00:00"
        results = []
        for i in range(2):
            sim = gotm.Simulation(cfg, output_id=f"_{i}")
            try:
                gotm.Simulation(cfg)
            except RuntimeError:
                print("> refused")
            sim.run(progress=False)
            results.append((sim["u"].copy() if "u" in sim.fields else None))
        """,
        couette,
    )
    assert out == ["refused", "refused"]
    sys.path.insert(0, str(ROOT / "tools"))
    import regression

    assert regression.compare_files(couette / "couette_0.nc", couette / "couette_1.nc", 0.0, 0.0) == []


def test_fabm_simulations_in_sequence(tmp_path):
    # The same with FABM (case rouse): GOTM's FABM coupling must start anew, too.
    if not (CASES / "rouse").is_dir():
        pytest.skip("case rouse not found")
    work = tmp_path / "rouse"
    shutil.copytree(CASES / "rouse", work)
    run_python(
        """
        import gotm
        cfg = gotm.Config.load("gotm.yaml")
        assert cfg["fabm/use"]
        cfg["time/stop"] = "1998-01-01 12:00:00"
        for i in range(2):
            sim = gotm.Simulation(cfg, output_id=f"_{i}")
            sim.run(progress=False)
        """,
        work,
    )
    sys.path.insert(0, str(ROOT / "tools"))
    import regression

    assert regression.compare_files(work / "rouse_0.nc", work / "rouse_1.nc", 0.0, 0.0) == []


@pytest.mark.skipif(not EXE.exists(), reason=f"Fortran executable not found at {EXE}")
def test_bit_identical_with_executable(couette, tmp_path):
    fortran = tmp_path / "fortran"
    shutil.copytree(couette, fortran)
    subprocess.run([str(EXE)], cwd=fortran, check=True, capture_output=True)
    subprocess.run([sys.executable, "-m", "gotm", "run", "-q"], cwd=couette, check=True, capture_output=True)
    sys.path.insert(0, str(ROOT / "tools"))
    import regression

    assert regression.compare_files(fortran / "couette.nc", couette / "couette.nc", 0.0, 0.0) == []
