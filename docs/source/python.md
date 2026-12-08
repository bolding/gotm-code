# Running GOTM from Python

New to the Python package? The tutorial {doc}`tutorials/nudge_sst` takes you step
by step through a simulation with a component of your own; more in {doc}`python_tutorials`.

```python
import gotm

sim = gotm.Simulation("gotm.yaml")
sim.run()
```

or step by step:

```python
sim = gotm.Simulation("gotm.yaml")
sim.start()
while sim.advance():
    print(sim.time, sim["temp"][-1])
sim.finish()
```

Every variable that GOTM registers for output is available through
{attr}`Simulation.fields <gotm.Simulation.fields>` (with units and long name)
and `sim[name]`. The arrays are views of GOTM's own memory: they change as
the model runs, and writing to them changes the model state.

The command line tool `gotm-py run` (or `python -m gotm run`) takes the same
options as the `gotm` executable. `gotm-py update` converts setups of older GOTM versions
({doc}`updating`), and `gotm-py info` shows the version and the compiled-in components.

```{note}
One {class}`~gotm.Simulation` can run per process at a time; simulations can
follow each other. For independent runs side by side use
{class}`~gotm.Ensemble` (worker processes); for columns that step together use
{class}`~gotm.Columns`.
```

## Several columns in one process

{class}`gotm.Columns` runs many water columns in one process. Each column has
its own configuration (position, depth, initial profiles, forcing); at each time
step every column takes the step in turn:

```python
configs = []
for lat, lon, depth in points:
    cfg = gotm.Config.load("gotm.yaml")
    cfg["location/latitude"] = lat
    cfg["location/longitude"] = lon
    cfg["location/depth"] = depth
    configs.append(cfg)
cols = gotm.Columns(configs)
cols.run()
```

Each column gives exactly (bit for bit) the result of a single simulation with
its configuration. Components get the column as `sim`
(`components=lambda column: [...]` creates them per column). Settings that are
not part of a column's state (time, number of layers, methods and parameters)
must be the same in all columns; this is checked. Columns use the Python road
(Python reads the inputs and writes the output). Not supported with several
columns yet: FABM, CVMix, STIM, seagrass, SPM and restart files.

`cols.gather("temp")` returns a field of all columns as one array of shape
`(nlev+1, 1, ncols)` (`(1, ncols)` for a scalar such as `zeta`), the layout of
a 3D model's `(level, y, x)` arrays; `cols.scatter("temp", values)` writes it back.

## Turbulence for host models

A host model that computes the mean flow itself (a 3D model, or Python code) can
use only GOTM's turbulence closure, for many columns in one process.
{class}`gotm.turbulence.Turbulence` keeps the columns in arrays of shape
`(ncols, nlev+1)`; {class}`gotm.turbulence.Turbulence3D` works on a 3D host's
arrays as they are, in C order `(level, y, x)`, with a column at every point of a
mask; with `kbot` a column may have fewer layers (z-coordinates, or an ensemble of
columns of different depths as `(nlev, 1, ncols)` arrays). Both accept an extra turbulence production `xP`, read the `turbulence`
section of a GOTM yaml file, and send what GOTM writes to a Python logger. The
results of a 3D grid equal those of the same columns, bit for bit.

Only a few arrays carry information from one time step to the next
(`state_names`): `tke`, `eps`, `L`, `num` and `nuh`, plus `kb` and
`epsb` for second-order closures. Only these are kept per column; everything else
is recomputed in every step, in one work set shared by all columns. The tests check
this for 32 closure configurations: each column alone gives, bit for bit, the same
result as all columns together with the shared work set overwritten by NaN before
every column's step.

GOTM reads YAML only. A turbulence namelist (`gotmturb.nml`) from older setups
is converted once with `gotm-py nml2yaml gotmturb.nml -o turbulence.yaml` (or
{func}`gotm.nml2yaml.convert_file`); passing a `.nml` file to `Turbulence` or
`Turbulence3D` raises an error that says so.

`Turbulence3D` keeps no state of its own: the state arrays are the host's
`(level, y, x)` arrays, read before and written after each column's step (in
blocks of 32 columns, reading contiguously in x), so the host's restarts and halo
exchanges cover the whole state. The arrays cannot be shared with GOTM without
copying, as GOTM needs each column's levels next to each other in memory. For
100 x 100 columns of 50 layers a step takes about 37 ms, against 29 ms for the same
columns in `Turbulence`; GOTM itself needs about 1 MB.

## API

The classes and functions of the package are described in the {doc}`python_reference`:
{class}`gotm.Simulation`, {class}`gotm.Field`, {class}`gotm.Columns`,
{class}`gotm.Column`, {class}`gotm.Config`, the turbulence library
({class}`gotm.turbulence.Turbulence`, {class}`gotm.turbulence.Turbulence3D`),
ensembles ({class}`gotm.Ensemble`), output ({mod}`gotm.output`), forcing and
observations ({mod}`gotm.input`) and the conversion of namelists
({mod}`gotm.nml2yaml`).
