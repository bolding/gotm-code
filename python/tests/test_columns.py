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

# latitude, longitude, depth, wind scale factor (an input setting: may differ per column)
VARIANTS = [(50.0, -145.0, 150.0, 1.0), (55.0, -140.0, 120.0, 1.0), (45.0, -150.0, 80.0, 1.2)]

CONFIGS = """
import gotm
def configs():
    out = []
    for lat, lon, depth, wind in %r:
        c = gotm.Config.load("gotm.yaml")
        c["time/stop"] = "2011-03-31 00:00:00"
        c["location/latitude"] = lat
        c["location/longitude"] = lon
        c["location/depth"] = depth
        c["surface/u10/scale_factor"] = wind
        c["surface/v10/scale_factor"] = wind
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
