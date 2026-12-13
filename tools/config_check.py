#!/usr/bin/env python3
"""Check changes of GOTM's configuration format (gotm.yaml) against the update tool and the cases.

Users update their setups with `gotm-py update` (python/gotm/update.py). A change that
renames, moves or removes a setting, or removes an option, must come with a step there,
and the test cases (gotm-cases) must be converted with it. This tool finds out whether
that was done:

    # what settings and options a GOTM executable knows (JSON)
    python tools/config_check.py describe --exe build/gotm > config.json

    # breaking changes from the base to this commit; fails if there are any and
    # python/gotm/update.py did not change between BASE and HEAD. Both executables must
    # be built with the same options: a component left out looks like removed settings.
    python tools/config_check.py compare --base-exe build-base/gotm --exe build/gotm --base BASE
    python tools/config_check.py compare --base-json base.json --exe build/gotm --base BASE

    # every gotm*.yaml of the cases: already up to date (the update tool changes nothing)
    # and accepted by the executable
    python tools/config_check.py cases --exe build/gotm --cases ../gotm-cases

The description of an executable comes from `gotm --write_schema` (every setting, the
numbers and labels of the options) and `gotm --write_yaml --detail full` (the names of
the options, in the comments). Breaking: a setting that is gone, an option number that is
gone, an option name that is gone. New settings and options are not breaking (they have
defaults). Used by CI (.github/workflows/ci.yml, job "Regression against base", steps
"Configuration format") and by the pre-push hook (tools/hooks/pre-push, tools/install_hooks.sh).
"""

import argparse
import importlib.util
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from gotm_cases import default_cases  # noqa: E402
UPDATE_PY = "python/gotm/update.py"


def _update_module():
    spec = importlib.util.spec_from_file_location("gotm_update", ROOT / UPDATE_PY)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _gotm(exe, args, cwd):
    """Run the executable exe (a path, or a name on PATH) in the directory cwd."""
    path = Path(exe)
    exe = str(path.resolve()) if path.parent != Path(".") or path.exists() else (shutil.which(exe) or exe)
    return subprocess.run([exe] + args, cwd=cwd, capture_output=True, text=True)


# ---------------------------------------------------------------------------
def _attr(line, name):
    # label="..." may itself contain unescaped quotes (fortran-yaml writes them as they are)
    m = re.search(name + r'="(.*?)"(?=\s+\w+="|\s*/?>)', line)
    return m.group(1) if m else None


def _schema(exe):
    """{path: {value: label}} for every setting (options empty for non-option settings).

    Read line by line, not as XML: the schema that GOTM writes is not always well-formed
    (quotes in labels are not escaped).
    """
    with tempfile.TemporaryDirectory() as tmp:
        r = _gotm(exe, ["--write_schema", "schema.xml"], tmp)
        if r.returncode != 0:
            sys.exit(f"{exe} --write_schema failed:\n{r.stdout[-2000:]}{r.stderr[-2000:]}")
        lines = (Path(tmp) / "schema.xml").read_text().splitlines()
    out, stack = {}, []
    for line in lines:
        t = line.strip()
        if t.startswith("<element"):
            name = _attr(t, "name")
            if not stack:  # the root element ("scenario")
                stack.append("")
            else:
                path = stack[-1] + "/" + name
                out[path] = {}
                if not t.endswith("/>"):
                    stack.append(path)
        elif t.startswith("</element"):
            stack.pop()
        elif t.startswith("<option ") and len(stack) > 1:
            out[stack[-1]][_attr(t, "value")] = _attr(t, "label") or ""
    return out


def _option_comments(exe):
    """{path: text of the [...] comment} of every setting, from gotm --write_yaml --detail full."""
    with tempfile.TemporaryDirectory() as tmp:
        r = _gotm(exe, ["--write_yaml", "full.yaml", "--detail", "full"], tmp)
        if r.returncode != 0:
            sys.exit(f"{exe} --write_yaml failed:\n{r.stdout[-2000:]}{r.stderr[-2000:]}")
        lines = (Path(tmp) / "full.yaml").read_text().splitlines()
    out, stack = {}, []
    for line in lines:
        m = re.match(r"^( *)(- )?([^\s:#][^:#]*):", line)
        if not m or m.group(2):
            continue
        indent = len(m.group(1))
        while stack and stack[-1][0] >= indent:
            stack.pop()
        stack.append((indent, m.group(3).strip()))
        c = re.search(r"#.*\[(.*)\]\s*$", line)
        if c:
            out["/" + "/".join(name for _, name in stack)] = c.group(1)
    return out


def _option_names(comment, labels):
    """The names of the options, in the order of labels, from a comment "a, b=label, ...; default=x"."""
    text = comment.split("; default=")[0]
    names = []
    for label in labels:
        text = text.lstrip(", ")
        m = re.match(r"([\w.+-]+)=" + re.escape(label) + r"(?=,|$)", text)
        if m:
            names.append(m.group(1))
            text = text[m.end():]
        elif text.lower().startswith(label.lower()) and re.match(r"(,|$)", text[len(label):]):
            names.append(text[:len(label)])  # the name is the label (perhaps in other case)
            text = text[len(label):]
        else:
            return None  # not parsed: compare numbers and labels only
    return names


