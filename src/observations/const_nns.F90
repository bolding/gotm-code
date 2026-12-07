#include "cppdefs.h"
   subroutine const_nns(nlev,z,zi,S_top,T_const,NN,gravity,S)
   !! Create a salinity profile with constant buoyancy frequency
   !!
   !! This routine creates a vertical salinity profile `S` with the
   !! surface value `S_top` and a constant buoyancy frequency squared `NN`,
   !! for constant temperature `T_const`.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   use density, only: get_beta

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: z(0:nlev)
      !! Height of layer centres above bottom (m)
   real(rk), intent(in) :: zi(0:nlev)
      !! Height of layer interfaces above bottom (m)
   real(rk), intent(in) :: S_top,T_const,NN
      !! Surface salinity; constant temperature; buoyancy frequency squared (1/s^2)
   real(rk), intent(in) :: gravity
      !! Gravitational acceleration (m/s^2)
   real(rk), intent(inout) :: S(0:nlev)
      !! Salinity profile
   integer                               :: i
    real(rk)                             :: lbeta   

    S(nlev) = S_top ! must be done here

    do i=nlev-1,1,-1
      ! estimate interface beta based on S above the interface
      lbeta = get_beta(S(i+1),T_const,-zi(i))

      ! use this to estimate S below the interface
      S(i)  = S(i+1) + 1._rk/(gravity*lbeta)*NN*(z(i+1)-z(i))

      ! compute improved interface beta
      lbeta  = get_beta(0.5_rk*(S(i+1)+S(i)),T_const,-zi(i))

      ! compute final salinity profile
      S(i)   = S(i+1) + 1._rk/(gravity*lbeta)*NN*(z(i+1)-z(i))
   end do
   
   end subroutine const_nns   

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
