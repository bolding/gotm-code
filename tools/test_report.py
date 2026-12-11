#!/usr/bin/env python3
"""Results of the nightly test run (tools/nightly.sh), for the Tests page of the documentation.

    python tools/test_report.py collect RUN_DIR results.json --repos CODE CASES
    python tools/test_report.py unchanged LAST_results.json --repos CODE CASES
    python tools/test_report.py mark-unchanged LAST_results.json results.json --repos CODE CASES
    python tools/test_report.py history results.json history.json [--unchanged-run]
    python tools/test_report.py prune ARCHIVE_DIR
    python tools/test_report.py prune-log nightly.log

collect reads RUN_DIR/steps.tsv (name, log, exit code, seconds per step), the logs and the
JSON reports of tools/regression.py (cases.json, previous.json, pyfortran.json) and the
pytest log, and writes results.json. unchanged exits with 0 when the code and the cases are at
the commits of the last run (the nightly job then skips the tests), with 1 otherwise.
mark-unchanged writes the last results again with the time of this check and the days since
the newest commit. history adds the run to history.json.

Retention (history.json, the archive of the runs' logs, the nightly log): every run of the
last 31 days, and of older runs the newest of each month. prune applies it to the folders
ARCHIVE_DIR/<YYYY-MM-DD_HHMM> (nightly.sh keeps each run's logs and results there),
prune-log to the sections "=== YYYY-MM-DD HH:MM UTC nightly run" of the log (31 days only).

The page is public, so every log is cleaned: the home directory, the clones' paths, /tmp
paths, the host and user name and e-mail addresses are replaced, and each log is cut to its
last lines.
"""

import argparse
import datetime
import json
import os
import platform
import re
import socket
import subprocess
import sys
from pathlib import Path

MAX_LINES = 200
KEEP_DAYS = 31  # every run of the last KEEP_DAYS days; of older runs the newest of each month


def retained(times, now=None, days=KEEP_DAYS):
    """The times (datetimes) to keep: those of the last `days` days, and of older ones the
    newest of each calendar month."""
    now = now or datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
    keep, newest = set(), {}
    for t in times:
        if now - t < datetime.timedelta(days=days):
            keep.add(t)
        else:
            m = (t.year, t.month)
            newest[m] = max(newest.get(m, t), t)
    return keep | set(newest.values())


def _parse_time(text):
    """A run's time: "2026-12-10 02:00 UTC" (history) or "2026-12-10_0200" (archive folder)."""
    for fmt in ("%Y-%m-%d %H:%M UTC", "%Y-%m-%d_%H%M", "%Y-%m-%d %H:%M"):
        try:
            return datetime.datetime.strptime(text, fmt)
        except ValueError:
            pass
    return None


def prune_archive(archive: Path, now=None):
    """Remove the run folders of archive that the retention does not keep."""
    import shutil

    runs = {t: p for p in archive.iterdir() if p.is_dir() and (t := _parse_time(p.name))}
    keep = retained(runs, now)
    for t, p in runs.items():
        if t not in keep:
            shutil.rmtree(p)
    return len(runs) - len(keep)


def prune_log(log: Path, now=None, days=KEEP_DAYS):
    """Drop the sections of the nightly log older than `days` days."""
    now = now or datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
    head = re.compile(r"^=== (\d{4}-\d\d-\d\d \d\d:\d\d) UTC nightly run")
    out, keep = [], True
    for line in log.read_text(errors="replace").splitlines(keepends=True):
        m = head.match(line)
        if m:
            keep = now - _parse_time(m.group(1)) < datetime.timedelta(days=days)
        if keep:
            out.append(line)
    log.write_text("".join(out))


def repo_info(path: Path):
    def git(*a):
        return subprocess.run(["git", "-C", str(path), *a], capture_output=True, text=True).stdout.strip()

    url = git("remote", "get-url", "origin")
    m = re.search(r"github\.com[:/]([\w.-]+/[\w.-]+?)(?:\.git)?$", url)
    return {"name": m.group(1) if m else path.name,
            "url": f"https://github.com/{m.group(1)}" if m else "",
            "branch": git("rev-parse", "--abbrev-ref", "HEAD"),
            "commit": git("rev-parse", "--short", "HEAD"), "sha": git("rev-parse", "HEAD"),
            "subject": git("log", "-1", "--format=%s"), "date": git("log", "-1", "--format=%cs"),
            "committed": git("log", "-1", "--format=%cI"),
            "local_changes": bool(git("status", "--porcelain", "--untracked-files=no"))}


