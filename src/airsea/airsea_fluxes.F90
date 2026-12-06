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
   use gotm_kinds, only: rk

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: method
      !! Method selector (integer code)
   real(rk), intent(in) :: sst
      !! Sea surface temperature (°C)
   real(rk), intent(in) :: airt
      !! Air temperature (°C)
   real(rk), intent(in) :: u10
      !! x-component of wind speed at 10 m height (m/s)
   real(rk), intent(in) :: v10
      !! y-component of wind speed at 10 m height (m/s)
   real(rk), intent(in) :: precip
      !! Precipitation rate (m/s)
   real(rk), intent(inout) :: evap
      !! Evaporation rate (m/s)
   real(rk), intent(out) :: taux
      !! x-component of surface wind stress (N/m^2)
   real(rk), intent(out) :: tauy
      !! y-component of surface wind stress (N/m^2)
   real(rk), intent(out) :: qe
      !! Latent heat flux (W/m^2)
   real(rk), intent(out) :: qh
      !! Sensible heat flux (W/m^2)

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

