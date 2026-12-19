"""Update a GOTM configuration (``gotm.yaml``) from an older configuration version.

The configuration format has a version number (``version:`` at the top of
``gotm.yaml``); GOTM 7 reads version 7. Configurations of GOTM 5 (version 5, or no
``version`` setting) and GOTM 6 (version 6) are updated step by step: settings that
were renamed or moved get their new place, and a few options their new values::

    gotm-py update gotm.yaml                      # in place
    gotm-py update old.yaml --out gotm.yaml
    gotm-py update gotm.yaml --gotm gotm          # then let GOTM add comments and defaults

With ``--gotm``, the updated file is passed through ``gotm --write_yaml``, which
writes every setting with its documentation. That executable writes only the settings
of the components it was built with: settings of others (e.g. ``cvmix`` or ``ice``
in a build without CVMix or STIM) would be lost, so the update then stops and keeps
the file as it is, unless ``--allow-lost`` is given.

This module needs only PyYAML (not the compiled part of the package), so that
``scripts/python/update_setup.py`` can use it from the source tree.
"""

import copy
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path
from typing import List, Mapping, Optional, Tuple, Union

import yaml
import yaml.emitter
import yaml.scanner

#: the configuration version this module updates to (the one GOTM 7 reads)
LATEST_VERSION = 7


# ---------------------------------------------------------------------------
# YAML as GOTM reads and writes it (fortran-yaml): dates stay strings, only true/false
# are booleans, an unquoted * is a plain string (not an alias), empty stays empty.
# gotm.config uses the same _Loader and _Dumper.
class _Loader(yaml.SafeLoader):
    pass


class _Dumper(yaml.SafeDumper):
    pass


for _cls in (_Loader, _Dumper):
    _cls.yaml_implicit_resolvers = {
        k: [(tag, rx) for tag, rx in v if tag not in ("tag:yaml.org,2002:timestamp", "tag:yaml.org,2002:bool",
                                 "tag:yaml.org,2002:yaml")]  # a plain * is a string
        for k, v in yaml.SafeLoader.yaml_implicit_resolvers.items()
    }
    _cls.add_implicit_resolver(
        "tag:yaml.org,2002:bool", re.compile(r"^(?:true|True|TRUE|false|False|FALSE)$"), list("tTfF"))
_Loader.add_constructor("tag:yaml.org,2002:bool", lambda loader, node: str(loader.construct_scalar(node)).lower() == "true")
_Loader.fetch_alias = yaml.scanner.Scanner.fetch_plain  # GOTM writes e.g. "source: *" unquoted
_Dumper.add_representer(type(None), lambda dumper, _: dumper.represent_scalar("tag:yaml.org,2002:null", ""))
_dict_representer = _Dumper.yaml_representers[dict]
# fortran-yaml reads no flow style ({}): an empty section is written empty
_Dumper.add_representer(dict, lambda dumper, d: _dict_representer(dumper, d) if d
                        else dumper.represent_scalar("tag:yaml.org,2002:null", ""))


def _analyze_scalar(self, scalar):
    analysis = yaml.emitter.Emitter.analyze_scalar(self, scalar)
    if scalar == "*":
        analysis.allow_flow_plain = analysis.allow_block_plain = True
    return analysis


_Dumper.analyze_scalar = _analyze_scalar


def load(path: Union[str, os.PathLike]) -> dict:
    """Read a configuration file as a nested dictionary."""
    with open(path) as f:
        return yaml.load(f, Loader=_Loader) or {}


def dump(data: Mapping) -> str:
    """A configuration as YAML text, in the form GOTM reads."""
    return yaml.dump(dict(data), Dumper=_Dumper, sort_keys=False, default_flow_style=False, indent=2)


# ---------------------------------------------------------------------------
def _resolve(root, path, create=False):
    *parents, name = path.split("/")
    node = root
    for p in parents:
        if not isinstance(node.get(p), dict):
            if not create:
                return {}, name
            node[p] = {}
        node = node[p]
    return node, name


def _get(root, path, default=None):
    node, name = _resolve(root, path)
    return node.get(name, default)


def _delete(root, path):
    node, name = _resolve(root, path)
    node.pop(name, None)


def _set(root, path, value):
    node, name = _resolve(root, path, create=True)
    if isinstance(node.get(name), dict) and isinstance(value, dict):
        node[name].update(value)
    else:
        node[name] = value


def _move(root, path, newpath):
    node, name = _resolve(root, path)
    value = node.get(name)
    if value is not None:
        _set(root, newpath, value)
        del node[name]


