# Code reference

The reference documentation of the code, generated from the comments in the source:

- {doc}`python_reference`: the {mod}`gotm` package, from its docstrings (Sphinx).
- {doc}`fortran`: the Fortran modules and procedures, with call graphs and source, from
  the FORD doc comments.

The Python package runs the Fortran code through the C interface in
`python/gotm_capi.F90`, described in the Fortran reference. How to document the code:
{doc}`developers`.

```{toctree}
:maxdepth: 1

python_reference
fortran
```
