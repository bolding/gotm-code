# Python

The Python road: the {mod}`gotm` package runs the same Fortran code as the `gotm`
executable, stage by stage, with bit-identical results. Between the stages, Python
components can read and change the model state. The package also runs ensembles in
parallel processes and several columns in one process, and gives Python host models
GOTM's turbulence closure.

```{toctree}
:maxdepth: 2

Building <python_building>
Running <python>
Components <components>
Tutorials <python_tutorials>
Code reference <python_reference>
```

The Fortran code that the package runs, with its configuration settings, physics and
the C interface the package calls it through, is described in the
{doc}`Fortran code reference <fortran>`; it is valid for the Python road as well.
