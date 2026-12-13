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
cmake -S . -B build -G Ninja -DCMAKE_Fortran_COMPILER=$CONDA_PREFIX/bin/gfortran
cmake --build build
```

Pass conda's compiler explicitly: if CMake picks the system's gfortran instead, it
cannot read conda's NetCDF module (see {ref}`mixing`). On Windows, use
`-DCMAKE_Fortran_COMPILER=gfortran` from the activated environment.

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
seagrass, no NetCDF), `all-components` (FABM, CVMix and STIM), `libraries` (libraries
only), `python`, and the modifiers `debug`, `release` and `profiling` (optimised, with
`-g -pg` for gprof, perf and callgrind; gfortran flags), which are added to another
configuration (`minimal debug`). `tools/configure.py` (Python 3 with PyYAML) turns them into the cmake command;
it reads the options themselves from the `CMakeLists.txt` files, so its list is always
that of your source tree:

```sh
python tools/configure.py --list                  # options, components, configurations
python tools/configure.py minimal debug           # prints the cmake command
python tools/configure.py all-components --run   # in build/all-components (-B elsewhere)
python tools/configure.py standard -D GOTM_USE_CVMIX=ON
```

Configurations given later, and `-D`, override earlier ones. Add your own to
`build_config.yaml` (or a copy, with `--config`).

### CMake presets

```sh
python tools/configure.py --presets
```

writes every configuration, and the combinations under `presets` in `build_config.yaml`
(`standard-debug`, `all-components-debug`, `minimal-debug`, `standard-profiling`,
`python-all-components`; the modifiers alone are not presets), as CMake presets into
`CMakeUserPresets.json` (your own file, not in git; CMake 3.21 or newer). Then CMake, and
IDEs such as VS Code, CLion and Visual Studio, offer them by name:

```sh
cmake --list-presets
cmake --preset all-components-debug
cmake --build --preset all-components-debug
```

Each preset has its own build directory under `build`: `build/<name>` (also
`build/standard`), so the configurations live side by side. `build` holds every build:
`build/<preset>`, `build/py/` for `pip install`, and a plain `cmake -S . -B build` in `build`
itself. To build elsewhere, e.g. outside a synchronised folder or on a faster disk, give
the folder once:

```sh
git config gotm.buildroot /tmp/gotm-model/build     # once per clone (all its worktrees)
python tools/configure.py --presets
```

or for one shell `export GOTM_BUILD_ROOT=/tmp/gotm-model/build`, or for one call
`python tools/configure.py --presets --build-root /tmp/gotm-model/build` (in that order:
the option, the environment variable, git config, then `build`). The test cases are found
the same way: `git config gotm.cases /path/to/gotm-cases`.

Then the presets build in `/tmp/gotm-model/build/<name>`. Every build also gets two
targets for the Python package, with the compilers and the `GOTM_USE_*` switches of that
build:

```sh
cmake --build --preset all-components --target pip_install   # pip install -e . (build in <root>/py)
cmake --build --preset all-components --target pip_wheel     # a wheel in build/all-components/dist
``` The presets do not choose a compiler: with conda,
activate the environment first (it sets `FC=gfortran`, see {ref}`mixing`). The file is
generated: after a change of `build_config.yaml`, run `--presets` again (a presets file
you wrote yourself is not overwritten without `--force`).
