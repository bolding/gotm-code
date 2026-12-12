---
orphan: true
---

# Windows and macOS

*GOTM 7.0 · 2026-12*

Windows and macOS are tested on the side, not on every push: separate test branches,
kept on top of `pre-v7`, build GOTM with FABM, CVMix and STIM on Windows (MSYS2,
gfortran 16) and macOS (Apple silicon, Homebrew gfortran 16), run the unit test and all
22 test cases, and compare the results with Linux. All cases run on both. The results are
not bit-identical with Linux: the differences start at round-off level and grow in some
cases where mixing amplifies them. On macOS with Homebrew the NetCDF C library has to be
on the linker's path (`LIBRARY_PATH=$(brew --prefix)/lib`).

## Commits

- 2026-12-11 [4c1ac8a8](https://github.com/gotm-model/code/commit/4c1ac8a8) CI: not on the test/\* branches (Windows, macOS: rebased onto pre-v7 and force-pushed)

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
