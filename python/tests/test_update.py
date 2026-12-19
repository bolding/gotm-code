"""Updating configurations from older GOTM versions (gotm.update, gotm-py update)."""

import shutil

import pytest

from gotm import update
from gotm.cli import main

from test_simulation import CASES, EXE

V6 = """\
version: 6
title: test
eq_state:
  method: unesco
  form: linear_custom
  linear:
    T0: 10.0
    dtr0: -0.17
    dsr0: 0.78
physical_constants:
  rho_0: 1000.0
buoyancy:
  NN_ini: 1.0e-4
mimic_3d:
  int_press:
    dtdx:
      method: off
output:
  out:
    time_unit: hour
    variables:
    - source: *
"""

V5 = """\
title: test
surface:
  meteo:
    swr:
      method: 3
    longwave_radiation:
      method: 1
mimic_3d:
  int_press:
    mode: 2
    plume_slope_x: 1.0e-4
"""


def test_latest_unchanged():
    cfg = {"version": update.LATEST_VERSION, "title": "x", "time": {"start": "2000-01-01 00:00:00"}}
    new, old = update.update(cfg)
    assert old == update.LATEST_VERSION and new == cfg


@pytest.mark.skipif(not CASES.is_dir(), reason="needs gotm-cases")
def test_cases_unchanged():
    """The test cases are of the latest version: nothing to change."""
    for f in sorted(CASES.glob("*/gotm*.yaml")):
        data = update.load(f)
        notes = []
        new, _ = update.update(data, notes)
        assert new == data and not notes, f


def test_from_v6(tmp_path):
    (tmp_path / "gotm.yaml").write_text(V6)
    new, old = update.update(update.load(tmp_path / "gotm.yaml"))
    assert old == 6 and new["version"] == 7 and list(new)[0] == "version"
    eos = new["equation_of_state"]
    assert eos["method"] == "linear_custom" and eos["rho0"] == 1000.0 and "eq_state" not in new
    assert eos["linear"]["alpha"] == pytest.approx(0.17 / 1000.0)
    assert eos["linear"]["beta"] == pytest.approx(0.78 / 1000.0)
    assert "dtr0" not in eos["linear"] and "buoyancy" not in new
    assert new["mimic_3d"]["int_pressure"]["gradients"]["dtdx"]["method"] == "off"
    assert new["output"]["out"]["variables"][0]["source"] == "/*"
    assert "source: /*" in update.dump(new)


def test_from_v5(tmp_path):
    (tmp_path / "gotm.yaml").write_text(V5)
    new, old = update.update(update.load(tmp_path / "gotm.yaml"))
    assert old == 5 and new["version"] == 7
    assert new["surface"]["swr"]["method"] == "calculate"
    assert new["surface"]["longwave_radiation"]["method"] == "clark"
    ip = new["mimic_3d"]["int_pressure"]
    assert ip["type"] == "plume" and ip["plume"] == {"type": "surface", "x_slope": 1.0e-4}


def test_notes():
    notes = []
    update.update({"version": 7, "turbulence": {"stab_method": "eifler_schrimpf"}}, notes)
    assert len(notes) == 1 and "eifler_schrimpf" in notes[0]


def test_stokes_drift():
    """The old layout (us0, vs0 in exponential) is converted; the current one is left alone."""
    current = {"version": update.LATEST_VERSION, "waves": {"stokes_drift": {
        "us0": {"method": "constant", "constant_value": 0.1},
        "exponential": {"ds": 5.0}, "empirical": {"uwnd": {"method": "off"}}}}}
    notes = []
    new, _ = update.update(current, notes)
    assert new == current and not notes
    old = {"version": 7, "waves": {"stokes_drift": {"exponential": {
        "us0": {"method": "constant", "constant_value": 0.1}, "ds": 5.0}}}}
    new, _ = update.update(old, notes)
    sd = new["waves"]["stokes_drift"]
    assert sd["us0"]["constant_value"] == 0.1 and sd["exponential"] == {"ds": 5.0} and not notes


def test_newer_version_refused():
    with pytest.raises(ValueError):
        update.update({"version": update.LATEST_VERSION + 1})


def test_cli(tmp_path):
    (tmp_path / "old.yaml").write_text(V6)
    assert main(["update", str(tmp_path / "old.yaml"), "--out", str(tmp_path / "new.yaml")]) == 0
    assert update.load(tmp_path / "new.yaml")["version"] == 7
    assert update.load(tmp_path / "old.yaml")["version"] == 6  # --out leaves the input alone


@pytest.mark.skipif(not (CASES / "couette").is_dir() or not EXE.exists(), reason="needs gotm-cases and GOTM_EXE")
def test_cli_with_gotm(tmp_path):
    """With --gotm the executable adds comments; nothing is lost for a case it knows."""
    work = tmp_path / "couette"
    shutil.copytree(CASES / "couette", work)
    data = update.load(work / "gotm.yaml")
    for section in ("cvmix", "fabm"):  # may not be compiled in
        data.pop(section, None)
    data.get("surface", {}).pop("ice", None)
    (work / "gotm.yaml").write_text(update.dump(data))
    assert main(["update", str(work / "gotm.yaml"), "--gotm", str(EXE)]) == 0
    text = (work / "gotm.yaml").read_text()
    assert "# " in text and update.load(work / "gotm.yaml")["version"] == 7
