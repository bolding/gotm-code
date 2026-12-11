# Combined documentation: Sphinx for the Python package and the user guide, Sphinx for the
# scientific documentation (a project of its own: sources written by ../tools/science_doc.py
# into _science, configuration in science/conf.py), FORD for the Fortran code
# (../project.md). They go to _build/html, _build/html/science and _build/html/fortran, so
# all are served from one tree.
#
#   make html       all
#   make python     Sphinx only (main documentation and scientific documentation)
#   make fortran    FORD only
#   make pdf        the scientific documentation as PDF
#
# The Tests page (source/tests.md) is written from the nightly results in _nightly/
# (results.json, history.json from the branch "nightly"; see tools/nightly.sh).
# The What's new page (source/releases.md, source/whatsnew/v*.md) is written from the git history and the
# highlights in releases/ (tools/release_notes.py).
# The notebooks of the examples are made from the scripts in ../python/examples
# (tools/py2ipynb.py) into _notebooks/, for the download links of the Tutorial page.

SPHINXBUILD ?= sphinx-build
FORD        ?= ford
BUILDDIR     = _build
NIGHTLY     ?= _nightly

.PHONY: html python fortran pdf clean

html: python fortran

python:
	python ../tools/science_doc.py _science
	python ../tools/tests_page.py $(NIGHTLY)/results.json $(NIGHTLY)/history.json > source/tests.md
	python ../tools/release_notes.py source
	mkdir -p _notebooks && for f in ../python/examples/*.py; do python ../tools/py2ipynb.py $$f _notebooks/`basename $$f .py`.ipynb; done
	$(SPHINXBUILD) -b html source $(BUILDDIR)/html
	$(SPHINXBUILD) -b html -c science _science $(BUILDDIR)/html/science

fortran:
	python science/macros.py ford > ../ford/mathjax-config.js
	cd .. && python tools/doc_status.py > ford/pages/doc_status.md && $(FORD) project.md
	python ford_postprocess.py $(BUILDDIR)/html/fortran

# The scientific documentation as PDF (needs XeLaTeX and the FreeFont fonts; latexmk
# if installed):
# _build/html/gotm.pdf
pdf:
	python ../tools/science_doc.py _science
	$(SPHINXBUILD) -b latex -c science _science $(BUILDDIR)/latex
	if command -v latexmk > /dev/null; then \
	  $(MAKE) -C $(BUILDDIR)/latex all-pdf LATEXMKOPTS="-interaction=nonstopmode -halt-on-error"; \
	else \
	  cd $(BUILDDIR)/latex && for i in 1 2 3; do xelatex -interaction=nonstopmode -halt-on-error gotm.tex > /dev/null || exit 1; done; \
	fi
	mkdir -p $(BUILDDIR)/html && cp $(BUILDDIR)/latex/gotm.pdf $(BUILDDIR)/html/gotm.pdf

clean:
	rm -rf $(BUILDDIR) _science
