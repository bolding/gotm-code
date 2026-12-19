#include "cppdefs.h"

! The preprocessor macro INTERPOLATE_METEO defined below activates temporal interpolation
! of meteo forcing variables (wind speed, air temperature, etc.) The alternative to this
! is interpolation of heat/momentum fluxes: if INTERPOLATE_METEO is not defined,
! GOTM will compute the heat/momentum fluxes for each time in the meteo file, and
! interpolate those fluxes in time instead. However, the fluxes will in that case be
! based on a sea state that lags one meteo time step behind the meteo data - GOTM
! must read one meteo time step ahead to enable interpolation, and will compute fluxes
! at the time of the read. This lagged sea state can cause problems, particularly if
! the meteo time step is large. Hence, we recommend interpolation of the meteo data.
#define INTERPOLATE_METEO 1

   module airsea_driver
   !! airsea --- atmospheric fluxes
   !!
   !! This module calculates the heat, momentum
   !! and freshwater fluxes between the ocean and the atmosphere as well as
   !! the incoming solar radiation. Fluxes and solar radiation may be
   !! prescribed. Alternatively, they may be calculated by means
   !! of bulk formulae from observed or modelled meteorological
   !! parameters and the solar radiation may be calculated
   !! from longitude, latitude, time and cloudiness.
   !! Albedo correction is applied according to a configuration variable.
   !! For the prescibed fluxes and solar radiation,
   !! values may be constant or read in from files. All necessary
   !! setting have to be made in `gotm.yaml`.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Hans Burchard
   use gotm_kinds, only: rk
   use airsea_variables
   use time,         only: julian_day, yearday, time_diff
   use input,        only: read_obs, type_scalar_input, method_unsupported, register_input

   IMPLICIT NONE

   private
   public                              :: init_airsea, post_init_airsea
   public                              :: do_airsea
   public                              :: clean_airsea
   public                              :: set_sst
   public                              :: set_ssuv
   public                              :: surface_fluxes
   public                              :: integrated_fluxes
#ifdef _PRINTSTATE_
   public                              :: print_state_airsea
#endif

   public :: set_airsea_state, free_airsea_state
   public :: fluxes_for_sst

   type, public :: type_airsea_state
      !! The state of the air-sea module in one water column: the meteorological and
      !! flux inputs, the surface fluxes, the sea surface values and the position.
      !! Configuration (methods, constants) is shared; so are the work variables of
      !! airsea_variables (es, ea, qa, ta, ...), which every flux calculation sets
      !! before using them.
      !! The module-level names point into the *current* state, so existing code works
      !! unchanged; [[set_airsea_state]] makes another column's state current.
      type (type_scalar_input), pointer :: u10_input => null()
      type (type_scalar_input), pointer :: v10_input => null()
      type (type_scalar_input), pointer :: airp_input => null()
      type (type_scalar_input), pointer :: airt_input => null()
      type (type_scalar_input), pointer :: hum_input => null()
      type (type_scalar_input), pointer :: cloud_input => null()
      type (type_scalar_input), pointer :: I_0 => null()
      type (type_scalar_input), pointer :: ql_input => null()
      type (type_scalar_input), pointer :: heat_input => null()
      type (type_scalar_input), pointer :: tx_input => null()
      type (type_scalar_input), pointer :: ty_input => null()
      type (type_scalar_input), pointer :: precip_input => null()
      type (type_scalar_input), pointer :: sst_obs_input => null()
      type (type_scalar_input), pointer :: sss_input => null()
      real(rk) :: w = 0._rk
      real(rk) :: albedo = 0._rk
      real(rk) :: qe = 0._rk
      real(rk) :: qh = 0._rk
      real(rk) :: tx = 0._rk
      real(rk) :: ty = 0._rk
      real(rk) :: evap = 0._rk
      real(rk) :: sst = 0._rk
      real(rk) :: ssu = 0._rk
      real(rk) :: ssv = 0._rk
      real(rk) :: int_precip = 0._rk
      real(rk) :: int_evap = 0._rk
      real(rk) :: int_fwf = 0._rk
      real(rk) :: int_swr = 0._rk
      real(rk) :: int_heat = 0._rk
      real(rk) :: int_total = 0._rk
      real(rk) :: bio_drag_scale = 0._rk
      real(rk) :: bio_albedo = 0._rk
      real(rk) :: dlon = 0._rk
      real(rk) :: dlat = 0._rk
      integer :: mjul = 0
      integer :: msecs = 0
      real(rk) :: ql_down = 0._rk   ! downward longwave of this step (longwave from file, type downward)
      logical :: ql_net = .false.   ! ql_input%value already holds the net longwave of this step
   end type type_airsea_state

   type (type_airsea_state), public, target, save :: default_airsea_state
      !! The state used by a single simulation (and the initial current state)
   type (type_airsea_state), public, pointer :: current_airsea_state => default_airsea_state
      !! The current state: the state that the module-level names point to, and
      !! the state that the initialisation sets up

   interface init_airsea
      module procedure init_airsea_yaml
   end interface

   integer,  public :: shortwave_type !! Meteorological forcing variables
   integer,  public :: longwave_type
   integer,  public :: hum_method
   character(len=PATH_MAX) :: meteo_file
   type (type_scalar_input), public, pointer :: u10_input => null(), v10_input => null()
   type (type_scalar_input), public, pointer :: airp_input => null()
   type (type_scalar_input), public, pointer :: airt_input => null()
   type (type_scalar_input), public, pointer :: hum_input => null()
   type (type_scalar_input), public, pointer :: cloud_input => null()
   real(rk), public, pointer :: w => default_airsea_state%w !! wind speed (m/s)
   type (type_scalar_input), public, pointer :: I_0 => null(), ql_input => null() !! surface shortwave radiation and surface heat flux (W/m^2)
   real(rk), public, pointer :: albedo => default_airsea_state%albedo
   type (type_scalar_input), public, pointer :: heat_input => null()
   real(rk), public, pointer :: qe => default_airsea_state%qe, qh => default_airsea_state%qh
   real(rk), public, pointer :: tx => default_airsea_state%tx, ty => default_airsea_state%ty !! surface stress components (Pa)
   type (type_scalar_input), public, pointer :: tx_input => null(), ty_input => null()
   type (type_scalar_input), public, pointer :: precip_input => null() !! precipitation and  evaporation (m/s)
   real(rk), public, pointer :: evap => default_airsea_state%evap
   real(rk), public, pointer :: sst => default_airsea_state%sst !! sea surface temperature (degC), sea surface salinity (psu), sea surface current components (m/s)
   type (type_scalar_input), public, pointer :: sst_obs_input => null()
   type (type_scalar_input), public, pointer :: sss_input => null()
   real(rk), public, pointer :: ssu => default_airsea_state%ssu
   real(rk), public, pointer :: ssv => default_airsea_state%ssv
   real(rk), public, pointer :: int_precip => default_airsea_state%int_precip, int_evap => default_airsea_state%int_evap, int_fwf => default_airsea_state%int_fwf !! integrated precipitationa and evaporation + sum (m)
   real(rk), public, pointer :: int_swr => default_airsea_state%int_swr, int_heat => default_airsea_state%int_heat !! integrated short-wave radiation, surface heat flux (J/m^2)
   real(rk), public, pointer :: int_total => default_airsea_state%int_total !! sum of short wave radiation and surface heat flux (J/m^2)
   real(rk), public, pointer :: bio_drag_scale => default_airsea_state%bio_drag_scale, bio_albedo => default_airsea_state%bio_albedo !! feedbacks to drag and albedo by biogeochemistry
