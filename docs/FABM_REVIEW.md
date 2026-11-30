# Review of GOTM's FABM coupling (2026-11-30)

`src/fabm/gotm_fabm.F90` (1509 lines) and `src/fabm/gotm_fabm_input.F90` (198
lines), read in full and tested against the FABM GOTM pins and the newest FABM.
Target: **FABM 3**.

## Versions

| | FABM |
|---|---|
| pinned in GOTM (`extern/fabm`) | v2.1.5 + 2 commits (980a0eaa, 2025-05-23) |
| newest (fabm-model/fabm master) | v3.0.1 + 15 commits (2926fb6, 2026-11-16), 101 commits later |

## Does it work with FABM 3? Yes, for now, through a module that is going away

**Tested.** GOTM builds against the newest FABM without changes. The five FABM
cases (blacksea, medsea_east, medsea_west, nns_annual, rouse) give results identical
to the pinned FABM in every common output variable (112–145 per case), also with
all three feedbacks (shade, albedo, drag) switched on (nns_annual, rouse; shading
active, `bioshade` mean 0.35 in nns_annual).

**Differences.** With FABM 3, two or three outputs disappear: `surface_albedo`,
`surface_drag_coefficient_in_air` and, in rouse,
`attenuation_coefficient_of_photosynthetic_radiative_flux`. These are FABM's
aggregate variables. The feedbacks still work, because GOTM gets them through the
compatibility routines, but they are no longer offered as diagnostics.

**The real problem.** The coupling is written against FABM's **pre-1.0 host API
(v0)**. With FABM ≥ 1 it compiles only because it `use`s `fabm_v0_compatibility`,
which maps the old names onto the new API. FABM's own release notes:

- FABM 1.0 (April 2020): the compatibility module is "not a long-term solution...
  will ultimately be removed. We therefore recommend you adopt the conventions
  outlined below as soon as possible."
- FABM 3.0 (December 2025): "The `fabm_v0_compatibility` module for use by hosts
  will be removed altogether" in FABM 4. Also deprecated for removal in v4:
  `get_light_extinction`, `get_drag`, `get_albedo` (replaced by aggregate
  variables), `get_light` (renamed `do_column`), `type_bulk_standard_variable`.

So GOTM breaks with FABM 4. Every FABM call goes through the old names.

## v0 calls that must change (FABM ≥ 1 host API)

| In gotm_fabm (v0, via compatibility) | FABM ≥ 1 |
|---|---|
| `class (type_model), pointer :: model`; `allocate(model)`; `fabm_create_model_from_yaml_file(model, ...)` | `class (type_fabm_model), pointer :: model`; `model => fabm_create_model(...)` |
| `fabm_set_domain(model, nlev, dt)` | `model%set_domain(nlev, dt)` |
| `fabm_check_ready` | `model%start()` |
| `fabm_initialize_state`, `_surface_state`, `_bottom_state` | `model%initialize_interior_state`, `initialize_surface_state`, `initialize_bottom_state` |
| `fabm_update_time(model, t, yyyy, mm, dd, secs)` | `model%prepare_inputs(t, yyyy, mm, dd, secs)` |
| `fabm_do`, `fabm_do_surface`, `fabm_do_bottom` | `model%get_interior_sources`, `get_surface_sources`, `get_bottom_sources` |
| `fabm_do(..., pp, dd)`, `fabm_do_bottom(..., pp, dd, offset)` (production/destruction form) | `model%get_interior_sources(..., pp, dd)`, `model%get_bottom_sources(..., pp, dd, offset)` |
| `fabm_get_vertical_movement` | `model%get_vertical_movement` |
| `fabm_check_state`, `_surface_state`, `_bottom_state` | `model%check_interior_state`, `check_surface_state`, `check_bottom_state` |
| `fabm_get_light_extinction`, `fabm_get_albedo`, `fabm_get_drag` | removed: read the aggregate standard variables (attenuation, surface albedo, surface drag coefficient) with `model%get_interior_data` / `get_horizontal_data` after `finalize_outputs` |
| `fabm_get_conserved_quantities`, `fabm_get_horizontal_conserved_quantities` | `model%get_interior_conserved_quantities`, `get_horizontal_conserved_quantities` |
| `fabm_get_interior_diagnostic_data(model, i)` | `model%get_interior_diagnostic_data(i)` |
| `type_bulk_variable_id`, `type_horizontal_variable_id`, `type_scalar_variable_id`, `type_external_variable`, `standard_variables` | `type_fabm_interior_variable_id`, `type_fabm_horizontal_variable_id`, `type_fabm_scalar_variable_id`, `type_fabm_variable`, `fabm_standard_variables` |
| `model%get_bulk_variable_id` | `model%get_interior_variable_id` |
| `fabm_get_variable_name`, `fabm_is_variable_used` (gotm_fabm_input) | `variable%name` via the id; `associated(id%variable)` |

FABM 3 additions the coupling does not use yet: `part_of_state` on diagnostics and
the new scalar diagnostics, which belong in restart files.

## Bugs found by reading the code

1. **Pressure starts from the previous step's value** (`calculate_derived_input`).
   `pres(nlev) = pres(nlev) + rho(nlev)*curh(nlev)/2` starts from the previous
   step's surface-layer pressure instead of zero. Because that value is then scaled
   again by g/10000, the error does not accumulate: it is a constant offset of about
   0.001 × the surface pressure (≈ 0.01 dbar). Negligible in practice: nns_annual
   with `pml/carbonate` (which uses pressure) gives the same pH and saturation
   states to three decimals with and without the fix. Fixed on `feature/python`
   (also present in GOTM 7).
