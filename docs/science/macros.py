"""The LaTeX macros of docs/science/macros.tex for MathJax.

    python docs/science/macros.py ford > ford/mathjax-config.js    (FORD, MathJax 2)

and, in docs/source/conf.py, ``macros.mathjax()`` for Sphinx (MathJax 3).
"""
import json
import re
import sys
from pathlib import Path

TEX = Path(__file__).with_name("macros.tex")
NEWCOMMAND = re.compile(r"^\\newcommand\{\\(\w+)\}(?:\[(\d)\])?\{(.*)\}\s*$")


# LaTeX commands that MathJax lacks (only for MathJax: LaTeX has them)
MATHJAX_ONLY = {"lefteqn": ["\\rlap{\\displaystyle{#1}}", 1]}


def macros(mathjax=True):
    """{name: body} or {name: [body, nargs]}, as MathJax expects."""
    out = dict(MATHJAX_ONLY) if mathjax else {}
    for line in TEX.read_text().splitlines():
        m = NEWCOMMAND.match(line.strip())
        if m:
            out[m.group(1)] = [m.group(3), int(m.group(2))] if m.group(2) else m.group(3)
    return out


def preamble():
    """The macros for the LaTeX preamble (PDF)."""
    return "\n".join(l for l in TEX.read_text().splitlines() if l.startswith("\\newcommand"))


def ford_config():
    """MathJax 2 configuration (FORD): AMS equation numbers and the macros. FORD loads
    this file before MathJax, so it sets window.MathJax (read by MathJax 2 at start)."""
    cfg = {"TeX": {"equationNumbers": {"autoNumber": "AMS"}, "Macros": macros()}}
    return f"window.MathJax = {json.dumps(cfg, indent=1)};\n"


if __name__ == "__main__":
    if sys.argv[1:] == ["ford"]:
        sys.stdout.write(ford_config())
    else:
        print(json.dumps(macros(), indent=1))
