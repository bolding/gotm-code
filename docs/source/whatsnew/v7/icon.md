---
orphan: true
---

# Stability functions of ICON

*GOTM 7.0 · 2026-07*

The stability functions of the TKE scheme of ICON-O (Gaspar et al., 1990, as implemented
in ICON; Brüggemann et al., 2024) for the first-order models:

```yaml
turbulence:
  turb_method: first_order
  stab_method: icon
```

## Commits

- 2026-07-14 [84f8d8e9](https://github.com/gotm-model/code/commit/84f8d8e9) Included stability functions for Gaspard implementation in ICON as described in Brueggemann et al. (2024)
- 2026-11-29 [c9968f79](https://github.com/gotm-model/code/commit/c9968f79) FORD comments for cmue\_icon; remove backup files committed by mistake

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
