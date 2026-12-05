Running GOTM from Fortran
=========================

The Fortran road: the ``gotm`` executable, configured by a ``gotm.yaml`` file,
exactly as in earlier versions of GOTM. Build it as described in
:doc:`building`; it is ``build/gotm`` (or installed with
``cmake --install build``).

Running a simulation
--------------------

In a directory with a ``gotm.yaml`` file and the input files it refers to::

   gotm                     # reads gotm.yaml
   gotm my_setup.yaml       # reads another configuration file

Relative file names in the configuration are relative to the current directory.
The output files, their contents and their time steps are set in the ``output``
section of ``gotm.yaml`` (or in an ``output.yaml`` file, which takes priority).

Ready-made setups are in the test cases, https://github.com/gotm-model/cases:
copy a case directory and run ``gotm`` in it.

Command line options
--------------------

=============================  ======================================================
``-h``, ``--help``             print usage information and exit
``-v``, ``--version``          print version information
``<yaml_file>``                read the configuration from this file (default ``gotm.yaml``)
``--ignore_unknown_config``    ignore unknown settings in the configuration
``-l``, ``--list_variables``   list all variables available for output
``--output_id <string>``       append to output file names, before the extension
``--write_yaml <file>``        save the configuration (with defaults filled in) to a file
``--detail <level>``           settings in the saved file: ``minimal``, ``default`` or ``full``
``--write_schema <file>``      save the configuration schema (xml) to a file
=============================  ======================================================

A new configuration with all default settings::

   gotm --write_yaml gotm.yaml --detail default

The configuration format is version 7 (the ``version:`` key at the top of
``gotm.yaml``); GOTM 7 reads it unchanged.

Using GOTM's libraries from other Fortran models
------------------------------------------------

Models that compute the mean flow themselves (e.g. 3D models) can use GOTM's
turbulence closure, air-sea fluxes and utilities as libraries::

   cmake -S . -B build -G Ninja -DGOTM_BUILD_LIBRARIES_ONLY=ON
   cmake --build build

This builds the libraries ``turbulence``, ``util`` and ``airsea`` (and
``gotm_fabm``, ``gotm_cvmix`` when enabled), with the Fortran modules in
``build/modules``. A host model initialises the closure and calls it per water
column::

   use turbulence, only: init_turbulence, post_init_turbulence, do_turbulence
   use turbulence, only: tke, eps, L, num, nuh
   use mtridiagonal, only: init_tridiagonal
   ...
   call init_turbulence(settings)          ! the 'turbulence' section of a yaml file
   call init_tridiagonal(nlev)
   call post_init_turbulence(nlev)
   ...
   call do_turbulence(nlev, dt, depth, u_taus, u_taub, z0s, z0b, h, NN, SS)

Each water column can have its own turbulence state (:doc:`fortran`:
``type_turbulence_state``, with ``clone_turbulence_state`` and
``set_turbulence_state``): make a column's state current before calling
``do_turbulence`` for it. Code that uses the module variables ``tke``, ``num``,
... directly works unchanged; they refer to the current column.

Same results on both roads
--------------------------

The executable and the Python package (:doc:`python`) run the same Fortran code
for every time step; their results are bit-identical. The executable needs neither
Python nor conda.
