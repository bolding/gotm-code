#include"cppdefs.h"
   subroutine stokes_drift_exp(nlev,z,zi)
   !! Stokes drift profile assuming an exponential decay with depth
   !!
   !! Calculate the Stokes drift profile from surface Stokes drift and the
   !! Stokes penetration depth, assuming exponential profile.
   !!
   !! ### Authors
   !! - Original author(s): Qing Li
   use gotm_kinds, only: rk

   use stokes_drift, only:   usprof, vsprof
   use stokes_drift, only:   us0, vs0, ds

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: z(0:nlev)
      !! Height of layer centres above bottom (m)
   real(rk), intent(in) :: zi(0:nlev)
      !! Height of layer interfaces above bottom (m)
   integer                             :: k
   real(rk)                            :: tmp
   real(rk)                            :: kdz, dz
!  initialization
   usprof%data = 0._rk
   vsprof%data = 0._rk
!  Stokes drift averaged over the grid cell, z(0) is not used

   do k=1,nlev
      dz = zi(k)-zi(k-1)
      kdz = 0.5_rk*dz/ds%value
      if (kdz .lt. 100._rk) then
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
