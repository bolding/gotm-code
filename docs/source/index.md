# GOTM documentation

GOTM, the General Ocean Turbulence Model, is a one-dimensional water column
model for marine and limnological applications, coupled to a choice of
parameterisations for vertical turbulent mixing.

GOTM is the result of the effort by a number of people to make a
state-of-the-art turbulence model for natural waters. Since its inception more
than 25 years ago, GOTM has grown into a full-fledged 1D water column model with
very extensive configuration possibilities, including coupling to a collection of
biogeochemical models. It has been developed by a group of volunteers over 25+
years; see its {doc}`history`, the {doc}`publications` and the {doc}`cases <cases>`.

GOTM is written in Fortran. It can be run with the `gotm` executable, or from
Python with the {mod}`gotm` package, which runs the same Fortran code stage by
stage and lets Python components act between the stages. Results of the two are
bit-identical.

## Authors

:Original authors: Karsten Bolding and Hans Burchard
:Major contributions: Lars Umlauf, Jorn Bruggeman and Knut Klingbeil

All contributors, and the users who helped improve GOTM: {doc}`authors`.

Questions, news, ideas and bug reports: {doc}`communication`.

```{toctree}
:maxdepth: 2
:hidden:

releases
communication
getting_code
updating
fortran_index
python_index
workflow
cases
publications
developers
tests
authors
history
```

```{toctree}
:hidden:

science
```
