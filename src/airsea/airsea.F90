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

   interface init_airsea
      module procedure init_airsea_yaml
   end interface

   integer,  public :: shortwave_type !! Meteorological forcing variables
   integer,  public :: longwave_type
   integer,  public :: hum_method
   character(len=PATH_MAX) :: meteo_file
   type (type_scalar_input), public, target :: u10_input,v10_input
   type (type_scalar_input), public, target :: airp_input
   type (type_scalar_input), public, target :: airt_input
   type (type_scalar_input), public, target :: hum_input
   type (type_scalar_input), public, target :: cloud_input
   REALTYPE, public, target            :: w !! wind speed (m/s)
   type (type_scalar_input), public, target :: I_0, ql_input !! surface shortwave radiation and surface heat flux (W/m^2)
   REALTYPE, public, target :: albedo
   type (type_scalar_input), public, target :: heat_input
   REALTYPE, public :: qe,qh
   REALTYPE, public, target                 :: tx,ty !! surface stress components (Pa)
   type (type_scalar_input), public, target :: tx_input,ty_input
   type (type_scalar_input), public, target :: precip_input !! precipitation and  evaporation (m/s)
   REALTYPE, public, target :: evap
   REALTYPE, public                    :: sst !! sea surface temperature (degC), sea surface salinity (psu), sea surface current components (m/s)
   type (type_scalar_input), public, target            :: sst_obs_input
   type (type_scalar_input), public, target            :: sss_input
   REALTYPE, public                    :: ssu
   REALTYPE, public                    :: ssv
   REALTYPE, public                    :: int_precip,int_evap,int_fwf !! integrated precipitationa and evaporation + sum (m)
   REALTYPE, public                    :: int_swr,int_heat !! integrated short-wave radiation, surface heat flux (J/m^2)
   REALTYPE, public                    :: int_total !! sum of short wave radiation and surface heat flux (J/m^2)
   REALTYPE, target, public            :: bio_drag_scale,bio_albedo !! feedbacks to drag and albedo by biogeochemistry
#ifndef INTERPOLATE_METEO
   integer,  parameter                 :: meteo_unit=20
#endif
   integer,  parameter                 :: CONSTVAL=1
   integer,  parameter                 :: FROMFILE=2
#ifndef INTERPOLATE_METEO
   logical                   :: init_saved_vars
