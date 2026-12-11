#!/usr/bin/env python3
"""Write the scientific documentation of GOTM for Sphinx, from the chapters and the code.

    python tools/science_doc.py [OUTDIR]        (default: docs/_science)

OUTDIR is the source of a Sphinx project of its own (configuration: docs/science/conf.py),
built into _build/html/science and as PDF (docs/Makefile).

docs/science/chapters.yaml lists the chapters. Each chapter is the text of
docs/science/<name>.md followed by the doc comments (!!) of its Fortran sources, one section
per module and procedure (those with more than a one-line title), in the order of the
sources and of the code. The markup of the chapters and of the comments is the same, the one
FORD uses for the Fortran reference; it is converted to MyST (Markdown for Sphinx):

  \\( x \\)                          ->  $x$
  \\[ x \\], $$ x $$                  ->  ```{math}``` block
  \\begin{equation}\\label{a} ...     ->  ```{math}``` block with label a (also eqnarray, align:
                                       one number per block; all its labels refer to it);
                                       without a label it gets one (auto-<chapter>-<n>), so it
                                       is numbered as in LaTeX
  \\(\\eqref{a}\\)                     ->  {eq}`a` (numbered, linked, also across chapters)
  [[name]]                          ->  link to the section of that module/procedure, or to
                                       its page in the Fortran reference
  [@Key], [Text](../page/bibliography.html#Key)  ->  {cite:t}`Key` (sphinxcontrib-bibtex)
  @todo ... @endtodo                ->  a note "Documentation to do"
  ### Authors (list)                ->  one line "Original author(s): ..."

The LaTeX macros of docs/science/macros.tex are defined for MathJax and LaTeX (conf.py).
Also written: OUTDIR/index.md (the front page, with the mixer of the GOTM manual, and the
table of contents), OUTDIR/references.md (the bibliography), OUTDIR/labels.json (equation
label -> chapter, for the Fortran reference), and for the main documentation
docs/source/publications.md and publications.bib (the GOTM publications, docs/gotm_pub.bib).
"""

import json
import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
SCIENCE = ROOT / "docs" / "science"
FORTRAN = "../fortran"   # the Fortran reference, relative to the chapters' HTML pages
ENVS = "equation|eqnarray|align|displaymath|gather|multline"

PROC = re.compile(r'^\s*(?:(?:pure|elemental|recursive|impure|module|integer|logical|character(?:\([^)]*\))?|real(?:\([^)]*\))?|double\s+precision|type\s*\([^)]*\)|complex(?:\([^)]*\))?)\s+)*(subroutine|function)\s+(\w+)', re.I)
MOD = re.compile(r'^\s*module\s+(?!procedure\b)(\w+)\s*$', re.I)
TYPE = re.compile(r'^\s*type\s*(?:,[^:]*)?(?:::)?\s*(\w+)\s*$', re.I)


# ------------------------------------------------------------------ the doc comments
def doc_blocks(path):
    """[(kind, name, text)] for the module and procedures of a file, in order."""
    lines = path.read_text(errors="replace").splitlines()
    out = []
    i = 0
    while i < len(lines):
        l = lines[i]
        code = "" if l.lstrip().startswith("!") else l.split("!")[0]
        m = None
        if code.strip() and not re.match(r"^\s*end\b", code, re.I):
            m = PROC.match(code) or MOD.match(code)
        if m:
            kind = m.group(1).lower() if m.re is PROC else "module"
            name = (m.group(2) if m.re is PROC else m.group(1)).lower()
            j = i
            while lines[j].split("!")[0].rstrip().endswith("&"):
                j += 1
            k = j + 1
            while k < len(lines) and not lines[k].strip():
                k += 1
            doc = []
            while k < len(lines) and lines[k].lstrip().startswith("!!"):
                doc.append(re.sub(r"^\s*!!\s?", "", lines[k]))
                k += 1
            if doc:
                out.append((kind, name, "\n".join(doc)))
            i = j + 1
            continue
        i += 1
    return out


