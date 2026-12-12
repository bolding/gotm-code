---
orphan: true
---

# Build and install

*GOTM 7.0 · 2026-11 to 2026-12*

- CMake for the Fortran model; scikit-build-core for the Python package
  (`pip install .`), which installs the `gotm` executable too.
- `cmake --install` makes a self-contained tree, with the executable linked onto `PATH`.
- conda environments for both, and builds with the system's own tools.
- One fortran-yaml for GOTM, flexout and FABM: the standalone library that flexout brings
  in.

See {doc}`/getting_code`.

## Commits

- 2026-11-30 [cb43b778](https://github.com/gotm-model/code/commit/cb43b778) Build: FC in the conda environment, one Python build directory per wheel tag
- 2026-12-04 [68408586](https://github.com/gotm-model/code/commit/68408586) Install: self-contained tree, the executable linked onto PATH
- 2026-12-08 [d2323285](https://github.com/gotm-model/code/commit/d2323285) pip install of the Python package installs the gotm executable too
- 2026-12-08 [401ae9de](https://github.com/gotm-model/code/commit/401ae9de) One fortran-yaml: the standalone library from flexout, added explicitly
- 2026-12-08 [f3dd14bc](https://github.com/gotm-model/code/commit/f3dd14bc) flexout: 39f7ccc (0242b2a with a corrected commit message, same content)
- 2026-12-09 [3076fe9c](https://github.com/gotm-model/code/commit/3076fe9c) pyproject.toml: license as an SPDX expression (license = "GPL-2.0-only")

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
