# Developers

Everyone, the GOTM developers included, changes GOTM the same way: in their own fork,
on a branch, and through a **public pull request** into `main` of
[gotm-model/code](https://github.com/gotm-model/code). Nobody pushes to `main`
directly. Every pull request is checked by CI and reviewed before it is merged.

The steps below use the command line; the same can be done in GitHub's web interface
or in an editor with Git support.

## 1. Fork and clone

Make a fork of [gotm-model/code](https://github.com/gotm-model/code) on GitHub
(the *Fork* button), then clone your fork with its submodules and add the GOTM
repository as `upstream`:

```sh
git clone --recurse-submodules https://github.com/<you>/code.git gotm
cd gotm
git remote add upstream https://github.com/gotm-model/code.git
```

Clone the test cases next to it:

```sh
git clone https://github.com/gotm-model/cases.git gotm-cases
```

## 2. Build

See {doc}`building`. For development the conda environment is the easiest, as it
also provides the Python tools:

```sh
conda env create -f environment.yml
conda activate gotm
cmake -S . -B build -G Ninja
cmake --build build
pip install --no-build-isolation -e .     # the Python package (editable)
```

## 3. Start a branch

Always start from the newest `main` of GOTM, one branch per feature or fix, named
`feature/<name>` or `fix/<name>`:

```sh
git fetch upstream
git switch -c fix/my-change upstream/main
```

A change that touches several repositories (e.g. code and cases) uses the same branch
name in each.

## 4. Make the change

- **One feature or one fix per pull request.** Pull requests and their commits must be
  small and self-contained: a pull request does one thing, and builds and passes the
  tests on its own. Unrelated changes (a second fix, reformatting, a clean-up seen on the
  way) go into a pull request of their own. Several small pull requests are reviewed
  faster and more reliably than one large one, and each can be reverted on its own.
- Document Fortran with FORD comments (`!!` after a declaration or a procedure
  statement), Python with docstrings, and the user guide in `docs/source`. Every
  module, procedure and argument needs a doc comment (CI checks this with
  `tools/doc_status.py --check`). What is not fully described yet is marked with
  `@todo` in the doc comment and listed on the page
  [Documentation to do](fortran/page/doc_status.html); completing these is a good
  first contribution.
- The doc comments are also the {doc}`scientific documentation <science>`: each
  chapter is an introduction (`docs/science/<chapter>.md`) followed by the doc
  comments of the files listed in `docs/science/chapters.yaml`. Write equations in
  LaTeX, numbered ones as `\begin{equation} ... \label{name} \end{equation}`, refer to
  them with `\(\eqref{name}\)`. Cite with a link to the bibliography,
  `[Burchard (2002)](../page/bibliography.html#Burchard2002)`, in the code (FORD links
  it) and `[@Key]` in the chapter introductions; the keys are those of `docs/gotm.bib`
  and `docs/gotm_pub.bib`. The LaTeX macros of the GOTM manual (`\pder`, `\mean`,
  ...) are defined in `docs/science/macros.tex`. A new source file goes into
  `chapters.yaml` as well.
- File names and the names of modules and procedures are lower case, with underscores
  between words (`gotm_kinds.F90`, `subroutine do_turbulence`), not mixed case such as
  `uvTSequation`: Fortran ignores case in names, file systems do not, and macOS and
  Windows file systems ignore it in a way that makes renames awkward. Established
  symbols keep their case, e.g. `NN` (the buoyancy frequency squared) in
  `const_NNS.F90`. Bundled third-party code (`src/util/jmfwg06`) keeps the names of its
  authors.
- Procedures are separated by a comment line of 72 columns,
  `!-----------------------------------------------------------------------`, between
  the end of one and the start of the next.
- Reals are `real(rk)` and real constants carry the kind, `1._rk`, `0.5_rk`;
  `rk` comes from the module `gotm_kinds` (`use gotm_kinds, only: rk`,
  `src/util/gotm_kinds.F90`). There are no precision macros in `cppdefs.h`.
- New behaviour gets an option, with the old behaviour as the default, unless the old
  behaviour is a bug.

## 5. Check the results

GOTM's results must not change by accident. Build the branch you started from as well,
run all test cases with both and compare them bit for bit:

```sh
git worktree add ../gotm-base upstream/main
git -C ../gotm-base submodule update --init --recursive
cmake -S ../gotm-base -B build-base -G Ninja && cmake --build build-base

python tools/regression.py run --cases ../gotm-cases --exe build-base/gotm out-base
python tools/regression.py run --cases ../gotm-cases --exe build/gotm out-new
python tools/regression.py compare out-base out-new
```

If your change alters results on purpose, that is fine, but say so in the pull request
and explain why (which cases, how much, and what is better now).

Run the Python tests as well:

```sh
GOTM_CASES=../gotm-cases GOTM_EXE=build/gotm pytest python/tests
```

and, if you changed documentation, build it (`make -C docs html`, see
`docs/Makefile`) and look at the result in `docs/_build/html`.

## 6. Commit and push to your fork

Write commit messages that say what changed and why: a short first line, then the
details:

```sh
git add -A
git commit
git push -u origin fix/my-change
```

## 7. Open a pull request

On GitHub, open a pull request from `<you>:fix/my-change` into
`gotm-model/code:main`. Describe:

- what the change does and why;
- whether results change (and which), or that the test cases are bit-identical;
- related issues (`Fixes #123`) and pull requests in other repositories (e.g. cases).

A pull request that is not finished yet can be opened as a *draft* to get early comments.

## 8. CI and review

CI builds GOTM on Linux and macOS with several compilers, runs the Python tests,
builds the documentation, and runs all test cases with your branch and with `main`,
requiring bit-identical results. A developer reviews the change. In addition, `main` is
built and tested every night with all options; the results are on the page {doc}`tests`. Answer the comments
by pushing new commits to the same branch; the pull request is updated by itself.

If `main` has moved on in the meantime, bring your branch up to date:

```sh
git fetch upstream
git rebase upstream/main
git push --force-with-lease
```

## 9. Merge

When CI passes and the review approves it, a developer merges the pull request,
normally as one commit (*squash and merge*). Afterwards delete the branch and update
your fork:

```sh
git switch main
git pull upstream main
git push origin main
git branch -d fix/my-change
```

## Documentation to do

The page [Documentation to do](fortran/page/doc_status.html) lists the Fortran files
that need documentation work: a table per file, then every `@todo` note and every
procedure that has only a one-line title. It is generated from the code with each
documentation build. Completing one of these items is a good first pull request.

## Releases

Releases are tags on `main` (`vMAJOR.MINOR.PATCH`, semantic versioning). A
maintenance branch `release/MAJOR.MINOR` is made from a release tag only when a patch
release is needed; fixes go to `main` first and are then cherry-picked
(`git cherry-pick -x`). `main` and `release/*` accept pull requests only.

The {doc}`What's new <releases>` page is written from the history: the first line of
each commit on `main` (with squash merges, the title of the pull request) since the
release before. So give a pull request a title that says what changes for the user.
Highlights for a release go into `docs/releases/vMAJOR.MINOR.PATCH.md` before it is
tagged; until then the page shows them as "in preparation".

## Reporting problems

Bugs and questions go to the [issues](https://github.com/gotm-model/code/issues) of
gotm-model/code. Please include the GOTM version (`gotm --version`), the compiler
and, if possible, a `gotm.yaml` that shows the problem.
