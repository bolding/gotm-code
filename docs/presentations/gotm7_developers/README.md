# GOTM 7 for developers (early 2027)

The slides of the GOTM developer meeting, early 2027 (made in December 2026): what changed in GOTM 7, how we
work from now on, and what is left before the 7.0.0 tag.

- `gotm7_developers.pptx`: the slides
- `gotm7_developers.md`: their source (Pandoc Markdown; speaker notes in `::: notes`)
- `gotm_style.js`: the slide style with GOTM's logo (`docs/images/gotm-icon-512.png`)

The `.pptx` is made from the Markdown with Bolding & Bruggeman's presentation template,
which is not part of GOTM:

```sh
BB_TEMPLATE=~/BB/Presentations/Template node $BB_TEMPLATE/pandoc2bb.js gotm7_developers.md --style gotm_style.js
```