#endif
   integer, public           :: albedo_method
   REALTYPE, public          :: const_albedo
   integer, public           :: fluxes_method
   integer                   :: ssuv_method
   REALTYPE                  :: dlon,dlat
   integer                   :: mjul,msecs

   contains

   subroutine init_airsea_yaml()
   !! Initialise the air--sea interaction module
   !!
   !! This routine initialises the air-sea module by reading various variables
   !! from `gotm.yaml` and opens relevant files.
   !! These parameters are:
   !!
   !! \begin{tabular}{ll}
   !! `calc_fluxes`     & `.true.`: Sensible, latent and longwave-radiation are calculated by    \\
   !! & means of bulk formulae. In this case, `meteo_file` must be      \\
   !! & given and `hum_method` must be specified.                         \\
   !! & `.false.`: Surface fluxes and solar radiation are prescribed.      \\
   !! `fluxes_method`   & Select which parameterisation to use for latent and sensible fluxes:   \\
   !! & 1: Kondo (1975)                                                        \\
   !! & 2: Fairall et al. (1996)                                               \\
   !! `longwave_radiation_method`   & Select which parameterisation to use:                        \\
   !! & 3: Clark et al. (1974)                                                 \\
   !! & 4: Hastenrath and Lamb (1978)                                          \\
   !! & 5: Bignami et al. (1995)                                               \\
   !! & 6: Berliandand Berliand (1952)                                         \\
   !! & 7: Josey et al. (2003) - 1                                         \\
   !! & 8: Josey et al. (2003) - 2                                         \\
   !! `meteo_file`      & file with meteo data (for `calc_fluxes=.true.`) with            \\
   !! & date: `yyyy-mm-dd hh:mm:ss`                                        \\
   !! & $x$-component of wind (10 m) in m\,s$^{-1}$                            \\
   !! & $y$-component of wind (10 m) in m\,s$^{-1}$                            \\
   !! & air pressure (2 m) in hectopascal                                      \\
   !! & dry air temperature (2 m) in Celsius                                   \\
   !! & rel. hum. in \% or wet bulb temp. in C or dew point temp. in C         \\
   !! & cloud cover in 1/10                                                    \\
   !! & Example:                                                               \\
   !! & `1998-01-01 00:00:00    6.87  10.95 1013.0   6.80   73.2   0.91`   \\
   !! `hum_method`        & 1: relative humidity in \% given as 7. column in `meteo_file`        \\
   !! & 2: wet bulb temperature in Celsius given as 7. column in `meteo_file`  \\
   !! & 3: dew point temperature in Celsius given as 7. column in `meteo_file` \\
   !! & 4: specific humidity in kg\,kg$^{-1}$ given as 7. column in `meteo_file` \\
   !! `heat_method`     & 0: heat flux not prescribed                                            \\
   !! & 1: constant value for short wave radiation (`const_swr`)        \\
   !! &    and surface heat flux (`const_qh`)                           \\
   !! & 2: `swr`, `heat` are read from `heatflux_file`          \\
   !! `rain_impact`     & `.true.`: include sensible- and momentum-flux from precipitation   \\
   !! `calc_evaporation`& `.true.`: calculate evaporation/condensation (m/s)                 \\
   !! `swr_method`      & 1: constant value for short wave radiation (`const_swr`)        \\
   !! & 2: read short wave radiation from file                                 \\
   !! & 3: Solar radiation is calculated from time, longitude, latitude,       \\
   !! & and cloud cover.                                                       \\
   !! `albedo_method`    & 0=const, 1=Payne, 2=Cogley \\
   !! `const_albedo`     & used if {tt albedo_method}=0 - must be <= 1.0    \\
   !! `const_swr`       & constant value for short wave radiation in W\,m$^{-2}$                 \\
   !! & (always positive)                                                      \\
   !! `swr_file`        & file with short wave radiation in W\,m$^{-2}$                          \\
   !! `swr_factor`      & scales data read from file to  W\,m$^{-2}$ - defaults to 1             \\
   !! `shf_factor`      & scales surface heat fluxes - defaults to 1                             \\
   !! `const_heat `     & constant value for surface heat flux in  W\,m$^{-2}$                   \\
   !! & (negative for heat loss)                                               \\
   !! `heatflux_file`   & file with date and `heat` in W\,m$^{-2}$                           \\
   !! `momentum_method` & 0: momentum flux not prescribed                                        \\
   !! & 1: constant momentum fluxes `const_tx`, `const_tx` given \\
   !! & 2: surface momentum fluxes given from file `momentumflux_file`  \\
   !! `const_tx`        & $x$-component of constant surface momentum flux in N\,m$^{-2}$         \\
   !! `const_ty`        & $y$-component of constant surface momentum flux in N\,m$^{-2}$         \\
   !! `momentumflux_file` & File with date, `tx` and `ty` given                          \\
   !! `precip_method`   & 0: precipitation not included == precip=0.                             \\
   !! & 1: constant value for precipitation in  m\,s$^{-1}$                    \\
   !! & 2: values for precipitation read from file `precip_file`         \\
   !! `const_precip`    & value for precip in m\,s$^{-1}$                                        \\
   !! `precip_file`     & file with date and `precip` in m\,s$^{-1}$                         \\
   !! `precip_factor`   & scales data read from file to  m\,s$^{-1}$ - defaults to 1             \\
   !! `sst_method`      & 0: no independent SST observation is read from file                    \\
   !! & 2: independent SST observation is read from file, only for output      \\
   !! `sst_file`        & file with date and SST (sea surface temperature) in Celsius            \\
   !! `sss_method`      & 0: no independent SSS observation is read from file                    \\
   !! & 2: independent SSS observation is read from file, only for output      \\
   !! `sss_file`        & file with date and SSS (sea surface salinity) in psu                   \\
   !! \end{tabular}
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   use settings

   IMPLICIT NONE

   class (type_gotm_settings), pointer :: branch, twig, leaf
   LEVEL1 'init_airsea_yaml'

