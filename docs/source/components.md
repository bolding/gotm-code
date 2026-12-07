# Components

```{eval-rst}
.. automodule:: gotm.component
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

```{eval-rst}
.. autoclass:: gotm.Component
   :members:
```

```{eval-rst}
.. autoclass:: gotm.HookTable
   :members:
```

```{eval-rst}
.. autodata:: gotm.component.STAGES
```

```{eval-rst}
.. autodata:: gotm.component.HOOKS
```