def describe(exe):
    """Settings and options an executable knows: {path: {"options": {value: [label, name]}}}."""
    schema = _schema(exe)
    comments = _option_comments(exe)
    out = {}
    for path, opts in schema.items():
        entry = {}
        if opts:
            names = _option_names(comments.get(path, ""), list(opts.values()))
            entry["options"] = {v: [lab, names[i] if names else None] for i, (v, lab) in enumerate(opts.items())}
        out[path] = entry
    return out


def compare(base, head):
    """Breaking changes from description base to head (list of strings)."""
    changes = []
    for path, b in sorted(base.items()):
        if path == "/version":
            continue
        if path not in head:
            parent = path.rsplit("/", 1)[0]
            if parent and parent in base and parent not in head:
                continue  # reported for the parent
            changes.append(f"setting removed: {path}")
            continue
        bo, ho = b.get("options", {}), head[path].get("options", {})
        if not bo:
            continue
        head_names = {n for _, n in ho.values() if n}
        for value, (label, name) in bo.items():
            if value not in ho:
                changes.append(f"option removed: {path} = {name or value} ({label})")
            elif name and head_names and name not in head_names:
                changes.append(f"option renamed: {path} = {name} ({label})")
    return changes


def _changed_files(base, head="HEAD"):
    r = subprocess.run(["git", "diff", "--name-only", base, head], cwd=ROOT, capture_output=True, text=True)
    return r.stdout.split() if r.returncode == 0 else None


# ---------------------------------------------------------------------------
def check_cases(exe, cases):
    """Problems of the cases: {message: [files]} for files not up to date or not accepted by exe,
    the files skipped (they need a component exe was built without) and the number of files."""
    update = _update_module()
    problems, skipped = {}, []
    files = sorted(Path(cases).glob("*/gotm*.yaml"))
    for f in files:
        name = str(f.relative_to(cases))
        data = update.load(f)
        notes = []
        new, old = update.update(data, notes)
        if new != data or notes:
            msg = f"not up to date (version {old}): run tools/update_cases.py" + "".join(f"\n    {n}" for n in notes)
            problems.setdefault(msg, []).append(name)
            continue
        with tempfile.TemporaryDirectory() as tmp:
            for y in f.parent.glob("*.yaml"):
                shutil.copy(y, tmp)
            r = _gotm(exe, [f.name, "--write_yaml", "check.yaml"], tmp)
        if r.returncode != 0:
            out = r.stdout + r.stderr
            if "requires compilation with" in out:
                skipped.append(name)
                continue
            lines = [ln.strip() for ln in out.splitlines() if ln.strip()]
            start = next((i for i, ln in enumerate(lines) if "not recognized" in ln or "not one of" in ln
                          or "No value" in ln or "ERROR" in ln), max(len(lines) - 4, 0))
            msg = "not accepted:\n    " + "\n    ".join(ln.replace(f.name, "gotm.yaml") for ln in lines[start:start + 8])
            problems.setdefault(msg, []).append(name)
    return problems, skipped, len(files)


def main(argv=None):
    p = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    sub = p.add_subparsers(dest="command", required=True)
    d = sub.add_parser("describe", help="settings and options of an executable, as JSON")
    d.add_argument("--exe", required=True)
    c = sub.add_parser("compare", help="breaking changes between two executables")
    g = c.add_mutually_exclusive_group(required=True)
    g.add_argument("--base-exe", help="executable of the base (built with the same options)")
    g.add_argument("--base-json", help="description of the base (from describe)")
    c.add_argument("--exe", required=True)
    c.add_argument("--base", help="base commit: the update tool must have changed since then")
    k = sub.add_parser("cases", help="cases up to date and accepted by the executable")
    k.add_argument("--exe", required=True)
    k.add_argument("--cases", default=str(default_cases()),
                   help="gotm-cases checkout (default: $GOTM_CASES, git config gotm.cases, else ../gotm-cases)")
    args = p.parse_args(argv)

    if args.command == "describe":
        json.dump(describe(args.exe), sys.stdout, indent=1)
        print()
        return 0
    if args.command == "compare":
        if args.base_json:
            with open(args.base_json) as f:
                base = json.load(f)
        else:
            base = describe(args.base_exe)
        changes = compare(base, describe(args.exe))
        if not changes:
            print("Configuration format: no breaking changes")
            return 0
        print("Configuration format: breaking changes\n  " + "\n  ".join(changes))
        if args.base:
            files = _changed_files(args.base)
            if files is not None and UPDATE_PY in files:
                print(f"{UPDATE_PY} changed as well: make sure it covers these changes (and has a test), and "
                      "convert the cases with tools/update_cases.py")
                return 0
        print(f"\nAdd a step for these changes to {UPDATE_PY} (with a test in python/tests/test_update.py), "
              "so that users can update their setups, and convert the test cases with tools/update_cases.py "
              "(see the developers page).")
        return 1
    if args.command == "cases":
        problems, skipped, n = check_cases(args.exe, args.cases)
        if skipped:
            print(f"{len(skipped)} file(s) skipped, they need components {args.exe} was built without: "
                  + ", ".join(skipped))
        if problems:
            bad = sum(len(v) for v in problems.values())
            print(f"{bad} of {n} case configuration(s) with problems:")
            for msg, names in problems.items():
                shown = ", ".join(names[:8]) + (f" and {len(names) - 8} more" if len(names) > 8 else "")
                print(f"- {shown}: {msg}")
            return 1
        print(f"All {n - len(skipped)} case configurations checked: up to date and accepted by {args.exe}")
        return 0

if __name__ == "__main__":
    sys.exit(main())
