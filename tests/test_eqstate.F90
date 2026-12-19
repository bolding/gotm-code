#include "cppdefs.h"
   program test_eqstate
   !! Checks of the equation of state (module [[density]]), for the three values of
   !! `density_method`:
   !!
   !! 1. TEOS-10: [[get_rho]], [[get_alpha]], [[get_beta]] and [[do_density]] give the
   !!    GSW values (in-situ and potential density, expansion coefficients at the
   !!    interfaces);
   !! 2. linear, from TEOS-10 at (S0, T0, p0): exact at the reference point, linear around it;
   !! 3. linear, custom: rho0, alpha and beta as given.
   !!
   !! Also the state functions (clone, set, free). Stops with exit code 1 if a check fails.
   !! Writes `eqstate.dat` (salinity and density - 1000 of the three methods at 10 degC),
   !! which `scripts/python/plot_eqstate.py` plots.

   use gotm_kinds, only: rk
   use gsw_mod_toolbox, only: gsw_rho, gsw_sigma0, gsw_alpha, gsw_beta
   use density

   implicit none

   integer, parameter :: nlev = 3
   real(rk), parameter :: tol = 1e-12_rk
   real(rk) :: S(0:nlev), T(0:nlev), p(0:nlev), pi(0:nlev)
   real(rk) :: rho_m(3,0:40)
   type (type_density_state), target :: other
   integer :: i, m, nfail = 0

   ! a column: fresher and warmer at the top
   S = (/ 0._rk, 35._rk, 34._rk, 30._rk /)
   T = (/ 0._rk, 4._rk, 10._rk, 20._rk /)
   p = (/ 0._rk, 100._rk, 50._rk, 10._rk /)
   pi = (/ 120._rk, 75._rk, 30._rk, 0._rk /)

   ! 1: TEOS-10
   density_method = 1
   call init_density(nlev)
   call check('TEOS-10 get_rho(S,T,p) = gsw_rho', get_rho(35._rk, 10._rk, 100._rk), gsw_rho(35._rk, 10._rk, 100._rk))
   call check('TEOS-10 get_rho(S,T) = sigma0 + 1000', get_rho(35._rk, 10._rk), gsw_sigma0(35._rk, 10._rk) + 1000._rk)
   call check('TEOS-10 get_alpha', get_alpha(35._rk, 10._rk, 100._rk), gsw_alpha(35._rk, 10._rk, 100._rk))
   call check('TEOS-10 get_beta', get_beta(35._rk, 10._rk, 100._rk), gsw_beta(35._rk, 10._rk, 100._rk))
   call do_density(nlev, S, T, p, pi)
   do i=1,nlev
      call check('TEOS-10 do_density rho', rho(i), gsw_rho(S(i), T(i), p(i)))
      call check('TEOS-10 do_density rho_p', rho_p(i), gsw_sigma0(S(i), T(i)) + 1000._rk)
   end do
   ! interfaces: the mean of the neighbouring layers; surface and bottom: the outer layers
   call check('TEOS-10 alpha at an interface', alpha(1), &
              gsw_alpha(0.5_rk*(S(1)+S(2)), 0.5_rk*(T(1)+T(2)), pi(1)))
   call check('TEOS-10 beta at an interface', beta(2), &
              gsw_beta(0.5_rk*(S(2)+S(3)), 0.5_rk*(T(2)+T(3)), pi(2)))
   call check('TEOS-10 alpha at the surface', alpha(nlev), gsw_alpha(S(nlev), T(nlev), pi(nlev)))

   ! the state functions: a clone has its own copy; set makes it current
   call clone_density_state(current_density_state, other)
   call check('clone copies rho_p', other%rho_p(2), rho_p(2))
   other%rho_p(2) = 0._rk
   call check('clone has its own arrays', rho_p(2), gsw_sigma0(S(2), T(2)) + 1000._rk)
   call set_density_state(other)
   call check('set_density_state makes the clone current', rho_p(2), 0._rk)
   call set_density_state(default_density_state)
   call clone_density_state(default_density_state, other)   ! a second clone: no leak, new values
   call check('a second clone copies again', other%rho_p(2), rho_p(2))
   call free_density_state(other)
   if (associated(other%rho_p)) call fail('free_density_state leaves rho_p allocated')
   do i=0,40
      rho_m(1,i) = get_rho(real(i, rk), 10._rk) - 1000._rk
   end do
   call clean_density()

   ! 2: linear around (S0, T0, p0), coefficients from TEOS-10
   density_method = 2
   S0 = 35._rk; T0 = 10._rk; p0 = 0._rk
   call init_density(nlev)
   call check('linear TEOS-10: rho(S0,T0) = sigma0 + 1000', get_rho(S0, T0), gsw_sigma0(S0, T0) + 1000._rk)
   call check('linear TEOS-10: alpha0', get_alpha(30._rk, 20._rk, 100._rk), gsw_alpha(S0, T0, p0))
   call check('linear TEOS-10: beta0', get_beta(30._rk, 20._rk, 100._rk), gsw_beta(S0, T0, p0))
   call check('linear TEOS-10: linear in T', get_rho(S0, T0+2._rk) - get_rho(S0, T0), &
              2._rk*(get_rho(S0, T0+1._rk) - get_rho(S0, T0)), 1e-9_rk)
   call do_density(nlev, S, T, p, pi)
   do i=1,nlev
      call check('linear TEOS-10: do_density rho_p = get_rho', rho_p(i), get_rho(S(i), T(i)))
      call check('linear TEOS-10: rho = rho_p', rho(i), rho_p(i))
   end do
   do i=0,40
      rho_m(2,i) = get_rho(real(i, rk), 10._rk) - 1000._rk
   end do
   call clean_density()

   ! 3: linear, custom coefficients
   density_method = 3
   S0 = 35._rk; T0 = 10._rk; rho0 = 1027._rk; alpha0 = 2e-4_rk; beta0 = 7.5e-4_rk; cp = 3985._rk
   call init_density(nlev)
   call check('linear custom: rho(S0,T0) = rho0', get_rho(S0, T0), rho0)
   call check('linear custom: rho(S0,T0+1)', get_rho(S0, T0+1._rk), rho0*(1._rk - alpha0))
   call check('linear custom: rho(S0+1,T0)', get_rho(S0+1._rk, T0), rho0*(1._rk + beta0))
   call check('linear custom: alpha', get_alpha(0._rk, 0._rk, 0._rk), alpha0)
   call check('linear custom: beta', get_beta(0._rk, 0._rk, 0._rk), beta0)
   call do_density(nlev, S, T, p, pi)
   call check('linear custom: do_density rho_p', rho_p(3), rho0*(1._rk - alpha0*(T(3)-T0) + beta0*(S(3)-S0)))
   do i=0,40
      rho_m(3,i) = get_rho(real(i, rk), 10._rk) - 1000._rk
   end do
   call clean_density()

   open(10, file='eqstate.dat', status='replace', action='write')
   write(10, '(a)') '# salinity  rho-1000: TEOS-10  linear (TEOS-10 at 35, 10)  linear (custom)   at 10 degC'
   do i=0,40
      write(10, '(f6.1,3f14.6)') real(i, rk), (rho_m(m,i), m=1,3)
   end do
   close(10)

   if (nfail > 0) then
      LEVEL0 'test_eqstate: ', nfail, ' check(s) failed'
      stop 1
   end if
   LEVEL0 'test_eqstate: all checks passed (eqstate.dat written)'

contains

   subroutine check(what, value, expected, reltol)
      character(len=*), intent(in) :: what
      real(rk), intent(in) :: value, expected
      real(rk), intent(in), optional :: reltol
      real(rk) :: r
      r = tol
      if (present(reltol)) r = reltol
      if (abs(value - expected) > r*max(abs(expected), 1._rk)) then
         call fail(what)
         LEVEL2 'got ', value, ' expected ', expected
      end if
   end subroutine check

   subroutine fail(what)
      character(len=*), intent(in) :: what
      nfail = nfail + 1
      LEVEL1 'FAILED: ', what
   end subroutine fail

   end program test_eqstate
