# GOTM: one trunk, and a Python front end (plan and status)

Started 2026-11-29, in the clone `~/source/repos/GOTM/gotm-py` (branch
`feature/python`), following the way MBW extended GETM via pyGETM: a Python time
loop over Fortran kernels, pluggable components, a scikit-build-core build, and a
bit-identical check at the end of every phase.

**Ground rules (decided):**

- **Two roads.** The Fortran road (the `gotm` executable and the library-only
  CMake targets) stays exactly as GOTM's users know it. The Python road does
  everything in Python except the core numerical algorithms (turbulence closures,
  solvers, advection/diffusion), which it calls in Fortran; those may be looked at
  later. Both roads give bit-identical results.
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
| 3 | Python road: configuration (`gotm.Config`), input files read by Python, output written by Python (`python_io=True`, `gotm-py run --python-io`) | done, all cases bit-identical; 1.5x the Fortran run time |
| 4 | Components for new functionality | waiting (user's decision) |
| 5a | Complete clean-up: simulations in sequence in one process; `gotm.ensemble` | done, verified on all cases |
| 5b | Several columns at the same time in one process (option B, derived types) | done on the Python road: all modules a column needs (meanflow, turbulence, density, diagnostics, observations, stokes_drift, airsea) have per-column state; `gotm.Columns` (each column its own configuration), bit-identical with single runs; `gotm.turbulence.Turbulence` (n columns, for host models such as MBW) and `Turbulence3D` (a 3D host's (level, y, x) arrays, bit-identical with the same columns; GOTM's output to a Python logger). Not yet per column: FABM, CVMix, STIM, seagrass, SPM; Fortran file input/output |
| 6 | Release: wheels, conda-forge | later |
| — | FORD doc comments in the Fortran code (convert protex headers) | done (from the `ford` branch, repaired) |
| last | Documentation cleanup (list below) | at the very end |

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

## Turbulence for 3D hosts (2026-12-01)

MBW replaces pygotm by this package: the `mbw-gotm` component package provides the
mixing (the `turbulence` role). YAML configuration only: GOTM converts namelists
(`gotm-py nml2yaml`, `gotm.nml2yaml`; written in mbw-gotm, moved here so that MBW
need not know about namelist files); a `.nml` path raises an error with that hint. With the converted North Sea
settings, mbw-gotm is bit-identical with MBW's old pygotm path (MBW session).

- **State.** Only `tke`, `eps`, `L`, `num`, `nuh` (+ `kb`, `epsb` for second-order
  closures) carry information between steps (`state_names`); all other turbulence
  arrays are recomputed every step and live in one shared work set. Constants that
  are not recomputed: `PSTK`, `av`, `aw` (zero without Stokes drift shear, which the
  host interface does not pass), `sq_var`/`sl_var` (recomputed only by
  quasi_eq_h15), the boundary values of `cmue1`/`cmue2`. `omega` is local to
  `omegaeq`. Checked for 32 closure configurations (test_turbulence.py): each column
  alone vs all columns with the work set overwritten by NaN before every column.
- `Turbulence` (ncols): the state arrays are contiguous (0:nlev, ncols), no copies.
- `Turbulence3D`: the state arrays are the host's (level, y, x) arrays, copied in
  blocks of 32 columns; GOTM keeps no state. 100x100x50, second order: 37 ms/step vs
  29 ms for `Turbulence`; GOTM's memory about 1 MB (was 207 MB with full per-column
  states).
- One model per process; a new one finishes the previous one.
- Fortran output to a logger (`gotm._output.FortranOutput`): file descriptors 1 and
  2 point to a temporary file during each call; a C exit handler writes it to the
  real standard error if Fortran stops the process.
- Build: in a conda environment, CMake uses `$CONDA_PREFIX/bin/nf-config`.
- If Stokes drift shear is ever passed to the host interface, `PSTK`, `av`, `aw`
  must be checked again (they are then computed per step).

## Known limitations

- **One simulation per process.** GOTM's state is in Fortran module variables, and
  the clean-up routines do not release everything (a second `initialize_gotm`
  stops in `init_meanflow` with "Error allocating (alpha)"). The Python side
  refuses a second simulation with a clear error.
