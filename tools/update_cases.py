#!/usr/bin/env python3
"""Update the configurations of the test cases (gotm-cases) with GOTM's update tool.

After a change of the configuration format with its step in python/gotm/update.py,
this converts every gotm*.yaml of a gotm-cases checkout, the same way users update
their setups (`gotm-py update`). Files that need no change are left alone. With --gotm,
the converted files are rewritten by that executable, so they keep the comments and
defaults the test cases have. With --branch, the changes are committed on a new branch
of gotm-cases (name it as the branch of the code: the same name in both repositories,
see the developers page):

    python tools/update_cases.py --cases ../gotm-cases --gotm build/gotm --branch fix/my-change

Then push the branch of gotm-cases and open its pull request together with the code's.
"""

import argparse
import importlib.util
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from gotm_cases import default_cases  # noqa: E402


def _update_module():
    spec = importlib.util.spec_from_file_location("gotm_update", ROOT / "python" / "gotm" / "update.py")
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main(argv=None):
    p = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    p.add_argument("--cases", default=str(default_cases()), help="gotm-cases checkout (default: $GOTM_CASES, git config gotm.cases, else ../gotm-cases)")
    p.add_argument("--gotm", metavar="EXE", help="rewrite converted files with this executable (comments, defaults)")
    p.add_argument("--detail", choices=("minimal", "default", "full"), default="default",
                   help="with --gotm: settings to include (default: default)")
    p.add_argument("--branch", help="commit the changes on this new branch of gotm-cases")
    args = p.parse_args(argv)

    update = _update_module()
    cases = Path(args.cases)
    gotm = None
    if args.gotm:
        exe = Path(args.gotm)
        gotm = str(exe.resolve()) if exe.parent != Path(".") or exe.exists() else args.gotm
    changed, checks, failed = [], [], []
    for f in sorted(cases.glob("*/gotm*.yaml")):
        data = update.load(f)
        notes = []
        new, _ = update.update(data, notes)
        checks += [f"{f.relative_to(cases)}: {n}" for n in notes]
        if new == data:
            continue
        if update.update_file(f, gotm=gotm, detail=args.detail, log=lambda msg: print("  " + msg)):
            changed.append(f)
        else:
            failed.append(f)
    print(f"{len(changed)} file(s) updated" + (f", {len(failed)} failed" if failed else ""))
    for c in checks:
        print("CHECK " + c)
    if failed or checks:
        print("Resolve these by hand before committing.")
    if args.branch and changed and not failed:
        git = ["git", "-C", str(cases)]
        subprocess.run(git + ["switch", "-c", args.branch], check=True)
        subprocess.run(git + ["add"] + [str(f.relative_to(cases)) for f in changed], check=True)
        subprocess.run(git + ["commit", "-m", "Configurations updated with gotm-py update\n\n"
                              "Converted by tools/update_cases.py of GOTM (python/gotm/update.py)."], check=True)
        print(f"Committed on branch {args.branch} of {cases}: push it and open its pull request.")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
