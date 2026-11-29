# Combined documentation: Sphinx for the Python package and the user guide,
# FORD for the Fortran code. The FORD output goes to _build/html/fortran, so
# both are served from one tree.
#
#   make html       Sphinx + FORD
#   make python     Sphinx only
#   make fortran    FORD only

SPHINXBUILD ?= sphinx-build
FORD        ?= ford
BUILDDIR     = _build

.PHONY: html python fortran clean

html: python fortran

python:
	$(SPHINXBUILD) -b html source $(BUILDDIR)/html

fortran:
	cd ../ford && $(FORD) gotm.md

clean:
	rm -rf $(BUILDDIR)
