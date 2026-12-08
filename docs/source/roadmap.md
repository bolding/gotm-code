# Roadmap

Where GOTM is heading. For what has been released, see {doc}`releases`.

## GOTM 7.0 (in preparation)

GOTM 7 brings the Python package, a new build system and new documentation. Model
results stay the same as in GOTM 6, apart from documented fixes.

- **Python package** ({doc}`python`): run the same Fortran code stage by stage
  from Python, with components acting between the stages; results bit-identical
  with the `gotm` executable. Ensembles in parallel processes, several columns in
  one process, and the turbulence library for 3D host models.
- **Build**: CMake throughout, Python package with scikit-build-core, conda and
  system-tools builds, `cmake --install` into a self-contained tree.
- **Code**: proper Fortran kinds instead of the `REALTYPE` macro, and every real
  literal with its kind (small changes of results at round-off level). A bug fix
  in the Kondo air-sea fluxes.
- **Documentation**: this site, with the scientific documentation as an HTML and
  PDF manual, the Fortran and Python code reference, tutorials, the test cases,
  publications and nightly test results.
- **Development**: changes only through pull requests into `main`, one feature or
  fix per pull request, each checked against the test cases (see {doc}`developers`).

## GOTM 8

To be added later.