def update(data: Mapping, notes: Optional[List[str]] = None) -> Tuple[dict, int]:
    """Update configuration settings to :data:`LATEST_VERSION`.

    Returns the updated settings (a new dictionary, ``version`` first) and the version
    they had (5 when the configuration has no ``version`` setting). A configuration of
    the latest version comes back unchanged, apart from fixes of settings that changed
    while the version stayed the same. Settings that could not be converted
    automatically and must be checked by hand are described in ``notes``, if given.
    """
    if notes is None:
        notes = []
    root = copy.deepcopy(dict(data))
    version = old = int(root.get("version", 5))
    if version > LATEST_VERSION:
        raise ValueError(f"configuration version {version} is newer than this GOTM ({LATEST_VERSION})")
    if version < 5:
        raise ValueError(f"configuration version {version}: only versions 5 (GOTM 5 and 6) and later "
                         "can be updated")
    if version == 5:
        _set(root, "temperature/constant_value", _get(root, "temperature/analytical/t_1", default=0.0))
        _set(root, "salinity/constant_value", _get(root, "salinity/analytical/s_1", default=0.0))
        _move(root, "temperature/analytical/z_t1", "temperature/two_layer/z_s")
        _move(root, "temperature/analytical/t_1", "temperature/two_layer/t_s")
        _move(root, "temperature/analytical/z_t2", "temperature/two_layer/z_b")
        _move(root, "temperature/analytical/t_2", "temperature/two_layer/t_b")
        _move(root, "temperature/analytical/obs_NN", "temperature/NN")
        if _get(root, "temperature/method") == 1:
            _set(root, "temperature/method", 10 + _get(root, "temperature/analytical/method", default=1))
        _delete(root, "temperature/analytical")
        _move(root, "salinity/analytical/z_s1", "salinity/two_layer/z_s")
        _move(root, "salinity/analytical/s_1", "salinity/two_layer/s_s")
        _move(root, "salinity/analytical/z_s2", "salinity/two_layer/z_b")
        _move(root, "salinity/analytical/s_2", "salinity/two_layer/s_b")
        _move(root, "salinity/analytical/obs_NN", "salinity/NN")
        if _get(root, "salinity/method") == 1:
            _set(root, "salinity/method", 10 + _get(root, "salinity/analytical/method", default=1))
        _delete(root, "salinity/analytical")
        _move(root, "surface/meteo", "surface")
        _move(root, "surface/waves", "waves")
        _move(root, "bottom/MaxItz0b", "bottom/max_it_z0b")
        _move(root, "turbulence/iw/model", "turbulence/iw/method")
        _move(root, "mimic_3d/ext_pressure/mode", "mimic_3d/ext_pressure/type")
        for d in ("dpdx", "dpdy"):
            _move(root, f"mimic_3d/ext_pressure/{d}/AmpM", f"mimic_3d/ext_pressure/{d}/tidal/amp_1")
            _move(root, f"mimic_3d/ext_pressure/{d}/PhaseM", f"mimic_3d/ext_pressure/{d}/tidal/phase_1")
            _move(root, f"mimic_3d/ext_pressure/{d}/AmpS", f"mimic_3d/ext_pressure/{d}/tidal/amp_2")
            _move(root, f"mimic_3d/ext_pressure/{d}/PhaseS", f"mimic_3d/ext_pressure/{d}/tidal/phase_2")
        _move(root, "mimic_3d/ext_pressure/PeriodM", "mimic_3d/ext_pressure/period_1")
        _move(root, "mimic_3d/ext_pressure/PeriodS", "mimic_3d/ext_pressure/period_2")
        for i in ("1", "2"):
            for s in ("period", "amp", "phase"):
                _move(root, f"mimic_3d/zeta/{s}_{i}", f"mimic_3d/zeta/tidal/{s}_{i}")
        _move(root, "eq_state/method", "eq_state/form")
        _move(root, "eq_state/mode", "eq_state/method")
        for s in ("T0", "S0", "p0", "dtr0", "dsr0"):
            _move(root, f"eq_state/{s}", f"eq_state/linear/{s}")
        # internal pressure: mode 0/1/2 is the type (gradients, bottom or surface plume)
        mode = _get(root, "mimic_3d/int_press/mode")
        if mode is not None:
            _delete(root, "mimic_3d/int_press/mode")
            if mode == 0:
                _set(root, "mimic_3d/int_press/type", "gradients")
            else:
                _set(root, "mimic_3d/int_press/type", "plume")
                _set(root, "mimic_3d/int_press/plume/type", "bottom" if mode == 1 else "surface")
        _move(root, "mimic_3d/int_press/plume_slope_x", "mimic_3d/int_press/plume/x_slope")
        _move(root, "mimic_3d/int_press/plume_slope_y", "mimic_3d/int_press/plume/y_slope")
        _move(root, "stokes_drift", "waves/stokes_drift")
        # integer options as names (the names stay valid when the numbers change)
        swr = {0: "constant", 2: "file", 3: "calculate"}
        if _get(root, "surface/swr/method") in swr:
            _set(root, "surface/swr/method", swr[_get(root, "surface/swr/method")])
        longwave = {0: "file", 1: "clark", 2: "hastenrath_lamb", 3: "bignami", 4: "berliand_berliand",
                    5: "josey1", 6: "josey2"}
        if _get(root, "surface/longwave_radiation/method") in longwave:
            _set(root, "surface/longwave_radiation/method", longwave[_get(root, "surface/longwave_radiation/method")])
        version = 6
    if version == 6:
        # the plume feature: internal pressure gradients in their own section
        _move(root, "mimic_3d/int_press", "mimic_3d/int_pressure")
        for s in ("dtdx", "dtdy", "dsdx", "dsdy"):
            _move(root, f"mimic_3d/int_pressure/{s}", f"mimic_3d/int_pressure/gradients/{s}")
        # TEOS-10 (GSW) for the equation of state
        old_form = _get(root, "eq_state/form")
        _delete(root, "eq_state/method")
        _delete(root, "eq_state/form")
        _delete(root, "eq_state/linear/rho0")
        _move(root, "eq_state", "equation_of_state")
        if old_form == "linear":
            _set(root, "equation_of_state/method", "linear_teos-10")
        elif old_form == "linear_custom":
            _set(root, "equation_of_state/method", "linear_custom")
        else:
            _set(root, "equation_of_state/method", "full_teos-10")
        _move(root, "physical_constants/rho_0", "equation_of_state/rho0")
        version = 7
    # Changes made while the version stayed 7 (2023-2024), for every version:
    # - dtr0, dsr0 (density change per K and per g/kg, kg/m^3/K) are alpha, beta (1/K,
    #   kg/g): alpha = -dtr0/rho0, beta = dsr0/rho0 (GOTM, December 2023)
    if _get(root, "equation_of_state/linear/dtr0") is not None or _get(root, "equation_of_state/linear/dsr0") is not None:
        rho0 = float(_get(root, "equation_of_state/rho0", default=1027.0))
        dtr0 = _get(root, "equation_of_state/linear/dtr0")
        dsr0 = _get(root, "equation_of_state/linear/dsr0")
        if dtr0 is not None:
            _set(root, "equation_of_state/linear/alpha", -float(dtr0) / rho0)
        if dsr0 is not None:
            _set(root, "equation_of_state/linear/beta", float(dsr0) / rho0)
        _delete(root, "equation_of_state/linear/dtr0")
        _delete(root, "equation_of_state/linear/dsr0")
    # - the prognostic buoyancy equation is gone (December 2023)
    _delete(root, "buoyancy")
    # - CVMix: the settings of cvmix/surface_layer/kpp are in cvmix/surface_layer (May 2024)
    kpp = _get(root, "cvmix/surface_layer/kpp")
    if isinstance(kpp, dict):
        for k, v in kpp.items():
            if k != "use":  # surface_layer/use switches it on
                _set(root, f"cvmix/surface_layer/{k}", v)
        _delete(root, "cvmix/surface_layer/kpp")
    # - the Stokes drift settings were reorganised (May 2024): the surface values us0 and
    #   vs0 moved from waves/stokes_drift/exponential up to waves/stokes_drift (the
    #   exponential and empirical sections themselves stay)
    for name in ("us0", "vs0"):
        old_value = _get(root, f"waves/stokes_drift/exponential/{name}")
        if old_value is None:
            continue
        if _get(root, f"waves/stokes_drift/{name}") is None:
            _set(root, f"waves/stokes_drift/{name}", old_value)
        else:
            notes.append(f"waves/stokes_drift: both {name} and exponential/{name} were given; "
                         f"{name} is kept, exponential/{name} dropped")
        _delete(root, f"waves/stokes_drift/exponential/{name}")
    # - the ISPRAMIX turbulence model was removed (January 2024), with its stability
    #   functions
    if _get(root, "turbulence/stab_method") == "eifler_schrimpf":
        notes.append("turbulence/stab_method: eifler_schrimpf (ISPRAMIX) was removed in 2024; "
                     "choose another method (constant, munk_anderson, schumann_gerz, icon)")
    # - STIM: the ice model "none" is "no_ice"
    if _get(root, "surface/ice/model") == "none":
        _set(root, "surface/ice/model", "no_ice")
    # - an output source "*" (all variables) is "/*" (September 2023): a plain * is a YAML
    #   alias, which GOTM's reader no longer accepts
    for name, spec in (root.get("output") or {}).items():
        for var in (spec or {}).get("variables") or []:
            if isinstance(var, dict) and var.get("source") == "*":
                var["source"] = "/*"
    root.pop("version", None)
    return {"version": version, **root}, old


