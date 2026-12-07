# Several runs at once: an ensemble and several columns

Two ways to run GOTM more than once from Python, both with the test case
`nns_annual` (see {doc}`nudge_sst` for setting it up):

- an **ensemble** ({mod}`gotm.ensemble`): independent simulations side by side, each
  in a worker process of its own. Every setting may differ between the members; here
  the turbulence parameter `k_min` takes five values.
- **several columns** ({class}`gotm.Columns`): water columns that take each time step
  together, in one process, as the columns of a 3D model would. The columns may differ
  in their position and their inputs (forcing, initial profiles), not in methods or
  parameters, which all columns share; here the wind of each column is scaled by a
  different factor.

The tutorial is also available as a script,
{download}`several_runs.py <../../../python/examples/several_runs.py>`, and as a Jupyter
notebook, {download}`several_runs.ipynb <../../_notebooks/several_runs.ipynb>`. The code
below is meant for an interactive session (`python` or Jupyter) in the directory of the
case.

```{note}
In a script, the worker processes of the ensemble import the script itself. The code
that must run only once then has to be under `if __name__ == "__main__":`, as in
`several_runs.py`; in an interactive session or a notebook this is not needed.
```

## Part 1: an ensemble with five values of k_min

`k_min` is the lower limit of the turbulent kinetic energy (m²/s²); `nns_annual` uses
1e-6. Each member is a configuration of its own, with its own output file:

```python
import matplotlib.pyplot as plt
import numpy as np
import xarray as xr

import gotm
from gotm.ensemble import Member, run_ensemble

k_mins = [1e-4, 1e-5, 1e-6, 1e-7, 1e-8]
members = []
for i, k_min in enumerate(k_mins):
    cfg = gotm.Config.load("gotm.yaml")
    cfg["turbulence/turb_param/k_min"] = k_min
    members.append(Member(cfg, output_id=f"_kmin{i}"))

run_ensemble(members, processes=5)
```

The five members run at the same time; with five processor cores the whole ensemble
takes about as long as one run (8 s on a laptop). They write `nns_annual_kmin0.nc` to
`nns_annual_kmin4.nc`, and GOTM's messages of each member go to a log file of its own,
`gotm_kmin0.log` to `gotm_kmin4.log`, instead of the screen. Compare them, with the error of the surface temperature (the
top layer of `temp`) against the observed SST:

```python
runs = [xr.open_dataset(f"nns_annual_kmin{i}.nc").squeeze() for i in range(len(k_mins))]
for k_min, ds in zip(k_mins, runs):
    diff = ds.temp[:, -1] - ds.sst_obs
    print(f"k_min {k_min:.0e}: SST bias {float(diff.mean()):5.2f} K, rms {float(np.sqrt((diff**2).mean())):.2f} K, "
          f"mean mixed layer {float(ds.mld_surf.mean()):5.1f} m")
```

```text
k_min 1e-04: SST bias -0.87 K, rms 1.57 K, mean mixed layer  44.3 m
k_min 1e-05: SST bias -0.39 K, rms 0.61 K, mean mixed layer  43.6 m
k_min 1e-06: SST bias -0.18 K, rms 0.33 K, mean mixed layer  41.2 m
k_min 1e-07: SST bias -0.16 K, rms 0.32 K, mean mixed layer  40.6 m
k_min 1e-08: SST bias -0.15 K, rms 0.32 K, mean mixed layer  40.5 m
```

```python
fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(8, 5.5), sharex=True)
ax1.plot(runs[0].time, runs[0].sst_obs, color="0.6", lw=2.5, label="observed SST")
for k_min, ds in zip(k_mins, runs):
    ax1.plot(ds.time, ds.temp[:, -1], lw=1, label=f"k_min = {k_min:.0e}")
    mld = ds.mld_surf.resample(time="1D").mean()  # daily means
    ax2.plot(mld.time, -mld, lw=1)
ax1.set_ylabel("surface temperature (°C)")
ax1.legend(frameon=False, loc="upper left", fontsize="small")
ax2.set_ylabel("mixed layer depth (m)")
fig.tight_layout()
plt.show()
```

```{image} ../img/several_runs_kmin.png
:alt: Surface temperature and mixed layer depth in 1998 for five values of k_min
```

