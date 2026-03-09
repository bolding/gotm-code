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
   integer, intent(in)                 :: method
   REALTYPE, intent(in)                :: sst,airt,u10,v10,precip
   REALTYPE, intent(inout)             :: evap
   REALTYPE, intent(out)               :: taux,tauy,qe,qh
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

