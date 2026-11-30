# GOTM

GOTM, the General Ocean Turbulence Model: a 1D water column model in Fortran, with a
Python front end (package `gotm`) added in 2026-11. Plan and status:
`docs/PYTHON_PLAN.md` (keep it up to date).

## Repository rules
- GOTM 8 lives in gotm-model/source (created 2026-11-30; documentation at
  https://gotm.net/source/, built by .github/workflows/docs.yml). This clone is
  `~/source/repos/GOTM/gotm-py`: remote `source` = gotm-model/source (branch `main`,
  pushed from `feature/python`); `local` = `~/source/repos/GOTM/code` and `origin` =
  gotm-model/code (GOTM 7) have push disabled. Push only when the user asks.
- The Python front end is an **extension**: never break the Fortran executable or the
  library-only build (`GOTM_BUILD_LIBRARIES_ONLY`).
- Do not use or modify `~/source/repos/GOTM/pygotm`.
- One trunk; see `CONTRIBUTING.md`.
- **Results must stay bit-identical** unless a change is meant to alter them. Check
  with `tools/regression.py` against the baselines in
  `~/source/repos/GOTM/gotm-reference/` (cases in `~/source/repos/GOTM/gotm-cases`).

## Layout
- `src/`: the Fortran model. `src/gotm/gotm.F90` has the driver; the time step is split
  into public stages (`step_prepare` ... `step_output`) that `integrate_gotm` and the
  Python front end both call.
- `python/gotm_capi.F90`: `bind(c)` layer (stages, configuration, field access).
- `python/gotm/`: the package (`_gotm.pyx`, `simulation.py`, `component.py`, `cli.py`).
- `python/tests/`: pytest; model runs go in subprocesses (one simulation per process).
- `tools/regression.py`: run gotm-cases with a driver and compare outputs.
- `docs/`: Sphinx (`docs/source`); `project.md`: FORD (pages in `ford/pages`). `make -C docs html` builds both.

## Build (conda env `gotm-py`)
Use conda's compilers explicitly; the system gfortran does not match conda's
`netcdf.mod`:

```
source ~/miniconda3/etc/profile.d/conda.sh && conda activate gotm-py
cmake -S . -B build -G Ninja -DCMAKE_Fortran_COMPILER=$CONDA_PREFIX/bin/gfortran
cmake --build build
pip install --no-build-isolation -e . \
  -Ccmake.define.CMAKE_Fortran_COMPILER=$CONDA_PREFIX/bin/gfortran \
  -Ccmake.define.CMAKE_C_COMPILER=$CONDA_PREFIX/bin/x86_64-conda-linux-gnu-cc
python -m pytest
python tools/regression.py run --python --skip resolute OUT
python tools/regression.py compare ~/source/repos/GOTM/gotm-reference/fortran-771b3b5a OUT
```

`resolute` needs STIM (`-DGOTM_USE_STIM=ON`).
