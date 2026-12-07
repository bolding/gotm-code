#!/usr/bin/env python3
"""Make a Jupyter notebook from a Python script with cells marked by ``# %%``.

The "percent" format, as used by VS Code, Spyder, PyCharm and jupytext: a line
``# %%`` starts a code cell, ``# %% [markdown]`` a Markdown cell whose lines are
comments (``# text``). Text before the first marker is a code cell, unless it is only
comments (such as the ``# gotm-case:`` line of the examples). No dependencies.

    python tools/py2ipynb.py python/examples/nudge_sst.py [notebook.ipynb]
"""

import json
import re
import sys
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


def main(argv):
    if len(argv) not in (2, 3):
        sys.exit(__doc__)
    src = Path(argv[1])
    dst = Path(argv[2]) if len(argv) == 3 else src.with_suffix(".ipynb")
    dst.write_text(json.dumps(notebook(src.read_text()), indent=1, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    main(sys.argv)