- **`stop` in Fortran ends the Python process**, e.g. for an invalid configuration.
  Replacing `stop` by error returns in the initialisation path would let Python
  raise exceptions instead.
- Fields registered with 2D/3D data are not exposed yet (GOTM registers 0D and 1D).

## Known problem on master (found 2026-11-29)

reynolds and nns_seasonal blow up (temperature, salinity and velocities NaN)
since 771b3b5a ("fixed bug in vertical advection"): the commit removed a line
that always switched vertical advection off, and these are the two cases that
prescribe a vertical velocity from file. Found by bisection from a2f3be2d (both
fine). Not fixed here; `tools/regression.py compare` now warns when a reference
run blew up.

## Phase 5b, completed (2026-11-30)

Design as carried out (it replaces the plan below where they differ):

- **Each module's state** (`type_<module>_state`) holds what differs between columns:
  the arrays, the input objects (allocated, so their addresses never change) and the
  scalars that change during a run or depend on the column (e.g. `cori`, `depth0`,
  the air-sea fluxes, the position). Module-level names point into the *current*
  state; `current_<module>_state` points to it, and the initialisation sets up
  the current state (by default the module's `default_<module>_state`, so a single
  simulation works as before).
- **Columns** (`type_column` in `gotm.F90`): `column_begin` makes a new, empty column
  current; `initialize_gotm` sets it up with the column's own configuration; then
  `column_capture` completes it and resets the shared parts (settings, field manager,
  output manager, input lists, solver work arrays) for the next column.
  `column_select` makes a column current for the stage routines. So no separate
  per-column initialisation was needed: `initialize_gotm` is unchanged.
- **Inputs and output: Python road only.** Python already reads every input file and
  writes into the Fortran input objects; per column it keeps its own readers
  (`InputManager`) and its own field views, taken before the capture. The Fortran
  input manager's file lists and the field manager stay single (they are reset
  between column initialisations), so no per-column input manager was needed.
- **Shared configuration**: what is not in a state (methods, parameters, time, the
  number of layers) must be the same in all columns; `gotm.Columns` checks this on
  the configurations (location and input settings may differ).
- The input lists no longer free a profile input's data when they are finalized (the
  input object owns it; `register_profile_input` reallocates it).
- **Checks**: three `ows_papa` variants (latitude, longitude, depth, wind scaling)
  run as columns are bit-identical with their single runs (all 111 output
  variables); a single simulation after a run with columns gives the same result
  as in a fresh process; the regression cases stay bit-identical.
- **Parallel**: one process steps many columns; parallel runs over processes (MPI,
  mpi4py) are the next layer (gotm-ensemble). The current-state pointers allow one
  column at a time per process (no threads).

## Phase 5b, remaining part: design (2026-11-29)

Pattern used so far (turbulence, meanflow, density, diagnostics): the variables
that change during a run live in `type_<module>_state`; module-level names are
pointers into the current state (arrays: contiguous pointers; scalars: pointers
initialised to `default_<module>_state`), so all existing code and the library
API are unchanged; `set_/clone_/free_<module>_state` per module. Single runs are
bit-identical and as fast as before.

What remains is of a different kind, and needs these decisions:

1. **Inputs** (`observations`, `stokes_drift`, `airsea`): their state is mostly
   input objects (`type_scalar_input`/`type_profile_input`), and the input
   manager's file readers keep pointers to them. Per column, this means an input
   manager per column: the file lists of `input.F90` move into a
   `type_input_manager`, and the input objects into the module states. On the
   Python road the readers are already per simulation (Python objects); there the
   per-column part is only the Fortran objects they write into.
2. **Driver** (`gotm.F90`): one `type_column` that bundles the module states, and
   `select_column(col)` that sets them all; `initialize_gotm` split into the shared
   part (configuration, read once) and the per-column part (allocation, initial
   state), so that N columns can share one configuration or have their own.
