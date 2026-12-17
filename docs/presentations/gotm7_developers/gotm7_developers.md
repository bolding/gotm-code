---
title: GOTM 7
subtitle: What changed, how we work from now on, and what is left before the 7.0.0 tag
author: Karsten Bolding
date: Early 2027 · GOTM developer meeting
---

## GOTM 7 in one slide

One repository: the Fortran model **and** the Python package, with the results of GOTM 6.

- **Python**: run GOTM from Python – the same Fortran code, the same results as the executable
- **Build**: CMake throughout; scikit-build-core for the Python package; conda or system tools
- **Documentation**: the scientific manual is back (HTML and PDF), built from the code
- **Process**: pull requests only; every change checked bit for bit against `main`

Fortran results are bit-identical to GOTM 6, except for one documented fix (Kondo air-sea fluxes).

::: notes
GOTM 7 is not a new model. It is the same Fortran model, now with a Python package next to it in one repository, a modern build, documentation generated from the code, and a development process that protects the results. Results stay as in GOTM 6, apart from the Kondo fix.
:::

# The Python package

Simulations, components, ensembles and columns

## A simulation is three lines – or a loop you control

```python
import gotm

sim = gotm.Simulation("gotm.yaml")
sim.start()
while sim.advance():
    print(sim.time, sim["temp"][-1])
sim.finish()
```

- Every output variable is a `numpy` view of GOTM’s own memory: reading follows the model, writing changes its state
- `gotm-py run` takes the options of the `gotm` executable and gives the same results
- `gotm-py update` converts old setups; `gotm-py notebook` makes notebooks from scripts; `gotm-py info` shows version and components

::: notes
The Python package wraps the same Fortran code; it does not reimplement anything. sim.run() does everything in one go; start/advance/finish lets you step. The arrays are views of the Fortran memory, so a script can read and modify the state between steps. One Simulation per process at a time.
:::

## Components act between the stages of a time step

```python
class Nudge(gotm.Component):
    """Relax SST towards 15 °C, 10-day time scale."""
    name = "nudge"

    def after_meanflow(self, sim):
        T = sim["temp"]
        T[-1] += 3600 / (10 * 86400) * (15 - T[-1])

sim = gotm.Simulation("gotm.yaml", components=[Nudge()])
```

- A component is a Python class with hooks named after the stages
- Experiments that needed a patched Fortran file become a small class next to the setup
- Tutorial: *nudge_sst*

::: notes
Instead of editing Fortran to try a nudging or a new forcing, you write a small Python class with a hook at the right stage. The stages and hooks are listed in the Python reference, gotm.component.
:::

## Many water columns

| Class | What | For |
|---|---|---|
| gotm.Ensemble | independent runs, in parallel | sensitivity, calibration |
| gotm.Columns | columns stepping together | coupled, nested setups |
| Turbulence | columns in arrays | host models |
| Turbulence3D | on a 3D host’s own arrays | 3D models |

Each column of `gotm.Columns` gives bit for bit the result of a single run. `Turbulence` and `Turbulence3D` come from `gotm.turbulence`.

Fortran side: `-DGOTM_BUILD_LIBRARIES_ONLY=ON` builds the turbulence closure, air-sea fluxes and utilities without the GOTM driver.

::: notes
Three ways to run more than one column: Ensemble for independent runs in parallel processes; Columns for many columns in one process that step together, with results identical to single runs; and the turbulence classes give 3D host models GOTM's closure directly on their arrays.
:::

# Build, code and setups

## CMake presets for the model, scikit-build-core for Python

```sh
cmake --list-presets
cmake --preset all-addons                     # configure, in build/all-addons
cmake --build --preset all-addons
cmake -S . -B build -DGOTM_USE_CVMIX=ON       # or by hand, with any option
cmake --build build
pip install .                                 # the Python package, in build/py
```

| Preset | What |
|---|---|
| `standard` | CMake's defaults: FABM, seagrass and NetCDF on; CVMix and STIM off |
| `minimal` | no FABM, no seagrass, no NetCDF: text input and output only |
| `all-addons` | FABM, CVMix and STIM |
| `libraries`, `python` | only the libraries for other models; also the Python front end |

Also `-debug` of each; your own presets: `CMakeUserPresets.json`.

