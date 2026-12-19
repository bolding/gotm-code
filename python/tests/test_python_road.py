"""The Python road: configuration, input readers and output written by Python.

Model runs go in subprocesses (one simulation per process). Needs gotm-cases
(GOTM_CASES) and, for the comparisons, the Fortran executable (GOTM_EXE).
"""

import platform
import shutil
import subprocess
import sys

import numpy as np
import pytest

import gotm
from gotm.config import Config
from gotm.input import gridinterpol, julian_day, time_diff

from test_simulation import CASES, EXE, ROOT, run_python


def test_julian_day():
    assert julian_day(1970, 1, 1) == 2440588
    assert julian_day(2000, 3, 1) - julian_day(2000, 2, 28) == 2  # leap year
    assert time_diff(2440589, 10, 2440588, 0) == 86410.0


def test_output_schedule_month_end():
    """Monthly and yearly output times roll over missing days, as the Fortran output manager does."""
    import datetime
    from gotm.output import _Schedule
    s = _Schedule.__new__(_Schedule)
    s.unit, s.step = "month", 1
    assert s._advance(datetime.datetime(2001, 1, 31, 12)) == datetime.datetime(2001, 3, 3, 12)
    s.unit = "year"
    assert s._advance(datetime.datetime(2000, 2, 29)) == datetime.datetime(2001, 3, 1)


def test_gridinterpol_ends_and_interior():
    obs_z = np.array([0.0, -10.0, -5.0, 0.0])  # slot 0 unused
    obs = np.array([[0.0], [1.0], [2.0], [3.0]])
    model_z = np.array([0.0, -20.0, -7.5, -5.0, 1.0])
    out = np.zeros((5, 1))
    gridinterpol(obs_z, obs, model_z, out)
    assert out[1:, 0].tolist() == [1.0, 1.5, 2.0, 3.0]


def test_config_paths_and_yaml_conventions(tmp_path):
    p = tmp_path / "gotm.yaml"
    p.write_text("time:\n   start: 1998-01-01 00:00:00\nturbulence:\n   method: off\n   flag: true\nfabm:\n   input:\n")
    cfg = Config.load(p)
    assert cfg["time/start"] == "1998-01-01 00:00:00"  # dates stay strings
    assert cfg["turbulence/method"] == "off"  # on/off are option names, not booleans
    assert cfg["turbulence/flag"] is True
    cfg["grid/nlev"] = 50
    text = cfg.dump()
    assert "start: 1998-01-01 00:00:00" in text and "method: off" in text
    assert "input:\n" in text and "null" not in text
    assert Config.load(cfg.write(tmp_path / "out.yaml"))["grid/nlev"] == 50


def _compare(a, b):
    sys.path.insert(0, str(ROOT / "tools"))
    import regression

    return regression.compare_files(a, b, 0.0, 0.0)


@pytest.mark.skipif(not (CASES / "gotland").is_dir() or not EXE.exists(), reason="needs gotm-cases and the executable")
@pytest.mark.skipif(platform.machine() not in ("x86_64", "AMD64"),
                    reason="gfortran fuses multiply-adds (FMA) on this platform, which the Python input readers "
                           "cannot reproduce: the roads agree to round-off, not bit for bit")
@pytest.mark.parametrize("case", ["gotland", "liverpool_bay"])
def test_python_road_bit_identical(case, tmp_path):
    # Cases with time series and profile inputs read from file
    fortran, python = tmp_path / "fortran", tmp_path / "python"
    shutil.copytree(CASES / case, fortran)
    shutil.copytree(CASES / case, python)
    subprocess.run([str(EXE)], cwd=fortran, check=True, capture_output=True)
    subprocess.run([sys.executable, "-m", "gotm", "run", "-q", "--python-io"], cwd=python, check=True,
                   capture_output=True)
    files = [p.name for p in fortran.glob("*.nc") if p.name != "restart.nc"]
    assert files
    for name in files:
        assert _compare(fortran / name, python / name) == [], name


@pytest.mark.skipif(not (CASES / "couette").is_dir(), reason="needs gotm-cases")
def test_recorder_and_config_override(tmp_path):
    work = tmp_path / "couette"
    shutil.copytree(CASES / "couette", work)
    out = run_python(
        """
        import gotm
        from gotm.output import Recorder
        cfg = gotm.Config.load("gotm.yaml")
        cfg["time/stop"] = "2005-01-01 01:00:00"
        rec = Recorder(["u_taus", "temp"], interval=60)
        sim = gotm.Simulation(cfg, components=[rec])
        sim.run(progress=False)
        ds = rec.to_xarray()
        print(">", sim.nsteps, ds.sizes["time"], ds["temp"].shape[1])
        """,
        work,
    )
    nsteps, ntime, nlev = map(int, out[0].split())
    assert ntime == nsteps // 60 + 1 and nlev == 100


def final_temperature(sim):
    return sim["temp"].copy()


@pytest.mark.skipif(not (CASES / "couette").is_dir(), reason="needs gotm-cases")
def test_ensemble(tmp_path):
    from gotm.ensemble import Member

    work = tmp_path / "couette"
    shutil.copytree(CASES / "couette", work)
    members = []
    for i, stop in enumerate(["2005-01-01 02:00:00", "2005-01-01 04:00:00", "2005-01-01 02:00:00"]):
        cfg = Config.load(work / "gotm.yaml")
        cfg["time/stop"] = stop
        members.append(Member(cfg, workdir=work, output_id=f"_{i}"))
    temps = gotm.Ensemble(members).run(processes=2, collect=final_temperature)
    assert len(temps) == 3 and all(t.size == 100 for t in temps)
    assert np.array_equal(temps[0], temps[2])  # same configuration, same result
    assert all((work / f"couette_{i}.nc").exists() for i in range(3))
    # each member's messages in its own log file, complete (GOTM's closing message)
    for i in range(3):
        log = (work / f"gotm_{i}.log").read_text()
        assert "initialize_gotm" in log and "clean_tridiagonal" in log  # first and last message


@pytest.mark.skipif(not (CASES / "couette").is_dir(), reason="needs gotm-cases")
def test_ensemble_from_configs(tmp_path):
    work = tmp_path / "couette"
    shutil.copytree(CASES / "couette", work)
    cfg = Config.load(work / "gotm.yaml")
    cfg["time/stop"] = "2005-01-01 02:00:00"
    ens = gotm.Ensemble([cfg, cfg], workdir=work)
    assert len(ens) == 2 and [m.output_id for m in ens] == ["_0000", "_0001"]
    temps = ens.run(processes=2, collect=final_temperature)
    assert np.array_equal(temps[0], temps[1])
    assert all((work / f"couette{m.output_id}.nc").exists() for m in ens)
    with pytest.raises(ValueError):
        gotm.Ensemble([cfg, cfg], output_ids=["_a"])
