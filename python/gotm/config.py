"""GOTM configuration (``gotm.yaml``) as a Python object.

Load a configuration, change it, and run with it::

    cfg = gotm.Config.load("gotm.yaml")
    cfg["turbulence/turb_method"] = "second_order"
    cfg["time/stop"] = "2000-01-10 00:00:00"
    sim = gotm.Simulation(cfg)

Settings are addressed by ``/``-separated paths. The Fortran code still reads
the configuration; :meth:`Config.write` produces the file it reads. Relative file
paths in the configuration are resolved against the simulation's working
directory, so the written file goes into that directory.
"""

import copy
import os
import re
from pathlib import Path
from typing import Any, Iterator, Mapping, Optional, Tuple, Union

import yaml


class _Loader(yaml.SafeLoader):
    """SafeLoader with GOTM's view of scalars: dates stay strings, and only true/false
    are booleans (YAML 1.1 would also turn on/off/yes/no into booleans, but GOTM uses
    e.g. ``method: off`` as an option name)."""


class _Dumper(yaml.SafeDumper):
    """SafeDumper with the same resolvers, so such strings are written unquoted."""


_BOOL = re.compile(r"^(?:true|True|TRUE|false|False|FALSE)$")


def _bool(loader, node):
    return loader.construct_scalar(node).lower() == "true"


for _cls in (_Loader, _Dumper):
    _cls.yaml_implicit_resolvers = {
        k: [(tag, rx) for tag, rx in v if tag not in ("tag:yaml.org,2002:timestamp", "tag:yaml.org,2002:bool")]
        for k, v in yaml.SafeLoader.yaml_implicit_resolvers.items()
    }
    _cls.add_implicit_resolver("tag:yaml.org,2002:bool", _BOOL, list("tTfF"))
_Loader.add_constructor("tag:yaml.org,2002:bool", _bool)
# An empty setting (e.g. "input:") is written back empty, not as "null", which GOTM rejects.
_Dumper.add_representer(type(None), lambda dumper, _: dumper.represent_scalar("tag:yaml.org,2002:null", ""))


class Config:
    """A GOTM configuration: a nested dictionary with path-based access."""

    def __init__(self, data: Optional[Mapping] = None, path: Optional[Union[str, os.PathLike]] = None):
        self.data = copy.deepcopy(dict(data or {}))
        #: the file this configuration was loaded from (if any)
        self.path = Path(path) if path is not None else None

    @classmethod
    def load(cls, path: Union[str, os.PathLike] = "gotm.yaml") -> "Config":
        """Read a configuration from a YAML file. Dates stay strings and only true/false are
        booleans, as GOTM reads them."""
        with open(path) as f:
            data = yaml.load(f, Loader=_Loader) or {}
        return cls(data, path)

    def copy(self) -> "Config":
        """An independent copy (the settings are copied deeply)."""
        return Config(self.data, self.path)

    # ------------------------------------------------------------------
    @staticmethod
    def _split(key: str):
        parts = [p for p in key.split("/") if p]
        if not parts:
            raise KeyError("empty setting path")
        return parts

    def __getitem__(self, key: str) -> Any:
        node = self.data
        for p in self._split(key):
            if not isinstance(node, dict) or p not in node:
                raise KeyError(key)
            node = node[p]
        return node

    def get(self, key: str, default: Any = None) -> Any:
        """The setting at the path ``key`` (e.g. ``"time/dt"``), or ``default`` if it is not set."""
        try:
            return self[key]
        except KeyError:
            return default

    def __setitem__(self, key: str, value: Any):
        parts = self._split(key)
        node = self.data
        for p in parts[:-1]:
            child = node.get(p)
            if not isinstance(child, dict):
                child = node[p] = {}
            node = child
        node[parts[-1]] = value

    def __delitem__(self, key: str):
        parts = self._split(key)
        node = self.data
        for p in parts[:-1]:
            node = node[p]
        del node[parts[-1]]

    def __contains__(self, key: str) -> bool:
        try:
            self[key]
        except KeyError:
            return False
        return True

    def update(self, settings: Mapping[str, Any]):
        """Set several settings at once: ``{"time/dt": 600, "grid/nlev": 50}``."""
        for k, v in settings.items():
            self[k] = v

    def items(self) -> Iterator[Tuple[str, Any]]:
        """All leaf settings as (path, value)."""

        def walk(node, prefix):
            for k, v in node.items():
                p = f"{prefix}/{k}" if prefix else str(k)
                if isinstance(v, dict) and v:
                    yield from walk(v, p)
                else:
                    yield p, v

        return walk(self.data, "")

    # ------------------------------------------------------------------
    def dump(self) -> str:
        """The configuration as YAML text, in GOTM's form (empty settings stay empty)."""
        return yaml.dump(self.data, Dumper=_Dumper, sort_keys=False, default_flow_style=False)

    def write(self, path: Union[str, os.PathLike]) -> Path:
        """Write the configuration as YAML to ``path``; returns the path."""
        path = Path(path)
        path.write_text(self.dump())
        return path

    def __repr__(self):
        src = f" from {self.path}" if self.path else ""
        return f"<gotm.Config{src}: {len(list(self.items()))} settings>"
