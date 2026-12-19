#include"cppdefs.h"
   subroutine diff_face(N,dt,cnpar,h,Bcup,Bcdw,Yup,Ydw,nuY,Lsour,Qsour,Y)
   !! Diffusion schemes --- grid faces
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   use util,          only  : Dirichlet, Neumann
   use mtridiagonal

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: N
      !! number of vertical layers
   real(rk), intent(in) :: dt
      !! time step (s)
   real(rk), intent(in) :: cnpar
      !! "implicitness" parameter
   real(rk), intent(in) :: h(0:N)
      !! layer thickness (m)
   integer,  intent(in) :: Bcup
      !! type of upper BC
   integer,  intent(in) :: Bcdw
      !! type of lower BC
   real(rk), intent(in) :: Yup
      !! value of upper BC
   real(rk), intent(in) :: Ydw
      !! value of lower BC
   real(rk), intent(in) :: nuY(0:N) !! diffusivity of Y
   real(rk), intent(in) :: Lsour(0:N)
      !! linear source term (treated implicitly)
   real(rk), intent(in) :: Qsour(0:N)
      !! constant source term (treated explicitly)
   real(rk), intent(inout) :: Y(0:N)
      !! Physical quantity Y
!
   integer                   :: i
   real(rk)                  :: a,c,l
!  Two layers (fix by Georg Umgiesser, redone): only Y(1) is unknown and both boundary
!  conditions apply to it. A Dirichlet condition sets it (the lower one first); with two
!  Neumann conditions there is no diffusion inside, only the two boundary fluxes.
!  The caller's nuY and Y(0), Y(N) are not changed.
   if (N .eq. 2) then
      if (Bcdw .eq. Dirichlet) then
         Y(1) = Ydw
      else if (Bcup .eq. Dirichlet) then
         Y(1) = Yup
      else
         Y(1) = (Y(1) + dt*Qsour(1) + 2.0_rk*dt*(Yup+Ydw)/(h(1)+h(2))) &
                / (1._rk - dt*Lsour(1))
      end if
      return
   end if

!  set up matrix

   do i=2,N-2
      c     = dt*( nuY(i+1) + nuY(i  ) )  / ( h(i)+h(i+1) ) / h(i+1)
      a     = dt*( nuY(i  ) + nuY(i-1) )  / ( h(i)+h(i+1) ) / h(i  )
      l     = dt*Lsour(i)

      cu(i) =-cnpar*c
      au(i) =-cnpar*a
      bu(i) =  1._rk + cnpar*(a + c) - l
      du(i) = (1._rk - (1._rk-cnpar)*(a + c))*Y(i)                   &
            + (1._rk - cnpar)*( a*Y(i-1) + c*Y(i+1) ) + dt*Qsour(i)
   end do

!   set up upper boundary condition
   select case(Bcup)
   case(Neumann)
      a     = dt*( nuY(N-1) + nuY(N-2) )  / ( h(N-1)+h(N) ) / h(N-1)
      l     = dt*Lsour(N-1)

      au(N-1) =-cnpar*a
      bu(N-1) =  1._rk + cnpar*a - l
      du(N-1) = (1._rk - (1._rk-cnpar)*a)*Y(N-1)                  &
              + (1._rk - cnpar)*a*Y(N-2) + dt*Qsour(N-1)                &
              + 2.0_rk*dt*Yup/( h(N-1)+h(N) )
   case(Dirichlet)
      au(N-1) = 0._rk
      bu(N-1) = 1._rk
      du(N-1) = Yup
   case default
      FATAL 'invalid boundary condition type for upper boundary'
      error stop  'diff_face.F90'
   end select

!   set up lower boundary condition
   select case(Bcdw)
   case(Neumann)
      c     = dt*( nuY(2) + nuY(1) )  / ( h(1)+h(2) ) / h(2)
      l     = dt*Lsour(1)

      cu(1) =-cnpar*c
      bu(1) =  1._rk + cnpar*c - l
      du(1) = (1._rk - (1._rk-cnpar)*c)*Y(1)                      &
            + (1._rk - cnpar)*c*Y(2)  + dt*Qsour(1)                     &
            + 2.0_rk*dt*Ydw/( h(1)+h(2) )
   case(Dirichlet)
      bu(1) = 1._rk
      cu(1) = 0._rk
      du(1) = Ydw
   case default
      FATAL 'invalid boundary condition type for lower boundary'
      error stop  'diff_face.F90'
   end select


!  solve linear system
   call tridiagonal(N,1,N-1,Y)

   return
   end subroutine diff_face

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
