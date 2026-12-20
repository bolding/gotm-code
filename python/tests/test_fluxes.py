"""Input sources (inputs provided from memory) and fluxes for a given SST."""

import shutil

import pytest

from test_simulation import CASES, run_python

pytestmark = pytest.mark.skipif(not (CASES / "ows_papa").is_dir(), reason="needs gotm-cases")

SETUP = """
import numpy as np, gotm
from gotm.input import InputSource

def cfg():
    c = gotm.Config.load("gotm.yaml")
    c["time/stop"] = "2011-03-26 00:00:00"
    c["surface/sst/method"] = "constant"   # not from file: the model SST in the output
    return c

class Record(gotm.Component):
    def __init__(self):
        self.rows = []
    def after_surface(self, sim):
        self.rows.append([sim["sst"][0], sim["qh"][0], sim["qe"][0], sim["ql"][0], sim["tx"][0], sim["ty"][0]])
"""


@pytest.fixture
def papa(tmp_path):
    work = tmp_path / "ows_papa"
    shutil.copytree(CASES / "ows_papa", work)
    return work


def test_input_source_equals_constant(papa):
    out = run_python(SETUP + """
class Wind(InputSource):
    def values(self, jul, secs, names, z):
        return {n: 7.5 for n in names}

def run(c, sources=None):
    rec = Record()
    sim = gotm.Simulation(c, python_io=True, components=[rec], input_sources=sources, config_file_name="c.yaml")
    sim.run(progress=False)
    return np.array(rec.rows)

c1 = cfg()
for v in ("u10", "v10"):
    c1[f"surface/{v}/method"] = "constant"
    c1[f"surface/{v}/constant_value"] = 7.5
a = run(c1)
c2 = cfg()
for v in ("u10", "v10"):
    c2[f"surface/{v}/file"] = "wind"
b = run(c2, {"wind": Wind()})
assert np.array_equal(a, b)
print("> ok")
""", papa)
    assert out == ["ok"]


def test_fluxes_for_sst(papa):
    out = run_python(SETUP + """
class Fluxes(gotm.Component):
    def __init__(self, ssts):
        self.ssts, self.rows = ssts, []
    def after_prepare(self, sim):
        k = sim.n - sim.first_step
        f = sim.fluxes_for_sst(self.ssts[k] if self.ssts is not None else 10.0)
        self.rows.append([f["sensible"], f["latent"], f["longwave"], f["taux"], f["tauy"]])

def run(fluxes):
    rec = Record()
    comps = [rec] + ([fluxes] if fluxes else [])
    sim = gotm.Simulation(cfg(), python_io=True, components=comps, config_file_name="c.yaml")
    sim.run(progress=False)
    return np.array(rec.rows)

ref = run(None)
# 1. computing fluxes for another SST does not change the model
assert np.array_equal(run(Fluxes(None)), ref)
# 2. for the model's own SST, the fluxes are those GOTM computes in the surface stage
f = Fluxes(ref[:, 0])
again = run(f)
assert np.array_equal(again, ref)
rows = np.array(f.rows)
rho0 = float(cfg().get("equation_of_state/rho0", 1027.0))
rows[:, 3:] = rows[:, 3:] / rho0   # GOTM's tx, ty are divided by rho0 in the surface stage
assert np.array_equal(rows, ref[:, 1:])
print("> ok")
""", papa)
    assert out == ["ok"]


def test_fluxes_for_sst_downward_longwave(papa):
    """Downward longwave from a file (here from memory, changing every step): right after
    the prepare stage the fluxes for the model's SST are those of the surface stage. The
    longwave of the previous step was used (ql_net not reset; gotm-ensemble 2026-12-20)."""
    out = run_python(SETUP + """
class Downward(InputSource):
    def values(self, jul, secs, names, z):
        return {n: 300.0 + 40.0 * np.sin(2 * np.pi * secs / 86400.0) for n in names}

class Fluxes(gotm.Component):
    def __init__(self, ssts):
        self.ssts, self.rows = ssts, []
    def after_prepare(self, sim):
        k = sim.n - sim.first_step
        self.rows.append(sim.fluxes_for_sst(self.ssts[k])["longwave"])

def run(fluxes):
    c = cfg()
    c["surface/longwave_radiation/method"] = "file"
    c["surface/longwave_radiation/file"] = "lwd"
    c["surface/longwave_radiation/type"] = 2
    rec = Record()
    comps = [rec] + ([fluxes] if fluxes else [])
    sim = gotm.Simulation(c, python_io=True, components=comps, input_sources={"lwd": Downward()},
                          config_file_name="c.yaml")
    sim.run(progress=False)
    return np.array(rec.rows)

ref = run(None)
f = Fluxes(ref[:, 0])
assert np.array_equal(run(f), ref)
assert np.array_equal(np.array(f.rows), ref[:, 3]), np.abs(np.array(f.rows) - ref[:, 3]).max()
print("> ok")
""", papa)
    assert out == ["ok"]