#ifndef INTERPOLATE_METEO
   integer,  parameter                 :: meteo_unit=20
#endif
   integer,  parameter                 :: CONSTVAL=1
   integer,  parameter                 :: FROMFILE=2
#ifndef INTERPOLATE_METEO
   logical                   :: init_saved_vars
#endif
   integer, public           :: albedo_method
   real(rk), public          :: const_albedo
   integer, public           :: fluxes_method
   integer                   :: ssuv_method
   real(rk), pointer :: dlon => default_airsea_state%dlon, dlat => default_airsea_state%dlat
   integer, pointer :: mjul => default_airsea_state%mjul, msecs => default_airsea_state%msecs
   real(rk), pointer :: ql_down => default_airsea_state%ql_down
   logical, pointer :: ql_net => default_airsea_state%ql_net

   contains

   subroutine init_airsea_yaml()
   !! Initialise the air--sea interaction module
   !!
   !! This routine initialises the air-sea module by reading various variables
   !! from `gotm.yaml` and opens relevant files.
   !! These parameters are:
   !!
   !! | Parameter | Description |
   !! |-----------|-------------|
   !! | `calc_fluxes` | `.true.`: Sensible, latent and longwave-radiation are calculated by |
   !! |  | means of bulk formulae. In this case, `meteo_file` must be |
   !! |  | given and `hum_method` must be specified. |
   !! |  | `.false.`: Surface fluxes and solar radiation are prescribed. |
   !! | `fluxes_method` | Select which parameterisation to use for latent and sensible fluxes: |
   !! |  | 1: Kondo (1975) |
   !! |  | 2: Fairall et al. (1996) |
   !! | `longwave_radiation_method` | Select which parameterisation to use: |
   !! |  | 3: Clark et al. (1974) |
   !! |  | 4: Hastenrath and Lamb (1978) |
   !! |  | 5: Bignami et al. (1995) |
   !! |  | 6: Berliandand Berliand (1952) |
   !! |  | 7: Josey et al. (2003) - 1 |
   !! |  | 8: Josey et al. (2003) - 2 |
   !! | `meteo_file` | file with meteo data (for `calc_fluxes=.true.`) with |
   !! |  | date: `yyyy-mm-dd hh:mm:ss` |
   !! |  | \(x\)-component of wind (10 m) in \(\mathrm{m\,s^{-1}}\) |
   !! |  | \(y\)-component of wind (10 m) in \(\mathrm{m\,s^{-1}}\) |
   !! |  | air pressure (2 m) in hectopascal |
   !! |  | dry air temperature (2 m) in Celsius |
   !! |  | rel. hum. in % or wet bulb temp. in C or dew point temp. in C |
   !! |  | cloud cover in 1/10 |
   !! |  | Example: |
   !! |  | `1998-01-01 00:00:00    6.87  10.95 1013.0   6.80   73.2   0.91` |
   !! | `hum_method` | 1: relative humidity in % given as 7. column in `meteo_file` |
   !! |  | 2: wet bulb temperature in Celsius given as 7. column in `meteo_file` |
   !! |  | 3: dew point temperature in Celsius given as 7. column in `meteo_file` |
   !! |  | 4: specific humidity in \(\mathrm{kg\,kg^{-1}}\) given as 7. column in `meteo_file` |
   !! | `heat_method` | 0: heat flux not prescribed |
   !! |  | 1: constant value for short wave radiation (`const_swr`) |
   !! |  | and surface heat flux (`const_qh`) |
   !! |  | 2: `swr`, `heat` are read from `heatflux_file` |
   !! | `rain_impact` | `.true.`: include sensible- and momentum-flux from precipitation |
   !! | `calc_evaporation` | `.true.`: calculate evaporation/condensation (m/s) |
   !! | `swr_method` | 1: constant value for short wave radiation (`const_swr`) |
   !! |  | 2: read short wave radiation from file |
   !! |  | 3: Solar radiation is calculated from time, longitude, latitude, |
   !! |  | and cloud cover. |
   !! | `albedo_method` | 0=const, 1=Payne, 2=Cogley |
   !! | `const_albedo` | used if `albedo_method`=0 - must be <= 1.0 |
   !! | `const_swr` | constant value for short wave radiation in \(\mathrm{W\,m^{-2}}\) |
   !! |  | (always positive) |
   !! | `swr_file` | file with short wave radiation in \(\mathrm{W\,m^{-2}}\) |
   !! | `swr_factor` | scales data read from file to  \(\mathrm{W\,m^{-2}}\) - defaults to 1 |
   !! | `shf_factor` | scales surface heat fluxes - defaults to 1 |
   !! | `const_heat ` | constant value for surface heat flux in  \(\mathrm{W\,m^{-2}}\) |
   !! |  | (negative for heat loss) |
   !! | `heatflux_file` | file with date and `heat` in \(\mathrm{W\,m^{-2}}\) |
   !! | `momentum_method` | 0: momentum flux not prescribed |
   !! |  | 1: constant momentum fluxes `const_tx`, `const_tx` given |
   !! |  | 2: surface momentum fluxes given from file `momentumflux_file` |
   !! | `const_tx` | \(x\)-component of constant surface momentum flux in \(\mathrm{N\,m^{-2}}\) |
   !! | `const_ty` | \(y\)-component of constant surface momentum flux in \(\mathrm{N\,m^{-2}}\) |
   !! | `momentumflux_file` | File with date, `tx` and `ty` given |
   !! | `precip_method` | 0: precipitation not included == precip=0. |
   !! |  | 1: constant value for precipitation in  \(\mathrm{m\,s^{-1}}\) |
   !! |  | 2: values for precipitation read from file `precip_file` |
   !! | `const_precip` | value for precip in \(\mathrm{m\,s^{-1}}\) |
   !! | `precip_file` | file with date and `precip` in \(\mathrm{m\,s^{-1}}\) |
   !! | `precip_factor` | scales data read from file to  \(\mathrm{m\,s^{-1}}\) - defaults to 1 |
   !! | `sst_method` | 0: no independent SST observation is read from file |
   !! |  | 2: independent SST observation is read from file, only for output |
   !! | `sst_file` | file with date and SST (sea surface temperature) in Celsius |
   !! | `sss_method` | 0: no independent SSS observation is read from file |
   !! |  | 2: independent SSS observation is read from file, only for output |
   !! | `sss_file` | file with date and SSS (sea surface salinity) in psu |
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   use settings

   IMPLICIT NONE

   class (type_gotm_settings), pointer :: branch, twig, leaf
   LEVEL1 'init_airsea_yaml'

   ! The input objects of a new state (the current state)
   allocate(current_airsea_state%u10_input)
   allocate(current_airsea_state%v10_input)
   allocate(current_airsea_state%airp_input)
   allocate(current_airsea_state%airt_input)
   allocate(current_airsea_state%hum_input)
   allocate(current_airsea_state%cloud_input)
   allocate(current_airsea_state%I_0)
   allocate(current_airsea_state%ql_input)
   allocate(current_airsea_state%heat_input)
   allocate(current_airsea_state%tx_input)
   allocate(current_airsea_state%ty_input)
   allocate(current_airsea_state%precip_input)
   allocate(current_airsea_state%sst_obs_input)
   allocate(current_airsea_state%sss_input)
   call set_airsea_state(current_airsea_state)

   branch => settings_store%get_typed_child('surface')

   twig => branch%get_typed_child('fluxes', 'heat and momentum fluxes')
   call twig%get(fluxes_method, 'method', 'method to calculate fluxes from meteorological conditions', &
                options=(/option(0, 'use prescribed fluxes', 'off'), option(1, 'Kondo (1975)', 'kondo'), option(2, 'Fairall et al. (1996)', 'fairall')/), default=0)
   call twig%get(heat_input, 'heat', 'prescribed total heat flux (sensible, latent and net longwave-radiation)', 'W/m^2', &
                default=0._rk)
   call twig%get(tx_input, 'tx', 'prescribed momentum flux in West-East direction', 'Pa', &
                default=0._rk)
   call twig%get(ty_input, 'ty', 'prescribed momentum flux in South-North direction', 'Pa', &
                default=0._rk)

   call branch%get(u10_input, 'u10', 'wind speed in West-East direction @ 10 m', 'm/s', &
                default=0._rk)
   call branch%get(v10_input, 'v10', 'wind speed in South-North direction @ 10 m', 'm/s', &
                default=0._rk)
   call branch%get(ssuv_method, 'ssuv_method', 'wind treatment', &
                options=(/option(0, 'use absolute wind speed', 'absolute'), option(1, 'use wind speed relative to current velocity', 'relative')/), default=1, display=display_advanced)
   call branch%get(airp_input, 'airp', 'air pressure', 'Pa', &
                default=0._rk)
   call branch%get(airt_input, 'airt', 'air temperature @ 2 m', 'Celsius or K', &
                default=0._rk)
   call branch%get(hum_input, 'hum', 'humidity @ 2 m', '', &
                default=0._rk, pchild=leaf)
   call leaf%get(hum_method, 'type', 'humidity metric', &
                options=(/option(1, 'relative humidity (%)', 'relative'), option(2, 'wet-bulb temperature', 'wet_bulb'), &
                option(3, 'dew point temperature', 'dew_point'), option(4 ,'specific humidity (kg/kg)', 'specific')/), default=1)
   call branch%get(cloud_input, 'cloud', 'cloud cover', '1', &
                minimum=0._rk, maximum=1._rk, default=0._rk)
   call branch%get(precip_input, 'precip', 'precipitation', 'm/s', &
                default=0._rk, pchild=leaf)
   call leaf%get(rain_impact, 'flux_impact', 'include effect on fluxes of sensible heat and momentum', &
                default=.false.)
   call branch%get(calc_evaporation, 'calc_evaporation', 'calculate evaporation from meteorological conditions', &
                default=.false.)

   call branch%get(I_0, 'swr', 'shortwave radiation', 'W/m^2', &
                pchild=leaf, minimum=0._rk,default=0._rk, method_constant=1, method_file=2, extra_options=(/option(3, 'from time, location and cloud cover', 'calculate')/))
   call leaf%get(shortwave_type, 'type', 'shortwave type from file', &
     options=(/option(1, 'net shortwave radiation'), option(2, 'downward shortwave radiation')/), default=1)
   call branch%get(ql_input, 'longwave_radiation', 'net longwave radiation', 'W/m^2', &
                pchild=leaf, default=0._rk, method_file=2, &
               extra_options=(/option(CLARK, 'Clark et al. (1974)', 'Clark'), option(HASTENRATH_LAMB, 'Hastenrath and Lamb (1978)', 'Hastenrath_Lamb'), option(BIGNAMI, 'Bignami et al. (1995)', 'Bignami'), option(BERLIAND_BERLIAND, 'Berliand and Berliand (1952)', 'Berliand_Berliand'), option(JOSEY1, 'Josey et al. (2003) - 1', 'Josey1'), option(JOSEY2, 'Josey et al. (2003) - 2', 'Josey2')/), default_method=CLARK)
   call leaf%get(longwave_type, 'type', 'longwave type from file', &
     options=(/option(1, 'net longwave radiation'), option(2, 'downward longwave radiation')/), default=1)

   twig => branch%get_typed_child('albedo')
   call twig%get(albedo_method, 'method', 'method to compute albedo', &
                options=(/option(0, 'constant', 'constant'), option(PAYNE, 'Payne (1972)', 'Payne'), option(COGLEY, 'Cogley (1979)', 'Cogley')/), default=PAYNE)
   call twig%get(const_albedo, 'constant_value', 'constant value to use throughout the simulation', '1', &
                minimum=0._rk,maximum=1._rk,default=0._rk)

   call branch%get(sst_obs_input, 'sst', 'observed surface temperature', 'Celsius', &
                default=0._rk, display=display_advanced)
   call branch%get(sss_input, 'sss', 'observed surface salinity', 'psu', &
                default=0._rk, display=display_advanced)
   LEVEL2 'done'
   return
   end subroutine init_airsea_yaml

