# Authors

## Original authors

- Karsten Bolding
- Hans Burchard

## Major contributions

- Lars Umlauf: turbulence closures, second-order models
- Jorn Bruggeman: FABM coupling, YAML configuration, build system
- Knut Klingbeil: turbulence and air-sea corrections, coupling with GETM and FABM, build system

## Contributors

- Bjarne Büchmann
- Bruno Deremble: fixed grid, ice, longwave input, bottom stress
- Vicente Fernandez: 3D z-level support of the turbulence module
- Ramsey Harcourt: length scale and dissipation in the second-order closures, Langmuir turbulence
- Richard Hofmeister: time in 64-bit seconds for long simulations
- Xaver Lange: momentum flux due to rainfall
- Dapeng Li: units of the surface stress
- Qing Li: Langmuir turbulence, CVMix, Stokes drift
- Selina Mueller: saturation vapour pressure coefficients
- Manuel Ruiz Villarreal: algebraic length scales, turbulence
- Dylan Schlichting: Stefan-Boltzmann constant
- Kirstin Schulz: documentation, interfaces
- Adolf Stips: air-sea fluxes (Fairall et al., humidity, longwave radiation)
- t-bltg (GitHub): build with gfortran 11

## Humans and AI

All science in GOTM (the physics, the numerics and the parameterisations in the Fortran
code) is written by the humans above.

For GOTM 7, Claude (an AI model by Anthropic) did the following, directed and reviewed by
Karsten Bolding:

- the Python interface (the `gotm` package and its tests), following standard practice;
  it contains no science of its own and runs GOTM's Fortran code
- the CMake build system, updated to build the Python package with scikit-build
- Fortran without science content: the documentation comments (converted to FORD), the
  time step split into stages, the state kept per water column, and the layer between
  Fortran and Python. The results are bit-identical with GOTM before these changes
- two small corrections: `tridiagonal` with a single unknown, and the Kondo coefficients
  in double precision
- the documentation pages, the regression tool and the CI workflows

## Users

GOTM has improved greatly through its users: questions, bug reports, test cases and
suggestions on the mailing list, in [GitHub issues](https://github.com/gotm-model/code/issues)
and at workshops over more than 25 years. Among those credited in the history of the code:
Hakase Hayashida, Markus Kreus, Patrizio Mariani, Paul McCloghrie and Mira Schmitt.
Thank you all.
