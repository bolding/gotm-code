# Building the Python package

First get the code, as described in {doc}`getting_code`. With the conda
environment (tested):

```sh
conda activate gotm
pip install --no-build-isolation -e .
```

This runs the same CMake project as the Fortran build, with `GOTM_BUILD_PYTHON=ON`
(through scikit-build-core), and installs the {mod}`gotm` package, the `gotm-py`
command and the `gotm` executable of the Fortran road, all into the environment
(the executable in its `bin` directory, `Scripts` on Windows). One `pip install`
thus gives both roads; on Windows this is the easiest way to the Fortran executable
as well. With `-e` (editable), changes to Python files take effect at once; after a
change to the Fortran code, run the `pip install` again.

To leave the executable out, add `-C cmake.define.GOTM_PYTHON_INSTALL_EXECUTABLE=OFF`.
A `gotm` installed this way is a file in the environment's `bin`. It replaces a link
that `cmake --install` of the Fortran build put there (the installed tree stays as it
is); a later `cmake --install` leaves pip's file alone and says where its own
executable is (see {doc}`fortran_building`).

The build options of the Fortran code (see {doc}`fortran_building`) are passed with
`-C cmake.define.<option>=<value>`, e.g.:

```sh
pip install --no-build-isolation -e . -C cmake.define.GOTM_USE_CVMIX=ON
```

Without conda, the Python package should build the same way from a Python
environment that has `numpy`, `cython` and `scikit-build-core` (e.g. a virtual
environment with these installed by `pip`), using the system's compiler and NetCDF;
this has not been tested yet.

The tutorials and the tests need a few more packages, in the conda environment
already: `xarray`, `netCDF4`, `matplotlib` and `pytest`.
