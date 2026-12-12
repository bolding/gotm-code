---
orphan: true
---

# Tests

*GOTM 7.0 · 2026-11 to 2026-12*

Every pull request is built and all test cases are compared bit for bit with `main`
(`tools/regression.py`; CVMix setups included); CI runs only the jobs a change needs.
Nightly tests, also with STIM, with a {doc}`Tests page </tests>` and the logs of each run.

## Commits

- 2026-11-29 [7e073e50](https://github.com/gotm-model/code/commit/7e073e50) Phase 0: repository hygiene, CI and regression tool
- 2026-12-05 [40ec53db](https://github.com/gotm-model/code/commit/40ec53db) CI: the regression job skips cleanly on the first push of a branch
- 2026-12-07 [cb28f649](https://github.com/gotm-model/code/commit/cb28f649) CI: run only the jobs a change needs
- 2026-12-06 [bdbcd59c](https://github.com/gotm-model/code/commit/bdbcd59c) Nightly tests and a Tests page in the documentation
- 2026-12-06 [dff2582b](https://github.com/gotm-model/code/commit/dff2582b) nightly.sh: force the checkout of the clones, stop if it fails
- 2026-12-06 [1302f2b9](https://github.com/gotm-model/code/commit/1302f2b9) nightly.sh: Python package explicitly without STIM and CVMix; script read whole before it runs
- 2026-12-10 [08455a74](https://github.com/gotm-model/code/commit/08455a74) Nightly: keep each run's logs; retention 31 days, then the newest run of each month
- 2026-12-08 [a05c031f](https://github.com/gotm-model/code/commit/a05c031f) CI regression: build with CVMix, so that the CVMix setups of gotm-cases are checked as well

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
