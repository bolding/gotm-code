---
project: GOTM
project_github: https://github.com/gotm-model/code
summary: General Ocean Turbulence Model 7 — Fortran reference
project_website: ../index.html
author: the GOTM team
src_dir: ./src
         ./python
output_dir: ./docs/_build/html/fortran
exclude_dir: ./src/extras/sediment
page_dir: ./ford/pages
include: ./include
extensions: F90
fpp_extensions: F90
macro: FORTRAN95
         LARGEPHYSICS
display: public
         protected
         private
source: true
search: true
graph: true
coloured_edges: true
docmark: !
predocmark: >
docmark_alt: *
predocmark_alt: |
license: gpl
favicon: ./docs/images/gotm-icon.png
mathjax_config: ./ford/mathjax-config.js
year: 2026
---

# General Ocean Turbulence Model

GOTM (General Ocean Turbulence Model) is a one-dimensional water column model
for marine and limnological applications.  It couples mean-flow dynamics to a
comprehensive set of turbulence closure schemes, making it a standard reference
tool for vertical mixing parameterisation research.

## Features

- **Turbulence closures** — k-ε, k-ω, Mellor-Yamada, and many more two-equation
  models; algebraic second-moment closures; KPP; CVMix integration.
- **Air–sea interaction** — bulk flux parameterisations (Kondo, COARE/Fairall),
  short-wave radiation with diurnal cycle, long-wave radiation, precipitation.
- **Biogeochemistry** — optional FABM coupling for arbitrary biogeochemical models.
- **Observations** — nudging/relaxation to observed temperature, salinity, and
  velocity profiles.
- **Stokes drift** — Langmuir turbulence parameterisations via wave forcing.

## Getting Started

Clone the repository (with submodules) and build with CMake:

```bash
git clone --recurse-submodules https://github.com/gotm-model/code.git
cd code
cmake -S . -B build -G Ninja
cmake --build build
```

or, for the Python front end, `pip install --no-build-isolation -e .`

Full build instructions are in the [README](https://github.com/gotm-model/code/blob/main/README.md).

## References and documentation status

- [Bibliography](page/bibliography.html): the references cited in the doc comments.
- [Documentation to do](page/doc_status.html): what is not fully documented yet.

## Repository Layout

| Directory | Contents |
|-----------|----------|
| `src/airsea/` | Air–sea flux routines |
| `src/meanflow/` | Mean-flow momentum and buoyancy equations |
| `src/turbulence/` | Turbulence closure implementations |
| `src/observations/` | Observation input and nudging |
| `src/input/` | Generic I/O utilities |
| `src/util/` | Numerical utilities (tridiagonal solver, ODE solvers, …) |
| `src/fabm/` | FABM biogeochemistry coupling |
| `src/cvmix/` | CVMix turbulence scheme coupling |
| `src/gotm/` | Top-level driver and variable registration; the time step is split into public stages (`step_prepare` ... `step_output`) |
| `python/` | Python front end: C interface (`gotm_capi.F90`) and the `gotm` package |

The Python package is documented in the [Python documentation](../index.html).

## License

GOTM is distributed under the [GNU General Public License v2](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html).
