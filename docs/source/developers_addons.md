# Writing an add-on

A process of its own (a closure, a parameterisation, an ice or biogeochemical model) can
be written as an *add-on*: code in its own repository, with its own maintainers, tests
and example, and an adapter that connects it to GOTM. GOTM (from GOTM 8) and other models
such as MBW build it with themselves.

## Definitions

The terms are defined in one place, the
[Definitions](https://github.com/gotm-model/externals/blob/main/docs/addon.md#definitions)
of gotm-model/externals, shared with MBW. In short:

| Term | What it is | Examples |
|---|---|---|
| **built in** | GOTM's own code, in its repository | `src/`, seagrass |
| **external** | code in a repository of its own, pinned to a commit, built with GOTM | all below |
| **dependency** | an external GOTM uses as it is, without an adapter | GSW-Fortran, fortran-yaml, flexout |
| **add-on** | an external with an adapter and an `addon.yaml` | FABM, STIM, CVMix |
| **adapter** | GOTM's side of an add-on: its configuration, the linking of the arrays, the calls in the time step | `gotm_fabm.F90` |

An add-on's kind is **extension** (a process of GOTM's own physics, which the add-on
provides or computes in another way; e.g. KPP through CVMix) or **plug-in** (a process
beyond GOTM's own physics: FABM for biogeochemistry, STIM for ice). Dependencies and add-ons can be required or
optional. No add-on is ever built in: code in GOTM's repository is GOTM's own. From GOTM 8,
KPP becomes an add-on of its own.

- Add-ons of other projects (FABM, STIM, CVMix) are described in `addons/` of
  gotm-model/externals, as their repositories are not changed.
- When an add-on's repository disappears, or nobody maintains it any more, GOTM marks
  it `unmaintained` and then `retired`, keeps a mirror of its repository in gotm-model, and
  can take it over: see "The end of an add-on's life" in the reference below.

## The guide, the reference and the template

- [Writing an add-on](https://github.com/gotm-model/externals/blob/main/docs/writing_an_addon.md):
  the guide, from the first decision to the pull request into GOTM.
- [Add-ons](https://github.com/gotm-model/externals/blob/main/docs/addon.md):
  the reference: what an add-on must provide (`addon.yaml`, tests, a real example).
- The template to start from: `template/` in
  [gotm-model/externals](https://github.com/gotm-model/externals), or as a zip file with
  the guide: `tools/new_addon.py --zip addon-template.zip`.
