---
orphan: true
---

# Surface and bottom

*GOTM 7.0 · 2024-04 to 2025-09*

- **Longwave radiation from file**, as net or downward radiation
  (`surface: longwave_radiation: method: file`, `type: 1` net, `2` downward; #67), and
  the term is called longwave radiation throughout (was back-radiation).
- The Stefan-Boltzmann constant with full precision (#69).
- Shortwave radiation from file handled properly (net or downward, `swr: type`).
- The correction of the sensible heat flux for rain fixed.
- `physical_constants: rotation_period` as a setting (#54), e.g. for other planets or
  idealised cases.
- A bottom without stress: `bottom: calc_bottom_stress: false` (#60).

## Commits

- 2022-10-27 [ec5550ef](https://github.com/gotm-model/code/commit/ec5550ef) fixed options for short wave radiation configuration
- 2024-04-16 [204083fe](https://github.com/gotm-model/code/commit/204083fe) fixed sensible heat flux correction due to rainfall
- 2024-11-20 [949f7c38](https://github.com/gotm-model/code/commit/949f7c38) rotation\_period is a free parameter (#54)
- 2025-05-26 [8e4ec4e7](https://github.com/gotm-model/code/commit/8e4ec4e7) no stress bottom (#60)
- 2025-07-14 [378058b8](https://github.com/gotm-model/code/commit/378058b8) standard input for longwave (#67)
- 2025-07-17 [cf46b63f](https://github.com/gotm-model/code/commit/cf46b63f) Increases Stefan-Boltzmann constant precision (#69)
- 2025-08-05 [d6e64f1d](https://github.com/gotm-model/code/commit/d6e64f1d) changed back-radiation to longwave radiation - Stips
- 2025-08-12 [269a7e24](https://github.com/gotm-model/code/commit/269a7e24) suport for reading longwave radiation - net and downward
- 2025-09-18 [2cd402d6](https://github.com/gotm-model/code/commit/2cd402d6) proper handling of swr from file - Nicolas

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
