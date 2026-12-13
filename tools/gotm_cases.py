"""Where the test cases (a gotm-cases checkout) are, for the tools and the tests.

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
