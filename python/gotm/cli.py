"""The ``gotm-py`` command (also ``python -m gotm``).

``gotm-py run`` accepts the same options as the Fortran ``gotm`` executable.
"""

import argparse
import logging
import sys
import time

from . import _gotm
from ._version import __version__


def _run(args):
    from .simulation import Simulation

    detail = {"minimal": 0, "default": 1, "full": 2}[args.detail]
    if args.write_yaml or args.write_schema or args.list_variables:
        # Configuration-only actions: GOTM writes the file (or the list) and exits.
        _gotm.configure(
            args.yaml_file,
            output_id=args.output_id,
            write_yaml=args.write_yaml or "",
            detail=detail,
            write_schema=args.write_schema or "",
            list_variables=args.list_variables,
            ignore_unknown_config=args.ignore_unknown_config,
        )
        _gotm.initialize()
        return 0
    t0 = time.perf_counter()
    commit, _ = _gotm.version()
    logging.getLogger("gotm").info(f"GOTM {commit} ({_gotm.build_type()} build) started on "
                                   f"{time.strftime('%Y/%m/%d at %H:%M:%S')} (Python {__version__})")
    sim = Simulation(args.yaml_file, output_id=args.output_id, ignore_unknown_config=args.ignore_unknown_config,
                     python_io=args.python_io)
    sim.run(progress=not args.quiet)
    logging.getLogger("gotm").info(f"Wall clock time: {time.perf_counter() - t0:.2f} s")
    return 0


def _info(args):
    commit, branch = _gotm.version()
    print(f"gotm (Python) {__version__}")
    print(f"GOTM Fortran: {commit} ({branch}), {_gotm.build_type()} build")
    print("Compiled-in components: " + ", ".join(k for k, v in _gotm.features().items() if v))
    return 0


def main(argv=None):
    """Run ``gotm-py`` with the arguments *argv* (default: the command line); return the exit
    status. Subcommands: ``run``, ``update``, ``notebook`` and ``info``."""
    parser = argparse.ArgumentParser(prog="gotm-py", description="General Ocean Turbulence Model")
    parser.add_argument("--version", action="version", version=__version__)
    sub = parser.add_subparsers(dest="command", required=True)

    p = sub.add_parser("run", help="run a simulation (same options as the gotm executable)")
    p.add_argument("yaml_file", nargs="?", default="gotm.yaml", help="configuration file (default gotm.yaml)")
    p.add_argument("--ignore_unknown_config", action="store_true", help="ignore unknown settings in the configuration")
    p.add_argument("-l", "--list_variables", action="store_true", help="list all variables available for output")
    p.add_argument("--output_id", default="", help="append to output file names, before the extension")
    p.add_argument("--write_yaml", metavar="FILE", help="save the yaml configuration to FILE")
    p.add_argument("--detail", choices=("minimal", "default", "full"), default="default",
                   help="settings to include in the saved yaml file")
    p.add_argument("--write_schema", metavar="FILE", help="save the configuration schema (xml) to FILE")
    p.add_argument("--python-io", action="store_true",
                   help="the Python road: Python reads the input files and writes the output")
    p.add_argument("-q", "--quiet", action="store_true", help="no progress report")
    p.set_defaults(func=_run)

    from . import update
    p = sub.add_parser("update", help="update configuration files from an older GOTM version")
    update.add_arguments(p)
    p.set_defaults(func=update.run)

    from . import notebook
    p = sub.add_parser("notebook", help="make Jupyter notebooks from scripts with # %%%% cells (the examples)")
    notebook.add_arguments(p)
    p.set_defaults(func=notebook.run)

    p = sub.add_parser("info", help="version and compiled-in components")
    p.set_defaults(func=_info)

    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
