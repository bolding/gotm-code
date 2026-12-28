[![CI](https://github.com/gotm-model/gotm/actions/workflows/ci.yml/badge.svg)](https://github.com/gotm-model/gotm/actions/workflows/ci.yml) [![Documentation](https://img.shields.io/badge/docs-gotm.net%2Fgotm-blue)](https://gotm.net/gotm/)

> [!WARNING]
> **Work in progress – do not use.** The branch `pre-v7` is the development version of
> GOTM 7. It is not released and changes without notice: please do not use it for your
> work and do not open issues against it. Use a released version of GOTM
> ([releases](https://github.com/gotm-model/gotm/releases), currently 6.0.8).

## What is GOTM?

GOTM - the **G**eneral **O**cean **T**urbulence **M**odel is an ambitious name for a one-dimensional water column model for marine and limnological applications. It is coupled to a choice of traditional as well as state-of-the-art parameterisations for vertical turbulent mixing. The package consists of the FORTRAN source code, a number of idealised and realistic test cases, and a scientific documentation, all published under the GNU public license.

Further information about GOTM can be found [here](https://gotm.net).

## Communication

On GitHub, not by email ([details](https://gotm.net/gotm/communication.html)):

- Questions: [Discussions, Q&A](https://github.com/gotm-model/gotm/discussions/categories/q-a)
- News and releases: [Discussions, Announcements](https://github.com/gotm-model/gotm/discussions/categories/announcements) ("Watch" the repository to be told)
- Ideas: [Discussions, Ideas](https://github.com/gotm-model/gotm/discussions/categories/ideas)
- Bugs: [known issues](https://github.com/gotm-model/gotm/issues), [report a new one](https://github.com/gotm-model/gotm/issues/new/choose)

## Two roads: Fortran and Python

GOTM can be used in two ways, and both give bit-identical results:

- **The Fortran road**: the `gotm` executable and the library-only CMake targets
  (e.g. `turbulence` for 3D models), built and used exactly as before.
- **The Python road**: the `gotm` Python package does everything except the core
  numerical algorithms in Python (configuration, reading input files, writing
  output, the time loop, and components that act during a time step), and calls
  GOTM's Fortran code for the numerics.

### Using GOTM from Python

```
conda env create -f environment.yml
conda activate gotm
pip install --no-build-isolation -e .
gotm-py run gotm.yaml               # same options as the gotm executable
gotm-py run gotm.yaml --python-io   # Python reads the input files and writes the output
```

```python
import gotm

cfg = gotm.Config.load("gotm.yaml")          # change settings from Python
cfg["turbulence/turb_method"] = "second_order"

class SurfaceProbe(gotm.Component):           # runs between the stages of a time step
    def after_meanflow(self, sim):
        print(sim.time, sim["temp"][-1])      # views of GOTM's own arrays

sim = gotm.Simulation(cfg, components=[SurfaceProbe()], python_io=True)
sim.run()
```

Main parts of the package:

| | |
|---|---|
| `gotm.Simulation` | a water column; runs GOTM's time step stage by stage; every output variable is available as a NumPy view |
| `gotm.Config` | `gotm.yaml` as a Python object (`cfg["time/dt"] = 600`) |
| `gotm.Component` | Python code that runs at fixed points of the time step (after the surface fluxes, the mean flow, turbulence, ...) |
| `gotm.input`, `gotm.output` | input files read and output written by Python (`python_io=True`); same results and NetCDF layout as the Fortran road |
| `gotm.Ensemble` | many simulations side by side, in worker processes |
| `gotm.Columns` | many columns stepping together in one process |
| `gotm.turbulence.Turbulence` | GOTM's turbulence closure for many columns at once, for host models (3D models) that compute the mean flow themselves |

### What changed in the Fortran code

The Fortran code is refactored so that both roads share it, without changing the
results of the executable:

- The time step of `integrate_gotm` is split into public stages
  (`step_prepare`, `step_surface`, `step_meanflow`, `step_biogeochemistry`,
  `step_turbulence`, `step_diagnostics`, `step_output`); the executable and the
  Python package call the same routines.
- A C interface (`python/gotm_capi*.F90`) exposes the stages, the registered
  variables, the inputs and the many-column turbulence closure.
- GOTM returns to its initial state when a simulation ends, so simulations can
  follow each other in one process.
- State per water column: the variables of the turbulence, mean flow, density and
  diagnostics modules that change during a run now belong to state objects
  (`type_turbulence_state`, `type_meanflow_state`, ...). The familiar module
  variables (`tke`, `num`, `u`, `T`, ...) point to the current column's state, so
  existing code, including 3D models using GOTM's libraries, works unchanged.
  Further modules follow.
- The documentation comments are in FORD format; `make -C docs html` builds the
  Fortran reference (FORD) and the Python documentation (Sphinx).

The CMake option `GOTM_BUILD_PYTHON` (set by `pip`) adds the Python package; without
it, the build is the same as before.

### Getting the code, building and the test cases

The full description is in the documentation: [Getting the code](https://gotm.net/gotm/getting_code.html),
then [Fortran](https://gotm.net/gotm/fortran_index.html) or [Python](https://gotm.net/gotm/python_index.html).
In short, clone the code (GOTM 7, in development on the branch `pre-v7` of
gotm-model/gotm; a default branch is not this version) and the test cases next to each
other:

```
git clone --recurse-submodules --branch pre-v7 https://github.com/gotm-model/gotm.git code
git clone --branch v7 https://github.com/gotm-model/cases.git gotm-cases
cd code
```

The test cases are needed for the tutorials, the Python tests and the regression
check. You need CMake, Ninja, a Fortran compiler and NetCDF-Fortran, either from the
system (e.g. `sudo apt install gfortran cmake ninja-build libnetcdff-dev`) or from the
conda environment (`conda env create -f environment.yml`, then `conda activate gotm`;
the easiest way on Windows). Do not mix the two. Then:

```
cmake -S . -B build -G Ninja      # with conda: add -DCMAKE_Fortran_COMPILER=$CONDA_PREFIX/bin/gfortran
cmake --build build               # the executable is build/gotm
cmake --install build             # optional: install it and put it on the PATH
```

or, for the Python package, `pip install --no-build-isolation -e .` in the conda
environment, which installs the `gotm` executable as well. Then run a case:

```
cd ../gotm-cases/nns_annual
gotm
```

Contributing: see the [developers page](https://gotm.net/gotm/developers.html) and
[CONTRIBUTING.md](CONTRIBUTING.md).
