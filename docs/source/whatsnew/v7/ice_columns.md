---
orphan: true
---

# Ice in several columns

*GOTM 7.0 · 2026-12*

Ice (STIM) works in several columns (`gotm.Columns`): each column has its own ice state.
A second simulation in the same process no longer stops (STIM's clean-up resets
everything). The nightly tests run the Python tests with STIM.

**Results**: Results of the test cases are unchanged.

## Commits

- 2026-12-11 [338df056](https://github.com/gotm-model/code/commit/338df056) Ice (STIM) in several columns; the nightly tests the Python package with STIM
- 2026-12-11 [5da61651](https://github.com/gotm-model/code/commit/5da61651) STIM at c66b837 (fix/state): a state per water column, clean\_stim resets everything

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
