#!/usr/bin/env python3
"""Write the Tests page of the documentation (Markdown, MyST) from the nightly results.

    python tools/tests_page.py [results.json [history.json]] > docs/source/tests.md

results.json and history.json are written by tools/nightly.sh (tools/test_report.py) and kept
in the branch "nightly" of the repository; docs/Makefile takes them from docs/_nightly/. Without
results the page says that no run has been published yet.
"""

import html
import json
import sys
from pathlib import Path

MARK = {"passed": "passed", "failed": "**FAILED**", "skipped": "skipped", "": "",
        "identical": "identical", "differs": "**differs**", "missing": "**missing**"}
SYMBOL = {"passed": "✓", "failed": "✗", "skipped": "–"}


def commit_link(r):
    if r.get("url") and r.get("sha"):
        return f"[`{r['commit']}`]({r['url']}/commit/{r['sha']})"
    return f"`{r.get('commit', '')}`"


def page(res, hist):
    out = ["# Tests", ""]
    if not res:
        return "\n".join(out + ["No nightly test run has been published yet."]) + "\n"
    s = res["summary"]
    ok = s["failed"] == 0
    if res.get("checked"):
        d = res["unchanged_days"]
        since = "less than a day" if d < 1 else f"{d} day{'s' if d != 1 else ''}"
        out += [f"**Code not updated for {since}** (newest commit {res['newest_commit']}; last checked "
                f"{res['checked']}). The tests were not run again; the results below are from {res['time']}.", ""]
    out += [f"**{'All tests passed' if ok else 'Some tests failed'}**: {s['passed']} steps passed, "
            f"{s['failed']} failed, {s['skipped']} skipped ({res['time']}; {res['platform']}, "
            f"{res.get('compiler') or 'compiler unknown'}, Python {res['python']}).", "",
            "Every night GOTM is built with all options (FABM, CVMix, STIM) from the newest commits on "
            "GitHub, and the tests below are run (`tools/nightly.sh`). If nothing has changed since the "
            "last run, the tests are not run again. Logs are shortened, and local paths are replaced by "
            "names such as `<code>`.", "",
            "## Code tested", "",
            "| Repository | Branch | Commit |", "|---|---|---|"]
    for r in res["repositories"]:
        name = f"[{r['name']}]({r['url']})" if r.get("url") else r["name"]
        out.append(f"| {name} | {r['branch']} | {commit_link(r)} {html.escape(r['subject'])} "
                   f"({r['date']}){' **+ local changes**' if r.get('local_changes') else ''} |")
    out += ["", "## Steps", "", "| Step | Result | Time (s) | Details |", "|---|---|---:|---|"]
    for i, st in enumerate(res["steps"]):
        items = st.get("items") or []
        nfail = sum(x["state"] == "failed" for x in items)
        detail = f"{len(items)} tests" + (f", {nfail} failed" if nfail else "") if items else ""
        link = f'<a href="#log-{i}">{html.escape(st["name"])}</a>'
        out.append(f"| {link} | {MARK[st['state']]} | {st['seconds']:.0f} | {detail} |")
    if res.get("cases"):
        prev = res.get("previous_commit")
        out += ["", "## Test cases", "",
                "Each case of gotm-cases with the `gotm` executable; its output compared bit for bit with the "
                f"previous run{f' (commit `{prev}`)' if prev else ''} and with the Python driver "
                "(`python -m gotm run`).", "",
                "| Case | Run | Time (s) | Same as previous run | Python = Fortran |", "|---|---|---:|---|---|"]
        for c in res["cases"]:
            sec = f"{c['seconds']:.1f}" if isinstance(c["seconds"], (int, float)) else ""
            out.append(f"| {c['name']} | {MARK[c['state']]} | {sec} | {MARK[c.get('previous', '')]} | "
                       f"{MARK[c.get('python', '')]} |")
        details = [c for c in res["cases"] if c.get("details")]
        if details:
            out += ["", "Differences:", ""]
            for c in details:
                out += [f"- {c['name']}: " + "; ".join(html.escape(d) for d in c["details"][:5])]
    if hist:
        names = list(res["steps"][i]["name"] for i in range(len(res["steps"])))
        out += ["", "## Earlier runs", "",
                "✓ passed, ✗ failed, – skipped; the columns are the steps above, in the same order.", "",
                "| Time | Commit | " + " | ".join(str(k + 1) for k in range(len(names))) + " |",
                "|---|---|" + "---|" * len(names)]
        for h in hist:
            link = f"[`{h['commit']}`]({h['url']}/commit/{h['sha']})" if h.get("url") else f"`{h['commit']}`"
            out.append(f"| {h['time']} | {link} {html.escape(h['subject'][:60])} | " +
                       " | ".join(SYMBOL.get(h["steps"].get(n, ""), "") for n in names) + " |")
    out += ["", "## Logs", "", "Expand a step to see its tests and its log.", ""]
    for i, st in enumerate(res["steps"]):
        # one line per block: Markdown ends a raw HTML block at a blank line
        log = (html.escape(st["log"]) or "(no output)").replace("\n", "&#10;")
        items = st.get("items") or []
        listing = ""
        if items:
            li = "".join(f'<li><code>{html.escape(x["name"])}</code>{"" if x["state"] == "passed" else " <strong>" + x["state"] + "</strong>"}</li>'
                         for x in items)
            listing = f'<ul style="columns:2;font-size:0.9em">{li}</ul>'
        out.append(f'<details id="log-{i}"{" open" if st["state"] == "failed" else ""}><summary><strong>'
                   f'{html.escape(st["name"])}</strong>: {st["state"]}, {st["seconds"]:.0f} s</summary>'
                   f'{listing}<pre><code>{log}</code></pre></details>')
        out.append("")
    return "\n".join(out) + "\n"


def main():
    args = [Path(a) for a in sys.argv[1:]]
    res = json.loads(args[0].read_text()) if args and args[0].is_file() else None
    hist = json.loads(args[1].read_text()) if len(args) > 1 and args[1].is_file() else []
    sys.stdout.write(page(res, hist))


if __name__ == "__main__":
    main()
