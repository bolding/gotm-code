# Combined documentation: Sphinx for the Python package and the user guide,
# FORD for the Fortran code (../project.md). The FORD output goes to _build/html/fortran, so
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
	cd .. && python tools/doc_status.py > ford/pages/doc_status.md && $(FORD) project.md
	python ford_authors.py $(BUILDDIR)/html/fortran/index.html

clean:
	rm -rf $(BUILDDIR)
