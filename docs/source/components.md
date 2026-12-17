# Python components

```{eval-rst}
.. automodule:: gotm.component
   :no-index:
```

## Writing a component

```python
import gotm

class Nudge(gotm.Component):
    """Relax surface temperature towards 15 degrees C with a 10-day time scale."""

    name = "nudge"

    def after_meanflow(self, sim):
        T = sim["temp"]
        dt = 3600.0  # the model time step from gotm.yaml
        T[-1] += dt / (10 * 86400.0) * (15.0 - T[-1])

sim = gotm.Simulation("gotm.yaml", components=[Nudge()])
sim.run()
```

## API

{class}`gotm.Component`, {class}`gotm.HookTable` and the lists of stages and hooks
({data}`gotm.component.STAGES`, {data}`gotm.component.HOOKS`) are described in the
{doc}`python_reference` ({mod}`gotm.component`).
