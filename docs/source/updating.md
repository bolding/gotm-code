# Updating your setups

A GOTM setup is a `gotm.yaml` file with its input files. Its format has a version
number, the `version:` setting at the top: GOTM 7 reads version 7. Setups of older
GOTM versions (GOTM 5 has no `version` setting, GOTM 6 has `version: 6`) are converted
by an update tool, which moves renamed settings to their new place and converts
changed options. The input files stay as they are.

## How to update

With the Python package ({doc}`python_building`):

```sh
gotm-py update gotm.yaml                       # in place
gotm-py update old/gotm.yaml --out gotm.yaml   # keep the old file
gotm-py update */gotm.yaml                     # several setups at once
```

Without the Python package, the same tool runs from the source code; it needs only
Python with PyYAML:

```sh
python code/scripts/python/update_setup.py gotm.yaml
```

Keep a copy of the old file (or use `--out`), so that you can compare.

## With comments and defaults

The updated file contains your settings only, without the comments that GOTM writes
next to each setting. To get those, and every setting with its default, let a GOTM
executable rewrite the file:

```sh
gotm-py update gotm.yaml --gotm gotm                     # the gotm on your PATH
gotm-py update gotm.yaml --gotm gotm --detail full       # all settings
```

The executable writes only the settings of the components it was built with. If
your setup uses one it lacks (e.g. CVMix or STIM, see the build options in
{doc}`fortran_building`), those settings would be lost: the tool then stops, lists
them and leaves the file alone. Use an executable built with these components, or
leave out `--gotm`.

## Check the result

- Lines marked `CHECK` name settings that could not be converted automatically, e.g.
  a method that no longer exists. Change them by hand.
- Run the setup: GOTM stops with a clear message at any setting it does not know or
  any value it does not accept.
- Compare the results with those of the old GOTM version. Results may differ
  somewhat between versions: see {doc}`releases` for what changed.

## What the tool changes

| From | Changes |
|---|---|
| GOTM 5 | the analytical temperature and salinity profiles become `constant_value` and `two_layer`; `surface/meteo` is `surface`, `surface/waves` is `waves`, `stokes_drift` is `waves/stokes_drift`; tidal settings of `mimic_3d` in `tidal` sections; the internal pressure (plume) settings; integer methods of the shortwave and longwave radiation become names |
| GOTM 6 | `mimic_3d/int_press` is `mimic_3d/int_pressure` (gradients in their own section); `eq_state` is `equation_of_state`, with the TEOS-10 methods (`full_teos-10`, `linear_teos-10`, `linear_custom`) and `rho0` from `physical_constants/rho_0` |
| any | changes made while the version stayed 7 (2023-2024): `dtr0`, `dsr0` of the linear equation of state become `alpha` = -dtr0/rho0 and `beta` = dsr0/rho0; the `buoyancy` section and the ISPRAMIX stability functions (`eifler_schrimpf`) are gone; CVMix's `surface_layer/kpp` settings are in `surface_layer`; the ice model `none` is `no_ice`; an output `source: *` is `source: /*` |

The tool has been checked on the test cases of GOTM 5 and 6: after the update, GOTM 7
accepts all of them except one that uses the removed `eifler_schrimpf` method.
