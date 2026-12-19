"""Code paths that no test case runs: short runs of the gotm executable on modified
copies of the test cases, checking what each path must do (review 114: AIN-10, AIN-28,
ma-18). A test is skipped when the executable was built without the add-on it needs.
"""

import os
import shutil
import subprocess
from functools import lru_cache
from pathlib import Path

import pytest

np = pytest.importorskip("numpy")
netCDF4 = pytest.importorskip("netCDF4")

from gotm.config import Config  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
CASES = Path(os.environ.get("GOTM_CASES", ROOT.parent / "gotm-cases"))
EXE = Path(os.environ["GOTM_EXE"])  # set by conftest.py

pytestmark = pytest.mark.skipif(not EXE.exists() or not (CASES / "channel").is_dir(),
                                reason="needs the gotm executable and gotm-cases")


@lru_cache()
def _version() -> str:
    proc = subprocess.run([str(EXE), "-v"], capture_output=True, text=True)
    return proc.stdout + proc.stderr  # gotm writes it to stderr


def needs(component: str):
    """Skip unless the executable has ``component`` (as in ``gotm -v``: FABM, CVMix, STIM)."""
    return pytest.mark.skipif(f" {component}:" not in _version() if EXE.exists() else True,
                              reason=f"gotm built without {component}")


def without(component: str):
    return pytest.mark.skipif(f" {component}:" in _version() if EXE.exists() else True,
                              reason=f"path only in builds without {component}")


def run_case(tmp_path, case, name, settings, stop, variables, fabm_yaml=None, files=None):
    """Run a copy of ``case`` with ``settings`` (path: value) to ``stop``; return the
    ``variables`` of its output as arrays (time first, the column squeezed)."""
    work = tmp_path / name
    shutil.copytree(CASES / case, work)
    if fabm_yaml is not None:
        (work / "fabm.yaml").write_text(fabm_yaml)
    for fname, text in (files or {}).items():
        (work / fname).write_text(text)
    cfg = Config.load(work / "gotm.yaml")
    if stop is not None:
        cfg["time/stop"] = stop
    for key, value in settings.items():
        cfg[key] = value
    output = cfg.get("output")
    for out in output.values():   # every variable, hourly: what the checks need
        out["time_unit"] = "hour"
        out["time_step"] = 1
        out["time_method"] = "point"
        out["variables"] = [{"source": "/*"}]
    cfg.write(work / "gotm.yaml")
    (work / "output.yaml").unlink(missing_ok=True)
    proc = subprocess.run([str(EXE)], cwd=work, capture_output=True, text=True)
    assert proc.returncode == 0, proc.stdout[-2000:] + proc.stderr[-3000:]
    ncfile = work / (next(iter(output)) + ".nc")
    with netCDF4.Dataset(ncfile) as nc:
        result = {}
        for v in variables:
            a = np.ma.filled(nc[v][:].astype(float), np.nan)
            result[v] = a.reshape(a.shape[0], -1) if a.ndim > 1 else a
            if result[v].shape[1:] == (1,):
                result[v] = result[v][:, 0]
    return result


def column_total(c, h):
    return (c * h).sum(axis=1)


# ---------------------------------------------------------------------------
# CVMix bottom boundary layer (AIN-10)

@needs("CVMix")
def test_cvmix_bottom_layer(tmp_path):
    """Channel flow (bottom friction, no surface forcing) with CVMix: the bottom layer
    starts at the bottom, grows into the column and mixes near the bottom; without it
    only the background mixing is left."""
    res = {}
    for bbl in (True, False):
        res[bbl] = run_case(tmp_path, "channel", f"bbl_{bbl}", {
            "turbulence/turb_method": "cvmix",
            "cvmix/surface_layer/use": False,
            "cvmix/bottom_layer/use": bbl,
            "cvmix/interior/use": True,
            "cvmix/interior/background/use": True,
        }, "2005-01-02 00:00:00", ["cvmix_zbbl", "num", "zi", "u"])
        for v, a in res[bbl].items():
            assert np.isfinite(a).all(), f"bottom_layer={bbl}: {v} not finite"
    on, off = res[True], res[False]
    bottom, top = on["zi"][0, 0], on["zi"][0, -1]
    assert on["cvmix_zbbl"][0] == pytest.approx(bottom), "the bottom layer must start at the bottom"
    assert (on["cvmix_zbbl"][-1] > bottom + 0.1 * (top - bottom)), "the bottom layer does not grow"
    assert (on["cvmix_zbbl"] <= top + 1e-9).all()
    background = off["num"][-1, 1]
    assert np.allclose(off["num"][-1, 1:-1], background), "without bottom layer: background mixing only"
    assert on["num"][-1, 1:4].min() > 10 * background, "the bottom layer does not mix near the bottom"
    assert not np.allclose(on["u"], off["u"])


# ---------------------------------------------------------------------------
# FABM: surface fluxes, ODE methods, relaxation of bottom states (AIN-28)

