---
orphan: true
---

# Fixes

*GOTM 7.0 · 2023-12 to 2026-08*

- **Vertical advection**: settings read from gotm.yaml were overwritten in gotm.F90.
- The sign of N² for the linear equation of state; `get_alpha` (Umlauf).
- The k-ω model; the `no_model` options.
- Two-layer initial profiles (Georg Umgiesser).
- Variable names in the input manager; the registration of ρ and the potential density.
- The seagrass initialisation.

**Results**: The vertical-advection fix changes results of setups with vertical advection.

## Commits

- 2023-12-06 [853c77fa](https://github.com/gotm-model/code/commit/853c77fa) sign for NN for linear eos corrected
- 2023-12-13 [d1ca9dd7](https://github.com/gotm-model/code/commit/d1ca9dd7) fixed get\_alpha - Umlauf
- 2024-04-10 [dd2a14e3](https://github.com/gotm-model/code/commit/dd2a14e3) bug fix from Georg Umgiesser included for two layers.
- 2024-04-10 [528a0cc2](https://github.com/gotm-model/code/commit/528a0cc2) bug fix corrected.
- 2024-04-15 [54310373](https://github.com/gotm-model/code/commit/54310373) fix variable names in input manager
- 2024-01-17 [61c6f27e](https://github.com/gotm-model/code/commit/61c6f27e) corrected registration of rho and rho\_p
- 2024-05-28 [b73b4a48](https://github.com/gotm-model/code/commit/b73b4a48) bug fix in k-omega model
- 2024-03-20 [fd1a167f](https://github.com/gotm-model/code/commit/fd1a167f) fixed no\_model options
- 2026-08-27 [771b3b5a](https://github.com/gotm-model/code/commit/771b3b5a) fixed bug in vertical advection (read-in parameters were accidentally overwritten in gotm.F90

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
