# Day-to-day work

What to type in the terminal once GOTM is set up: you have the code and the test cases
({doc}`getting_code`), and have built GOTM once for the {doc}`Fortran <fortran_building>` or
the {doc}`Python <python_building>` road. The commands are run in the code directory
(`code`, with the test cases next to it in `../gotm-cases`). A summary is at the
{ref}`end of the page <cheat-sheet>`.

## Start a session

```sh
cd code
conda activate gotm          # only if you built with conda
```

Use the same setup as when the build directory was made: conda's compiler, or the
system's without conda ({ref}`mixing`).

## Get the newest code

```sh
git pull
git submodule update --init --recursive
git -C ../gotm-cases pull
```

The second line matters: `git pull` does not move the submodules (FABM, CVMix, STIM,
flexout, ...) to the commits the new code needs, and a build with old submodules can
fail or give wrong results. To let `git pull` do it, set once
`git config submodule.recurse true`.

`git status` shows a submodule as `modified` (`new commits`) when it is not at the
commit the code expects; the `submodule update` above fixes that.

## Rebuild

### Fortran

```sh
cmake --build build
```

This rebuilds what changed, also after a `git pull`; CMake configures again by itself
when a `CMakeLists.txt` changed. The executable is `build/gotm`. If you installed it
(`cmake --install build`), install again, or the `gotm` on your `PATH` stays the old one.

To change a build option, configure the same build directory again with it; the other
settings are kept:

```sh
cmake -S . -B build -DGOTM_USE_CVMIX=ON
cmake --build build
```

### Several configurations: presets

For more than one configuration, e.g. a debug build next to the normal one, or one with
all components, use the presets ({ref}`presets`). Make them once (and again after a change
of `build_config.yaml`):

```sh
python tools/configure.py --presets
cmake --list-presets
```

Then each configuration is one name, with its own build directory (`build-<name>`):

```sh
cmake --preset all-components-debug                # configure (once)
cmake --build --preset all-components-debug        # rebuild (every time)
./build-all-components-debug/gotm
```

| Preset | What |
|---|---|
| `standard` | the recommended build, in `build` (the same as `cmake -S . -B build`) |
| `standard-debug` | the same with debug checks, no optimisation: for finding errors |
| `all-components`, `all-components-debug` | with FABM, CVMix and STIM, e.g. for all test cases |
| `minimal`, `minimal-debug` | no FABM, no seagrass, no NetCDF |
| `libraries` | only the libraries, for other models |
| `standard-profiling` | optimised with `-g -pg`, for profilers |
| `python`, `python-all-components` | with the Python front end (for the package itself use `pip install`) |

`python tools/configure.py minimal debug` prints the cmake command of a combination
without a preset of its own.

### Python

```sh
pip install --no-build-isolation -e .
```

With the editable install (`-e`), a change to a Python file of the package takes effect at
once. After a change to the Fortran code (yours, or from a `git pull`), run the
`pip install` again: it rebuilds the Fortran part, in its own build directory
(`build-py/`), separate from `build`. Add the same `-C cmake.define....` options as the
first time, or the defaults are used.

Which code the package runs:

```sh
gotm-py info
```

shows the version of the Fortran code it was built from (as `git describe`, e.g.
`v6.0.0-386-g5136fe01`) and the components compiled in. If that is not the commit of
`git log -1`, run the `pip install` again.

## Run

Do not run in the test cases themselves: copy a case, or make a directory of your own
outside the code directory, and run there:

```sh
cp -r ../gotm-cases/couette ~/runs/couette
cd ~/runs/couette
gotm                          # or <code directory>/build/gotm
gotm-py run                   # the same with the Python package
```

`gotm --output_id _test` writes `couette_test.nc` instead of `couette.nc`, so that you
can keep the results of several runs. More options: {doc}`running_fortran`.

Keep your own setups outside the code directory (or in a repository of their own). After
a new GOTM version, update them with `gotm-py update` ({doc}`updating`).

## Test

After a `git pull` or a change of your own, three checks, from quick to thorough.

**The Fortran unit tests** (seconds):

```sh
cmake --build build --target gotm_tests
./build/tests/test_turbulence_columns
```

**The Python tests** (a few minutes; they run the test cases with both roads and compare
them):

```sh
pytest
```

They find the test cases in `../gotm-cases` and the executable in `build/gotm`; elsewhere,
set `GOTM_CASES` and `GOTM_EXE`. Tests whose case or executable is missing are skipped
(listed with `pytest -rs`). One file or one test only: `pytest python/tests/test_columns.py`,
`pytest -k columns`.

**All test cases, compared with an earlier build** (several minutes). Results must stay
the same unless a change is meant to alter them. Run all cases with the old executable
and with the new one, and compare the output bit for bit:

```sh
python tools/regression.py run --cases ../gotm-cases --exe build-old/gotm out-old
python tools/regression.py run --cases ../gotm-cases --exe build/gotm out-new
python tools/regression.py compare out-old out-new
```

`build-old` is a build of the commit you compare with; how to make one next to your work
with `git worktree`: {doc}`developers_contributing`, step 5. `--python` runs the cases with
the Python package instead (`python -m gotm run`), and `compare` then shows that both
roads give the same results. Cases that need a component your build lacks (e.g. STIM)
fail; leave them out with `--skip <case>`.

## Build the documentation

```sh
make -C docs html
```

and open `docs/_build/html/index.html` in a browser. This builds everything, including
the Fortran code reference (FORD), which takes a while; `make -C docs python` builds the
user guide and the scientific documentation only. The packages needed are listed in
{doc}`developers_contributing`, step 5.

## Your own changes

Work on a branch, not on `main`:

```sh
git switch -c fix/my-change
```

then build and test as above. Branches, forks and pull requests:
{doc}`developers_contributing`.

## When the build breaks

| You see | Do |
|---|---|
| `Cannot read module file 'netcdf.mod' ... created by a different version of GNU Fortran` | a build directory made with the other setup (conda or not): `rm -rf build`, configure again ({ref}`mixing`) |
| errors in FABM, CVMix, STIM or flexout files after a `git pull` | the submodules are old: `git submodule update --init --recursive` |
| a strange error that a clean build might fix | `rm -rf build` (or `build-py` for the Python package) and build again; it costs a few minutes |
| `gotm` runs, but not your change | an installed or older `gotm` comes first on the `PATH`: `which gotm`, or run `build/gotm` |
| the Python package does not see a Fortran change | `pip install --no-build-isolation -e .` again; `gotm-py info` shows what it was built from |
| GOTM stops at a setting of an older setup | update it: `gotm-py update gotm.yaml` ({doc}`updating`) |

(cheat-sheet)=

## Summary

| To | Type |
|---|---|
| get the newest code | `git pull && git submodule update --init --recursive` |
| get the newest test cases | `git -C ../gotm-cases pull` |
| rebuild the executable | `cmake --build build` |
| change a build option | `cmake -S . -B build -D<option>=ON && cmake --build build` |
| make the presets | `python tools/configure.py --presets` |
| build a preset | `cmake --preset <name>` (once), then `cmake --build --preset <name>` |
| rebuild the Python package | `pip install --no-build-isolation -e .` |
| see what the package was built from | `gotm-py info` |
| run a setup | `gotm` or `gotm-py run` in its directory |
| Fortran unit tests | `cmake --build build --target gotm_tests && ./build/tests/test_turbulence_columns` |
| Python tests | `pytest` |
| compare all cases with an earlier build | `python tools/regression.py run ...` twice, then `compare` |
| documentation | `make -C docs html` |
| start over | `rm -rf build build-py` (and `build-<preset>`) and build again |
