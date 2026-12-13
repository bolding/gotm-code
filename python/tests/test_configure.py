"""tools/configure.py: the cmake command from the configurations of build_config.yaml."""

import importlib.util

import json

import pytest

from test_simulation import ROOT

spec = importlib.util.spec_from_file_location("configure", ROOT / "tools" / "configure.py")
assert spec is not None and spec.loader is not None
configure = importlib.util.module_from_spec(spec)
spec.loader.exec_module(configure)


@pytest.fixture(scope="module")
def setup():
    config = configure.load_config(ROOT / "build_config.yaml")
    options = configure.read_options(ROOT)
    components = configure.read_components(ROOT, config.get("components"))
    return config, options, components


def test_switches_read_from_cmake(setup):
    _, options, components = setup
    assert {"GOTM_USE_FABM", "GOTM_USE_CVMIX", "GOTM_USE_STIM", "GOTM_BUILD_PYTHON"} <= set(options)
    assert options["GOTM_USE_FABM"][1] == "ON" and options["GOTM_USE_CVMIX"][1] == "OFF"
    # the components of build_config.yaml (and, from GOTM 8, externals_add(... OPTION ...))
    assert components["fabm"] == "GOTM_USE_FABM" and components["stim"] == "GOTM_USE_STIM"


def test_every_configuration_resolves(setup):
    config, options, components = setup
    for name in config["configurations"]:
        configure.resolve([name], config, options, components)


def test_order_and_overrides(setup):
    config, options, components = setup
    v = configure.resolve(["minimal", "debug"], config, options, components, ["GOTM_USE_FABM=ON"])
    assert v["GOTM_USE_FABM"] == "ON" and v["GOTM_USE_SEAGRASS"] == "OFF"
    assert v["CMAKE_BUILD_TYPE"] == "Debug"
    v = configure.resolve(["debug", "release"], config, options, components)
    assert v["CMAKE_BUILD_TYPE"] == "Release"
    cmd = configure.cmake_command(v, "b", "Ninja")
    assert cmd[:7] == ["cmake", "-S", ".", "-B", "b", "-G", "Ninja"] and "-DCMAKE_BUILD_TYPE=Release" in cmd


def test_all_components_only_switches_of_this_tree(setup):
    config, options, components = setup
    v = configure.resolve(["all-components"], config, options, components)
    assert v["GOTM_USE_FABM"] == v["GOTM_USE_CVMIX"] == v["GOTM_USE_STIM"] == "ON"
    assert all(k in options for k in v)


def test_errors(setup):
    config, options, components = setup
    with pytest.raises(configure.ConfigError, match="unknown configuration"):
        configure.resolve(["nosuch"], config, options, components)
    bad = {"configurations": {"x": {"options": {"GOTM_NO_SUCH_SWITCH": True}}}}
    with pytest.raises(configure.ConfigError, match="unknown switch"):
        configure.resolve(["x"], bad, options, components)
    with pytest.raises(configure.ConfigError, match="ON or OFF"):
        configure.resolve([], config, options, components, ["GOTM_USE_FABM=maybe"])


def test_cli_prints_command(capsys):
    assert configure.main(["minimal", "-B", "bmin"]) == 0
    out = capsys.readouterr().out
    assert out.startswith("cmake -S . -B bmin") and "-DGOTM_USE_FABM=OFF" in out


