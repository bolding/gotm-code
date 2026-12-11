# Releases

Releases are tags on `main` (`vMAJOR.MINOR.PATCH`, semantic versioning). A
maintenance branch `release/MAJOR.MINOR` is made from a release tag only when a patch
release is needed; fixes go to `main` first and are then cherry-picked
(`git cherry-pick -x`). `main` and `release/*` accept pull requests only.

The {doc}`What's done and what's planned <releases>` page is written from the history: the first line of
each commit on `main` (with squash merges, the title of the pull request) since the
release before. So give a pull request a title that says what changes for the user.
The page is a table of the releases, newest first, each with a page of its own
(`docs/source/whatsnew/`). Highlights for a release go into
`docs/releases/vMAJOR.MINOR.PATCH.md` before it is tagged, with a first line
`<!-- summary: ... -->` for the table; until then the release shows as "in preparation"
(newer ones as "planned"; tagged releases as "released" with the date). Pages a release links to, such as one per
row of its status table, are written by hand (`docs/source/whatsnew/v7/`).
