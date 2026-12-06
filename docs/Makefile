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
# The What's new page (source/releases.md) is written from the git history and the
# highlights in releases/ (tools/release_notes.py).

SPHINXBUILD ?= sphinx-build
FORD        ?= ford
BUILDDIR     = _build
NIGHTLY     ?= _nightly

.PHONY: html python fortran pdf clean

html: python fortran

python:
	python ../tools/science_doc.py source/science
	python ../tools/tests_page.py $(NIGHTLY)/results.json $(NIGHTLY)/history.json > source/tests.md
	python ../tools/release_notes.py > source/releases.md
	$(SPHINXBUILD) -b html source $(BUILDDIR)/html

fortran:
	python science/macros.py ford > ../ford/mathjax-config.js
	cd .. && python tools/doc_status.py > ford/pages/doc_status.md && $(FORD) project.md
	python ford_postprocess.py $(BUILDDIR)/html/fortran

# The scientific documentation as PDF (needs XeLaTeX and the FreeFont fonts; latexmk
# if installed):
# _build/html/gotm.pdf
pdf:
	python ../tools/science_doc.py source/science
	$(SPHINXBUILD) -b latex source $(BUILDDIR)/latex
	if command -v latexmk > /dev/null; then \
	  $(MAKE) -C $(BUILDDIR)/latex all-pdf LATEXMKOPTS="-interaction=nonstopmode -halt-on-error"; \
	else \
	  cd $(BUILDDIR)/latex && for i in 1 2 3; do xelatex -interaction=nonstopmode -halt-on-error gotm.tex > /dev/null || exit 1; done; \
	fi
	mkdir -p $(BUILDDIR)/html && cp $(BUILDDIR)/latex/gotm.pdf $(BUILDDIR)/html/gotm.pdf

clean:
	rm -rf $(BUILDDIR)
