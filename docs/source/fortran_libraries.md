# Using GOTM's libraries from other Fortran models

Models that compute the mean flow themselves (e.g. 3D models) can use GOTM's
turbulence closure, air-sea fluxes and utilities as libraries:

```sh
cmake -S . -B build -G Ninja -DGOTM_BUILD_LIBRARIES_ONLY=ON
cmake --build build
```

(see {doc}`fortran_building`). This builds the libraries `turbulence`, `util` and `airsea` (and
`gotm_fabm`, `gotm_cvmix` when enabled), with the Fortran modules in
`build/modules`. A host model initialises the closure and calls it per water
column:

```fortran
use turbulence, only: init_turbulence, post_init_turbulence, do_turbulence
use turbulence, only: tke, eps, L, num, nuh
use mtridiagonal, only: init_tridiagonal
...
call init_turbulence(settings)          ! the 'turbulence' section of a yaml file
call init_tridiagonal(nlev)
call post_init_turbulence(nlev)
...
call do_turbulence(nlev, dt, depth, u_taus, u_taub, z0s, z0b, h, NN, SS)
```

Each water column can have its own turbulence state ({doc}`fortran`:
`type_turbulence_state`, with `clone_turbulence_state` and
`set_turbulence_state`): make a column's state current before calling
`do_turbulence` for it. Code that uses the module variables `tke`, `num`,
... directly works unchanged; they refer to the current column.
