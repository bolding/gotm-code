# Getting the code

GOTM is on GitHub, with its submodules (FABM, CVMix, STIM, flexout, ...). This
documentation is for GOTM 7, which is in development on the branch `pre-v7` of
[gotm-model/gotm](https://github.com/gotm-model/gotm); until it is released, clone
that branch (into the folder `code`, as the pages below expect):

```sh
git clone --recurse-submodules --branch pre-v7 https://github.com/gotm-model/gotm.git code
```

```{note}
A plain clone gives the default branch `master`, which is not this version: `master` is
the GOTM 6 line, `main` an earlier development line. The builds described here (the Python
package in particular) work only with `pre-v7`.
```

(get-cases)=

## The test cases

The test cases, ready-made setups to run, are in a repository of their own (see
{doc}`cases`). Clone them next to the code, in the same directory; until GOTM 7 is released,
from the branch `v7` (the cases for GOTM 7):

```sh
git clone --branch v7 https://github.com/gotm-model/cases.git gotm-cases
cd code
```

```{note}
The test cases are needed further on: the tutorials run in them, the Python tests
and the regression check of the {doc}`developers_contributing` page use them, and they are
the easiest start for a setup of your own. The pages below expect them in
`gotm-cases` next to the code directory (`../gotm-cases` seen from `code`).
```

## Two ways to run GOTM

- **{doc}`Fortran <fortran_index>`**: the `gotm` executable, configured by a
  `gotm.yaml` file, as in earlier versions of GOTM; and GOTM's libraries
  (turbulence, air-sea fluxes) for other models. Needs no Python.
- **{doc}`Python <python_index>`**: the {mod}`gotm` package, which runs the same
  Fortran code stage by stage and lets Python components act between the stages;
  also ensembles and several columns in one process.

Both read the same `gotm.yaml`, and their results are bit-identical: they run the
same Fortran code for every time step.

## Compiler and libraries

All builds use CMake. You need a Fortran compiler and the NetCDF Fortran library,
from **either** of two sources. Both give the same results.

**The system's own tools** (no conda needed). This is enough for the Fortran
executable and the libraries. On Debian or Ubuntu:

```sh
sudo apt install gfortran cmake ninja-build libnetcdff-dev
```

On other systems, install the equivalent packages (e.g. `netcdf-fortran` on Fedora
or with Homebrew). Tested on Ubuntu 24.04 with its gfortran 13.3 and NetCDF-Fortran
4.5.4: the results of the test cases are bit-identical with those of a conda build
(gfortran 16).

**A conda environment**, which provides compilers, NetCDF and the Python tools on
Linux, macOS and Windows. This is the tested way for the Python package, and the
easiest on Windows; a `pip install` of the Python package in it also installs the
`gotm` executable ({doc}`python_building`):

```sh
conda env create -f environment.yml
conda activate gotm
```

How to build: {doc}`fortran_building` and {doc}`python_building`; what to do from then on (update, rebuild, run, test): {doc}`workflow`.

(mixing)=

## Do not mix the two

Fortran module files (`netcdf.mod`) can only be read by the compiler version that
wrote them. With a conda environment active, CMake takes conda's gfortran by itself
(unless `FC` or `-DCMAKE_Fortran_COMPILER` say otherwise). A system gfortran with conda's
NetCDF (or the other way round) fails with:

```text
Fatal Error: Cannot read module file 'netcdf.mod' ... because it was created
by a different version of GNU Fortran
```

So: either no conda environment and the system's compiler and NetCDF, or conda's
compiler with conda's NetCDF. If a build directory was configured with the other
setup, delete it (`rm -rf build`) and configure again.
