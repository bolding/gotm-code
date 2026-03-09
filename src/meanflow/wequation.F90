#include"cppdefs.h"
   subroutine wequation(nlev,dt)
   !! wequation
   !!
   !! This subroutine calculates vertical velocity profiles, if
   !! `w_adv_method` is 1 or 2, which has to be chosen in the
   !! `w_advspec` in `gotm.yaml`. The profiles of vertical
   !! velocity are determined by two values,
   !! the height of maximum absolute value of vertical velocity, `w_height`,
   !! and the vertical velocity at this height, `w_adv`. From `w_height`,
   !! the vertical velocity is linearly decreasing towards the surface and
   !! the bottom, where its value is zero.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding

   use meanflow    , only: zi,w
   use observations, only: w_adv_input,w_height_input

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   REALTYPE, intent(in) :: dt
      !! Time step (s)
!
   integer                   :: i
   REALTYPE                  :: z_crit

!  Vertical velocity calculation:

!------------------------------------------------------------------------
   select case(w_adv_input%method)
      case(0)
         ! no vertical advection
      case(1,2)
         ! linearly varying advection velocity with peak at "w_height"
         z_crit=zi(nlev)-0.01*(zi(nlev)-zi(0))
         if (w_height_input%value.gt.z_crit) w_height_input%value=z_crit
         z_crit=zi(0)+0.01*(zi(nlev)-zi(0))
         if (w_height_input%value.lt.z_crit) w_height_input%value=z_crit
         do i=1,nlev-1
            if (zi(i).gt.w_height_input%value) then
               w(i)=(zi(nlev)-zi(i))/(zi(nlev)-w_height_input%value)*w_adv_input%value
            else
               w(i)=(zi(0)-zi(i))/(zi(0)-w_height_input%value)*w_adv_input%value
            end if
         end do
         w(0)    =_ZERO_
         w(nlev) =_ZERO_
      case default
   end select

   return

   end subroutine wequation

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
