"""Several columns in one process (gotm.Columns).

Each column must give exactly the result of a single simulation with the same
configuration. Model runs go in subprocesses (GOTM's state is per process).
"""

import shutil

import numpy as np
import pytest

from gotm import Config
from gotm.columns import check_shared_settings
from test_simulation import CASES, run_python

papa = pytest.mark.skipif(not (CASES / "ows_papa").is_dir(), reason="needs gotm-cases")

# latitude, longitude, depth, wind scale factor, air temperature offset (input settings:
# may differ per column). The offset gives the third column another air density and
# humidity from the start: the initial record shows whether these are per column.
VARIANTS = [(50.0, -145.0, 150.0, 1.0, 0.0), (55.0, -140.0, 120.0, 1.0, 0.0), (45.0, -150.0, 80.0, 1.2, 2.0)]

CONFIGS = """
import gotm
def configs():
    out = []
    for lat, lon, depth, wind, dt_air in %r:
        c = gotm.Config.load("gotm.yaml")
        c["time/stop"] = "2011-03-31 00:00:00"
        c["location/latitude"] = lat
        c["location/longitude"] = lon
        c["location/depth"] = depth
        c["surface/u10/scale_factor"] = wind
        c["surface/v10/scale_factor"] = wind
        c["surface/airt/offset"] = dt_air
        out.append(c)
    return out
""" % (VARIANTS,)


@papa
def test_columns_bit_identical(tmp_path):
    netCDF4 = pytest.importorskip("netCDF4")
    work = tmp_path / "ows_papa"
    shutil.copytree(CASES / "ows_papa", work)
    for i in range(len(VARIANTS)):
        run_python(CONFIGS + f"""
gotm.Simulation(configs()[{i}], python_io=True, output_id="_single{i}",
                config_file_name="single{i}.yaml").run(progress=False)
""", work)
    run_python(CONFIGS + """
cols = gotm.Columns(configs(), output_ids=["_col%d" % i for i in range(len(configs()))])
assert len(cols) == 3
cols.run(progress=False)
""", work)
    stems = [p.name[: -len("_single0.nc")] for p in work.glob("*_single0.nc")]
    assert stems
    for stem in stems:
        finals = []
        for i in range(len(VARIANTS)):
            with netCDF4.Dataset(work / f"{stem}_single{i}.nc") as a, netCDF4.Dataset(work / f"{stem}_col{i}.nc") as b:
                for v in a.variables:
                    x = np.ma.filled(a[v][:], np.nan)
                    y = np.ma.filled(b[v][:], np.nan)
                    assert np.array_equal(x, y, equal_nan=True), f"column {i}: {v} differs"
                finals.append(np.array(b["temp"][-1]))
        # the columns are really different
        assert not np.array_equal(finals[0], finals[1])
        assert not np.array_equal(finals[0], finals[2])


def test_shared_settings_checked():
    a = Config({"location": {"latitude": 50.0}, "turbulence": {"turb_method": "second_order"},
                "surface": {"u10": {"method": "file", "file": "a.dat", "column": 1}}})
    b = Config({"location": {"latitude": 60.0}, "turbulence": {"turb_method": "second_order"},
                "surface": {"u10": {"method": "file", "file": "b.dat", "column": 2}}})
    check_shared_settings([a, b])  # location and input settings may differ
    c = Config({"location": {"latitude": 50.0}, "turbulence": {"turb_method": "first_order"},
                "surface": {"u10": {"method": "file", "file": "a.dat", "column": 1}}})
    with pytest.raises(ValueError, match="turbulence/turb_method"):
        check_shared_settings([a, c])


@pytest.mark.skipif(not (CASES / "couette").is_dir(), reason="needs gotm-cases")
def test_simulation_after_columns(tmp_path):
    work = tmp_path / "couette"
    shutil.copytree(CASES / "couette", work)
    code = """
import gotm
def cfg():
    c = gotm.Config.load("gotm.yaml")
    c["time/stop"] = "2005-01-01 03:00:00"
    return c
"""
    out = run_python(code + """
import numpy as np
cols = gotm.Columns([cfg(), cfg()], output=False)
cols.start()
while cols.advance():
    pass
t = [c["temp"].copy() for c in cols]
cols.finish()
assert np.array_equal(t[0], t[1])
sim = gotm.Simulation(cfg(), python_io=True, config_file_name="b.yaml", output_id="_after")
sim.start()
while sim.advance():
    pass
assert np.array_equal(sim["temp"], t[0])
sim.finish()
print("> ok")
""", work)
    assert out == ["ok"]


