#!/usr/bin/env python3
"""The "What's done, planned and wanted" pages from the git history and the highlights in docs/releases/.

    python tools/release_notes.py docs/source

writes

- docs/source/releases.md: a table of the releases, newest first (version, date and commit
  of the tag for released ones, summary), each linking to its page; at the top the wanted
  items (docs/releases/wanted.md, "- title" lines, no version yet); the 6.0.x releases
  folded into one row that opens their own table; older releases: GitHub;
- docs/source/whatsnew/wanted.md: the wanted items with their descriptions (the lines
  indented by two spaces after an item in docs/releases/wanted.md);
- docs/source/whatsnew/vMAJOR.MINOR.PATCH.md, one page per release: the highlights
  written by hand (docs/releases/<tag>.md) and the first line of every commit on main
  since the previous release (with a link to the pull request when the subject ends with
  "(#123)", as squash merges do, and to the commit).

A highlights file for a tag that does not exist yet is a release "in preparation"; the
commits since the latest tag go to the newest of them (or to "Unreleased" when there is
none). The summary in the table is the first line of the highlights file, as
<!-- summary: ... -->. Pages a release links to (e.g. docs/source/whatsnew/v7/) are
written by hand.

The pages are orphans (no toctree), so the left navigation has no drop-down of releases.

A release still to come has a status table: docs/releases/<tag>.yaml, rendered where the
highlights file has <!-- status table: <tag>.yaml -->. Each item keeps its number (n); an open
item shows it, a done one its date and commit instead: given in the YAML
(done: {date: ..., commit: ...}), or with done: true those of the last commit listed on
the item's page ("- YYYY-MM-DD [hash](...)" lines).

The repository for the links is $GOTM_REPO (default gotm-model/code). Needs the tags and
the history (actions/checkout with fetch-depth: 0); without them only the highlights.
"""
import os
import re
import subprocess
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
NOTES = ROOT / "docs" / "releases"
REPO = os.environ.get("GOTM_REPO", "gotm-model/code")
FIRST = (6, 0, 0)        # older releases: GitHub
MAIN = (7, 0, 0)         # releases on main (6.0.x: on a release branch)
MAX = 100                # characters of a subject
TITLE = "What's done, planned and wanted"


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


def last_commit(page):
    """(date, hash) of the last commit listed on docs/source/whatsnew/<page>.md"""
    f = ROOT / "docs" / "source" / "whatsnew" / f"{page}.md"
    found = re.findall(r"^- (\d{4}-\d{2}-\d{2}) \[([0-9a-f]{7,40})\]", f.read_text(), re.M) if f.exists() else []
    if not found:
        sys.exit(f"release_notes.py: {f} lists no commits, so the item needs done: {{date: ..., commit: ...}}")
    return found[-1]


def status_table(tag):
    """The status table of docs/releases/<tag>.yaml as HTML"""
    data = yaml.safe_load((NOTES / f"{tag}.yaml").read_text())
    rows = []
    for group in data["groups"]:
        rows.append(f'<tr><th colspan="3">{group["title"]}</th></tr>')
        for it in group["items"]:
            title = f'<a href="{it["page"]}.html">{it["title"]}</a>' if it.get("page") else it["title"]
            done = it.get("done")
            if done:
                date, sha = (done["date"], done["commit"]) if isinstance(done, dict) else last_commit(it["page"])
                first = (f'<td class="gotm-num gotm-done" title="item {it["n"]}">{date}<br>'
                         f'<a href="https://github.com/{REPO}/commit/{sha}"><code>{str(sha)[:8]}</code></a></td>')
            else:
                first = f'<td class="gotm-num">{it["n"]}</td>'
            rows.append(f'<tr>{first}<td>{title}</td><td>{it.get("notes", "")}</td></tr>')
    return ('<table class="gotm-status">\n<thead><tr><th class="gotm-num">#</th><th>Part</th><th>Notes</th></tr></thead>\n'
            "<tbody>\n" + "\n".join(rows) + "\n</tbody>\n</table>")


def wanted():
    """The items of docs/releases/wanted.md: (anchor, title as HTML, description as Markdown).

    An item is a "- title" line; the lines after it indented by two spaces are its
    description (Markdown), which goes to the page whatsnew/wanted.md."""
    f = NOTES / "wanted.md"
    text = re.sub(r"<!--.*?-->", "", f.read_text(), flags=re.S) if f.exists() else ""
    items = []
    for line in text.splitlines():
        if line.startswith("- "):
            title = line[2:].strip()
            anchor = "wanted-" + re.sub(r"[^a-z0-9]+", "-", re.sub(r"\[([^]]+)\]\([^)]+\)", r"\1", title).lower()).strip("-")
            html = re.sub(r"\[([^]]+)\]\(([^)]+)\)", r'<a href="\2">\1</a>', title)
            items.append([anchor, title, re.sub(r"`([^`]+)`", r"<code>\1</code>", html), []])
        elif items and (line.startswith("  ") or not line.strip()):
            items[-1][3].append(line[2:])
    return [(anchor, title, html, "\n".join(desc).strip()) for anchor, title, html, desc in items]


