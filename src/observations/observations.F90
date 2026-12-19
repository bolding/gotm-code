#include"cppdefs.h"
   module observations
   !! observations --- the 'real' world
   !!
   !! This module provides the necessary subroutines for communicating
   !! "observations" to GOTM.
   !! The module operates according to the general philosophy used in GOTM,
   !! i.e. it provides `init_observations()` to be called in the overall
   !! initialisation routine and `get_all_obs()` to be called in the time
   !! loop to actually obtain the "observations".
   !! In addition to these subroutines the module also provides two routines
   !! for reading scalar-type observations and profile-type observations.
   !! Each observation has a date stamp with the format `yyyy-mm-dd hh:dd:mm`.
   !! The module uses the `time` module (see [[time]])
   !! to convert the time string to the
   !! internal time representation of GOTM.
   !! Profiles are interpolated to the actual GOTM model grid.
   !! Free format is used for reading-in the actual data.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard
   use gotm_kinds, only: rk
   use input
   use settings

   IMPLICIT NONE

   private
   public init_observations, post_init_observations, get_all_obs, clean_observations

   public set_observations_state, free_observations_state

   type, public :: type_observations_state
      !! The state of the observations module in one water column: the input objects
      !! (prescribed profiles and scalars, which the input readers update) and the
      !! relaxation and internal pressure gradient profiles. Configuration (the other
      !! variables of this module) is shared.
      !! The module-level names point into the *current* state, so existing code works
      !! unchanged; [[set_observations_state]] makes another column's state current.
      type (type_profile_input), pointer :: sprof_input => null()
      type (type_profile_input), pointer :: tprof_input => null()
      type (type_profile_input), pointer :: o2_prof_input => null()
      type (type_profile_input), pointer :: dsdx_input => null()
      type (type_profile_input), pointer :: dsdy_input => null()
      type (type_profile_input), pointer :: dtdx_input => null()
      type (type_profile_input), pointer :: dtdy_input => null()
      type (type_profile_input), pointer :: uprof_input => null()
      type (type_profile_input), pointer :: vprof_input => null()
      type (type_profile_input), pointer :: epsprof_input => null()
      type (type_scalar_input), pointer :: zeta_input => null()
      type (type_scalar_input), pointer :: dpdx_input => null()
      type (type_scalar_input), pointer :: dpdy_input => null()
      type (type_scalar_input), pointer :: h_press_input => null()
      type (type_scalar_input), pointer :: w_adv_input => null()
      type (type_scalar_input), pointer :: w_height_input => null()
      type (type_scalar_input), pointer :: A_input => null()
      type (type_scalar_input), pointer :: g1_input => null()
      type (type_scalar_input), pointer :: g2_input => null()
      type (type_scalar_input), pointer :: Hs_input => null()
      type (type_scalar_input), pointer :: Tz_input => null()
      type (type_scalar_input), pointer :: phiw_input => null()
      real(rk), dimension(:), pointer, contiguous :: idpdx => null()
      real(rk), dimension(:), pointer, contiguous :: idpdy => null()
      real(rk), dimension(:), pointer, contiguous :: SRelaxTau => null()
      real(rk), dimension(:), pointer, contiguous :: TRelaxTau => null()
   end type type_observations_state

   type (type_observations_state), public, target, save :: default_observations_state
      !! The state used by a single simulation (and the initial current state)
   type (type_observations_state), public, pointer :: current_observations_state => default_observations_state
      !! The current state: the state that the module-level names point to, and
      !! the state that the initialisation sets up
#ifdef _PRINTSTATE_
   public print_state_observations
