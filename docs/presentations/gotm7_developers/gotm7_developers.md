---
title: GOTM 7
subtitle: Part 1, GOTM 7 – what changed and what is left before the 7.0.0 tag · Part 2, GOTM 8 – how we work, add-ons and the model
author: Karsten Bolding
date: Early 2027 · GOTM developer meeting
---

# GOTM 7 · What changed

Part 1: the release – the same model, results as in GOTM 6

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

# GOTM 7 · Documentation and tests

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

# GOTM 7 · The Python package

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

# GOTM 7 · Build, code and setups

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

# GOTM 7 · Before the 7.0.0 tag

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

# GOTM 8 · How we work

Part 2: after the 7.0.0 tag – the proposed way to work, add-ons and the model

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

# GOTM 8 · Externals and add-ons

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
- Required: flexout, GSW, chrono, airsea – optional: FABM, seagrass, CVMix, STIM, AeroBulk, cf-input, massflux, sediment-heat and the lake add-ons
- **Adapters** in `src/addons/<name>/`, called through one collector, `gotm_addons.F90`: no `#ifdef` in `gotm.F90`
- Shared sources (`drag`, `xP`, `tke_extra`) are sums: add-ons only **add**
- Each add-on has an `addon.yaml`; other projects' are kept in gotm-model/externals
- **Licences**: GOTM is GPL; externals their own (FABM, our new add-ons: EUPL-1.2)
- **KPP** leaves GOTM's code: an add-on of its own

::: notes
In GOTM 7 the externals are git submodules in extern/; from GOTM 8 each is one externals_add call. Required externals are always built: the dependencies flexout (output), GSW (equation of state) and chrono (dates and times), and the add-on airsea (air-sea fluxes). The optional ones have a switch: GOTM_USE_FABM (on by default), GOTM_USE_CVMIX, GOTM_USE_STIM, GOTM_USE_AEROBULK, GOTM_NETCDF_INPUT, GOTM_USE_MASSFLUX, GOTM_USE_SEDIMENT_HEAT and those of the lake add-ons (GOTM_USE_HYPSOMETRY, _STREAMS, _SEEPAGE, _SEICHE). Each adapter has its folder under src/addons; the collector gotm_addons.F90 calls the adapters that are built at each stage of the time step, so gotm.F90 has no #ifdef and a switched-off add-on leaves nothing behind (no stubs). The preset all-addons builds them all. The repositories of other projects are not changed: their addon.yaml lives in gotm-model/externals, shared with other models such as MBW. An external's licence must allow the combination with GOTM: FABM's EUPL-1.2 does, as the GPL v2 is one of its compatible licences. AeroBulk and STIM are GPL-3.0-only, which GOTM's GPL-2.0-only does not combine with: to be settled with the licence of GOTM.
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
| airsea | air-sea fluxes, a column and a grid | extension | required; one set of constants |
| AeroBulk | COARE, ECMWF, NCAR (Brodeau) | extension | through airsea; GPL v3: licence to settle |
| airsea-kara | Kara et al. transfer coefficients | extension | beta |
| massflux | plumes for convection (EDMF) | extension | beta; scientific review |
| seagrass | canopies that exert friction on the flow | plug-in | moved out of GOTM: `v8/seagrass` |
| sediment-heat | heat stored in the sediment | plug-in | beta; GOTM and MBW; bands of a sloping bed |
| lake add-ons | geometry, rivers, groundwater, seiches | extension, plug-in | beta |
| cf-input | forcing from NetCDF (CF) | extension | development |
| chrono | dates, calendars, the model clock | dependency | on `v8/chrono` |
| ket | k-ε with buoyancy variance (Legay et al. 2025) | extension | development; to agree with the authors |

::: notes
The state as of December 2026. airsea: the air-sea fluxes moved out of GOTM into a library of their own, for a column and for a grid (MBW uses it too), maintained by the GOTM developers. AeroBulk is Laurent Brodeau's; we have contacted him. airsea-kara adds the coefficients of Kara et al. (2000, 2005). massflux is maintained by Florian Lemarié; its results match pull request #82 on the free-convection case. cf-input reads CF-NetCDF forcing; GOTM's input manager uses it on v8/netcdf-input. chrono (EUPL-1.2) gives the CF calendars and inputs at irregular times. ket is the closure of Legay, Deremble and Burchard (2025): name and maintainer still to be agreed with the authors. KPP moves out of GOTM's code into an add-on of its own, made from the CVMix wrapper (planned). The lake add-ons are hypsometry, streams, seepage (extensions) and seiche (a plug-in): the part after this one. sediment-heat (EUPL-1.2) began in MBW and moved to an add-on, so that GOTM and MBW share it: next slide. The four lake add-ons (EUPL-1.2, by the GOTM developers) are on the slides of the next part.
:::