2. **The Patankar schemes leave out surface processes**
   (`right_hand_side_ppdd`). It calls `fabm_do_bottom` and `fabm_do`, never
   `fabm_do_surface`, so with `ode_method` 4–11, air-sea gas exchange and other
   surface fluxes are dropped. It also skips the relaxation of bottom state
   variables to observations, which `right_hand_side_rhs` does.
3. **`debug/no_surface` works only with Forward Euler and Runge-Kutta**, because it
   is checked only in `right_hand_side_rhs` (with Patankar, surface processes are
   always off, see 2).
4. **Inputs for surface-attached state variables replace the state.**
   `register_horizontal_observation` recognises bottom state variables only; for a
   surface state variable it calls `model%link_horizontal_data(id, data)`, which
   points FABM at the input instead of at GOTM's state array, so the variable is no
   longer integrated. Surface state variables also get no relaxation.
5. **Surface-state initial values are written to the bottom row** of `cc`
   (`init_var_gotm_fabm`, `cc(1, ...)` where the link is `cc(nlev, ...)`). Without
   effect today, because FABM's `initialize_surface_state` sets the initial values
   itself, but wrong.
6. **Light: bioshade and PAR are computed differently.** `light()` integrates
   attenuation to the middle of each layer; the bioshade feedback integrates to
   its bottom. Also, GOTM links its own array (`k_par`, background plus
   biogeochemical attenuation) to the attenuation standard variable that FABM
   computes as an aggregate, and reads the aggregate back through the compatibility
   routine. That is why FABM 3 no longer outputs the variable. It works with both
   versions, but which value models see when they depend on the attenuation
   coefficient should be checked when the coupling is rewritten.

## Why it is complicated

- **Two FABM APIs at once.** `#if _FABM_API_VERSION_` branches for FABM 0 (namelist
  configuration, `set_bottom_index`, explicit light calls) that no FABM since 2020
  can use, next to the v0 compatibility calls for FABM ≥ 1.
- **Dead code and options.** `configuration_method` (fabm.nml, dropped by FABM 1);
  `salinity_relaxation_to_freshwater_flux` (disabled with `#if 0`, its arrays and
  code still there); internal diagnostics `cc_diag`, `cc_diag_hz` and
  `save_diagnostics()` used only without a field manager, which GOTM always has;
  `horizontal_expression_data`, unused; exports "for gotm_fabm_output" and "for
  getm_fabm", modules that no longer use them.
- **One array for everything.** Interior, bottom and surface state stacked in one
  `cc(0:nlev, n_interior + n_bottom + n_surface)`, so that GOTM's ODE schemes can
  treat them together; FABM's state is re-linked to slices of it before every
  source call.
- **Pointer aliasing into GOTM.** `set_env_gotm_fabm` takes 27 arguments and keeps
  pointers to GOTM's arrays. `h` is passed with an index offset, worked around
  later with `h(2:nlev+1)`; module-level pointers for time, light parameters,
  freshwater fluxes and feedback targets.
- **Observations in two places.** Interior relaxation runs inside the diffusion
  solver (`diff_center` with `relax_tau`), bottom relaxation in the source terms,
  surface relaxation nowhere; per-layer relaxation times computed in a separate
  module from one depth at initialisation.
- **Timers and counters** (`clock_adv`, `repair_*_count`) woven into the step.

## What a rewrite for FABM 3 looks like

Most of the size goes away with the new API and the dead code. What remains:

1. create the model, set the domain, link GOTM's fields by standard name, `start`;
2. initial state (FABM's, then inputs);
3. per step: freshwater dilution, vertical movement and diffusion (GOTM's
   `adv_center`, `diff_center`), `prepare_inputs`, light, sources with the ODE
   scheme, state checks, `finalize_outputs`;
4. feedbacks from the aggregate variables;
5. conserved quantities, diagnostics (including FABM 3's scalar diagnostics),
   `part_of_state` for restarts.

The production/destruction form needed by the Patankar schemes is available in
FABM's current host API (`get_interior_sources` and `get_bottom_sources` with `pp`,
`dd`; surface sources only as rates).

**Light needs a decision.** GOTM computes PAR and shortwave in the water itself
(`light()`), from the attenuation of the *current* state, before the source terms;
the compatibility module gives it that attenuation through an extra FABM job.
FABM's current API computes required aggregates (attenuation, albedo, drag) in
`finalize_outputs`, after the source terms, so a host gets them for the next step.
GOTM also links its own attenuation (background water plus biogeochemistry) to the
attenuation variable FABM computes. The choices: keep GOTM's behaviour with extra
jobs created on the model, as the compatibility module does (identical results,
but relying on FABM's job machinery rather than its documented host API); or
follow the documented API as MBW does (attenuation from the previous step via
`require_data`, results change slightly), possibly with FABM computing the light
field itself.

This rewrite is also the first step of the FABM plan (`FABM_PLAN.md`, option 1):
the rewritten coupling is what moves into gotm-fabm behind a FABM-free interface.

## Verification

- Build against FABM 3: compiles without changes (with the compatibility module).
- The five FABM cases, pinned FABM vs FABM 3: identical in all common variables;
  2–3 aggregate diagnostics missing with FABM 3.
- nns_annual and rouse with all feedbacks on, pinned vs FABM 3: identical.
- Not covered by any test case: pressure-dependent models (bug 1), Patankar
  schemes (bugs 2, 3), surface state inputs (bug 4), restarts with FABM.
