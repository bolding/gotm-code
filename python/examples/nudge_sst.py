# gotm-case: nns_annual

# %% [markdown]
# # GOTM from Python: nudging towards an external SST
#
# The tutorial of the GOTM documentation
# (https://gotm.net/source/tutorials/nudge_sst.html) as a script and a notebook: run
# the test case `nns_annual`, add a component that nudges the temperature of the top
# layer towards an external sea surface temperature (SST), and compare the runs.
#
# Run it in the directory of the case (`git clone --branch v7 https://github.com/gotm-model/cases.git
# gotm-cases; cd gotm-cases/nns_annual`). Needs the `gotm` package, `xarray`, `netCDF4`
# and `matplotlib`. The cells are marked with `# %%`: run them one by one in an editor
# that knows them (VS Code, Spyder, PyCharm), as a notebook (`gotm-py notebook nudge_sst.py`
# makes `nudge_sst.ipynb`), or all at once with `python nudge_sst.py`.

# %%
import datetime

import matplotlib.pyplot as plt
import numpy as np
import xarray as xr

import gotm

# %% [markdown]
# ## Run the case
#
# GOTM writes the output to `nns_annual.nc`, exactly as the `gotm` executable would.

# %%
sim = gotm.Simulation("gotm.yaml")
sim.run()

# %% [markdown]
# ## Look inside a simulation
#
# `sim.fields` holds every variable GOTM can write as output; `sim[name]` is a view of
# GOTM's own memory, which changes as the model runs. Run step by step, printing the
# temperature of the top layer about once a month:

# %%
sim = gotm.Simulation("gotm.yaml")
print(sim.time, sim.nsteps, sim.dt)
T = sim["temp"]  # temperature, from the bottom to the surface
print(T.shape, sim.fields["temp"].units, sim.fields["temp"].long_name)

sim.start()
while sim.advance():
    if sim.n % (24 * 30) == 0:
        print(sim.time, T[-1])
sim.finish()

# %% [markdown]
# ## A component that nudges the surface temperature
#
# The component relaxes the temperature of the top layer towards the external SST with
# the time scale `tau`, after the temperature equation has been solved (the hook
# `after_meanflow`). Its settings are passed to its constructor.


# %%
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


# %% [markdown]
# ## Run with the component
#
# `output_id` is appended to the output file names: this run writes `nns_annual_nudged.nc`.

# %%
times, sst = read_sst("sst.dat")
sim = gotm.Simulation("gotm.yaml", components=[NudgeSST(times, sst)], output_id="_nudged")
sim.run()

# %% [markdown]
# ## Compare the runs
#
# The model's surface temperature is the top layer of `temp`; `sst_obs` is the observed
# SST, which the case also gives to GOTM (it only writes it to the output).

# %%
free = xr.open_dataset("nns_annual.nc").squeeze()  # drop the lat and lon dimensions
nudged = xr.open_dataset("nns_annual_nudged.nc").squeeze()

for name, ds in (("free run", free), ("nudged", nudged)):
    diff = ds.temp[:, -1] - ds.sst_obs  # top layer - observed SST
    print(f"{name}: bias {float(diff.mean()):.2f} K, rms {float(np.sqrt((diff**2).mean())):.2f} K")

# %%
fig, ax = plt.subplots(figsize=(8, 3.2))
ax.plot(free.time, free.sst_obs, color="0.6", lw=2.5, label="observed SST (sst.dat)")
ax.plot(free.time, free.temp[:, -1], color="tab:orange", lw=1, label="free run")
ax.plot(nudged.time, nudged.temp[:, -1], color="tab:blue", lw=1, label="nudged")
ax.set_ylabel("surface temperature (°C)")
ax.legend(frameon=False, loc="upper left")
fig.tight_layout()
plt.show()

# %% [markdown]
# Where the extra heat goes: a Hovmöller diagram (time against depth) of the temperature
# difference between the runs.

# %%
diff = nudged.temp - free.temp
lim = float(np.abs(diff).quantile(0.99))  # a few spikes at the thermocline would dominate the colours
fig, ax = plt.subplots(figsize=(8, 3.6))
pc = ax.pcolormesh(free.time, free.z.isel(time=0), diff.T, cmap="RdBu_r", vmin=-lim, vmax=lim, shading="nearest")
fig.colorbar(pc, ax=ax, label="nudged - free (K)")
ax.set_ylabel("depth (m)")
fig.tight_layout()
plt.show()
