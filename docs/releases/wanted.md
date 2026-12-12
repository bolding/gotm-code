<!-- Wanted: things someone would like to have in GOTM, not promises. An item is a line
     "- title" (Markdown links allowed): a row at the top of "What's done, planned and
     wanted". The lines after it, indented by two spaces, are its description (Markdown)
     on the page whatsnew/wanted.md: what it is, why it is wanted, what it would take.
     An item that gets a version moves into that version's status table. -->
- PML's more advanced light model

  **What it is.** [fabm-spectral](https://github.com/pmlmodelling/fabm-spectral), written
  by Jorn Bruggeman at Plymouth Marine Laboratory (PML): a FABM implementation of the
  Ocean-Atmosphere Spectral Irradiance Model (OASIM). It computes spectrally resolved
  direct and diffuse irradiance, first through the atmosphere and then through the water
  column, for any wavelengths between 200 and 4000 nm: total shortwave, ultraviolet and
  photosynthetically active radiation (PAR) from one model. It is driven by bulk
  meteorology (cloud cover, air pressure, wind, humidity, ozone, water vapour, cloud
  liquid water, visibility, aerosol type), and the biogeochemistry (e.g. ERSEM) changes
  the absorption and scattering in the water through its chlorophyll and carbon. It also
  gives the shortwave energy absorbed in each layer, which can heat the water.

  The present version (2019 to 2021) is based on Gregg & Casey (2009), Gregg & Rousseaux
  (2016) and Gregg & Rousseaux (2017); upwelling irradiance is not resolved. Use in a
  model: Skákala et al. (2020), *Improved representation of underwater light field and its
  impact on ecosystem dynamics: a study in the North Sea*, JGR Oceans,
  [doi:10.1029/2020JC016122](https://doi.org/10.1029/2020JC016122).

  **Why it is wanted.** GOTM's own light is two exponentials (Paulson & Simpson, 1977):
  a fraction `A` of the surface shortwave decays over the length `g1`, the rest over
  `g2`, with the biogeochemistry's shading only on the second band. That is enough for
  heating in clear, well-known water types, but not for questions about the light itself:
  the colour of the water, coloured dissolved organic matter, ultraviolet, or the
  feedback of a bloom on the heating of the surface layer.

  **What it would take.**

  1. Build it with GOTM's FABM: it is a FABM institute outside the FABM repository
     (`-DFABM_INSTITUTES="ersem;spectral" -DFABM_SPECTRAL_BASE=<folder>`); not yet tried
     with GOTM 7.
  2. Give it its forcing: GOTM already passes latitude, longitude, wind speed, cloud
     cover, the day of the year and the layer thicknesses to FABM, and air pressure when
     it computes the surface fluxes itself. Relative humidity, ozone, water vapour, cloud
     liquid water, visibility and aerosol type are not passed: they need constants in
     `fabm.yaml` or input files (GOTM can read FABM inputs from files).
  3. Let it replace GOTM's light: GOTM computes PAR and shortwave in the water itself and
     gives them to FABM; with the spectral model these must come from it instead, and the
     water must be heated by its absorbed shortwave (`swr_abs`) instead of the two
     exponentials, as a choice in `gotm.yaml`. Then the light is computed once, so
     heating and PAR agree.
  4. A test case and a tutorial (the repository has FABM configurations with ERSEM in
     `testcases/`), with a comparison against the present light.
  5. The licence: the repository states none. It must be agreed with PML before it can
     be a GOTM component.
