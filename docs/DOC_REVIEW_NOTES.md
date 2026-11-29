# Documentation review notes

Findings from the mechanical FORD cleanup (2026-11-29, six agents, one per
directory). These need a review by someone who knows the physics and are part
of the final documentation step (see PYTHON_PLAN.md). Line numbers are as of
the cleanup and may drift.

## airsea, stokes_drift (docs/airsea)
- stokes_drift_exp.F90 ~18-22, stokes_drift_theory.F90 ~18-22, stokes_drift.F90 ~174-178 (do_stokes_drift) and 241 (langmuir_number zi): z/zi described as "Height of layer centres/interfaces above bottom (m)"; they are depth coordinates (zi(0) = -depth, surface near 0).
- kondo.F90, fairall.F90, airsea_fluxes.F90: sst/airt "(°C)"; fairall assumes Kelvin above 100 (minor).
- init_airsea_yaml: parameter table describes the old namelist keys (calc_fluxes, meteo_file, heat_method, swr_method, ...), not the yaml keys; format converted, content not.
- post_init_airsea: title/description/table were copied from init_airsea_yaml; agent replaced them with a short accurate description (check).
- Typos in titles: "momemtum" (kondo), "albeo" (albedo_water), "asccording" (albedo_payne, albedo_cogley); fairall psi has no title.

## meanflow (docs/meanflow)
- meanflow.F90:41 h0b described as "the 'meanflow' configuration" (leftover section header); it is the bottom roughness (m).
- meanflow.F90:70 depth0 described as "other stuff".
- meanflow.F90:79-80 init_meanflow_yaml body text copied from post_init_meanflow (title fixed only).
- uequation.F90:39 refers to intpressure.F90 (file is internal_pressure.F90).
- salinity.F90:39 refers to the airsea.nml namelist (now gotm.yaml).
- [[seagrass]] link not resolvable by FORD (seagrass module not found by FORD).

## gotm, input, observations, config, fabm, cvmix, extras, python/gotm_capi (docs/other)
- gotm_fabm.F90:613 `used` described as "Stokes drift component (used)"; it is a logical (field used by the field manager).
- input.F90:754 `obs(:)` in read_obs described as "Observed profile"; read_obs reads scalar time series.
- z arguments (input.F90:385,475,797; observations.F90:324/521; const_NN*.F90:20; analytical_profile.F90:20) "Height of layer centres above bottom (m)"; z is measured from the surface (negative downwards).
- gotm_fabm.F90 init_gotm_fabm description copied from configure_gotm_fabm (title fixed only).
- gotm.F90 finalize_gotm says it wraps close_output(); it calls output_manager_clean().
- main.F90 header names init_gotm(), time_loop(), clean_up(); now initialize_gotm, integrate_gotm, finalize_gotm.
- Fixed by the agent while replacing placeholders (check): input.F90 `ss` ("Shear frequency squared" -> seconds), gotm_fabm.F90 `pp,dd` ("Day of month" -> production/destruction matrices), settings.F90 `method_file` ("File object" -> integer method id).
- sediment.F90:51-60: module "Authors" list contains converted data-member comments (conversion artefact).

## turbulence.F90 (docs/turbulence-main)
- turbulence.F90:3015,3145,3203,3259,3315,3442: `zi` in k_bc, q2over2_bc, epsilon_bc, omega_bc, psi_bc, q2l_bc described as "Height of layer interfaces above bottom (m)"; it is a scalar distance from the wall/surface.
- post_init_turbulence description copied from init_turbulence ("reads a number of namelists").
- do_turbulence description starts mid-sentence ("turbulence scheme. It determines ...").
- Citations not in the .bib (plain text now): Tavoularis and Corrsin (1981a, 1981b); Harcourt (2015).
- `Eq. (Db)` undefined anywhere (replaced by a general description).

## util (docs/util)
- density.F90:133,193,223,248: pressure `p` (do_density, get_rho, get_alpha, get_beta) described as "Shear production of TKE (m^2/s^3)".
- lagrange.F90:40 `w` "Wind speed magnitude (m/s)"; it is a vertical (settling) velocity.
- lagrange.F90:46 `zi` "Height of layer interfaces above bottom (m)"; it is the integer layer index of each particle.
- time.F90:348 `s` in in_time_interval "Absolute salinity (g/kg)"; it is seconds of the day.
- ode_solvers.F90:85,423,511,589,714,817,905 and ode_solvers_template.F90:115: `dd` "Day of month (1-31)"; it is the destruction-terms matrix.
- sunrise_sunset description was copied from time_diff; agent replaced it with a short accurate one (check).
- in_time_interval Authors placeholder "22Nov Author name Initial code"; ode_solver text says 10 solvers but lists 11; do_density has two !! lines per argument.
- FORD/cpp: a comment line ending in `\\` is joined with the next line by cpp; fixed with `\\[0pt]` (util) or by moving `\\` to the next row (airsea, seagrass).

## turbulence/* except turbulence.F90 (docs/turbulence-rest)
- NN(0:nlev),SS(0:nlev) described as "square of shear and buoyancy frequency" (order reversed): tkeeq.F90:78, tkealgebraic.F90:43, genericeq.F90:126, dissipationeq.F90:80, omegaeq.F90:76, q2over2eq.F90:60, lengthscaleeq.F90:87, kbeq.F90:56.
- algebraiclength.F90:111 z0b,z0s "surface and bottom roughness" (order reversed).
- algebraiclength.F90:117, potentialml.F90:55: NN "buoyancy frequency (1/s^2)"; it is the squared buoyancy frequency.
- omegaeq: original text referred to the epsilon equation where the omega equation was meant (now "the first equation above").
- Citations without .bib entry: Brüggemann et al. (2024) (cmue_icon), Harcourt (2015) (cmue_d_h15).
- [[seagrass]] cannot be linked: the module is inside #ifdef _SEAGRASS_ and FORD does not see it.
- Typos: "where where" (cmue_ma, cmue_sg), "dissipaton", "GTOM"; cmue_d_h15 Authors list contains a split prose paragraph.
