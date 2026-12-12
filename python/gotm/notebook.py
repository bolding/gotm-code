"""Jupyter notebooks from Python scripts with cells marked by ``# %%``.

The "percent" format, as used by VS Code, Spyder, PyCharm and jupytext: a line ``# %%``
starts a code cell, ``# %% [markdown]`` a Markdown cell whose lines are comments
(``# text``). Text before the first marker is a code cell, unless it is only comments
(such as the ``# gotm-case:`` line of the examples). No dependencies.

From the command line::

    gotm-py notebook python/examples/nudge_sst.py            # nudge_sst.ipynb next to it
    gotm-py notebook python/examples/*.py -d notebooks       # all, into notebooks/

This module imports nothing from the rest of the package, so that tools/py2ipynb.py
can use it without the compiled extension (the documentation build).
"""

import json
import re
from pathlib import Path

MARKER = re.compile(r"^# %%(.*)$")


def cells(text):
    kind, lines = "code", []
    for line in text.splitlines():
        m = MARKER.match(line)
        if m:
            yield kind, lines
            kind = "markdown" if "[markdown]" in m.group(1) else "code"
            lines = []
        elif kind == "markdown":
            lines.append(re.sub(r"^# ?", "", line))
        else:
            lines.append(line)
    yield kind, lines


def notebook(text):
    nb_cells = []
    for i, (kind, lines) in enumerate(cells(text)):
        if i == 0 and all(not line.strip() or line.lstrip().startswith("#") for line in lines):
            continue
        while lines and not lines[0].strip():
            lines.pop(0)
        while lines and not lines[-1].strip():
            lines.pop()
        if not lines:
            continue
        source = [line + "\n" for line in lines[:-1]] + [lines[-1]]
        cell = {"cell_type": kind, "metadata": {}, "source": source}
        if kind == "code":
            cell.update(execution_count=None, outputs=[])
        nb_cells.append(cell)
    return {
        "cells": nb_cells,
        "metadata": {
            "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
            "language_info": {"name": "python"},
        },
        "nbformat": 4,
        "nbformat_minor": 5,
    }


def convert(script, notebook_path=None):
    """Write the notebook of *script* to *notebook_path* (default: the script's name with
    ``.ipynb``) and return its path."""
    script = Path(script)
    dst = Path(notebook_path) if notebook_path else script.with_suffix(".ipynb")
    dst.write_text(json.dumps(notebook(script.read_text()), indent=1, ensure_ascii=False) + "\n")
    return dst


def add_arguments(parser):
    parser.add_argument("scripts", nargs="+", metavar="SCRIPT", help="Python script(s) with # %%%% cells")
    parser.add_argument("-d", "--directory", metavar="DIR",
                        help="write the notebooks into DIR (default: next to each script)")


def run(args):
    out = Path(args.directory) if args.directory else None
    if out:
        out.mkdir(parents=True, exist_ok=True)
    for s in args.scripts:
        dst = convert(s, out / (Path(s).stem + ".ipynb") if out else None)
        print(f"{s} -> {dst}")
    return 0
