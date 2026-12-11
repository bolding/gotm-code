# Writing a component

A process of its own (a closure, a parameterisation, an ice or biogeochemical model) can
be written as a *component*: a library in its own repository, with its own maintainers,
tests and example, which GOTM (from GOTM 8) and other models such as MBW build with
themselves.

- [Writing a component](https://github.com/gotm-model/externals/blob/main/docs/writing_a_component.md):
  the guide, from the first decision to the pull request into GOTM.
- [Components](https://github.com/gotm-model/externals/blob/main/docs/component.md):
  the reference: what a component must provide (`component.yaml`, tests, a real example).
- The template to start from: `template/` in
  [gotm-model/externals](https://github.com/gotm-model/externals), or as a zip file with
  the guide: `tools/new_component.py --zip component-template.zip`.