def wanted_page(items):
    """The page whatsnew/wanted.md: every wanted item with its description"""
    parts = ["---\norphan: true\n---\n", "# Wanted\n",
             "Things someone would like to have in GOTM: not promises, and not yet planned for a "
             "version. Each says what it is, why it is wanted and what it would take; anyone may take "
             "one up (see {doc}`/developers`). An item that gets a version moves into that version's "
             "status table.\n"]
    for anchor, title, _, desc in items:
        parts.append(f"({anchor})=\n## {title}\n")
        parts.append((desc or "No description yet.") + "\n")
    parts.append(f"Back to {{doc}}`{TITLE} </releases>`.\n")
    return "\n".join(parts)


def page(tag, title, items):
    _, text = highlights(tag)
    text = re.sub(r"<!--\s*status table:\s*(\S+)\.yaml\s*-->", lambda m: status_table(m.group(1)), text)
    parts = ["---\norphan: true\n---\n", f"# {title}\n"]
    if text:
        parts.append(text + "\n")
    if items:
        parts.append("## Changes\n\n" + "\n".join(items) + "\n")
    parts.append(f"Back to {{doc}}`{TITLE} </releases>`.\n")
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

    releases = []      # (tag or None, title, released, items), newest first
    unreleased = commits(f"{max(merged, key=version)}..HEAD") if merged else []
    for i, tag in enumerate(planned):
        status = "planned" if i < len(planned) - 1 else "in preparation"
        releases.append((tag, f"GOTM {tag[1:]} ({status})", "", unreleased if tag == planned[-1] else []))
    if unreleased and not planned:
        releases.append((None, "Unreleased", "", unreleased))
    for i, tag in enumerate(tags):
        date = git("log", "-1", "--format=%as", tag).strip()
        older = [o for o in alltags if version(o) < version(tag)]
        prev = max(older, key=version) if older else None
        sha = git("rev-list", "-1", tag).strip()[:8]
        released = f'{date} <a href="https://github.com/{REPO}/commit/{sha}"><code>{sha}</code></a>'
        releases.append((tag, f"GOTM {tag[1:]} (released {date})", released, commits(f"{prev}..{tag}") if prev else []))

    items = wanted()
    if items:
        (out / "whatsnew" / "wanted.md").write_text(wanted_page(items))
    rows = [f'<tr><td><a href="whatsnew/wanted.html">wanted</a></td><td></td><td>'
            f'<a href="whatsnew/wanted.html#{anchor}">{html}</a></td></tr>' if desc else
            f'<tr><td><a href="whatsnew/wanted.html">wanted</a></td><td></td><td>{html}</td></tr>'
            for anchor, _, html, desc in items]
    folded = []        # rows of the 6.0.x releases
    for tag, title, released, items in releases:
        name = tag or "unreleased"
        (out / "whatsnew" / f"{name}.md").write_text(page(tag, title, items) if tag else
                                                     page("none", title, items))
        summary, _ = highlights(tag) if tag else ("", "")
        label = tag[1:] if tag else "unreleased"
        row = f'<tr><td><a href="whatsnew/{name}.html">{label}</a></td><td>{released}</td><td>{summary}</td></tr>'
        (folded if tag and version(tag)[:2] == (6, 0) else rows).append(row)
    if folded:
        first = folded[-1].split("<td>")[2].split(" ")[0][:4]
        last = folded[0].split("<td>")[2].split(" ")[0][:4]
        rows.append(f'<tr><td colspan="3"><details><summary>6.0.x: {len(folded)} releases, {first} to {last} '
                    f'(click to open)</summary>\n<table class="gotm-releases">\n<thead><tr><th>Version</th>'
                    f'<th>Released</th><th>Summary</th></tr></thead>\n<tbody>\n' + "\n".join(folded) +
                    '\n</tbody>\n</table>\n</details></td></tr>')
    rows.append(f'<tr><td><a href="https://github.com/{REPO}/releases">5.x and older</a></td><td></td>'
                f'<td>on GitHub</td></tr>')

    index = [f"# {TITLE}\n",
             "The releases of GOTM, newest first: first what is wanted (things someone would like, not yet "
             "planned for a version), then the releases still to come (planned, then the one in "
             "preparation), then the released ones with the date and commit of their release. A release still "
             "to come lists its parts, numbered while open and with date and commit when done; a released one "
             "its highlights and the first line of every change (pull request) since the release before.\n",
             '<table class="gotm-releases">\n<thead><tr><th>Version</th><th>Released</th><th>Summary</th></tr></thead>\n'
             "<tbody>\n" + "\n".join(rows) + "\n</tbody>\n</table>\n"]
    (out / "releases.md").write_text("\n".join(index) + "\n")


if __name__ == "__main__":
    main()
