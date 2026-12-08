# Running GOTM from Fortran

The Fortran road: the `gotm` executable, configured by a `gotm.yaml` file,
exactly as in earlier versions of GOTM. Build it as described in
{doc}`fortran_building`; it is `build/gotm` (or installed with
`cmake --install build`). A first walk through a test case: {doc}`tutorials/run_case`.

## Running a simulation

In a directory with a `gotm.yaml` file and the input files it refers to:

```sh
gotm                     # reads gotm.yaml
gotm my_setup.yaml       # reads another configuration file
```

Relative file names in the configuration are relative to the current directory.
The output files, their contents and their time steps are set in the `output`
section of `gotm.yaml` (or in an `output.yaml` file, which takes priority).

Ready-made setups are in the test cases ({ref}`get-cases`): copy a case directory
and run `gotm` in it.

## Command line options

| Option | Meaning |
|---|---|
| `-h`, `--help` | print usage information and exit |
| `-v`, `--version` | print version information |
| `<yaml_file>` | read the configuration from this file (default `gotm.yaml`) |
| `--ignore_unknown_config` | ignore unknown settings in the configuration |
| `-l`, `--list_variables` | list all variables available for output |
| `--output_id <string>` | append to output file names, before the extension |
| `--write_yaml <file>` | save the configuration (with defaults filled in) to a file |
| `--detail <level>` | settings in the saved file: `minimal`, `default` or `full` |
| `--write_schema <file>` | save the configuration schema (xml) to a file |

A new configuration with all default settings:

```sh
gotm --write_yaml gotm.yaml --detail default
```

The configuration format is version 7 (the `version:` key at the top of
`gotm.yaml`). Setups of older GOTM versions are converted with the update tool:
{doc}`updating`.

## Same results on both roads

The executable and the Python package ({doc}`python`) run the same Fortran code
for every time step; their results are bit-identical. The executable needs neither
Python nor conda.
