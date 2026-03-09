#include"cppdefs.h"
   subroutine r_ratio(nlev)
   !! Update time scale ratio
   !!
   !! This routine updates the ratio $r$ of the dissipation
   !! time scales as defined in Eq. (DefR).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

  use turbulence,  only:     tke,eps,kb,epsb
  use turbulence,  only:     r

  IMPLICIT NONE

  ! Arguments
  integer, intent(in) :: nlev
     !! Number of vertical layers

!------------------------------------------------------------------------
   r = kb*eps/(epsb*tke)

   return
end subroutine r_ratio


! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
