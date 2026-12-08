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
