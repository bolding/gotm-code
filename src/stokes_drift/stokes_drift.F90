#include"cppdefs.h"
   module stokes_drift
   !! stokes_drift --- Stokes drift
   !!
   !! This module provides subroutines to compute Stokes drift from
   !! various input.
   !!
   !! ### Authors
   !! - Original author(s): Qing Li
   use gotm_kinds, only: rk
   use input
   use settings

   IMPLICIT NONE

   private
   public init_stokes_drift, post_init_stokes_drift, do_stokes_drift, clean_stokes_drift, &
      langmuir_number

   public set_stokes_drift_state, free_stokes_drift_state

   type, public :: type_stokes_drift_state
      !! The state of the Stokes drift module in one water column: the input objects
      !! and the Langmuir numbers. Configuration is shared.
      !! The module-level names point into the *current* state, so existing code works
      !! unchanged; [[set_stokes_drift_state]] makes another column's state current.
      type (type_profile_input), pointer :: usprof => null()
      type (type_profile_input), pointer :: vsprof => null()
      type (type_profile_input), pointer :: dusdz => null()
      type (type_profile_input), pointer :: dvsdz => null()
      type (type_scalar_input), pointer :: us0 => null()
      type (type_scalar_input), pointer :: vs0 => null()
      type (type_scalar_input), pointer :: ds => null()
      type (type_scalar_input), pointer :: uwnd => null()
      type (type_scalar_input), pointer :: vwnd => null()
      real(rk) :: La_Turb = 0._rk
      real(rk) :: La_SL = 0._rk
      real(rk) :: La_SLP_VR12 = 0._rk
      real(rk) :: La_SLP_RWH16 = 0._rk
      real(rk) :: EFactor_LWF16 = 0._rk
      real(rk) :: EFactor_RWH16 = 0._rk
      real(rk) :: theta_WW = 0._rk
      real(rk) :: theta_WL = 0._rk
   end type type_stokes_drift_state

   type (type_stokes_drift_state), public, target, save :: default_stokes_drift_state
      !! The state used by a single simulation (and the initial current state)
   type (type_stokes_drift_state), public, pointer :: current_stokes_drift_state => default_stokes_drift_state
      !! The current state: the state that the module-level names point to, and
      !! the state that the initialisation sets up

   interface init_stokes_drift
      module procedure init_stokes_drift_yaml
   end interface
   type (type_profile_input), public, pointer :: usprof => null() !! Stokes drift profile - x component
   type (type_profile_input), public, pointer :: vsprof => null() !! Stokes drift profile - y component
   type (type_profile_input), public, pointer :: dusdz => null() !! Stokes drift shear - x component
   type (type_profile_input), public, pointer :: dvsdz => null() !! Stokes drift shear - y component
   type (type_scalar_input), public, pointer :: us0 => null(), vs0 => null(), ds => null() !! Surface Stokes drift x and y components, Stokes depth
   type (type_scalar_input), public, pointer :: uwnd => null(), vwnd => null() !! Surface wind for computing Stokes drift
   real(rk), public, pointer :: La_Turb => default_stokes_drift_state%La_Turb !! Turbulent Langmuir number (McWilliams et al., 1997)
   real(rk), public, pointer :: La_SL => default_stokes_drift_state%La_SL !! Surface layer averaged Langmuir number (Harcourt and D'Asaro, 2008)
   real(rk), public, pointer :: La_SLP_VR12 => default_stokes_drift_state%La_SLP_VR12 !! Surface layer averaged and projected Langmuir number (Van Roekel et al., 2012)
   real(rk), public, pointer :: La_SLP_RWH16 => default_stokes_drift_state%La_SLP_RWH16 !! Surface layer averaged and projected Langmuir number (Reichl et al., 2016)
   real(rk), public, pointer :: EFactor_LWF16 => default_stokes_drift_state%EFactor_LWF16 !! Enhancement factor for Langmuir mixing (Li et al., 2016)
   real(rk), public, pointer :: EFactor_RWH16 => default_stokes_drift_state%EFactor_RWH16 !! Enhancement factor for Langmuir mixing (Reichl et al., 2016)
   real(rk), public, pointer :: theta_WW => default_stokes_drift_state%theta_WW, theta_WL => default_stokes_drift_state%theta_WL !! Angles between wind and waves and between wind and Langmuir cells
   integer, parameter        :: NOTHING=0 !! pre-defined parameters
   integer, parameter        :: CONSTANT=1
   integer, parameter        :: FROMFILE=2
   integer, parameter        :: EXPONENTIAL=3
   integer, parameter        :: THEORYWAVE=4
   integer, parameter        :: FROMUS=3
   real(rk), parameter, public    :: pi = 4._rk*atan(1._rk)
!

   contains

   subroutine init_stokes_drift_yaml()
   !! Initialise the stokes_drift module
   !!
   !! The `init_stokes_drift_yaml()` subroutine reads the `gotm.yaml`
   !! file with a number of different Stokes drift input options.
   !!
   !! ### Authors
   !! - Original author(s): Qing Li

   IMPLICIT NONE

   class (type_gotm_settings), pointer :: branch, twig
   LEVEL1 'init_stokes_drift_yaml'

   ! The input objects of a new state (the current state)
   allocate(current_stokes_drift_state%usprof)
   allocate(current_stokes_drift_state%vsprof)
   allocate(current_stokes_drift_state%dusdz)
   allocate(current_stokes_drift_state%dvsdz)
   allocate(current_stokes_drift_state%us0)
   allocate(current_stokes_drift_state%vs0)
   allocate(current_stokes_drift_state%ds)
   allocate(current_stokes_drift_state%uwnd)
   allocate(current_stokes_drift_state%vwnd)
   call set_stokes_drift_state(current_stokes_drift_state)

   branch => settings_store%get_typed_child('waves/stokes_drift', 'observed/prescribed Stokes drift', display=display_advanced)
   call branch%get(us0, 'us0', 'surface Stokes drift in West-East direction', 'm/s',                &
                   method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE, default=0._rk)
   call branch%get(vs0, 'vs0', 'surface Stokes drift in South-North direction', 'm/s',              &
                   method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE, default=0._rk)
   call branch%get(usprof, 'us', 'Stokes drift profile in West-East direction', 'm/s', default=0._rk,    &
                   method_off=NOTHING, method_constant=method_unsupported, method_file=FROMFILE, &
                   extra_options=(/option(EXPONENTIAL, 'exponential profile', 'exponential'), &
                                   option(THEORYWAVE, 'empirical theory-wave of Li et al., 2017', 'empirical')/))
   call branch%get(vsprof, 'vs', 'Stokes drift profile in South-North direction', 'm/s', default=0._rk,  &
                   method_off=NOTHING, method_constant=method_unsupported, method_file=FROMFILE, &
                   extra_options=(/option(EXPONENTIAL, 'exponential profile', 'exponential'), &
                                   option(THEORYWAVE, 'empirical theory-wave of Li et al., 2017', 'empirical')/))
   call branch%get(dusdz, 'dusdz', 'Stokes drift shear in West-East direction', '1/s', default=0._rk,    &
                   method_off=NOTHING, method_constant=method_unsupported, method_file=FROMFILE, &
                   extra_options=(/option(FROMUS, 'compute from us', 'us')/))
   call branch%get(dvsdz, 'dvsdz', 'Stokes drift shear in South-North direction', '1/s', default=0._rk,  &
                   method_off=NOTHING, method_constant=method_unsupported, method_file=FROMFILE, &
                   extra_options=(/option(FROMUS, 'compute from vs', 'vs')/))
   twig => branch%get_typed_child('exponential', 'exponential Stokes drift profile defined by surface value and decay depth')
   call twig%get(ds, 'ds', 'Stokes drift decay depth', 'm',                          &
                 method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE, &
                 minimum=0._rk, default=5._rk)
   twig => branch%get_typed_child('empirical', 'approximate Stokes drift profile from empirical wave spectrum following Li et al., 2017')
   call twig%get(uwnd, 'uwnd', 'surface wind for Stokes drift in West-East direction', 'm/s',     &
                 method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE, default=0._rk)
   call twig%get(vwnd, 'vwnd', 'surface wind for Stokes drift in South-North direction', 'm/s',   &
                 method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE, default=0._rk)

   LEVEL2 'done'

   return

   end subroutine init_stokes_drift_yaml

!-----------------------------------------------------------------------

   subroutine post_init_stokes_drift(nlev)
   !! Initialisation of the Stokes drift variables
   !!
   !! Allocates memory and initialises everything related
   !! to the "stokes_drift" component of GOTM.
   !!
   !! ### Authors
   !! - Original author(s): Qing Li

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   LEVEL1 'post_init_stokes_drift'

   LEVEL2 'allocation stokes_drift memory..'

   ! surface Stokes drift

   call register_input(us0)
   call register_input(vs0)
   ! Stokes drift profile
   call register_input(usprof)
   call register_input(vsprof)
   ! Stokes drift shear profile
   call register_input(dusdz)
   call register_input(dvsdz)

   select case (usprof%method)
      case (NOTHING)
         LEVEL2 'Stokes drift profile off.'
      case (FROMFILE)
         LEVEL2 'Reading Stokes drift profile from file.'
      case (EXPONENTIAL)
         LEVEL2 'Using exponential Stokes drift profile.'
         call register_input(ds)
      case (THEORYWAVE)
         LEVEL2 'Using Stokes drift profile approximated by the theory-wave approach of Li et al. (2017)'
         call register_input(uwnd)
         call register_input(vwnd)
      case (CONSTANT)
         LEVEL1 'The following us_prof_method has yet been supported: ', usprof%method
         error stop 'init_stokes_drift()'
      case default
         LEVEL1 'A non-valid us_prof_method has been given ', usprof%method
         error stop 'init_stokes_drift()'
   end select

   ! Langmuir number
   La_Turb = 1._rk/SMALL
   La_SL = 1._rk/SMALL
   La_SLP_VR12 = 1._rk/SMALL
   La_SLP_RWH16 = 1._rk/SMALL
   theta_WW = 0._rk
   theta_WL = 0._rk
   EFactor_LWF16 = 1._rk
   EFactor_RWH16 = 1._rk

   LEVEL2 'done.'

   return

   end subroutine post_init_stokes_drift

!-----------------------------------------------------------------------

   subroutine do_stokes_drift(nlev,z,zi,gravity,u10,v10)
   !! Calculate the Stokes drift profile
   !!
   !! A wrapper for all the subroutines to calculate the Stokes drift profile.
   !!
   !! ### Authors
   !! - Original author(s): Qing Li

   IMPLICIT NONE

   ! number of grid
   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   ! depth at the grid center and interface
   real(rk), intent(in) :: z(0:nlev)
      !! Height of layer centres above bottom (m)
   real(rk), intent(in) :: zi(0:nlev)
      !! Height of layer interfaces above bottom (m)
   ! gravity (m/s^2)
   real(rk), intent(in) :: gravity
      !! Gravitational acceleration (m/s^2)
   ! 10-meter wind (m/s)
   real(rk), intent(in) :: u10
      !! x-component of wind speed at 10 m height (m/s)
   real(rk), intent(in) :: v10
      !! y-component of wind speed at 10 m height (m/s)
   integer                   :: k
   real(rk)                  :: ustran

   ! Stokes drift profile

   select case (usprof%method)
      case (EXPONENTIAL)
         call stokes_drift_exp(nlev,z,zi)
      case (THEORYWAVE)
         if (uwnd%method .eq. NOTHING) then
            call stokes_drift_theory(nlev,z,zi,u10,v10,gravity)
         else
            call stokes_drift_theory(nlev,z,zi,uwnd%value,vwnd%value,gravity)
         endif
      case DEFAULT
         ! surface Stokes drift from the profile, unless us0 and vs0 are given
         if (us0%method .eq. NOTHING .and. vs0%method .eq. NOTHING) then
            us0%value = usprof%data(nlev)
            vs0%value = vsprof%data(nlev)
         end if
         ! Stokes transport
         ustran = 0._rk
         do k=1,nlev
            ustran = ustran + sqrt(usprof%data(k)**2+vsprof%data(k)**2)*(zi(k)-zi(k-1))
         end do
         ds%value = ustran/max(SMALL, sqrt(us0%value**2._rk+vs0%value**2._rk))
   end select

   ! Stokes shear
   if (dusdz%method .eq. FROMUS) then
      do k=1,nlev-1
         dusdz%data(k) = (usprof%data(k+1)-usprof%data(k))/(z(k+1)-z(k))
         dvsdz%data(k) = (vsprof%data(k+1)-vsprof%data(k))/(z(k+1)-z(k))
      end do
      dusdz%data(0   ) = dusdz%data(1     )
      dusdz%data(nlev) = dusdz%data(nlev-1)
      dvsdz%data(0   ) = dvsdz%data(1     )
      dvsdz%data(nlev) = dvsdz%data(nlev-1)
   endif

   return

   end subroutine do_stokes_drift

!-----------------------------------------------------------------------

   subroutine langmuir_number(nlev,zi,hsw,u_taus,hbl,u10,v10)
   !! Compute the Langmuir number from the Stokes drift profile
   !!
   !! This routine computes the Langmuir number the enhancement factor
   !! for Langmuir mixing
   !!
   !! ### Authors
   !! - Original author(s): Qing Li

   IMPLICIT NONE

   ! number of grid
   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   ! depth at the grid interface
   real(rk), intent(in) :: zi(0:nlev)
      !! Height of layer interfaces above bottom (m)
   ! significant wave height (m)
   real(rk), intent(in) :: hsw
      !! Significant wave height (m)
   ! friction velocity (m/s)
   real(rk), intent(in) :: u_taus
      !! Surface friction velocity (m/s)
   ! boundary layer depth (m)
   real(rk), intent(in) :: hbl
      !! Boundary layer depth (m)
   ! 10-meter wind (m/s)
   real(rk), intent(in) :: u10
      !! x-component of wind speed at 10 m height (m/s)
   real(rk), intent(in) :: v10
      !! y-component of wind speed at 10 m height (m/s)
   real(rk), parameter                 :: kappa = 0.4_rk
   integer                             :: k, ksl, kbl
   real(rk)                            :: ussl, vssl, us_srf
   real(rk)                            :: hsl, dz, z0

!  magnitude of surface Stokes drift

   us_srf = sqrt(us0%value**2._rk+vs0%value**2._rk)

!  surface layer
   hsl = 0.2_rk*hbl

!  determine which layer contains surface layer
   ksl = 1
   do k = nlev,1,-1
      if (zi(nlev)-zi(k-1) .ge. hsl) then
         ksl = k
         exit
      end if
   end do

!  determine which layer contains boundary layer
   kbl = 1
   do k = nlev,1,-1
      if (zi(nlev)-zi(k-1) .ge. hbl) then
         kbl = k
         exit
      end if
   end do

!  calculate the surface layer averaged Stokes drift
   if (ksl < nlev) then
      ussl =   usprof%data(ksl)*(hsl-(zi(nlev)-zi(ksl)))
      vssl =   vsprof%data(ksl)*(hsl-(zi(nlev)-zi(ksl)))
      do k = nlev,ksl+1,-1
         dz = zi(k)-zi(k-1)
         ussl = ussl + usprof%data(k)*dz
         vssl = vssl + vsprof%data(k)*dz
      end do
      ussl = ussl/hsl
      vssl = vssl/hsl
   else
      ussl = usprof%data(nlev)
      vssl = vsprof%data(nlev)
   end if

   if (us_srf .gt. 1e-4_rk .and. u_taus .gt. 1e-4_rk) then
      ! turbulent Langmuir number (McWilliams et al., 1997)
      La_Turb = sqrt(u_taus/us_srf)
      ! surface layer averaged Langmuir number (Harcourt and D'Asaro, 2008)
      La_SL = sqrt(u_taus/abs(sqrt(ussl**2+vssl**2) &
                         -sqrt(usprof%data(kbl)**2+vsprof%data(kbl)**2) &
                         +SMALL*SMALL))
      ! angles between wind and waves
      theta_WW = atan2(vssl,ussl)-atan2(v10,u10)
      ! angles between wind and LCs
      ! (approximate from law of the wall, Van Roekel et al., 2012)
      z0 = max(0.02_rk, hsw)*4._rk
      theta_WL = atan(sin(theta_WW) &
            /(u_taus/us_srf/kappa*log(max(hbl/z0,1._rk))+cos(theta_WW)))
      ! surface layer averaged and projected Langmuir number (Van Roekel et al., 2012)
      La_SLP_VR12 = La_SL*sqrt(abs(cos(theta_WL))/(abs(cos(theta_WW-theta_WL))+SMALL))
      ! surface layer averaged and projected Langmuir number (Reichl et al., 2016)
      La_SLP_RWH16 = La_SL*sqrt(1._rk/(abs(cos(theta_WW-theta_WL))+SMALL))
   else
      La_Turb = 1._rk/SMALL
      La_SL = 1._rk/SMALL
      La_SLP_VR12 = 1._rk/SMALL
      La_SLP_RWH16 = 1._rk/SMALL
      theta_WW = 0._rk
      theta_WL = 0._rk
   end if

   ! enhancement factor for Langmuir mixing (Li et al., 2016)
   EFactor_LWF16 = min(2.0_rk, abs(cos(theta_WL)) &
                 *sqrt(1._rk+(1.5_rk*La_SLP_VR12)**(-2)+(5.4_rk*La_SLP_VR12)**(-4)))
   ! enhancement factor for Langmuir mixing (Reichl et al., 2016)
   EFactor_RWH16 = min(2.25_rk, 1._rk + 1._rk/La_SLP_RWH16)

   end subroutine langmuir_number

!-----------------------------------------------------------------------

   subroutine clean_stokes_drift()
   !! Return the surface Stokes drift values to their initial state, so that a next
   !! simulation in the same process (Python front end) starts as the first did.
   !! The profiles are reallocated when they are registered again.

   IMPLICIT NONE

   call free_stokes_drift_state(default_stokes_drift_state)
   ! Back to the initial state, so that a next simulation in the same process
   ! starts as the first did
   default_stokes_drift_state = type_stokes_drift_state()
   call set_stokes_drift_state(default_stokes_drift_state)
   end subroutine clean_stokes_drift

!-----------------------------------------------------------------------

   subroutine set_stokes_drift_state(state)
   !! Make `state` the current state: the module-level names point to its variables.
   !! `state` must be a target that outlives its use.

   IMPLICIT NONE

   type (type_stokes_drift_state), target, intent(inout) :: state
      !! State of the column to work on
   current_stokes_drift_state => state
   usprof => state%usprof
   vsprof => state%vsprof
   dusdz => state%dusdz
   dvsdz => state%dvsdz
   us0 => state%us0
   vs0 => state%vs0
   ds => state%ds
   uwnd => state%uwnd
   vwnd => state%vwnd
   La_Turb => state%La_Turb
   La_SL => state%La_SL
   La_SLP_VR12 => state%La_SLP_VR12
   La_SLP_RWH16 => state%La_SLP_RWH16
   EFactor_LWF16 => state%EFactor_LWF16
   EFactor_RWH16 => state%EFactor_RWH16
   theta_WW => state%theta_WW
   theta_WL => state%theta_WL
   end subroutine set_stokes_drift_state

!-----------------------------------------------------------------------

   subroutine free_stokes_drift_state(state)
   !! Release the input objects of `state` (make another state current first if
   !! `state` is the current one)

   IMPLICIT NONE

   type (type_stokes_drift_state), intent(inout) :: state
      !! State to release
   if (associated(state%usprof)) deallocate(state%usprof)
   if (associated(state%vsprof)) deallocate(state%vsprof)
   if (associated(state%dusdz)) deallocate(state%dusdz)
   if (associated(state%dvsdz)) deallocate(state%dvsdz)
   if (associated(state%us0)) deallocate(state%us0)
   if (associated(state%vs0)) deallocate(state%vs0)
   if (associated(state%ds)) deallocate(state%ds)
   if (associated(state%uwnd)) deallocate(state%uwnd)
   if (associated(state%vwnd)) deallocate(state%vwnd)
   end subroutine free_stokes_drift_state


   end module stokes_drift

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