def _leaves(node, prefix=""):
    for k, v in node.items():
        p = f"{prefix}/{k}" if prefix else str(k)
        if isinstance(v, dict) and v:
            yield from _leaves(v, p)
        else:
            yield p


def lost_settings(before: Mapping, after: Mapping) -> List[str]:
    """Settings (paths) present in ``before`` but missing in ``after``."""
    present = set(_leaves(after))
    return [p for p in _leaves(before) if p not in present]


def update_file(
    infile: Union[str, os.PathLike],
    outfile: Optional[Union[str, os.PathLike]] = None,
    gotm: Optional[str] = None,
    detail: str = "default",
    allow_lost: bool = False,
    log=print,
) -> bool:
    """Update the configuration file ``infile`` and write it to ``outfile`` (default: in place).

    With ``gotm`` (the path or name of a GOTM executable), the updated configuration
    is passed through ``gotm --write_yaml --detail <detail>``, which adds the
    documentation of every setting. If that loses settings (components the
    executable was not built with), nothing is written unless ``allow_lost``.
    Returns True if the file was written.
    """
    infile = Path(infile)
    outfile = Path(outfile) if outfile is not None else infile
    notes: List[str] = []
    try:
        settings, old = update(load(infile), notes)
    except ValueError as e:
        log(f"{infile}: {e}")
        return False
    log(f"{infile}: configuration version {old} -> {settings['version']}")
    for n in notes:
        log(f"{infile}: CHECK {n}")
    text = dump(settings)
    if gotm is not None:
        exe = shutil.which(gotm) or gotm
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "gotm.yaml"
            path.write_text(text)
            fabm_yaml = infile.parent / "fabm.yaml"
            if fabm_yaml.is_file():
                shutil.copyfile(fabm_yaml, Path(tmp) / "fabm.yaml")
            try:
                subprocess.run([exe, "--write_yaml", str(path), "--detail", detail], cwd=tmp, check=True,
                               capture_output=True, text=True)
            except (OSError, subprocess.CalledProcessError) as e:
                out = (getattr(e, "stdout", "") or "") + (getattr(e, "stderr", "") or "")
                log(f"{infile}: {exe} --write_yaml failed:\n" + ("\n".join(out.strip().splitlines()[-3:]) or str(e)))
                return False
            # with --detail full every setting is written; with minimal/default only the
            # ones that differ from the defaults or are always shown, so compare in full
            if detail != "full":
                full = Path(tmp) / "full.yaml"
                try:
                    subprocess.run([exe, str(path), "--write_yaml", str(full), "--detail", "full"], cwd=tmp,
                                   check=True, capture_output=True, text=True)
                except (OSError, subprocess.CalledProcessError) as e:
                    out = (getattr(e, "stdout", "") or "") + (getattr(e, "stderr", "") or "")
                    log(f"{infile}: {exe} --write_yaml --detail full failed:\n"
                        + ("\n".join(out.strip().splitlines()[-3:]) or str(e)))
                    return False
                lost = lost_settings(settings, load(full))
            else:
                lost = lost_settings(settings, load(path))
            if lost:
                log(f"{infile}: {exe} does not know {len(lost)} setting(s), probably of components it was "
                    "built without:\n  " + "\n  ".join(lost[:20]) + ("\n  ..." if len(lost) > 20 else ""))
                if not allow_lost:
                    log(f"{infile}: not written (use a GOTM built with these components, leave out --gotm, "
                        "or give --allow-lost)")
                    return False
            text = path.read_text()
    outfile.write_text(text)
    log(f"{infile}: written to {outfile}")
    return True


def add_arguments(p):
    """Add the arguments of ``gotm-py update`` to the argument parser *p*."""
    p.add_argument("infile", nargs="+", help="configuration file(s) to update")
    p.add_argument("--out", help="file to write (only with one input file; default: update in place)")
    p.add_argument("--gotm", metavar="EXE",
                   help="GOTM executable: pass the result through 'gotm --write_yaml' to add comments and defaults")
    p.add_argument("--detail", choices=("minimal", "default", "full"), default="default",
                   help="with --gotm: settings to include (default: default)")
    p.add_argument("--allow-lost", action="store_true",
                   help="with --gotm: write even if the executable drops settings it does not know")


def run(args) -> int:
    """``gotm-py update``: update configuration files; returns the exit status."""
    if args.out is not None and len(args.infile) > 1:
        print("--out can only be given with one input file")
        return 2
    ok = [update_file(f, args.out, gotm=args.gotm, detail=args.detail, allow_lost=args.allow_lost)
          for f in args.infile]
    return 0 if all(ok) else 1
