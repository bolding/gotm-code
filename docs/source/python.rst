Running GOTM from Python
========================

.. code-block:: python

   import gotm

   sim = gotm.Simulation("gotm.yaml")
   sim.run()

or step by step:

.. code-block:: python

   sim = gotm.Simulation("gotm.yaml")
   sim.start()
   while sim.advance():
       print(sim.time, sim["temp"][-1])
   sim.finish()

Every variable that GOTM registers for output is available through
:attr:`Simulation.fields <gotm.Simulation.fields>` (with units and long name)
and ``sim[name]``. The arrays are views of GOTM's own memory: they change as
the model runs, and writing to them changes the model state.

The command line tool ``gotm-py run`` (or ``python -m gotm run``) takes the same
options as the ``gotm`` executable.

.. note::

   One :class:`~gotm.Simulation` can run per process at a time; simulations can
   follow each other. For independent runs side by side use
   :mod:`gotm.ensemble` (worker processes); for columns that step together use
   :class:`~gotm.Columns`.

Several columns in one process
------------------------------

:class:`gotm.Columns` runs many water columns in one process. Each column has
its own configuration (position, depth, initial profiles, forcing); at each time
step every column takes the step in turn:

.. code-block:: python

   configs = []
   for lat, lon, depth in points:
       cfg = gotm.Config.load("gotm.yaml")
       cfg["location/latitude"] = lat
       cfg["location/longitude"] = lon
       cfg["location/depth"] = depth
       configs.append(cfg)
   cols = gotm.Columns(configs)
   cols.run()

Each column gives exactly (bit for bit) the result of a single simulation with
its configuration. Components get the column as ``sim``
(``components=lambda column: [...]`` creates them per column). Settings that are
not part of a column's state (time, number of layers, methods and parameters)
must be the same in all columns; this is checked. Columns use the Python road
(Python reads the inputs and writes the output). Not supported with several
columns yet: FABM, CVMix, STIM, seagrass, SPM and restart files.

Turbulence for host models
--------------------------

A host model that computes the mean flow itself (a 3D model, or Python code) can
use only GOTM's turbulence closure, for many columns in one process.
:class:`gotm.turbulence.Turbulence` keeps the columns in arrays of shape
``(ncols, nlev+1)``; :class:`gotm.turbulence.Turbulence3D` works on a 3D host's
arrays as they are, in C order ``(level, y, x)``, with a column at every point of a
mask. Both accept an extra turbulence production ``xP``, read the ``turbulence``
section of a GOTM yaml file, and send what GOTM writes to a Python logger. The
results of a 3D grid equal those of the same columns, bit for bit.

``Turbulence3D`` reads ``tke``, ``eps``, ``L``, ``num`` and ``nuh`` from the host's
arrays before each column's step and writes them back after it, so the host's
arrays are the state. They cannot be shared with GOTM without copying: GOTM needs
each column's levels next to each other in memory, and in ``(level, y, x)`` they
are ``ny*nx`` values apart. The copies are done one row at a time; for 100 x 100
columns of 50 layers they add about 20 % to the time of a step.

API
---

.. autoclass:: gotm.Simulation
   :members:
   :special-members: __getitem__

.. autoclass:: gotm.Field
   :members:

.. autoclass:: gotm.Columns
   :members:

.. autoclass:: gotm.Column
   :members:

.. automodule:: gotm.turbulence

.. autoclass:: gotm.turbulence.Turbulence
   :members: step, finish

.. autoclass:: gotm.turbulence.Turbulence3D
   :members: step, initial_profile, fill_initial, finish
