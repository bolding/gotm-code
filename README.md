[![CI](https://github.com/gotm-model/source/actions/workflows/ci.yml/badge.svg)](https://github.com/gotm-model/source/actions/workflows/ci.yml) [![Documentation](https://img.shields.io/badge/docs-gotm.net%2Fsource-blue)](https://gotm.net/source/)

## What is GOTM?

GOTM - the **G**eneral **O**cean **T**urbulence **M**odel is an ambitious name for a one-dimensional water column model for marine and limnological applications. It is coupled to a choice of traditional as well as state-of-the-art parameterisations for vertical turbulent mixing. The package consists of the FORTRAN source code, a number of idealised and realistic test cases, and a scientific documentation, all published under the GNU public license.

Further information about GOTM can be found [here](https://gotm.net).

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
| `gotm.ensemble` | many simulations in worker processes |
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

### Manual build and install

Note these instruction are writen for the development version of GOTM and the cases described below will only work with this version.

GOTM being written in Fortran requires compilation before it can be used.

Below is provided a short description on how to obtain the code, configure, compile and install GOTM.

#### Cloning the code

The [GOTM source code](https://github.com/gotm-model/source) is in a Git repository and as a first step this code most be cloned to the local computer(*). [Git](https://git-scm.com/) must be installed.

Not strictly necessary creating a new folder for GOTM is a good idea.
```
mkdir GOTM
cd GOTM
```
Now clone the code to the local machine:
```
git clone --recurse-submodules https://github.com/gotm-model/source.git
cd source
```
#### Configuring the code for compilation

A few requisits must be fullfilled befor proceeding. Being general descriptions the following instructions should work both on Linux/Mac and Windows. The example commands are to be executed in a terminal window - alternatives using a GUI is possible but beyond the instructions given here.

As a common build system we use [CMake](https://cmake.org/) and [Ninja](https://ninja-build.org/). So please install these before proceeding.

Furthermore, a Fortran compiler must be installed and discoverable by CMake.

NetCDF has been - and maybe still will be a headache - but it is assumed that NetCDF is installed with Fortran support. For Windows we provide a prebuilt set of libraries.

*As an alternative to use system installed programs (CMake, Ninja, Fortran and required libraries) scroll to the bottom of the page(**) and follow the instructions to create a Conda environment with everything required. Then return and continue from here.*

Configuration is done with cmake - an example being:
```
cmake -G Ninja -B build -S code
```
This will create a new folder - build - with the necessary information for actual compiling the code.

The build system for GOTM provides support for options to pass to the actual compilation. These are provided as extra arguments to the above cmake execution. As and example to include support for ice - use the following:

```
cmake -G Ninja -B build -S code -DGOTM_USE_STIM
```
If something goes wrong it is always safe to completely remove the build folder and start all over.

#### Compiling the code

If the cmake command did not result in any errors we are ready to actually compile the code into an executable:
```
cmake --build build
```
This will take a little while but should en up in a compiled GOTM executable in the build folder. 
This executable is ready to run but for convinience you might install it in a folder in the PATH on your computer - in which case you can just type - gotm - in any folder.

#### Installing the GOTM executable 
The installation also is done by CMake:
```
cmake --install build --prefix <folder_in_your_path>
```
To test if it works open a new terminal window and execute - *gotm*.

#### GOTM test cases 
GOTM comes with a number of ready to run test cases. There are also in a Git repository and can be obtained like:
```
git clone --recurse-submodules https://github.com/gotm-model/cases.git
```
Entering any of the cases folders and just executing - gotm - should run the model for the specific configuration.

An older description is provided here [GOTM homepage](http://www.gotm.net/portfolio/software).

(*) For people who intend to contribute to the GOTM source code a 'fork' is a better solution.

(**) Create a Conda environment.
If a Conda is not already available install [miniconda](https://www.anaconda.com/docs/getting-started/miniconda/main). Activate the base environment and do (note you must be in the root of the GOTM source code - where the *environment.yml* files is):
```
conda env create -f environment.yml
```
If successful activate the *gfortran* environment.
```
conda activate gfortran
```
Return to the configuration instructions give further up.

