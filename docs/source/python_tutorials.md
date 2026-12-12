# Tutorials

Step-by-step introductions, each with code to run on one of the test cases
({doc}`cases`). Every tutorial is also available as a script and as a Jupyter
notebook, from the scripts in `python/examples`. To make the notebooks yourself from a
checkout (or from a script you changed), with the cells marked by `# %%`:

```sh
gotm-py notebook python/examples/*.py            # each .ipynb next to its script
gotm-py notebook nudge_sst.py -d ~/notebooks     # into another folder
```

A first walk through a test case
with the `gotm` executable: {doc}`tutorials/run_case`.

```{toctree}
:maxdepth: 1

tutorials/nudge_sst
tutorials/several_runs
```
