---
orphan: true
---

# Configuration and output

*GOTM 7.0 · 2021-02 to 2026-04*

- **YAML only**: the namelist configuration is removed (the reader of `gotmturb.nml`
  stays for GETM); the configuration format is version 7.
- **Restart files**: their name can be set, with the output id as postfix;
  `generate_restart_file` and `force_restart_offline` for data assimilation with EAT.
- `grid: fixed_grid: true`: a vertical grid that does not change in time (a static z
  coordinate in the output).
- Seagrass: configuration refactored and fixed; GOTM reports whether it was built with it.
- The Stokes shear on the interfaces in the output (#39); standard names for more output
  variables; the type of the initial temperature and salinity in the log.
- The rarely used `EXTRA_OUTPUT` is removed; command-line parsing in a module of its own.

## Commits

- 2021-02-25 [bfe77783](https://github.com/gotm-model/code/commit/bfe77783) master branch now use 7 for config version
- 2021-12-02 [5e591c00](https://github.com/gotm-model/code/commit/5e591c00) support user modified restart file name
- 2021-12-03 [e243fbc6](https://github.com/gotm-model/code/commit/e243fbc6) use output\_id as postfix for name of written restart
- 2023-01-06 [e62bef7e](https://github.com/gotm-model/code/commit/e62bef7e) moved command line parsing to cmdline module
- 2023-03-15 [12dfc7c8](https://github.com/gotm-model/code/commit/12dfc7c8) allow GOTM to operate with EAT added variables generate\_restart\_file and force\_restart\_offline
- 2023-06-21 [acd84ca6](https://github.com/gotm-model/code/commit/acd84ca6) Save dusdz and dvsdz at cell interfaces (#39)
- 2023-09-21 [01583e98](https://github.com/gotm-model/code/commit/01583e98) report type of initial salinity and temperature
- 2024-01-16 [11d62f42](https://github.com/gotm-model/code/commit/11d62f42) removed namelist configuration - except for turbulence.nml
- 2024-06-27 [3e888d4a](https://github.com/gotm-model/code/commit/3e888d4a) refactored seagrass:
- 2025-05-28 [b176df44](https://github.com/gotm-model/code/commit/b176df44) report if compiled with support for seagrass
- 2025-05-28 [f06c99f6](https://github.com/gotm-model/code/commit/f06c99f6) seagrass - fixed configuration
- 2025-11-25 [4e217442](https://github.com/gotm-model/code/commit/4e217442) added some standard names - Nordam
- 2026-03-25 [24510e95](https://github.com/gotm-model/code/commit/24510e95) removed rarely used EXTRA\_OUTPUT
- 2026-04-09 [a668a5b9](https://github.com/gotm-model/code/commit/a668a5b9) using a gotm.yaml provided variable - fixed\_grid - to allow for non-time varying z, zi

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
