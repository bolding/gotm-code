# FABM as a component of GOTM (plan, 2026-11-30)

Goal: GOTM stops carrying FABM in its source. FABM becomes a component that plugs
into GOTM's hooks, the way **mbw-fabm** plugs into MBW: GOTM's core knows nothing
about FABM.

**Target: FABM 3** (decided 2026-11-30). The existing coupling uses FABM's pre-1.0
host API through `fabm_v0_compatibility`, which FABM 4 removes; see
[FABM_REVIEW.md](FABM_REVIEW.md) for the review, the bugs found and what a rewrite
for FABM 3 involves. The first step is therefore: move the pin to FABM 3 and rewrite
the coupling on FABM's current host API, fixing the bugs, before it moves into
gotm-fabm.

## Where we are

**GOTM today (hard-coded).** `src/fabm/gotm_fabm.F90` (1509 lines) and
`gotm_fabm_input.F90` (198) are compiled into GOTM when `GOTM_USE_FABM` is on (the
default), with FABM built in-tree for the `gotm` host (1D, depth index 1, bottom to
surface). `gotm.F90` calls it in 37 places: configuration (`fabm:` section of
gotm.yaml), model creation, linking of GOTM fields to FABM standard variables,
initial state, `do_gotm_fabm` in the biogeochemistry stage, output registration,
clean-up. `do_gotm_fabm` does, per time step:

1. derived inputs, time (calendar date for FABM);
2. freshwater dilution/concentration (precipitation, evaporation, salinity
   relaxation as a virtual freshwater flux);
3. vertical transport of every state variable: sinking/rising (FABM's vertical
   velocity) and the water's vertical velocity with `adv_center`, diffusion with
   `diff_center` (GOTM's `nuh`), relaxation to observed profiles (FABM inputs);
4. repair of the state (optional);
5. source terms with an ODE scheme (Forward Euler, RK2, RK4, Patankar, modified and
   extended modified Patankar), `split_factor` substeps, light (PAR) from FABM's
   attenuation;
6. feedbacks to the physics: bioshade (light absorption), albedo, surface drag;
7. conserved quantities, diagnostics for output.

**mbw-fabm (the model to follow).** A separate package (`mbw-model/mbw-fabm`), about
500 lines of Python over **pyfabm**. It builds FABM's shared library with MBW's
host definitions and installs it in the package; pyfabm loads it. The component
uses MBW's hooks: `configure` (state variables become MBW tracers; diagnostics;
totals), `start` (link MBW fields to FABM by standard name; start FABM),
`before_transport` (integrate sources), `light_attenuation`, `update_sources`,
`totals`. MBW itself transports the tracers. Found by name through the entry point
`fabm` in the group `mbw.components`. Verified bit-identical with FABM inside
MBW's core.

**gotm-py today.** The Python road runs GOTM's stages from Python with hooks between
them; `gotm.Columns` runs several columns per process; input sources supply inputs
from memory. With FABM compiled in, multi-column runs refuse FABM.

## Use mbw-fabm directly, or the same way?

**The same way, as a separate `gotm-fabm` package; not mbw-fabm itself.**
mbw-fabm is built on MBW's core: its arrays (`mbw.core.Array`), grid, tracer
collection, MBW's Fortran kernels and run types, and a FABM library built for MBW's
3D host. Using it in GOTM would make GOTM depend on MBW, and MBW's tracer transport
is not GOTM's. What carries over is the design: a pyfabm-based component in its own
package, FABM's library built with the host's definitions and shipped in the
package, linking by standard name, an entry point for loading by name, and the
bit-for-bit check against the built-in coupling.

Later, the host-independent parts (year-day and maximum-time-step dependencies,
selecting saved diagnostics, state repair, the source/vertical-movement calls,
conserved quantities) could move into a small shared helper used by both packages.
Not needed to start.

## Design