## One add-on, two models: sediment heat

![](sediment_heat_shallow_lake.png)

- An 8 m lake, two years, a slab of 2.5 m: the sediment damps the bottom water and heats it in winter
- MBW (3D) and GOTM (1D) call the same Fortran kernels, with the same results
- Under a sloping lake bed: fixed bands of the bed, each with its own sediment, so heat is kept when the level moves

::: notes
Heat stored in the sediment under each water column: one slab or a few layers with heat diffusion, an exchange with the lowest water that is exact for the pair (stable for any time step), and at the base no flux, a clamped temperature or a geothermal flux. It was written in MBW as a component; at KB's request it became an add-on, gotm-model/sediment-heat: Fortran kernels for many columns at once, bind(c), with a Python package that MBW now calls, and GOTM's adapter (bottom: sediment_heat in gotm.yaml). The figure is the add-on's GOTM example, the 1D version of MBW's 3D lake, with the same results: left the bottom water without sediment (grey) and with it (blue), and the sediment's top layer (dashed); middle the difference; right the heat flux from the sediment. Its page in the user guide also has time-depth diagrams of the layered sediment. The example checks that the heat budget closes; GOTM's results are bit-identical with the add-on off and after a restart. With a hypsometry the bed is cut into bands fixed in elevation (December 2026, after the review: the sediment had been tied to the layer index, so its heat was not conserved when the water level moved); each layer exchanges heat with the bands it covers.
:::

# GOTM 8 · The model

Lakes, many columns, moving grids, air-sea – and a second review

## Lakes are back: a geometry and four add-ons

