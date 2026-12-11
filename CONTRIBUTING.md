# Contributing to GOTM

Every change comes in through a public pull request from a fork into `main` of
gotm-model/code. The step-by-step description is in the documentation:
[Contributing](https://gotm.net/source/developers_contributing.html) (`docs/source/developers_contributing.md`).

## Branches and releases

GOTM has **one trunk**: `main`.

- All work happens on short-lived branches named `feature/<name>` or `fix/<name>`,
  created from `main` and merged back through a pull request (squash or rebase).
  When a feature touches several repositories, use the same branch name in each.
- Releases are tags on `main` (`vMAJOR.MINOR.PATCH`, semantic versioning).
- A maintenance branch `release/MAJOR.MINOR` is created from a release tag only when
  a patch release is needed. Nothing is developed there: fixes go to `main`
  first and are cherry-picked (`git cherry-pick -x`).
- `main` and `release/*` are protected: pull requests only, CI must pass.

## One feature or fix per pull request

Pull requests and their commits must be small and self-contained: one feature or one fix
per pull request, which builds and passes the tests on its own. Anything else seen on
the way goes into a pull request of its own.

## Results must not change by accident

CI runs every case of [gotm-cases](https://github.com/gotm-model/cases) with your
branch and with its base and requires **bit-identical** output. Run the same check
locally:

```
python tools/regression.py run --cases ../gotm-cases --exe build-base/gotm out-base
python tools/regression.py run --cases ../gotm-cases --exe build/gotm out-new
python tools/regression.py compare out-base out-new
```

If a change alters results on purpose, say so in the pull request and explain why.

## Building

See the [README](README.md). The conda environment in `environment.yml` provides
the compilers, NetCDF and the Python tools.
