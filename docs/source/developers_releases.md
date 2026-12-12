# Releases

Releases are tags on `main` (`vMAJOR.MINOR.PATCH`, semantic versioning). A
maintenance branch `release/MAJOR.MINOR` is made from a release tag only when a patch
release is needed; fixes go to `main` first and are then cherry-picked
(`git cherry-pick -x`). `main` and `release/*` accept pull requests only.

The {doc}`What's done, planned and wanted <releases>` page is written from the history: the first line of
each commit on `main` (with squash merges, the title of the pull request) since the
release before. So give a pull request a title that says what changes for the user.
The page is a table of the releases, newest first, each with a page of its own
(`docs/source/whatsnew/`). Highlights for a release go into
`docs/releases/vMAJOR.MINOR.PATCH.md` before it is tagged, with a first line
`<!-- summary: ... -->` for the table; until then the release shows as "in preparation"
(newer ones as "planned"; tagged releases as "released" with the date). Pages a release links to, such as one per
row of its status table, are written by hand (`docs/source/whatsnew/v7/`). Things someone
would like but that have no version yet go into `docs/releases/wanted.md`: a line
`- title` per item, followed by its description indented by two spaces (what it is, why it
is wanted, what it would take). The titles are the first rows of the table; the
descriptions make the page Wanted (`whatsnew/wanted.md`), which the rows link to. The 6.0.x releases share one row, which opens a
table of its own.
