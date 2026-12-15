# Communication

GOTM's users and developers talk on GitHub, in the repository
[gotm-model/gotm](https://github.com/gotm-model/gotm), not by email: questions and their
answers stay public and can be found by the next person with the same question.

## Questions

How to build, configure or run GOTM, or how to read its results: ask in
[Discussions, category Q&A](https://github.com/gotm-model/gotm/discussions/categories/q-a).
Search there first: your question may already have an answer. When an answer solves your
problem, mark it as the answer.

## News

Releases and other announcements are posted in
[Discussions, category Announcements](https://github.com/gotm-model/gotm/discussions/categories/announcements).
To be told about them, choose "Watch" on the
[repository](https://github.com/gotm-model/gotm): "Custom", then "Discussions" and
"Releases".

## Ideas

New features or changes you would like to see go in
[Discussions, category Ideas](https://github.com/gotm-model/gotm/discussions/categories/ideas).

(reporting-problems)=

## Reporting problems

GOTM crashes, gives wrong results or does not build: look in the
[issues](https://github.com/gotm-model/gotm/issues) first, the problem may be known already
(add what you found to that issue); otherwise open a
[new issue](https://github.com/gotm-model/gotm/issues/new/choose). Please include

- the GOTM version (the output of `gotm --version` or `gotm-py --version`);
- the operating system, the compiler and its version, and how GOTM was built (CMake,
  conda, pip);
- what you did, what you expected and what happened instead, with error messages as text;
- a setup that shows the problem: one of the {doc}`cases <cases>`, or your `gotm.yaml`
  and its input files.

Issues are labelled with the version they concern (`GOTM 6`, `GOTM 7`, `GOTM 8`): the
form asks for it. To see the issues of one version, click its label, e.g.
[GOTM 7](https://github.com/gotm-model/gotm/issues?q=is%3Aissue+is%3Aopen+label%3A%22GOTM+7%22).

Not sure whether it is a bug? Ask in Q&A first.

## Changing GOTM

Fixes and new features come in as pull requests; see {doc}`developers`. Discuss larger
changes first, in Ideas or in an issue.

## The developers

The GOTM developers plan and coordinate their work in a private repository of the
gotm-model organisation. What is decided there comes back here: as an announcement, an
issue or a pull request.
