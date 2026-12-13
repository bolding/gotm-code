#!/usr/bin/env python
"""The cmake command for a GOTM build, from named configurations in build_config.yaml.

    python tools/configure.py --list                     switches, components, configurations
    python tools/configure.py minimal debug              print the cmake command
    python tools/configure.py all-components --run       (in build/all-components)
    python tools/configure.py python -D GOTM_USE_CVMIX=ON
    python tools/configure.py --presets                  write CMakePresets.json (in git)
    python tools/configure.py --user-presets --build-root /tmp/gotm-model/build
                                                         CMakeUserPresets.json (yours): <preset>-local,
                                                         building in /tmp/gotm-model/build/<preset>
                                                         (or GOTM_BUILD_ROOT=..., git config gotm.buildroot)
    python tools/configure.py --user-presets --name gcc14 -D CMAKE_Fortran_COMPILER=gfortran-14
                                                         add a set for another compiler

CMakePresets.json is the project's (in git; a test checks that it is in step with
build_config.yaml): every preset builds in build/<name>. Your own settings (another
build root, compiler, your checkout of an external) go into CMakeUserPresets.json (not in
git): presets <preset>-<name> that inherit the project's. The same scheme as MBW's.

The switches are read from CMake itself: the option()s of the CMakeLists.txt files and,
for the external components, the OPTION of externals_add(...) in CMakeLists.txt. So the
tool works on any branch and cannot get out of step with CMake; build_config.yaml only
names combinations of switches. Configurations given later, and -D, override earlier ones.
"""

import argparse
import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / "build_config.yaml"
SKIP_DIRS = {"extern", "submodules", ".git", "_deps"}

_OPTION = re.compile(r'\boption\(\s*([A-Za-z_][A-Za-z0-9_]*)\s+"([^"]*)"\s*([A-Za-z0-9_${}]*)\s*\)', re.S)
_ON = {"ON", "TRUE", "YES", "1", "Y"}
_OFF = {"OFF", "FALSE", "NO", "0", "N", ""}


class ConfigError(RuntimeError):
    """An unknown configuration, switch or component."""


def _cmake_files(root: Path):
    for path in sorted(root.rglob("CMakeLists.txt")):
        rel = path.relative_to(root)
        if any(part in SKIP_DIRS or part.startswith("build") for part in rel.parts[:-1]):
            continue
        yield path


def _strip_comments(text: str) -> str:
    """CMake text without # comments (a # inside a quoted string is kept)."""
    out = []
    for line in text.splitlines():
        quoted = False
        for i, ch in enumerate(line):
            if ch == '"' and (i == 0 or line[i - 1] != "\\"):
                quoted = not quoted
            elif ch == "#" and not quoted:
                line = line[:i]
                break
        out.append(line)
    return "\n".join(out)


def read_options(root: Path = ROOT) -> dict:
    """GOTM's switches: {name: (description, default, file)} from the option()s of the
    CMakeLists.txt files. A switch declared more than once with different defaults (e.g.
    per platform) gets the default "ON/OFF (platform)"."""
    options = {}
    for path in _cmake_files(root):
        for name, doc, default in _OPTION.findall(_strip_comments(path.read_text())):
            default = default or "OFF"
            if name in options:
                if options[name][1] != default:
                    options[name] = (options[name][0], "ON/OFF (platform)", options[name][2])
                continue
            options[name] = (" ".join(doc.split()), default, str(path.relative_to(root)))
    return options


def _calls(text: str, command: str):
    """The argument lists of the calls of ``command`` in CMake text, as lists of words
    (quoted strings may contain parentheses and blanks)."""
    for m in re.finditer(r"\b" + re.escape(command) + r"\s*\(", text):
        i, depth, quoted, word, words = m.end(), 1, False, "", []
        while i < len(text) and depth:
            ch = text[i]
            if quoted:
                if ch == '"' and text[i - 1] != "\\":
                    quoted = False
                else:
                    word += ch
            elif ch == '"':
                quoted = True
            elif ch == "(":
                depth += 1
                word += ch
            elif ch == ")":
                depth -= 1
                if depth:
                    word += ch
            elif ch.isspace():
                if word:
                    words.append(word)
                word = ""
            else:
                word += ch
            i += 1
        if word:
            words.append(word)
        yield words


def read_components(root: Path = ROOT, extra=None) -> dict:
    """External components with a switch: {name: option} from externals_add(... OPTION X)
    in CMakeLists.txt, plus ``extra`` ({name: option}, from build_config.yaml)."""
    components = {}
    text = _strip_comments((root / "CMakeLists.txt").read_text())
    for words in _calls(text, "externals_add"):
        if "OPTION" in words[:-1]:
            components[words[0]] = words[words.index("OPTION") + 1]
    components.update(extra or {})
    return components