PASSIVE = """instances:
  tracer:
    model: bb/passive
    parameters:
      vertical_velocity: 0.0
      surface_flux: {flux}
    initialization:
      c: 1.0
"""

ODE_METHODS = ["FE", "RK2", "RK4", "Patankar1", "Patankar2", "MP1", "MP2", "EMP1", "EMP2"]


@needs("FABM")
@pytest.mark.parametrize("ode", ODE_METHODS)
def test_fabm_surface_flux(ode, tmp_path):
    """A tracer with only a surface flux gains exactly flux x time, with every ODE method
    (the rhs path and the production/destruction path)."""
    flux = 0.5  # mol/m2/d
    days = 2
    r = run_case(tmp_path, "channel", ode, {
        "fabm/use": True,
        "fabm/freshwater_impact": False,
        "fabm/numerics/ode_method": ode,
    }, "2005-01-03 00:00:00", ["tracer_c", "h"], fabm_yaml=PASSIVE.format(flux=flux))
    total = column_total(r["tracer_c"], r["h"])
    assert total[-1] - total[0] == pytest.approx(flux * days, rel=1e-6)
    assert (r["tracer_c"] > 0).all()


@needs("FABM")
def test_fabm_ode_methods_agree(tmp_path):
    """NPZD (it provides production and destruction terms): all ODE methods give the same
    totals after 20 days, within the differences of the schemes."""
    variables = ["npzd_nut", "npzd_phy", "npzd_zoo", "npzd_det"]
    totals = {}
    for ode in ODE_METHODS:
        r = run_case(tmp_path, "nns_annual", ode, {"fabm/use": True, "fabm/numerics/ode_method": ode},
                     "1998-01-21 00:00:00", variables + ["h"])
        totals[ode] = np.array([column_total(r[v], r["h"])[-1] for v in variables])
        assert np.isfinite(totals[ode]).all(), ode
    for ode, t in totals.items():
        # first-order schemes with dt = 1 h differ by up to ~1 % in the small totals
        assert t == pytest.approx(totals["RK4"], rel=1e-2, abs=1e-3), ode


@needs("FABM")
@pytest.mark.parametrize("ode", ["EMP1", "EMP2"])
def test_fabm_bottom_state_relaxation(ode, tmp_path):
    """ERGOM's fluff (a bottom state variable) relaxed to a constant stays at it, also with a
    time scale far below the time step (60 s, dt = 1 h; inside the ODE schemes this was
    unstable); without relaxation it does not."""
    ergom = (ROOT / "extern/fabm/testcases/fabm-gotm-ergom.yaml").read_text()
    res = {}
    for relax in (True, False):
        settings = {"fabm/use": True, "fabm/numerics/ode_method": ode}
        if relax:
            settings["fabm/input"] = {"ergom/flf": {"constant_value": 5.0, "relax_tau": 60.0}}
        res[relax] = run_case(tmp_path, "nns_annual", f"{ode}_{relax}", settings, "1998-01-03 00:00:00",
                              ["ergom_flf"], fabm_yaml=ergom)["ergom_flf"]
    assert res[True] == pytest.approx(5.0, rel=1e-3)
    assert abs(res[False][-1] - 5.0) > 1.0


# ---------------------------------------------------------------------------
# meanflow and air-sea paths (ma-18)

@without("STIM")
def test_freezing_limiter(tmp_path):
    """Without an ice model, a strong surface heat loss cools the water to the freezing
    temperature (-0.0575 S), not below; the heat loss stops there."""
    r = run_case(tmp_path, "channel", "freezing", {
        "temperature/method": "constant", "temperature/constant_value": 0.0,
        "salinity/method": "constant", "salinity/constant_value": 10.0,
        "surface/fluxes/method": "off",
        "surface/fluxes/heat/method": "constant", "surface/fluxes/heat/constant_value": -2000.0,
    }, "2005-01-03 00:00:00", ["temp"])
    tf = -0.0575 * 10.0
    tsurf = r["temp"][:, -1]
    assert tsurf.min() >= tf - 0.05, "cooled below the freezing temperature"
    assert tsurf[-1] < tf + 0.05, "did not reach the freezing temperature"


@pytest.mark.skipif(not (CASES / "plume").is_dir(), reason="needs the plume case")
def test_plume_type_without_plume_pressure(tmp_path):
    """The plume type changes the surface friction only with the plume internal pressure
    (ma-03). The flow comes from a surface slope instead (the plume pressure is off)."""
    res = {}
    for ptype in ("surface", "bottom"):
        res[ptype] = run_case(tmp_path, "plume", ptype, {
            "mimic_3d/int_pressure/type": "none",
            "mimic_3d/int_pressure/plume/type": ptype,
            "mimic_3d/ext_pressure/dpdx/constant_value": 1e-5,
        }, "2005-01-02 00:00:00", ["u", "v", "temp"])
    assert np.abs(res["bottom"]["u"]).max() > 0.01, "no flow: the test would show nothing"
    for v in res["surface"]:
        assert np.array_equal(res["surface"][v], res["bottom"][v]), v


