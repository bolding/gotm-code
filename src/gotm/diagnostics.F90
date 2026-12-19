#include"cppdefs.h"
   module diagnostics
   !! diagnostics --- additional diagnostics
   !!
   !! This module calculates different diagnostics. It is very easy to extend
   !! the number of diagnostics calculated - and have those newly defined
   !! values saved in a file. In addition to adding the variable as a public
   !! variable in this module - like e.g. ekin - add an appropriate line in
   !! register_all_variables.F90 - use agin ekin as example.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Jorn Bruggeman and Hans Burchard
   !! - !PRIVATE DATA MEMBERS:
   use gotm_kinds, only: rk

   IMPLICIT NONE

   private
   public init_diagnostics, do_diagnostics, clean_diagnostics
   public set_diagnostics_state, clone_diagnostics_state, free_diagnostics_state
   type, public :: type_diagnostics_state
      !! The state of the diagnostics in one water column: the variables that change during a
      !! simulation. Configuration (the other variables of this module) is shared.
      !! The module-level names point into the *current* state, so existing code works
      !! unchanged; [[set_diagnostics_state]] makes another column's state current.
      real(rk), dimension(:), pointer, contiguous :: taux => null()
      real(rk), dimension(:), pointer, contiguous :: tauy => null()
      real(rk) :: ekin = 0._rk
      real(rk) :: epot = 0._rk
      real(rk) :: eturb = 0._rk
      real(rk) :: epot0 = 0._rk
      real(rk) :: mld_surf = 0._rk
      real(rk) :: mld_bott = 0._rk
   end type type_diagnostics_state

   type (type_diagnostics_state), public, target, save :: default_diagnostics_state
      !! The state used by a single simulation (and the initial current state)
   type (type_diagnostics_state), public, pointer :: current_diagnostics_state => default_diagnostics_state
      !! The current state: the state that the module-level names point to, and
      !! the state that the initialisation sets up
   real(rk), public, pointer :: ekin => default_diagnostics_state%ekin
   real(rk), public, pointer :: epot => default_diagnostics_state%epot
   real(rk), public, pointer :: eturb => default_diagnostics_state%eturb
   real(rk), pointer :: epot0 => default_diagnostics_state%epot0
   real(rk), public, dimension(:), pointer, contiguous :: taux => null(), tauy => null()
   integer, public                     :: mld_method=2
   real(rk), public, pointer :: mld_surf => default_diagnostics_state%mld_surf
   real(rk), public, pointer :: mld_bott => default_diagnostics_state%mld_bott
   real(rk)                            :: diff_k = 1e-05_rk
   real(rk)                            :: Ri_crit = 0.5_rk

   contains
   subroutine init_diagnostics(nlev)
   !! Initialize various diagnostic/integrated variables
   !!
   !! This subroutine initializes the following diagnostic/integrated variables.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   integer                   :: rc

   epot0=epot

   allocate(taux(0:nlev),stat=rc)
   if (rc /= 0) error stop 'diagnostics: Error allocating (taux)'
   taux = 0._rk
   allocate(tauy(0:nlev),stat=rc)
   if (rc /= 0) error stop 'diagnostics: Error allocating (tauy)'
   tauy = 0._rk

   ! The arrays just allocated belong to the default state
   current_diagnostics_state%taux => taux
   current_diagnostics_state%tauy => tauy

   return
   end subroutine init_diagnostics

!-----------------------------------------------------------------------

   subroutine do_diagnostics(nlev)
   !! Compute various diagnostic/integrated variables
   !!
   !! This subroutine calculates the following diagnostic/integrated variables.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   use airsea_driver,only: tx,ty
   use density,      only: rho0
   use meanflow,     only: drag
   use meanflow,     only: h,u,v,NN,SS,buoy
   use stokes_drift, only: dusdz, dvsdz
   use turbulence,   only: turb_method
   use turbulence,   only: num, nucl
   use turbulence,   only: tke
   use turbulence,   only: Rig

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   real(rk)                  :: z
   integer                   :: i
   integer                   :: j(1)