- **Column geometry** in GOTM's core: a lateral measure *L*(*z*), area or width, weights the vertical transports of T, S, u, v and FABM; without it bit-identical and as fast
- **Water balance**: the level follows inflows, outflows, rain and evaporation, and carries FABM's tracers
- **hypsometry**: the shape of a lake or a channel, from a table or a DEM
- **streams**: rivers in and out – at the level of neutral buoyancy or plunging with entrainment
- **seepage**: exchange with the groundwater through the bed (a flow, a rate or Darcy's law)
- **seiche**: turbulence from internal seiches (Goudsmit et al. 2002, as Simstrat)
- `bottom: everywhere`: friction and FABM's benthos on the bed of every layer

::: notes
The lake functionality of the old lake branch (last merged 2019) comes back, split into a small hook in GOTM's core and add-ons. The core hook is the column geometry: with it the diffusion and advection operators weight by the area at each interface; without it the code takes the old path, bit-identical and as fast. The four add-ons are EUPL-1.2, by the GOTM developers, and shared with MBW's river network (mbw-network uses hypsometry). Each has an example with a figure and a reference: lake_shapes (column, paraboloid, cone: the next slide), river_lake (a river into a lake, neutral or plunging), regulated_lake (seepage), fabm_benthos (an NPZD with a benthic predator on every bed). Budgets close to round-off: heat, water, FABM's totals. Not yet combined: adaptive coordinates or several columns with a water balance, and the mass flux with a geometry (refused with a message).
:::

## The shape of the lake matters

![](lake_shapes.png)

The same lake, 30 m deep, as a column, a paraboloid and a cone: the bed warms and cools with the shape.

::: notes
The hypsometry example lake_shapes: three lakes with the same depth and surface area, the same weather. Left the area against depth; middle the temperature at the surface (solid) and at the bed (dashed); right two profiles. The cone has least water at depth, so its deep water follows the surface more in winter. The example also checks the decay of a tracer against the exact solution.
:::

## Lake Kinneret: a real lake, work in progress

![](kinneret.png)

::: notes
Shajar's setup of Lake Kinneret, as a case on the v8 branch of gotm-cases: 33 years in 30 seconds, with the hypsometry, streams (the Jordan and the outlets) and the water balance, which closes. The level follows the observations once the inputs are consistent. The deep water is right with GOTM's default k_min (the old setup had 1e-8 and a warm hypolimnion, orange); a k_min of 5e-7 to 1e-6 also fixes the metalimnion. The summer surface is still about 2 °C too warm with every consistent forcing: the lake takes up about 10 W/m² too much heat from February to April. Internal seiches (the seiche add-on) make the metalimnion worse here. Open questions to Shajar: the origin of the shortwave correction (0.7803 swr + 37.61), the time zone of the files, the stations. A report with two recommended setups is in the notes of 22 December.
:::

## Many columns, moving grids

- **`gotm_columns`**: several columns from Fortran, each with its own YAML, inputs and clock; one output file with a `column` dimension
- **All add-ons but FABM in many columns** (lakes, CVMix, seagrass, massflux, sediment heat, seiches, STIM): parameters per column, methods shared
- **Adaptive vertical coordinates** from MBW (as GETM): the grid follows stratification and shear, remapped with PPM – `grid: method: adaptive`
- Shared **kernels** over `(ncol, nz)`: GOTM and MBW call the same code, no copies
- **Operators** (diffusion, advection, tridiagonal solver) in a library of their own, needing only `gotm_kinds`
- **Several `Turbulence3D`** in one process: a river network inside a 3D model
- **Ice** is a method like the fluxes: `surface: ice: model`; STIM's models only with STIM

::: notes
gotm_columns runs several columns in one process from Fortran, the counterpart of gotm.Columns in Python: settings that must be shared are checked, everything else may differ, including NetCDF inputs per column. Each column gives bit for bit the result of a single run. Since 29 December every add-on but FABM runs in many columns: the lakes (hypsometry, streams, seepage, seiches), CVMix, seagrass, massflux, sediment heat and STIM, each with its own state and with its numerical parameters per column; methods stay shared and differing ones are refused. FABM follows (one FABM model per column). Writing it found bugs in GOTM 7 too: the air-sea work variables were shared by all columns (fixed on pre-v7). The adaptive coordinates are MBW's, ported into GOTM's core as kernels both use; the review of MBW's version found a bug in the bottom and surface layers, fixed in the shared kernel. The tutorial shows on nns_annual what the stratification term (cNN) does at every resolution. The operators library is the first step to a repository of its own for add-ons and MBW.
:::

## Air-sea: one set of constants

- **One set** of constants, in the airsea add-on, for every method: gas constants from the molar masses, the latent heat of Gill (1982)
- **Evaporation** is a volume flux of fresh water (÷ 1000, was ÷ 1025 kg/m³): 2.5 % more; the rain's heat with fresh water's heat capacity
- **Fairall** as Fairall et al. (1996): κ = 0.40, β = 1.25, the model's gravity
- **AeroBulk** gets the potential air temperature at the measurement height
- **Output**: `sst` and `sss` are the model's (in-situ temperature and practical salinity at the surface); `sst_obs`, `sss_obs` the observations, when read from file
- Results change on purpose: the Kondo cases < 0.5 W/m², ows_papa (Fairall) 3 % less stress

::: notes
GOTM had its own copies of the air-sea constants, some different from the package's; now there is one place, mod_airsea_constants. The latent heat of vaporisation was (2.5 - 0.00234 T) for Kondo and the others and Gill's for Fairall: now Gill's for all. Fairall's code came from ROMS, with κ = 0.41 and β = 1.2; the paper has 0.40 and 1.25 and a first gust of 0.5 m/s. The stable stability functions stay those of Beljaars and Holtslag (COARE 3.0): the paper's linear form stopped the exchange in stable weak winds. sst used to be the observed value when one was read, and 0 with the fluxes off; sss was the observed value or the constant. Now both are the model's, in the units of the observations, so model and observation sit side by side in the output. Changes: Kondo cases (blacksea, gotland, medsea, nns) latent heat up to 0.26 W/m², total heat 0.47 W/m², temperature mostly below 0.06 K; ows_papa: stress -3 %, sensible -0.4 and latent +0.35 W/m² on average.
:::

## Faster than GOTM 6

| 17 cases, CPU time | v6.0.8 | GOTM 8 | GOTM 8 / v6 |
|---|---|---|---|
| with output | 16.3 s | 14.9 s | 0.92 |
| output off | 13.0 s | 10.8 s | **0.83** |

- **Input** 2.4 × faster: a new text parser, bit-identical
- **Turbulence** and math library 1.6 × faster; **TEOS-10 conversions** done once
- **Slower** where the equation of state dominates (medsea, blacksea: 1.25–1.5 ×): full TEOS-10 instead of Jackett (2005), on purpose
- Every change bit-identical: 21/21 test cases
- **Compilers** (MBW's tests): ifx 8–11 % slower than gfortran 16 and not bit-identical (Intel's math library); gfortran 16 inlines less (TEOS-10)

::: notes
Measured on 28 December 2026 with perf (CPU time, five runs per case) on the same machine and compiler, both versions with -O3. Each version runs its own case files, aligned where they differed: FABM off, the same output interval and length. ows_papa uses other data and levels in the two versions: per time step GOTM 8 needs 0.57 of v6. The parts come from perf's samples per routine. Input went from 0.84 to 0.35 s over all cases, turbulence with the math library from 2.7 to 1.7 s, the memory and string routines of libc from 1.4 to 0.6 s. The equation of state is 38 % of medsea_west (400 levels) in GOTM 8 against 24 % in v6: TEOS-10's 75-term polynomial every step, where v6's cases used Jackett et al. (2005). nns_annual writes every variable every hour: two thirds of its time is netCDF output in both versions. Compilers, measured by MBW on the North Sea setup (December 2026): MBW with GOTM and airsea built by ifx 2026.3 is 8-11 % slower than with gfortran 16, with ifx's defaults and with reproducible flags (-fp-model=precise -no-fma) alike, and not bit-identical to gfortran even then, as GOTM, airsea and TEOS-10 call math functions that ifx takes from Intel's library. gfortran 16 no longer inlines the GSW routines (MBW adds --param=max-inline-insns-auto=1000 for TEOS-10): flags per compiler version are TODO 173.
:::

## Many columns on many threads

| Turbulence3D, 20 000 columns | 1 | 2 | 4 | 8 | 16 threads |
|---|---|---|---|---|---|
| ms per step | 62.6 | 31.9 | 17.0 | 8.3 | 6.5 |
| speed-up | 1.0 | 2.0 | 3.7 | 7.5 | 9.7 |

- **Turbulence** takes the column's state as an argument: `do_turbulence_column(state, …)`
- **OpenMP** over the columns in `gotm.turbulence` (`threads=`): the same results for any number of threads
- **Mean flow** is a component: sub-stages, own inputs, `gotm::meanflow` as a library; GOTM is the shell that calls them
- Next: a column-fastest layout for GPUs (stage 3)

::: notes
Turbulence3D with 20 000 columns of 50 layers, k-epsilon, on a 10-core i9-9900X (hyper-threading gives 20). One thread costs the same as before. Each thread has its own scratch work set; the persistent arrays (tke, eps, L, num, nuh, kb, epsb) are the column's. A test compares 1 thread with 3, 4 and the default bit for bit, for seven closures, in the column and the 3D interface. With the mass flux's hook set, one thread. OpenMP is a build option (GOTM_USE_OPENMP, off by default). The mean flow no longer uses the observations, GOTM's settings or the Stokes drift module: its inputs come as a record of pointers, its configuration as settings branches. find_package(gotm) now works from a library-only install too. Each step bit-identical.
:::

## Whole columns on threads

| 16 ows_papa columns, 3 months (s) | 1 | 2 | 4 | 8 | 16 threads |
|---|---|---|---|---|---|
| Fortran I/O, no output | 4.15 | 2.39 | 1.47 | 1.03 | 1.01 |
| Fortran I/O, with output | 5.43 | 4.92 | 2.68 | 2.28 | 3.10 |

- `gotm_columns --threads N`, `gotm.Columns(threads=N)`: each column bit-identical with its single run, restarts exact
- Inputs read serially; stepping **and output** in parallel (only the file writing serial): 20 nns members, 10 threads **31 → 19 s**
- Refused on threads for now: FABM, STIM, adaptive coordinates
- NetCDF inputs: `records: N` reads N records at once (−1: all), shared between columns – ERA5 forcing 9.2 s → 3.3 s

::: notes
29 December 2026, i9-9900X with 10 cores. Every name that selects a column (the state records, the clock, the field manager, the profiler's current record) is OpenMP threadprivate, so each thread steps its own column; the TEOS-10 memos, the surface fluxes, the observed profiles and the profiler counts became per column first. Reading inputs stays serial, because NetCDF is not thread-safe, and caps the gain: without output 4x on 8 threads. The table's output row is from before 30 December, when the output was also done one column after the other; since then step_output and the gathering of each column's values run in the threads, and only flexout's writing is serial. gotm-ensemble measured it on 20 members of nns_annual, one year: 1 thread 104 s, 5 threads 38 to 29 s, 10 threads 31 to 19 s, 20 threads 36 to 20 s (without output 90, 22, 13, 12 s). 20 separate processes take 7.5 s: threads save memory and processes, not yet time; the serial input is next (TODO 169). On the Python road the inputs come through a Python callback, so threads help little there (13.8 s to 9.8 s). The bug found on the way: the measures of the observed temperature and salinity were shared between columns, so every column used the last column's; single runs were never affected. FABM (one FABM model per column, TODO 164), STIM's driver and the adaptive grid come next. The read size: one integer per NetCDF input, 1 by default as before; blocks of 100 or more make ows_papa's NetCDF profiles 28 % faster than one record per read, and the ERA5 forcing of nns_annual nearly three times; 16 members with -1 hold the profiles once, 489 MB instead of 1090 MB.
:::

## 3D hosts: copy only what is read

| Turbulence3D, 200 × 100, 34 % land | 1 | 4 | 16 threads |
|---|---|---|---|
| before, ms per step | 34.7 | 8.96 | 3.35 |
| only what is read | 31.6 | 8.31 | 2.95 |

- **Water points only**, each to its own bottom; land and halos untouched
- **`kb`, `epsb` copied in only when read**: needed only by `cmue_a`, `cmue_b` and a prognostic `kb`; so legacy GETM and pyGOTM are right with `cmue_c`/`cmue_d`
- **airsea**: humidity inlined (150 → 90 µs), optional land mask
- MBW's North Sea, ms per step: turbulence **0.72 → 0.59** (pyGOTM 0.48), air-sea 0.94 → 0.88 (pyGETM 0.77)

::: notes
29 December 2026 (TODO 171, 172), from MBW's timing against pyGOTM, which was faster in the turbulence step. The question was why pyGOTM, which copies only tke, eps, L, num and nuh per column and leaves kb in GOTM's one module array, gives right results although alpha_mnb reads the previous kb. Reading the code: the previous kb only enters at, the buoyancy time-scale ratio, and at is read only by cmue_a and cmue_b; the previous epsb only by kbeq (the prognostic kb), r_ratio and cmue_a. With the algebraic kb and epsb and cmue_c, cmue_d or cmue_d_h15 (the usual choices, MBW's and pyGETM's) the step sets kb and epsb before anything reads them, so a neighbour's kb does no harm. With cmue_a, cmue_b or a prognostic kb each column needs its own kb and epsb, which legacy GETM and pyGOTM do not keep. Turbulence3D now copies them in only when read and always writes them back, for output and restarts. It also copies only the water points with their own bottom (MBW's prototype), and allocates its buffers once per thread. A test puts NaN and inf outside the columns and tripled kb and epsb before a step: nothing changes with the algebraic closures, kb changes with the prognostic one. The air-sea part: gfortran does not inline public module procedures in position-independent code (the Python extension), so humidity's helpers got private copies; same operations, bit for bit. The optional mask of humidity_2d, kondo_2d and constant_cd_2d sets land to zero in the same pass, which MBW used to do afterwards. Found on the way: humidity_2d with the wet-bulb temperature on a sub-range took the whole grid's pressure (whole grids were right). MBW checked 32 arrays after one day: identical. MBW's measurements (legacy GETM's North Sea setup, 14 400 steps of 60 s, no output, orca): perf shows GOTM's column routines take the same time as pygotm's; the remaining gap is step_block itself (0.21 against 0.11 ms for pygotm's calculate_3d before the fix, 70 % of it copying). Turbulence and air-sea together are now about 0.18 ms per step behind, some 2 % of MBW's step.
:::

## Towards a column view

- **A column = its state + its configuration:** records per component (turbulence, mean flow, density, air-sea, lakes, add-ons); 3D setups share one configuration, ensembles have one per column
- **Kernels take the column:** `do_turbulence_column(state, config, …)`, the mean flow's sub-stages `(state, config, …)`; add-ons get the column handed to them
- **From outside:** old calls still work (module names point at the current column); new hosts keep one state per column, no copying in and out; columns may differ in parameters, inputs, restart files
- **Now:** TEOS-10 memos and timers per column, whole columns on threads with their output; `Turbulence3D` copies only what is read; FABM, STIM and the adaptive grid next

::: notes
Until GOTM 7 everything lived in module variables: one column per process, and a host such as GETM copied tke, eps, L, num and nuh of each water column into GOTM's arrays and back again every step. In GOTM 8 each component has a state record (what carries from one step to the next) and a configuration record (methods, parameters and the constants derived from them). A column holds pointers to its records; in a 3D model all columns share one configuration, in a parameter ensemble (parsac) each column has its own. The routines take the records as arguments; the old module names remain as pointers to the current column, so existing code and the add-ons keep working unchanged and every step is bit-identical. For hosts this means: keep a state per column and call the column kernel, no copies; gotm.turbulence.Turbulence3D does this for MBW, on threads. gotm.Columns runs whole GOTM columns, with their own parameters, input files and restart files, with Fortran or Python I/O. The add-on hooks get a column view (29 December); the TEOS-10 memos and the profiler timers are per column, and whole columns step on threads (gotm_columns --threads, gotm.Columns(threads=)); FABM, STIM and the adaptive grid are refused there until they are per column too.
:::

## Legacy GETM on GOTM 8: a short list

1. **Build:** GOTM as a subproject with `GOTM_BUILD_LIBRARIES_ONLY` (or `find_package(gotm)` from an install); link `gotm::turbulence` as now
2. **Turbulence:** unchanged: `init_turbulence(unit, 'gotmturb.nml', kmax)` reads the namelist; `do_turbulence(...)` and `tke`, `eps`, `L`, `num`, `nuh` as before – enough for algebraic `kb` with `cmue_c`/`cmue_d`; with `cmue_a`/`cmue_b` or a prognostic `kb` also keep `kb`, `epsb` per column
3. **Check `gotmturb.nml`** against GOTM 8's turbulence settings (renamed or removed keys), with a one-column test
4. **FABM (if used):** GOTM 8's `gotm_fabm` has no namelist road: configure from `fabm.yaml`, adapt the calls (`init_gotm_fabm`, `set_env_gotm_fabm`)
5. **Later:** a state per column (`do_turbulence_column`) instead of copying in and out: faster, and threads

::: notes
Legacy GETM (getm-model/code) uses GOTM only for the turbulence closure and, optionally, through gotm_fabm. Its src/3d/gotm.F90 copies the column's tke, eps, L, num and nuh into GOTM's module arrays, calls do_turbulence and copies the results back; src/getm/initialise.F90 calls init_turbulence with the namelist file gotmturb.nml and init_tridiagonal. All of that still exists in GOTM 8: init_turbulence is a generic with a namelist and a YAML version, the namelist version calls post_init_turbulence when it gets the number of layers, and do_turbulence works on the current column through the module names. So the turbulence part should build and run with little or no change. One thing to know, found in December 2026: GETM keeps only tke, eps, L, num and nuh per column, so each column starts from the kb and epsb the previous column left behind. That is harmless with the algebraic kb and epsb and cmue_c or cmue_d, where a step sets both before use, but wrong with cmue_a, cmue_b or the prognostic kb; there GETM must keep kb and epsb per column as well (or use do_turbulence_column). what needs checking is the namelist itself against GOTM 8's settings, and the build (GOTM 8 fetches its externals, e.g. vertical-grids, at configure time). FABM is the real work: GETM calls configure_gotm_fabm_from_nml and the old signatures of gotm_fabm_create_model and init_gotm_fabm, which are gone; GOTM 8 configures FABM from YAML. Once it runs, GETM can keep one turbulence state per water column and call do_turbulence_column, as MBW does: no copying, and the columns can step on threads. No YAML is needed in GETM for any of this.
:::

## Reviewing GOTM 8 the same way

- `pre-v7..pre-v8`: 237 commits, 19 000 lines added – read by seven reviewers by area, each finding verified
- **116 findings**, 113 confirmed: 6 high, 26 medium
- High, e.g.: the columns of `gotm_columns` shared one clock (wrong input records); the water balance was shared between columns; adaptive coordinates with a hypsometry were not refused
- Each fix on the topic branch that owns the code, then `pre-v8` rebuilt: bit-identical unless the fix is meant to change results
- CI now builds every add-on (`all-addons`); the GOTM 8 workflows are still off, so checked locally

::: notes
22 December 2026, the same procedure as for GOTM 7: areas operators and adaptive coordinates; geometry, water balance and add-on adapters; air-sea; turbulence and FABM; the driver, columns and inputs; Python and the C API; build, tests and docs. Most findings were in combinations of the new features: several columns with state that was still module-wide, adaptive coordinates or the mass flux with a geometry. Combinations that are not supported yet now stop with a message instead of running wrongly. The fixes are on topic branches v8/review-*, merged into pre-v8 by the rebuild script. The work items that were waiting in the plans went in at the same time: the air-sea constants, the sst and sss output, the namelist defaults of the turbulence (31 settings differed from the YAML defaults), the sediment bands.
:::

