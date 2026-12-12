---
orphan: true
---

# Langmuir turbulence

*GOTM 7.0 · 2022-06, 2024-06*

Two parameterisations of Langmuir turbulence, both driven by the Stokes drift
(`stokes_drift` in gotm.yaml):

- **Kantha and Clayson (2004)**: Stokes production of turbulent kinetic energy in all
  two-equation models, with its coefficient in the length-scale equation (`ce4` in the ε
  equation, `cpsi4` in the generic equation, `e6` in the q²l equation) (Klingbeil and
  Umlauf).
- **Harcourt (2015)**: second-order closure with Langmuir terms
  (`scnd: method: quasi_eq_h15`).

```yaml
turbulence:
  scnd:
    method: quasi_eq_h15          # Harcourt (2015)
```

## Commits

- 2022-06-19 [70521669](https://github.com/gotm-model/code/commit/70521669) adding Kantha and Clayson (2004) Langmuir parameterization to all two-equation models - Klingbeil and Umlauf
- 2024-06-23 [3a0db810](https://github.com/gotm-model/code/commit/3a0db810) Langmuir, Kantha and Clayson (2004) , Harcourt (2015)

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
