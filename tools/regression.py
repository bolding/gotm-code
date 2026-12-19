#!/usr/bin/env python
"""Run the GOTM test cases and compare their output.

Run all cases of a gotm-cases checkout with a given driver and store the
NetCDF output under OUTDIR/<case>/:

    python tools/regression.py run --cases ../gotm-cases --exe build/gotm OUTDIR

The driver can also be the Python front end (``--python``), which runs
``python -m gotm run`` in each case directory.

Compare two such output trees (exit code 1 if anything differs):

    python tools/regression.py compare REFDIR NEWDIR [--rtol 0]

With the default ``--rtol 0`` the comparison is bit for bit.

Both commands take ``--report FILE``: the result per case (run) or per file (compare) as
JSON, for the nightly test page (tools/nightly.sh, tools/test_report.py).
"""

import argparse
import concurrent.futures
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import numpy as np

from gotm_cases import default_cases, default_exe

SKIP_DIRS = {".git", ".github", "extern", "scripts", "build"}


def find_cases(cases_dir: Path, selected=None, skip=()):
    cases = sorted(
        p.name
        for p in cases_dir.iterdir()
        if p.is_dir() and p.name not in SKIP_DIRS and p.name not in skip and (p / "gotm.yaml").exists()
    )
    if selected:
        unknown = set(selected) - set(cases)
        if unknown:
            sys.exit(f"Unknown case(s): {', '.join(sorted(unknown))}")
        cases = [c for c in cases if c in selected]
    return cases


def run_case(case: str, cases_dir: Path, outdir: Path, command, keep_work: bool):
    work = Path(tempfile.mkdtemp(prefix=f"gotm-{case}-"))
    shutil.copytree(cases_dir / case, work, dirs_exist_ok=True)
    before = {p.name for p in work.glob("*.nc")}
    t0 = time.perf_counter()
    with open(work / "gotm.log", "w") as log:
        proc = subprocess.run(command, cwd=work, stdout=log, stderr=subprocess.STDOUT)
    elapsed = time.perf_counter() - t0
    dest = outdir / case
    dest.mkdir(parents=True, exist_ok=True)
    shutil.copy(work / "gotm.log", dest / "gotm.log")
    produced = sorted(p for p in work.glob("*.nc") if p.name not in before and p.name != "restart.nc")
    for p in produced:
        shutil.copy(p, dest / p.name)
    if not keep_work:
        shutil.rmtree(work)
    return case, proc.returncode, elapsed, [p.name for p in produced]


def cmd_run(args):
    cases_dir = Path(args.cases).resolve()
    outdir = Path(args.outdir).resolve()
    if args.python_io:
        command = [sys.executable, "-m", "gotm", "run", "--python-io"]
    elif args.python:
        command = [sys.executable, "-m", "gotm", "run"]
    else:
        command = [str(Path(args.exe).resolve())]
    cases = find_cases(cases_dir, args.case, args.skip or ())
    print(f"Running {len(cases)} case(s) with: {' '.join(command)}")
    failed = []
    report = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = [pool.submit(run_case, c, cases_dir, outdir, command, args.keep_work) for c in cases]
        for f in concurrent.futures.as_completed(futures):
            case, rc, elapsed, files = f.result()
            status = "ok" if rc == 0 and files else f"FAILED (exit code {rc})"
            print(f"  {case:16s} {elapsed:7.2f} s  {status}  {' '.join(files)}")
            report.append({"case": case, "state": "passed" if status == "ok" else "failed",
                           "seconds": round(elapsed, 2), "exit_code": rc, "files": files})
            if status != "ok":
                failed.append(case)
    if args.report:
        Path(args.report).write_text(json.dumps(sorted(report, key=lambda x: x["case"]), indent=1))
    if failed:
        print(f"{len(failed)} case(s) failed: {', '.join(sorted(failed))}")
        return 1
    return 0


