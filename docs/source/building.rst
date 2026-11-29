Building
========

All builds use CMake. The conda environment in ``environment.yml`` provides the
compilers, NetCDF and the Python tools::

   conda env create -f environment.yml
   conda activate gotm

The Fortran executable
----------------------

::

   cmake -S . -B build -G Ninja
   cmake --build build

Options: ``GOTM_USE_FABM`` (ON), ``GOTM_USE_CVMIX`` (OFF), ``GOTM_USE_STIM`` (OFF),
``GOTM_USE_SEAGRASS`` (ON), ``GOTM_USE_NetCDF`` (ON).

Libraries only
--------------

For models that use GOTM's turbulence closure (and the air-sea fluxes and
utilities) without the GOTM driver::

   cmake -S . -B build -DGOTM_BUILD_LIBRARIES_ONLY=ON

This builds the libraries ``turbulence``, ``util``, ``airsea`` (and
``gotm_fabm``, ``gotm_cvmix`` when enabled).

The Python package
------------------

::

   pip install --no-build-isolation -e .

This runs the same CMake project with ``GOTM_BUILD_PYTHON=ON`` (through
scikit-build-core) and installs the :mod:`gotm` package and the ``gotm-py``
command. With ``-e`` (editable), changes to Python files take effect at once.

Documentation
-------------

::

   make -C docs html

builds this documentation with Sphinx and the Fortran reference with FORD into
``docs/_build/html``.
