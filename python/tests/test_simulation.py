"""Model runs through the Python front end.

GOTM allows one simulation per process, so each test runs in a subprocess.
The cases come from a gotm-cases checkout: set GOTM_CASES (default ../gotm-cases
relative to the repository root). The bit-for-bit test also needs the Fortran
executable: set GOTM_EXE (default build/gotm).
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


def test_one_simulation_per_process(couette):
    out = run_python(
        """
        import gotm
        sim = gotm.Simulation("gotm.yaml")
        sim.finish()
        try:
            gotm.Simulation("gotm.yaml")
        except RuntimeError:
            print("> refused")
        """,
        couette,
    )
    assert out == ["refused"]


@pytest.mark.skipif(not EXE.exists(), reason=f"Fortran executable not found at {EXE}")
def test_bit_identical_with_executable(couette, tmp_path):
    fortran = tmp_path / "fortran"
    shutil.copytree(couette, fortran)
    subprocess.run([str(EXE)], cwd=fortran, check=True, capture_output=True)
    subprocess.run([sys.executable, "-m", "gotm", "run", "-q"], cwd=couette, check=True, capture_output=True)
    sys.path.insert(0, str(ROOT / "tools"))
    import regression

    assert regression.compare_files(fortran / "couette.nc", couette / "couette.nc", 0.0, 0.0) == []
