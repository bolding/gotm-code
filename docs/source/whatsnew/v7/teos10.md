---
orphan: true
---

# Equation of state: TEOS-10

*GOTM 7.0 · 2022-08 to 2024-03*

All density calculations use TEOS-10 through the Gibbs SeaWater library (GSW): density,
the expansion and contraction coefficients α and β, the heat capacity, and potential
density for the reference density. Next to the full TEOS-10 there are two linearised forms:
from a reference state for which GOTM computes α, β and c_p (`linear_teos-10`), or with
all coefficients given (`linear_custom`).

```yaml
equation_of_state:
  method: full_teos-10          # or linear_teos-10, linear_custom
  linear:                       # for the linearised forms
    T0: 10.0
    S0: 35.0
    p0: 0.0
    alpha: 2.0e-4               # linear_custom only
    beta: 7.5e-4
    cp: 3991.87
```

With it went: the prognostic buoyancy equation (buoyancy is computed from temperature
and salinity) and the convective adjustment; temperature and salinity on the interfaces
are computed once per step; the buoyancy frequency has boundary values; the output has
the temperature, salinity and density that belong to the chosen method.

**Results**: Results change against GOTM 6.0 (density, and through it mixing).

## Commits

- 2022-08-12 [cdc9c8d7](https://github.com/gotm-model/code/commit/cdc9c8d7) switch to TEOS-10 (GSW) for all density related calculations
- 2022-08-15 [310628ef](https://github.com/gotm-model/code/commit/310628ef) compile with TEOS-10 alpha and beta calculation
- 2022-08-18 [28d96a69](https://github.com/gotm-model/code/commit/28d96a69) fixed constant NN calculation
- 2022-08-18 [0eb3d324](https://github.com/gotm-model/code/commit/0eb3d324) fixed density select case statements
- 2022-08-24 [1bbc4ffc](https://github.com/gotm-model/code/commit/1bbc4ffc) fixed linear density and NN calculation
- 2022-08-25 [e8833f88](https://github.com/gotm-model/code/commit/e8833f88) disable constant NN for full TEOS-10 - for now
- 2023-12-05 [2a6f3215](https://github.com/gotm-model/code/commit/2a6f3215) dtr0 --> alpha, dsr0 --> beta
- 2023-12-08 [8e696cd9](https://github.com/gotm-model/code/commit/8e696cd9) updated thermodynamic alpha and beta to TEOS-10 standard
- 2023-12-08 [bcfe2022](https://github.com/gotm-model/code/commit/bcfe2022) removed prognostic buoyancy equation
- 2023-12-13 [dcf0a996](https://github.com/gotm-model/code/commit/dcf0a996) encapsulate GSW routines in density.F90
- 2023-12-13 [d1ca9dd7](https://github.com/gotm-model/code/commit/d1ca9dd7) fixed get\_alpha - Umlauf
- 2023-12-06 [853c77fa](https://github.com/gotm-model/code/commit/853c77fa) sign for NN for linear eos corrected
- 2024-01-11 [af67de4c](https://github.com/gotm-model/code/commit/af67de4c) added boundary values for NNT and NNS
- 2024-01-11 [412338b4](https://github.com/gotm-model/code/commit/412338b4) re-introduced pressure dependency on linearized alpha and beta
- 2024-01-11 [a36edc69](https://github.com/gotm-model/code/commit/a36edc69) revised implementation of equation of state
- 2024-01-12 [47260f0b](https://github.com/gotm-model/code/commit/47260f0b) fuse get\_rho and get\_rho\_p
- 2024-01-14 [b1bf9b1b](https://github.com/gotm-model/code/commit/b1bf9b1b) precompute interface valus of S and T in do\_density()
- 2024-01-14 [1e0c6029](https://github.com/gotm-model/code/commit/1e0c6029) removed convective adjustment
- 2024-01-15 [9bac3fc1](https://github.com/gotm-model/code/commit/9bac3fc1) fixed removal of convective adjustment
- 2024-01-15 [5135f380](https://github.com/gotm-model/code/commit/5135f380) output various T, S and rho depending on density\_method
- 2024-01-19 [a96d44ae](https://github.com/gotm-model/code/commit/a96d44ae) changed computation of rho0 to potential density
- 2024-01-23 [6ad60e6f](https://github.com/gotm-model/code/commit/6ad60e6f) made initializiation of cp consistent with TEOS-10
- 2024-01-26 [b4be3532](https://github.com/gotm-model/code/commit/b4be3532) rho0 used only in Boussinesq app. - introduce help - rhob - to calculate linear equations
- 2024-03-17 [b7faef44](https://github.com/gotm-model/code/commit/b7faef44) extended to include surface and bottom values of alpha and beta
- 2024-03-17 [2fd3eec7](https://github.com/gotm-model/code/commit/2fd3eec7) adjusted CVMIX interface to account for new TEOS-10 implementation

Back to {doc}`GOTM 7.0.0 </whatsnew/v7.0.0>` · {doc}`What's done, planned and wanted </releases>`.