@papa
def test_gather_scatter(tmp_path):
    """All columns as (nlev+1, 1, ncols) arrays (MBW's layout), and back."""
    work = tmp_path / "ows_papa"
    shutil.copytree(CASES / "ows_papa", work)
    run_python(CONFIGS + """
import numpy as np
cols = gotm.Columns(configs(), output=False)
cols.start()
for _ in range(24):
    cols.advance()
n = len(cols)
temp = cols.gather("temp")
nlev1 = cols[0].fields["temp"].values.size
assert temp.shape == (nlev1, 1, n) and temp.flags.c_contiguous
for c in cols:
    assert np.array_equal(temp[:, 0, c.index], c["temp"])
assert not np.array_equal(temp[:, 0, 0], temp[:, 0, 2])
# a scalar
u_taus = cols.gather("u_taus")
assert u_taus.shape == (1, n)
assert [u_taus[0, c.index] for c in cols] == [c.fields["u_taus"].value for c in cols]
# back into the columns (GOTM's memory), and the run goes on with it
temp[1:, 0, 1] += 0.5
cols.scatter("temp", temp)
assert np.array_equal(cols[1]["temp"], temp[:, 0, 1])
out = np.empty_like(temp)
assert cols.gather("temp", out=out) is out and np.array_equal(out, temp)
try:
    cols.scatter("temp", temp[:, :, :2])
except ValueError:
    pass
else:
    raise AssertionError("shape not checked")
cols.advance()
cols.finish()
""", work)


def _has_stim():
    from gotm import _gotm

    return _gotm.features()["stim"]


# resolute (Winton ice model): location, depth and initial ice thickness per column
ICE_VARIANTS = [(75.0, -95.0, 100.0, 1.0), (74.0, -94.0, 80.0, 0.5), (76.0, -96.0, 120.0, 1.5)]

ICE_CONFIGS = """
import gotm
def configs():
    out = []
    for lat, lon, depth, hice in %r:
        c = gotm.Config.load("gotm.yaml")
        c["time/stop"] = "1990-04-01 00:00:00"
        c["location/latitude"] = lat
        c["location/longitude"] = lon
        c["location/depth"] = depth
        c["surface/ice/H"] = hice
        out.append(c)
    return out
""" % (ICE_VARIANTS,)


@pytest.mark.skipif(not (CASES / "resolute").is_dir(), reason="needs gotm-cases")
def test_columns_with_ice_bit_identical(tmp_path):
    """Several columns with STIM (each column its own ice state) give the results of
    single simulations."""
    if not _has_stim():
        pytest.skip("GOTM built without STIM")
    netCDF4 = pytest.importorskip("netCDF4")
    work = tmp_path / "resolute"
    shutil.copytree(CASES / "resolute", work)
    for i in range(len(ICE_VARIANTS)):
        run_python(ICE_CONFIGS + f"""
gotm.Simulation(configs()[{i}], python_io=True, output_id="_single{i}",
                config_file_name="single{i}.yaml").run(progress=False)
""", work)
    run_python(ICE_CONFIGS + """
cols = gotm.Columns(configs(), output_ids=["_col%d" % i for i in range(len(configs()))])
cols.run(progress=False)
""", work)
    stems = [p.name[: -len("_single0.nc")] for p in work.glob("*_single0.nc")]
    assert stems
    hice = []
    for stem in stems:
        for i in range(len(ICE_VARIANTS)):
            with netCDF4.Dataset(work / f"{stem}_single{i}.nc") as a, netCDF4.Dataset(work / f"{stem}_col{i}.nc") as b:
                for v in a.variables:
                    x = np.ma.filled(a[v][:], np.nan)
                    y = np.ma.filled(b[v][:], np.nan)
                    assert np.array_equal(x, y, equal_nan=True), f"{stem}, column {i}: {v} differs"
                if "Hice" in b.variables:
                    hice.append(np.array(b["Hice"][:]))
    # the columns' ice really differs
    assert len(hice) >= 3
    assert not np.array_equal(hice[0], hice[1])
    assert not np.array_equal(hice[0], hice[2])
