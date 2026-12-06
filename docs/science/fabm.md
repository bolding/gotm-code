(sec:fabm)=
# Biogeochemistry: the coupling with FABM

Biogeochemical and other ecosystem models are coupled to GOTM through FABM, the
[Framework for Aquatic Biogeochemical Models](https://fabm.net). GOTM provides the physical
environment (temperature, salinity, light, turbulent diffusivities, the vertical grid) and
transports FABM's state variables (advection by sinking and vertical velocity, turbulent
diffusion); FABM provides the source terms, the vertical movement and the surface and
bottom fluxes of its variables. The FABM models themselves are documented with FABM.

The coupling is configured in the `fabm` section of `gotm.yaml` and in `fabm.yaml`; the
inputs for FABM variables (e.g. nutrient profiles for relaxation, surface fluxes) are
described in [[gotm_fabm_input]].

The GOTM 6 manual described the biogeochemical models that were part of GOTM before FABM;
they are now models in FABM.
