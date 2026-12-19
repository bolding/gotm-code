#include"cppdefs.h"
   module meanflow
   !! Mean Flow
   !!
   !! This module provides all variables necessary for the meanflow
   !! calculation and also makes the proper initialisations.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard
   use gotm_kinds, only: rk

   IMPLICIT NONE

   private
   public set_meanflow_state, clone_meanflow_state, free_meanflow_state
   public init_meanflow, post_init_meanflow, clean_meanflow
#ifdef _PRINTSTATE_
   public print_state_meanflow
#endif

   interface init_meanflow
      module procedure init_meanflow_yaml
   end interface
   type, public :: type_meanflow_state
      !! The state of the mean flow in one water column: the arrays and scalars that
      !! change during a simulation. Configuration (the other variables of this
      !! module) is shared by all columns.
      !!
      !! The module-level names (`u`, `T`, `zeta`, `u_taus`, ...) point into the
      !! *current* state, so existing code works unchanged; [[set_meanflow_state]]
      !! makes another column's state current (it re-points, it copies nothing).
      real(rk), dimension(:), pointer, contiguous :: ga => null()
      real(rk), dimension(:), pointer, contiguous :: z => null()
      real(rk), dimension(:), pointer, contiguous :: zi => null()
      real(rk), dimension(:), pointer, contiguous :: h => null()
      real(rk), dimension(:), pointer, contiguous :: ho => null()
      real(rk), dimension(:), pointer, contiguous :: u => null()
      real(rk), dimension(:), pointer, contiguous :: v => null()
      real(rk), dimension(:), pointer, contiguous :: w => null()
      real(rk), dimension(:), pointer, contiguous :: uo => null()
      real(rk), dimension(:), pointer, contiguous :: vo => null()
      real(rk), dimension(:), pointer, contiguous :: T => null()
      real(rk), dimension(:), pointer, contiguous :: S => null()
      real(rk), dimension(:), pointer, contiguous :: Tp => null()
      real(rk), dimension(:), pointer, contiguous :: Sp => null()
      real(rk), dimension(:), pointer, contiguous :: Ti => null()
      real(rk), dimension(:), pointer, contiguous :: Tobs => null()
      real(rk), dimension(:), pointer, contiguous :: Sobs => null()
      real(rk), dimension(:), pointer, contiguous :: NN => null()
      real(rk), dimension(:), pointer, contiguous :: NNT => null()
      real(rk), dimension(:), pointer, contiguous :: NNS => null()
      real(rk), dimension(:), pointer, contiguous :: SS => null()
      real(rk), dimension(:), pointer, contiguous :: SSU => null()
      real(rk), dimension(:), pointer, contiguous :: SSV => null()
      real(rk), dimension(:), pointer, contiguous :: SSCSTK => null()
      real(rk), dimension(:), pointer, contiguous :: SSSTK => null()
      real(rk), dimension(:), pointer, contiguous :: buoy => null()
      real(rk), dimension(:), pointer, contiguous :: rad => null()
      real(rk), dimension(:), pointer, contiguous :: xP => null()
      real(rk), dimension(:), pointer, contiguous :: avh => null()
      real(rk), dimension(:), pointer, contiguous :: fric => null()
      real(rk), dimension(:), pointer, contiguous :: drag => null()
      real(rk), dimension(:), pointer, contiguous :: bioshade => null()
      logical :: grid_ready = .false.
      real(rk) :: zeta = 0._rk
      logical :: friction_first_call = .true.
      real(rk) :: z0b = 0._rk
      real(rk) :: z0s = 0._rk
      real(rk) :: za = 0._rk
      real(rk) :: u_taub = 0._rk
      real(rk) :: u_taubo = 0._rk
      real(rk) :: u_taus = 0._rk
      real(rk) :: taub = 0._rk
      real(rk) :: depth = 0._rk
      real(rk) :: runtimeu = 0._rk
      real(rk) :: runtimev = 0._rk
      real(rk) :: cori = 0._rk
      real(rk) :: depth0 = 0._rk
   end type type_meanflow_state

   type (type_meanflow_state), public, target, save :: default_meanflow_state
      !! The state used by a single simulation (and the initial current state)
   type (type_meanflow_state), public, pointer :: current_meanflow_state => default_meanflow_state
      !! The current state: the state that the module-level names point to, and
      !! the state that the initialisation sets up

   logical, public, pointer :: grid_ready => default_meanflow_state%grid_ready
   real(rk), public, dimension(:), pointer, contiguous  :: ga => null(), z => null(), zi => null(), h => null(), ho => null() !! coordinate z, layer thicknesses
   real(rk), public, pointer :: zeta => default_meanflow_state%zeta !! the sea surface elevation
   real(rk), public, dimension(:), pointer, contiguous  :: u => null(), v => null(), w => null() !! the velocity components
   real(rk), public, dimension(:), pointer, contiguous  :: uo => null(), vo => null() !! velocity at old time step
   real(rk), public, dimension(:), pointer, contiguous  :: T => null(), S => null() !! potential temperature, salinity T -> Tc - conservative temperature, S -> Sa - absolute salinity
   real(rk), public, dimension(:), pointer, contiguous  :: Tp => null(), Sp => null() !! Tp - potential temperature, Sp - practical salinity
   real(rk), public, dimension(:), pointer, contiguous  :: Ti => null() !! Ti - in-situ temperature
   real(rk), public, dimension(:), pointer, contiguous  :: Tobs => null(), Sobs => null() !! Tobs, Sobs - observed profiles as conservative and absolute values
   real(rk), public, dimension(:), pointer, contiguous  :: NN => null(), NNT => null(), NNS => null() !! boyancy frequency squared (total, from temperature only, from salinity only)
   real(rk), public, dimension(:), pointer, contiguous  :: SS => null(), SSU => null(), SSV => null() !! shear-frequency squared (total, from u only, from v only)
   real(rk), public, dimension(:), pointer, contiguous  :: SSCSTK => null(), SSSTK => null() !! Stokes-Eulerian cross-shear and Stokes shear squared
   real(rk), public, dimension(:), pointer, contiguous  :: buoy => null(), rad => null(), xP => null() !! buoyancy, short-wave radiation, extra production of tke by see-grass etc
   real(rk), public, dimension(:), pointer, contiguous  :: avh => null() !! a dummy array (most often used for diffusivities)
   real(rk), public, dimension(:), pointer, contiguous  :: fric => null(), drag => null() !! extra friction terms due to e.g. seagrass
   real(rk), public, dimension(:), pointer, contiguous  :: bioshade => null() !! shading in the water column