def cleaner(paths):
    subs = [(str(p.resolve()), f"<{p.name}>") for p in paths]
    home = str(Path.home())
    host = socket.gethostname().split(".")[0]
    user = os.environ.get("USER") or Path.home().name

    def clean(text: str) -> str:
        for old, new in sorted(subs, key=lambda s: -len(s[0])):
            text = text.replace(old, new)
        text = text.replace(home, "<home>")
        text = re.sub(r"/tmp/[\w./-]*", "<tmp>", text)
        if host:
            text = re.sub(rf"\b{re.escape(host)}\b", "<host>", text)
        if user and len(user) > 2:
            text = re.sub(rf"\b{re.escape(user)}\b", "<user>", text)
        return re.sub(r"[\w.+-]+@[\w-]+\.[\w.]+", "<e-mail>", text)

    return clean


def tail(text: str, n=MAX_LINES):
    lines = text.rstrip().splitlines()
    if len(lines) > n:
        lines = [f"... ({len(lines) - n} earlier lines left out)"] + lines[-n:]
    return "\n".join(lines)


PYTEST = re.compile(r"^([\w/.-]+\.py)::(\S+) (PASSED|FAILED|ERROR|SKIPPED|XFAIL|XPASS)", re.M)
PYSTATE = {"PASSED": "passed", "XFAIL": "passed", "FAILED": "failed", "ERROR": "failed", "XPASS": "failed",
           "SKIPPED": "skipped"}


def load(path: Path):
    return json.loads(path.read_text()) if path.is_file() else None


def now():
    return datetime.datetime.now(datetime.timezone.utc)


def collect(run: Path, out: Path, paths):
    clean = cleaner(paths + [run.parent])
    steps = []
    for line in (run / "steps.tsv").read_text().splitlines():
        name, log, rc, seconds = line.split("\t")
        state = "skipped" if rc == "skip" else "passed" if rc == "0" else "failed"
        text = (run / log).read_text(errors="replace") if log and (run / log).is_file() else ""
        steps.append({"name": name, "state": state, "seconds": float(seconds), "log": tail(clean(text)), "items": []})
    by = {s["name"]: s for s in steps}
    compiler = ""
    if "Build" in by and by["Build"]["state"] == "passed":
        compiler = by["Build"]["log"].strip().splitlines()[-1]

    # the cases: run state and time, comparison with the previous run, Python vs Fortran
    cases = {}
    for c in load(run / "cases.json") or []:
        cases[c["case"]] = {"name": c["case"], "state": c["state"], "seconds": c["seconds"], "files": c["files"],
                            "previous": "", "python": ""}
    for key, report in (("previous", "previous.json"), ("python", "pyfortran.json")):
        for f in load(run / report) or []:
            c = cases.setdefault(f["case"], {"name": f["case"], "state": "", "seconds": "", "files": [], "previous": "", "python": ""})
            st = f["state"]
            if c[key] in ("", "identical") or st != "identical":
                c[key] = st
            if st != "identical":
                c.setdefault("details", []).extend(f"{f['file']}: {d}" for d in f.get("details", []))
    if "Test cases" in by:
        by["Test cases"]["items"] = [{"name": c["name"], "state": c["state"]} for c in cases.values() if c["state"]]
    for name, logname in (("Python tests", "python.log"), ("Python tests with STIM", "python-stim.log")):
        if name in by:
            log = (run / logname).read_text(errors="replace") if (run / logname).is_file() else ""
            by[name]["items"] = [{"name": f"{Path(m.group(1)).name}::{m.group(2)}", "state": PYSTATE[m.group(3)]}
                                 for m in PYTEST.finditer(log)]
    if "Unit tests" in by:
        log = (run / "unit.log").read_text(errors="replace") if (run / "unit.log").is_file() else ""
        names = re.findall(r"^=== (test_\w+)$", log, re.M)
        failed = set(re.findall(r"^=== (test_\w+) FAILED$", log, re.M))
        by["Unit tests"]["items"] = [{"name": n, "state": "failed" if n in failed else "passed"} for n in names]
    prev = (run / "previous_commit").read_text().strip() if (run / "previous_commit").is_file() else ""

    summary = {s: sum(x["state"] == s for x in steps) for s in ("passed", "failed", "skipped")}
    result = {
        "time": now().strftime("%Y-%m-%d %H:%M UTC"),
        "platform": f"{platform.system()} {platform.machine()}",
        "compiler": compiler,
        "python": ((run / "python_version").read_text().split() or ["?"])[-1] if (run / "python_version").is_file()
                  else platform.python_version(),
        "repositories": [repo_info(p) for p in paths],
        "previous_commit": prev,
        "summary": summary,
        "steps": steps,
        "cases": sorted(cases.values(), key=lambda c: c["name"]),
    }
    out.write_text(json.dumps(result, indent=1))
    print(f"{out}: {summary['passed']} steps passed, {summary['failed']} failed, {summary['skipped']} skipped")


