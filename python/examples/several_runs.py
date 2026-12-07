# gotm-case: nns_annual

# %% [markdown]
# # Several runs at once: an ensemble and several columns
#
# The tutorial of the GOTM documentation
# (https://gotm.net/source/tutorials/several_runs.html) as a script and a notebook. Part 1
# runs `nns_annual` with five values of the turbulence parameter `k_min`, side by side in
# worker processes (`gotm.ensemble`). Part 2 runs five columns in one process
# (`gotm.Columns`), each with the wind scaled by a different factor.
#
# Run it in the directory of the case (`git clone https://github.com/gotm-model/cases.git
# gotm-cases; cd gotm-cases/nns_annual`). Needs the `gotm` package, `xarray`, `netCDF4`
# and `matplotlib`.
#
# The ensemble's worker processes import this file when it runs as a script; the code
# that must run only once is therefore under `if __name__ == "__main__":`. In a notebook
# that condition is always true.

# %%
import matplotlib.pyplot as plt
import numpy as np
import xarray as xr

import gotm
from gotm.ensemble import Member, run_ensemble

# %% [markdown]
# ## Part 1: an ensemble with five values of k_min
#
# `k_min` is the lower limit of the turbulent kinetic energy (m²/s²); `nns_annual` uses
# 1e-6. Each member is a configuration of its own, with its own output file.

# %%
k_mins = [1e-4, 1e-5, 1e-6, 1e-7, 1e-8]
members = []
for i, k_min in enumerate(k_mins):
    cfg = gotm.Config.load("gotm.yaml")
    cfg["turbulence/turb_param/k_min"] = k_min
    members.append(Member(cfg, output_id=f"_kmin{i}"))

# %%
if __name__ == "__main__":
    run_ensemble(members, processes=5)

# %% [markdown]
# Compare the members: the error of the surface temperature against the observed SST,
# and the surface temperature and mixed-layer depth through the year.

# %%
if __name__ == "__main__":
    runs = [xr.open_dataset(f"nns_annual_kmin{i}.nc").squeeze() for i in range(len(k_mins))]
    for k_min, ds in zip(k_mins, runs):
        diff = ds.temp[:, -1] - ds.sst_obs
        print(f"k_min {k_min:.0e}: SST bias {float(diff.mean()):5.2f} K, rms {float(np.sqrt((diff**2).mean())):.2f} K, "
              f"mean mixed layer {float(ds.mld_surf.mean()):5.1f} m")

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

# %% [markdown]
# ## Part 2: five columns in one process
#
# The columns of `gotm.Columns` take each time step together, in one process. They may
# differ in their position and in their inputs (forcing, initial profiles), not in
# methods or parameters such as `k_min`, which all columns share. Here the wind of each
# column is scaled by a different factor (`scale_factor` of the inputs `u10` and `v10`).
# FABM (the NPZD model of this case) does not work with several columns yet; it does not
# feed back on the physics here, so it is switched off.

# %%
factors = [0.8, 0.9, 1.0, 1.1, 1.2]
configs = []
for f in factors:
    cfg = gotm.Config.load("gotm.yaml")
    cfg["fabm/use"] = False
    cfg["surface/u10/scale_factor"] = f
    cfg["surface/v10/scale_factor"] = f
    configs.append(cfg)

# %% [markdown]
# Run them step by step; once a month, `gather` collects the surface temperature of all
# columns into one array, of shape (levels, 1, columns), as a 3D model holds its fields.

# %%
if __name__ == "__main__":
    cols = gotm.Columns(configs, output_ids=[f"_wind{i}" for i in range(len(factors))])
    cols.start()
    while cols.advance():
        if cols.n % (24 * 30) == 0:
            T = cols.gather("temp")
            print(cols.time, np.round(T[-1, 0, :], 2))
    cols.finish()

# %%
if __name__ == "__main__":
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
