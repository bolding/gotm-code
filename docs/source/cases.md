# Cases

GOTM comes with a set of cases (test cases), from idealized flows that test the
turbulence models against theory to realistic simulations of lakes, shelf seas
and the open ocean. They are in a separate repository,
<https://github.com/gotm-model/cases> (how to get them: {ref}`get-cases`): each case is a directory with a
`gotm.yaml` file and its input data. Copy a case directory and run it on either
road:

```sh
gotm                       # the Fortran executable
gotm-py run                # the Python package (same results)
gotm-py run --python-io    # Python reads the input and writes the output
```

The tables below give a summary of each case; the cases with a link have a page of their own with the
full description and figures (from the former case pages of gotm.net). The cases are also run by the continuous
integration of this repository, which requires bit-identical results between
code changes and between the two roads.


## Idealized cases

Idealized test cases demonstrating various GOTM features.

```{list-table}
:header-rows: 1
:widths: 22 78
:class: gotm-cases

* - Case
  - Description
* - {doc}`couette <cases/couette>`
  - **Couette flow.** The most basic scenario: a 10 m deep, unstratified, non-rotating layer of fluid above a flat bottom, driven by a constant surface stress. A turbulent near-surface layer entrains into the deeper water until the flow is stationary, with shear layers at the surface and the bottom that converge to the law-of-the-wall solutions.
* - {doc}`channel <cases/channel>`
  - **Channel flow.** As Couette, but driven by a constant barotropic pressure gradient (a tilted free surface) without surface stress: a turbulent open channel flow, with a single shear layer at the bottom.
* - {doc}`entrainment <cases/entrainment>`
  - **Entrainment.** As Couette, but stably stratified: stress-driven entrainment into a stratified fluid, a benchmark against laboratory experiments. Configurations for the k-epsilon, k-omega, generic length scale and CVMix KPP models are included.
* - {doc}`wave_breaking <cases/wave_breaking>`
  - **Surface-wave breaking.** As Couette, with turbulence injected by breaking surface waves (Craig and Banner, 1994): a near-surface transport layer develops in which the turbulence quantities follow power laws.
* - {doc}`estuary <cases/estuary>`
  - **Estuary flow.** Estuarine exchange flow in a water column model: prescribed tidal and residual flow, a prescribed horizontal salinity gradient (internal pressure gradient and advection), and a standing M2 and S2 tidal wave.
* - {doc}`plume <cases/plume>`
  - **Surface- or bottom-attached plume.** Plumes driven by a sloping surface (a subglacial plume under an ice shelf) or a sloping bottom (a dense bottom current).
* - [`rouse`](https://github.com/gotm-model/cases/tree/master/rouse)
  - The channel flow with a suspended matter equation (Rouse profile).
* - [`seagrass`](https://github.com/gotm-model/cases/tree/master/seagrass)
  - The effect of a seagrass canopy under surface waves.
```


## Lake cases

GOTM configured for lakes: with a hypsograph that specifies the depth-area
relation.

```{list-table}
:header-rows: 1
:widths: 22 78
:class: gotm-cases

* - Case
  - Description
* - {doc}`ravn <cases/ravn>`
  - **Ravn.** Lake Ravn, a 33 m deep Danish lake that stratifies for about five months a year, with hypolimnetic oxygen depletion and phosphate release from the sediments (from GOTM's lake development).
* - [`lago_maggiore`](https://github.com/gotm-model/cases/tree/master/lago_maggiore)
  - Measurements from three winter days in 1995 at Ispra, Lago Maggiore, with an uprising profiler at 42 m water depth.
```


## Ocean cases

Realistic test cases demonstrating various GOTM features.

```{list-table}
:header-rows: 1
:widths: 22 78
:class: gotm-cases

* - Case
  - Description
* - {doc}`flex <cases/flex>`
  - **FLEX.** The Fladenground Experiment 1976 (FLEX'76) in the northern North Sea: a surface mixed layer that develops in spring and is repeatedly deepened by storms. A classic calibration data set for mixing parameterisations.
* - {doc}`gotland <cases/gotland>`
  - **Gotland Deep.** The central Gotland Sea (Baltic Sea, 250 m deep), 1980--1990, with meteorological forcing from reanalysis and salinity nudged to observations.
* - {doc}`liverpool_bay <cases/liverpool_bay>`
  - **Liverpool Bay.** A region of freshwater influence in July 1999, with dissipation rate profiles from a free-falling shear probe and an ADCP for the velocities.
* - {doc}`nns_seasonal <cases/nns_seasonal>`
  - **Northern North Sea, seasonal.** 20 days of autumn cooling in October 1998 (PROVESS project), compared with measured dissipation rates.
* - {doc}`nns_annual <cases/nns_annual>`
  - **Northern North Sea, annual.** The year 1998 at the PROVESS site, with tidal surface slopes and meteorological forcing from the UK Met Office model.
* - {doc}`ows_papa <cases/ows_papa>`
  - **OWS Papa.** Ocean Weather Station Papa in the North-East Pacific, where horizontal advection is small: an annual cycle of the upper-ocean temperature, a classic test for turbulence closures, in twelve model configurations.
* - {doc}`langmuir <cases/langmuir>`
  - **OWS Papa with Langmuir turbulence.** The Stokes drift module driving Langmuir turbulence models: a modified Mellor-Yamada model (Kantha and Clayson, 2004) and KPP through CVMix (Li and Fox-Kemper, 2017).
* - [`asics_med`](https://github.com/gotm-model/cases/tree/master/asics_med)
  - The Mediterranean (ASICS).
* - [`medsea_east`](https://github.com/gotm-model/cases/tree/master/medsea_east)
  - The eastern basin of the Mediterranean.
* - [`medsea_west`](https://github.com/gotm-model/cases/tree/master/medsea_west)
  - The western basin of the Mediterranean.
* - [`blacksea`](https://github.com/gotm-model/cases/tree/master/blacksea)
  - The Black Sea.
* - [`reynolds`](https://github.com/gotm-model/cases/tree/master/reynolds)
  - The Bornholm Basin (REYNOLDS campaign, 2001).
* - [`resolute`](https://github.com/gotm-model/cases/tree/master/resolute)
  - Resolute Bay with sea ice (needs GOTM built with `GOTM_USE_STIM=ON`).
```
