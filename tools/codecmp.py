"""Check that Fortran *code* is unchanged: compare the statement sequence of every
.F90 file under src/ (and python/) between a git revision and the working tree,
ignoring comments, blank lines, layout, case, line continuations and the
splitting of multi-entity declarations (``integer :: a, b`` vs two lines).

Use it for documentation-only changes:

    python tools/codecmp.py . HEAD        # exit code 1 if any code differs
"""
import difflib
import re
import subprocess
import sys
from pathlib import Path

DECL = re.compile(r"^(integer|real|realtype|logical|character|type|class|double|complex)\b.*::")


def strip_comment(line):
    out, q = [], None
    for ch in line:
        if q:
            out.append(ch)
            if ch == q:
                q = None
        elif ch in "'\"":
            q = ch
            out.append(ch)
        elif ch == "!":
            break
        else:
            out.append(ch)
    return "".join(out)


def split_top(s):
    parts, depth, cur = [], 0, ""
    for ch in s:
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(cur)
            cur = ""
        else:
            cur += ch
    parts.append(cur)
    return parts


def statements(text):
    out = []
    pending = ""
    for raw in text.splitlines():
        s = raw.strip()
        if not s or s.startswith("!"):
            continue
        if s.startswith("#"):
            out.append(re.sub(r"\s+", "", s).lower())
            continue
        s = strip_comment(s).rstrip()
        if s.endswith("&"):
            pending += s[:-1]
            continue
        s = pending + s.lstrip("&")
        pending = ""
        s = re.sub(r"\s+", "", s).lower()
        if not s:
            continue
        if DECL.match(s):
            head, _, ents = s.partition("::")
            out += [head + "::" + e for e in split_top(ents)]
        else:
            out.append(s)
    return out


def main():
    repo, rev = Path(sys.argv[1]), sys.argv[2]
    files = subprocess.run(
        ["git", "-C", repo, "ls-tree", "-r", "--name-only", rev, "src", "python"], capture_output=True, text=True
    ).stdout.split()
    nbad = 0
    for f in sorted(x for x in files if x.endswith(".F90")):
        old = subprocess.run(["git", "-C", repo, "show", f"{rev}:{f}"], capture_output=True, text=True, errors="replace").stdout
        newp = repo / f
        if not newp.exists():
            print(f"== {f}: MISSING")
            nbad += 1
            continue
        a, b = statements(old), statements(newp.read_text(errors="replace"))
        if a == b:
            continue
        nbad += 1
        print(f"== {f}")
        sm = difflib.SequenceMatcher(a=a, b=b, autojunk=False)
        for tag, i1, i2, j1, j2 in sm.get_opcodes():
            if tag == "equal":
                continue
            for x in a[i1:i2]:
                print(f"   - {x[:110]}")
            for x in b[j1:j2]:
                print(f"   + {x[:110]}")
    print(f"{nbad} file(s) differ in code")
    return 1 if nbad else 0


if __name__ == "__main__":
    sys.exit(main())
