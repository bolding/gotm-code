# GOTM: one trunk, and a Python front end (plan and status)

Started 2026-11-29, in the clone `~/source/repos/GOTM/gotm-py` (branch
`feature/python`), following the way MBW extended GETM via pyGETM: a Python time
loop over Fortran kernels, pluggable components, a scikit-build-core build, and a
bit-identical check at the end of every phase.

**Ground rules (decided):**

- The Python front end is an **extension, not a replacement**. The Fortran `gotm`
  executable and the library-only CMake targets (e.g. `turbulence`) stay, and are
  built exactly as before.
- Built **from the ground up**; the existing `pygotm` (turbulence-only wrapper used
  by pyGETM/MBW) is not used and not touched. The Python package is called `gotm`.
- Documentation: **FORD** for Fortran, **Sphinx** for Python and the user guide,
  served from one tree (`make -C docs html`).
- GPU work is **deferred**.

## Branching

One trunk (`master`), short-lived `feature/*` and `fix/*` branches, release tags,
and `release/X.Y` maintenance branches that only receive cherry-picked fixes. See
`CONTRIBUTING.md`. Still to do on GitHub (needs the maintainers): protect
`master`/`release/*`, rename `v6.0` to `release/6.0` or freeze it, archive the old
branches as `archive/<name>` tags, tag `v7.0.0`.

## Status

| Phase | What | Status |
|---|---|---|
| 0 | Hygiene (generated files untracked, stray files removed, https submodule URLs, .gitignore), CI, regression tool, Fortran baseline | done |
| 1 | scikit-build-core build behind CMake option `GOTM_BUILD_PYTHON`; `gotm` package; `gotm-py` command | done |
| 2 | Time step split into public stages in `gotm.F90`; Python time loop over them; components with hooks; zero-copy access to all registered fields | done, bit-identical on all cases |
| docs | Sphinx (`docs/source`) + FORD (`ford/gotm.md`) | done |
| 3 | Python-side input and output, alongside Fortran's | to discuss |
| 4 | Components | to discuss |
| 5 | Model state per column; several models per process | to discuss |
| 6 | Release: wheels, conda-forge | later |
| — | FORD doc comments in the Fortran code (convert protex headers) | done (from the `ford` branch, repaired) |

Verification: `tools/regression.py` runs every gotm-cases case with a driver and
compares outputs bit for bit. The baselines from the original code (commit
771b3b5a) are in `~/source/repos/GOTM/gotm-reference/` (`fortran-771b3b5a`: default
build, 21 cases; `fortran-771b3b5a-all`: CVMix + STIM, 22 cases). The stage split
and the Python driver are bit-identical with both.

Also fixed on the way: the libraries-only build (`GOTM_BUILD_LIBRARIES_ONLY`) did not
compile, because `airsea_driver` and `gotm_fabm_io` need the input manager.

## Architecture (phases 1 and 2)

```
gotm-py run / gotm.Simulation           Python: time loop, hooks, CLI
        │
python/gotm/_gotm.pyx                   Cython bindings
        │
python/gotm_capi.F90  (bind(c))         configure, initialize, stages, finalize,
        │                               field access via the field manager
src/gotm/gotm.F90                       initialize_gotm, start_integration,
                                        step_prepare, step_surface, step_meanflow,
                                        step_biogeochemistry, step_turbulence,
                                        step_diagnostics, step_output, finalize_gotm
```

`integrate_gotm` (used by the executable) calls the same stage routines, so both
drivers run identical code. Hooks run after each stage (`after_prepare`,
`after_surface`, ..., `after_output`, plus `start`, `before_step`, `finish`); only
hooks a component overrides are called.

## Known limitations

- **One simulation per process.** GOTM's state is in Fortran module variables, and
  the clean-up routines do not release everything (a second `initialize_gotm`
  stops in `init_meanflow` with "Error allocating (alpha)"). The Python side
  refuses a second simulation with a clear error.
- **`stop` in Fortran ends the Python process**, e.g. for an invalid configuration.
  Replacing `stop` by error returns in the initialisation path would let Python
  raise exceptions instead.
- Fields registered with 2D/3D data are not exposed yet (GOTM registers 0D and 1D).

## Phases 3 and following, reframed as extensions (for discussion)

The first draft had Python *take over* configuration, input and output, and move
FABM out of the Fortran driver. With the Fortran model staying, these become
additions:

3. **Python input and output, next to Fortran's.**
   - Output: an optional Python writer fed from `sim.fields` (e.g. xarray/zarr, or
     in-memory results for notebooks and calibration), while flexout output keeps
     working.
   - Input: forcing supplied from Python (arrays, xarray) through a hook after
     `prepare`, overriding a file-based input. Requires exposing the input objects
     (`type_scalar_input`/`type_profile_input` values) through the C interface.
   - Configuration: build or modify `gotm.yaml` settings from Python (a dict, then
     written to a temporary file), useful for ensembles and parameter sweeps.
4. **Components.** FABM, ice, seagrass and CVMix stay in the Fortran driver.
   Components are new Python functionality: nudging and data assimilation, custom
   forcing, online analysis, coupling (e.g. to EAT). Competing roles (MBW's
   exclusive roles) only if a Python component replaces a Fortran process.
5. **State per column.** Move module state into derived types so that several
   GOTM columns can exist in one process (ensembles, EAT, 3D hosts), and so that
   the clean-up is complete. This is also the prerequisite for the deferred GPU
   work. Large and touches most modules; do it module by module behind the
   regression check.
6. **Release.** cibuildwheel wheels, conda-forge recipe, Sphinx + FORD on Read the
   Docs or GitHub Pages.

## FORD doc comments in the Fortran code (done 2026-11-29)

The protex headers had already been converted to FORD comments on the local branch
`ford` (2026-03-09), but that conversion also deleted or moved code in six files,
committed personal backup files, the conversion scripts and old source trees, and
had fallen 9 commits behind `master`. Repaired on `fix/ford-docs`:

- restored the lost code (`density`, `seagrass`, `register_all_variables`,
  `cmdline`, `gotm_fabm`, `sediment`); every file under `src/` then had the same
  statement sequence as the branch's base, and all cases were bit-identical with it
- merged `master` (ICON, vertical advection fix, `fixed_grid`, CVMix output, ...),
  resolving conflicts with master's code and the FORD comments; code equal to
  `master` statement for statement, all cases bit-identical with `master`
- converted `cmue_icon.F90` (new on master); removed the stray files
- merged into `feature/python`, with the stage routines of `gotm.F90` documented
  in FORD style

FORD configuration: `project.md` at the repository root (`ford/gotm.md` removed),
output into `docs/_build/html/fortran`.

Remaining work on the comments themselves:

- The argument descriptions were generated and some are wrong (e.g. the pressure
  argument of `get_beta` in `density.F90` is described as "Shear production of
  TKE"); they need a review, routine by routine.
- LaTeX remains in many descriptions (`\begin{equation}`, `\begin{enumerate}`,
  `Eq. (label)` and `Sec. sec:...` references without targets); convert to
  MathJax/Markdown and real links.
- Fill in the `ford/pages` user and science pages.
