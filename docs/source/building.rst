Building
========

All builds use CMake. You need a Fortran compiler and the NetCDF Fortran
library, from **either** of two sources:

* **the system's own tools** (no conda needed). This is enough for the Fortran
  executable and the libraries;
* **a conda environment**, which provides compilers, NetCDF and the Python tools
  on Linux, macOS and Windows.

Both give the same results. Do not mix them, see :ref:`mixing` below.

Getting the code
----------------

::

   git clone --recurse-submodules https://github.com/gotm-model/code.git
   cd code

Option 1: with the system's own tools (no conda)
------------------------------------------------

The Fortran executable and the libraries need nothing beyond a Fortran compiler,
CMake, Ninja (or Make) and NetCDF-Fortran. On Debian or Ubuntu::

   sudo apt install gfortran cmake ninja-build libnetcdff-dev

Then build in a shell **without** an active conda environment::

   cmake -S . -B build -G Ninja
   cmake --build build

CMake finds the compiler and NetCDF by itself. Tested on Ubuntu 24.04 with its
gfortran 13.3 and NetCDF-Fortran 4.5.4: the results of the test cases
(gotm-cases) are bit-identical with those of a conda build (gfortran 16).

On other systems, install the equivalent packages (e.g. ``netcdf-fortran`` on
Fedora or with Homebrew). For a NetCDF installation elsewhere, set the
environment variable ``NetCDF_ROOT`` to its directory (CMake looks for
``nf-config`` in ``$NetCDF_ROOT/bin``), or pass
``-DNetCDF_CONFIG_EXECUTABLE=/path/to/nf-config``.

Option 2: with conda
--------------------

::

   conda env create -f environment.yml
   conda activate gotm
   cmake -S . -B build -G Ninja -DCMAKE_Fortran_COMPILER=$CONDA_PREFIX/bin/gfortran
   cmake --build build

Pass conda's compiler explicitly: if CMake picks the system's gfortran instead, it
cannot read conda's NetCDF module (see below). On Windows, use
``-DCMAKE_Fortran_COMPILER=gfortran`` from the activated environment.

.. _mixing:

Do not mix the two
------------------

Fortran module files (``netcdf.mod``) can only be read by the compiler version
that wrote them. A system gfortran with conda's NetCDF (or the other way round)
fails with::

   Fatal Error: Cannot read module file 'netcdf.mod' ... because it was created
   by a different version of GNU Fortran

So: either no conda environment and the system's compiler and NetCDF (option 1),
or conda's compiler with conda's NetCDF (option 2). If a build directory was
configured with the other setup, delete it (``rm -rf build``) and configure again.

Build options
-------------

``GOTM_USE_FABM`` (ON), ``GOTM_USE_CVMIX`` (OFF), ``GOTM_USE_STIM`` (OFF),
``GOTM_USE_SEAGRASS`` (ON), ``GOTM_USE_NetCDF`` (ON). Example::

   cmake -S . -B build -G Ninja -DGOTM_USE_CVMIX=ON -DGOTM_USE_STIM=ON

Libraries only
--------------

For models that use GOTM's turbulence closure (and the air-sea fluxes and
utilities) without the GOTM driver::

   cmake -S . -B build -G Ninja -DGOTM_BUILD_LIBRARIES_ONLY=ON
   cmake --build build

This builds the libraries ``turbulence``, ``util``, ``airsea`` (and
``gotm_fabm``, ``gotm_cvmix`` when enabled). Works with either setup.

The Python package
------------------

With conda (option 2, tested)::

   pip install --no-build-isolation -e .

This runs the same CMake project with ``GOTM_BUILD_PYTHON=ON`` (through
scikit-build-core) and installs the :mod:`gotm` package and the ``gotm-py``
command. With ``-e`` (editable), changes to Python files take effect at once.

Without conda, the Python package should build the same way from a Python
environment that has ``numpy``, ``cython`` and ``scikit-build-core`` (e.g. a
virtual environment with these installed by ``pip``), using the system's compiler
and NetCDF; this has not been tested yet.

Documentation
-------------

::

   make -C docs html

builds this documentation with Sphinx and the Fortran reference with FORD into
``docs/_build/html``. It is published at https://gotm.net/source/ on every push
to ``main``. It needs ``sphinx``, ``furo``, ``myst-parser``, ``sphinxcontrib-bibtex``,
``ford``, ``numpy`` and ``pyyaml``.

::

   make -C docs pdf

builds the scientific documentation also as PDF (``docs/_build/html/gotm.pdf``, linked
from its first page); it needs XeLaTeX (TeX Live) and the FreeFont fonts.