@pytest.mark.skipif(not (CASES / "ows_papa").is_dir(), reason="needs the ows_papa case")
def test_downward_radiation_from_file(tmp_path):
    """Shortwave and longwave read from file as downward radiation: the albedo is taken from
    the shortwave, the emission of the surface from the longwave (net = as read)."""
    series = "".join(f"2011-03-{d:02d} 00:00:00 {{value}}\n" for d in range(20, 26))
    res = {}
    for kind in ("net", "downward"):
        typ = 1 if kind == "net" else 2
        res[kind] = run_case(tmp_path, "ows_papa", kind, {
            "surface/swr/method": "file", "surface/swr/file": "swr_const.dat", "surface/swr/type": typ,
            "surface/longwave_radiation/method": "file", "surface/longwave_radiation/file": "lw_const.dat",
            "surface/longwave_radiation/type": typ,
            "surface/albedo/method": "constant", "surface/albedo/constant_value": 0.1,
        }, "2011-03-22 00:00:00", ["I_0", "ql", "temp"],
            files={"swr_const.dat": series.format(value=200.0), "lw_const.dat": series.format(value=300.0)})
        for v, a in res[kind].items():
            assert np.isfinite(a).all(), f"{kind}: {v}"
    assert res["net"]["I_0"][1:] == pytest.approx(200.0)
    assert res["downward"]["I_0"][1:] == pytest.approx(0.9 * 200.0)
    # the net longwave from downward 300 W/m2 differs from 300 by the emission of the surface (~300-400 W/m2)
    assert np.abs(res["net"]["ql"][1:]) == pytest.approx(300.0)
    assert np.all(np.abs(res["downward"]["ql"][1:] - res["net"]["ql"][1:]) > 200.0)


def test_bottom_stress_not_calculated(tmp_path):
    """bottom: calc_bottom_stress: false (the host provides it): the bottom friction
    velocity stays as it is; with true it follows the flow."""
    res = {}
    for calc in (True, False):
        res[calc] = run_case(tmp_path, "channel", f"calc_{calc}", {"bottom/calc_bottom_stress": calc},
                             "2005-01-02 00:00:00", ["u_taub", "u"])
        assert np.isfinite(res[calc]["u"]).all()
    assert np.ptp(res[True]["u_taub"][1:]) > 0
    assert np.ptp(res[False]["u_taub"][1:]) == 0


@pytest.mark.skipif(not (CASES / "ows_papa").is_dir(), reason="needs the ows_papa case")
def test_fairall_rain_impact(tmp_path):
    """Fairall fluxes with rain: the sensible heat and momentum carried by rain change the
    fluxes (precip: flux_impact)."""
    res = {}
    for impact in (True, False):
        res[impact] = run_case(tmp_path, "ows_papa", f"rain_{impact}", {
            "surface/fluxes/method": "fairall",
            "surface/precip/method": "constant", "surface/precip/constant_value": 1e-6,
            "surface/precip/flux_impact": impact,
        }, "2011-03-23 00:00:00", ["qh", "tx", "temp"])
        for v, a in res[impact].items():
            assert np.isfinite(a).all(), f"flux_impact={impact}: {v}"
    assert not np.allclose(res[True]["qh"][1:], res[False]["qh"][1:])
    assert not np.allclose(res[True]["tx"][1:], res[False]["tx"][1:])


@needs("FABM")
def test_fabm_patankar_needs_ppdd(tmp_path):
    """ERGOM gives only rates (no production and destruction terms): a Patankar scheme stops
    with a message instead of running without interior processes."""
    ergom = (ROOT / "extern/fabm/testcases/fabm-gotm-ergom.yaml").read_text()
    with pytest.raises(AssertionError, match="needs production and"):
        run_case(tmp_path, "nns_annual", "ergom_patankar", {"fabm/use": True, "fabm/numerics/ode_method": "Patankar1"},
                 "1998-01-02 00:00:00", ["ergom_nit"], fabm_yaml=ergom)


def test_fatal_error_exit_code(tmp_path):
    """A fatal error in the model (here a grid file with the wrong number of layers) ends
    gotm with a non-zero exit code, so scripts and CI see it (TODO 123: `stop 'name'` gave 0)."""
    work = tmp_path / "couette"
    shutil.copytree(CASES / "couette", work)
    (work / "grid.dat").write_text("3\n0.2\n0.3\n0.5\n")
    cfg = Config.load(work / "gotm.yaml")
    cfg["grid/method"] = "file_h"
    cfg["grid/file"] = "grid.dat"
    cfg.write(work / "gotm.yaml")
    proc = subprocess.run([str(EXE)], cwd=work, capture_output=True, text=True)
    assert "number of layers" in proc.stdout + proc.stderr
    assert proc.returncode != 0
