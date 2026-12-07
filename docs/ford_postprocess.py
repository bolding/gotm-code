r"""Post-process FORD's output (docs/Makefile, target fortran).

1. Author boxes on the Fortran start page: "Developer Info" and "Original Authors".
2. No "Namelists" tab: GOTM is configured with gotm.yaml. The turbulence namelist reader
   stays in the code for GETM; its namelists are documented on its own page
   (init_turbulence_nml) only, not in the menu of every page.
   No "Pages" tab either (FORD's tab for page_dir, ford/pages): its pages, the
   bibliography and "Documentation to do", are reached through links.
3. Equation references to another page: a reference \eqref{X} to an equation that is not on
   the same page (MathJax would show "(???)") becomes a link to the equation in the
   scientific documentation (science/<chapter>.html, written by Sphinx from the same doc
   comments; labels from _science/labels.json, numbers from the Sphinx pages if they
   are built, as with make html).

    python ford_postprocess.py [FORTRAN_HTML_DIR]

1.
FORD has one author box, filled from project.md's ``author``, which FORD also puts in the
footer of every page ("GOTM was developed by the GOTM team"). This runs after FORD
(docs/Makefile, target fortran) and replaces that box by the two boxes below. It works with
FORD 6 (<div class="well">) and FORD 7 (<div class="card ...">): the boxes reuse the
opening tag FORD wrote.
"""
import json
import os
import re
import sys
from pathlib import Path

CONTENT = (
    ("Developer Info",
     '<p>Major contributions:</p>\n'
     '<h4>Lars Umlauf<br>Jorn Bruggeman<br>Knut Klingbeil</h4>\n'
     '<p><a href="../authors.html">All contributors</a></p>'),
    ("Original Authors",
     '<h4>Karsten Bolding<br>Hans Burchard</h4>'),
)

root = Path(sys.argv[1] if len(sys.argv) > 1 else "_build/html/fortran")
index = root / "index.html"
html = index.read_text()
if ">Original Authors</h2>" not in html:
    title = re.search(r"<h2[^>]*>Developer Info</h2>", html)
    if not title:
        sys.exit(f"{index}: no Developer Info box found")
    opening = None
    for m in re.finditer(r'<div class="[^"]*\b(well|card)\b[^"]*">', html[:title.start()]):
        opening = m
    end = html.find("</div>", title.end())
    if opening is None or end < 0:
        sys.exit(f"{index}: no Developer Info box found")
    h2 = re.match(r"<h2[^>]*>", title.group(0)).group(0)
    second = opening.group(0).replace('class="', 'class="mt-3 ', 1)  # a gap (Bootstrap 5)
    boxes = "\n".join(f"{tag}\n{h2}{name}</h2>\n{body}\n</div>"
                      for tag, (name, body) in zip((opening.group(0), second), CONTENT))
    index.write_text(html[:opening.start()] + boxes + html[end + len("</div>"):])

# 2. the "Namelists" and "Pages" tabs on every page
NAV = re.compile(r'\s*<li class="nav-item">\s*<a class="nav-link" href="(?:[^"]*/lists/namelists\.html">Namelists'
                 r'|(?:(?:\.\./)*page/)?index\.html">Pages)</a>\s*</li>')
for page in root.rglob("*.html"):
    html = page.read_text()
    new = NAV.sub("", html)
    if new != html:
        page.write_text(new)

# 3. equation references to other pages
labels_file = Path(__file__).parent / "_science/labels.json"
science = root.parent / "science"
labels = json.loads(labels_file.read_text()) if labels_file.exists() else {}
numbers = {}
for page in science.glob("*.html"):
    for m in re.finditer(r'id="equation-([^"]+)">\s*<span class="eqno">(\([^)<]*\))', page.read_text()):
        numbers["equation-" + m.group(1)] = m.group(2)
MATHREF = re.compile(r'<script type="math/tex">\s*\\eqref\{([^}]*)\}\s*</script>')
unresolved = set()
for page in root.rglob("*.html"):
    html = page.read_text()
    if "\\eqref{" not in html:
        continue
    here = set(re.findall(r"\\label\{([^}]*)\}", html))
    rel = os.path.relpath(science, page.parent)

    def link(m):
        name = m.group(1)
        if name in here:
            return m.group(0)
        if name not in labels:
            unresolved.add(name)
            return m.group(0)
        target, chapter = labels[name]
        anchor = "equation-" + re.sub(r"[^a-z0-9]+", "-", target.lower()).strip("-")  # as docutils
        text = numbers.get(anchor, f"({name})")
        return f'<a href="{rel}/{chapter}.html#{anchor}">{text}</a>'
    new = MATHREF.sub(link, html)
    if new != html:
        page.write_text(new)
if unresolved:
    print("ford_postprocess: equation labels not found:", " ".join(sorted(unresolved)))
