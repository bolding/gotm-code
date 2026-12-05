"""Write the author boxes on the Fortran start page: "Developer Info" and "Original Authors".

FORD has one author box, filled from project.md's ``author``, which FORD also puts in the
footer of every page ("GOTM was developed by the GOTM team"). This runs after FORD
(docs/Makefile, target fortran) and replaces that box by the two boxes below.
"""
import sys
from pathlib import Path

BOXES = """<div class="well">
          <h2>Developer Info</h2>
          <p>Major contributions:</p>
          <h4>Lars Umlauf<br>Jorn Bruggeman<br>Knut Klingbeil</h4>
          <p><a href="../authors.html">All contributors</a></p>
       </div>
       <div class="well">
          <h2>Original Authors</h2>
          <h4>Karsten Bolding<br>Hans Burchard</h4>
       </div>"""

index = Path(sys.argv[1] if len(sys.argv) > 1 else "_build/html/fortran/index.html")
html = index.read_text()
if "<h2>Original Authors</h2>" not in html:
    title = html.find("<h2>Developer Info</h2>")
    start = html.rfind('<div class="well">', 0, title)
    end = html.find("</div>", title)
    if title < 0 or start < 0 or end < 0:
        sys.exit(f"{index}: no Developer Info box found")
    index.write_text(html[:start] + BOXES + html[end + len("</div>"):])
