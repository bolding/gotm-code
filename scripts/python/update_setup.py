#!/usr/bin/env python
"""Update gotm.yaml files from an older configuration version (GOTM 5 or 6) to GOTM 7's.

The same as `gotm-py update` (module gotm.update, python/gotm/update.py); this script also
works without the Python package installed, from the source tree (it needs PyYAML only):

    python scripts/python/update_setup.py gotm.yaml [--out new.yaml] [--gotm gotm]
"""

import argparse
import importlib.util
import sys
from pathlib import Path

source = Path(__file__).resolve().parents[2] / "python" / "gotm" / "update.py"
if source.is_file():
    spec = importlib.util.spec_from_file_location("gotm_update", source)
    update = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(update)
else:
    from gotm import update

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    update.add_arguments(parser)
    sys.exit(update.run(parser.parse_args()))
