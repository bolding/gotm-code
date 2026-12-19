"""Command-line options of the tests: where the test cases and the executable are.

    pytest --cases /path/to/gotm-cases --exe build/standard/gotm

--cases: the gotm-cases checkout (default: $GOTM_CASES, git config gotm.cases, else
../gotm-cases next to the repository; tools/gotm_cases.py). --exe: the Fortran executable
for the comparisons (default: $GOTM_EXE, else build/gotm). Both are passed on to the test
modules, and to the simulations they start, as GOTM_CASES and GOTM_EXE.
"""

import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from gotm_cases import default_cases, default_exe  # noqa: E402


def pytest_addoption(parser):
    group = parser.getgroup("gotm")
    group.addoption("--cases", metavar="DIR",
                    help="gotm-cases checkout (default: $GOTM_CASES, git config gotm.cases, else ../gotm-cases)")
    group.addoption("--exe", metavar="EXE", help="the gotm executable (default: $GOTM_EXE, else build/gotm)")


def pytest_configure(config):
    cases = config.getoption("--cases")
    if cases:
        os.environ["GOTM_CASES"] = str(Path(cases).expanduser().resolve())
    elif not os.environ.get("GOTM_CASES"):
        os.environ["GOTM_CASES"] = str(default_cases(ROOT))
    exe = config.getoption("--exe")
    if exe:
        os.environ["GOTM_EXE"] = str(Path(exe).expanduser().resolve())
    elif not os.environ.get("GOTM_EXE"):
        os.environ["GOTM_EXE"] = str(default_exe(ROOT))


def pytest_report_header(config):
    return f"gotm-cases: {os.environ['GOTM_CASES']}  executable: {os.environ['GOTM_EXE']}"
