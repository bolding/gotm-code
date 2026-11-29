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

   GOTM keeps its state in Fortran module variables. One simulation can run per
   process; use separate processes (for instance :mod:`multiprocessing`) for
   ensembles.

API
---

.. autoclass:: gotm.Simulation
   :members:
   :special-members: __getitem__

.. autoclass:: gotm.Field
   :members:
