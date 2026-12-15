# Sphinx configuration of the scientific documentation of GOTM (the GOTM manual), a project
# of its own: the sources are written by tools/science_doc.py into docs/_science, and
# docs/Makefile builds them with this configuration (sphinx-build -c science) as HTML into
# _build/html/science (next to the main documentation and the Fortran reference) and as PDF.

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import macros  # noqa: E402
import bibstyle  # noqa: E402,F401  (citations as in the GOTM manual: Umlauf et al. (2003))

with open(os.path.join(ROOT, "CMakeLists.txt")) as f:
    release = re.search(r"project\s*\(\s*gotm\b[^)]*?VERSION\s+([0-9.]+)", f.read()).group(1)
version = release

project = "GOTM"
author = "Lars Umlauf, Hans Burchard, Karsten Bolding, Jorn Bruggeman"
copyright = "the GOTM team, GNU General Public License"

extensions = ["myst_parser", "sphinxcontrib.bibtex"]
source_suffix = {".md": "markdown"}

# Math with the LaTeX macros of macros.tex, numbered equations (per chapter)
myst_enable_extensions = ["dollarmath"]
myst_heading_anchors = 3
# Markdown links are plain links (the chapters link into the Fortran reference, ../fortran/...)
myst_all_links_external = True
mathjax3_config = {"tex": {"macros": macros.macros()}}
math_numfig = True
math_eqref_format = "({number})"
numfig = True

# docs/gotm.bib + docs/gotm_pub.bib, written by tools/science_doc.py next to the chapters
# (the path is relative to this directory)
bibtex_bibfiles = ["../_science/gotm.bib"]
bibtex_reference_style = "author_year_round"
bibtex_default_style = "plain"
suppress_warnings = ["myst.header"]

templates_path = ["../source/_templates"]   # the sidebar brand with the date
html_theme = "furo"
html_favicon = os.path.join(HERE, "..", "images", "gotm-icon.png")
html_logo = os.path.join(HERE, "..", "images", "gotm-icon-512.png")
html_title = f"GOTM {release}: scientific documentation"
html_static_path = ["_static", "../source/_static"]
html_css_files = ["gotm.css", "gotm-front.css"]
# A look of its own (it opens in a window of its own): teal instead of furo's blue, a
# paper-coloured left column and serif headings, as a printed manual; the user guide keeps
# furo's colours.
html_theme_options = {
    "light_css_variables": {
        "color-brand-primary": "#0b6e69",
        "color-brand-content": "#0b6e69",
        "color-sidebar-background": "#f5f3ec",
        "color-sidebar-item-background--hover": "#ebe7da",
    },
    "dark_css_variables": {
        "color-brand-primary": "#5cc8bd",
        "color-brand-content": "#5cc8bd",
        "color-sidebar-background": "#1d2422",
        "color-sidebar-item-background--hover": "#26302d",
    },
    "announcement": "Development version of GOTM 7: the code and this documentation are work in progress. "
                    "<a href=\"/gotm/v8/\" rel=\"nofollow\">Preview of GOTM 8 (in development)</a>",
}

# PDF (make -C docs pdf), with the title page of the GOTM manual
latex_documents = [("index", "gotm.tex", "GOTM: scientific documentation", author, "manual")]
latex_engine = "xelatex"   # Unicode in names and titles
latex_use_xindy = False    # makeindex (part of TeX Live), no xindy needed
latex_additional_files = ["_static/mixer.jpg"]
latex_elements = {
    "preamble": "\\usepackage{amsmath,amssymb}\n" + macros.preamble(),
    "papersize": "a4paper",
    "maketitle": r"""
\begin{titlepage}
\centering\sffamily\bfseries
{\LARGE Lars Umlauf $\boldsymbol{\cdot}$ Hans Burchard\\ Karsten Bolding $\boldsymbol{\cdot}$ Jorn Bruggeman\par}
\vspace{12mm}
{\Huge GOTM\par}
\vspace{6mm}
{\LARGE Scientific documentation\par}
\vspace{5mm}
{\Large Version """ + release + r"""\par}
\vspace{10mm}
\includegraphics[height=0.42\textheight]{mixer.jpg}
\vfill
{\Large Flow \textemdash{} Mixing \textemdash{} Ecosystem dynamics\par}
\vspace{4mm}
{\Large \today\par}
\end{titlepage}
""",
}

# The date of the last change, below the title in the left column (_templates/sidebar/brand.html):
# the date of the commit built (the nightly rebuild does not change it), else today
def _last_updated():
    import datetime
    import subprocess
    try:
        out = subprocess.run(["git", "log", "-1", "--format=%cs"], cwd=os.path.dirname(os.path.abspath(__file__)),
                             capture_output=True, text=True, check=True).stdout.strip()
        if out:
            return out
    except (OSError, subprocess.CalledProcessError):
        pass
    return datetime.date.today().isoformat()


html_context = {"gotm_last_updated": _last_updated()}