def unchanged(last, paths):
    before = {r["name"]: r["sha"] for r in last.get("repositories", [])}
    infos = [repo_info(p) for p in paths]
    return not any(i["local_changes"] for i in infos) and {i["name"]: i["sha"] for i in infos} == before


def mark_unchanged(last, paths):
    newest = max(datetime.datetime.fromisoformat(repo_info(p)["committed"]) for p in paths)
    res = dict(last)
    res["checked"] = now().strftime("%Y-%m-%d %H:%M UTC")
    res["unchanged_days"] = (now() - newest).days
    res["newest_commit"] = newest.astimezone(datetime.timezone.utc).strftime("%Y-%m-%d")
    return res


def history(results, hist_path: Path, unchanged_run: bool):
    hist = load(hist_path) or []
    if unchanged_run:
        return hist  # the run of the last entry was checked again: nothing new
    code = results["repositories"][0]
    cases = results["repositories"][1] if len(results["repositories"]) > 1 else {}
    hist.insert(0, {"time": results["time"], "commit": code["commit"], "sha": code["sha"], "url": code["url"],
                    "subject": code["subject"], "cases_commit": cases.get("commit", ""),
                    "steps": {s["name"]: s["state"] for s in results["steps"]}})
    times = {e["time"]: _parse_time(e["time"]) for e in hist}
    keep = retained([t for t in times.values() if t])
    return [e for e in hist if times[e["time"]] is None or times[e["time"]] in keep]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("command", choices=["collect", "unchanged", "mark-unchanged", "history", "prune", "prune-log"])
    ap.add_argument("files", nargs="+")
    ap.add_argument("--repos", nargs="*", default=[])
    ap.add_argument("--unchanged-run", action="store_true")
    a = ap.parse_args()
    paths = [Path(p).resolve() for p in a.repos]
    if a.command == "collect":
        collect(Path(a.files[0]).resolve(), Path(a.files[1]), paths)
    elif a.command == "unchanged":
        same = unchanged(json.loads(Path(a.files[0]).read_text()), paths)
        print("code and cases unchanged since the last run" if same else "code or cases changed since the last run")
        sys.exit(0 if same else 1)
    elif a.command == "mark-unchanged":
        res = mark_unchanged(json.loads(Path(a.files[0]).read_text()), paths)
        Path(a.files[1]).write_text(json.dumps(res, indent=1))
        print(f"{a.files[1]}: not updated for {res['unchanged_days']} days")
    elif a.command == "prune":
        print(f"{a.files[0]}: {prune_archive(Path(a.files[0]))} run(s) removed")
    elif a.command == "prune-log":
        if Path(a.files[0]).is_file():
            prune_log(Path(a.files[0]))
    else:
        results = json.loads(Path(a.files[0]).read_text())
        Path(a.files[1]).write_text(json.dumps(history(results, Path(a.files[1]), a.unchanged_run), indent=1))


if __name__ == "__main__":
    main()