#ifndef _ICE_
#endif
   real(rk), public                    :: h0b !! the 'meanflow' configuration
   logical,  public                    :: calc_bottom_stress
   logical, public, pointer :: friction_first_call => default_meanflow_state%friction_first_call !! True until the first call of friction()
   real(rk), public                    :: z0s_min
   logical,  public                    :: charnock
   real(rk), public                    :: charnock_val
   real(rk), public                    :: ddu
   real(rk), public                    :: ddl
   integer,  public                    :: grid_method
   real(rk), public                    :: c1ad
   real(rk), public                    :: c2ad
   real(rk), public                    :: c3ad
   real(rk), public                    :: c4ad
   real(rk), public                    :: Tgrid
   real(rk), public                    :: NNnorm
   real(rk), public                    :: SSnorm
   real(rk), public                    :: dsurf
   real(rk), public                    :: dtgrid
   character(LEN=PATH_MAX), public     :: grid_file
   real(rk), public                    :: gravity
   real(rk), public                    :: rotation_period
   real(rk), public                    :: avmolu
   real(rk), public                    :: avmolT
   real(rk), public                    :: avmolS
   integer,  public                    :: MaxItz0b
   logical,  public                    :: no_shear
   real(rk), public, pointer :: z0b => default_meanflow_state%z0b !! bottom roughness length
   real(rk), public, pointer :: z0s => default_meanflow_state%z0s !! surface roughness length
   real(rk), public, pointer :: za => default_meanflow_state%za !! roughness caused by suspended sediment
   real(rk), public, pointer :: cori => default_meanflow_state%cori !! the coriolis parameter (depends on the latitude: per column)
   real(rk), public, pointer :: u_taub => default_meanflow_state%u_taub !! bottom friction velocity
   real(rk), public, pointer :: u_taubo => default_meanflow_state%u_taubo !! bottom friction velocity, old time step
   real(rk), public, pointer :: u_taus => default_meanflow_state%u_taus !! surface friction velocity
   real(rk), public, pointer :: taub => default_meanflow_state%taub !! bottom stress
   real(rk), public, pointer :: depth0 => default_meanflow_state%depth0 !! water depth from the configuration (per column)
   real(rk), public, pointer :: depth => default_meanflow_state%depth !! water depth
   real(rk), public, pointer :: runtimeu => default_meanflow_state%runtimeu
   real(rk), public, pointer :: runtimev => default_meanflow_state%runtimev

   contains

   subroutine init_meanflow_yaml()
   !! Read the mean flow configuration from gotm.yaml
   !!
   !! Allocates memory and initialises everything related
   !! to the "meanflow" component of GOTM.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard
   !! - See log for the meanflow module

   use settings
   type (type_gotm_settings), pointer :: branch
   integer                   :: rc
   LEVEL1 'init_meanflow_yaml'

   branch => settings_store%get_typed_child('bottom')
   call branch%get(calc_bottom_stress, 'calc_bottom_stress', 'compute bottom stress (default: true)', &
                   default=.true.)
   call branch%get(h0b, 'h0b', 'physical bottom roughness', 'm', &
                minimum=0._rk,default=0.05_rk, description='physical bottom roughness or bed roughness. This variable, h0b, relates to the hydrodynamic bottom roughness z0b as z0b = 0.03*h0b + 0.1*nu/ustar.')
   call branch%get(MaxItz0b, 'max_it_z0b', 'number of iterations for hydrodynamic bottom roughness', &
                minimum=1,default=1, display=display_advanced, description='number of iterations for calculating the hydrodynamic bottom roughness from the bottom friction velocity and the physical bottom roughness.')

   branch => settings_store%get_typed_child('surface/roughness')
   call branch%get(charnock, 'charnock', 'use Charnock (1955) roughness adaptation', &
                default=.false.)
   call branch%get(charnock_val, 'charnock_val', 'empirical constant for roughness adaptation', '-', &
                minimum=0._rk,default=1400._rk)
   call branch%get(z0s_min, 'z0s_min', 'hydrodynamic roughness (minimum value if Charnock adaptation is used)', 'm', &
                minimum=0.0_rk,default=0.02_rk)

   branch => settings_store%get_typed_child('physical_constants', display=display_advanced)
   call branch%get(gravity, 'gravity', 'gravitational acceleration', 'm/s^2', &
                minimum=0._rk,default=9.81_rk)
   call branch%get(rotation_period, 'rotation_period', 'Rotation period', 's', &
                minimum=1.e-9_rk,default=86164.0_rk, description='rotation_period for Coriolis parameter, default is one sidereal day (86164 s)')
   call branch%get(avmolu, 'avmolu', 'molecular viscosity for momentum', 'm^2/s', &
                minimum=0._rk,default=1.3e-6_rk)
   call branch%get(avmolt, 'avmolt', 'molecular viscosity for temperature', 'm^2/s', &
                minimum=0._rk,default=1.4e-7_rk)
   call branch%get(avmols, 'avmols', 'molecular viscosity for salinity', 'm^2/s', &
                minimum=0._rk,default=1.1e-9_rk)
   !call branch%get(no_shear, 'no_shear', 'set shear production term to zero', &
   !             default=.false.)
   LEVEL2 'done'

   end subroutine init_meanflow_yaml