A large `k_min` keeps the water turbulent where it should be calm: with 1e-4 the
summer stratification near the surface hardly forms, the heat is mixed down and the
surface stays up to 3 K too cold, and in autumn the column is mixed to the bottom
weeks too early. From 1e-6 down the results hardly change any more: the value of the
case is small enough.

## Part 2: five columns in one process

The columns differ in the wind: `scale_factor` of the inputs `u10` and `v10`.
FABM (the NPZD model of this case) does not work with several columns yet; it does not
feed back on the physics here, so it is switched off:

```python
factors = [0.8, 0.9, 1.0, 1.1, 1.2]
configs = []
for f in factors:
    cfg = gotm.Config.load("gotm.yaml")
    cfg["fabm/use"] = False
    cfg["surface/u10/scale_factor"] = f
    cfg["surface/v10/scale_factor"] = f
    configs.append(cfg)
```

Settings the columns share (methods, parameters, time, number of layers) must be the
same in all configurations; `Columns` checks this and says which setting differs.
Run the columns step by step; once a month, {meth}`~gotm.Columns.gather` collects the
temperature of all columns into one array of shape (levels, 1, columns), as a 3D model
holds its fields:

```python
cols = gotm.Columns(configs, output_ids=[f"_wind{i}" for i in range(len(factors))])
cols.start()
while cols.advance():
    if cols.n % (24 * 30) == 0:
        T = cols.gather("temp")
        print(cols.time, np.round(T[-1, 0, :], 2))  # the surface temperature of each column
cols.finish()
```

```text
1998-01-31 00:00:00 [7.62 7.58 7.54 7.5  7.47]
1998-03-02 00:00:00 [7.31 7.26 7.21 7.16 7.11]
...
1998-06-30 00:00:00 [14.08 13.75 13.42 12.98 12.58]
...
1998-12-27 00:00:00 [7.65 7.55 7.47 7.41 7.36]
```

Each column gives exactly the result of a single simulation with its configuration:
the column with the wind as observed (factor 1.0) is bit for bit the ensemble member
with `k_min` = 1e-6. The columns write `nns_annual_wind0.nc` to `nns_annual_wind4.nc`:

```python
runs = [xr.open_dataset(f"nns_annual_wind{i}.nc").squeeze() for i in range(len(factors))]
for f, ds in zip(factors, runs):
    diff = ds.temp[:, -1] - ds.sst_obs
    print(f"wind x {f}: SST bias {float(diff.mean()):5.2f} K, rms {float(np.sqrt((diff**2).mean())):.2f} K")

fig, ax = plt.subplots(figsize=(8, 3.2))
ax.plot(runs[0].time, runs[0].sst_obs, color="0.6", lw=2.5, label="observed SST")
for f, ds in zip(factors, runs):
    ax.plot(ds.time, ds.temp[:, -1], lw=1, label=f"wind x {f}")
ax.set_ylabel("surface temperature (°C)")
ax.legend(frameon=False, loc="upper left", fontsize="small")
fig.tight_layout()
plt.show()
```

```text
wind x 0.8: SST bias  0.11 K, rms 0.38 K
wind x 0.9: SST bias -0.05 K, rms 0.31 K
wind x 1.0: SST bias -0.18 K, rms 0.33 K
wind x 1.1: SST bias -0.30 K, rms 0.41 K
wind x 1.2: SST bias -0.42 K, rms 0.51 K
```

```{image} ../img/several_runs_wind.png
:alt: Surface temperature in 1998 for five wind scale factors
```

More wind mixes the summer heat deeper and cools the surface; less wind keeps it in a
thinner, warmer surface layer. The differences are largest in early summer, when the
stratification forms.

## Which one to use

- **An ensemble** when the runs differ in anything, including methods and parameters,
  and to use several processor cores. Members cannot exchange information while they
  run.
- **Several columns** for columns that belong together: a section or a grid of
  positions, or forcing perturbations, with components that see all columns at every
  time step (`cols.gather`, `cols.scatter`), as a coupled or 3D model would. They run
  one after the other in one process; FABM, CVMix, STIM, seagrass, SPM and restart
  files are not supported with several columns yet (see {doc}`/python`).