!------------------------------------------------------------------------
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

   subroutine post_init_airsea(lat,lon)
   !! Initialise the air--sea interaction module
   !!
   !! This routine initialises the air-sea module by reading various variables
   !! from the `gotm.yaml` and opens relevant files.
   !! These parameters are:
   !!
   !! \begin{tabular}{ll}
   !! `calc_fluxes`     & `.true.`: Sensible, latent and longwave-radiation are calculated by    \\
   !! & means of bulk formulae. In this case, `meteo_file` must be      \\
   !! & given and `hum_method` must be specified.                         \\
   !! & `.false.`: Surface fluxes and solar radiation are prescribed.      \\
   !! `fluxes_method`   & Select which parameterisation to use for latent and sensible fluxes:   \\
   !! & 1: Kondo (1975)                                                        \\
   !! & 2: Fairall et al. (1996)                                               \\
   !! `longwave_radiation_method`   & Select which parameterisation to use:                        \\
   !! & 1: Clark et al. (1974)                                                 \\
   !! & 2: Hastenrath and Lamb (1978)                                          \\
   !! & 3: Bignami et al. (1995)                                               \\
   !! & 4: Berliandand Berliand (1952)                                         \\
   !! `meteo_file`      & file with meteo data (for `calc_fluxes=.true.`) with            \\
   !! & date: `yyyy-mm-dd hh:mm:ss`                                        \\
   !! & $x$-component of wind (10 m) in m\,s$^{-1}$                            \\
   !! & $y$-component of wind (10 m) in m\,s$^{-1}$                            \\
   !! & air pressure (2 m) in hectopascal                                      \\
   !! & dry air temperature (2 m) in Celsius                                   \\
   !! & rel. hum. in \% or wet bulb temp. in C or dew point temp. in C         \\
   !! & cloud cover in 1/10                                                    \\
   !! & Example:                                                               \\
   !! & `1998-01-01 00:00:00    6.87  10.95 1013.0   6.80   73.2   0.91`   \\
   !! `hum_method`        & 1: relative humidity in \% given as 7. column in `meteo_file`        \\
   !! & 2: wet bulb temperature in Celsius given as 7. column in `meteo_file`  \\
   !! & 3: dew point temperature in Celsius given as 7. column in `meteo_file` \\
   !! & 4: specific humidity in kg\,kg$^{-1}$ given as 7. column in `meteo_file` \\
   !! `heat_method`     & 0: heat flux not prescribed                                            \\
   !! & 1: constant value for short wave radiation (`const_swr`)        \\
   !! &    and surface heat flux (`const_qh`)                           \\
   !! & 2: `swr`, `heat` are read from `heatflux_file`          \\
   !! `rain_impact`     & `.true.`: include sensible- and momentum-flux from precipitation   \\
   !! `calc_evaporation`& `.true.`: calculate evaporation/condensation (m/s)                 \\
   !! `swr_method`      & 1: constant value for short wave radiation (`const_swr`)        \\
   !! & 2: read short wave radiation from file                                 \\
   !! & 3: Solar radiation is calculated from time, longitude, latitude,       \\
   !! & and cloud cover.                                                       \\
   !! `albedo_method`    & 0=const, 1=Payne, 2=Cogley \\
   !! `const_albedo`     & used if {tt albedo_method}=0 - must be <= 1.0    \\
   !! `const_swr`       & constant value for short wave radiation in W\,m$^{-2}$                 \\
   !! & (always positive)                                                      \\
   !! `swr_file`        & file with short wave radiation in W\,m$^{-2}$                          \\
   !! `swr_factor`      & scales data read from file to  W\,m$^{-2}$ - defaults to 1             \\
   !! `shf_factor`      & scales surface heat fluxes - defaults to 1                             \\
   !! `const_heat `     & constant value for surface heat flux in  W\,m$^{-2}$                   \\
   !! & (negative for heat loss)                                               \\
   !! `heatflux_file`   & file with date and `heat` in W\,m$^{-2}$                           \\
   !! `momentum_method` & 0: momentum flux not prescribed                                        \\
   !! & 1: constant momentum fluxes `const_tx`, `const_tx` given \\
   !! & 2: surface momentum fluxes given from file `momentumflux_file`  \\
   !! `const_tx`        & $x$-component of constant surface momentum flux in N\,m$^{-2}$         \\
   !! `const_ty`        & $y$-component of constant surface momentum flux in N\,m$^{-2}$         \\
   !! `momentumflux_file` & File with date, `tx` and `ty` given                          \\
   !! `precip_method`   & 0: precipitation not included == precip=0.                             \\
   !! & 1: constant value for precipitation in  m\,s$^{-1}$                    \\
   !! & 2: values for precipitation read from file `precip_file`         \\
   !! `const_precip`    & value for precip in m\,s$^{-1}$                                        \\
   !! `precip_file`     & file with date and `precip` in m\,s$^{-1}$                         \\
   !! `precip_factor`   & scales data read from file to  m\,s$^{-1}$ - defaults to 1             \\
   !! `sst_method`      & 0: no independent SST observation is read from file                    \\
   !! & 2: independent SST observation is read from file, only for output      \\
   !! `sst_file`        & file with date and SST (sea surface temperature) in Celsius            \\
   !! `sss_method`      & 0: no independent SSS observation is read from file                    \\
   !! & 2: independent SSS observation is read from file, only for output      \\
   !! `sss_file`        & file with date and SSS (sea surface salinity) in psu                   \\
   !! \end{tabular}
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   IMPLICIT NONE

   ! Arguments
   REALTYPE, intent(in) :: lat,lon
      !! `lat`; `lon`
   LEVEL1 'post_init_airsea'

