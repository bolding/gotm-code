---
orphan: true
---

# KPP through CVMix

*GOTM 7.0 · 2024-01 to 2026-03*

GOTM's own KPP implementation is removed: KPP comes from the Community Vertical Mixing
project (CVMix; `turb_method: cvmix`, build with `-DGOTM_USE_CVMIX=ON`). The CVMix
interface gained:

- the non-local transport by default;
- a bottom boundary layer;
- the depths of the surface and bottom boundary layers in the output;
- the gradient Richardson number in the diagnostics, and TEOS-10 densities;
- a clear stop when `cvmix` is chosen in a GOTM built without it.

A bug in the indices of the interior layer was fixed (#49).

**Results**: Results of KPP setups differ from GOTM 6.0's internal KPP.

## Commits

- 2022-02-25 [f8d8f4f1](https://github.com/gotm-model/code/commit/f8d8f4f1) cvmix: updated to \_input in soubroutine calls
- 2024-01-14 [e9470061](https://github.com/gotm-model/code/commit/e9470061) removed internal KPP module of GOTM
- 2024-01-19 [9b16687d](https://github.com/gotm-model/code/commit/9b16687d) removed remaining references and bugs related to old KPP implementation
- 2024-01-20 [75b2b04e](https://github.com/gotm-model/code/commit/75b2b04e) made diagnostics.F90 compatible with CVMix, add computation of Rig
- 2024-03-17 [2fd3eec7](https://github.com/gotm-model/code/commit/2fd3eec7) adjusted CVMIX interface to account for new TEOS-10 implementation
- 2024-05-21 [3e787036](https://github.com/gotm-model/code/commit/3e787036) Include non-local mixing by default and clean up KPP preprocessor macros (#47)
- 2024-05-27 [24a4a012](https://github.com/gotm-model/code/commit/24a4a012) Add bottom layer in the CVMix module and clean up the Stokes drift module (#48)
- 2024-05-28 [1df59e3d](https://github.com/gotm-model/code/commit/1df59e3d) Fix a bug in the indices of cvmix interior layer (#49)
- 2024-06-17 [be04492e](https://github.com/gotm-model/code/commit/be04492e) fatal error on turb\_method=100 without cvmix compilation
- 2026-03-25 [67e2d57a](https://github.com/gotm-model/code/commit/67e2d57a) added CVMix surface and bottom boundary layer depth

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