!-----------------------------------------------------------------------

   subroutine post_init_airsea(lat,lon)
   !! Complete the initialisation of the air--sea interaction module
   !!
   !! This routine initialises the module variables, stores the provided
   !! longitude and latitude and registers the meteorological and flux
   !! inputs that are needed for the configured methods.
   !! The configuration parameters are read by [[init_airsea_yaml]].
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   IMPLICIT NONE

   ! Arguments
   real(rk), intent(in) :: lat,lon
      !! latitude and longitude (degrees)
   LEVEL1 'post_init_airsea'

#ifndef INTERPOLATE_METEO
!  Ensure that variables with the "save" attribute will be initialized later on.

   init_saved_vars = .true.
#endif

!  wind speed (m/s)
   w = 0._rk

!  surface short-wave radiation and surface heat flux (W/m^2)
   albedo = 0._rk

!  precipitation and  evaporation (m/s)
   evap   = 0._rk

!  sea surface temperature (degC) and sea surface salinity (psu)
   sst     = 0._rk

!  sea surface velocities (m/s)
   ssu = 0._rk
   ssv = 0._rk

!  initialize additional variables defined in airsea_variables module
   es   = 0._rk
   ea   = 0._rk
   qs   = 0._rk
   qa   = 0._rk
   L    = 0._rk
   rhoa = 0._rk

