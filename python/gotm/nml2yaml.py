"""Convert GOTM's turbulence namelist (gotmturb.nml) into the ``turbulence`` section of
a gotm.yaml. GOTM 7 reads YAML only.

    gotm-py nml2yaml gotmturb.nml -o turbulence.yaml

Every setting of the namelist goes to the setting of the same name in the YAML tree:
the namelist groups (``&turbulence``, ``&bc``, ``&turb_param``, ``&generic``,
``&keps``, ``&kw``, ``&my``, ``&scnd``, ``&iw``) are its sections; ``&turbulence`` is
the section itself. A few settings were renamed in the YAML configuration
(:data:`RENAMED`); those it does not have are left out and reported (:data:`DROPPED`).
Anything else unknown stops the conversion.

(Written for MBW's mbw-gotm and moved here, so that hosts need not know about
namelists.)
"""

import argparse
import os
import re
import sys
from typing import Optional, Sequence

import yaml

#: (namelist group, name) -> name in the group's YAML section
RENAMED = {
    ("my", "my_length"): "length",
    ("scnd", "scnd_method"): "method",
    ("iw", "iw_model"): "method",
    ("iw", "klimiw"): "klim",
    ("iw", "numiw"): "num",
    ("iw", "nuhiw"): "nuh",
}
#: namelist settings that the YAML configuration does not have
DROPPED = {("my", "new_constr"), ("bc", "kb_ubc"), ("bc", "kb_lbc")}
#: the settings of the YAML turbulence section, per group (checked against GOTM's
#: full configuration by the tests)
KNOWN = {
    "turbulence": ["turb_method", "tke_method", "len_scale_method", "stab_method"],
    "bc": ["k_ubc", "k_lbc", "psi_ubc", "psi_lbc", "ubc_type", "lbc_type"],
    "turb_param": ["cm0_fix", "Prandtl0_fix", "cw", "compute_kappa", "kappa", "compute_c3", "Ri_st",
                   "length_lim", "galp", "const_num", "const_nuh", "k_min", "eps_min", "kb_min", "epsb_min"],
    "generic": ["compute_param", "gen_m", "gen_n", "gen_p", "cpsi1", "cpsi2", "cpsi3minus", "cpsi3plus",
                "cpsix", "cpsi4", "sig_kpsi", "sig_psi", "gen_d", "gen_alpha", "gen_l"],
    "keps": ["ce1", "ce2", "ce3minus", "ce3plus", "cex", "ce4", "sig_k", "sig_e", "sig_peps"],
    "kw": ["cw1", "cw2", "cw3minus", "cw3plus", "cwx", "cw4", "sig_kw", "sig_w"],
    "my": ["e1", "e2", "e3", "ex", "e6", "sq", "sl", "length"],
    "scnd": ["method", "kb_method", "epsb_method", "scnd_coeff", "cc1", "cc2", "cc3", "cc4", "cc5", "cc6",
             "ct1", "ct2", "ct3", "ct4", "ct5", "ctt"],
    "iw": ["method", "alpha", "klim", "rich_cr", "numshear", "num", "nuh"],
}


def parse_namelists(text: str) -> dict:
    """{group: {name: value}} of a Fortran namelist file (what GOTM's files use:
    numbers, logicals, quoted strings, ``!`` comments)."""
    text = "\n".join(line.split("!", 1)[0] for line in text.splitlines())
    groups = {}
    for m in re.finditer(r"&(\w+)(.*?)/", text, re.S):
        body = {}
        for k, v in re.findall(r"(\w+)\s*=\s*('[^']*'|\"[^\"]*\"|[^,\n=]+?)\s*(?:,|\n|$)", m.group(2)):
            body[k.strip()] = _value(v.strip())
        groups[m.group(1).lower()] = body
    return groups


def _value(v: str):
    low = v.lower()
    if low in (".true.", "t", ".t."):
        return True
    if low in (".false.", "f", ".f."):
        return False
    if v[:1] in "'\"":
        return v[1:-1]
    try:
        return int(v)
    except ValueError:
        return float(low.replace("d", "e"))


def convert(text: str) -> tuple:
    """The namelist text as (the turbulence section (dict), the settings left out)."""
    known = {g: {n.lower(): n for n in names} for g, names in KNOWN.items()}
    out, dropped = {}, []
    for group, settings in parse_namelists(text).items():
        if group not in known:
            raise ValueError(f"unknown namelist group &{group}")
        for name, value in settings.items():
            key = (group, name.lower())
            if key in DROPPED:
                dropped.append(f"{group}.{name}")
                continue
            yname = RENAMED.get(key, name)
            if yname.lower() not in known[group]:
                raise ValueError(f"unknown setting {name} in &{group}")
            yname = known[group][yname.lower()]
            section = out if group == "turbulence" else out.setdefault(group, {})
            section[yname] = value
    return out, dropped


def convert_file(path: str) -> tuple:
    """:func:`convert` for a file (GOTM's namelist files are not always UTF-8)."""
    with open(path, encoding="latin-1") as f:
        return convert(f.read())


def to_yaml(turbulence: dict, dropped=(), source: str = "") -> str:
    """The YAML text (a ``turbulence:`` section) for :func:`convert`'s result."""
    head = f"# GOTM turbulence settings, converted from {source} by gotm-py nml2yaml\n" if source else ""
    if dropped:
        head += f"# left out (not in GOTM's YAML configuration): {', '.join(dropped)}\n"
    return head + yaml.safe_dump({"turbulence": turbulence}, sort_keys=False, default_flow_style=False)


def add_arguments(p: argparse.ArgumentParser):
    """Add the arguments of the conversion to the argument parser *p*."""
    p.add_argument("namelist", help="gotmturb.nml")
    p.add_argument("-o", "--output", help="YAML file to write (default: standard output)")


def run(args) -> int:
    """Convert the namelist ``args.namelist`` and write the YAML to ``args.output`` (default:
    standard output)."""
    turbulence, dropped = convert_file(args.namelist)
    text = to_yaml(turbulence, dropped, os.path.basename(args.namelist))
    if args.output:
        with open(args.output, "w") as f:
            f.write(text)
    else:
        sys.stdout.write(text)
    return 0


def main(argv: Optional[Sequence[str]] = None) -> int:
    """``python -m gotm.nml2yaml``: convert a namelist given on the command line."""
    p = argparse.ArgumentParser(prog="python -m gotm.nml2yaml", description=__doc__.split("\n\n")[0])
    add_arguments(p)
    return run(p.parse_args(argv))


if __name__ == "__main__":
    sys.exit(main())
