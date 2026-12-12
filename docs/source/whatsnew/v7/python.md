---
orphan: true
---

# Python package

*GOTM 7.0 · 2026-11 to 2026-12*

The `gotm` Python package runs the same Fortran code, stage by stage (the time step of
`integrate_gotm` is split into public stages), with the same results as the `gotm`
executable, bit for bit. With it:

- components acting between the stages, written in Python ({doc}`/components`);
- input and output by Python as an option (`gotm-py run --python-io`);
- several columns in one process (`gotm.Columns`), ensembles in parallel processes
  (`gotm.Ensemble`), each member with its own log;
- the turbulence closure for many columns of a host model (`gotm.turbulence`,
  `Turbulence3D`, with columns of different depth);
- a complete clean-up, so that simulations can follow each other in one process.

See {doc}`/python` and the {doc}`tutorials </python_tutorials>`.

**Results**: Bit-identical with the `gotm` executable.

## Commits

- 2026-11-29 [0f5828a4](https://github.com/gotm-model/code/commit/0f5828a4) Split the time step of integrate\_gotm into public stages
- 2026-11-29 [bafda7cf](https://github.com/gotm-model/code/commit/bafda7cf) Python front end: gotm package with a Python time loop over the Fortran stages
- 2026-11-29 [83bab45a](https://github.com/gotm-model/code/commit/83bab45a) Python road (phase 3, part 1): configuration, input readers, output writer
- 2026-11-29 [905e95d9](https://github.com/gotm-model/code/commit/905e95d9) Python road (phase 3, part 2): Python reads all input files and writes all output
- 2026-11-29 [08f4104d](https://github.com/gotm-model/code/commit/08f4104d) Phase 5, part 1: complete clean-up, so simulations can follow each other in one process
- 2026-11-29 [f622638d](https://github.com/gotm-model/code/commit/f622638d) Phase 5b, step 1: turbulence state per column
- 2026-11-29 [d1897d9b](https://github.com/gotm-model/code/commit/d1897d9b) Phase 5b, step 2: mean flow state per column
- 2026-11-29 [7ad2e8a3](https://github.com/gotm-model/code/commit/7ad2e8a3) Phase 5b, step 3: density and diagnostics state per column
- 2026-11-29 [c7485643](https://github.com/gotm-model/code/commit/c7485643) Turbulence closure for many columns (host models): gotm.turbulence
- 2026-11-30 [77ff7909](https://github.com/gotm-model/code/commit/77ff7909) Phase 5b completed: several columns in one process (gotm.Columns)
- 2026-11-30 [7c44ea20](https://github.com/gotm-model/code/commit/7c44ea20) Input sources and fluxes for a given SST
- 2026-12-01 [05864398](https://github.com/gotm-model/code/commit/05864398) Turbulence for 3D hosts (Turbulence3D) and GOTM's output to a Python logger
- 2026-12-01 [9175f148](https://github.com/gotm-model/code/commit/9175f148) Turbulence for hosts: only the persistent state per column, one shared work set
- 2026-12-04 [61b70d9e](https://github.com/gotm-model/code/commit/61b70d9e) Turbulence3D: columns with fewer layers (kbot), e.g. ensembles as (nlev, 1, ncols)
- 2026-12-04 [0cedf281](https://github.com/gotm-model/code/commit/0cedf281) Columns: gather/scatter, all columns as (nlev+1, 1, ncols) arrays (MBW's layout)
- 2026-12-06 [128fb86c](https://github.com/gotm-model/code/commit/128fb86c) Ensemble: one member per fresh worker process; a dying worker raises instead of hanging
- 2026-12-07 [f517ed6e](https://github.com/gotm-model/code/commit/f517ed6e) Ensemble: each member's messages in a log file of its own
- 2026-12-08 [934946c3](https://github.com/gotm-model/code/commit/934946c3) gotm.Ensemble: a class for ensembles, the counterpart of gotm.Columns
- 2026-12-12 [5728f5d1](https://github.com/gotm-model/code/commit/5728f5d1) gotm-py notebook: Jupyter notebooks from the example scripts

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
