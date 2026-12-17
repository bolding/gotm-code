/*
 * The Bolding & Bruggeman slide style (bb_style.js of BB's presentation template, not part
 * of GOTM) with the GOTM logo (docs/images/gotm-icon-512.png): large on the title and
 * closing slides (top right), small next to the slide number.
 *
 *   BB_TEMPLATE=<template folder> node $BB_TEMPLATE/pandoc2bb.js gotm7_developers.md --style gotm_style.js
 *
 * BB_TEMPLATE defaults to ~/BB/Presentations/Template.
 */
const os = require("os");
const path = require("path");
const TEMPLATE = process.env.BB_TEMPLATE || path.join(os.homedir(), "BB", "Presentations", "Template");
const BB = require(path.join(TEMPLATE, "bb_style.js"));

const GOTM_LOGO = path.join(__dirname, "..", "..", "images", "gotm-icon-512.png");   // square
const { W, H, M } = BB;
const gotm = (x, y, s) => ({ image: { path: GOTM_LOGO, x, y, w: s, h: s, altText: "GOTM logo" } });

function define(pres) {
  const original = pres.defineSlideMaster.bind(pres);
  pres.defineSlideMaster = (m) => {
    const objects = m.objects || [];
    if (m.title === "Title" || m.title === "Closing") objects.push(gotm(W - M - 1.3, 0.6, 1.3));
    else objects.push(gotm(W - M - 1.25, H - 0.63, 0.36));    // left of the slide number
    return original({ ...m, objects });
  };
  BB.define(pres);
  pres.defineSlideMaster = original;
}

module.exports = { ...BB, define };