def _value(v) -> str:
    if v is True:
        return "ON"
    if v is False:
        return "OFF"
    return str(v)


def resolve(names, config: dict, options: dict, components: dict, defines=()):
    """The CMake cache variables of the configurations ``names`` (in order), then ``defines``
    (NAME=VALUE): an ordered dict. Unknown configurations, switches and components are errors."""
    configurations = config.get("configurations") or {}
    result = {}
    for name in names:
        if name not in configurations:
            raise ConfigError(f"unknown configuration '{name}' (known: {', '.join(configurations)})")
        c = configurations[name] or {}
        unknown = set(c) - {"description", "options", "components", "cmake", "modifier"}
        if unknown:
            raise ConfigError(f"configuration '{name}': unknown keys {sorted(unknown)}")
        wanted = c.get("components")
        if wanted == "all":
            for comp, opt in components.items():
                if opt in options:          # absent on this branch: skipped
                    result[opt] = "ON"
        elif wanted:
            for comp in wanted:
                if comp not in components:
                    raise ConfigError(f"configuration '{name}': unknown component '{comp}' "
                                      f"(known: {', '.join(components)})")
                if components[comp] not in options:
                    raise ConfigError(f"configuration '{name}': component '{comp}' has no switch "
                                      f"{components[comp]} in this source tree")
                result[components[comp]] = "ON"
        for opt, v in (c.get("options") or {}).items():
            if opt not in options:
                raise ConfigError(f"configuration '{name}': unknown switch '{opt}' "
                                  "(see --list; other CMake variables go under 'cmake')")
            result[opt] = _value(v)
        for var, v in (c.get("cmake") or {}).items():
            result[var] = _value(v)
    for d in defines:
        if "=" not in d:
            raise ConfigError(f"-D {d}: expected NAME=VALUE")
        var, v = d.split("=", 1)
        result[var.split(":", 1)[0]] = v
    for opt, v in result.items():
        if opt in options and v.upper() not in _ON | _OFF:
            raise ConfigError(f"{opt} is a switch: ON or OFF, not '{v}'")
    return result


def cmake_command(variables: dict, build_dir: str, generator: str = "", source: str = ".") -> list:
    cmd = ["cmake", "-S", source, "-B", build_dir]
    if generator:
        cmd += ["-G", generator]
    cmd += [f"-D{k}={v}" for k, v in variables.items()]
    return cmd


PRESETS = ROOT / "CMakePresets.json"            # the project's, in git
USER_PRESETS = ROOT / "CMakeUserPresets.json"   # your own, not in git
STANDARD = "standard"          # the configuration used when none is named
VENDOR = "gotm/configure.py"   # marks a presets file written by this tool


def _git_config(key: str) -> str:
    try:
        r = subprocess.run(["git", "-C", str(ROOT), "config", key], capture_output=True, text=True)
    except OSError:
        return ""
    return r.stdout.strip() if r.returncode == 0 else ""


def build_root(config: dict, given: str = None) -> str:
    """The folder of all builds: --build-root, else $GOTM_BUILD_ROOT, else git config
    gotm.buildroot, else defaults.build_dir of build_config.yaml, else build. CMake takes
    the same default (GOTM_BUILD_ROOT)."""
    return (given or os.environ.get("GOTM_BUILD_ROOT") or _git_config("gotm.buildroot")
            or (config.get("defaults") or {}).get("build_dir") or "build")


def _in_source(path: str) -> str:
    """A path for a presets file: absolute as it is, a relative one from ${sourceDir}."""
    return path if os.path.isabs(path) else "${sourceDir}/" + path


def default_build_dir(configurations, build_dir: str = "build") -> str:
    """build for the standard build (as cmake -B build), build/<a>-<b> for named
    configurations: the folder the preset of that name uses."""
    if not configurations or list(configurations) == [STANDARD]:
        return build_dir
    return f"{build_dir}/{'-'.join(configurations)}"


