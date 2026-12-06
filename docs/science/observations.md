# Working with observed data in GOTM

In the context of GOTM, the term ‘observations’ should be understood
in a broad sense: it may refer to data either measured in nature or
generated artificially. The inclusion of such data into GOTM can
serve different purposes. Examples are time-series of external
pressure-gradients, which can be used to drive the model, or observed
profiles of the temperature to which model results can be relaxed.

Two different types of ‘observations’ are considered so far in GOTM:
time series of scalar data and time series of profile data. The first
type is used to introduce, for example, sea surface elevations into
the model. The latter is used to include, for example, temperature or
velocity fields.

All specifications concerning the ‘observations’ are made in `gotm.yaml`. Each
variable has a `method` that says how it is obtained: off, a constant value, or
read from a file (with a `column`, a `scale_factor` and an `offset`). Observations
can also be computed from an analytical expression, e.g. a prescribed
stratification. Some types of observations (e.g. turbulent dissipation rates) are
not used during the calculations, but are interpolated to the numerical grid to
allow an easy comparison of measured data and model results.

The input files are text files with a simple format: a time stamp followed by the
values (scalar data), or a time stamp and the number of levels followed by one
line per level (profiles). The interpolation in space and time is done by the
general input routines (the `input` module).