```
gotm (core, no FABM)                       gotm-fabm (package)
  stages: prepare, surface, meanflow,        GOTMFABM(Component)
          biogeochemistry, turbulence, …       pyfabm.Model (library with GOTM's host)
  hooks after each stage                       transport: GOTM's kernels (C API)
  C API: fields, kernels                       ODE schemes, light, feedbacks
                                               fields registered with the simulation
```

- **Package.** `gotm-fabm` (proposed: `gotm-model/gotm-fabm`), scikit-build-core:
  builds FABM's shared library with GOTM's host definitions (1D: `_FABM_DIMENSION_COUNT_=1`,
  `_FABM_DEPTH_DIMENSION_INDEX_=1`, `_FABM_VERTICAL_BOTTOM_TO_SURFACE_`,
  `_FABM_CONTIGUOUS_`) into the package; FABM from a pinned submodule, options via
  `setup.cfg` as in mbw-fabm. Dependencies: `gotm`, `pyfabm`.
- **Loading.** Entry point `fabm` in a group `gotm.components`. When gotm.yaml has
  `fabm: use: true` and GOTM is built without FABM, the Python road loads the
  component and passes it the `fabm:` section, so existing setups keep working.
  The keys stay the same (`yaml_file`, `freshwater_impact`, `feedbacks`,
  `repair_state`, `numerics`, `input`, …).
- **Hooks.** The biogeochemistry stage becomes a hook: `start` creates the model,
  links GOTM fields by standard name (temperature, salinity, density, pressure, cell
  thickness, depths, bottom roughness, wind, shortwave, air pressure and humidity,
  latitude/longitude, day of year) and sets the initial state; `after_meanflow`
  (where `step_biogeochemistry` is now) does steps 1–7 above; `finish` cleans up.
- **Transport and ODE schemes from GOTM.** For identical numbers the component uses
  GOTM's own Fortran routines: `adv_center`, `diff_center` (with relaxation) and the
  ODE solvers, exposed through the C API as array kernels. Light, freshwater
  dilution and feedback formulae are ported to Python (or exposed the same way if
  bit-identity requires it).
- **Fields.** FABM's state variables, diagnostics and conserved totals are registered
  with the simulation (a new `sim.add_field`), so Python output, components and
  `sim[name]` see them as they see GOTM's own fields.
- **Feedbacks.** Bioshade writes GOTM's `bioshade` profile (meanflow state), albedo
  and drag write `bio_albedo` and `bio_drag_scale` (air-sea state): writable views
  through the C API.
- **Inputs.** FABM forcing and observed profiles (`fabm: input:`) go through GOTM's
  `InputManager`, like every other Python-road input.
- **Several columns.** A second library built with two dimensions (column, depth)
  lets one `pyfabm.Model` hold all columns of a process. `gotm.Columns` gets a
  stage-major loop (each stage for all columns, then the next), so FABM's sources
  are computed for all columns in one call. Each column's result is unchanged,
  because columns are independent within a step.

## Steps

| # | Step | Check |
|---|---|---|
| 0 | gotm-py prerequisites: the biogeochemistry stage as a hook point; `sim.add_field`; C API kernels `adv_center`, `diff_center`, the ODE solvers; writable `bioshade`, `bio_albedo`, `bio_drag_scale`; the `fabm:` section passed to Python when FABM is not compiled in; components loaded by entry point | gotm-py tests; regression unchanged |
| 1 | `gotm-fabm` package: FABM library with GOTM's host definitions, pyfabm, entry point | `import gotm_fabm`; pyfabm loads the library |
| 2 | Single-column component: state, linking, transport, Forward Euler and RK schemes, freshwater impact, FABM inputs, output | the 5 FABM cases (blacksea, medsea_east, medsea_west, nns_annual, rouse) against the built-in coupling: bit-identical (fallback: documented tolerance) |
| 3 | Feedbacks (shade, albedo, drag), repair, `split_factor`, conserved quantities, restart | cases with feedbacks switched on, against the built-in coupling |
| 4 | Patankar schemes: need FABM's production/destruction form, which pyfabm does not expose (extend pyfabm, or a small Fortran shim in gotm-fabm) | a case with each scheme |
| 5 | Several columns: 2D library, stage-major `Columns`, one model per process | columns bit-identical with single runs |
| 6 | The switch: Python builds of GOTM without FABM (`GOTM_USE_FABM` off in `pyproject.toml`); docs; gotm-ensemble with FABM | regression of the FABM cases via gotm-fabm |
| 7 | The Fortran road: deprecate, then remove `src/fabm` and the in-tree FABM build (decision below) | — |

