---
orphan: true
---

# Updating old setups; configuration checks

*GOTM 7.0 · 2026-12*

`gotm-py update` converts setups of GOTM 5 and 6 to the current configuration (with a
page for users). The configuration format is checked in CI and by a pre-push hook, and
the test cases were converted.

## Commits

- 2026-12-08 [81441337](https://github.com/gotm-model/code/commit/81441337) gotm-py update: update setups from GOTM 5 and 6, and a page for users
- 2026-12-08 [dce47e0b](https://github.com/gotm-model/code/commit/dce47e0b) Configuration format checks: CI, a pre-push hook, and converting the cases
- 2026-12-08 [33672451](https://github.com/gotm-model/code/commit/33672451) pre-push hook: skip branches from before the check; build a worktree without a build directory under .git/gotm-config
- 2026-12-08 [b79a7796](https://github.com/gotm-model/code/commit/b79a7796) pre-push hook: the test cases from git config gotm.cases as well
- 2026-12-08 [408e4318](https://github.com/gotm-model/code/commit/408e4318) pre-push hook: unset git's environment for hooks before using the base worktree

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