!-----------------------------------------------------------------------

   subroutine post_init_meanflow(nlev,latitude)
   !! Initialisation of the mean flow variables
   !!
   !! Allocates memory and initialises everything related
   !! to the "meanflow" component of GOTM.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard
   !! - See log for the meanflow module

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: latitude
      !! Latitude (degrees), used to compute the Coriolis parameter
   real(rk), parameter       :: pi=acos(-1._rk)
   integer                   :: rc
   LEVEL1 'post_init_meanflow'

!  Important: we do not initialize "depth" here, because it has already been initialized by gotm.F90.

!  Initialize bottom and surface stress to zero
!  They will be set in friction, but also used as input in the same routine.

   u_taub = 0._rk
   u_taubo = 0._rk
   u_taus = 0._rk
   taub = 0._rk

!  Store initial depth (actual depth will e a function of surface elevation)
   depth0=depth

!  Initialize surface and bottom roughness
   z0b=0.03_rk*h0b
   z0s=z0s_min    ! lu (otherwise z0s is not initialized)
   za=0._rk      ! roughness caused by suspended sediment

!  Calculate Coriolis parameter
   cori=2*2*pi/rotation_period * sin(2*pi*latitude/360._rk)

!  Specify that the buoyance profile and grid still need to be calculated.
!  Note that the former is used only if a prognostic equation for buoyancy is used.
   grid_ready = .false.