!  Initialize feedbacks to drag and albedo from biogeochemistry
   bio_drag_scale = 1._rk
   bio_albedo     = 0._rk

!  initialize integrated freshwater and heat fluxes
   int_precip= 0._rk
   int_evap  = 0._rk
   int_fwf   = 0._rk
   int_swr   = 0._rk
   int_heat  = 0._rk
   int_total = 0._rk

!  store provided longitude and latitude
   dlon = lon
   dlat = lat

   LEVEL1 'Air-sea fluxes:'
   if (fluxes_method /= 0) then

#ifndef INTERPOLATE_METEO
      open(meteo_unit,file=meteo_file,action='read',status='old',err=93)
#else
      call register_input(u10_input)
      call register_input(v10_input)
      call register_input(airp_input)
      call register_input(airt_input)
      call register_input(hum_input)
      call register_input(cloud_input)
#endif

      LEVEL2 'albedo method: ',albedo_method

!  The short wave radiation
      LEVEL2 'short wave radition:'
      call register_input(I_0)
      select case (I_0%method)
         case(2)
           select case (shortwave_type)
               case(1)
                  LEVEL3 'net shortwave radiation'
               case(2)
                  LEVEL3 'downward shortwave radiation'
            end select
         case (3)
            LEVEL3 'swr=swr(t(lon),lat,cloud)'
      end select

      LEVEL2 'latent, sensible and momentum-fluxes:'
      select case (fluxes_method)
         case(1)
            LEVEL3 'using Kondo formulation'
         case(2)
            LEVEL3 'using Fairall et. all formulation'
         case default
      end select
      select case (ql_input%method)
         case(2)
           call register_input(ql_input)
           select case (longwave_type)
               case(1)
                  LEVEL3 'net longwave radiation'
               case(2)
                  LEVEL3 'downward longwave radiation'
            end select
         case(CLARK)
            LEVEL2 'longwave radiation:'
            LEVEL3 'using Clark formulation'
         case(HASTENRATH_LAMB)
            LEVEL2 'longwave radiation:'
            LEVEL3 'using Hastenrath formulation'
         case(BIGNAMI)
            LEVEL2 'longwave radiation:'
            LEVEL3 'using Bignami formulation'
         case(BERLIAND_BERLIAND)
            LEVEL2 'longwave radiation:'
            LEVEL3 'using Berliand formulation'
         case(JOSEY1)
            LEVEL2 'longwave radiation:'
            LEVEL3 'using Josey-1 formulation'
         case(JOSEY2)
            LEVEL2 'longwave radiation:'
            LEVEL3 'using Josey-2 formulation'
         case default
      end select

   else

      LEVEL2 'Air-sea exchanges will be read from file(s)'
      if (I_0%method .eq. 3) then
         FATAL 'Not possible to calculate swr if heat and momentum fluxes are prescribed'
         stop 'post_init_airsea'
      end if
      call register_input(I_0)
