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
