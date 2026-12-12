---
orphan: true
---

# Plume dynamics

*GOTM 7.0 · 2021-02 to 2022-02*

A surface-attached buoyant or bottom-attached dense plume on a slope, treated as an
internal pressure gradient (#11):

```yaml
mimic_3d:
  int_pressure:
    type: plume                  # none, gradients, plume
    plume:
      type: bottom               # surface, bottom
      x_slope: 0.0
      y_slope: 0.0
```

The internal pressure gradients are in the output (`idpdx`, `idpdy`). With it, the
temperature and salinity equations take the fluxes of water and matter (also those of
ice, see {doc}`ice`).

## Commits

- 2021-02-25 [62ca29aa](https://github.com/gotm-model/code/commit/62ca29aa) Plume (#11)
- 2022-02-23 [1e65f753](https://github.com/gotm-model/code/commit/1e65f753) merging the plume branch

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
