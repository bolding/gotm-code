#include"cppdefs.h"
!> Several water columns with the turbulence library in one process.
!>
!> Column A is first run on its own. Then columns A and B (different forcing) are
!> run with alternating time steps, each with its own type_turbulence_state, both
!> cloned from the state after initialisation. Column A must give exactly the same
!> result as on its own: the columns do not share any state.
program test_turbulence_columns
   use turbulence
   use mtridiagonal, only: init_tridiagonal, clean_tridiagonal
   use yaml_settings
   use gotm_kinds, only: rk
   implicit none

   integer, parameter :: nlev = 50, nsteps = 2000
   real(rk), parameter :: depth = 50._rk, dt = 60._rk
   real(rk) :: h(0:nlev), NN(0:nlev), SS(0:nlev), NN_b(0:nlev), SS_b(0:nlev)
   real(rk) :: tke_alone(0:nlev), num_alone(0:nlev), eps_alone(0:nlev)
   type (type_settings), pointer :: store
   type (type_turbulence_state) :: initial, col_a, col_b
   integer :: n, k

   allocate(store)
   call init_turbulence(store)
   call init_tridiagonal(nlev)
   call post_init_turbulence(nlev)

   h = depth / nlev
   do k = 0, nlev
      NN(k) = 1.e-5_rk * k / nlev
      SS(k) = 1.e-4_rk
      NN_b(k) = 0._rk
      SS_b(k) = 4.e-4_rk * (1._rk + real(k, rk) / nlev)
   end do

   ! The state after initialisation, shared as starting point by both columns
   call get_turbulence_state(initial)

   ! Column A on its own
   call clone_turbulence_state(initial, col_a)
   call set_turbulence_state(col_a)
   do n = 1, nsteps
      call do_turbulence(nlev, dt, depth, 0.01_rk, 0.005_rk, 0.02_rk, 0.001_rk, h, NN, SS)
   end do
   tke_alone = tke
   num_alone = num
   eps_alone = eps
   call set_turbulence_state(initial)
   call free_turbulence_state(col_a)

   ! Columns A and B, steps alternating
   call clone_turbulence_state(initial, col_a)
   call clone_turbulence_state(initial, col_b)
   do n = 1, nsteps
      call set_turbulence_state(col_a)
      call do_turbulence(nlev, dt, depth, 0.01_rk, 0.005_rk, 0.02_rk, 0.001_rk, h, NN, SS)
      call set_turbulence_state(col_b)
      call do_turbulence(nlev, dt, depth, 0.03_rk, 0.01_rk, 0.02_rk, 0.001_rk, h, NN_b, SS_b)
   end do

   call set_turbulence_state(col_a)
   if (any(tke /= tke_alone) .or. any(num /= num_alone) .or. any(eps /= eps_alone)) then
      write (*,*) 'FAILED: column A differs when run alongside column B'
      stop 1
   end if
   call set_turbulence_state(col_b)
   if (all(tke == tke_alone)) then
      write (*,*) 'FAILED: column B (different forcing) gave the same result as column A'
      stop 1
   end if
   write (*,*) 'OK: columns are independent; max tke A, B:', maxval(col_a%tke), maxval(col_b%tke)

   call set_turbulence_state(initial)
   call free_turbulence_state(col_a)
   call free_turbulence_state(col_b)
   call clean_turbulence()
   call clean_tridiagonal()
end program test_turbulence_columns
