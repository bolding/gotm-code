#include "cppdefs.h"
   subroutine const_nnt(nlev,z,zi,T_top,S_const,NN,gravity,T)
   !! Create a temperature profile with constant buoyancy frequency
   !!
   !! This routine creates a vertical temperature profile `T` with the
   !! surface value `T_top` and a constant buoyancy frequency squared `NN`,
   !! for constant salinity `S_const`.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   use density, only: get_alpha

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: z(0:nlev)
      !! Height of layer centres above bottom (m)
   real(rk), intent(in) :: zi(0:nlev)
      !! Height of layer interfaces above bottom (m)
   real(rk), intent(in) :: T_top,S_const,NN
      !! Surface temperature; constant salinity; buoyancy frequency squared (1/s^2)
   real(rk), intent(in) :: gravity
      !! Gravitational acceleration (m/s^2)
   real(rk), intent(inout) :: T(0:nlev)
      !! Temperature profile
   integer                             :: i
   real(rk)                           :: lalpha

    T(nlev) = T_top ! must be done here

    do i=nlev-1,1,-1
      ! estimate interface alpha based on T above the interface
      lalpha = get_alpha(S_const,T(i+1),-zi(i))

      ! use this to estimate T below the interface
      T(i)   = T(i+1) - 1._rk/(gravity*lalpha)*NN*(z(i+1)-z(i))

      ! compute improved interface alpha
      lalpha = get_alpha(S_const,0.5_rk*(T(i+1)+T(i)),-zi(i))

      ! compute final temperature profile
      T(i)   = T(i+1) - 1._rk/(gravity*lalpha)*NN*(z(i+1)-z(i))
   end do

   end subroutine const_nnt

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