#endif

   interface init_observations
      module procedure init_observations_yaml
   end interface
   integer, public :: initial_salinity_type !! 'observed' salinity profile
   type (type_profile_input), public, pointer :: sprof_input => null()
   integer, public :: initial_temperature_type !! 'observed' temperature profile
   type (type_profile_input), public, pointer :: tprof_input => null()
   type (type_profile_input), public, pointer :: o2_prof_input => null() !! 'observed' oxygen profile
   type (type_profile_input), public, pointer :: dsdx_input => null(), dsdy_input => null() !! 'observed' horizontal salinity gradients
   type (type_profile_input), public, pointer :: dtdx_input => null(), dtdy_input => null() !! 'observed' horizontal temperature gradients
   real(rk), public, dimension(:), pointer, contiguous :: idpdx => null(), idpdy => null() !! internal horizontal pressure gradients
   type (type_profile_input), public, pointer :: uprof_input => null(), vprof_input => null() !! horizontal velocity profiles
   type (type_profile_input), public, pointer :: epsprof_input => null() !! observed profile of turbulent dissipation rates
   real(rk), public, dimension(:), pointer, contiguous :: SRelaxTau => null() !! relaxation times for salinity and temperature
   real(rk), public, dimension(:), pointer, contiguous :: TRelaxTau => null()
   type (type_scalar_input), public, pointer :: zeta_input => null(), dpdx_input => null(), dpdy_input => null(), h_press_input => null() !! sea surface elevation, sea surface gradients and height of velocity obs.
   type (type_scalar_input), public, pointer :: w_adv_input => null(), w_height_input => null() !! vertical advection velocity
   type (type_scalar_input), public, pointer :: A_input => null(), g1_input => null(), g2_input => null() !! Parameters for water classification - default Jerlov type I
   real(rk)                  :: z_s1,s_1,z_s2,s_2 !! ------------------------------------------------------------------------------ the following data are not all public, but have been included for clarity here ------------------------------------------------------------------------------ Salinity profile(s)
   real(rk)                  :: s_obs_NN
   real(rk)                  :: SRelaxTauM
   real(rk)                  :: SRelaxTauS
   real(rk)                  :: SRelaxTauB
   real(rk)                  :: SRelaxSurf
   real(rk)                  :: SRelaxBott
   real(rk)                  :: z_t1,t_1,z_t2,t_2 !! Temperature profile(s)
   real(rk)                  :: t_obs_NN
   real(rk)                  :: TRelaxTauM
   real(rk)                  :: TRelaxTauS
   real(rk)                  :: TRelaxTauB
   real(rk)                  :: TRelaxSurf
   real(rk)                  :: TRelaxBott
   integer, public           :: ext_press_mode !! External pressure
   real(rk), public          :: PeriodM
   real(rk), public          :: AmpMu
   real(rk), public          :: AmpMv
   real(rk), public          :: PhaseMu
   real(rk), public          :: PhaseMv
   real(rk), public          :: PeriodS
   real(rk), public          :: AmpSu
   real(rk), public          :: AmpSv
   real(rk), public          :: PhaseSu
   real(rk), public          :: PhaseSv
   integer, public           :: int_press_type !! Internal pressure
   logical, public           :: s_adv
   logical, public           :: t_adv
   integer, public           :: plume_type !! Plume
   real(rk), public          :: plume_slope_x
   real(rk), public          :: plume_slope_y
   integer                   :: extinct_method !! Light extinction
   integer, public           :: w_adv_discr !! Vertical advection velocity
   real(rk), public          :: period_1 !! Sea surface elevations
   real(rk), public          :: amp_1
   real(rk), public          :: phase_1
   real(rk), public          :: period_2
   real(rk), public          :: amp_2
   real(rk), public          :: phase_2
   type (type_scalar_input), public, pointer :: Hs_input => null() !! Wind waves - 'wave_nml'
   type (type_scalar_input), public, pointer :: Tz_input => null()
   type (type_scalar_input), public, pointer :: phiw_input => null()
   integer                   :: vel_prof_method !! Observed velocity profile profiles - typically from ADCP
   CHARACTER(LEN=PATH_MAX)   :: vel_prof_file
   real(rk), public          :: vel_relax_tau
   real(rk), public          :: vel_relax_ramp
   integer                   :: e_prof_method !! Observed dissipation profiles
   real(rk)                  :: e_obs_const
   CHARACTER(LEN=PATH_MAX)   :: e_prof_file
   real(rk), public          :: b_obs_surf,b_obs_NN !! Buoyancy
   real(rk), public          :: b_obs_sbf
   real(rk),public, parameter:: pi=acos(-1._rk)
   integer, parameter        :: NOTHING=0 !! pre-defined parameters
   integer, parameter        :: ANALYTICAL=1
   integer, parameter        :: CONSTANT=1
   integer, parameter        :: FROMFILE=2
   integer, parameter        :: CONST_PROF=1
   integer, parameter        :: TWO_LAYERS=2
   integer, parameter        :: CONST_NN=3
   integer, parameter        :: ANALYTICAL_OFFSET=10