#ifndef INTERPOLATE_METEO
!  Ensure that variables with the "save" attribute will be initialized later on.

!------------------------------------------------------------------------
   init_saved_vars = .true.
#endif

!  wind speed (m/s)
   w = _ZERO_

!  surface short-wave radiation and surface heat flux (W/m^2)
   albedo = _ZERO_

!  precipitation and  evaporation (m/s)
   evap   = _ZERO_

!  sea surface temperature (degC) and sea surface salinity (psu)
   sst     = _ZERO_

!  sea surface velocities (m/s)
   ssu = _ZERO_
   ssv = _ZERO_

!  initialize additional variables defined in airsea_variables module
   es   = _ZERO_
   ea   = _ZERO_
   qs   = _ZERO_
   qa   = _ZERO_
   L    = _ZERO_
   rhoa = _ZERO_

!  Initialize feedbacks to drag and albedo from biogeochemistry
   bio_drag_scale = _ONE_
   bio_albedo     = _ZERO_

!  initialize integrated freshwater and heat fluxes
   int_precip= _ZERO_
   int_evap  = _ZERO_
   int_fwf   = _ZERO_
   int_swr   = _ZERO_
   int_heat  = _ZERO_
   int_total = _ZERO_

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

   subroutine surface_fluxes(surface_temp,sensible,latent,longwave_radiation)
   !! surface_fluxes

   IMPLICIT NONE

   ! Arguments
   REALTYPE, intent(in) :: surface_temp
      !! Input argument `surface_temp`
   REALTYPE, intent(out) :: sensible,latent,longwave_radiation
      !! Output argument: `sensible`, `latent`, `longwave_radiation`

!------------------------------------------------------------------------
   call set_sst(surface_temp)
   call flux_from_meteo(mjul,msecs)
   sensible = qh
   latent = qe
#if 0
   if (qe .lt. _ZERO_) then
      STDERR 'Stefan# ',qh/qe
   end if
#endif
   longwave_radiation = ql_input%value
   return
   end subroutine surface_fluxes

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
   REALTYPE        :: hh
   REALTYPE        :: solar_zenith_angle
   REALTYPE        :: shortwave_radiation
   REALTYPE        :: zenith_angle
   REALTYPE        :: albedo_water
   logical         :: have_zenith_angle

!------------------------------------------------------------------------
   have_zenith_angle = .false.
   if (fluxes_method /= 0) then
!     Calculate bulk fluxes from meteorological conditions and surface state (sst,ssu,ssv).
      call flux_from_meteo(jul,secs)

