#include"cppdefs.h"
   subroutine external_pressure(method,nlev)
   !! The external pressure-gradient
   !!
   !! This subroutine calculates the external pressure-gradient. Two methods
   !! are implemented here, relating either to the velocity vector at a
   !! given height above bed prescribed or to the vector for the vertical mean
   !! velocity. In the first case, `dpdx` and `dpdy` are \(x\)-
   !! and \(y\)-components of the prescribed velocity vector at the
   !! height `h_press` above the bed. The velocity profile will in
   !! this routive be shifted by a vertically constant vector such that the
   !! resulting profile has an (interpolated) velocity at `h_press`
   !! which is identical to the prescribed value. In the second case,
   !! `dpdx` and `dpdy` are \(x\)- and \(y\)-components of the
   !! prescribed vertical mean velocity vector, and `h_press` is
   !! not used. Here the velocity profile is shifted in such a way that
   !! the resulting mean velocty vector is identical to `dpdx` and `dpdy`.
   !!
   !! For both cases, this is a recalculation of the external pressure gradient,
   !! since at all points the same acceleration has been applied in this
   !! operator split method.
   !!
   !! If the external pressure-gradient is prescribed by the
   !! surface slope, then it is directly inserted in \(\eqref{uEq}\) and \(\eqref{vEq}\).
   !!
   !! For details of this method, see [Burchard (1999)](../page/bibliography.html#Burchard99).
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding
   use gotm_kinds, only: rk

   use meanflow,     only: u,v,h
   use observations, only: dpdx_input,dpdy_input,h_press_input

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: method
      !! method to compute external pressure gradient
   integer, intent(in) :: nlev
      !! number of vertical layers
!
   integer                             :: i
   real(rk)                            :: z(0:nlev)
   real(rk)                            :: rat,uint,vint,hint

   select case (method)
      case (1)
!        current measurement at h_press above bed
         z(1)=0.5_rk*h(1)
         i   =0
222      i=i+1
         z(i+1)=z(i)+0.5_rk*(h(i)+h(i+1))
         ! up to the top two layers (z(nlev)): above it the profile is extrapolated
         if ((z(i+1).lt.h_press_input%value).and.(i.lt.nlev-1)) goto 222
         rat=(h_press_input%value-z(i))/(z(i+1)-z(i))
         uint=rat*u(i+1)+(1-rat)*u(i)
         vint=rat*v(i+1)+(1-rat)*v(i)
         do i=1,nlev
            u(i)=u(i)+dpdx_input%value-uint
            v(i)=v(i)+dpdy_input%value-vint
         end do
      case (2)
!     vertical mean of current prescribed
         uint=0._rk
         vint=0._rk
         hint=0._rk
         do i=1,nlev
            hint=hint+h(i)
            uint=uint+h(i)*u(i)
            vint=vint+h(i)*v(i)
         end do
         uint=uint/hint
         vint=vint/hint
         do i=1,nlev
            u(i)=u(i)+dpdx_input%value-uint
            v(i)=v(i)+dpdy_input%value-vint
         end do
      case default
!     do nothing if method=0, because then
!     pressure gradient is applied directly
!     in uequation() and vequation()
   end select
   end subroutine external_pressure

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