def fortran_names():
    """Every module, procedure and type FORD documents -> its page in the reference."""
    pages = {}
    files = [p for p in (ROOT / "src").rglob("*.F90") if "extras/sediment" not in str(p)]
    files += list((ROOT / "python").glob("*.F90"))
    for f in files:
        for l in f.read_text(errors="replace").splitlines():
            if l.lstrip().startswith("!") or re.match(r"^\s*end\b", l, re.I):
                continue
            code = l.split("!")[0]
            m = PROC.match(code)
            if m:
                pages.setdefault(m.group(2).lower(), f"proc/{m.group(2).lower()}.html")
                continue
            m = MOD.match(code)
            if m:
                pages.setdefault(m.group(1).lower(), f"module/{m.group(1).lower()}.html")
                continue
            m = TYPE.match(code)
            if m and m.group(1).lower() not in ("is", "real", "integer"):
                pages.setdefault(m.group(1).lower(), f"type/{m.group(1).lower()}.html")
    return pages


# ------------------------------------------------------------------ markup conversion
class Converter:
    def __init__(self, sections, pages):
        self.sections = sections   # name -> MyST target of its section in the manual
        self.pages = pages         # name -> page in the Fortran reference
        self.labels = {}           # equation label -> (target label, chapter)
        self.chapter = ""
        self.auto = 0              # equations without a label, numbered with an automatic one

    def display(self, tex, indent):
        body = tex.strip()
        m = re.match(r"\\begin\{(" + ENVS + r")(\*?)\}(.*)\\end\{\1\2\}$", body, re.S)
        env = m.group(1) if m else None
        if m:
            body = m.group(3)
        elif body.startswith(r"\["):
            body = body[2:-2]
        elif body.startswith("$$"):
            body = body[2:-2]
        labels = re.findall(r"\\label\{([^}]*)\}", body)
        body = re.sub(r"\\label\{[^}]*\}", "", body)
        body = re.sub(r"\\nonumber\b|\\notag\b", "", body)
        if env == "eqnarray":   # a &=& b  ->  a &= b (one alignment point, as in split)
            body = re.sub(r"&\s*([^&\n]*?)\s*&", r"&\1 ", body)
        lines = [l.strip() for l in body.strip().splitlines() if l.strip()]
        # rows: \\[0pt] (needed in the Fortran comments) is a plain line break here
        lines = [re.sub(r"\\\\\[0pt\]", r"\\\\", l) for l in lines]
        head = ["```{math}"]
        if not labels and env in ("equation", "eqnarray", "align", "gather", "multline") and not m.group(2):
            # numbered in LaTeX (and by MathJax in FORD) without a label: Sphinx numbers only
            # labelled equations, so it gets one
            self.auto += 1
            labels = [f"auto-{self.chapter}-{self.auto}"]
        if labels and env != "displaymath" and not (m and m.group(2)):
            head.append(f":label: {labels[0]}")
            for lab in labels:
                self.labels[lab] = (labels[0], self.chapter)
        block = head + lines + ["```"]
        return "\n" + "\n".join(indent + l for l in block) + "\n"

    def inline(self, text):
        def ref(m):
            return "{eq}`" + m.group(1) + "`"
        text = re.sub(r"\\\(\s*\\eqref\{([^}]*)\}\s*\\\)", ref, text)
        text = re.sub(r"\\\((.*?)\\\)", lambda m: "$" + m.group(1).strip() + "$", text, flags=re.S)
        return text

    def link(self, m):
        name = m.group(1).strip().lower().split(":")[-1].split("%")[-1]
        if name in self.sections:
            return "{ref}`" + name + " <" + self.sections[name] + ">`"
        if name in self.pages:
            return f"[`{name}`]({FORTRAN}/{self.pages[name]})"
        return f"`{name}`"

    def convert(self, text, heading_level=None):
        # display math (keeping the indentation of list items)
        def disp(m):
            start = text.rfind("\n", 0, m.start()) + 1
            indent = re.match(r"[ ]*", text[start:m.start()]).group(0) if text[start:m.start()].strip() == "" else ""
            return self.display(m.group(0), indent)
        text = re.sub(r"\\begin\{(" + ENVS + r")(\*?)\}.*?\\end\{\1\2\}|\\\[.*?\\\]|\$\$.*?\$\$", disp, text, flags=re.S)
        text = self.inline(text)
        text = re.sub(r"\[\[([^\]]+)\]\]", self.link, text)
        text = re.sub(r"\[([^\]]*)\]\(\.\./page/bibliography\.html#([^)]*)\)", lambda m: "{cite:t}`" + m.group(2) + "`", text)
        text = re.sub(r"\[((?:@[\w:+.-]+\s*;?\s*)+)\]",
                      lambda m: "{cite:t}`" + ",".join(k.strip().lstrip("@") for k in m.group(1).split(";") if k.strip()) + "`", text)
        text = re.sub(r"(?ms)^@todo\s*\n?(.*?)^@endtodo\s*$",
                      lambda m: "```{note}\nDocumentation to do: " + " ".join(m.group(1).split()) + "\n```", text)
        text = re.sub(r"(?m)^### Authors\s*\n((?:\s*[-*] .*\n?)+)",
                      lambda m: "*" + "; ".join(x.strip()[2:].strip() for x in m.group(1).strip().splitlines()) + "*\n", text)
        if heading_level:
            levels = [len(h) for h in re.findall(r"(?m)^(#+) ", text)]
            if levels:
                shift = heading_level - min(levels)
                text = re.sub(r"(?m)^(#+) ", lambda m: "#" * max(1, len(m.group(1)) + shift) + " ", text)
        return text


