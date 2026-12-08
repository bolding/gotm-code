# Running and changing a test case

A first walk through the Fortran road: run the test case `nns_annual` (a year,
1998, in the northern North Sea), look at its output, change a setting, and add an
output file of your own. It needs the `gotm` executable ({doc}`/fortran_building`)
and the test cases ({ref}`get-cases`).

## Run the case

In the directory that holds `code` and `gotm-cases`, copy the case, so that the
original stays as it is, and run `gotm` in it:

```sh
cp -r gotm-cases/nns_annual my_nns
cd my_nns
gotm                  # or the full path, e.g. ../code/build/gotm
```

`gotm` reads `gotm.yaml` in the current directory, and the input files that it names
(meteorology, observed temperature and salinity profiles, SST, ...). The run takes a
few seconds. It writes `nns_annual.nc`, as set in the `output` section of
`gotm.yaml`: all variables (`source: /*`), every hour. Look at it with `ncdump -h`,
[ncview](https://cirrus.ucsd.edu/ncview/), Python or any other NetCDF tool.

Which variables can be written, with their units:

```sh
gotm -l
```

## Change a setting

Every setting is in `gotm.yaml`, with its unit, range and default in the comment.
Settings that are not in the file keep their default; a file with all of them:

```sh
gotm --write_yaml full.yaml --detail full
```

As an example, make the lower limit of the turbulent kinetic energy, `k_min`, a
hundred times larger. In `gotm.yaml`, section `turbulence`, `turb_param`:

```yaml
      k_min: 1.0E-04                         # minimum turbulent kinetic energy [m^2/s^2; ...]
```

To keep the output of the first run, give this one an output id. It is appended
to the names of all output files:

```sh
gotm --output_id _kmin4
```

This writes `nns_annual_kmin4.nc`.

## Add an output file

Output files are entries in the `output` section: a name (without `.nc`), the time
step, whether to write instantaneous values or means, and the variables. Add daily
means of the temperature, the SST and the mixed layer depth, at the end of
`gotm.yaml`, indented like `nns_annual:`:

```yaml
   daily:
      time_unit: day
      time_step: 1
      time_method: mean
      variables:
      - source: temp
      - source: sst
      - source: mld_surf
```

Run both settings again, `k_min` 1e-6 (as in the original case) and 1e-4:

```sh
gotm                       # with k_min: 1.00000000E-06 in gotm.yaml
gotm --output_id _kmin4    # with k_min: 1.0E-04
```

Each run now writes `daily.nc` and `daily_kmin4.nc` as well: 366 daily means.

## Compare

With Python (xarray and matplotlib), the surface temperature (the top layer of
`temp`) of both runs:

```python
import matplotlib.pyplot as plt
import xarray as xr

a = xr.open_dataset("daily.nc").squeeze()
b = xr.open_dataset("daily_kmin4.nc").squeeze()
fig, ax = plt.subplots(figsize=(8, 3.2))
ax.plot(a.time, a.temp[:, -1], label="k_min = 1e-6")
ax.plot(b.time, b.temp[:, -1], label="k_min = 1e-4")
ax.set_ylabel("surface temperature (°C)")
ax.legend(frameon=False)
fig.tight_layout()
plt.show()
```

```{image} ../img/tutorial_run_case.png
:alt: Daily mean surface temperature in 1998 for k_min 1e-6 and 1e-4
```

With the larger `k_min`, the water stays turbulent where it should be calm: the
summer stratification hardly forms, the heat of the summer is mixed down, and the
surface stays up to 3 K colder. From November the surface is warmer instead: the
heat stored deeper comes back up when the column is mixed.

## Next

- The command line options: {doc}`/running_fortran`; the test cases: {doc}`/cases`.
- The same comparison with five values of `k_min` at once, run from Python:
  {doc}`several_runs`.
- What the settings mean: the {doc}`scientific documentation </science>`.