def presets(config: dict, options: dict, components: dict) -> dict:
    """CMake presets (version 3, CMake >= 3.21) for every configuration of build_config.yaml
    and every combination of its 'presets' section: configure, build and test presets of the
    same name, each with its own build directory build/<name> (the project's file: a
    build root of your own goes into user_presets).
    Modifiers (debug, release: 'modifier: true') are only part of combinations."""
    defaults = config.get("defaults") or {}
    build_dir = (config.get("defaults") or {}).get("build_dir") or "build"
    generator = defaults.get("generator") or ""
    named = {name: [name] for name, c in (config.get("configurations") or {}).items()
             if not (c or {}).get("modifier")}
    for name, parts in (config.get("presets") or {}).items():
        if name in named:
            raise ConfigError(f"preset '{name}' has the name of a configuration")
        named[name] = list(parts)
    configure_presets, build_presets, test_presets = [], [], []
    for name, parts in named.items():
        variables = resolve(parts, config, options, components)
        descr = " + ".join(parts) if len(parts) > 1 else \
            ((config["configurations"][name] or {}).get("description") or name)
        p = {"name": name, "displayName": descr, "description": descr,
             "binaryDir": _in_source(f"{build_dir}/{name}"),
             "cacheVariables": {**variables, "GOTM_BUILD_ROOT": _in_source(build_dir)}}
        if generator:
            p["generator"] = generator
        configure_presets.append(p)
        build_presets.append({"name": name, "configurePreset": name})
        test_presets.append({"name": name, "configurePreset": name, "output": {"outputOnFailure": True}})
    return {"version": 3, "cmakeMinimumRequired": {"major": 3, "minor": 21, "patch": 0},
            "vendor": {VENDOR: {"source": "build_config.yaml",
                                "note": "generated by tools/configure.py --presets; edit build_config.yaml"}},
            "configurePresets": configure_presets, "buildPresets": build_presets,
            "testPresets": test_presets}


def user_presets(project: dict, defines=(), name: str = "local", existing: dict = None,
                 root: str = None) -> dict:
    """Your own presets: <preset>-<name> for every preset of the project's file, inheriting it,
    adding ``defines`` (NAME=VALUE: a compiler such as CMAKE_Fortran_COMPILER=gfortran-14,
    your checkout of an external, ...) and building in <root>/<preset>, or
    <root>/<preset>-<name> with defines (CMake cannot change the compiler of a build
    directory). ``root``: the build root (default build/ in the source tree). CMake reads
    CMakePresets.json with them, so the names must differ. The presets of ``existing`` (the
    file as it is) with other names are kept: one set per compiler or build root."""
    if not re.fullmatch(r"[A-Za-z0-9_.]+", name or ""):
        raise ConfigError(f"--name {name!r}: letters, digits, _ and . only")
    variables = {}
    for d in defines or ():
        if "=" not in d:
            raise ConfigError(f"-D {d}: expected NAME=VALUE")
        k, v = d.split("=", 1)
        variables[k.split(":", 1)[0]] = v
    root = root or "build"
    if not variables and root == "build":
        raise ConfigError("--user-presets: give a build root (--build-root, GOTM_BUILD_ROOT, "
                          "git config gotm.buildroot) or settings (-D NAME=VALUE)")
    suffix = "-" + name
    kept = {kind: [p for p in (existing or {}).get(kind, []) if not p["name"].endswith(suffix)]
            for kind in ("configurePresets", "buildPresets", "testPresets")}
    configure_presets, build_presets, test_presets = [], [], []
    for p in project["configurePresets"]:
        pname = p["name"] + suffix
        folder = f"{root}/{p['name']}" + (suffix if variables else "")
        configure_presets.append({"name": pname, "inherits": p["name"],
                                  "displayName": f"{p['displayName']} ({name})",
                                  "binaryDir": _in_source(folder),
                                  "cacheVariables": {**variables, "GOTM_BUILD_ROOT": _in_source(root)}})
        build_presets.append({"name": pname, "configurePreset": pname})
        test_presets.append({"name": pname, "configurePreset": pname, "output": {"outputOnFailure": True}})
    return {"version": 3,
            "vendor": {VENDOR: {"note": "generated by tools/configure.py --user-presets"}},
            "configurePresets": kept["configurePresets"] + configure_presets,
            "buildPresets": kept["buildPresets"] + build_presets,
            "testPresets": kept["testPresets"] + test_presets}


def write_presets(data: dict, path: Path = USER_PRESETS, force: bool = False) -> Path:
    """Write the presets; a presets file not written by this tool is kept unless ``force``."""
    if path.exists() and not force:
        try:
            ours = VENDOR in (json.loads(path.read_text()).get("vendor") or {})
        except ValueError:
            ours = False
        if not ours:
            raise ConfigError(f"{path} was not written by tools/configure.py: not overwritten (--force)")
    path.write_text(json.dumps(data, indent=2) + "\n")
    return path


def load_config(path: Path = CONFIG) -> dict:
    try:
        import yaml
    except ImportError:
        sys.exit("tools/configure.py needs PyYAML (pip install pyyaml)")
    return yaml.safe_load(path.read_text()) or {}