::: notes
Presets or the options by hand, as before: both work, the presets only save typing and keep the builds apart. ctest --preset <name> runs the tests of a preset build. The presets are named configurations from build_config.yaml, written to CMakePresets.json by tools/configure.py; VS Code, CLion and Visual Studio offer them by name. All builds live side by side under build/, or under your own build root (GOTM_BUILD_ROOT or git config gotm.buildroot). tools/configure.py also prints the plain cmake command for any combination, e.g. minimal debug. scikit-build-core drives the same CMake build for pip. The presets do not choose a compiler: with conda, activate the environment first.
:::

## Proper Fortran kinds – and one fix that changes results

**Kinds instead of macros**

- `use gotm_kinds, only: rk` – every real is `real(rk)`, every literal `0.5_rk`
- The `REALTYPE` macro is gone; no precision macros in `cppdefs.h`

**Kondo (1975) air-sea fluxes**

- Transfer coefficients in double precision
- Stability parameter with temperatures in °C also when given in Kelvin
- Largest change in the test cases: **0.014 K** in sea surface temperature – everything else bit-identical to GOTM 6

::: notes
New code must follow the kinds convention. The Kondo fix: the stability parameter used Kelvin where it expected Celsius when temperatures were given in Kelvin, and the coefficients were single precision. Cases using Kondo fluxes change slightly, at most 0.014 K in SST in our test cases.
:::

## Updating setups: `version: 7`

```sh
gotm-py update gotm.yaml                      # in place
gotm-py update old/gotm.yaml --out gotm.yaml  # keep the old file
gotm-py update gotm.yaml --gotm gotm          # with comments and defaults
```

| From | Main changes |
|---|---|
| GOTM 5 | analytical profiles → `constant_value`/`two_layer`; `surface/meteo` → `surface`; waves and tides in their own sections |
| GOTM 6 | `eq_state` → `equation_of_state` with TEOS-10 methods; `int_press` → `int_pressure` |
| any | linear EOS `dtr0`/`dsr0` → `alpha`/`beta`; `buoyancy` section gone; ice model `none` → `no_ice` |

Lines marked `CHECK` need a hand; GOTM stops on any setting it does not know.

::: notes
Every setup carries a version number. The update tool moves renamed settings and converts options; it also runs without the package, from scripts/python/update_setup.py, needing only PyYAML.
:::

# Documentation and tests

## The manual is back – built from the code

- **Scientific documentation** (the GOTM manual) as HTML and PDF: chapter introductions plus the doc comments of the code
- **Fortran reference** (FORD): every module, procedure and argument documented – CI checks it (`tools/doc_status.py --check`)
- **Python reference** (Sphinx autosummary) from the docstrings
- **Tutorials** as scripts in `python/examples`, run by CI in their test case; `gotm-py notebook` makes Jupyter notebooks from them (cells marked `# %%`)
- Pages for the **test cases** and the **publications**
- Published at gotm.net/source on every push to `main`

::: notes
The documentation now lives with the code. Equations in LaTeX in the doc comments, citations link into the bibliography. What is not fully described yet is marked @todo and listed on the "Documentation to do" page – a good first contribution.
:::

## Results must not change by accident

- CI builds on **Linux and macOS** with several compilers and runs the Python tests
- **All test cases** run with the branch and with `main`: bit-identical, or the change says why
- `tools/config_check.py`: a renamed or removed setting needs an `update.py` step **and** updated test cases
- Pre-push hook (`tools/install_hooks.sh`) runs the same check locally
- Jobs only where needed on a push (`tools/ci_changes.py`); pull requests into `main` run everything
- **Nightly** build of `main` with all options

::: notes
The core promise of GOTM 7: results don't change by accident. If your change alters results on purpose, that's fine – say so in the pull request: which cases, how much, and why it is better.
:::

# How we work from now on

## From fork to merge

1. **Fork and clone**, build
2. **Branch** from `main` – one feature or one fix
3. **Change** – documented, with tests
4. **Compare** all test cases with `main`: `tools/regression.py run … compare`
5. **Pull request** – what, why, whether results change
6. **CI and review**
7. **Squash and merge** by a developer

::: notes
Everything goes through pull requests into main. The regression tool runs all test cases with a base build and with yours and compares bit for bit. CI does the same, but run it yourself first.
:::

## The rules

- **One feature or one fix per pull request** – small, self-contained, builds and passes on its own
- **Lower-case names** for files, modules and procedures, with underscores (`gotm_kinds.F90`, `do_turbulence`)
- **`real(rk)`** and kinds on every real literal
- **A changed setting** needs a step in `python/gotm/update.py`, a test, and the test cases converted (`tools/update_cases.py`)
- **New behaviour gets an option**, with the old behaviour as default – unless the old one is a bug
- **Document** Fortran with FORD comments (`!!`), Python with docstrings