# ------------------------------------------------------------------ bibliography
def combined_bib(out):
    """docs/gotm.bib and docs/gotm_pub.bib as one file: the @string definitions first (pybtex
    does not share them between files), undefined abbreviations defined as themselves. The
    entries of gotm_pub.bib (the list of GOTM publications) get the field gotmpub = {yes},
    for the Publications page. Returns the years of those entries."""
    texts = [(ROOT / "docs" / f).read_text(encoding="utf-8", errors="replace") for f in ("gotm_pub.bib", "gotm.bib")]
    strings, entries = [], []
    years = set()
    for i, t in enumerate(texts):
        t = "\n".join(l for l in t.splitlines() if not l.lstrip().startswith("%"))
        if i == 0:
            t = re.sub(r"(?m)^(@(?!string)\w+\s*\{\s*[^,\s]+\s*,)", r"\1\n  gotmpub = {yes},", t, flags=re.I)
            years = set(re.findall(r"(?im)^\s*year\s*=\s*[\"{]?\s*(\d{4})", t))
            if len(re.findall(r"(?im)^\s*year\s*=", t)) < len(re.findall(r"(?im)^\s*gotmpub = ", t)):
                years.add("")  # some without a year
        strings += re.findall(r"@string\s*\{[^}]*\}", t, flags=re.I)
        entries.append(re.sub(r"@string\s*\{[^}]*\}", "", t, flags=re.I))
    defined = {re.match(r"@string\s*\{\s*(\w+)", s, re.I).group(1).lower() for s in strings}
    used = set()
    for e in entries:
        used |= {u.lower() for u in re.findall(r"=\s*([A-Za-z][\w-]*)\s*[,}\n]", e) if not u.isdigit()}
    extra = [f'@string{{{u} = "{u.upper()}"}}' for u in sorted(used - defined)]
    # each key once (sphinxcontrib-bibtex drops a file with a repeated entry)
    seen, kept = set(), []
    for chunk in re.split(r"(?m)^(?=@)", "\n".join(entries)):
        m = re.match(r"@\w+\s*[{(]\s*([^,\s]+)\s*,", chunk)
        if m:
            if m.group(1) in seen:
                continue
            seen.add(m.group(1))
        kept.append(chunk)
    text = plain_math("".join(kept))
    # doi = {https://doi.org/10...} -> doi = {10...} (the style adds the link)
    text = re.sub(r"(?im)^(\s*doi\s*=\s*[{\"]\s*)(?:https?://(?:dx\.)?doi\.org/|doi:\s*)", r"\1", text)
    out.write_text("\n".join(strings + extra) + "\n\n" + text)
    return years


def publications_page(years):
    """docs/source/publications.md: the entries of docs/gotm_pub.bib by year, newest first."""
    head = """# Publications

Publications that use GOTM, mostly as a water-column model (3D model applications that
only use GOTM's turbulence models are not included). The list also contains studies with
GOTM in lake mode: the lake code is no longer maintained (since about 2018) and not part
of GOTM; an alternative for lakes is
[Simstrat](https://www.eawag.ch/en/department/surf/projects/simstrat/).

The list is kept by hand in `docs/gotm_pub.bib`. To add your publication, open a pull
request that adds its BibTeX entry (with the DOI) to that file, or send the entry in an
[issue](https://github.com/gotm-model/code/issues).

The references of the scientific documentation are listed in its
[References](science/references.html).
"""
    parts = [head]
    for y in sorted(years - {""}, reverse=True):
        parts.append(f"## {y}\n\n```{{bibliography}}\n:filter: gotmpub and year == \"{y}\"\n"
                     f":keyprefix: pub-\n:list: bullet\n```\n")
    if "" in years:
        parts.append("## Undated\n\n```{bibliography}\n:filter: gotmpub and not year\n"
                     ":keyprefix: pub-\n:list: bullet\n```\n")
    return "\n".join(parts)


