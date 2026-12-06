(sec:output)=
# Saving the results

GOTM writes its results through the output manager of
[flexout](https://github.com/BoldingBruggeman/flexout). What is written, how often, and
whether instantaneous values or averages are stored, is configured in `output.yaml` next
to `gotm.yaml`; without it, GOTM writes all variables to a NetCDF file named after the
case. Every variable that a module registers (see [[register_all_variables]]) can be
written, including those of FABM models.

NetCDF is the format of choice: it is well established and self-describing, and a large
number of programs read it, e.g. the Python packages xarray and netCDF4, and the
[NCO](https://nco.sourceforge.net) tools for manipulating NetCDF files. Output is
triggered by `do_output()` at the end of each time step (see [[gotm]]).
