#include"cppdefs.h"
   subroutine stokes_drift_exp(nlev,z,zi)
   !! stokes_drift_exp
   !!
   !! Calculate the Stokes drift profile from surface Stokes drift and the
   !! Stokes penetration depth, assuming exponential profile.
   !!
   !! ### Authors
   !! - Original author(s): Qing Li

   use stokes_drift, only:   usprof, vsprof
   use stokes_drift, only:   us0, vs0, ds

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   REALTYPE, intent(in) :: z(0:nlev)
      !! Height of layer centres above bottom (m)
   REALTYPE, intent(in) :: zi(0:nlev)
      !! Height of layer interfaces above bottom (m)
   integer                             :: k
   REALTYPE                            :: tmp
   REALTYPE                            :: kdz, dz
!  initialization
   usprof%data = _ZERO_
   vsprof%data = _ZERO_
!  Stokes drift averaged over the grid cell, z(0) is not used

!------------------------------------------------------------------------
   do k=1,nlev
      dz = zi(k)-zi(k-1)
      kdz = 0.5*dz/ds%value
      if (kdz .lt. 100.) then
          tmp = sinh(kdz)/kdz*exp((z(k)-zi(nlev))/ds%value)
      else
          tmp = exp((z(k)-zi(nlev))/ds%value)
      end if
      usprof%data(k) = tmp*us0%value
      vsprof%data(k) = tmp*vs0%value
   end do

   return

   end subroutine stokes_drift_exp

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
