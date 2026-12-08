# Python reference

The reference documentation of the {mod}`gotm` package, generated from the docstrings
in `python/gotm`. The classes most programs need are in the package itself
({class}`gotm.Simulation`, {class}`gotm.Columns`, {class}`gotm.Component`, ...); the
modules below hold the rest. How to use them: {doc}`python` and {doc}`components`.

The Fortran code behind the package (the model, its settings and the C interface
`python/gotm_capi.F90`) is described in the {doc}`Fortran code reference <fortran>`,
which is valid for the Python road as well. The compiled part of the package,
`gotm._gotm`, is the bridge to the Fortran code through that C interface; it is not
called directly.

```{eval-rst}
.. autosummary::
   :toctree: api
   :recursive:

   gotm
```
