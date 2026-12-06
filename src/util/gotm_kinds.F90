!> The kind of the real variables of GOTM
!>
!> Every real variable and constant of GOTM is of kind `rk`: `real(rk) :: x = 1._rk`.
!> GOTM computes in double precision (64 bit); the turbulence and air-sea libraries,
!> used by other models (GETM, MBW), take it from here as well.
module gotm_kinds

   use, intrinsic :: iso_fortran_env, only: real64

   implicit none

   private

   integer, parameter, public :: rk = real64 !! the kind of the reals of GOTM (double precision)

end module gotm_kinds