!     The heat fluxes
      call register_input(heat_input)

!     The momentum fluxes
      call register_input(tx_input)
      call register_input(ty_input)

   end if

!  The fresh water fluxes (used with prescribed and calculated fluxes of heat/momentum)
   call register_input(precip_input)
   LEVEL2 'rain_impact=      ',rain_impact
   LEVEL2 'calc_evaporation= ',calc_evaporation

!  The observed sea surface temperature
   call register_input(sst_obs_input)

!  The observed sea surface salinity
   call register_input(sss_input)
   LEVEL2 'done'
   return

93 FATAL 'I could not open ',trim(meteo_file)
   stop 'init_airsea'

   end subroutine post_init_airsea

!-----------------------------------------------------------------------

   subroutine surface_fluxes(surface_temp,sensible,latent,longwave_radiation)
   !! Compute surface heat fluxes for a given surface temperature

   IMPLICIT NONE

   ! Arguments
   real(rk), intent(in) :: surface_temp
      !! sea surface temperature (degC)
   real(rk), intent(out) :: sensible,latent,longwave_radiation
      !! sensible and latent heat flux and net longwave radiation (W/m^2)

   call set_sst(surface_temp)
   call flux_from_meteo(mjul,msecs)
   sensible = qh
   latent = qe
#if 0
   if (qe .lt. 0._rk) then
      STDERR 'Stefan# ',qh/qe
   end if
#endif
   longwave_radiation = ql_input%value
   return
   end subroutine surface_fluxes

!-----------------------------------------------------------------------

   subroutine do_airsea(jul,secs)
   !! Obtain the air--sea fluxes
   !!
   !! Depending on the value of the boolean variable `calc_fluxes`,
   !! the subroutines for the calculation of the fluxes
   !! and the short wave radiation are
   !! called or the fluxes are directly read in from
   !! `gotm.yaml` as constants or read in from files.
   !! Furthermore, the surface freshwater flux is set to a constant
   !! value or is read in from a file.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: jul
      !! Julian day
   integer, intent(in) :: secs
      !! Seconds of day
   real(rk)        :: hh
   real(rk)        :: solar_zenith_angle
   real(rk)        :: shortwave_radiation
   real(rk)        :: zenith_angle
   real(rk)        :: albedo_water
   logical         :: have_zenith_angle

   have_zenith_angle = .false.
   ql_net = .false.   ! the inputs hold this step's values
   if (fluxes_method /= 0) then
!     Calculate bulk fluxes from meteorological conditions and surface state (sst,ssu,ssv).
      call flux_from_meteo(jul,secs)

!     Optionally calculate surface shortwave radiation from location, time, cloud cover.
      if (I_0%method .eq. 3) then
         hh = secs*(1._rk/3600)
         zenith_angle = solar_zenith_angle(yearday,hh,dlon,dlat)
         have_zenith_angle = .true.
         I_0%value = I_0%scale_factor*shortwave_radiation(zenith_angle,yearday,dlon,dlat,cloud_input%value)
      end if
      heat_input%value = heat_input%scale_factor*heat_input%value
   end if

   if (I_0%method .eq. 3 .or. (I_0%method .eq. 2 .and. shortwave_type .eq. 2)) then
      if (.not. have_zenith_angle) then
         hh = secs*(1._rk/3600)
         zenith_angle = solar_zenith_angle(yearday,hh,dlon,dlat)
      end if
      if (albedo_method .eq. 0) then
         albedo = const_albedo
      else
         albedo = albedo_water(albedo_method,zenith_angle,yearday)
      end if
   end if

   tx = tx_input%value*bio_drag_scale
   ty = ty_input%value*bio_drag_scale

!  If reading SST from file, overwrite current (model) SST with observed value,
!  to be used in output.
   if (sst_obs_input%method==FROMFILE) sst = sst_obs_input%value

#ifndef INTERPOLATE_METEO
   if (init_saved_vars) init_saved_vars = .false.
#endif

   end subroutine do_airsea

!-----------------------------------------------------------------------

   subroutine clean_airsea
   !! Finish the air--sea interactions
   !!
   !! All files related to air-sea interaction which have been opened
   !! are now closed by this routine.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   IMPLICIT NONE

#ifndef INTERPOLATE_METEO

   if (fluxes_method /= 0) close(meteo_unit)
#endif
   call free_airsea_state(default_airsea_state)
   ! Back to the initial state, so that a next simulation in the same process
   ! starts as the first did
   default_airsea_state = type_airsea_state()
   call set_airsea_state(default_airsea_state)

   end subroutine clean_airsea

