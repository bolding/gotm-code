"""gotm.nml2yaml: GOTM's turbulence namelist as the turbulence section of a gotm.yaml."""

import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest
import yaml

from gotm import nml2yaml

CASES = Path(os.environ.get("GOTM_CASES", Path(__file__).parents[3] / "gotm-cases"))

NML = """!-------------------------------------------------------------------------------
! gotmturb.nml (GOTM 6 style) -- \xe9 is Latin-1
!-------------------------------------------------------------------------------
 &turbulence
  turb_method=     2,
  tke_method=      2,
  len_scale_method=8,
  stab_method=     3,
 /
 &bc
  k_ubc=           1,
  k_lbc=           1,
  kb_ubc=          1,
  kb_lbc=          1,
  psi_ubc=         1,
  psi_lbc=         1,
  ubc_type=        1,
  lbc_type=        1,
 /
 &turb_param
  cm0_fix=         0.5477,
  Prandtl0_fix=    0.74,
  cw=              100.,
  compute_kappa=   .false.,
  kappa=           0.4,
  compute_c3=      .true.,
  ri_st=           0.25,
  length_lim=      .true.,
  galp=            0.27,
  const_num=       5.e-4,
  const_nuh=       5.d-4,
  k_min=           1.0e-10,
  eps_min=         1.0e-12,
  kb_min=          1.0e-10,
  epsb_min=        1.0e-14,
 /
 &keps
  ce1=             1.44,
  ce2=             1.92,
  ce3minus=        -0.4,
  ce3plus=         1.0,
  sig_k=           1.0,
  sig_e=           1.3,
  sig_peps=        .false.,
 /
 &my
  e1=              1.8,
  e2=              1.33,
  e3=              1.8,
  sq=              0.2,
  sl=              0.2,
  my_length=       3,
  new_constr=      .false.,
 /
 &scnd
  scnd_method=     2,
  kb_method=       1,
  epsb_method=     1,
  scnd_coeff=      5,
 /
 &iw
  iw_model=        0,
  alpha=           0.0,
  klimiw=          1e-6,
  rich_cr=         0.7,
  numiw=           1.e-4,
  nuhiw=           5.e-5,
  numshear=        5.e-3,
 /
"""


def test_convert():
    t, dropped = nml2yaml.convert(NML)
    assert t["turb_method"] == 2 and t["len_scale_method"] == 8
    assert t["turb_param"]["Ri_st"] == 0.25  # case as in the YAML configuration
    assert t["turb_param"]["const_nuh"] == 5e-4  # Fortran d exponent
    assert t["turb_param"]["compute_c3"] is True
    assert t["keps"]["sig_peps"] is False
    assert t["my"]["length"] == 3 and t["scnd"]["method"] == 2
    assert t["iw"] == {"method": 0, "alpha": 0.0, "klim": 1e-6, "rich_cr": 0.7, "num": 1e-4, "nuh": 5e-5,
                       "numshear": 5e-3}
    assert sorted(dropped) == ["bc.kb_lbc", "bc.kb_ubc", "my.new_constr"]


def test_unknown_settings_stop():
    with pytest.raises(ValueError, match="ce9"):
        nml2yaml.convert("&keps\n ce9=1.0\n/\n")
    with pytest.raises(ValueError, match="&nonsense"):
        nml2yaml.convert("&nonsense\n a=1\n/\n")


def test_cli_and_result_loads(tmp_path):
    nml = tmp_path / "gotmturb.nml"
    nml.write_bytes(NML.encode("latin-1"))
    out = tmp_path / "turbulence.yaml"
    subprocess.run([sys.executable, "-m", "gotm", "nml2yaml", str(nml), "-o", str(out)], check=True)
    assert yaml.safe_load(out.read_text())["turbulence"]["stab_method"] == 3
    # GOTM accepts it: first order (no kb, epsb in the state), and the namelist is refused
    code = ("import sys; from gotm.turbulence import Turbulence; "
            "tm = Turbulence(10, 1, sys.argv[1]); print(','.join(tm.state_names)); "
            "Turbulence(10, 1, sys.argv[2])")
    r = subprocess.run([sys.executable, "-c", code, str(out), str(nml)], capture_output=True, text=True)
    assert r.stdout.strip() == "tke,eps,L,num,nuh", r.stdout + r.stderr
    assert "gotm-py nml2yaml" in r.stderr


@pytest.mark.skipif(not (CASES / "couette").is_dir(), reason="needs gotm-cases")
def test_known_settings_are_gotms(tmp_path):
    """KNOWN lists exactly the settings of GOTM's full turbulence configuration."""
    shutil.copytree(CASES / "couette", tmp_path / "c")
    subprocess.run([sys.executable, "-m", "gotm", "run", "gotm.yaml", "--write_yaml", "full.yaml", "--detail", "full"],
                   cwd=tmp_path / "c", check=True, capture_output=True)
    full = yaml.safe_load((tmp_path / "c" / "full.yaml").read_text())["turbulence"]
    gotm = {"turbulence": [k for k, v in full.items() if not isinstance(v, dict)]}
    gotm.update({k: list(v) for k, v in full.items() if isinstance(v, dict) and k != "epsprof"})
    assert gotm == nml2yaml.KNOWN
