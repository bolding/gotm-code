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
- **Groundwork**: much of `pre-v7` is git and CMake work, so that GOTM 8 can be developed properly

Bit-identical to GOTM 6, except documented fixes (Kondo fluxes, a few from the review).

::: notes
GOTM 7 is not a new model. It is the same Fortran model, now with a Python package next to it in one repository, a modern build, documentation generated from the code, and a development process that protects the results. Results stay as in GOTM 6, apart from the Kondo fix and the few fixes of the review (two slides on). Much of the work behind GOTM 7 does not show in the results: one repository with a clean history, pull requests and checks against main, regression and CI tools, CMake presets and build folders, and externals pinned to a commit. This is the groundwork for GOTM 8: its features are on topic branches that can each come as a small pull request, reviewed and checked like any other change.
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

# Documentation and tests

## The manual is back – built from the code

- **Scientific documentation** (the GOTM manual) as HTML and PDF: chapter introductions plus the doc comments of the code
- **Fortran reference** (FORD): every module, procedure and argument documented – CI checks it (`tools/doc_status.py --check`)
- **Python reference** (Sphinx autosummary) from the docstrings
- **Tutorials** as scripts in `python/examples`, run by CI in their test case; `gotm-py notebook` makes Jupyter notebooks from them (cells marked `# %%`)
- Pages for the **test cases** and the **publications**
- Published at gotm.net/source: from `main` on every push after the tag; until then daily from `pre-v7`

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

## A review of everything since GOTM 6

- All of `pre-v7` since v6.0.0, read area by area by five reviewers; every finding checked by a second reader
- **102 findings**, 93 confirmed – about 50 fixes, one commit each, each run against all test cases
- Bugs, e.g.: array bounds in the ICON stability functions; the freezing limiter stopped warming; CVMix's bottom layer started at the surface; `Eturb` was twice the TKE integral
- **Fatal errors exit with code 1** (`error stop`, 195 places): scripts, CI and Python now see them
- **Tests for paths no case ran**: Harcourt with Stokes drift, FABM's nine ODE methods, CVMix's bottom layer
- Results bit-identical, except π now exact (round-off) and the output fixes

::: notes
December 2026. The reviewers and verifiers were AI models (Claude), one per area: turbulence, utilities, meanflow and air-sea, the driver with the adapters and inputs, Python with build, tests and docs. Each read the diff since v6.0.0 without comment-only lines; a second model checked every finding against the code. 102 findings: 93 confirmed, 7 plausible, 2 refuted. Every fix was one commit, compared bit for bit with all test cases; where a fix changes results, the commit says how much. Points that needed a decision went to KB: π exact everywhere (changes from about 1e-10, larger in sensitive cases), kappa instead of 0.41 in the H15 stability functions, the old sediment module removed. Fatal errors used stop 'name', which gives exit code 0 with gfortran: a failed run looked like a success to scripts and CI. The refactors that change structure went to GOTM 8.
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

Each column of `gotm.Columns` gives bit for bit the result of a single run. `Turbulence` and `Turbulence3D` come from `gotm.turbulence`; `Turbulence3D` columns may be shallower than the grid (`kbot`).

Fortran side: `-DGOTM_BUILD_LIBRARIES_ONLY=ON` builds the turbulence closure, air-sea fluxes and utilities without the GOTM driver.

::: notes
Three ways to run more than one column: Ensemble for independent runs in parallel processes; Columns for many columns in one process that step together, with results identical to single runs; and the turbulence classes give 3D host models GOTM's closure directly on their arrays.
:::

# Build, code and setups

## CMake for the model, scikit-build-core for Python

```sh
cmake -S . -B build -G Ninja -DGOTM_USE_CVMIX=ON -DGOTM_USE_STIM=ON
cmake --build build
ctest --test-dir build
pip install .                                 # the Python package, in build/py
```

| Option | Default |
|---|---|
| `GOTM_USE_FABM`, `GOTM_USE_SEAGRASS`, `GOTM_USE_NetCDF` | ON |
| `GOTM_USE_CVMIX`, `GOTM_USE_STIM` | OFF |
| `GOTM_BUILD_LIBRARIES_ONLY`, `GOTM_BUILD_PYTHON` | OFF |

