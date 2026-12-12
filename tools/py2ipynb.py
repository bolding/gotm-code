#!/usr/bin/env python3
"""Make a Jupyter notebook from a Python script with cells marked by ``# %%``.

The code is python/gotm/notebook.py (also ``gotm-py notebook``); this script loads it
directly, so it runs without the compiled package (e.g. in the documentation build).

    python tools/py2ipynb.py python/examples/nudge_sst.py [notebook.ipynb]
"""

import importlib.util
import sys
from pathlib import Path

_spec = importlib.util.spec_from_file_location(
    "gotm_notebook", Path(__file__).resolve().parents[1] / "python" / "gotm" / "notebook.py")
_nb = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_nb)
notebook = _nb.notebook


def main(argv):
    if len(argv) not in (2, 3):
        sys.exit(__doc__)
    _nb.convert(argv[1], argv[2] if len(argv) == 3 else None)


if __name__ == "__main__":
    main(sys.argv)
