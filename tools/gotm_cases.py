"""Where the test cases (a gotm-cases checkout) and the gotm executable are, for the tools
and the tests.

In this order: the environment variable GOTM_CASES, git config gotm.cases (for all
worktrees of a clone), else ../gotm-cases next to the repository. The same order as
tools/hooks/pre-push; --cases on the command line of a tool overrides all of them.
"""

import os
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def default_cases(root: Path = ROOT) -> Path:
    env = os.environ.get("GOTM_CASES")
    if env:
        return Path(env).expanduser()
    try:
        r = subprocess.run(["git", "-C", str(root), "config", "gotm.cases"],
                           capture_output=True, text=True, check=False)
        if r.returncode == 0 and r.stdout.strip():
            return Path(r.stdout.strip()).expanduser()
    except OSError:
        pass
    return root.parent / "gotm-cases"


def default_exe(root: Path = ROOT) -> Path:
    """The gotm executable: GOTM_EXE, else build/gotm (a plain build folder), else the
    executable of the first preset build (build/<preset>/gotm, standard first)."""
    env = os.environ.get("GOTM_EXE")
    if env:
        return Path(env).expanduser()
    build = root / "build"
    candidates = [build / "gotm", build / "standard" / "gotm"]
    candidates += sorted(build.glob("*/gotm")) if build.is_dir() else []
    for exe in candidates:
        if exe.is_file():
            return exe
    return build / "gotm"