With conda (`environment.yml`) or the system's own tools; `cmake --install` gives a self-contained tree.

::: notes
CMake everywhere now, and the options work as before: any combination by hand, in any build folder. scikit-build-core drives the same CMake build for the Python package, so pip install . builds the Fortran code too. CVMix and STIM are off by default. The next slide gives the same with less typing.
:::

## CMake presets: named configurations

```sh
cmake --list-presets
cmake --preset all-addons                     # configure, in build/all-addons
cmake --build --preset all-addons
ctest --preset all-addons
```

| Preset | What |
|---|---|
| `standard` | CMake's defaults: FABM, seagrass and NetCDF on; CVMix and STIM off |
| `minimal` | no FABM, no seagrass, no NetCDF: text input and output only |
| `all-addons` | FABM, CVMix and STIM |
| `libraries`, `python` | only the libraries for other models; also the Python front end |

Each builds in `build/<preset>`; also `-debug` of each; your own: `CMakeUserPresets.json`.

::: notes
Presets or the options by hand: both work, the presets only save typing and keep the builds apart. The presets are named configurations from build_config.yaml, written to CMakePresets.json by tools/configure.py; VS Code, CLion and Visual Studio offer them by name. All builds live side by side under build/, or under your own build root (GOTM_BUILD_ROOT or git config gotm.buildroot). tools/configure.py also prints the plain cmake command for any combination, e.g. minimal debug. The presets do not choose a compiler: with conda, activate the environment first.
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

# Before the 7.0.0 tag

## Where we are

- Preview of GOTM 7 on the branch `pre-v7`; documentation preview online
- **FABM 3** in GOTM 7, as in 6.0.8: results bit-identical
- **Still to do** before the tag:
    - CI matrix with all options and gfortran 11–14
    - Windows: gfortran done, flang under way; macOS tested
    - Submodule URLs
    - Decide: licence of 7.0.0, repository name, home of the documentation, PyPI name
    - Squash, tag **v7.0.0**, rename `master` to `main`

**Please:** build `pre-v7`, run your own setups (after `gotm-py update`) and report what breaks.

::: notes
Fill in dates once agreed. The Windows test checks gfortran and flang builds with conda-forge, all test cases and the Python package. The PyPI name "gotm" is taken. After the tag, the documentation of the release and of main may need separate places (gotm.net/source and gotm.net/source/dev).
:::

## Discussion

- Is anything you rely on missing from GOTM 7?
- Which of your setups or tools should we add as test cases?
- Who reviews which parts of the code?
- When do we tag 7.0.0?

# Proposed way to work from v8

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

## The proposed rules

- **One feature or one fix per pull request** – small, self-contained, builds and passes on its own
- **Lower-case names** for files, modules and procedures, with underscores (`gotm_kinds.F90`, `do_turbulence`)
- **`real(rk)`** and kinds on every real literal
- **A changed setting** needs a step in `python/gotm/update.py`, a test, and the test cases converted (`tools/update_cases.py`)
- **New behaviour gets an option**, with the old behaviour as default – unless the old one is a bug
- **Document** Fortran with FORD comments (`!!`), Python with docstrings

::: notes
These are in the Developers page of the documentation. Mixed-case names cause trouble on macOS and Windows file systems; established symbols like NN keep their case.
:::

# Externals and add-ons

How new code comes into GOTM from GOTM 8 – and the words we use for it

## Built in, external: dependency or add-on