!
   character(len=128)         :: cbuf

   contains

   subroutine init_observations_yaml()
   !! Initialise the observation module
   !!
   !! The `init_observations()` subroutine basically reads the observation
   !! section in `gotm.yaml`
   !! In this routine also memory is allocated to hold the 'observations'.
   !! Finally, all variables are initialised to sane values, either by
   !! reading from files, by prescribing constant values, or by using analytical
   !! expressions.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   use util, only: UPSTREAM, P2, MUSCL, Superbee, P2_PDM

   IMPLICIT NONE

   class (type_gotm_settings), pointer :: branch, twig, leaf, leaf2
   LEVEL1 'init_observations_yaml'

   ! The input objects of a new state (the current state)
   allocate(current_observations_state%sprof_input)
   allocate(current_observations_state%tprof_input)
   allocate(current_observations_state%o2_prof_input)
   allocate(current_observations_state%dsdx_input)
   allocate(current_observations_state%dsdy_input)
   allocate(current_observations_state%dtdx_input)
   allocate(current_observations_state%dtdy_input)
   allocate(current_observations_state%uprof_input)
   allocate(current_observations_state%vprof_input)
   allocate(current_observations_state%epsprof_input)
   allocate(current_observations_state%zeta_input)
   allocate(current_observations_state%dpdx_input)
   allocate(current_observations_state%dpdy_input)
   allocate(current_observations_state%h_press_input)
   allocate(current_observations_state%w_adv_input)
   allocate(current_observations_state%w_height_input)
   allocate(current_observations_state%A_input)
   allocate(current_observations_state%g1_input)
   allocate(current_observations_state%g2_input)
   allocate(current_observations_state%Hs_input)
   allocate(current_observations_state%Tz_input)
   allocate(current_observations_state%phiw_input)
   call set_observations_state(current_observations_state)

   call settings_store%get(tprof_input, 'temperature', 'temperature profile used for initialization and optionally relaxation', 'Celsius', &
                   extra_options=(/option(ANALYTICAL_OFFSET + TWO_LAYERS, 'two layers with linear gradient in between', 'two_layer'), option(ANALYTICAL_OFFSET + CONST_NN, 'from salinity and buoyancy frequency', 'buoyancy')/), default=0._rk, method_off=NOTHING, method_constant=ANALYTICAL_OFFSET + CONST_PROF, pchild=branch)
   call branch%get(initial_temperature_type, 'type', 'temperature measure', &
                   options=(/option(1, 'In-situ','in-situ'), option(2, 'Potential','potential'), option(3, 'Conservative','conservative')/), default=1)
   twig => branch%get_typed_child('two_layer')
   call twig%get(z_t1, 'z_s', 'depth where upper layer ends', 'm', &
                   minimum=0._rk,default=0._rk)
   call twig%get(t_1, 't_s', 'upper layer temperature', 'Celsius', &
                   minimum=-2._rk,maximum=40._rk,default=0._rk)
   call twig%get(z_t2, 'z_b', 'depth where lower layer begins', 'm', &
                   minimum=0._rk,default=0._rk)
   call twig%get(t_2, 't_b', 'lower layer temperature', 'Celsius', &
                   minimum=-2._rk,maximum=40._rk,default=0._rk)
   call branch%get(t_obs_NN, 'NN', 'square of buoyancy frequency', 's^-2', &
                   minimum=0._rk,default=0._rk)
   twig => branch%get_typed_child('relax', 'relax model temperature to observed/prescribed value')
   call twig%get(TRelaxTauM, 'tau', 'time scale for interior layer', 's', &
                   minimum=0._rk,default=1e+15_rk)
   call twig%get(TRelaxSurf, 'h_s', 'height of surface relaxation layer', 'm', &
                   minimum=0._rk,default=0._rk, display=display_advanced)
   call twig%get(TRelaxTauS, 'tau_s', 'time scale for surface layer', 's', &
                   minimum=0._rk,default=1e+15_rk, display=display_advanced)
   call twig%get(TRelaxBott, 'h_b', 'height of bottom relaxation layer', 'm', &
                   minimum=0._rk,default=0._rk, display=display_advanced)
   call twig%get(TRelaxTauB, 'tau_b', 'time scale for bottom layer', 's', &
                   minimum=0._rk,default=1e+15_rk, display=display_advanced)

   call settings_store%get(sprof_input, 'salinity', 'salinity profile used for initialization and optionally relaxation', 'psu', minimum=0._rk, &
                   extra_options=(/option(ANALYTICAL_OFFSET + TWO_LAYERS, 'two layers with linear gradient in between', 'two_layer'), option(ANALYTICAL_OFFSET + CONST_NN, 'from temperature and buoyancy frequency', 'buoyancy')/), default=0._rk, method_off=NOTHING, method_constant=ANALYTICAL_OFFSET + CONST_PROF, pchild=branch)
   call branch%get(initial_salinity_type, 'type', 'salinity measure', &
                   options=(/option(1, 'practical','practical'), option(2, 'Absolute','absolute')/), default=1)
   twig => branch%get_typed_child('two_layer')
   call twig%get(z_s1, 'z_s', 'depth where upper layer ends', 'm', &
                   minimum=0._rk,default=0._rk)
   call twig%get(s_1, 's_s', 'upper layer salinity', 'psu', &
                   minimum=0._rk,maximum=40._rk,default=0._rk)
   call twig%get(z_s2, 'z_b', 'depth where lower layer begins', 'm', &
                   minimum=0._rk,default=0._rk)
   call twig%get(s_2, 's_b', 'lower layer salinity', 'psu', &
                   minimum=0._rk,maximum=40._rk,default=0._rk)
   call branch%get(s_obs_NN, 'NN', 'square of buoyancy frequency', 's^-2', &
                   minimum=0._rk,default=0._rk)
   twig => branch%get_typed_child('relax', 'relax model salinity to observed/prescribed value')
   call twig%get(SRelaxTauM, 'tau', 'time scale for interior layer', 's', &
                   minimum=0._rk,default=1e+15_rk)
   call twig%get(SRelaxSurf, 'h_s', 'height of surface relaxation layer', 'm', &
                   minimum=0._rk,default=0._rk, display=display_advanced)
   call twig%get(SRelaxTauS, 'tau_s', 'time scale for surface layer', 's', &
                   minimum=0._rk,default=1e+15_rk, display=display_advanced)
   call twig%get(SRelaxBott, 'h_b', 'height of bottom relaxation layer', 'm', &
                   minimum=0._rk,default=0._rk, display=display_advanced)
   call twig%get(SRelaxTauB, 'tau_b', 'time scale for bottom layer', 's', &
                   minimum=0._rk,default=1e+15_rk, display=display_advanced)

   twig => settings_store%get_typed_child('light_extinction')
   call twig%get(extinct_method, 'method', 'water type', &
                   options=(/option(1, 'Jerlov type I', 'Jerlov-I'), option(2, 'Jerlov type 1 (upper 50 m)', 'Jerlov-1-50m'), option(3, 'Jerlov type IA', 'Jerlov-IA'), &
                   option(4, 'Jerlov type IB', 'Jerlov-IB'), option(5, 'Jerlov type II', 'Jerlov-II'), option(6, 'Jerlov type III', 'Jerlov-III'), option(7, 'custom', 'custom')/), default=1)
   call twig%get(A_input, 'A', 'non-visible fraction of shortwave radiation', '1', &
                   minimum=0._rk,maximum=1._rk,default=0.7_rk)
   call twig%get(g1_input, 'g1', 'e-folding depth of non-visible shortwave radiation', 'm', &
                   minimum=0._rk,default=0.4_rk)
   call twig%get(g2_input, 'g2', 'e-folding depth of visible shortwave radiation', 'm', &
                   minimum=0._rk,default=8._rk)

   branch => settings_store%get_typed_child('mimic_3d', 'effects of horizontal gradients')

   twig => branch%get_typed_child('ext_pressure', 'external pressure')
   call twig%get(ext_press_mode, 'type', 'pressure metric', options=(/option(0, 'horizontal gradient in surface elevation', 'elevation'), option(1, 'horizontal velocities at given height above bed', 'velocity'), option(2, 'vertically averaged horizontal velocities', 'average_velocity')/), default=0)

   call twig%get(dpdx_input, 'dpdx', 'pressure in West-East direction', '', &
                   default=0._rk, extra_options=(/option(ANALYTICAL, 'from tidal constituents', 'tidal')/), pchild=leaf)
   leaf2 => leaf%get_typed_child('tidal', 'tidal constituents')
   call leaf2%get(AmpMu, 'amp_1', 'amplitude of 1st harmonic', '', &
                   default=0._rk)
   call leaf2%get(PhaseMu, 'phase_1', 'phase of 1st harmonic', 's', &
                   default=0._rk)
   call leaf2%get(AmpSu, 'amp_2', 'amplitude of 2nd harmonic', '', &
                   default=0._rk)
   call leaf2%get(PhaseSu, 'phase_2', 'phase of 2nd harmonic', 's', &
                   default=0._rk)

   call twig%get(dpdy_input, 'dpdy', 'pressure in South-North direction', '', &
                   default=0._rk, extra_options=(/option(ANALYTICAL, 'from tidal constituents', 'tidal')/), pchild=leaf)
   leaf2 => leaf%get_typed_child('tidal', 'tidal constituents')
   call leaf2%get(AmpMv, 'amp_1', 'amplitude of 1st harmonic', '', &
                   default=0._rk)
   call leaf2%get(PhaseMv, 'phase_1', 'phase of 1st harmonic', 's', &
                   default=0._rk)
   call leaf2%get(AmpSv, 'amp_2', 'amplitude of 2nd harmonic', '', &
                   default=0._rk)
   call leaf2%get(PhaseSv, 'phase_2', 'phase of 2nd harmonic', 's', &
                   default=0._rk)

   call twig%get(h_press_input, 'h', 'height above bed', 'm', &
                   minimum=0._rk,default=0._rk)
   
   call twig%get(PeriodM, 'period_1', 'period of 1st tidal harmonic (eg. M2-tide)', 's', &
                   default=44714._rk)
   call twig%get(PeriodS, 'period_2', 'period of 2nd tidal harmonic (eg. S2-tide)', 's', &
                   default=43200._rk)

   twig => branch%get_typed_child('int_pressure', 'internal pressure')
   call twig%get(int_press_type, 'type', 'method', options=(/option(0, 'None', 'none'), option(1, 'prescribed horiztonal gradients of T and S','gradients'), option(2, 'surface or bottom plume','plume')/), default=0)
   leaf => twig%get_typed_child('gradients', 'horizontal salinity and temperature gradients')
   call leaf%get(dtdx_input, 'dtdx', 'temperature gradient in West-East direction', 'Celsius/m', default=0._rk, method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE)
   call leaf%get(dtdy_input, 'dtdy', 'temperature gradient in South-North direction', 'Celsius/m', default=0._rk, method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE)
   call leaf%get(dsdx_input, 'dsdx', 'salinity gradient in West-East direction', 'psu/m', default=0._rk, method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE)
   call leaf%get(dsdy_input, 'dsdy', 'salinity gradient in South-North direction', 'psu/m', default=0._rk, method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE)

   leaf => twig%get_typed_child('plume', 'surface or bottom plume')
   call leaf%get(plume_type, 'type', 'plume type', options=(/option(1, 'buoyant surface-attached','surface'), option(2, 'dense bottom-attached','bottom')/), default=2)
   call leaf%get(plume_slope_x, 'x_slope', 'plume slope in West-East direction', '-',   default=0._rk)
   call leaf%get(plume_slope_y, 'y_slope', 'plume slope in South-North direction', '-', default=0._rk)

   call twig%get(t_adv, 't_adv', 'horizontally advect temperature', default=.false.)
   call twig%get(s_adv, 's_adv', 'horizontally advect salinity', default=.false.)

   call branch%get(zeta_input, 'zeta', 'surface elevation', 'm', default=0._rk, extra_options=(/option(ANALYTICAL, 'from tidal constituents', 'tidal')/), pchild=twig)
   leaf => twig%get_typed_child('tidal', 'tidal constituents')
   call leaf%get(period_1, 'period_1', 'period of 1st harmonic (eg. M2-tide)', 's', &
                   default=44714._rk)
   call leaf%get(amp_1, 'amp_1', 'amplitude of 1st harmonic', 'm', &
                   default=0._rk)
   call leaf%get(phase_1, 'phase_1', 'phase of 1st harmonic', 's', &
                   default=0._rk)
   call leaf%get(period_2, 'period_2', 'period of 2nd harmonic (eg. S2-tide)', 's', &
                   default=43200._rk)
   call leaf%get(amp_2, 'amp_2', 'amplitude of 2nd harmonic', 'm', &
                   default=0._rk)
   call leaf%get(phase_2, 'phase_2', 'phase of 2nd harmonic', 's', &
                   default=0._rk)

   twig => settings_store%get_typed_child('velocities', 'observed/prescribed horizontal velocities', display=display_advanced)
   call twig%get(uprof_input, 'u', 'velocity in West-East direction', 'm/s', default=0._rk, &
                   method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE)
   call twig%get(vprof_input, 'v', 'velocity in South-North direction', 'm/s', default=0._rk, &
                   method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE)
   leaf => twig%get_typed_child('relax', 'relax model velocities towards observed/prescribed value')
   call leaf%get(vel_relax_tau, 'tau', 'time scale', 's', &
                   minimum=0._rk,default=1.e15_rk)
   call leaf%get(vel_relax_ramp, 'ramp', 'duration of initial relaxation period', 's', &
                   minimum=0._rk,default=1.e15_rk)

   twig => branch%get_typed_child('w', 'vertical velocity')
   call twig%get(w_adv_input, 'max', 'maximum velocity', 'm/s', &
      default=0._rk, method_off=NOTHING, method_constant=CONSTANT, method_file=FROMFILE)
   call twig%get(w_height_input, 'height', 'height of maximum velocity', 'm', &
      default=0._rk, method_constant=CONSTANT, method_file=FROMFILE)
   call twig%get(w_adv_discr, 'adv_discr', 'vertical advection scheme', options=&
             (/ option(UPSTREAM, 'first-order upstream', 'upstream'), option(P2, 'third-order upstream-biased polynomial', 'P2'), &
                option(Superbee, 'third-order TVD with Superbee limiter', 'Superbee'), option(MUSCL, 'third-order TVD with MUSCL limiter', 'MUSCL'), &
                option(P2_PDM, 'third-order TVD with ULTIMATE QUICKEST limiter', 'P2_PDM') /), default=P2_PDM)

   twig => settings_store%get_typed_child('waves')
   call twig%get(Hs_input, 'Hs', 'significant wave-height', 'm', &
                   minimum=0._rk,default=0._rk)
   call twig%get(Tz_input, 'Tz', 'mean zero-crossing period', 's', &
                   minimum=0._rk,default=0._rk)
   call twig%get(phiw_input, 'phiw', 'mean direction', '-', &
                   minimum=0._rk,maximum=360._rk,default=0._rk)

   branch => settings_store%get_typed_child('turbulence')

   call branch%get(epsprof_input, 'epsprof', 'observed dissipation rate', 'W/kg', &
                   method_off=NOTHING, method_constant=method_unsupported, method_file=FROMFILE, display=display_advanced, order=999)

   call settings_store%get(o2_prof_input, 'o2', 'oxygen', '', &
                   method_off=NOTHING, method_constant=method_unsupported, method_file=FROMFILE, display=display_hidden)

   return

   end subroutine init_observations_yaml

