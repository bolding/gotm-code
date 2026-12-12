---
orphan: true
---

# Ice (STIM)

*GOTM 7.0 · 2022-02 to 2026-01*

- The coupling to STIM (the Simple Thermodynamic Ice Model) follows STIM's API: the
  temperature and salinity equations take the fluxes of heat, water and salt between ice
  and ocean; the sea surface starts at `-Hice ρ_ice/ρ0` under ice.
- STIM updated, mainly the Winton model.
- One variable `ice_cover` instead of many preprocessor branches; GOTM builds without
  STIM again.
- The advective heat flux only under ice cover (#79).
- Fixes: the units of the ice-ocean salt flux, the ice-ocean heat flux, the registration
  of the ice output.

In several columns: see {doc}`ice_columns`.

## Commits

- 2022-02-23 [1e65f753](https://github.com/gotm-model/code/commit/1e65f753) merging the plume branch
- 2023-12-04 [0e127664](https://github.com/gotm-model/code/commit/0e127664) update STIM - mainly Winton
- 2023-11-27 [ddf90556](https://github.com/gotm-model/code/commit/ddf90556) always use variable ice\_cover - save many ifdefs
- 2023-11-09 [5d2cbc9f](https://github.com/gotm-model/code/commit/5d2cbc9f) proper initialization of zeta in case of ice
- 2023-12-05 [2f2e5343](https://github.com/gotm-model/code/commit/2f2e5343) fixed compilation without STIM
- 2024-01-08 [fe212ce8](https://github.com/gotm-model/code/commit/fe212ce8) updated STIM
- 2024-01-13 [c20b260f](https://github.com/gotm-model/code/commit/c20b260f) missing shf=cean\_ice\_heat\_flux added in gotm.F90
- 2024-01-15 [edc18f9f](https://github.com/gotm-model/code/commit/edc18f9f) fixed initialization of zeta with ice
- 2024-01-15 [32af9f29](https://github.com/gotm-model/code/commit/32af9f29) fixed register\_stim\_variables()
- 2024-01-15 [dd4e3c7f](https://github.com/gotm-model/code/commit/dd4e3c7f) fixed units for ice ocean salt flux
- 2025-06-04 [f421b41a](https://github.com/gotm-model/code/commit/f421b41a) updated stim
- 2026-01-13 [91a63348](https://github.com/gotm-model/code/commit/91a63348) avdvective temperature flux only for ice cover (#79)

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