None of the five FABM test cases uses feedbacks or a Patankar scheme (all use
Forward Euler, freshwater impact and FABM inputs), so steps 2 and 6 can go ahead
before 3 and 4.

## The Fortran road later: one FABM component for both roads

The `gotm` executable can use the same component without FABM coming back into
GOTM's source. Three ways, from least to most change:

1. **A plug-in interface in GOTM's core, implemented by gotm-fabm in Fortran.**
   GOTM defines a small, FABM-free "biogeochemistry provider" interface: an abstract
   type (or a set of `bind(c)` procedure pointers) with `configure`, `initialize`,
   `step` (the biogeochemistry stage), `finalize` and field registration with the
   field manager. Today's `gotm_fabm.F90` and `gotm_fabm_input.F90` move into the
   gotm-fabm repository as the Fortran implementation of that interface. The
   executable gets it either at build time (CMake finds an installed gotm-fabm, like
   `FABM_PREFIX` today) or at run time (a shared library opened when gotm.yaml says
   `fabm: use: true`). The Python component can call the same Fortran
   implementation through gotm-fabm's own C API, so both roads share one code path
   and agree bit for bit by construction.
2. **The executable embeds Python.** `gotm` starts a Python interpreter when a
   Python component is configured and runs the Python gotm-fabm component through
   the hooks. One implementation (Python over pyfabm) for both roads, but the
   executable then needs Python and pyfabm at run time, which works against the
   Fortran road's purpose (no Python needed).
3. **Keep two implementations.** The built-in coupling stays on the Fortran road,
   and gotm-fabm is Python only. Simplest now, but two codes to maintain and keep in
   agreement.

**Proposed: (1).** It removes FABM from GOTM's source for both roads, keeps the
executable free of Python, and turns the bit-for-bit check into a property rather
than a test target. It also changes step 2 above: instead of re-implementing
`do_gotm_fabm` in Python, gotm-fabm wraps the moved Fortran code for Python.
pyfabm is then needed only for what the Fortran implementation does not cover.
mbw-fabm's Python design still applies to the component's Python face: hooks,
fields, entry point.

The same plug-in interface would also serve other column processes that are now
compiled in (CVMix, STIM, seagrass, SPM), one at a time.

## Decisions needed

1. **The Fortran road.** The two-roads decision keeps the `gotm` executable
   unchanged for its users, and they use FABM through it. Options: (a) keep the
   built-in coupling on the Fortran road for now, Python road via gotm-fabm only;
   (b) deprecate it with GOTM 8 and remove it in GOTM 9, so the executable has no
   FABM; (c) give the executable a FABM host built from the same component (e.g.
   the executable embeds Python). Proposed: (a) now, (b) once gotm-fabm is verified
   and documented.
2. **Where gotm-fabm lives.** Proposed: its own repository, `gotm-model/gotm-fabm`
   (as mbw-fabm in mbw-model).
3. **Shared code with mbw-fabm.** Proposed: duplicate the small host-independent
   part first; extract a shared helper only if both packages keep needing it.
4. **Patankar schemes on day one?** Proposed: no; after the switch (step 4).
5. **Bit-identity as the bar for step 2.** Proposed: yes, by using GOTM's own
   transport and ODE kernels; any remaining difference explained and bounded.
6. **One component for both roads** (the section above): Fortran plug-in interface
   with the coupling moved into gotm-fabm (1), embedded Python (2), or two
   implementations (3). Proposed: (1); it also decides how step 2 is done.
