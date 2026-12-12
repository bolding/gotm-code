"""gotm-py notebook: Jupyter notebooks from the example scripts (no simulation)."""

import json
from pathlib import Path

from gotm import cli, notebook

EXAMPLES = Path(__file__).resolve().parents[1] / "examples"


def test_cells():
    text = "# gotm-case: x\n\n# %% [markdown]\n# # Title\n# text\n\n# %%\nimport gotm\n\nx = 1\n"
    nb = notebook.notebook(text)
    assert nb["nbformat"] == 4
    assert [c["cell_type"] for c in nb["cells"]] == ["markdown", "code"]
    assert nb["cells"][0]["source"] == ["# Title\n", "text"]
    assert nb["cells"][1]["source"] == ["import gotm\n", "\n", "x = 1"]


def test_cli_examples(tmp_path):
    scripts = sorted(str(p) for p in EXAMPLES.glob("*.py"))
    assert cli.main(["notebook", *scripts, "-d", str(tmp_path)]) == 0
    for s in scripts:
        nb = json.loads((tmp_path / (Path(s).stem + ".ipynb")).read_text())
        assert any(c["cell_type"] == "code" for c in nb["cells"])
