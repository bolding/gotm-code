"""Post-process FORD's output (docs/Makefile, target fortran).

1. Author boxes on the Fortran start page: "Developer Info" and "Original Authors".
2. No "Namelists" tab: GOTM is configured with gotm.yaml. The turbulence namelist reader
   stays in the code for GETM; its namelists are documented on its own page
   (init_turbulence_nml) only, not in the menu of every page.

    python ford_postprocess.py [FORTRAN_HTML_DIR]

1.
FORD has one author box, filled from project.md's ``author``, which FORD also puts in the
footer of every page ("GOTM was developed by the GOTM team"). This runs after FORD
(docs/Makefile, target fortran) and replaces that box by the two boxes below. It works with
FORD 6 (<div class="well">) and FORD 7 (<div class="card ...">): the boxes reuse the
opening tag FORD wrote.
"""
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

# 2. the "Namelists" tab on every page
NAV = re.compile(r'\s*<li class="nav-item">\s*<a class="nav-link" href="[^"]*/lists/namelists\.html">'
                 r'Namelists</a>\s*</li>')
for page in root.rglob("*.html"):
    html = page.read_text()
    new = NAV.sub("", html)
    if new != html:
        page.write_text(new)
