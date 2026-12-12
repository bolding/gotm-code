---
orphan: true
---

# Precision; Kondo fluxes

*GOTM 7.0 · 2026-12*

**Precision**: the old `REALTYPE` macro is replaced by the kind `rk` (module
`gotm_kinds`), and every real constant is now double precision. Before, constants such as
`0.1`, `1./3.` or `sqrt(2.)` were computed in single precision, and so was the Julian day
in the calendar conversion. The first differences are at round-off level. Over a run, mean
temperatures change by 1e-4 K or less; where mixing events amplify the round-off
differences, temperatures differ by up to 0.3 K at times (gotland, langmuir).

**Air-sea fluxes, Kondo (1975)**: the transfer coefficients in double precision, as in the
airsea library, and the stability parameter computed with temperatures in degrees Celsius
also when they are given in Kelvin. Results of cases with Kondo fluxes change slightly
(sea surface temperature up to 0.014 K in the test cases).

**Results**: Intended, small changes of results.

## Commits

- 2026-12-06 [704dbe1b](https://github.com/gotm-model/code/commit/704dbe1b) Kinds: module gotm\_kinds (rk) instead of the REALTYPE macros
- 2026-12-06 [6575bd75](https://github.com/gotm-model/code/commit/6575bd75) Kinds: real literals with \_rk where the value does not change
- 2026-12-06 [101d72d5](https://github.com/gotm-model/code/commit/101d72d5) Kinds: double precision literals and conversions where the value changes
- 2026-12-06 [d696c6c5](https://github.com/gotm-model/code/commit/d696c6c5) Unit tests: real(rk) from gotm\_kinds instead of REALTYPE
- 2026-12-04 [395ee5c6](https://github.com/gotm-model/code/commit/395ee5c6) tridiagonal: one unknown (fi = lt) or none no longer use values of an earlier call
- 2026-12-04 [08d80f2d](https://github.com/gotm-model/code/commit/08d80f2d) kondo: transfer coefficients as airsea's kondo\_ (bit-identical with MBW); units

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
