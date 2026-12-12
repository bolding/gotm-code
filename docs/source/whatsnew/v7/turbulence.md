---
orphan: true
---

# Turbulence: the k-ω model and constant mixing

*GOTM 7.0 · 2022-06 to 2024-05*

- The **k-ω model** (Umlauf et al., 2003) as a length-scale equation of its own
  (`len_scale_method: omega`), with its Schmidt number `sig_kw`; the defaults of the
  turbulence settings were revised with it.
- **`turb_method: no_model`**: constant viscosity and diffusivity
  (`turb_param: const_num`, `const_nuh`), e.g. for tests and idealised cases.
- The outdated ISPRAMIX model is removed.
- Two-equation models: the length scale is updated with the k of the previous step, and
  ε is computed from the length scale after it has been clipped (Ramsey Harcourt, Qing Li);
  the length scale of GLS is computed once.

```yaml
turbulence:
  turb_method: second_order
  len_scale_method: omega        # k-omega
```

**Results**: The changes to the length scale change results of two-equation models slightly.

## Commits

- 2022-06-17 [5dd55a99](https://github.com/gotm-model/code/commit/5dd55a99) consistent use of tkeo to update L (Ramsey Harcourt, Qing Li)
- 2022-06-17 [b6d2fede](https://github.com/gotm-model/code/commit/b6d2fede) calculate eps in terms of L after L was clipped (Ramsey Harcourt, Qing Li)
- 2022-06-20 [1eeb861c](https://github.com/gotm-model/code/commit/1eeb861c) only calculate L once for gls
- 2022-06-24 [7e87fa88](https://github.com/gotm-model/code/commit/7e87fa88) removed outdated parameter new\_constr
- 2022-06-28 [7de74f3c](https://github.com/gotm-model/code/commit/7de74f3c) add old new\_constr parameter back to nml
- 2024-01-21 [ae71b242](https://github.com/gotm-model/code/commit/ae71b242) removed outdated ISPRAMIX turbulence model
- 2024-03-20 [85a142a1](https://github.com/gotm-model/code/commit/85a142a1) added k-omega model, revised turbulence defaults
- 2024-03-20 [fc925859](https://github.com/gotm-model/code/commit/fc925859) added support for no\_model - i.e. using constant values for num and nuh
- 2024-03-20 [fd1a167f](https://github.com/gotm-model/code/commit/fd1a167f) fixed no\_model options
- 2024-03-21 [c9743089](https://github.com/gotm-model/code/commit/c9743089) failsafe reading of kw nml
- 2024-03-22 [e9cf5f26](https://github.com/gotm-model/code/commit/e9cf5f26) redo lars changes for len\_scale\_method integers (bwd compatibility with old gotmturb.nml!)
- 2024-04-02 [77259520](https://github.com/gotm-model/code/commit/77259520) added sig\_kw to kw namelists
- 2024-05-28 [b73b4a48](https://github.com/gotm-model/code/commit/b73b4a48) bug fix in k-omega model

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
