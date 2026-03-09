#include "cppdefs.h"
   subroutine airsea_fluxes(method,sst,airt,u10,v10,precip, &
                            evap,taux,tauy,qe,qh)
   !! Wrapper for air-sea fluxes calculations
   !!
   !! A wrapper around the different methods for calculating momentum
   !! fluxes and sensible and latent heat fluxes at the air-sea interface.
   !! To have a complete air-sea exchange also the short wave radiation
   !! and longwave-wave radiation must be calculated.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding
   IMPLICIT NONE
   integer, intent(in)                 :: method  !! Method selector (integer code)
   REALTYPE, intent(in)                :: sst,airt,u10,v10,precip  !! `sst`: Sea surface temperature (°C); `airt`: Air temperature (°C); `u10`: x-component of wind speed at 10 m height (m/s); `v10`: y-component of wind speed at 10 m height (m/s); `precip`: Precipitation rate (m/s)
   REALTYPE, intent(inout)             :: evap  !! Evaporation rate (m/s)
   REALTYPE, intent(out)               :: taux,tauy,qe,qh  !! `taux`: x-component of surface wind stress (N/m^2); `tauy`: y-component of surface wind stress (N/m^2); `qe`: Latent heat flux (W/m^2); `qh`: Sensible heat flux (W/m^2)
   select case (method)
      case (1) ! Kondo
         call kondo(sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
      case (2) ! Fairall et. all
         call fairall(sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
      case default
   end select

   return
   end subroutine airsea_fluxes

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org