def test_presets(setup, tmp_path, monkeypatch):
    monkeypatch.delenv("GOTM_BUILD_ROOT", raising=False)
    monkeypatch.setattr(configure, "_git_config", lambda key: "")
    config, options, components = setup
    data = configure.presets(config, options, components)
    names = [p["name"] for p in data["configurePresets"]]
    standalone = {n for n, c in config["configurations"].items() if not (c or {}).get("modifier")}
    assert standalone <= set(names) and set(config.get("presets") or {}) <= set(names)
    by_name = {p["name"]: p for p in data["configurePresets"]}
    assert by_name["standard"]["binaryDir"] == "${sourceDir}/build/standard"
    assert by_name["standard"]["cacheVariables"] == {"GOTM_BUILD_ROOT": "${sourceDir}/build"}
    assert by_name["standard-debug"]["cacheVariables"] == {"CMAKE_BUILD_TYPE": "Debug",
                                                           "GOTM_BUILD_ROOT": "${sourceDir}/build"}
    assert "debug" not in by_name and "release" not in by_name      # modifiers only
    combo = by_name["minimal-debug"]["cacheVariables"]
    assert combo["GOTM_USE_FABM"] == "OFF" and combo["CMAKE_BUILD_TYPE"] == "Debug"
    assert [p["name"] for p in data["buildPresets"]] == names == [p["name"] for p in data["testPresets"]]
    path = tmp_path / "CMakeUserPresets.json"
    configure.write_presets(data, path)
    configure.write_presets(data, path)            # ours: rewritten
    path.write_text('{"version": 3}')
    with pytest.raises(configure.ConfigError, match="not overwritten"):
        configure.write_presets(data, path)        # written by hand: kept
    configure.write_presets(data, path, force=True)


def test_default_build_dir():
    assert configure.default_build_dir([]) == "build"
    assert configure.default_build_dir(["standard"]) == "build"
    assert configure.default_build_dir(["minimal", "debug"]) == "build/minimal-debug"


def test_build_root(setup, monkeypatch):
    config, options, components = setup
    monkeypatch.delenv("GOTM_BUILD_ROOT", raising=False)
    monkeypatch.setattr(configure, "_git_config", lambda key: "")
    assert configure.build_root({}) == "build"
    monkeypatch.setattr(configure, "_git_config", lambda key: "/from/git")
    assert configure.build_root({}) == "/from/git"
    monkeypatch.setenv("GOTM_BUILD_ROOT", "/tmp/gotm-model/build")
    assert configure.build_root(config) == "/tmp/gotm-model/build"
    assert configure.build_root(config, "/x") == "/x"


def test_project_presets_in_step(setup):
    """CMakePresets.json (in git) is what --presets writes from build_config.yaml."""
    config, options, components = setup
    assert json.loads(configure.PRESETS.read_text()) == configure.presets(config, options, components), \
        "CMakePresets.json is out of step: python tools/configure.py --presets"


def test_user_presets(setup):
    config, options, components = setup
    project = configure.presets(config, options, components)
    with pytest.raises(configure.ConfigError, match="build root"):
        configure.user_presets(project)                       # nothing of your own
    data = configure.user_presets(project, root="/tmp/gotm-model/build")
    std = {p["name"]: p for p in data["configurePresets"]}["standard-local"]
    assert std["inherits"] == "standard"
    assert std["binaryDir"] == "/tmp/gotm-model/build/standard"
    assert std["cacheVariables"] == {"GOTM_BUILD_ROOT": "/tmp/gotm-model/build"}
    # a second set (another compiler) next to the first; the first is kept
    data = configure.user_presets(project, ["CMAKE_Fortran_COMPILER=gfortran-14"], "gcc14", data)
    by_name = {p["name"]: p for p in data["configurePresets"]}
    assert "standard-local" in by_name
    assert by_name["standard-gcc14"]["binaryDir"] == "${sourceDir}/build/standard-gcc14"
    assert by_name["standard-gcc14"]["cacheVariables"] == {"CMAKE_Fortran_COMPILER": "gfortran-14",
                                                            "GOTM_BUILD_ROOT": "${sourceDir}/build"}
    names = {p["name"] for p in project["configurePresets"]}
    assert not names & set(by_name)                          # CMake reads both files: names differ
    with pytest.raises(configure.ConfigError, match="--name"):
        configure.user_presets(project, root="/x", name="a b")


def test_presets_refuses_local_settings(capsys):
    assert configure.main(["--presets", "--build-root", "/x"]) == 2
    assert "CMakeUserPresets.json" in capsys.readouterr().err
