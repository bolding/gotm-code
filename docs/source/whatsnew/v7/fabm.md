---
orphan: true
---

# FABM

*GOTM 7.0 · 2021-03 to 2025-06*

- The FABM configuration file can be named (`fabm: yaml_file`, default `fabm.yaml`).
- FABM gets the calendar year and the maximum time step (#64), and optionally the
  diffusivity in the cell centres.
- GOTM stops with a non-zero exit code when FABM's state becomes invalid.
- **FABM 3** (v3.0.0+13, as in GOTM 6.0.8), and GOTM's FABM coupling uses FABM's own
  interface (no longer its compatibility layer for the old one). Results are bit-identical,
  also with all feedbacks to the physics on; three aggregate diagnostics that no
  biogeochemical model contributes to (all zero in the test cases) are no longer written:
  `surface_albedo`, `surface_drag_coefficient_in_air` and, without contributions, the PAR
  attenuation coefficient.
- FABM updated to 2.1.3 and later; FABM's messages through an explicit unit; a clean
  clean-up, so that simulations can follow each other.

## Commits

- 2021-03-17 [0a7c6745](https://github.com/gotm-model/code/commit/0a7c6745) improved fabm clean-up
- 2021-07-26 [59112f8a](https://github.com/gotm-model/code/commit/59112f8a) optionally provide nuh at cell centers to fabm
- 2021-10-05 [8f7e18ca](https://github.com/gotm-model/code/commit/8f7e18ca) stop with non-zero exit code if fabm state is invalid
- 2022-02-25 [f516c9d9](https://github.com/gotm-model/code/commit/f516c9d9) gotm\_fabm: configurable FABM yaml file - default fabm.yaml
- 2022-04-04 [2dcb352a](https://github.com/gotm-model/code/commit/2dcb352a) mark fabm/yaml\_file as advanced option (hidden by default)
- 2023-05-25 [584e8943](https://github.com/gotm-model/code/commit/584e8943) use explicit unit for fabm log messages
- 2024-01-08 [909223ac](https://github.com/gotm-model/code/commit/909223ac) updated FABM
- 2024-08-05 [3c851d65](https://github.com/gotm-model/code/commit/3c851d65) updated FABM to 2.1.3
- 2025-05-26 [fa1c029c](https://github.com/gotm-model/code/commit/fa1c029c) update extern/fabm (#61)
- 2025-06-03 [da8b5f35](https://github.com/gotm-model/code/commit/da8b5f35) fabm\_calendar\_year: provide calendar\_year and maximum\_time\_step to FABM (#64)
- 2026-12-12 [f38f0d07](https://github.com/gotm-model/code/commit/f38f0d07) FABM 3: extern/fabm at f85de87 (v3.0.0+13), as in GOTM 6.0.8
- 2026-12-12 [546418c4](https://github.com/gotm-model/code/commit/546418c4) FABM 3 API: GOTM's FABM coupling without fabm\_v0\_compatibility
- 2026-12-12 [de77be3a](https://github.com/gotm-model/code/commit/de77be3a) FABM: new jobs for each simulation (a second FABM run in one process failed)

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
