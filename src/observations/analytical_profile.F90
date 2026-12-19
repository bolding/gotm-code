#include "cppdefs.h"
   subroutine analytical_profile(nlev,z,zs,z1,v1,z2,v2,prof)
   !! Create a three-layer analytical profile
   !!
   !! This routine creates a vertical profile `prof` with value
   !! `v1` in a surface layer down to depth `z1` and a bottom
   !! layer of value `v2` reaching from depth `z2` down to the bottom.
   !! Both layers are connected by an intermediate layer reaching from `z1`
   !! to `z2` with values linearly varying from `v1` to `v2`.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding
   use gotm_kinds, only: rk

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: z(0:nlev)
      !! Height of layer centres above bottom (m)
   real(rk), intent(in) :: zs
      !! surface elevation (m): z1 and z2 are depths below it
   real(rk), intent(in) :: z1,v1,z2,v2
      !! Depth and value at the base of the surface layer; depth and value at the top of the bottom layer
   real(rk), intent(out) :: prof(0:nlev)
      !! Resulting profile
!
   integer                   :: i
   real(rk)                  :: alpha

   if (z2-z1 .gt. -1.e-15_rk) then
         alpha = (v2-v1)/(z2-z1+2.e-15_rk)
   else
      STDERR '**********************************************'
      STDERR '* Error detected by analytical_profile.F90:  *'
      STDERR '*   z2 should be larger than z1.             *'
      STDERR '*   Please edit gotm.yaml and restart GOTM.  *'
      STDERR '**********************************************'
      error stop
   end if

   do i=nlev,1,-1
      if(-1._rk*z(i) .le. z1-zs) then
         prof(i) = v1
      end if
      if (alpha.le.1.e15_rk) then
         if(-1._rk*z(i) .gt. z1-zs .and. -1._rk*z(i) .le. z2-zs) then
            prof(i) = v1 + alpha*(-1._rk*z(i)-(z1-zs))
         end if
      end if
      if(-1._rk*z(i) .gt. z2-zs) then
         prof(i) = v2
      end if
   end do

   return
   end subroutine analytical_profile

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
