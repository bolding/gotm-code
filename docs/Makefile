# Combined documentation: Sphinx for the Python package and the user guide,
# FORD for the Fortran code (../project.md). The FORD output goes to _build/html/fortran, so
# both are served from one tree.
#
#   make html       Sphinx + FORD
#   make python     Sphinx only
#   make fortran    FORD only
#
# The Tests page (source/tests.md) is written from the nightly results in _nightly/
# (results.json, history.json from the branch "nightly"; see tools/nightly.sh).

SPHINXBUILD ?= sphinx-build
FORD        ?= ford
BUILDDIR     = _build
NIGHTLY     ?= _nightly

.PHONY: html python fortran clean

html: python fortran

python:
	python ../tools/tests_page.py $(NIGHTLY)/results.json $(NIGHTLY)/history.json > source/tests.md
	$(SPHINXBUILD) -b html source $(BUILDDIR)/html

fortran:
	cd .. && python tools/doc_status.py > ford/pages/doc_status.md && $(FORD) project.md
	python ford_postprocess.py $(BUILDDIR)/html/fortran

clean:
	rm -rf $(BUILDDIR)
