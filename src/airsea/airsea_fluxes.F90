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

   ! Arguments
   integer, intent(in) :: method
      !! Method selector (integer code)
   REALTYPE, intent(in) :: sst
      !! Sea surface temperature (°C)
   REALTYPE, intent(in) :: airt
      !! Air temperature (°C)
   REALTYPE, intent(in) :: u10
      !! x-component of wind speed at 10 m height (m/s)
   REALTYPE, intent(in) :: v10
      !! y-component of wind speed at 10 m height (m/s)
   REALTYPE, intent(in) :: precip
      !! Precipitation rate (m/s)
   REALTYPE, intent(inout) :: evap
      !! Evaporation rate (m/s)
   REALTYPE, intent(out) :: taux
      !! x-component of surface wind stress (N/m^2)
   REALTYPE, intent(out) :: tauy
      !! y-component of surface wind stress (N/m^2)
   REALTYPE, intent(out) :: qe
      !! Latent heat flux (W/m^2)
   REALTYPE, intent(out) :: qh
      !! Sensible heat flux (W/m^2)

   select case (method)
      case (1) ! Kondo
         call kondo(sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
      case (2) ! Fairall et. all
         call fairall(sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
      case (3) ! constant transfer coefficients
         call constant_cd(sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
      case default
   end select

   return
   end subroutine airsea_fluxes

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org