!-----------------------------------------------------------------------

   subroutine post_init_observations(depth,nlev,z,zi,h,gravity)
   !! Allocate the observation arrays and set up the relaxation time profiles
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   ! Arguments
   real(rk), intent(in) :: depth
      !! Water depth (m)
   integer, intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: z(0:nlev)
      !! Height of layer centres above bottom (m)
   real(rk), intent(in) :: zi(0:nlev)
      !! Height of layer interfaces above bottom (m)
   real(rk), intent(in) :: h(0:nlev)
      !! Layer thickness (m)
   real(rk), intent(in) :: gravity
      !! Gravitational acceleration (m/s^2)
   integer                   :: rc,i
   real(rk)                  :: ds,db
   LEVEL1 'post_init_observations'

   LEVEL2 'allocation observation memory..'

   allocate(idpdx(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_observations: Error allocating (idpdx)'
   idpdx = 0._rk

   allocate(idpdy(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_observations: Error allocating (idpdy)'
   idpdy = 0._rk

   allocate(SRelaxTau(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_observations: Error allocating (SRelaxTau)'
   SRelaxTau = 0._rk

   allocate(TRelaxTau(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_observations: Error allocating (TRelaxTau)'
   TRelaxTau = 0._rk

   ! The arrays just allocated belong to the default state
   current_observations_state%idpdx => idpdx
   current_observations_state%idpdy => idpdy
   current_observations_state%SRelaxTau => SRelaxTau
   current_observations_state%TRelaxTau => TRelaxTau

   db=0._rk
   ds=depth
   SRelaxTau(0)=SRelaxTauB
   TRelaxTau(0)=TRelaxTauB
   do i=1,nlev
      TRelaxTau(i)=TRelaxTauM
      SRelaxTau(i)=SRelaxTauM
      db=db+0.5_rk*h(i)
      ds=ds-0.5_rk*h(i)
      if (db.le.SRelaxBott) SRelaxTau(i)=SRelaxTauB
      if (ds.le.SRelaxSurf) SRelaxTau(i)=SRelaxTauS
      if (db.le.TRelaxBott) TRelaxTau(i)=TRelaxTauB
      if (ds.le.TRelaxSurf) TRelaxTau(i)=TRelaxTauS
      db=db+0.5_rk*h(i)
      ds=ds-0.5_rk*h(i)
      if ((sprof_input%method.ne.0).and.(SRelaxTau(i).le.0._rk)) then
         LEVEL2 ''
         LEVEL2 '***************************************************'
         LEVEL2 'SRelaxTau at i=',i,' is not a positive value.'
         LEVEL2 'Please correct gotm.yaml and rerun.'
         LEVEL2 'Program aborted.'
         LEVEL2 '***************************************************'
         error stop 'init_observations'
      end if
      if ((tprof_input%method.ne.0).and.(TRelaxTau(i).le.0._rk)) then
         LEVEL2 ''
         LEVEL2 '***************************************************'
         LEVEL2 'TRelaxTau at i=',i,' is not a positive value.'
         LEVEL2 'Please correct your configuration and rerun.'
         LEVEL2 'Program aborted.'
         LEVEL2 '***************************************************'
         error stop 'init_observations'
      end if
   end do

!  The salinity profile
   call register_input(sprof_input)
   sprof_input%data=sprof_input%constant_value
   select case (sprof_input%method)
!KB      case (ANALYTICAL_OFFSET + CONST_PROF)
!KB          sprof_input%data=sprof_input%constant_value
      case (ANALYTICAL_OFFSET + TWO_LAYERS)
         call analytical_profile(nlev,z,zi(nlev),z_s1,s_1,z_s2,s_2,sprof_input%data)
      case (ANALYTICAL_OFFSET + CONST_NN)

         if (.not. (tprof_input%method .eq. ANALYTICAL_OFFSET + CONST_PROF))  then
            LEVEL2 ''
            LEVEL2 '***************************************************'
            LEVEL2 'For salinity profiles with NN=const. you have to   '
            LEVEL2 'prescribe constant temperature.                    '
            LEVEL2 'Please correct your configuration and re-run.      '
            LEVEL2 'Program aborted.                                   '
            LEVEL2 '***************************************************'
            error stop 'init_observations'
         endif

         call const_NNS(nlev,z,zi,s_1,tprof_input%constant_value,s_obs_NN,gravity,sprof_input%data)
   end select

   
!  The temperature profile
   call register_input(tprof_input)
   tprof_input%data=tprof_input%constant_value
   select case (tprof_input%method)
!KB      case (ANALYTICAL_OFFSET + CONST_PROF)
!KB          tprof_input%data=tprof_input%constant_value
      case (ANALYTICAL_OFFSET + TWO_LAYERS)
         call analytical_profile(nlev,z,zi(nlev),z_t1,t_1,z_t2,t_2,tprof_input%data)
      case (ANALYTICAL_OFFSET + CONST_NN)

         if (.not. (sprof_input%method .eq. ANALYTICAL_OFFSET + CONST_PROF))  then

            LEVEL2 ''
            LEVEL2 '***************************************************'
            LEVEL2 'For temperature profiles with NN=const you have to '
            LEVEL2 'prescribe constant salinity.                       '
            LEVEL2 'Please correct your configuration and re-run.      '
            LEVEL2 'Program aborted.                                   '
            LEVEL2 '***************************************************'
            error stop 'init_observations'
         endif

 
         call const_NNT(nlev,z,zi,t_1,sprof_input%constant_value,t_obs_NN,gravity,tprof_input%data)
   end select

!  The external pressure
   call register_input(h_press_input)
   call register_input(dpdx_input)
   call register_input(dpdy_input)

!  The internal pressure
   call register_input(dsdx_input)
   call register_input(dsdy_input)
   call register_input(dtdx_input)
   call register_input(dtdy_input)

!  The light extinction profiles
   select case (extinct_method)
      case (1)
         A_input%value=0.58_rk;g1_input%value=0.35_rk;g2_input%value=23.0_rk
      case (2)
         A_input%value=0.68_rk;g1_input%value=1.20_rk;g2_input%value=28.0_rk
      case (3)
         A_input%value=0.62_rk;g1_input%value=0.60_rk;g2_input%value=20.0_rk
      case (4)
         A_input%value=0.67_rk;g1_input%value=1.00_rk;g2_input%value=17.0_rk
      case (5)
         A_input%value=0.77_rk;g1_input%value=1.50_rk;g2_input%value=14.0_rk
      case (6)
         A_input%value=0.78_rk;g1_input%value=1.40_rk;g2_input%value=7.9_rk
      case default
         call register_input(A_input)
         call register_input(g1_input)
         call register_input(g2_input)
   end select

!  The vertical advection velocity
   call register_input(w_height_input)
   call register_input(w_adv_input)

!  The sea surface elevation
   call register_input(zeta_input)

!  Wind waves
   call register_input(Hs_input)
   call register_input(Tz_input)
   call register_input(phiw_input)

!  The observed velocity profile
   call register_input(uprof_input)
   call register_input(vprof_input)

!  The observed dissipation profile
   call register_input(epsprof_input)

!  The oxygen profile
   call register_input(o2_prof_input)
   LEVEL2 'done.'
   return

   end subroutine post_init_observations

!-----------------------------------------------------------------------

   subroutine get_all_obs(julday,secs,nlev,z)
   !! Update all observations
   !!
   !! During the time integration this subroutine is called each time step
   !! to update all 'observation'. The routine is basically a wrapper
   !! routine which calls the variable specific routines.
   !! The only input to this routine is the time (in internal GOTM
   !! representation) and the vertical grid. It is up to each of the individual
   !! routines to use this information and to provide updated 'observations'.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   use time, only: fsecs

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: julday
      !! Julian day number
   integer, intent(in) :: secs
      !! Seconds of day
   integer, intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: z(:)
      !! Height of layer centres above bottom (m)

   if (dpdx_input%method==ANALYTICAL) then
!     Analytical prescription of tides
      dpdx_input%value = AmpMu*sin(2*pi*(fsecs-PhaseMu)/PeriodM)    &
             + AmpSu*sin(2*pi*(fsecs-PhaseSu)/PeriodS)    &
             + dpdx_input%constant_value
   end if

   if (dpdy_input%method==ANALYTICAL) then
!     Analytical prescription of tides
      dpdy_input%value = AmpMv*sin(2*pi*(fsecs-PhaseMv)/PeriodM)    &
             + AmpSv*sin(2*pi*(fsecs-PhaseSv)/PeriodS)    &
             + dpdy_input%constant_value
   end if

   if (zeta_input%method==ANALYTICAL) then
!     Analytical prescription of tides
      zeta_input%value = amp_1*sin(2*pi*(fsecs-phase_1)/period_1) &
            +amp_2*sin(2*pi*(fsecs-phase_2)/period_2) &
            +zeta_input%constant_value
   end if

   end subroutine get_all_obs

!-----------------------------------------------------------------------

   subroutine clean_observations()
   !! Clean up the observation module
   !!
   !! De-allocates memory allocated in init_observations().
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   LEVEL1 'clean_observations'

   LEVEL2 'de-allocate observation memory ...'

   call free_observations_state(default_observations_state)
   ! Back to the initial state, so that a next simulation in the same process
   ! starts as the first did
   default_observations_state = type_observations_state()
   call set_observations_state(default_observations_state)
   LEVEL2 'done.'

   end subroutine clean_observations

!-----------------------------------------------------------------------

   subroutine set_observations_state(state)
   !! Make `state` the current state: the module-level names point to its variables.

   IMPLICIT NONE

   type (type_observations_state), target, intent(inout) :: state
      !! State of the column to work on
   current_observations_state => state
   sprof_input => state%sprof_input
   tprof_input => state%tprof_input
   o2_prof_input => state%o2_prof_input
   dsdx_input => state%dsdx_input
   dsdy_input => state%dsdy_input
   dtdx_input => state%dtdx_input
   dtdy_input => state%dtdy_input
   uprof_input => state%uprof_input
   vprof_input => state%vprof_input
   epsprof_input => state%epsprof_input
   zeta_input => state%zeta_input
   dpdx_input => state%dpdx_input
   dpdy_input => state%dpdy_input
   h_press_input => state%h_press_input
   w_adv_input => state%w_adv_input
   w_height_input => state%w_height_input
   A_input => state%A_input
   g1_input => state%g1_input
   g2_input => state%g2_input
   Hs_input => state%Hs_input
   Tz_input => state%Tz_input
   phiw_input => state%phiw_input
   idpdx => state%idpdx
   idpdy => state%idpdy
   SRelaxTau => state%SRelaxTau
   TRelaxTau => state%TRelaxTau
   end subroutine set_observations_state

!-----------------------------------------------------------------------

   subroutine free_observations_state(state)
   !! Release the input objects and arrays of `state` (the module-level names are
   !! not changed: make another state current first if `state` is the current one)

   IMPLICIT NONE

   type (type_observations_state), intent(inout) :: state
      !! State to release
   if (associated(state%sprof_input)) deallocate(state%sprof_input)
   if (associated(state%tprof_input)) deallocate(state%tprof_input)
   if (associated(state%o2_prof_input)) deallocate(state%o2_prof_input)
   if (associated(state%dsdx_input)) deallocate(state%dsdx_input)
   if (associated(state%dsdy_input)) deallocate(state%dsdy_input)
   if (associated(state%dtdx_input)) deallocate(state%dtdx_input)
   if (associated(state%dtdy_input)) deallocate(state%dtdy_input)
   if (associated(state%uprof_input)) deallocate(state%uprof_input)
   if (associated(state%vprof_input)) deallocate(state%vprof_input)
   if (associated(state%epsprof_input)) deallocate(state%epsprof_input)
   if (associated(state%zeta_input)) deallocate(state%zeta_input)
   if (associated(state%dpdx_input)) deallocate(state%dpdx_input)
   if (associated(state%dpdy_input)) deallocate(state%dpdy_input)
   if (associated(state%h_press_input)) deallocate(state%h_press_input)
   if (associated(state%w_adv_input)) deallocate(state%w_adv_input)
   if (associated(state%w_height_input)) deallocate(state%w_height_input)
   if (associated(state%A_input)) deallocate(state%A_input)
   if (associated(state%g1_input)) deallocate(state%g1_input)
   if (associated(state%g2_input)) deallocate(state%g2_input)
   if (associated(state%Hs_input)) deallocate(state%Hs_input)
   if (associated(state%Tz_input)) deallocate(state%Tz_input)
   if (associated(state%phiw_input)) deallocate(state%phiw_input)
   if (associated(state%idpdx)) deallocate(state%idpdx)
   if (associated(state%idpdy)) deallocate(state%idpdy)
   if (associated(state%SRelaxTau)) deallocate(state%SRelaxTau)
   if (associated(state%TRelaxTau)) deallocate(state%TRelaxTau)
   end subroutine free_observations_state

!-----------------------------------------------------------------------

#ifdef _PRINTSTATE_
   subroutine print_state_observations()
   !! Print the current state of the observations module.
   !!
   !! This routine writes the value of all module-level variables to screen.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   IMPLICIT NONE

   LEVEL1 'State of observations module:'

   if (associated(sprof_input)) then
      if (allocated(sprof_input%data)) LEVEL2 'sprof (method',sprof_input%method,')',sprof_input%data
   end if
   if (associated(tprof_input)) then
      if (allocated(tprof_input%data)) LEVEL2 'tprof (method',tprof_input%method,')',tprof_input%data
   end if
   if (associated(o2_prof_input)) then
      if (allocated(o2_prof_input%data)) LEVEL2 'o2_prof (method',o2_prof_input%method,')',o2_prof_input%data
   end if
   if (associated(dsdx_input)) then
      if (allocated(dsdx_input%data)) LEVEL2 'dsdx (method',dsdx_input%method,')',dsdx_input%data
   end if
   if (associated(dsdy_input)) then
      if (allocated(dsdy_input%data)) LEVEL2 'dsdy (method',dsdy_input%method,')',dsdy_input%data
   end if
   if (associated(dtdx_input)) then
      if (allocated(dtdx_input%data)) LEVEL2 'dtdx (method',dtdx_input%method,')',dtdx_input%data
   end if
   if (associated(dtdy_input)) then
      if (allocated(dtdy_input%data)) LEVEL2 'dtdy (method',dtdy_input%method,')',dtdy_input%data
   end if
   if (associated(uprof_input)) then
      if (allocated(uprof_input%data)) LEVEL2 'uprof (method',uprof_input%method,')',uprof_input%data
   end if
   if (associated(vprof_input)) then
      if (allocated(vprof_input%data)) LEVEL2 'vprof (method',vprof_input%method,')',vprof_input%data
   end if
   if (associated(epsprof_input)) then
      if (allocated(epsprof_input%data)) LEVEL2 'epsprof (method',epsprof_input%method,')',epsprof_input%data
   end if
   if (associated(idpdx)) LEVEL2 'idpdx',idpdx
   if (associated(idpdy)) LEVEL2 'idpdy',idpdy
   if (associated(SRelaxTau)) LEVEL2 'SRelaxTau',SRelaxTau
   if (associated(TRelaxTau)) LEVEL2 'TRelaxTau',TRelaxTau
   if (associated(zeta_input)) LEVEL2 'zeta (method',zeta_input%method,')',zeta_input%value
   if (associated(dpdx_input)) LEVEL2 'dpdx (method',dpdx_input%method,')',dpdx_input%value
   if (associated(dpdy_input)) LEVEL2 'dpdy (method',dpdy_input%method,')',dpdy_input%value
   if (associated(h_press_input)) LEVEL2 'h_press (method',h_press_input%method,')',h_press_input%value
   if (associated(w_adv_input)) LEVEL2 'w_adv (method',w_adv_input%method,')',w_adv_input%value
   if (associated(w_height_input)) LEVEL2 'w_height (method',w_height_input%method,')',w_height_input%value
   if (associated(A_input)) LEVEL2 'A (method',A_input%method,')',A_input%value
   if (associated(g1_input)) LEVEL2 'g1 (method',g1_input%method,')',g1_input%value
   if (associated(g2_input)) LEVEL2 'g2 (method',g2_input%method,')',g2_input%value
   if (associated(Hs_input)) LEVEL2 'Hs (method',Hs_input%method,')',Hs_input%value
   if (associated(Tz_input)) LEVEL2 'Tz (method',Tz_input%method,')',Tz_input%value
   if (associated(phiw_input)) LEVEL2 'phiw (method',phiw_input%method,')',phiw_input%value

   LEVEL2 'salinity analytical profile',z_s1,s_1,z_s2,s_2
   LEVEL2 'temperature analytical profile',z_t1,t_1,z_t2,t_2
   LEVEL2 'internal pressure: type, plume type',int_press_type,plume_type

   end subroutine print_state_observations
#endif


   end module observations

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