!-----------------------------------------------------------------------

   subroutine fluxes_for_sst(sst_in, ssu_in, ssv_in, jul, secs, sensible, latent, longwave, taux, tauy, evaporation)
   !! The fluxes that the bulk formulae give for the sea surface temperature `sst_in`
   !! and the current meteorological inputs, *without* changing the model state.
   !!
   !! Used to compare the fluxes for two sea surface temperatures (the flux
   !! correction between an atmosphere and the ocean). Call it after the inputs have
   !! been updated and before the surface stage: after `step_prepare`, when the
   !! longwave input still holds the value read (the surface stage turns downward
   !! into net longwave radiation in place).
   !! Signs and units as in GOTM: heat fluxes (W/m^2) positive into the ocean,
   !! surface stress (Pa), evaporation (m/s, negative for loss).

   IMPLICIT NONE

   real(rk), intent(in)  :: sst_in
      !! Sea surface temperature (degC)
   real(rk), intent(in)  :: ssu_in, ssv_in
      !! Surface current (m/s), for the wind relative to it (as the surface stage
      !! sets it, if the configuration uses it)
   integer,  intent(in)  :: jul, secs
      !! Model time (Julian day, seconds of day)
   real(rk), intent(out) :: sensible, latent, longwave, taux, tauy, evaporation
      !! Sensible and latent heat flux, net longwave radiation (W/m^2), surface
      !! stress (Pa), evaporation (m/s)
   type (type_airsea_state) :: saved
   real(rk) :: ql_saved, heat_saved, tx_saved, ty_saved
   real(rk) :: es_saved, ea_saved, qs_saved, qa_saved, L_saved, rhoa_saved, ta_saved

   sensible = 0._rk; latent = 0._rk; longwave = 0._rk
   taux = 0._rk; tauy = 0._rk; evaporation = 0._rk
   if (fluxes_method == 0) return

   ! Save everything that the flux calculation changes
   saved = current_airsea_state
   ql_saved = ql_input%value; heat_saved = heat_input%value
   tx_saved = tx_input%value; ty_saved = ty_input%value
   es_saved = es; ea_saved = ea; qs_saved = qs; qa_saved = qa
   L_saved = L; rhoa_saved = rhoa; ta_saved = ta

   call set_sst(sst_in)
   call set_ssuv(ssu_in, ssv_in)
   call flux_from_meteo(jul, secs)
   sensible = qh
   latent = qe
   longwave = ql_input%value
   taux = tx_input%value
   tauy = ty_input%value
   evaporation = evap

   ! Restore (the state's input objects are the same objects)
   current_airsea_state = saved
   ql_input%value = ql_saved; heat_input%value = heat_saved
   tx_input%value = tx_saved; ty_input%value = ty_saved
   es = es_saved; ea = ea_saved; qs = qs_saved; qa = qa_saved
   L = L_saved; rhoa = rhoa_saved; ta = ta_saved
   end subroutine fluxes_for_sst

!-----------------------------------------------------------------------

   subroutine set_airsea_state(state)
   !! Make `state` the current state: the module-level names point to its variables.
   !! `state` must be a target that outlives its use.

   IMPLICIT NONE

   type (type_airsea_state), target, intent(inout) :: state
      !! State of the column to work on
   current_airsea_state => state
   u10_input => state%u10_input
   v10_input => state%v10_input
   airp_input => state%airp_input
   airt_input => state%airt_input
   hum_input => state%hum_input
   cloud_input => state%cloud_input
   I_0 => state%I_0
   ql_input => state%ql_input
   heat_input => state%heat_input
   tx_input => state%tx_input
   ty_input => state%ty_input
   precip_input => state%precip_input
   sst_obs_input => state%sst_obs_input
   sss_input => state%sss_input
   w => state%w
   albedo => state%albedo
   qe => state%qe
   qh => state%qh
   tx => state%tx
   ty => state%ty
   evap => state%evap
   sst => state%sst
   ssu => state%ssu
   ssv => state%ssv
   int_precip => state%int_precip
   int_evap => state%int_evap
   int_fwf => state%int_fwf
   int_swr => state%int_swr
   int_heat => state%int_heat
   int_total => state%int_total
   bio_drag_scale => state%bio_drag_scale
   bio_albedo => state%bio_albedo
   dlon => state%dlon
   dlat => state%dlat
   mjul => state%mjul
   msecs => state%msecs
   ql_down => state%ql_down
   ql_net => state%ql_net
   end subroutine set_airsea_state

!-----------------------------------------------------------------------

   subroutine free_airsea_state(state)
   !! Release the input objects of `state` (make another state current first if
   !! `state` is the current one)

   IMPLICIT NONE

   type (type_airsea_state), intent(inout) :: state
      !! State to release
   if (associated(state%u10_input)) deallocate(state%u10_input)
   if (associated(state%v10_input)) deallocate(state%v10_input)
   if (associated(state%airp_input)) deallocate(state%airp_input)
   if (associated(state%airt_input)) deallocate(state%airt_input)
   if (associated(state%hum_input)) deallocate(state%hum_input)
   if (associated(state%cloud_input)) deallocate(state%cloud_input)
   if (associated(state%I_0)) deallocate(state%I_0)
   if (associated(state%ql_input)) deallocate(state%ql_input)
   if (associated(state%heat_input)) deallocate(state%heat_input)
   if (associated(state%tx_input)) deallocate(state%tx_input)
   if (associated(state%ty_input)) deallocate(state%ty_input)
   if (associated(state%precip_input)) deallocate(state%precip_input)
   if (associated(state%sst_obs_input)) deallocate(state%sst_obs_input)
   if (associated(state%sss_input)) deallocate(state%sss_input)
   end subroutine free_airsea_state

!-----------------------------------------------------------------------

   subroutine flux_from_meteo(jul,secs)
   !! Read meteo data, interpolate in time
   !!
   !! For `calc_fluxes=.true.`, this routine reads meteo data
   !! from `meteo_file` and calculates for each time step
   !! in  `meteo_file` the
   !! fluxes of heat and momentum, and the net
   !! longwave radiation by calling the routines `humidity`,
   !! `longwave_radiation` and `airsea_fluxes`, see
   !! [[humidity]], [[longwave_radiation]], and [[airsea_fluxes]],
   !! a wrapper routine for using the bulk fomulae from either [Kondo (1975)](../page/bibliography.html#Kondo75)
   !! or [Fairall et al. (1996)](../page/bibliography.html#Fairalletal96a). Afterwards, the airsea fluxes
   !! are interpolated to the actual time step of GOTM. Finally, the
   !! incoming short-wave radiation is calculated by using the interpolated
   !! cloud cover and the actual UTC time of GOTM, see the routine
   !! [[shortwave_radiation]].
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: jul
      !! Julian day
   integer, intent(in) :: secs
      !! Seconds of day
!
#ifndef INTERPOLATE_METEO
   integer                   :: yy,mm,dd,hh,min,ss
   real(rk)                  :: t
   real(rk), SAVE            :: dt
   integer, save             :: meteo_jul1,meteo_secs1
   integer, save             :: meteo_jul2,meteo_secs2
   real(rk), save            :: obs(7)
   real(rk), save            :: alpha(5)
   real(rk), save            :: h1,tx1,ty1,cloud1
   real(rk), save            :: h2,tx2,ty2,cloud2
   integer, save             :: line
   integer                   :: rc
#endif
   real(rk)                  :: ta_k,tw,tw_k
#ifndef INTERPOLATE_METEO

   if (init_saved_vars) then
      meteo_jul2  = 0
      meteo_secs2 = 0
      h2     = 0._rk
      tx2    = 0._rk
      ty2    = 0._rk
      cloud2 = 0._rk
      line = 0
   end if
!  This part initialises and reads in new values if necessary.
   if(time_diff(meteo_jul2,meteo_secs2,jul,secs) .lt. 0) then
      do
         meteo_jul1 = meteo_jul2
         meteo_secs1 = meteo_secs2
         call read_obs(meteo_unit,yy,mm,dd,hh,min,ss,6,obs,rc,line=line)
         if (rc>0) then
            FATAL 'Error reading time series from '//trim(meteo_file)//' at line ',line
            stop 'flux_from_meteo'
         elseif (rc<0) then
            FATAL 'End of file reached while attempting to read new data from '//trim(meteo_file)//'. Does this file span the entire simulated period?'
            stop 'flux_from_meteo'
         end if
         call julian_day(yy,mm,dd,meteo_jul2)
         meteo_secs2 = hh*3600 + min*60 + ss
         if(time_diff(meteo_jul2,meteo_secs2,jul,secs) .gt. 0) EXIT
      end do
      u10_input%value   = obs(1)*u10_input%scale_factor
      v10_input%value   = obs(2)*v10_input%scale_factor
      airp_input%value  = obs(3)*100._rk !kbk mbar/hPa --> Pa
      airt_input%value  = obs(4)
      hum_input%value   = obs(5)
      cloud%value = obs(6)

      if (sst .lt. 100._rk) then
         tw  = sst
         tw_k= sst+KELVIN
      else
         tw  = sst-KELVIN
         tw_k= sst
      end if

      if (airt_input%value .lt. 100._rk) then
         ta_k  = airt_input%value + KELVIN
         ta = airt_input%value
      else
         ta  = airt_input%value - KELVIN
         ta_k = airt_input%value
      end if

      h1     = h2
      tx1    = tx2
      ty1    = ty2
      cloud1 = cloud2

      call humidity(hum_method,hum_input,airp_input,tw,ta)
      if (ql_input%method .eq. 0) then
         ! constant
       elseif (ql_input%method .eq. 2) then
         select case(longwave_type)
            case(1)
               ! already read in
            case(2)
               ql_input%value=ql_input%value-bolz*emiss*(tw**4)
         end select
      else  ! (ql_input%method .gt. 2) then
         call longwave_radiation(ql_input%method, &
                                 dlat,tw_k,ta_k,cloud_input%value,ql_input%value)
      end if
#if 0
      call airsea_fluxes(fluxes_method,rain_impact,calc_evaporation, &
                         tw,ta,u10_input%value-ssu,v10_input%value-ssv,precip_input%value,evap,tx2,ty2,qe,qh)
#else
      call airsea_fluxes(fluxes_method, &
                         tw,ta,u10_input%value-ssu,v10_input%value-ssv,precip_input%value,evap,tx2,ty2,qe,qh)
#endif
      h2     = ql_input%value+qe+qh
      cloud2 = cloud%value

      if (init_saved_vars) then
         h1     = h2
         tx1    = tx2
         ty1    = ty2
         cloud1 = cloud2
      end if

      dt = time_diff(meteo_jul2,meteo_secs2,meteo_jul1,meteo_secs1)
      alpha(2) = (h2-h1)/dt
      alpha(3) = (tx2-tx1)/dt
      alpha(4) = (ty2-ty1)/dt
      alpha(5) = (cloud2-cloud1)/dt
   end if

!  Do the time interpolation
   t  = time_diff(jul,secs,meteo_jul1,meteo_secs1)
   heat_input%value  = h1  + t*alpha(2)
   tx_input%value    = tx1 + t*alpha(3)
   ty_input%value    = ty1 + t*alpha(4)
   cloud%value = cloud1 + t*alpha(5)
#else
   if (sst .lt. 100._rk) then
      tw  = sst
      tw_k= sst+KELVIN
   else
      tw  = sst-KELVIN
      tw_k= sst
   end if

   if (airt_input%value .lt. 100._rk) then
      ta_k  = airt_input%value + KELVIN
      ta = airt_input%value
   else
      ta  = airt_input%value - KELVIN
      ta_k = airt_input%value
   end if

   call humidity(hum_method,hum_input%value,airp_input%value,tw,ta)
   if (ql_input%method .eq. 0) then
      ! constant
    elseif (ql_input%method .eq. 2) then
      select case(longwave_type)
         case(1)
            ! already read in
         case(2)
            ! downward to net; keep the downward value, as this routine may be called
            ! several times in a step (surface_fluxes as the ice model's callback)
            if (.not. ql_net) then
               ql_down = ql_input%value
               ql_net = .true.
            end if
            ql_input%value=ql_down-bolz*emiss*(tw_k**4)
      end select
   else  ! (ql_input%method .gt. 2) then
      call longwave_radiation(ql_input%method, &
                              dlat,tw_k,ta_k,cloud_input%value,ql_input%value)
   end if

   call airsea_fluxes(fluxes_method, &
                      tw,ta,u10_input%value-ssu,v10_input%value-ssv,precip_input%value,evap,tx_input%value,ty_input%value,qe,qh)
   heat_input%value = (ql_input%value+qe+qh)
#endif

   w = sqrt((u10_input%value-ssu)*(u10_input%value-ssu)+(v10_input%value-ssv)*(v10_input%value-ssv))

   end subroutine flux_from_meteo

!-----------------------------------------------------------------------

   subroutine integrated_fluxes(dt)
   !! Integrate short--wave and sea surface fluxes
   !!
   !! This utility routine integrates the short--wave radiation
   !! and heat--fluxes over time.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   IMPLICIT NONE

   ! Arguments
   real(rk), intent(in) :: dt
      !! Time step (s)

   int_precip= int_precip + dt*precip_input%value
   int_evap  = int_evap   + dt*evap
   int_fwf   = int_precip + int_evap
   int_swr   = int_swr    + dt*I_0%value
   int_heat  = int_heat   + dt*heat_input%value
   int_total = int_swr    + int_heat
   return
   end subroutine integrated_fluxes

!-----------------------------------------------------------------------

   subroutine set_sst(temp)
   !! Set the SST to be used from model.
   !!
   !! This routine sets the simulated
   !! sea surface temperature (SST) to be used for
   !! the surface flux calculations.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   IMPLICIT NONE

   ! Arguments
   real(rk), intent(in) :: temp
      !! simulated sea surface temperature (degC)

   sst = temp
   return
   end subroutine set_sst

!-----------------------------------------------------------------------

   subroutine set_ssuv(uvel,vvel)
   !! Set the surface velocities to be used from model.
   !!
   !! This routine sets the simulated
   !! sea surface velocities to be used for
   !! the surface flux calculations.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   IMPLICIT NONE

   ! Arguments
   real(rk), intent(in) :: uvel,vvel
      !! simulated sea surface velocity components (m/s)

   if (ssuv_method.ne.0) then
      ssu = uvel
      ssv = vvel
   end if

   end subroutine set_ssuv

!-----------------------------------------------------------------------

#ifdef _PRINTSTATE_
   subroutine print_state_airsea()
   !! Print the current state of the air--sea interaction module.
   !!
   !! This routine writes the value of all module-level variables to screen.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   IMPLICIT NONE

   LEVEL1 'State of airsea module:'
   LEVEL2 'calc_fluxes',calc_fluxes
   LEVEL2 'w',w
   LEVEL2 'I_0',I_0
   LEVEL2 'heat',heat
   LEVEL2 'tx,ty',tx,ty
   LEVEL2 'precip,evap',precip,evap
   LEVEL2 'sst,sst_obs,sss',sst,sst_obs,sss
   LEVEL2 'ssu,ssv',ssu,ssv
   LEVEL2 'int_swr,int_heat,int_total',int_swr,int_heat,int_total
   LEVEL2 'cloud',cloud

   LEVEL2 'swr_method',swr_method
   LEVEL2 'fluxes_method',fluxes_method
   LEVEL2 'longwave_radiation_method',longwave_radiation_method
   LEVEL2 'heat_method',heat_method
   LEVEL2 'momentum_method',momentum_method
   LEVEL2 'precip_method',precip_method
   LEVEL2 'sst_method',sst_method
   LEVEL2 'sss_method',sss_method
   LEVEL2 'ssuv_method',ssuv_method
   LEVEL2 'hum_method',hum_method
   LEVEL2 'rain_impact',rain_impact
   LEVEL2 'calc_evaporation',calc_evaporation

   LEVEL2 'meteo_file',meteo_file
   LEVEL2 'swr_file',swr_file
   LEVEL2 'heatflux_file',heatflux_file
   LEVEL2 'momentumflux_file',momentumflux_file
   LEVEL2 'precip_file',precip_file
   LEVEL2 'sss_file',sss_file
   LEVEL2 'sst_file',sst_file

   LEVEL2 'u10,v10',u10,v10
   LEVEL2 'airp',airp
   LEVEL2 'airt',airt
   LEVEL2 'hum',hum

   LEVEL2 'const_swr',const_swr
   LEVEL2 'swr_factor',swr_factor
   LEVEL2 'shf_factor',shf_factor
   LEVEL2 'const_heat',const_heat
   LEVEL2 'const_tx,const_ty',const_tx,const_ty
   LEVEL2 'const_precip',const_precip
   LEVEL2 'precip_factor',precip_factor
   LEVEL2 'dlon,dlat',dlon,dlat

   LEVEL2 'es,ea,qs,qa,L,rhoa',es,ea,qs,qa,L,rhoa

   end subroutine print_state_airsea
#endif


   end module airsea_driver

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
