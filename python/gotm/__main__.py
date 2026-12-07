"""``python -m gotm``: the command line tool, as ``gotm-py`` (:func:`gotm.cli.main`)."""

import sys

from .cli import main

if __name__ == "__main__":
    sys.exit(main())
