GOTM documentation
==================

GOTM, the General Ocean Turbulence Model, is a one-dimensional water column
model for marine and limnological applications, coupled to a choice of
parameterisations for vertical turbulent mixing.

GOTM is written in Fortran. It can be run with the ``gotm`` executable, or from
Python with the :mod:`gotm` package, which runs the same Fortran code stage by
stage and lets Python components act between the stages. Results of the two are
bit-identical.

.. toctree::
   :maxdepth: 2

   building
   running_fortran
   python
   components
   fortran
