# Day-to-day work

What to type in the terminal once GOTM is set up: you have the code and the test cases
({doc}`getting_code`), and have built GOTM once for the {doc}`Fortran <fortran_building>` or
the {doc}`Python <python_building>` road. The commands are run in the code directory
(`code`, with the test cases next to it in `../gotm-cases`). A summary is at the
{ref}`end of the page <cheat-sheet>`.

Boxes like the one below are for developers, who change GOTM itself; users can skip them.

## Start a session

```sh
cd code
conda activate gotm          # only if you built with conda
```

Use the same setup as when the build directory was made: conda's compiler, or the
system's without conda ({ref}`mixing`).

````{admonition} For developers
:class: gotm-dev

Your clone is of your own fork (`origin`), with GOTM as `upstream`
({doc}`developers_contributing`, step 1). Once per clone:

```sh
tools/install_hooks.sh                  # checks the configuration format before each push
git config submodule.recurse true       # git pull/switch also move the submodules
```
````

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

````{admonition} For developers
:class: gotm-dev

Never work on `main`. Your fork's `main` follows GOTM's:

```sh
git switch main
git pull upstream main
git push origin main
```

Bring your branch up to date with GOTM's `main` (rebase, not merge):

```sh
git switch fix/my-change
git fetch upstream
git rebase upstream/main
git push --force-with-lease
```

A changed submodule pin is a change of its own: its own commit, and its own pull request
(CI runs the regression for it).
````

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
all add-ons, use the presets ({ref}`presets`, in `CMakePresets.json`):

```sh
cmake --list-presets
```

Then each configuration is one name, with its own build directory (`build/<name>`):

```sh
cmake --preset all-addons-debug                # configure (once)
cmake --build --preset all-addons-debug        # rebuild (every time)
./build/all-addons-debug/gotm
```

| Preset | What |
|---|---|
| `standard` | the recommended build, in `build/standard` (the same as `cmake -S . -B build`, which builds in `build`) |
| `standard-debug` | the same with `-g` and no optimisation: for a debugger |
| `all-addons`, `all-addons-debug` | with FABM, CVMix and STIM, e.g. for all test cases |
| `minimal`, `minimal-debug` | no FABM, no seagrass, no NetCDF |
| `libraries` | only the libraries, for other models |
| `standard-profiling` | optimised with `-g -pg`, for profilers |
| `python`, `python-all-addons` | with the Python front end (for the package itself use `pip install`) |

`python tools/configure.py minimal debug` prints the cmake command of a combination
without a preset of its own.

````{admonition} For developers
:class: gotm-dev

Keep the builds that CI checks working, not only `build`:

```sh
cmake --preset libraries && cmake --build --preset libraries    # GOTM_BUILD_LIBRARIES_ONLY
cmake --preset all-addons && cmake --build --preset all-addons
```

A Debug build adds no run-time checks of its own. For gfortran's checks (array bounds,
floating-point exceptions), use a build directory of its own:

```sh
python tools/configure.py standard debug -B build/check --run \
    -D "CMAKE_Fortran_FLAGS=-fcheck=all -ffpe-trap=invalid,zero,overflow -fbacktrace"
cmake --build build/check
```
````

### Clean builds and fresh builds

To build everything again, without configuring again (the options are kept):

```sh
cmake --build build --target clean          # remove what the build made
cmake --build build --clean-first           # clean, then build
cmake --build --preset standard --clean-first
```

To start over completely, also forgetting the options and the compiler that were chosen
(the cache, `CMakeCache.txt`):

```sh
cmake --fresh --preset standard             # CMake 3.24 or newer
rm -rf build/standard                       # or remove the build directory
```

CMake has no command that removes a build directory; as all builds are in `build/`,
`rm -rf build/<name>` is the way.

### Python

```sh
pip install --no-build-isolation -e .
```

With the editable install (`-e`), a change to a Python file of the package takes effect at
once. After a change to the Fortran code (yours, or from a `git pull`), run the
`pip install` again: it rebuilds the Fortran part, in its own build directory
(`build/py/`), separate from the others. Add the same `-C cmake.define....` options as the
first time, or the defaults are used.

Which code the package runs:

```sh
gotm-py info
```

shows the version of the Fortran code it was built from (as `git describe`, e.g.
`v6.0.0-386-g5136fe01`) and the add-ons compiled in. If that is not the commit of
`git log -1`, run the `pip install` again.

````{admonition} For developers
:class: gotm-dev

After a change to the Fortran code, rebuild both roads, `cmake --build build` and the
`pip install`: the tests compare them. A change to the C interface (`python/*.F90`) or to
`_gotm.pyx` also needs the `pip install`.
````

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
say where: `pytest --cases /path/to/gotm-cases --exe build/standard/gotm`, or set
`GOTM_CASES` and `GOTM_EXE`, or, for the cases, once per clone
`git config gotm.cases /path/to/gotm-cases`. The tools (`tools/regression.py`,
`tools/run_examples.py`, `tools/config_check.py`, `tools/update_cases.py`) look for the
cases in the same places, and all take `--cases`. Tests whose case or executable is missing are skipped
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
roads give the same results. Cases that need an add-on your build lacks (e.g. STIM)
fail; leave them out with `--skip <case>`.

````{admonition} For developers
:class: gotm-dev

Before every push of a change to the code:

```sh
# once: a build of the commit you compare with, next to your work
git worktree add ../gotm-base upstream/main
git -C ../gotm-base submodule update --init --recursive
cmake -S ../gotm-base -B build-base -G Ninja

# each time: update the base, rebuild both, compare all cases bit for bit
git -C ../gotm-base checkout --detach upstream/main
cmake --build build-base && cmake --build build
python tools/regression.py run --cases ../gotm-cases --exe build-base/gotm out-base
python tools/regression.py run --cases ../gotm-cases --exe build/gotm out-new
python tools/regression.py compare out-base out-new
python tools/regression.py run --cases ../gotm-cases --python out-py
python tools/regression.py compare out-new out-py          # both roads the same
```

Results must stay bit-identical unless the change is meant to alter them; then say which
cases change, how much and why in the pull request. Also run what CI runs:

```sh
pytest                                                  # the Python tests
python tools/run_examples.py --cases ../gotm-cases      # the tutorials
python tools/doc_status.py --check                      # every doc comment present
```

A change that renames, moves or removes a setting of `gotm.yaml` needs a step in
`python/gotm/update.py` and converted test cases (`tools/update_cases.py`); the pre-push
hook checks this ({doc}`developers_contributing`, step 4).
````

## Build the documentation

```sh
make -C docs html
```

and open `docs/_build/html/index.html` in a browser. This builds everything, including
the Fortran code reference (FORD), which takes a while; `make -C docs python` builds the
user guide and the scientific documentation only. The packages needed are listed in
{doc}`developers_contributing`, step 5.

````{admonition} For developers
:class: gotm-dev

Every Fortran module, procedure and argument needs a FORD doc comment (`!!`), every public
Python function a docstring; `python tools/doc_status.py --check` lists what is missing,
and CI fails on it. A new Fortran file that belongs to a chapter of the scientific
documentation goes into `docs/science/chapters.yaml`. A new tutorial is a script in
`python/examples` with a page in `docs/source/tutorials`.
````

## Your own changes

Work on a branch, not on `main`:

```sh
git switch -c fix/my-change
```

then build and test as above. Branches, forks and pull requests:
{doc}`developers_contributing`.

````{admonition} For developers
:class: gotm-dev

```sh
git switch -c fix/my-change upstream/main    # feature/<name> or fix/<name>
# ... edit, build, test ...
git add -A && git commit
git push -u origin fix/my-change             # to your fork
```

Then open a pull request into `gotm-model/gotm:main` on GitHub. One feature or fix per
pull request, small and self-contained; a change that needs new test cases uses a branch
of the same name in gotm-cases. CI runs the jobs the change needs; after review, the pull
request is merged as one commit. Afterwards: update your `main` (above) and
`git branch -d fix/my-change`.
````

## When the build breaks

| You see | Do |
|---|---|
| `Cannot read module file 'netcdf.mod' ... created by a different version of GNU Fortran` | a build directory made with the other setup (conda or not): `rm -rf build`, configure again ({ref}`mixing`) |
| errors in FABM, CVMix, STIM or flexout files after a `git pull` | the submodules are old: `git submodule update --init --recursive` |
| a strange error that a clean build might fix | remove that build (`build/<preset>`, `build/py` for the Python package, or all of `build`) and build again; it costs a few minutes |
| `gotm` runs, but not your change | an installed or older `gotm` comes first on the `PATH`: `which gotm`, or run `build/gotm` |
| the Python package does not see a Fortran change | `pip install --no-build-isolation -e .` again; `gotm-py info` shows what it was built from |
| GOTM stops at a setting of an older setup | update it: `gotm-py update gotm.yaml` ({doc}`updating`) |

````{admonition} For developers
:class: gotm-dev

| You see | Do |
|---|---|
| the pre-push hook refuses the push | a setting changed without a step in `update.py`, or a test case is not up to date: see its message; skip once with `git push --no-verify` |
| `regression.py compare` reports differences you did not intend | `compare` lists the variables that differ per file (`--max-report N` for more than 10); `--case <name>` compares one case only |
| CI fails on `doc_status` | `python tools/doc_status.py --check` locally, add the missing doc comments |
````

(cheat-sheet)=

## Summary

| To | Type |
|---|---|
| get the newest code | `git pull && git submodule update --init --recursive` |
| get the newest test cases | `git -C ../gotm-cases pull` |
| rebuild the executable | `cmake --build build` |
| change a build option | `cmake -S . -B build -D<option>=ON && cmake --build build` |
| presets in another build folder | `python tools/configure.py --user-presets --build-root DIR`, then `cmake --preset <name>-local` |
| after a change of `build_config.yaml` | `python tools/configure.py --presets`, commit `CMakePresets.json` too |
| the Python package from a build | `cmake --build --preset <name> --target pip_install` |
| build a preset | `cmake --preset <name>` (once), then `cmake --build --preset <name>` |
| build again from scratch | `cmake --build build --clean-first`; also the options: `cmake --fresh --preset <name>` |
| rebuild the Python package | `pip install --no-build-isolation -e .` |
| see what the package was built from | `gotm-py info` |
| run a setup | `gotm` or `gotm-py run` in its directory |
| Fortran unit tests | `cmake --build build --target gotm_tests && ./build/tests/test_turbulence_columns` |
| Python tests | `pytest` |
| compare all cases with an earlier build | `python tools/regression.py run ...` twice, then `compare` |
| documentation | `make -C docs html` |
| start over | `rm -rf build` (every build, the Python one and the fetched sources) and build again |