def _list(config, options, components):
    print("Switches (option() in CMake):")
    for name, (doc, default, where) in sorted(options.items()):
        print(f"  {name:28s} {default:4s} {doc}  [{where}]")
    print("\nComponents with a switch:")
    for comp, opt in components.items():
        state = "" if opt in options else "  (not in this source tree)"
        print(f"  {comp:16s} {opt}{state}")
    print("\nConfigurations (build_config.yaml):")
    for name, c in (config.get("configurations") or {}).items():
        mark = "  (modifier)" if (c or {}).get("modifier") else ""
        print(f"  {name:16s} {(c or {}).get('description', '')}{mark}")
    if config.get("presets"):
        print("\nCombinations (presets in build_config.yaml):")
        for name, parts in config["presets"].items():
            print(f"  {name:24s} {' + '.join(parts)}")


def main(argv=None):
    p = argparse.ArgumentParser(description=(__doc__ or "").split("\n\n")[0])
    p.add_argument("configurations", nargs="*", help="names from build_config.yaml (in order)")
    p.add_argument("-B", dest="build_dir", help="build directory (default from build_config.yaml)")
    p.add_argument("--build-root", metavar="DIR",
                   help="folder of all builds (default: $GOTM_BUILD_ROOT, git config gotm.buildroot, "
                        "build_dir of build_config.yaml, "
                        "else build); e.g. /tmp/gotm-model/build")
    p.add_argument("-G", dest="generator", help="CMake generator (default from build_config.yaml)")
    p.add_argument("-D", dest="defines", action="append", default=[], metavar="NAME=VALUE",
                   help="a further CMake variable (overrides the configurations)")
    p.add_argument("--config", type=Path, default=CONFIG, help="the configurations file")
    p.add_argument("--list", action="store_true", help="list switches, components and configurations")
    p.add_argument("--run", action="store_true", help="run cmake instead of printing the command")
    p.add_argument("--presets", action="store_true",
                   help="write CMakePresets.json (in git): a CMake preset per configuration and "
                        "combination, in build/<name> (cmake --preset NAME; IDEs list them)")
    p.add_argument("--user-presets", action="store_true",
                   help="write CMakeUserPresets.json (not in git): <preset>-<name>, the project's presets "
                        "in your build root (--build-root) and/or with the -D settings added "
                        "(e.g. CMAKE_Fortran_COMPILER=gfortran-14); other sets in the file are kept")
    p.add_argument("--name", default="local",
                   help="--user-presets: the name of the set, <preset>-<name> (default local; e.g. gcc14)")
    p.add_argument("--force", action="store_true", help="overwrite a presets file written by hand")
    a = p.parse_args(argv)

    config = load_config(a.config)
    options = read_options(ROOT)
    components = read_components(ROOT, config.get("components"))
    if a.list:
        _list(config, options, components)
        return 0
    if a.presets or a.user_presets:
        try:
            if a.presets and (a.defines or a.build_root):
                raise ConfigError("CMakePresets.json is shared: put local settings (-D, --build-root) "
                                  "in CMakeUserPresets.json with --user-presets")
            project = presets(config, options, components)
            written = []
            if a.presets:
                written.append(write_presets(project, PRESETS, a.force))
            if a.user_presets:
                existing = None
                if USER_PRESETS.exists():
                    try:
                        existing = json.loads(USER_PRESETS.read_text())
                    except ValueError:
                        existing = None
                    if VENDOR not in ((existing or {}).get("vendor") or {}):
                        existing = None          # written by hand: write_presets refuses (--force)
                written.append(write_presets(
                    user_presets(project, a.defines, a.name, existing, build_root(config, a.build_root)),
                    USER_PRESETS, a.force))
        except ConfigError as e:
            print(f"configure.py: {e}", file=sys.stderr)
            return 2
        for path in written:
            n = len(json.loads(path.read_text())["configurePresets"])
            print(f"{path.name}: {n} presets (cmake --list-presets; cmake --preset NAME)")
        return 0
    defaults = config.get("defaults") or {}
    try:
        variables = resolve(a.configurations or [STANDARD], config, options, components, a.defines)
    except ConfigError as e:
        print(f"configure.py: {e}", file=sys.stderr)
        return 2
    root = build_root(config, a.build_root)
    build_dir = a.build_dir or default_build_dir(a.configurations, root)
    if root != "build":
        variables = {**variables, "GOTM_BUILD_ROOT": os.path.abspath(root)}
    generator = a.generator if a.generator is not None else (defaults.get("generator") or "")
    cmd = cmake_command(variables, build_dir, generator, str(ROOT) if a.run else ".")
    if not a.run:
        print(shlex.join(cmd))
        return 0
    print("+", shlex.join(cmd), flush=True)
    return subprocess.call(cmd)


if __name__ == "__main__":
    sys.exit(main())
