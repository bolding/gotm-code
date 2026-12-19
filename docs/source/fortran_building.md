# Building the Fortran code

The `gotm` executable and GOTM's libraries. First get the code and a compiler with
NetCDF, as described in {doc}`getting_code`.

## With the system's own tools

In a shell **without** an active conda environment:

```sh
cmake -S . -B build -G Ninja
cmake --build build
```

CMake finds the compiler and NetCDF by itself. For a NetCDF installation elsewhere,
set the environment variable `NetCDF_ROOT` to its directory (CMake looks for
`nf-config` in `$NetCDF_ROOT/bin`), or pass
`-DNetCDF_CONFIG_EXECUTABLE=/path/to/nf-config`.

## With conda

```sh
conda activate gotm
cmake -S . -B build -G Ninja
cmake --build build
```

With a conda environment active, CMake takes conda's gfortran by itself (a system
gfortran cannot read conda's NetCDF module, see {ref}`mixing`). `FC` or
`-DCMAKE_Fortran_COMPILER=...` still decide, and an existing build folder keeps the
compiler it was configured with: if `FC` is set to another compiler, or the folder
was configured without conda, pass `-DCMAKE_Fortran_COMPILER=$CONDA_PREFIX/bin/gfortran`
(on Windows `gfortran` from the activated environment) in a new build folder.

The executable is `build/gotm`; how to run it: {doc}`running_fortran`.

```{tip}
The Python package's `pip install` builds and installs the `gotm` executable as
well ({doc}`python_building`). With the conda environment, that is the simplest way
to get the executable on Windows.
```

## Installing

```sh
cmake --install build
```

installs GOTM as a self-contained tree (`bin`, `lib`, `include`, `cmake`) in
`$CONDA_PREFIX/opt/gotm` in a conda environment, else in `~/.local/opt/gotm`
(Windows: `Library/opt/gotm` in the conda environment, else
`%LOCALAPPDATA%/Programs/gotm`), and puts a link to the executable on the `PATH`
(`$CONDA_PREFIX/bin`, else `~/.local/bin`; on Windows add `<prefix>/bin` to
`PATH`). Choose other places with `-DCMAKE_INSTALL_PREFIX=...` and
`-DGOTM_LINK_DIR=...` when configuring (an empty `GOTM_LINK_DIR` makes no link).

## Build options

`GOTM_USE_FABM` (ON), `GOTM_USE_CVMIX` (OFF), `GOTM_USE_STIM` (OFF),
`GOTM_USE_SEAGRASS` (ON), `GOTM_USE_NetCDF` (ON). Example:

```sh
cmake -S . -B build -G Ninja -DGOTM_USE_CVMIX=ON -DGOTM_USE_STIM=ON
```

## Libraries only

For models that use GOTM's turbulence closure (and the air-sea fluxes and utilities)
without the GOTM driver:

```sh
cmake -S . -B build -G Ninja -DGOTM_BUILD_LIBRARIES_ONLY=ON
cmake --build build
```

This builds the libraries `turbulence`, `util`, `airsea` (and `gotm_fabm`,
`gotm_cvmix` when enabled). Works with either setup. How to use them:
{doc}`fortran_libraries`.

(presets)=

## Named configurations and presets

`build_config.yaml` names combinations of the build options: `standard` (the recommended
build: CMake's defaults, used when no configuration is named), `minimal` (no FABM, no
seagrass, no NetCDF), `all-addons` (FABM, CVMix and STIM), `libraries` (libraries
only), `python`, and the modifiers `debug`, `release` and `profiling` (optimised, with
`-g -pg` for gprof, perf and callgrind; gfortran flags), which are added to another
configuration (`minimal debug`). `tools/configure.py` (Python 3 with PyYAML) turns them into the cmake command;
it reads the options themselves from the `CMakeLists.txt` files, so its list is always
that of your source tree:

```sh
python tools/configure.py --list                  # options, add-ons, configurations
python tools/configure.py minimal debug           # prints the cmake command
python tools/configure.py all-addons --run   # in build/all-addons (-B elsewhere)
python tools/configure.py standard -D GOTM_USE_CVMIX=ON
```

Configurations given later, and `-D`, override earlier ones. Add your own to
`build_config.yaml` (or a copy, with `--config`).

### CMake presets

GOTM has a CMake preset for every configuration, and for the combinations under `presets`
in `build_config.yaml` (`standard-debug`, `all-addons-debug`, `minimal-debug`,
`standard-profiling`, `python-all-addons`; the modifiers alone are not presets), in
`CMakePresets.json` (CMake 3.21 or newer). CMake, and IDEs such as VS Code, CLion and Visual
Studio, offer them by name:

```sh
cmake --list-presets
cmake --preset all-addons-debug
cmake --build --preset all-addons-debug
```

Each preset has its own build directory under `build`: `build/<name>` (also
`build/standard`), so the configurations live side by side. `build` holds every build:
`build/<preset>`, `build/py/` for `pip install`, and a plain `cmake -S . -B build` in `build`
itself. The presets do not choose a compiler: with conda, activate the environment first
(it sets `FC=gfortran`, see {ref}`mixing`).

`CMakePresets.json` is in git and made from `build_config.yaml`: after a change there, run
`python tools/configure.py --presets` and commit both (a test checks that they agree).

#### Your own presets

Settings of your own (another build folder, another compiler) go into
`CMakeUserPresets.json`, which is not in git: presets `<preset>-<name>` that inherit the
project's. To build everything elsewhere, e.g. outside a synchronised folder or on a
faster disk:

```sh
python tools/configure.py --user-presets --build-root /tmp/gotm-model/build
cmake --preset all-addons-local          # builds in /tmp/gotm-model/build/all-addons
```

The build folder can also come from `GOTM_BUILD_ROOT` or from `git config gotm.buildroot`
(in that order after `--build-root`). For another compiler, a set of its own next to it:

```sh
python tools/configure.py --user-presets --name gcc14 -D CMAKE_Fortran_COMPILER=gfortran-14
cmake --preset standard-gcc14                # builds in build/standard-gcc14
```

#### The Python package from a build

Every build has two targets for the Python package, with the compilers and the
`GOTM_USE_*` switches of that build:

```sh
cmake --build --preset all-addons --target pip_install   # pip install -e . (built in <root>/py)
cmake --build --preset all-addons --target pip_wheel     # a wheel in build/all-addons/dist
```