3. **Output**: the field manager registers the default state's arrays. Per column,
   either one field manager per column, or (simpler) output only on the Python road,
   where the writer reads the current column's arrays after `select_column`.
4. **FABM** keeps its own state (its own design question); CVMix, seagrass and STIM
   follow the pattern above.
5. **Threads and GPU**: the current-state pointers allow one column at a time per
   process. Explicit passing of the state into the hot routines (`do_turbulence`
   and below first) is the next step for threads and GPUs.

Order: airsea after the shared air-sea package has landed (other session); then
the input manager (1), the driver (2), output (3).

## Phase 5b: several columns at once (B chosen)

Module state (2026-11-29): 538 module variables in 18 modules; `turbulence` 148
(used by 138 `use` statements), `observations` 84, `meanflow` 73, `airsea_driver`
45, `gotm_cvmix` 43. Options:

- **A. State swapping.** Generate, per module, routines that copy all module
  variables to and from a per-column buffer; before a column's step the driver
  loads that column's state. Mechanical (generated from the declarations), no
  change to the numerics, Fortran road untouched. Costs a copy of the state per
  column per step. Gives ensembles and many columns in one process soon.
- **B. Derived types, module by module.** Move each module's variables into a
  type and pass it (or a pointer to the current instance) explicitly. The real
  refactor: cleaner, no copying, needed for threads/GPU; weeks of work, touches
  most lines that use module variables. Start with `turbulence` (the part 3D hosts
  and the GPU work need).
- A first, B later for the hot modules, is possible.

## Phases 3 and following, reframed as extensions (first draft, superseded)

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

## Final step: documentation cleanup (at the very end)

**Mechanical part done 2026-11-29** (items 2, 4-7 below; six agents, one branch
per directory, merged; code verified unchanged and all cases bit-identical).
Their findings for the review are in `docs/DOC_REVIEW_NOTES.md`. Note for future
edits: a comment line ending in a backslash is joined with the next line by cpp
(FORD and the compiler); end display rows with `\\[0pt]`.

Decided 2026-11-29: all documentation is cleaned in one pass at the end of the
project. Numbers are from 2026-11-29 (`src/` and `python/`, 284 routines).

**Fortran comments (FORD)**
1. Review the generated argument and variable descriptions (about 680 lines);
   some are wrong (e.g. pressure `p` in `density.F90:get_beta` is "Shear
   production of TKE"); 22 are only placeholders (`` `lat`; `lon` ``).
2. Fix copied routine titles: 11 routines are titled "Initialise the FABM driver",
   3 "Initialize input", 3 "Initialise the turbulence module".
3. Document the 79 routines without a FORD comment, and the 36 descriptions that
   say only "TODO".
4. LaTeX to MathJax/Markdown: about 520 `\begin{...}`/`\end{...}` lines and about
   250 other LaTeX commands (`\cal`, `\dfrac`, `\emph`, `\item`, ...).
5. Cross-references without targets: about 210 `Eq. (label)` and 80
   `Sec. sec:...`; turn into links or plain text.
6. Citations: about 140 `[@key]` keys; FORD does not resolve them. Choose a
   solution (a bibliography page generated from `doc/gotm.bib`, or plain
   author-year text).
7. Remove the remaining protex leftovers (`src/util/time.F90`) and the about 160
   `!-----` separator lines; tidy the "Authors" sections.

**FORD project**
8. `project.md`: review keys (year, license "gpl" vs GPL-2.0-or-later,
   `docmark_alt`), and write the `ford/pages` user, science and compilation pages
   (now placeholders, 11 lines in total).

**Python and Sphinx**
9. Docstrings for all public Python API; a user guide (installation, running,
   components, examples/notebooks); link Sphinx and FORD both ways.

**Repository documents**
10. README (badges, build instructions, Python front end), CHANGELOG (merge
    `BUGS` and `HISTORY`), CONTRIBUTING.
11. Retire or freeze the protex LaTeX manual (`doc/`, 16 `.tex` files) and its
    generated files; decide what moves to Sphinx (introductions, cases).
12. Publish: Read the Docs or GitHub Pages from CI, versioned per release.
