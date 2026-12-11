#!/usr/bin/env python3
"""The "What's done and what's planned" pages from the git history and the highlights in docs/releases/.

    python tools/release_notes.py docs/source

writes

- docs/source/releases.md: a table of the releases, newest first (version, status or
  date, summary), each linking to its page; older releases: GitHub;
- docs/source/whatsnew/vMAJOR.MINOR.PATCH.md, one page per release: the highlights
  written by hand (docs/releases/<tag>.md) and the first line of every commit on main
  since the previous release (with a link to the pull request when the subject ends with
  "(#123)", as squash merges do, and to the commit).

A highlights file for a tag that does not exist yet is a release "in preparation"; the
commits since the latest tag go to the newest of them (or to "Unreleased" when there is
none). The summary in the table is the first line of the highlights file, as
<!-- summary: ... -->. Pages a release links to (e.g. docs/source/whatsnew/v7/) are
written by hand.

The repository for the links is $GOTM_REPO (default gotm-model/code). Needs the tags and
the history (actions/checkout with fetch-depth: 0); without them only the highlights.
"""
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NOTES = ROOT / "docs" / "releases"
REPO = os.environ.get("GOTM_REPO", "gotm-model/code")
FIRST = (6, 0, 0)        # older releases: GitHub
MAIN = (7, 0, 0)         # releases on main (6.0.x: on a release branch)
MAX = 100                # characters of a subject


def git(*args):
    r = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ""


def version(tag):
    m = re.fullmatch(r"v(\d+)\.(\d+)\.(\d+)", tag)
    return tuple(int(x) for x in m.groups()) if m else None


def commits(rev_range):
    out = git("log", "--first-parent", "--no-merges", "--format=%h%x09%s", rev_range)
    items = []
    for line in out.splitlines():
        sha, subject = line.split("\t", 1)
        pr = re.search(r"\s*\(#(\d+)\)$", subject)
        if pr:
            subject = subject[:pr.start()]
        if len(subject) > MAX:
            subject = subject[:MAX - 1].rstrip() + "…"
        subject = subject.replace("*", r"\*").replace("_", r"\_").replace("`", r"\`")
        links = [f"[{sha}](https://github.com/{REPO}/commit/{sha})"]
        if pr:
            links.insert(0, f"[#{pr.group(1)}](https://github.com/{REPO}/pull/{pr.group(1)})")
        items.append(f"- {subject} ({', '.join(links)})")
    return items


def highlights(tag):
    """(summary, text) of docs/releases/<tag>.md"""
    f = NOTES / f"{tag}.md"
    if not f.exists():
        return "", ""
    text = f.read_text()
    m = re.match(r"\s*<!--\s*summary:\s*(.*?)\s*-->\s*\n", text)
    if m:
        return m.group(1), text[m.end():].strip()
    return "", text.strip()


def page(tag, title, items):
    _, text = highlights(tag)
    parts = [f"# {title}\n"]
    if text:
        parts.append(text + "\n")
    if items:
        parts.append("## Changes\n\n" + "\n".join(items) + "\n")
    parts.append("Back to {doc}`What's done and what's planned </releases>`.\n")
    return "\n".join(parts)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    out = Path(sys.argv[1])
    (out / "whatsnew").mkdir(parents=True, exist_ok=True)

    tags = sorted((t for t in git("tag").split() if version(t) and version(t) >= FIRST),
                  key=version, reverse=True)
    alltags = [t for t in git("tag").split() if version(t)]
    merged = [t for t in git("tag", "--merged", "HEAD").split() if t in tags and version(t) >= MAIN]
    planned = sorted((p.stem for p in NOTES.glob("v*.md") if version(p.stem) and p.stem not in tags),
                     key=version, reverse=True)

    releases = []      # (tag or None, title, status, items), newest first
    unreleased = commits(f"{max(merged, key=version)}..HEAD") if merged else []
    for i, tag in enumerate(planned):
        status = "planned" if i < len(planned) - 1 else "in preparation"
        releases.append((tag, f"GOTM {tag[1:]} ({status})", status, unreleased if tag == planned[-1] else []))
    if unreleased and not planned:
        releases.append((None, "Unreleased", "unreleased", unreleased))
    for i, tag in enumerate(tags):
        date = git("log", "-1", "--format=%as", tag).strip()
        older = [o for o in alltags if version(o) < version(tag)]
        prev = max(older, key=version) if older else None
        releases.append((tag, f"GOTM {tag[1:]} (released {date})", f"released {date}", commits(f"{prev}..{tag}") if prev else []))

    rows, toc = [], []
    for tag, title, status, items in releases:
        name = tag or "unreleased"
        (out / "whatsnew" / f"{name}.md").write_text(page(tag, title, items) if tag else
                                                     page("none", title, items))
        summary, _ = highlights(tag) if tag else ("", "")
        label = tag[1:] if tag else "unreleased"
        rows.append(f'<tr><td><a href="whatsnew/{name}.html">{label}</a></td><td>{status}</td><td>{summary}</td></tr>')
        toc.append(f"whatsnew/{name}")
    rows.append(f'<tr><td><a href="https://github.com/{REPO}/releases">5.x and older</a></td><td>released</td>'
                f'<td>on GitHub</td></tr>')

    index = ["# What's done and what's planned\n",
             "The releases of GOTM, newest first: planned, in preparation, released. Those not yet "
             "released have the status of each part; the released ones with their highlights and the first line "
             "of every change (pull request) since the release before.\n",
             '<table class="gotm-releases">\n<thead><tr><th>Version</th><th>Status</th><th>Summary</th></tr></thead>\n'
             "<tbody>\n" + "\n".join(rows) + "\n</tbody>\n</table>\n",
             "```{toctree}\n:hidden:\n\n" + "\n".join(toc) + "\n```"]
    (out / "releases.md").write_text("\n".join(index) + "\n")


if __name__ == "__main__":
    main()