!     Optionally calculate surface shortwave radiation from location, time, cloud cover.
      if (I_0%method .eq. 3) then
         hh = secs*(_ONE_/3600)
         zenith_angle = solar_zenith_angle(yearday,hh,dlon,dlat)
         have_zenith_angle = .true.
         I_0%value = I_0%scale_factor*shortwave_radiation(zenith_angle,yearday,dlon,dlat,cloud_input%value)
      end if
      heat_input%value = heat_input%scale_factor*heat_input%value
   end if

   if (I_0%method .eq. 3 .or. shortwave_type .eq. 2) then
      if (.not. have_zenith_angle) then
         hh = secs*(_ONE_/3600)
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

!------------------------------------------------------------------------
   if (fluxes_method /= 0) close(meteo_unit)
#endif

   end subroutine clean_airsea

   subroutine flux_from_meteo(jul,secs)
   !! Read meteo data, interpolate in time
   !!
   !! For `calc_fluxes=.true.`, this routine reads meteo data
   !! from `meteo_file` and calculates for each time step
   !! in  `meteo_file` the
   !! fluxes of heat and momentum, and the net
   !! longwave radiation by calling the routines `humidity`,
   !! `longwave_radiation` and `airsea_fluxes`, see sections
   !! Sec. sec:humidity, Sec. sec:back-rad, and Sec. sec:airsea-fluxes,
   !! a wrapper routine for using the bulk fomulae from either [Kondo (1975)](../page/bibliography.html#Kondo75)
   !! or [Fairall et al. (1996)](../page/bibliography.html#Fairalletal96a). Afterwards, the airsea fluxes
   !! are interpolated to the actual time step of GOTM. Finally, the
   !! incoming short-wave radiation is calculated by using the interpolated
   !! cloud cover and the actual UTC time of GOTM, see the routine
   !! `short_wave_radiation` described in Sec. sec:swr.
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
   REALTYPE                  :: t
   REALTYPE, SAVE            :: dt
   integer, save             :: meteo_jul1,meteo_secs1
   integer, save             :: meteo_jul2,meteo_secs2
   REALTYPE, save            :: obs(7)
   REALTYPE, save            :: alpha(5)
   REALTYPE, save            :: h1,tx1,ty1,cloud1
   REALTYPE, save            :: h2,tx2,ty2,cloud2
   integer, save             :: line
   integer                   :: rc
#endif
   REALTYPE                  :: ta_k,tw,tw_k
#ifndef INTERPOLATE_METEO

!------------------------------------------------------------------------
   if (init_saved_vars) then
      meteo_jul2  = 0
      meteo_secs2 = 0
      h2     = _ZERO_
      tx2    = _ZERO_
      ty2    = _ZERO_
      cloud2 = _ZERO_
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
      airp_input%value  = obs(3)*100. !kbk mbar/hPa --> Pa
      airt_input%value  = obs(4)
      hum_input%value   = obs(5)
      cloud%value = obs(6)

      if (sst .lt. 100.) then
         tw  = sst
         tw_k= sst+KELVIN
      else
         tw  = sst-KELVIN
         tw_k= sst
      end if

      if (airt_input%value .lt. 100.) then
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
   if (sst .lt. 100.) then
      tw  = sst
      tw_k= sst+KELVIN
   else
      tw  = sst-KELVIN
      tw_k= sst
   end if

   if (airt_input%value .lt. 100.) then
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
            ql_input%value=ql_input%value-bolz*emiss*(tw_k**4)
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
   REALTYPE, intent(in) :: dt
      !! Time step (s)

!------------------------------------------------------------------------
   int_precip= int_precip + dt*precip_input%value
   int_evap  = int_evap   + dt*evap
   int_fwf   = int_precip + int_evap
   int_swr   = int_swr    + dt*I_0%value
   int_heat  = int_heat   + dt*heat_input%value
   int_total = int_swr    + int_heat
   return
   end subroutine integrated_fluxes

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
   REALTYPE, intent(in) :: temp
      !! Input argument `temp`

!------------------------------------------------------------------------
   sst = temp
   return
   end subroutine set_sst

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
   REALTYPE, intent(in) :: uvel,vvel
      !! `uvel`; `vvel`

!------------------------------------------------------------------------
   if (ssuv_method.ne.0) then
      ssu = uvel
      ssv = vvel
   end if

   end subroutine set_ssuv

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
