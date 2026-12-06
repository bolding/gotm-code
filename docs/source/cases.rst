Test cases
==========

GOTM comes with a set of test cases, from idealized flows that test the
turbulence models against theory to realistic simulations of lakes, shelf seas
and the open ocean. They are in a separate repository,
https://github.com/gotm-model/cases: each case is a directory with a
``gotm.yaml`` file and its input data. Copy a case directory and run it on either
road::

   gotm                       # the Fortran executable
   gotm-py run                # the Python package (same results)
   gotm-py run --python-io    # Python reads the input and writes the output

The descriptions below are summaries; most cases have a page of their own with the
full description and figures (from the former case pages of gotm.net). The test cases are also run by the continuous
integration of this repository, which requires bit-identical results between
code changes and between the two roads.

Idealized cases
---------------

Idealized test cases demonstrating various GOTM features.

``couette`` -- :doc:`Couette flow <cases/couette>`
   The most basic scenario: a 10 m deep, unstratified, non-rotating layer of fluid
   above a flat bottom, driven by a constant surface stress. A turbulent
   near-surface layer entrains into the deeper water until the flow is stationary,
   with shear layers at the surface and the bottom that converge to the
   law-of-the-wall solutions.

``channel`` -- :doc:`Channel flow <cases/channel>`
   As Couette, but driven by a constant barotropic pressure gradient (a tilted free
   surface) without surface stress: a turbulent open channel flow, with a single
   shear layer at the bottom.

``entrainment`` -- :doc:`Entrainment <cases/entrainment>`
   As Couette, but stably stratified: stress-driven entrainment into a stratified
   fluid, a benchmark against laboratory experiments. Configurations for the
   k-epsilon, k-omega, generic length scale and CVMix KPP models are included.

``wave_breaking`` -- :doc:`Surface-wave breaking <cases/wave_breaking>`
   As Couette, with turbulence injected by breaking surface waves (Craig and
   Banner, 1994): a near-surface transport layer develops in which the turbulence
   quantities follow power laws.

``estuary`` -- :doc:`Estuary flow <cases/estuary>`
   Estuarine exchange flow in a water column model: prescribed tidal and residual
   flow, a prescribed horizontal salinity gradient (internal pressure gradient and
   advection), and a standing M2 and S2 tidal wave.

``plume`` -- :doc:`Surface- or bottom-attached plume <cases/plume>`
   Plumes driven by a sloping surface (a subglacial plume under an ice shelf) or a
   sloping bottom (a dense bottom current).

``rouse``, ``seagrass``
   The channel flow with a suspended matter equation (Rouse profile), and the
   effect of a seagrass canopy under surface waves.

Lake cases
----------

GOTM configured for lakes: with a hypsograph that specifies the depth-area
relation.

:doc:`Ravn <cases/ravn>`
   Lake Ravn, a 33 m deep Danish lake that stratifies for about five months a year,
   with hypolimnetic oxygen depletion and phosphate release from the sediments
   (from GOTM's lake development).

``lago_maggiore``
   Measurements from three winter days in 1995 at Ispra, Lago Maggiore, with an
   uprising profiler at 42 m water depth.

Ocean cases
-----------

Realistic test cases demonstrating various GOTM features.

``flex`` -- :doc:`FLEX <cases/flex>`
   The Fladenground Experiment 1976 (FLEX'76) in the northern North Sea: a surface
   mixed layer that develops in spring and is repeatedly deepened by storms. A
   classic calibration data set for mixing parameterisations.

``gotland`` -- :doc:`Gotland Deep <cases/gotland>`
   The central Gotland Sea (Baltic Sea, 250 m deep), 1980--1990, with
   meteorological forcing from reanalysis and salinity nudged to observations.

``liverpool_bay`` -- :doc:`Liverpool Bay <cases/liverpool_bay>`
   A region of freshwater influence in July 1999, with dissipation rate profiles
   from a free-falling shear probe and an ADCP for the velocities.

``nns_seasonal`` -- :doc:`Northern North Sea, seasonal <cases/nns_seasonal>`
   20 days of autumn cooling in October 1998 (PROVESS project), compared with
   measured dissipation rates.

``nns_annual`` -- :doc:`Northern North Sea, annual <cases/nns_annual>`
   The year 1998 at the PROVESS site, with tidal surface slopes and meteorological
   forcing from the UK Met Office model.

``ows_papa`` -- :doc:`OWS Papa <cases/ows_papa>`
   Ocean Weather Station Papa in the North-East Pacific, where horizontal advection
   is small: an annual cycle of the upper-ocean temperature, a classic test for
   turbulence closures, in twelve model configurations.

``langmuir`` -- :doc:`OWS Papa with Langmuir turbulence <cases/langmuir>`
   The Stokes drift module driving Langmuir turbulence models: a modified
   Mellor-Yamada model (Kantha and Clayson, 2004) and KPP through CVMix (Li and
   Fox-Kemper, 2017).

``asics_med``, ``medsea_east``, ``medsea_west``, ``blacksea``, ``reynolds``, ``resolute``
   The Mediterranean (ASICS, eastern and western basins), the Black Sea, the
   Bornholm Basin (REYNOLDS campaign, 2001) and Resolute Bay with sea ice (needs
   GOTM built with ``GOTM_USE_STIM=ON``).

.. toctree::
   :hidden:
   :caption: Test cases

   cases/couette
   cases/channel
   cases/entrainment
   cases/wave_breaking
   cases/estuary
   cases/plume
   cases/ravn
   cases/flex
   cases/gotland
   cases/liverpool_bay
   cases/nns_seasonal
   cases/nns_annual
   cases/ows_papa
   cases/langmuir
