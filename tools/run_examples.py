#!/usr/bin/env python3
"""Run the example scripts (the tutorials) in python/examples, as CI does.

Each script names the test case it runs in with a line ``# gotm-case: <name>``.
The case directory is copied from the gotm-cases checkout to a scratch directory, the
script runs there (figures are not shown: MPLBACKEND=Agg), and its notebook is made
with tools/py2ipynb.py, to check that both work.

    python tools/run_examples.py --cases ../gotm-cases [script ...]
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from gotm_cases import default_cases  # noqa: E402
CASE = re.compile(r"^# gotm-case:\s*(\S+)\s*$", re.M)


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--cases", default=str(default_cases()),
                   help="gotm-cases checkout (default: $GOTM_CASES, git config gotm.cases, else ../gotm-cases)")
    p.add_argument("scripts", nargs="*", help="default: all of python/examples/*.py")
    args = p.parse_args()
    scripts = [Path(s).resolve() for s in args.scripts] or sorted((ROOT / "python" / "examples").glob("*.py"))
    env = dict(os.environ, MPLBACKEND="Agg")
    failed = []
    for script in scripts:
        m = CASE.search(script.read_text())
        if not m:
            print(f"{script.name}: no '# gotm-case:' line", file=sys.stderr)
            failed.append(script.name)
            continue
        with tempfile.TemporaryDirectory() as tmp:
            work = Path(tmp) / m.group(1)
            shutil.copytree(Path(args.cases) / m.group(1), work)
            print(f"== {script.name} in {m.group(1)}", flush=True)
            r = subprocess.run([sys.executable, str(script)], cwd=work, env=env)
            nb = subprocess.run([sys.executable, str(ROOT / "tools" / "py2ipynb.py"), str(script),
                                 str(work / script.with_suffix(".ipynb").name)])
            if r.returncode or nb.returncode:
                failed.append(script.name)
    if failed:
        sys.exit(f"failed: {', '.join(failed)}")


if __name__ == "__main__":
    main()