::: notes
These are in the Developers page of the documentation. Mixed-case names cause trouble on macOS and Windows file systems; established symbols like NN keep their case.
:::

# Extensions and plug-ins

How new code comes into GOTM – the words we use from now on

## Three words: extension, plug-in, adapter

- **Extension**: another way to do something GOTM already does – added next to the existing code, it replaces nothing
    - AeroBulk air-sea fluxes, NetCDF forcing (cf-input), KPP (GOTM 8)
- **Plug-in**: something GOTM does not do at all
    - FABM (biogeochemistry), STIM (ice)
- **Adapter**: GOTM's side of an external – configuration, linking to GOTM's arrays, the calls in the time step
    - `gotm_fabm.F90` (in GOTM), `gotm_stim.F90` (in STIM)

::: notes
Extensions add a choice for something GOTM already computes – a closure, air-sea fluxes, a way to read forcing – without replacing what is there. Plug-ins add something new: biogeochemistry, ice. The adapter is the thin layer in GOTM that connects either to the model.
:::

## Built in or external

- **Built in**: the code is in the GOTM repository (`src/`)
- **External**: its own repository and maintainers, pinned to a commit in `CMakeLists.txt` (`externals_add`), built with GOTM
- An extension may be built in or external; **a plug-in is always external**, with an adapter
- **Component** = an external with an adapter; its `component.yaml` says what it is: kind (extension or plug-in), maintainer, licence, tests, a real example
- Components of other projects (FABM, STIM, CVMix) are described in gotm-model/externals – their repositories stay as they are
- GOTM 8: KPP becomes an external extension

::: notes
Built in means it lives and is reviewed in the GOTM repository. External means somebody else looks after it, in its own repository, and GOTM pins the commit it uses, so a new version can never change results unnoticed. The component.yaml file is the same for GOTM and other models such as MBW.
:::

## Writing a component

- A **guide** and a **template** (gotm-model/externals): `tools/new_component.py NAME DIR` starts a new one
- **Share GOTM's arrays** – pointers linked every step, no copies (cheap: a few pointer assignments)
- **Kinds** from CMake, so the reals match GOTM's
- **Tests** (`ctest -L name`) that run in seconds, and **a real example** with reference results
- GOTM's regression tests run the example with the pinned commit

::: notes
The template is a complete small component: a relaxation equation, its YAML configuration, tests, an example and the adapter for GOTM. The guide goes from the first decision – built in or external – to the pull request into GOTM.
:::

# Before the 7.0.0 tag

## Where we are

- Preview of GOTM 7 on the branch `pre-v7`; documentation preview online
- **FABM 3** in GOTM 7, as in 6.0.8: results bit-identical
- **Still to do** before the tag:
    - CI matrix with all options
    - Windows (flang) and older gfortran versions in CI; gfortran on Windows and macOS is tested
    - Submodule URLs
    - Squash, tag **v7.0.0**, rename `master` to `main`

**Please:** build `pre-v7`, run your own setups (after `gotm-py update`) and report what breaks.

::: notes
Fill in dates once agreed. The Windows test checks gfortran and flang builds with conda-forge, all test cases and the Python package.
:::

## Outlook: GOTM 8

**Under way** (on feature branches, not yet public)

- **Air-sea**: the shared airsea package; constant transfer coefficients and AeroBulk’s COARE 3.0/3.6, ECMWF and NCAR
- **Mass flux (EDMF)** for convection, as a library feeding the turbulence closure
- **Forcing directly from NetCDF**; **ISO 8601 times**; a **profiler** (`gotm --profile`)
- External components pinned in `CMakeLists.txt`: submodules or fetched by CMake

**Planned**: several columns from Fortran; FABM, CVMix and STIM in `gotm.Columns`; data assimilation with pyPDAF; mixed precision

::: notes
A preview only: these are on topic branches and will come as separate pull requests after 7.0.0, each checked against the test cases like any other change. Nothing here changes GOTM 7. Plans may change; input welcome.
:::

## Discussion

- Is anything you rely on missing from GOTM 7?
- Which of your setups or tools should we add as test cases?
- Who reviews which parts of the code?
- When do we tag 7.0.0?