- **Built in**: GOTM's own code, in its repository (`src/`)
- **External**: code from another repository, with its own maintainers, pinned to a commit and built with GOTM
- **Dependency**: an external GOTM uses as it is – flexout, GSW, chrono
- **Add-on**: an external with an **adapter** (GOTM's side of it) and an `addon.yaml`; its kind is
    - **extension**: a process of GOTM's own physics, provided or computed another way – airsea, AeroBulk, cf-input, massflux
    - **plug-in**: a process beyond GOTM's own physics – FABM (biogeochemistry), STIM (ice), seagrass
- Dependencies and add-ons are **required** or **optional** (a switch): airsea is a required add-on, FABM an optional one

::: notes
Built in is GOTM's own code, reviewed in the GOTM repository. Seagrass, built in until GOTM 7, becomes an add-on (a plug-in) in GOTM 8. An external is code from another repository that somebody else looks after; GOTM pins the commit it uses, so a new version can never change results unnoticed. A dependency is an external GOTM uses as it is; an add-on has an adapter: its configuration, the links to GOTM's arrays, the calls in the time step. Extension and plug-in say what an add-on does, by the physics: an extension is a process of GOTM's own physics – air-sea fluxes, turbulence, convection, forcing – which the add-on provides (airsea, GOTM's own air-sea fluxes moved out) or computes in another way (AeroBulk); a plug-in is a process beyond it. They are the kind in its addon.yaml. No add-on is ever built in: code in GOTM's own repository is simply GOTM. Required or optional is a separate question, for dependencies and add-ons alike. These terms are defined in one place, docs/addon.md of gotm-model/externals, and tools/check_terms.py there finds the old ones. The adapter usually lives in GOTM (gotm_fabm.F90), but may live in the add-on (gotm_stim.F90 in STIM) or in another external (AeroBulk's in airsea). "Component" keeps only its Python meaning (gotm.Component).
:::

## Externals in GOTM 8

- One `externals_add` call per external, in `cmake/externals/<name>.cmake`: a git submodule or fetched by CMake, pinned to a commit
- Required: flexout, GSW, chrono, airsea – optional: FABM and seagrass (on by default), CVMix, STIM, AeroBulk, cf-input, massflux
- An add-on's **adapter is one file** in GOTM, the full adapter or stubs (`#ifdef` inside): GOTM's own files change by a few lines
- Shared sources (`drag`, `xP`, `tke_extra`) are sums: GOTM resets them each step, add-ons only **add**
- Each add-on has an `addon.yaml`; those of other projects (FABM, STIM, CVMix, AeroBulk) are kept in gotm-model/externals
- **Licences**: GOTM is GPL; externals have their own (FABM: EUPL-1.2 by 2027)
- **KPP** leaves GOTM's code: an add-on of its own

::: notes
In GOTM 7 the externals are git submodules in extern/; from GOTM 8 each is one externals_add call. Required externals are always built: the dependencies flexout (output), GSW (equation of state) and chrono (dates and times), and the add-on airsea (air-sea fluxes). The optional ones have a switch: GOTM_USE_FABM (on by default), GOTM_USE_CVMIX, GOTM_USE_STIM, GOTM_USE_AEROBULK, GOTM_NETCDF_INPUT, GOTM_USE_MASSFLUX. With the adapter in one file that is always compiled, a switched-off add-on leaves only stubs, and there is no #ifdef in gotm.F90. The repositories of other projects are not changed: their addon.yaml lives in gotm-model/externals, shared with other models such as MBW. An external's licence must allow the combination with GOTM: FABM's EUPL-1.2 does, as the GPL v2 is one of its compatible licences. AeroBulk and STIM are GPL-3.0-only, which GOTM's GPL-2.0-only does not combine with: to be settled with the licence of GOTM.
:::

## An add-on described: `addon.yaml` of AeroBulk

```yaml
name: aerobulk
title: AeroBulk
description: bulk formulae of air-sea fluxes (COARE, ECMWF, NCAR, Andreas)
kind: extension
upstream: true                 # another project's repository
maintainer: Laurent Brodeau (brodeau)
license: GPL-3.0-only
repository: https://github.com/brodeau/aerobulk
docs: https://brodeau.github.io/aerobulk/
models:
  gotm:
    cmake:
      options:
        GOTM_USE_AEROBULK: "ON"
    example:
      case: nns_annual
      description: northern North Sea, fluxes method coare3p6
```

::: notes
addons/aerobulk.yaml of gotm-model/externals (comments shortened). AeroBulk's own repository is not changed, so its description lives in the externals repository, marked upstream. An add-on of our own keeps the same file in its repository, with tests (a CTest label) and, if it has one, its chapter of the scientific documentation. The models section says how each model builds and tests it, so the same file serves GOTM and MBW. tools/check_addon.py checks the file; the Externals page of the documentation is made from it. No GOTM case uses AeroBulk yet: a configuration in gotm-cases is to do.
:::