GREEK = {"alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "varepsilon": "ε",
         "kappa": "κ", "lambda": "λ", "mu": "μ", "nu": "ν", "omega": "ω", "phi": "φ", "psi": "ψ",
         "rho": "ρ", "sigma": "σ", "tau": "τ", "theta": "θ", "zeta": "ζ", "Delta": "Δ"}


def plain_math(text):
    """Math in bibliography fields ($k$-$\\omega$) as text (k-ω): pybtex prints it literally."""
    def one(m):
        t = re.sub(r"\\(" + "|".join(GREEK) + r")\b", lambda g: GREEK[g.group(1)], m.group(1))
        return re.sub(r"[{}\\^_]", "", t).strip()
    return re.sub(r"(?<!\\)\$([^$\n]+)\$", one, text)


# ------------------------------------------------------------------ chapters
VERSION = re.search(r"project\s*\(\s*gotm\b[^)]*?VERSION\s+([0-9.]+)", (ROOT / "CMakeLists.txt").read_text()).group(1)
# The front page, as the title page of the GOTM manual up to GOTM 6 (a4.tex in gotm-model/manual-v6), with its mixer
FRONT = """# GOTM: scientific documentation

```{{raw}} html
<div class="gotm-front">
<p class="gotm-front-authors">Lars Umlauf &middot; Hans Burchard &middot; Karsten Bolding &middot; Jorn Bruggeman</p>
<p class="gotm-front-title">GOTM</p>
<p class="gotm-front-subtitle">Scientific documentation</p>
<p class="gotm-front-version">Version {version}</p>
<img src="_static/mixer.jpg" alt="The GOTM mixer" class="gotm-front-mixer">
<p class="gotm-front-motto">Flow &mdash; Mixing &mdash; Ecosystem dynamics</p>
</div>
```

The theory of GOTM and its implementation: the GOTM manual, written in the code and in
`docs/science`. Also as [PDF](../gotm.pdf). Back to the
[GOTM documentation](../index.html).

"""


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "docs" / "_science"
    out.mkdir(parents=True, exist_ok=True)
    chapters = yaml.safe_load((SCIENCE / "chapters.yaml").read_text())
    blocks = {}
    sections = {}
    for ch in chapters:
        for src in ch.get("sources", []):
            for kind, name, text in doc_blocks(ROOT / src):
                if len([l for l in text.splitlines() if l.strip()]) > 1 and name not in sections:
                    sections[name] = f"code-{name}"
                    blocks.setdefault(ch["name"], []).append((src, kind, name, text))
    conv = Converter(sections, fortran_names())
    for ch in chapters:
        conv.chapter = ch["name"]
        text = (SCIENCE / f"{ch['name']}.md").read_text()
        parts = [conv.convert(text)]
        for src, kind, name, doc in blocks.get(ch["name"], []):
            title, _, body = doc.partition("\n")
            title = re.sub(r"\[\[(\w+)\]\]", r"`\1`", title)  # no links in headings
            page = conv.pages.get(name)
            ref = f" ([`{name}`]({FORTRAN}/{page}))" if page else ""
            parts.append(f"\n({sections[name]})=\n## {title.strip()}\n\n"
                         f"*{kind.capitalize()} `{name}` in `{src}`{ref}*\n\n"
                         + conv.convert(body.strip(), heading_level=3))
        (out / f"{ch['name']}.md").write_text("\n".join(parts).rstrip() + "\n")
    years = combined_bib(out / "gotm.bib")
    main_doc = ROOT / "docs" / "source"
    combined_bib(main_doc / "publications.bib")
    (main_doc / "publications.md").write_text(publications_page(years))
    (out / "references.md").write_text("# References\n\n```{bibliography}\n```\n")
    (out / "index.md").write_text(FRONT.format(version=VERSION)
        + "```{toctree}\n:maxdepth: 1\n:numbered:\n:caption: Contents\n\n"
        + "\n".join(ch["name"] for ch in chapters) + "\nreferences\n```\n")
    (out / "labels.json").write_text(json.dumps({k: list(v) for k, v in conv.labels.items()}, indent=1))
    print(f"{out}: {len(chapters)} chapters, {len(sections)} code sections, {len(conv.labels)} equation labels")


if __name__ == "__main__":
    main()
