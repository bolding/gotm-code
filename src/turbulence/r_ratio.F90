#include"cppdefs.h"
   subroutine r_ratio(nlev)
   !! Update time scale ratio
   !!
   !! This routine updates the ratio \(r\) of the dissipation
   !! time scales of buoyancy variance and turbulent kinetic energy,
   !! \(r = (k_b/\epsilon_b)/(k/\epsilon)\).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

  use turbulence,  only:     tke,eps,kb,epsb
  use turbulence,  only:     r

  IMPLICIT NONE

  ! Arguments
  integer, intent(in) :: nlev
     !! Number of vertical layers

   r = kb*eps/(epsb*tke)

   return
end subroutine r_ratio


! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