!  gradient Richardson number

   Rig  = NN/(SS  + 1.E-10_rk)

   select case(mld_method)
      case(1)          ! MLD according to TKE criterium
         if (turb_method.ne.100) then
            mld_surf = 0._rk
            do i=nlev,1,-1
               if (tke(i) .lt. diff_k) exit
               mld_surf=mld_surf+h(i)
            end do
            mld_bott = 0._rk
            do i=1,nlev
               if (tke(i) .lt. diff_k) exit
               mld_bott=mld_bott+h(i)
            end do
         else
            mld_surf = 0._rk
            mld_bott = 0._rk
         endif
      case(2)          ! MLD according to critical Ri number
         mld_surf    = h(nlev)
         do i=nlev-1,1,-1
            if (Rig(i) .gt. Ri_crit) exit
            mld_surf=mld_surf+h(i)
         end do
      case(3)          ! MLD according to maxiumun NN
         j = maxloc(NN(1:nlev))
         mld_surf = sum(h(j(1):nlev))
         mld_bott = 0._rk
      case default
   end select

   ! Turbulent momentum fluxes
   taux(nlev) = -tx
   tauy(nlev) = -ty
   do i=nlev-1,1,-1
      taux(i)=-num(i)*(u(i+1)-u(i))/(0.5_rk*(h(i+1)+h(i)))                &
              -nucl(i)*dusdz%data(i)
      tauy(i)=-num(i)*(v(i+1)-v(i))/(0.5_rk*(h(i+1)+h(i)))                &
              -nucl(i)*dvsdz%data(i)
   end do
   taux(0)=-drag(1)*u(1)*sqrt(u(1)**2+v(1)**2)
   tauy(0)=-drag(1)*v(1)*sqrt(u(1)**2+v(1)**2)

   ekin=0._rk
   epot=0._rk
   eturb=0._rk
   z=0._rk
   do i=1,nlev
      z=z-0.5_rk*h(i)
      ekin=ekin+0.5_rk*h(i)*(u(i)**2+v(i)**2)
      eturb=eturb+0.5_rk*h(i)*(tke(i)+tke(i-1))
      epot=epot+h(i)*buoy(i)*z
      z=z-0.5_rk*h(i)
   end do
   epot=epot-epot0
   ekin=ekin*rho0
   epot=epot*rho0
   eturb=eturb*rho0

   return
   end subroutine do_diagnostics

!-----------------------------------------------------------------------

   subroutine clean_diagnostics
   !! Clean various diagnostic/integrated variables
   !!
   !! This subroutine initializes the following diagnostic/integrated variables.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   call set_diagnostics_state(default_diagnostics_state)
   if (associated(taux)) deallocate(taux)
   if (associated(tauy)) deallocate(tauy)

   ! Back to the initial state, so that a next simulation in the same process
   ! starts as the first did
   default_diagnostics_state = type_diagnostics_state()
   call set_diagnostics_state(default_diagnostics_state)

   return
   end subroutine clean_diagnostics

!-----------------------------------------------------------------------

   subroutine set_diagnostics_state(state)
   !! Make `state` the current state: the module-level names point to its variables.
   !! `state` must be a target that outlives its use.

   IMPLICIT NONE

   type (type_diagnostics_state), target, intent(inout) :: state
      !! State of the column to work on
   current_diagnostics_state => state
   taux => state%taux
   tauy => state%tauy
   ekin => state%ekin
   epot => state%epot
   eturb => state%eturb
   epot0 => state%epot0
   mld_surf => state%mld_surf
   mld_bott => state%mld_bott
   end subroutine set_diagnostics_state

!-----------------------------------------------------------------------

   subroutine clone_diagnostics_state(src, dst)
   !! Create the state of a new column as a copy of `src`; `dst` gets its own arrays

   IMPLICIT NONE

   type (type_diagnostics_state), intent(in)    :: src
      !! State to copy
   type (type_diagnostics_state), intent(inout) :: dst
      !! New state (its arrays are allocated here)
   ! a state cloned before gets new arrays: release the old ones
   call free_diagnostics_state(dst)
   if (associated(src%taux)) then
      allocate(dst%taux(lbound(src%taux,1):ubound(src%taux,1)))
      dst%taux = src%taux
   end if
   if (associated(src%tauy)) then
      allocate(dst%tauy(lbound(src%tauy,1):ubound(src%tauy,1)))
      dst%tauy = src%tauy
   end if
   dst%ekin = src%ekin
   dst%epot = src%epot
   dst%eturb = src%eturb
   dst%epot0 = src%epot0
   dst%mld_surf = src%mld_surf
   dst%mld_bott = src%mld_bott
   end subroutine clone_diagnostics_state

!-----------------------------------------------------------------------

   subroutine free_diagnostics_state(state)
   !! Release the arrays of a state created by [[clone_diagnostics_state]] (not the
   !! current state)

   IMPLICIT NONE

   type (type_diagnostics_state), intent(inout) :: state
      !! State to release
   if (associated(state%taux)) deallocate(state%taux)
   if (associated(state%tauy)) deallocate(state%tauy)
   end subroutine free_diagnostics_state

   end module diagnostics

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
