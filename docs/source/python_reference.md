# Python reference

The reference documentation of the {mod}`gotm` package, generated from the docstrings
in `python/gotm`. The classes most programs need are in the package itself
({class}`gotm.Simulation`, {class}`gotm.Columns`, {class}`gotm.Component`, ...); the
modules below hold the rest. How to use them: {doc}`python` and {doc}`components`.

The compiled part of the package, `gotm._gotm`, is the bridge to the Fortran code
through its C interface (`python/gotm_capi.F90`, see the {doc}`fortran`); it is not
called directly.

```{eval-rst}
.. autosummary::
   :toctree: api
   :recursive:

   gotm
```
