# Roadmap

Where GOTM is heading. For what has been released, see {doc}`releases`.

## GOTM 7.0 (in preparation)

The status of each part is on the {doc}`What's new <releases>` page.

GOTM 7 brings the Python package, a new build system and new documentation, and
releases the model changes made on the main line since GOTM 6.0 (TEOS-10, the k-ω model,
KPP through CVMix, YAML only, ...). The GOTM 7 work itself keeps the results of that main
line, apart from documented fixes.

- **Python package** ({doc}`python`): run the same Fortran code stage by stage
  from Python, with components acting between the stages; results bit-identical
  with the `gotm` executable. Ensembles in parallel processes, several columns in
  one process, and the turbulence library for 3D host models.
- **Build**: CMake throughout, Python package with scikit-build-core, conda and
  system-tools builds, `cmake --install` into a self-contained tree.
- **Code**: proper Fortran kinds instead of the `REALTYPE` macro, and every real
  literal with its kind (small changes of results at round-off level). A bug fix
  in the Kondo air-sea fluxes.
- **Documentation**: this site, with the scientific documentation as an HTML and
  PDF manual, the Fortran and Python code reference, tutorials, the test cases,
  publications and nightly test results.
- **Development**: changes only through pull requests into `main`, one feature or
  fix per pull request, each checked against the test cases (see {doc}`developers`).

## GOTM 8

GOTM 8 is developed in topic branches next to GOTM 7; each is merged after GOTM 7.0 is
released. Status as of 2026-12-11 (<em>on branch</em>: implemented and tested on its
branch, not merged yet).

<table class="gotm-status">
<thead><tr><th class="gotm-num">#</th><th>Feature</th><th>Status</th><th>Notes</th></tr></thead>
<tbody>
<tr><th colspan="4">Components</th></tr>
<tr><td class="gotm-num">1</td><td>Components: physics and other parts as libraries of their own (own repository, maintainers, tests and a real example, described by a <code>component.yaml</code>), shared with MBW; a manual and a template for writing one</td><td class="gotm-st"><span class="progress">in progress</span></td><td>air-sea, mass flux and FABM coupling are the first</td></tr>
<tr><td class="gotm-num">2</td><td>External components fetched at build time from one shared list</td><td class="gotm-st"><span class="progress">in progress</span></td><td>replaces most submodules</td></tr>
<tr><th colspan="4">Physics</th></tr>
<tr><td class="gotm-num">3</td><td>Air-sea fluxes: constant transfer coefficients and the bulk algorithms COARE 3.0, COARE 3.6, ECMWF and NCAR from AeroBulk, next to Kondo and Fairall</td><td class="gotm-st"><span class="progress">in progress</span></td><td>air-sea as a component of its own</td></tr>
<tr><td class="gotm-num">4</td><td>Mass flux (EDMF) for convection, as a separate library feeding the turbulence closure</td><td class="gotm-st"><span class="progress">in progress</span></td><td>matches pull request #82 on the free convection case</td></tr>
<tr><td class="gotm-num">5</td><td>FABM 3 for the biogeochemical models</td><td class="gotm-st"><span class="progress">in progress</span></td><td>host interface unfinished</td></tr>
<tr><td class="gotm-num">6</td><td>Turbulence as a library of its own for 3D models, columns of different depths</td><td class="gotm-st"><span class="open">planned</span></td><td>the Python side exists in 7</td></tr>
<tr><td class="gotm-num">7</td><td>Mixed precision: the precision of each component chosen at build time</td><td class="gotm-st"><span class="open">planned</span></td><td>needs the kinds of 7</td></tr>
<tr><th colspan="4">Input, configuration and build</th></tr>
<tr><td class="gotm-num">8</td><td>Forcing directly from NetCDF (cf-input), text and NetCDF mixed per input</td><td class="gotm-st"><span class="done">on branch</span></td><td></td></tr>
<tr><td class="gotm-num">9</td><td>Data folders: <code>data:</code> section, <code>$name</code> in file names, <code>--data</code></td><td class="gotm-st"><span class="done">on branch</span></td><td></td></tr>
<tr><td class="gotm-num">10</td><td>ISO 8601 times (<code>2005-01-01T00:00:00</code>)</td><td class="gotm-st"><span class="done">on branch</span></td><td>both roads</td></tr>
<tr><td class="gotm-num">11</td><td>Named build configurations and CMake presets</td><td class="gotm-st"><span class="done">on branch</span></td><td></td></tr>
<tr><td class="gotm-num">12</td><td>Profiler: time of each stage of a run (<code>gotm --profile</code>)</td><td class="gotm-st"><span class="done">on branch</span></td><td></td></tr>
<tr><td class="gotm-num">13</td><td>Remove the remaining namelist readers</td><td class="gotm-st"><span class="open">planned</span></td><td></td></tr>
<tr><th colspan="4">Several columns, coupling, data assimilation</th></tr>
<tr><td class="gotm-num">14</td><td>FABM, CVMix and restart files in <code>gotm.Columns</code></td><td class="gotm-st"><span class="open">planned</span></td><td>ice works in 7</td></tr>
<tr><td class="gotm-num">15</td><td>Several columns from Fortran; GOTM as an installed library for coupled systems</td><td class="gotm-st"><span class="open">planned</span></td><td></td></tr>
<tr><td class="gotm-num">16</td><td>Data assimilation with ensemble filters on top of the Python package</td><td class="gotm-st"><span class="open">planned</span></td><td></td></tr>
<tr><th colspan="4">Tests</th></tr>
<tr><td class="gotm-num">17</td><td>Test cases that need GOTM 8 (free convection, North Sea with ERA5 forcing)</td><td class="gotm-st"><span class="progress">in progress</span></td><td>with reference output for 8</td></tr>
<tr><td class="gotm-num">18</td><td>All topic branches together pass the tests</td><td class="gotm-st"><span class="progress">in progress</span></td><td>one columns test differs</td></tr>
</tbody>
</table>

Ideas and comments are welcome as [issues](https://github.com/gotm-model/code/issues)
or discussions on GitHub.