!  Initialize cumulative run time used to detect u and v ramp.
   runtimeu = 0._rk
   runtimev = 0._rk

   LEVEL2 'allocation meanflow memory..'

   allocate(ga(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (ga)'
   ga = 0._rk

   allocate(z(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (z)'
   z = 0._rk

   allocate(zi(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (zi)'
   zi = 0._rk

   allocate(h(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (h)'
   h = 0._rk

   allocate(ho(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (ho)'
   ho = 0._rk

   allocate(u(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (u)'
   u = 0._rk

   allocate(uo(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (uo)'
   uo = 0._rk

   allocate(v(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (v)'
   v = 0._rk

   allocate(vo(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (vo)'
   vo = 0._rk

   allocate(w(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (w)'
   w = 0._rk

   allocate(fric(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (fric)'
   fric = 0._rk

   allocate(drag(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (drag)'
   drag = 0._rk

   allocate(T(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (T)'
   T = 0._rk

   allocate(Tp(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (Tp)'
   Tp = 0._rk

   allocate(Ti(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (Ti)'
   Ti = 0._rk

   allocate(Tobs(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (Tobs)'
   Tobs = 0._rk

   allocate(S(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (S)'
   S = 0._rk

   allocate(Sp(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (Sp)'
   Sp = 0._rk

   allocate(Sobs(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (Sobs)'
   Sobs = 0._rk

   allocate(NN(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (NN)'
   NN = 0._rk

   allocate(NNT(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (NNT)'
   NNT = 0._rk

   allocate(NNS(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (NNS)'
   NNS = 0._rk

   allocate(SS(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (SS)'
   SS = 0._rk

   allocate(SSU(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (SSU)'
   SSU = 0._rk

   allocate(SSV(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (SSV)'
   SSV = 0._rk

   allocate(SSCSTK(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (SSCSTK)'
   SSCSTK = 0._rk

   allocate(SSSTK(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (SSSTK)'
   SSSTK = 0._rk

   allocate(xP(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (xP)'
   xP = 0._rk

   allocate(buoy(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (buoy)'
   buoy = 0._rk

   allocate(rad(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (rad)'
   rad = 0._rk

   allocate(avh(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (avh)'
   avh = 0._rk

   allocate(bioshade(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_meanflow: Error allocating (bioshade)'
   bioshade = 1._rk

   ! The arrays just allocated belong to the default state
   current_meanflow_state%ga => ga
   current_meanflow_state%z => z
   current_meanflow_state%zi => zi
   current_meanflow_state%h => h
   current_meanflow_state%ho => ho
   current_meanflow_state%u => u
   current_meanflow_state%v => v
   current_meanflow_state%w => w
   current_meanflow_state%uo => uo
   current_meanflow_state%vo => vo
   current_meanflow_state%T => T
   current_meanflow_state%S => S
   current_meanflow_state%Tp => Tp
   current_meanflow_state%Sp => Sp
   current_meanflow_state%Ti => Ti
   current_meanflow_state%Tobs => Tobs
   current_meanflow_state%Sobs => Sobs
   current_meanflow_state%NN => NN
   current_meanflow_state%NNT => NNT
   current_meanflow_state%NNS => NNS
   current_meanflow_state%SS => SS
   current_meanflow_state%SSU => SSU
   current_meanflow_state%SSV => SSV
   current_meanflow_state%SSCSTK => SSCSTK
   current_meanflow_state%SSSTK => SSSTK
   current_meanflow_state%buoy => buoy
   current_meanflow_state%rad => rad
   current_meanflow_state%xP => xP
   current_meanflow_state%avh => avh
   current_meanflow_state%fric => fric
   current_meanflow_state%drag => drag
   current_meanflow_state%bioshade => bioshade

   LEVEL2 'done.'
   return
   end subroutine post_init_meanflow

!-----------------------------------------------------------------------

   subroutine clean_meanflow()
   !! Cleaning up the mean flow variables
   !!
   !! De-allocates all memory allocated via init_meanflow()
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard
   !! - See log for the meanflow module

   IMPLICIT NONE

   LEVEL1 'clean_meanflow'

   LEVEL2 'de-allocation meanflow memory ...'

   ! Work on the default state (the arrays of other states are freed with
   ! free_meanflow_state)
   call set_meanflow_state(default_meanflow_state)

   if (associated(ga)) deallocate(ga)
   if (associated(z)) deallocate(z)
   if (associated(zi)) deallocate(zi)
   if (associated(h)) deallocate(h)
   if (associated(ho)) deallocate(ho)
   if (associated(u)) deallocate(u)
   if (associated(uo)) deallocate(uo)
   if (associated(v)) deallocate(v)
   if (associated(vo)) deallocate(vo)
   if (associated(w)) deallocate(w)
   if (associated(fric)) deallocate(fric)
   if (associated(drag)) deallocate(drag)
   if (associated(T)) deallocate(T)
   if (associated(Tp)) deallocate(Tp)
   if (associated(Ti)) deallocate(Ti)
   if (associated(S)) deallocate(S)
   if (associated(Sp)) deallocate(Sp)
   if (associated(NN)) deallocate(NN)
   if (associated(NNT)) deallocate(NNT)
   if (associated(NNS)) deallocate(NNS)
   if (associated(SS)) deallocate(SS)
   if (associated(SSU)) deallocate(SSU)
   if (associated(SSV)) deallocate(SSV)
   if (associated(SSCSTK)) deallocate(SSCSTK)
   if (associated(SSSTK)) deallocate(SSSTK)
   if (associated(xP)) deallocate(xP)
   if (associated(buoy)) deallocate(buoy)
   if (associated(rad)) deallocate(rad)
   if (associated(avh)) deallocate(avh)
   if (associated(bioshade)) deallocate(bioshade)
   if (associated(Tobs)) deallocate(Tobs)
   if (associated(Sobs)) deallocate(Sobs)

   ! Back to the initial state (nullified arrays, initial scalar values), so that
   ! a next simulation in the same process starts as the first did
   default_meanflow_state = type_meanflow_state()
   call set_meanflow_state(default_meanflow_state)
   LEVEL2 'done.'

   return
   end subroutine clean_meanflow

!-----------------------------------------------------------------------

#ifdef _PRINTSTATE_
   subroutine print_state_meanflow()
   !! Print the current state of the meanflow module.
   !!
   !! This routine writes the value of all module-level variables to screen.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   IMPLICIT NONE

   LEVEL1 'State of meanflow module:'
   LEVEL2 'grid_ready',grid_ready

   if (associated(ga))  LEVEL2 'ga',ga
   if (associated(z))   LEVEL2 'z',z
   if (associated(h))   LEVEL2 'h',h
   if (associated(ho))  LEVEL2 'ho',ho
   if (associated(u))   LEVEL2 'u',u
   if (associated(v))   LEVEL2 'v',v
   if (associated(w))   LEVEL2 'w',w
   if (associated(uo))  LEVEL2 'uo',uo
   if (associated(vo))  LEVEL2 'vo',vo
   if (associated(T))   LEVEL2 'T',t
   if (associated(S))   LEVEL2 'S',s
   if (associated(NN))  LEVEL2 'NN',NN
   if (associated(NNT)) LEVEL2 'NNT',NNT
   if (associated(NNS)) LEVEL2 'NNS',NNS
   if (associated(SS))  LEVEL2 'SS',SS
   if (associated(SSU)) LEVEL2 'SSU',SSU
   if (associated(SSV)) LEVEL2 'SSV',SSV
   if (associated(SSCSTK)) LEVEL2 'SSCSTK',SSCSTK
   if (associated(SSSTK)) LEVEL2 'SSSTK',SSSTK
   if (associated(buoy)) LEVEL2 'buoy',buoy
   if (associated(rad)) LEVEL2 'rad',rad
   if (associated(xp))  LEVEL2 'xP',xP
   if (associated(avh)) LEVEL2 'avh',avh
   if (associated(fric)) LEVEL2 'fric',fric
   if (associated(drag)) LEVEL2 'drag',drag
   if (associated(bioshade)) LEVEL2 'bioshade',bioshade

   LEVEL2 'meanflow configuration',                 &
      h0b,z0s_min,charnock,charnock_val,ddu,ddl,    &
      grid_method,c1ad,c2ad,c3ad,c4ad,Tgrid,NNnorm, &
      SSnorm,dsurf,dtgrid,grid_file,gravity,        &
      rotation_period,avmolu,avmolT, avmolS,        &
      MaxItz0b,no_shear,calc_bottom_stress

   LEVEL2 'z0b,z0s,za',z0b,z0s,za
   LEVEL2 'cori',cori
   LEVEL2 'u_taub,u_taus,taub',u_taub,u_taus,taub
   LEVEL2 'depth0, depth',depth0, depth
   LEVEL2 'runtimeu, runtimev',runtimeu, runtimev

   end subroutine print_state_meanflow
#endif

!-----------------------------------------------------------------------

   subroutine set_meanflow_state(state)
   !! Make `state` the current mean flow state: the module-level names point to its
   !! arrays and scalars. `state` must be a target that outlives its use (e.g.
   !! `default_meanflow_state`, or a state that was allocated).

   IMPLICIT NONE

   type (type_meanflow_state), target, intent(inout) :: state
      !! State of the column to work on
   current_meanflow_state => state
   ga => state%ga
   z => state%z
   zi => state%zi
   h => state%h
   ho => state%ho
   u => state%u
   v => state%v
   w => state%w
   uo => state%uo
   vo => state%vo
   T => state%T
   S => state%S
   Tp => state%Tp
   Sp => state%Sp
   Ti => state%Ti
   Tobs => state%Tobs
   Sobs => state%Sobs
   NN => state%NN
   NNT => state%NNT
   NNS => state%NNS
   SS => state%SS
   SSU => state%SSU
   SSV => state%SSV
   SSCSTK => state%SSCSTK
   SSSTK => state%SSSTK
   buoy => state%buoy
   rad => state%rad
   xP => state%xP
   avh => state%avh
   fric => state%fric
   drag => state%drag
   bioshade => state%bioshade
   grid_ready => state%grid_ready
   zeta => state%zeta
   friction_first_call => state%friction_first_call
   z0b => state%z0b
   z0s => state%z0s
   za => state%za
   u_taub => state%u_taub
   u_taubo => state%u_taubo
   u_taus => state%u_taus
   taub => state%taub
   depth => state%depth
   runtimeu => state%runtimeu
   runtimev => state%runtimev
   cori => state%cori
   depth0 => state%depth0
   end subroutine set_meanflow_state

!-----------------------------------------------------------------------

   subroutine clone_meanflow_state(src, dst)
   !! Create the state of a new column as a copy of `src` (e.g. the state right
   !! after initialisation); `dst` gets its own arrays

   IMPLICIT NONE

   type (type_meanflow_state), intent(in)    :: src
      !! State to copy
   type (type_meanflow_state), intent(inout) :: dst
      !! New state (its arrays are allocated here)
   ! a state cloned before gets new arrays: release the old ones
   call free_meanflow_state(dst)
   if (associated(src%ga)) then
      allocate(dst%ga(lbound(src%ga,1):ubound(src%ga,1)))
      dst%ga = src%ga
   end if
   if (associated(src%z)) then
      allocate(dst%z(lbound(src%z,1):ubound(src%z,1)))
      dst%z = src%z
   end if
   if (associated(src%zi)) then
      allocate(dst%zi(lbound(src%zi,1):ubound(src%zi,1)))
      dst%zi = src%zi
   end if
   if (associated(src%h)) then
      allocate(dst%h(lbound(src%h,1):ubound(src%h,1)))
      dst%h = src%h
   end if
   if (associated(src%ho)) then
      allocate(dst%ho(lbound(src%ho,1):ubound(src%ho,1)))
      dst%ho = src%ho
   end if
   if (associated(src%u)) then
      allocate(dst%u(lbound(src%u,1):ubound(src%u,1)))
      dst%u = src%u
   end if
   if (associated(src%v)) then
      allocate(dst%v(lbound(src%v,1):ubound(src%v,1)))
      dst%v = src%v
   end if
   if (associated(src%w)) then
      allocate(dst%w(lbound(src%w,1):ubound(src%w,1)))
      dst%w = src%w
   end if
   if (associated(src%uo)) then
      allocate(dst%uo(lbound(src%uo,1):ubound(src%uo,1)))
      dst%uo = src%uo
   end if
   if (associated(src%vo)) then
      allocate(dst%vo(lbound(src%vo,1):ubound(src%vo,1)))
      dst%vo = src%vo
   end if
   if (associated(src%T)) then
      allocate(dst%T(lbound(src%T,1):ubound(src%T,1)))
      dst%T = src%T
   end if
   if (associated(src%S)) then
      allocate(dst%S(lbound(src%S,1):ubound(src%S,1)))
      dst%S = src%S
   end if
   if (associated(src%Tp)) then
      allocate(dst%Tp(lbound(src%Tp,1):ubound(src%Tp,1)))
      dst%Tp = src%Tp
   end if
   if (associated(src%Sp)) then
      allocate(dst%Sp(lbound(src%Sp,1):ubound(src%Sp,1)))
      dst%Sp = src%Sp
   end if
   if (associated(src%Ti)) then
      allocate(dst%Ti(lbound(src%Ti,1):ubound(src%Ti,1)))
      dst%Ti = src%Ti
   end if
   if (associated(src%Tobs)) then
      allocate(dst%Tobs(lbound(src%Tobs,1):ubound(src%Tobs,1)))
      dst%Tobs = src%Tobs
   end if
   if (associated(src%Sobs)) then
      allocate(dst%Sobs(lbound(src%Sobs,1):ubound(src%Sobs,1)))
      dst%Sobs = src%Sobs
   end if
   if (associated(src%NN)) then
      allocate(dst%NN(lbound(src%NN,1):ubound(src%NN,1)))
      dst%NN = src%NN
   end if
   if (associated(src%NNT)) then
      allocate(dst%NNT(lbound(src%NNT,1):ubound(src%NNT,1)))
      dst%NNT = src%NNT
   end if
   if (associated(src%NNS)) then
      allocate(dst%NNS(lbound(src%NNS,1):ubound(src%NNS,1)))
      dst%NNS = src%NNS
   end if
   if (associated(src%SS)) then
      allocate(dst%SS(lbound(src%SS,1):ubound(src%SS,1)))
      dst%SS = src%SS
   end if
   if (associated(src%SSU)) then
      allocate(dst%SSU(lbound(src%SSU,1):ubound(src%SSU,1)))
      dst%SSU = src%SSU
   end if
   if (associated(src%SSV)) then
      allocate(dst%SSV(lbound(src%SSV,1):ubound(src%SSV,1)))
      dst%SSV = src%SSV
   end if
   if (associated(src%SSCSTK)) then
      allocate(dst%SSCSTK(lbound(src%SSCSTK,1):ubound(src%SSCSTK,1)))
      dst%SSCSTK = src%SSCSTK
   end if
   if (associated(src%SSSTK)) then
      allocate(dst%SSSTK(lbound(src%SSSTK,1):ubound(src%SSSTK,1)))
      dst%SSSTK = src%SSSTK
   end if
   if (associated(src%buoy)) then
      allocate(dst%buoy(lbound(src%buoy,1):ubound(src%buoy,1)))
      dst%buoy = src%buoy
   end if
   if (associated(src%rad)) then
      allocate(dst%rad(lbound(src%rad,1):ubound(src%rad,1)))
      dst%rad = src%rad
   end if
   if (associated(src%xP)) then
      allocate(dst%xP(lbound(src%xP,1):ubound(src%xP,1)))
      dst%xP = src%xP
   end if
   if (associated(src%avh)) then
      allocate(dst%avh(lbound(src%avh,1):ubound(src%avh,1)))
      dst%avh = src%avh
   end if
   if (associated(src%fric)) then
      allocate(dst%fric(lbound(src%fric,1):ubound(src%fric,1)))
      dst%fric = src%fric
   end if
   if (associated(src%drag)) then
      allocate(dst%drag(lbound(src%drag,1):ubound(src%drag,1)))
      dst%drag = src%drag
   end if
   if (associated(src%bioshade)) then
      allocate(dst%bioshade(lbound(src%bioshade,1):ubound(src%bioshade,1)))
      dst%bioshade = src%bioshade
   end if
   dst%grid_ready = src%grid_ready
   dst%zeta = src%zeta
   dst%friction_first_call = src%friction_first_call
   dst%z0b = src%z0b
   dst%z0s = src%z0s
   dst%za = src%za
   dst%u_taub = src%u_taub
   dst%u_taubo = src%u_taubo
   dst%u_taus = src%u_taus
   dst%taub = src%taub
   dst%depth = src%depth
   dst%runtimeu = src%runtimeu
   dst%runtimev = src%runtimev
   dst%cori = src%cori
   dst%depth0 = src%depth0
   end subroutine clone_meanflow_state

!-----------------------------------------------------------------------

   subroutine free_meanflow_state(state)
   !! Release the arrays of a state created by [[clone_meanflow_state]]. Do not free
   !! the current state; make another state current first.

   IMPLICIT NONE

   type (type_meanflow_state), intent(inout) :: state
      !! State to release
   if (associated(state%ga)) deallocate(state%ga)
   if (associated(state%z)) deallocate(state%z)
   if (associated(state%zi)) deallocate(state%zi)
   if (associated(state%h)) deallocate(state%h)
   if (associated(state%ho)) deallocate(state%ho)
   if (associated(state%u)) deallocate(state%u)
   if (associated(state%v)) deallocate(state%v)
   if (associated(state%w)) deallocate(state%w)
   if (associated(state%uo)) deallocate(state%uo)
   if (associated(state%vo)) deallocate(state%vo)
   if (associated(state%T)) deallocate(state%T)
   if (associated(state%S)) deallocate(state%S)
   if (associated(state%Tp)) deallocate(state%Tp)
   if (associated(state%Sp)) deallocate(state%Sp)
   if (associated(state%Ti)) deallocate(state%Ti)
   if (associated(state%Tobs)) deallocate(state%Tobs)
   if (associated(state%Sobs)) deallocate(state%Sobs)
   if (associated(state%NN)) deallocate(state%NN)
   if (associated(state%NNT)) deallocate(state%NNT)
   if (associated(state%NNS)) deallocate(state%NNS)
   if (associated(state%SS)) deallocate(state%SS)
   if (associated(state%SSU)) deallocate(state%SSU)
   if (associated(state%SSV)) deallocate(state%SSV)
   if (associated(state%SSCSTK)) deallocate(state%SSCSTK)
   if (associated(state%SSSTK)) deallocate(state%SSSTK)
   if (associated(state%buoy)) deallocate(state%buoy)
   if (associated(state%rad)) deallocate(state%rad)
   if (associated(state%xP)) deallocate(state%xP)
   if (associated(state%avh)) deallocate(state%avh)
   if (associated(state%fric)) deallocate(state%fric)
   if (associated(state%drag)) deallocate(state%drag)
   if (associated(state%bioshade)) deallocate(state%bioshade)
   end subroutine free_meanflow_state

   end module meanflow

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
