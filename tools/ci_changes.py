#!/usr/bin/env python3
"""Which parts of CI a change needs: the areas touched by the changed files.

Used by the first job of the CI workflows (.github/workflows/ci.yml, gotm.yml); the
other jobs run only if their area changed. Prints the areas and, on GitHub Actions,
writes them to $GITHUB_OUTPUT as fortran/python/examples=true|false.

    python tools/ci_changes.py BASE [HEAD]       # compare two commits
    python tools/ci_changes.py --all             # everything (no usable base)

Areas, each including the ones below it:

- fortran: everything else, i.e. any file not listed below (Fortran sources,
  submodules, CMake, the workflows, environment.yml, tools/regression.py, ...): all jobs
- python: the Python package, its C interface and tests: Python tests and tutorials
- examples: the tutorials (python/examples, tools/py2ipynb.py, tools/run_examples.py)
- docs: the documentation only; the documentation job always runs

A file that is not recognised counts as fortran, so a change runs too much rather
than too little.
"""

import os
import subprocess
import sys
from fnmatch import fnmatch

EXAMPLES = ["python/examples/*", "python/gotm/notebook.py", "tools/py2ipynb.py", "tools/run_examples.py"]
PYTHON = ["python/*", "pyproject.toml"]  # after EXAMPLES
DOCS = [
    "docs/*", "ford/*", "project.md", "*.md", "doc/*",
    "tools/doc_status.py", "tools/science_doc.py", "tools/make_bibliography.py",
    "tools/release_notes.py", "tools/tests_page.py",
    "AUTHORS", "BUGS", "HISTORY", "COPYING",
]
# Checked first: e.g. a .md file under src/ counts as fortran
FORTRAN_FIRST = ["src/*", "extern/*", "include/*", "cmake/*", "CMakeLists.txt", ".github/*", "environment.yml"]


def area(path):
    if any(fnmatch(path, p) for p in FORTRAN_FIRST):
        return "fortran"
    if any(fnmatch(path, p) for p in EXAMPLES):
        return "examples"
    if any(fnmatch(path, p) for p in PYTHON):
        return "python"
    if any(fnmatch(path, p) for p in DOCS):
        return "docs"
    return "fortran"


def changed_files(base, head):
    try:
        subprocess.run(["git", "cat-file", "-e", f"{base}^{{commit}}"], check=True, capture_output=True)
    except subprocess.CalledProcessError:
        return None  # no such commit here (first push of a branch, force push)
    out = subprocess.run(["git", "diff", "--name-only", base, head], check=True, capture_output=True, text=True)
    return [line for line in out.stdout.splitlines() if line]


def main(argv):
    if len(argv) >= 2 and argv[1] != "--all" and set(argv[1]) != {"0"}:
        files = changed_files(argv[1], argv[2] if len(argv) > 2 else "HEAD")
    else:
        files = None
    if files is None:
        print("No base to compare with: everything runs")
        areas = {"fortran"}
    else:
        areas = {area(f) for f in files}
        for f in files:
            print(f"{area(f):9s} {f}")
    fortran = "fortran" in areas
    python = fortran or "python" in areas
    examples = python or "examples" in areas
    result = {"fortran": fortran, "python": python, "examples": examples}
    print(" ".join(f"{k}={str(v).lower()}" for k, v in result.items()))
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"], "a") as f:
            for k, v in result.items():
                f.write(f"{k}={str(v).lower()}\n")


if __name__ == "__main__":
    main(sys.argv)
