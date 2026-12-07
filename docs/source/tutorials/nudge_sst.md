# A Python simulation with a component

This tutorial runs a GOTM test case from Python, adds a component that nudges the
surface temperature towards an external sea surface temperature (SST), and
compares the two runs. It takes about ten minutes; each run takes a few seconds.

The whole tutorial is also available as a script,
{download}`nudge_sst.py <../../../python/examples/nudge_sst.py>`, and as a Jupyter
notebook, {download}`nudge_sst.ipynb <../../_notebooks/nudge_sst.ipynb>` (the script is
in `python/examples`; the notebook is made from it by `tools/py2ipynb.py`).

## 1. Set up

Install the Python package as described in {doc}`/building` (section "The Python
package"), then get the test cases and go to the case used here:

```sh
git clone https://github.com/gotm-model/cases.git gotm-cases
cd gotm-cases/nns_annual
```

`nns_annual` is a year (1998) at a station in the northern North Sea, 110 m deep,
with 110 layers and a time step of one hour, forced by observed meteorology (see
{doc}`/cases`). The directory holds the configuration `gotm.yaml` and the input
files. One of them, `sst.dat`, is the observed SST every three hours; here it plays
the part of an external SST product, such as satellite data.

The commands below are Python, typed in an interactive session (`python` or
Jupyter) started in this directory. The comparison in step 6 also needs `xarray`,
`netCDF4` and `matplotlib` (`pip install xarray netCDF4 matplotlib`, or with conda).

## 2. Run the case

```python
import gotm

sim = gotm.Simulation("gotm.yaml")
sim.run()
```

GOTM reports its progress on the screen and writes the output to `nns_annual.nc`,
exactly as the `gotm` executable would (the results are bit-identical).

## 3. Look inside a simulation

Between creating a simulation and running it, the model is initialised and its
variables can be inspected:

```python
sim = gotm.Simulation("gotm.yaml")
print(sim.time, sim.nsteps, sim.dt)    # 1998-01-01 00:00:00 8760 3600.0
T = sim["temp"]                        # temperature, from the bottom to the surface
print(T.shape, sim.fields["temp"].units, sim.fields["temp"].long_name)
```

`sim.fields` holds every variable GOTM can write as output, with units and long
name. The arrays are views of GOTM's own memory: they change as the model runs,
and writing to them changes the model state. Instead of `run()`, the simulation
can also be run step by step:

```python
sim.start()
while sim.advance():
    if sim.n % (24 * 30) == 0:          # about once a month
        print(sim.time, T[-1])          # the temperature of the top layer
sim.finish()
```

Only one simulation can be active in a process at a time: `run()` and `finish()`
end it, after which the next one can start.

## 4. Write a component

A component is Python code that GOTM calls at fixed points of each time step
(the hooks, see {doc}`/components`). This one relaxes the temperature of the top
layer towards the external SST with a time scale `tau`, after the temperature
equation has been solved (the hook `after_meanflow`):

```python
import datetime
import numpy as np


def read_sst(path):
    """Times and values of a file with lines 'yyyy-mm-dd HH:MM:SS value'."""
    times, values = [], []
    with open(path) as f:
        for line in f:
            if line.strip() and not line.startswith("#"):
                date, time, value = line.split()[:3]
                times.append(datetime.datetime.fromisoformat(f"{date} {time}"))
                values.append(float(value))
    return times, np.array(values)


class NudgeSST(gotm.Component):
    """Relax the temperature of the top layer towards an external SST."""

    name = "nudge_sst"

    def __init__(self, times, sst, tau=86400.0):
        self.t0 = times[0]
        self.seconds = np.array([(t - self.t0).total_seconds() for t in times])
        self.sst = sst
        self.tau = tau  # relaxation time scale (s)

    def after_meanflow(self, sim):
        target = np.interp((sim.time - self.t0).total_seconds(), self.seconds, self.sst)
        T = sim["temp"]  # a view of GOTM's temperature, bottom to surface
        T[-1] += sim.dt / self.tau * (target - T[-1])
```

The hooks of a component are called with the simulation as their only argument;
anything else a component needs, such as the SST and `tau` here, is passed to its
constructor and kept as attributes. As they are ordinary attributes, they can also be
changed while the model runs, e.g. `nudge.tau = 6 * 3600.0` between two calls of
`sim.advance()`.

The component only reads the model time (`sim.time`), the time step (`sim.dt`)
and the temperature; the change it makes to the temperature is seen by the rest
of the time step, as if GOTM had computed it.

## 5. Run with the component

```python
times, sst = read_sst("sst.dat")
sim = gotm.Simulation("gotm.yaml", components=[NudgeSST(times, sst)], output_id="_nudged")
sim.run()
```

`output_id` is appended to the names of the output files, so this run writes
`nns_annual_nudged.nc` and the first run's output stays.

## 6. Compare the runs

Both output files are ordinary NetCDF files. With [xarray](https://xarray.dev):

```python
import xarray as xr

free = xr.open_dataset("nns_annual.nc").squeeze()     # drop the lat and lon dimensions
nudged = xr.open_dataset("nns_annual_nudged.nc").squeeze()

for name, ds in (("free run", free), ("nudged", nudged)):
    diff = ds.temp[:, -1] - ds.sst_obs                 # top layer - observed SST
    print(f"{name}: bias {float(diff.mean()):.2f} K, rms {float(np.sqrt((diff**2).mean())):.2f} K")
```

```text
free run: bias -0.18 K, rms 0.33 K
nudged: bias -0.09 K, rms 0.17 K
```

`sst_obs` is in the output because the case also gives `sst.dat` to GOTM as its
observed SST (`surface/sst` in `gotm.yaml`). GOTM only writes it to the output; it
does not affect the model. With an observed SST the output variable `sst` holds the
observed value too, which is why the model's surface temperature is taken from the
top layer of `temp`.

The surface temperature of the two runs and the observed SST, with
[Matplotlib](https://matplotlib.org):

```python
import matplotlib.pyplot as plt

fig, ax = plt.subplots(figsize=(8, 3.2))
ax.plot(free.time, free.sst_obs, color="0.6", lw=2.5, label="observed SST (sst.dat)")
ax.plot(free.time, free.temp[:, -1], color="tab:orange", lw=1, label="free run")
ax.plot(nudged.time, nudged.temp[:, -1], color="tab:blue", lw=1, label="nudged")
ax.set_ylabel("surface temperature (°C)")
ax.legend(frameon=False, loc="upper left")
fig.tight_layout()
plt.show()
```

```{image} ../img/tutorial_sst.png
:alt: Surface temperature in 1998 of the free and the nudged run and the observed SST
```

The free run is too cold in autumn; the nudged run follows the observations more
closely. Where the extra heat goes shows a Hovmöller diagram (time against depth)
of the temperature difference between the runs:

```python
diff = nudged.temp - free.temp
lim = float(np.abs(diff).quantile(0.99))  # a few spikes at the thermocline would dominate the colours
fig, ax = plt.subplots(figsize=(8, 3.6))
pc = ax.pcolormesh(free.time, free.z.isel(time=0), diff.T, cmap="RdBu_r", vmin=-lim, vmax=lim, shading="nearest")
fig.colorbar(pc, ax=ax, label="nudged - free (K)")
ax.set_ylabel("depth (m)")
fig.tight_layout()
plt.show()
```

```{image} ../img/tutorial_hovmoller.png
:alt: Hovmoeller diagram of the temperature difference between the nudged and the free run
```

The nudging changes only the top layer, but turbulent mixing carries the change
through the surface mixed layer: in early summer the nudged run is slightly cooler
above the thermocline, in autumn around 0.3 K warmer, down to the base of the
mixed layer as it deepens. Below the thermocline the water hardly changes until
the column is mixed to the bottom in December.

## Next steps

- Try other time scales: `NudgeSST(times, sst, tau=6 * 3600.0)` nudges harder.
- Change settings from Python with {class}`gotm.Config` instead of editing
  `gotm.yaml`, e.g. a shorter run:
  `cfg = gotm.Config.load("gotm.yaml"); cfg["time/stop"] = "1998-07-01 00:00:00"`,
  then `gotm.Simulation(cfg, ...)`.
- Keep variables in memory instead of writing files: {class}`gotm.output.Recorder`.
- Run many columns in one process ({class}`gotm.Columns`) or independent runs side
  by side ({mod}`gotm.ensemble`): {doc}`/python`.
- All hooks and the order of the stages of a time step: {doc}`/components`; the full
  API: {doc}`/python_reference`.
