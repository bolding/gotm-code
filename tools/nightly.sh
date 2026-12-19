#!/bin/bash
# Nightly test run of GOTM, published on the Tests page of the documentation.
#
#   tools/nightly.sh            # update the clones, build, test, publish the results
#
# It works in its own clones of the code and of the test cases (in $GOTM_NIGHTLY_WORK), which it
# resets to the published branches every night, so it tests what is on GitHub and never touches
# a developer's clone. The steps:
#   Build                       GOTM with all options (FABM, CVMix, STIM)
#   Unit tests                  the test programs in tests/
#   Test cases                  every case of gotm-cases runs to the end
#   Same results as last run    bit for bit against the output of the previous run
#   Python tests                pip install of the package and pytest
#   Python and Fortran          every case bit-identical with the gotm executable
#   Python tests with STIM      the package with the ice models: several columns with ice,
#                               and the Python road bit-identical with its gotm executable
# The Python package is built with the default options (as pip install gives it, and as CI
# tests it); for its tests and the comparison a default gotm executable is built as well.
# The last step installs it once more with STIM (its own gotm executable is the reference).
# tools/test_report.py turns the logs into results.json (local paths and the host name are
# removed: the page is public). The results are pushed to the branch "nightly" of the results
# repository (only results.json and history.json, no code), and the documentation workflow is
# started; it fetches that branch and builds the Tests page (tools/tests_page.py).
# If neither the code nor the cases changed since the last published run, the tests are not run
# again; the page then says "code not updated for n days".
#
# Guards: it runs only on $GOTM_NIGHTLY_HOST, so the same cron entry can exist on other machines.
#
# Each tested run's logs and results are kept in $GOTM_NIGHTLY_WORK/archive/<YYYY-MM-DD_HHMM>;
# the archive, history.json and the log nightly.log keep every run of the last 31 days and of
# older runs the newest of each month (the log: 31 days only); tools/test_report.py prune.
#
# For cron, e.g. every night at 02:00 (crontab -e), with the log in the work folder:
#   0 2 * * * /path/to/work/code/tools/nightly.sh >> /path/to/work/nightly.log 2>&1
#
# Settings: environment variables, or the file ~/.config/gotm-nightly.env (read first).
#   GOTM_NIGHTLY_HOST     the machine the nightly run belongs to          (default: orca)
#   GOTM_NIGHTLY_ANY_HOST=1   run on any machine (for a manual test)
#   GOTM_NIGHTLY_WORK     clones, build and logs                (default: ~/.cache/gotm-nightly)
#   GOTM_REPO, GOTM_BRANCH            code to test   (default: gotm-model/gotm, main)
#   GOTM_CASES_REPO, GOTM_CASES_BRANCH  test cases   (default: gotm-model/cases, master)
#   GOTM_RESULTS_REPO     where the branch "nightly" is pushed (default: git@github.com:gotm-model/gotm.git)
#   GOTM_DOCS_REPO, GOTM_DOCS_REF   documentation workflow to start (default: gotm-model/gotm, main)
#   GOTM_CONDA_ENV        conda environment, made from environment.yml if missing (default: gotm-nightly)
#   GOTM_CONDA_SH         conda's profile script        (default: found under ~/miniconda3, ...)
#   NO_PUSH=1             write results.json, but do not push it or start the documentation build
#   FORCE=1               run the tests even if nothing has changed
set -u
{  # the whole script is read before it runs: the update of the clones may change this file
export LC_ALL=C   # e.g. "." as decimal separator in the timings

[ -f "$HOME/.config/gotm-nightly.env" ] && source "$HOME/.config/gotm-nightly.env"
NIGHTLY_HOST="${GOTM_NIGHTLY_HOST:-orca}"
if [ "$(hostname -s)" != "$NIGHTLY_HOST" ] && [ -z "${GOTM_NIGHTLY_ANY_HOST:-}" ]; then
  echo "nightly.sh runs on $NIGHTLY_HOST only (this is $(hostname -s)); GOTM_NIGHTLY_ANY_HOST=1 runs it here"
  exit 0
fi
WORK="${GOTM_NIGHTLY_WORK:-${XDG_CACHE_HOME:-$HOME/.cache}/gotm-nightly}"
REPO="${GOTM_REPO:-https://github.com/gotm-model/gotm.git}"
BRANCH="${GOTM_BRANCH:-main}"
CASES_REPO="${GOTM_CASES_REPO:-https://github.com/gotm-model/cases.git}"
CASES_BRANCH="${GOTM_CASES_BRANCH:-master}"
RESULTS_REPO="${GOTM_RESULTS_REPO:-git@github.com:gotm-model/gotm.git}"
DOCS_REPO="${GOTM_DOCS_REPO:-gotm-model/gotm}"
DOCS_REF="${GOTM_DOCS_REF:-main}"
ENV_NAME="${GOTM_CONDA_ENV:-gotm-nightly}"
mkdir -p "$WORK"
exec 9>"$WORK/lock"
flock -n 9 || { echo "$(date -u) another nightly run is still going"; exit 0; }
echo "=== $(date -u '+%Y-%m-%d %H:%M UTC') nightly run"

# the clones, reset to the published branches
sync() {  # sync <url> <branch> <dir>
  if [ ! -d "$3/.git" ]; then
    git clone -q --branch "$2" "$1" "$3" || return 1
  else
    git -C "$3" remote set-url origin "$1"
    git -C "$3" fetch -q origin "$2" || return 1
    git -C "$3" checkout -q -f -B "$2" FETCH_HEAD || return 1
    git -C "$3" clean -qfdx -e build/ || return 1
  fi
  git -C "$3" submodule -q sync --recursive && git -C "$3" submodule -q update --init --recursive --force
}
CODE="$WORK/code"; CASES="$WORK/gotm-cases"; RESULTS="$WORK/results"
sync "$REPO" "$BRANCH" "$CODE" || { echo "could not update the code clone"; exit 1; }
sync "$CASES_REPO" "$CASES_BRANCH" "$CASES" || { echo "could not update the cases clone"; exit 1; }
REPORT="python3 $CODE/tools/test_report.py"

# the published results (branch "nightly"), to compare and to add to
if [ -z "${NO_PUSH:-}" ]; then
  if [ ! -d "$RESULTS/.git" ]; then
    git clone -q "$RESULTS_REPO" "$RESULTS" 2>/dev/null || { mkdir -p "$RESULTS"; git -C "$RESULTS" init -q; git -C "$RESULTS" remote add origin "$RESULTS_REPO"; }
  fi
  git -C "$RESULTS" remote set-url origin "$RESULTS_REPO"
  if git -C "$RESULTS" fetch -q origin nightly 2>/dev/null; then
    git -C "$RESULTS" checkout -q -B nightly FETCH_HEAD
  else
    git -C "$RESULTS" checkout -q --orphan nightly 2>/dev/null; git -C "$RESULTS" rm -rqf . 2>/dev/null
  fi
else
  mkdir -p "$RESULTS"
fi
LAST="$RESULTS/results.json"
RUN="$WORK/run"
if [ -z "${FORCE:-}" ] && [ -f "$LAST" ] && $REPORT unchanged "$LAST" --repos "$CODE" "$CASES"; then
  $REPORT mark-unchanged "$LAST" "$WORK/results.json" --repos "$CODE" "$CASES" || exit 1
  SKIPPED=1
else

# conda (cron has no conda in its environment)
for c in "${GOTM_CONDA_SH:-}" "$HOME/miniconda3/etc/profile.d/conda.sh" "$HOME/miniforge3/etc/profile.d/conda.sh" \
         "$HOME/anaconda3/etc/profile.d/conda.sh" /opt/conda/etc/profile.d/conda.sh; do
  [ -n "$c" ] && [ -f "$c" ] && { source "$c"; break; }
done
command -v conda >/dev/null || { echo "no conda found (set GOTM_CONDA_SH)"; exit 1; }
if ! conda activate "$ENV_NAME" 2>/dev/null; then
  echo "creating the conda environment $ENV_NAME from environment.yml"
  conda env create -q -n "$ENV_NAME" -f "$CODE/environment.yml" > "$WORK/conda.log" 2>&1 || { echo "conda env create failed: $WORK/conda.log"; exit 1; }
  conda activate "$ENV_NAME" || exit 1
fi
export FC=gfortran

rm -rf "$RUN"; mkdir -p "$RUN"
: > "$RUN/steps.tsv"
step() {  # step <name> <log> <command...>: run, record exit code and time
  local name=$1 log=$2; shift 2
  local t0=$EPOCHREALTIME
  ( "$@" ) > "$RUN/$log" 2>&1
  local rc=$?
  printf '%s\t%s\t%s\t%.1f\n' "$name" "$log" "$rc" "$(awk "BEGIN{print $EPOCHREALTIME - $t0}")" >> "$RUN/steps.tsv"
  echo "  $name: exit code $rc"
  return $rc
}
skip() { printf '%s\t%s\tskip\t0\n' "$1" "" >> "$RUN/steps.tsv"; echo "  $1: skipped ($2)"; }
cd "$CODE"
build() {
  cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_Fortran_COMPILER=gfortran \
        -DGOTM_USE_FABM=ON -DGOTM_USE_CVMIX=ON -DGOTM_USE_STIM=ON &&
  cmake --build build --parallel && gfortran --version | head -1
}
unit() {
  cmake --build build --target gotm_tests || return 1
  ctest --test-dir build --output-on-failure
}
cases() { python tools/regression.py run --cases "$CASES" --exe build/gotm --report "$RUN/cases.json" "$RUN/out-fortran"; }
previous() { python tools/regression.py compare "$WORK/out-last" "$RUN/out-fortran" --report "$RUN/previous.json"; }
pytests() {
  cmake -S . -B build/default -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_Fortran_COMPILER=gfortran &&
  cmake --build build/default --parallel || return 1
  pip install --no-build-isolation -q . -Ccmake.define.CMAKE_Fortran_COMPILER=gfortran \
      -Ccmake.define.GOTM_USE_STIM=OFF -Ccmake.define.GOTM_USE_CVMIX=OFF || return 1   # explicit: the build cache is kept
  GOTM_CASES="$CASES" GOTM_EXE="$CODE/build/default/gotm" timeout 3600 python -m pytest -v python/tests
}
pystim() {
  pip install --no-build-isolation -q . -Ccmake.define.CMAKE_Fortran_COMPILER=gfortran \
      -Ccmake.define.GOTM_USE_STIM=ON -Ccmake.define.GOTM_USE_CVMIX=OFF || return 1
  GOTM_CASES="$CASES" GOTM_EXE="$(command -v gotm)" timeout 3600 \
      python -m pytest -v python/tests/test_columns.py python/tests/test_python_road.py
}
pyfortran() {  # resolute needs STIM, which the default build does not include
  python tools/regression.py run --cases "$CASES" --exe build/default/gotm --skip resolute "$RUN/out-default" &&
  python tools/regression.py run --cases "$CASES" --python --skip resolute --report "$RUN/python.json" "$RUN/out-python" &&
  python tools/regression.py compare "$RUN/out-default" "$RUN/out-python" --report "$RUN/pyfortran.json"
}

if step "Build" build.log build; then
  step "Unit tests" unit.log unit
  cases_ok=true
  step "Test cases" cases.log cases || cases_ok=false
  if [ -f "$WORK/out-last/commit" ]; then
    step "Same results as the previous run" previous.log previous
    cp "$WORK/out-last/commit" "$RUN/previous_commit"
  else
    skip "Same results as the previous run" "no previous run"
  fi
  if step "Python tests" python.log pytests; then
    step "Python and Fortran bit-identical" pyfortran.log pyfortran
  else
    skip "Python and Fortran bit-identical" "the Python package did not install or its tests failed"
  fi
  step "Python tests with STIM" python-stim.log pystim
  # this run's output becomes the reference of the next run, if all cases ran through
  # (output of failed cases would hide a regression from the next run)
  if $cases_ok; then
    rm -rf "$WORK/out-last"; mv "$RUN/out-fortran" "$WORK/out-last"
    git -C "$CODE" rev-parse --short HEAD > "$WORK/out-last/commit"
  else
    echo "  the reference of the next run stays: test cases failed"
  fi
else
  for s in "Unit tests" "Test cases" "Same results as the previous run" "Python tests" "Python and Fortran bit-identical" "Python tests with STIM"; do
    skip "$s" "the build failed"
  done
fi
python --version > "$RUN/python_version" 2>&1
conda deactivate
$REPORT collect "$RUN" "$WORK/results.json" --repos "$CODE" "$CASES" || exit 1
# keep this run's logs and results (not its output)
ARCHIVE="$WORK/archive/$(date -u +%Y-%m-%d_%H%M)"
mkdir -p "$ARCHIVE"
cp "$RUN"/*.log "$RUN"/*.json "$RUN"/steps.tsv "$RUN"/python_version "$RUN"/previous_commit "$WORK/results.json" "$ARCHIVE"/ 2>/dev/null
fi
$REPORT prune "$WORK/archive" 2>/dev/null || true
$REPORT prune-log "$WORK/nightly.log" || true

cp "$WORK/results.json" "$RESULTS/results.json"
$REPORT history "$RESULTS/results.json" "$RESULTS/history.json" ${SKIPPED:+--unchanged-run} || exit 1
summary=$(python3 -c "import json;r=json.load(open('$RESULTS/results.json'));s=r['summary'];print(f\"code not updated for {r['unchanged_days']} days\" if '${SKIPPED:-}' else f\"{s['passed']} passed, {s['failed']} failed\")")
echo "result: $summary"
if [ -z "${NO_PUSH:-}" ]; then
  git -C "$RESULTS" add results.json history.json
  git -C "$RESULTS" -c user.name="GOTM nightly" -c user.email="nightly@gotm.net" commit -q -m "Tests $(date -u +%Y-%m-%d): $summary" &&
  git -C "$RESULTS" push -q origin nightly && echo "results pushed" || { echo "push failed"; exit 1; }
  if command -v gh >/dev/null && gh workflow run docs.yml -R "$DOCS_REPO" --ref "$DOCS_REF" 2>/dev/null; then
    echo "documentation build started ($DOCS_REPO, $DOCS_REF)"
  else
    echo "documentation build not started (gh missing or not logged in); the daily scheduled build picks the results up"
  fi
fi
exit 0
}
