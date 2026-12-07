#!/usr/bin/env python
"""Bibliography for the FORD documentation.

Reads docs/gotm.bib, docs/gotm_pub.bib and the citation keys used in the Fortran comments, then

* writes ford/pages/bibliography.md (the cited references, with an anchor per key)
* with ``--rewrite``: replaces citations ``[@Key]`` in the Fortran comments by
  links ``[Author et al. (Year)](../page/bibliography.html#Key)``

    python tools/make_bibliography.py [--rewrite]

Only comment lines (``!!``) are touched. FORD's ``|url|`` macro does not give a
correct relative path from procedure pages, so the links are relative to the
entity pages (proc/, module/, type/, interface/), which are all one level deep.
"""

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BIBS = [ROOT / "docs" / "gotm.bib", ROOT / "docs" / "gotm_pub.bib"]
PAGE = ROOT / "ford" / "pages" / "bibliography.md"
LINK = "../page/bibliography.html"
CITE = re.compile(r"\[@([A-Za-z0-9_:+.-]+)\]")


def parse_bib(text):
    strings = {}
    entries = {}
    i = 0
    while True:
        m = re.compile(r"@(\w+)\s*([{(])", re.I).search(text, i)
        if not m:
            break
        kind = m.group(1).lower()
        # find the matching closing bracket: entries use {...} or (...)
        opening = m.group(2)
        closing = "}" if opening == "{" else ")"
        depth, j = 1, m.end()
        while depth and j < len(text):
            if text[j] == opening:
                depth += 1
            elif text[j] == closing:
                depth -= 1
            j += 1
        body = text[m.end() : j - 1]
        i = j
        if kind == "comment":
            continue
        if kind == "string":
            k, _, v = body.partition("=")
            strings[k.strip().lower()] = v.strip().strip('"{}')
            continue
        key, _, rest = body.partition(",")
        fields = {}
        for fm in re.finditer(r"(\w+)\s*=\s*", rest):
            name = fm.group(1).lower()
            k = fm.end()
            if k < len(rest) and rest[k] in "{\"":
                close = "}" if rest[k] == "{" else '"'
                depth, n = 1, k + 1
                while n < len(rest) and depth:
                    if close == "}":
                        depth += {"{": 1, "}": -1}.get(rest[n], 0)
                    elif rest[n] == '"':
                        depth = 0
                    n += 1
                value = rest[k + 1 : n - 1]
            else:
                value = rest[k:].split(",", 1)[0].split("\n", 1)[0].strip()
                value = strings.get(value.lower(), value)
            fields.setdefault(name, value)
        entries[key.strip()] = fields
    return entries


def clean(s):
    s = re.sub(r"\\[`'^\"~=.uvHc]\{?(\w)\}?", r"\1", s)  # accents
    s = s.replace("\\&", "&").replace("--", "–").replace("~", " ")
    s = re.sub(r"\\(emph|textit|it|bf|textbf)\s*", "", s)
    s = s.replace("{", "").replace("}", "")
    return re.sub(r"\s+", " ", s).strip()


def surnames(authors):
    names = [a.strip() for a in re.split(r"\s+and\s+", clean(authors)) if a.strip()]
    out = []
    for n in names:
        out.append(n.split(",")[0].strip() if "," in n else n.split()[-1])
    return out


def label(e):
    s = surnames(e.get("author", e.get("editor", "Anonymous")))
    year = clean(e.get("year", "n.d."))
    if len(s) == 1:
        who = s[0]
    elif len(s) == 2:
        who = f"{s[0]} and {s[1]}"
    else:
        who = f"{s[0]} et al."
    return f"{who} ({year})"


def reference(key, e):
    authors = clean(e.get("author", e.get("editor", "")))
    parts = [f"**{label(e)}**", authors + "." if authors else ""]
    title = clean(e.get("title", ""))
    if title:
        parts.append(f"*{title}*.")
    where = clean(e.get("journal", e.get("booktitle", e.get("publisher", e.get("school", e.get("institution", ""))))))
    vol = clean(e.get("volume", ""))
    pages = clean(e.get("pages", ""))
    tail = ", ".join(x for x in (where, vol and f"vol. {vol}", pages and f"pp. {pages}") if x)
    if tail:
        parts.append(tail + ".")
    doi = clean(e.get("doi", ""))
    if doi:
        parts.append(f"[doi:{doi}](https://doi.org/{doi})")
    return f'<a id="{key}"></a>\n' + " ".join(p for p in parts if p)


def fortran_files():
    return sorted(p for d in ("src", "python") for p in (ROOT / d).rglob("*.F90"))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--rewrite", action="store_true", help="replace [@Key] citations by links")
    args = ap.parse_args()

    entries = {}
    for bib in BIBS:
        for k, v in parse_bib(bib.read_text(errors="replace")).items():
            entries.setdefault(k, v)
    lower = {k.lower(): k for k in entries}
    used = set()
    for f in fortran_files():
        for line in f.read_text(errors="replace").splitlines():
            if line.lstrip().startswith("!!"):
                used.update(CITE.findall(line))
            # citations already rewritten
            used.update(re.findall(re.escape(LINK) + r"#([A-Za-z0-9_:+.-]+)\)", line))
    resolved = {k: lower.get(k.lower()) for k in used}
    missing = sorted(k for k, v in resolved.items() if v is None)

    keys = sorted({v for v in resolved.values() if v}, key=lambda k: (label(entries[k]).lower(), k))
    lines = [
        "---",
        "title: Bibliography",
        "---",
        "",
        "References cited in the GOTM source code documentation",
        "(generated from `docs/gotm.bib` and `docs/gotm_pub.bib` by `tools/make_bibliography.py`).",
        "",
    ]
    for k in keys:
        lines += [reference(k, entries[k]), ""]
    PAGE.write_text("\n".join(lines))
    print(f"{len(keys)} references written to {PAGE.relative_to(ROOT)}")
    if missing:
        print(f"{len(missing)} cited key(s) not in doc/*.bib: {', '.join(missing)}")

    if args.rewrite:
        nchanged = 0
        for f in fortran_files():
            text = f.read_text(errors="surrogateescape")
            out = []
            for line in text.splitlines(keepends=True):
                if line.lstrip().startswith("!!"):

                    def sub(m):
                        k = resolved.get(m.group(1))
                        if not k:
                            return m.group(0)
                        return f"[{label(entries[k])}]({LINK}#{k})"

                    line = CITE.sub(sub, line)
                out.append(line)
            new = "".join(out)
            if new != text:
                f.write_text(new, errors="surrogateescape")
                nchanged += 1
        print(f"citations rewritten in {nchanged} file(s)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