def compare_files(ref: Path, new: Path, rtol: float, atol: float):
    import netCDF4

    problems = []
    with netCDF4.Dataset(ref) as a, netCDF4.Dataset(new) as b:
        for name in sorted(set(a.variables) | set(b.variables)):
            if name not in b.variables:
                problems.append(f"{name}: missing in new output")
                continue
            if name not in a.variables:
                problems.append(f"{name}: not in reference output")
                continue
            va, vb = a.variables[name], b.variables[name]
            va.set_auto_mask(False)
            vb.set_auto_mask(False)
            if va.shape != vb.shape:
                problems.append(f"{name}: shape {va.shape} vs {vb.shape}")
                continue
            xa, xb = va[...], vb[...]
            if xa.dtype.kind not in "fiu":
                if not np.array_equal(xa, xb):
                    problems.append(f"{name}: values differ")
                continue
            if rtol == 0 and atol == 0:
                same = np.array_equal(xa, xb, equal_nan=True)
            else:
                same = np.allclose(xa, xb, rtol=rtol, atol=atol, equal_nan=True)
            if not same:
                diff = np.abs(xa.astype(float) - xb.astype(float))
                problems.append(f"{name}: max abs diff {np.nanmax(diff):.3e}")
    return problems


def invalid_reference(path: Path):
    """Names of model state variables that are mostly NaN in a reference file (a run
    that blew up: comparing NaN with NaN proves nothing)."""
    import netCDF4

    bad = []
    with netCDF4.Dataset(path) as nc:
        for name in ("temp", "salt", "u", "v"):
            if name in nc.variables:
                x = np.ma.filled(nc.variables[name][...].astype(float), np.nan)
                if x.size and np.isnan(x).mean() > 0.5:
                    bad.append(name)
    return bad


def cmd_compare(args):
    ref, new = Path(args.ref), Path(args.new)
    nfail = 0
    ncomp = 0
    report = []
    for refcase in sorted(p for p in ref.iterdir() if p.is_dir()):
        if args.case and refcase.name not in args.case:
            continue
        for reffile in sorted(refcase.glob("*.nc")):
            newfile = new / refcase.name / reffile.name
            label = f"{refcase.name}/{reffile.name}"
            ncomp += 1
            if not newfile.exists():
                print(f"  {label}: MISSING")
                nfail += 1
                report.append({"case": refcase.name, "file": reffile.name, "state": "missing", "details": []})
                continue
            invalid = invalid_reference(reffile)
            if invalid:
                print(f"  {label}: WARNING: the reference run blew up ({', '.join(invalid)} mostly NaN)")
            problems = compare_files(reffile, newfile, args.rtol, args.atol)
            report.append({"case": refcase.name, "file": reffile.name,
                           "state": "differs" if problems else "identical",
                           "details": problems[: args.max_report], "reference_blew_up": invalid})
            if problems:
                nfail += 1
                print(f"  {label}: {len(problems)} variable(s) differ")
                for p in problems[: args.max_report]:
                    print(f"      {p}")
            elif args.verbose:
                print(f"  {label}: identical")
    kind = "bit-identical" if args.rtol == 0 and args.atol == 0 else f"within rtol={args.rtol}, atol={args.atol}"
    print(f"{ncomp - nfail}/{ncomp} file(s) {kind}")
    if args.report:
        Path(args.report).write_text(json.dumps(report, indent=1))
    return 1 if nfail else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    p = sub.add_parser("run", help="run cases and collect output")
    p.add_argument("outdir")
    p.add_argument("--cases", default=str(default_cases()),
                   help="gotm-cases checkout (default: $GOTM_CASES, git config gotm.cases, else ../gotm-cases)")
    p.add_argument("--exe", default=str(default_exe()))
    p.add_argument("--python", action="store_true", help="use the Python driver (python -m gotm run)")
    p.add_argument("--python-io", action="store_true",
                   help="use the Python road (python -m gotm run --python-io: Python input and output)")
    p.add_argument("--case", action="append", help="run only this case (repeatable)")
    p.add_argument("--skip", action="append", help="skip this case (repeatable), e.g. resolute without STIM")
    p.add_argument("-j", "--jobs", type=int, default=os.cpu_count())
    p.add_argument("--keep-work", action="store_true")
    p.add_argument("--report", help="write the result per case as JSON to this file")
    p.set_defaults(func=cmd_run)

    p = sub.add_parser("compare", help="compare two output trees")
    p.add_argument("ref")
    p.add_argument("new")
    p.add_argument("--rtol", type=float, default=0.0)
    p.add_argument("--atol", type=float, default=0.0)
    p.add_argument("--case", action="append")
    p.add_argument("--max-report", type=int, default=10)
    p.add_argument("-v", "--verbose", action="store_true")
    p.add_argument("--report", help="write the result per file as JSON to this file")
    p.set_defaults(func=cmd_compare)

    args = parser.parse_args()
    sys.exit(args.func(args))


if __name__ == "__main__":
    main()