## Writing an add-on

- A **guide**, a **reference** and a **template** (gotm-model/externals: `docs/writing_an_addon.md`, `docs/addon.md`, `template/`)
- `tools/new_addon.py NAME DIR` starts a new one; `tools/check_addon.py` checks it
- **Share GOTM's arrays** – pointers linked every step, no copies (cheap: a few pointer assignments)
- **Kinds** from CMake, so the reals match GOTM's
- **Tests** (`ctest -L name`) that run in seconds, and **a real example** with reference results
- GOTM's regression tests run the example with the pinned commit

::: notes
The template is a complete small add-on: a relaxation equation, its YAML configuration, tests, an example and the adapter for GOTM. The guide goes from the first decision – built in or external – to the pull request into GOTM. check_addon.py checks addon.yaml, the licence and the tests, for GOTM and for MBW alike.
:::

## In progress for GOTM 8

| External name | What | Kind of external | State |
|---|---|---|---|
| airsea | air-sea fluxes, a column and a grid | extension | required; on `v8/airsea`; CI with AeroBulk |
| AeroBulk | COARE, ECMWF, NCAR (Brodeau) | extension | through airsea; GPL v3: licence to settle |
| airsea-kara | Kara et al. transfer coefficients | extension | beta |
| massflux | plumes for convection (EDMF) | extension | beta; scientific review |
| seagrass | canopies that exert friction on the flow | plug-in | moved out of GOTM: `v8/seagrass` |
| sediment-heat | heat stored in the sediment | plug-in | beta; GOTM and MBW: `v8/sediment-heat` |
| cf-input | forcing from NetCDF (CF) | extension | development |
| chrono | dates, calendars, the model clock | dependency | on `v8/chrono` |
| ket | k-ε with buoyancy variance (Legay et al. 2025) | extension | development; to agree with the authors |
| KPP | from GOTM's CVMix wrapper | extension | planned |

::: notes
The state as of December 2026. airsea: the air-sea fluxes moved out of GOTM into a library of their own, for a column and for a grid (MBW uses it too), maintained by the GOTM developers. AeroBulk is Laurent Brodeau's; we have contacted him. airsea-kara adds the coefficients of Kara et al. (2000, 2005). massflux is maintained by Florian Lemarié; its results match pull request #82 on the free-convection case. cf-input reads CF-NetCDF forcing; GOTM's input manager uses it on v8/netcdf-input. chrono (EUPL-1.2) gives the CF calendars and inputs at irregular times. ket is the closure of Legay, Deremble and Burchard (2025): name and maintainer still to be agreed with the authors. KPP moves out of GOTM's code into an add-on of its own, made from the CVMix wrapper. sediment-heat (EUPL-1.2) began in MBW and moved to an add-on, so that GOTM and MBW share it: next slide.
:::

## One add-on, two models: sediment heat

- An 8 m lake, two years, a slab of 2.5 m: the sediment damps the bottom water and heats it in winter
- MBW (3D) and GOTM (1D) call the same Fortran kernels, with the same results

![](sediment_heat_shallow_lake.png)

::: notes
Heat stored in the sediment under each water column: one slab or a few layers with heat diffusion, an exchange with the lowest water that is exact for the pair (stable for any time step), and at the base no flux, a clamped temperature or a geothermal flux. It was written in MBW as a component; at KB's request it became an add-on, gotm-model/sediment-heat: Fortran kernels for many columns at once, bind(c), with a Python package that MBW now calls, and GOTM's adapter (bottom: sediment_heat in gotm.yaml). The figure is the add-on's GOTM example, the 1D version of MBW's 3D lake, with the same results: left the bottom water without sediment (grey) and with it (blue), and the sediment's top layer (dashed); middle the difference; right the heat flux from the sediment. Its page in the user guide also has time-depth diagrams of the layered sediment. The example checks that the heat budget closes; GOTM's results are bit-identical with the add-on off and after a restart.
:::
