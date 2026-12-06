#!/usr/bin/env python3
"""The "What's new" page (docs/source/releases.md) from the git history.

For each release tag vMAJOR.MINOR.PATCH from v7.0.0 on, newest first: the first line of
every commit on main since the previous release (with a link to the pull request when the
subject ends with "(#123)", as squash merges do, and to the commit), and the commits since
the latest release as "Unreleased". Highlights written by hand go into
docs/releases/<tag>.md (e.g. docs/releases/v7.0.0.md) and are put before the list; a file
for a tag that does not exist yet is shown as "in preparation".

    python tools/release_notes.py > docs/source/releases.md

The repository for the links is $GOTM_REPO (default gotm-model/code). Needs the tags and
the history (actions/checkout with fetch-depth: 0); without them only the highlights.
"""
import os
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NOTES = ROOT / "docs" / "releases"
REPO = os.environ.get("GOTM_REPO", "gotm-model/code")
FIRST = (7, 0, 0)        # older releases: GitHub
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


def section(title, notes, items):
    parts = [f"## {title}\n"]
    if notes and notes.exists():
        parts.append(notes.read_text().strip() + "\n")
    if items:
        parts.append(("### Changes\n\n" if notes and notes.exists() else "") + "\n".join(items) + "\n")
    return "\n".join(parts)


def main():
    tags = sorted((t for t in git("tag", "--merged", "HEAD").split() if version(t) and version(t) >= FIRST),
                  key=version, reverse=True)
    out = ["# What's new\n",
           "The changes in each release of GOTM, newest first: the highlights, then the first line\n"
           "of every change (pull request) since the release before. Older releases: "
           f"[GitHub](https://github.com/{REPO}/tags).\n"]
    planned = sorted((p.stem for p in NOTES.glob("v*.md") if version(p.stem) and p.stem not in tags),
                     key=version, reverse=True)
    if tags:
        out.append(section("Unreleased" if not planned else f"{planned[0][1:]} (in preparation)",
                           NOTES / f"{planned[0]}.md" if planned else None, commits(f"{tags[0]}..HEAD")))
    else:
        for p in planned:
            out.append(section(f"{p[1:]} (in preparation)", NOTES / f"{p}.md", []))
    for i, tag in enumerate(tags):
        date = git("log", "-1", "--format=%as", tag).strip()
        prev = tags[i + 1] if i + 1 < len(tags) else None
        items = commits(f"{prev}..{tag}") if prev else []
        out.append(section(f"{tag[1:]} ({date})", NOTES / f"{tag}.md", items))
    print("\n".join(out).rstrip())


if __name__ == "__main__":
    main()
