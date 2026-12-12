# Writing a component

A process of its own (a closure, a parameterisation, an ice or biogeochemical model) can
be written as a *component*: a library in its own repository, with its own maintainers,
tests and example, which GOTM (from GOTM 8) and other models such as MBW build with
themselves.

## Definitions

| | What it is | Examples |
|---|---|---|
| **extension** | another way to do something GOTM already does; added next to the existing code, it replaces nothing | AeroBulk's air-sea fluxes, k-ε-t (turbulence), cf-input (forcing from NetCDF), KPP through CVMix |
| **plug-in** | something GOTM does not do at all | FABM (biogeochemistry), STIM (ice) |

- **Built in** or **external**: where the code is. Built in means in GOTM's repository;
  external means in a repository of its own, pinned to a commit. An extension can be
  either; a plug-in is always external. From GOTM 8, KPP becomes an external extension.
- An **adapter** is GOTM's side of an external: its configuration, the linking of the
  arrays, the calls in the time step.
- A **component** is an external extension or plug-in with its adapter. Its
  `component.yaml` says which `kind` it is. Extensions and plug-ins of other projects
  (FABM, STIM, CVMix) are described in `components/` of gotm-model/externals, as their
  repositories are not changed.
- When a component's repository disappears, or nobody maintains it any more, GOTM marks
  it `unmaintained` and then `retired`, keeps a mirror of its repository in gotm-model, and
  can take it over: see "The end of a component's life" in the reference below.

## The guide, the reference and the template

- [Writing a component](https://github.com/gotm-model/externals/blob/main/docs/writing_a_component.md):
  the guide, from the first decision to the pull request into GOTM.
- [Components](https://github.com/gotm-model/externals/blob/main/docs/component.md):
  the reference: what a component must provide (`component.yaml`, tests, a real example).
- The template to start from: `template/` in
  [gotm-model/externals](https://github.com/gotm-model/externals), or as a zip file with
  the guide: `tools/new_component.py --zip component-template.zip`.
