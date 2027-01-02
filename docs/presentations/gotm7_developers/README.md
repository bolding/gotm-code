# GOTM 7 for developers (early 2027)

The slides of the GOTM developer meeting, early 2027 (made in December 2026, updated 2 January 2027): what
changed in GOTM 7, how we work from now on, what is left before the 7.0.0 tag, and GOTM 8 so far: externals
and add-ons, lakes, many columns and threads, the column view, speed (against GOTM 6, for 3D hosts such as
MBW and legacy GETM, compilers) and the steps to move legacy GETM to GOTM 8.

- `gotm7_developers.pptx`: the slides
- `gotm7_developers.md`: their source (Pandoc Markdown; speaker notes in `::: notes`)
- `gotm_style.js`: the slide style with GOTM's logo (`docs/images/gotm-icon-512.png`)

The `.pptx` is made from the Markdown with Bolding & Bruggeman's presentation template,
which is not part of GOTM. Change the Markdown, not the `.pptx`: a rebuild overwrites it.

## Rebuilding the slides

In this folder (needs `node` and `pandoc`):

```sh
node ~/BB/Presentations/Template/pandoc2bb.js gotm7_developers.md --style gotm_style.js
```

This writes `gotm7_developers.pptx`; give another name after the `.md` to write elsewhere:

```sh
node ~/BB/Presentations/Template/pandoc2bb.js gotm7_developers.md test.pptx --style gotm_style.js
```

With the template in another place, set `BB_TEMPLATE` (`gotm_style.js` reads it too):

```sh
export BB_TEMPLATE=/path/to/Template
node $BB_TEMPLATE/pandoc2bb.js gotm7_developers.md --style gotm_style.js
```

To check that nothing runs over the footer, make a PDF and look through it:

```sh
soffice --headless --convert-to pdf gotm7_developers.pptx
```

## Editing

- A slide is a `## Title` with everything up to the next `##` or `#`, its `::: notes … :::`
  (the speaker notes) included: move whole blocks to change the order.
- A `# Title` (with one line under it) is a section title slide.
- Slide numbers follow the order; there is nothing else to update.
