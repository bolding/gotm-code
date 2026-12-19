#include"cppdefs.h"
   subroutine diff_center(N,dt,cnpar,posconc,h,Bcup,Bcdw, &
                          Yup,Ydw,nuY,Lsour,Qsour,Taur,Yobs,Y)
   !! Diffusion schemes --- grid centers
   !!
   !! This subroutine solves the one-dimensional diffusion equation
   !! including source terms,
   !! \begin{equation}
   !! \label{YdiffCenter}
   !! \partder{Y}{t}
   !! = \partder{}{z} \left( \nu_Y \partder{Y}{z} \right)
   !! - \frac{1}{\tau_R}(Y-Y_{obs})
   !! + Y L_{\text{sour}} + Q_{\text{sour}}
   !! \comma
   !! \end{equation}
   !! for al variables defined at the centers of the grid cells, and
   !! a diffusion coefficient \(\nu_Y\) defined at the faces.
   !! Relaxation with time scale \(\tau_R\) towards observed values
   !! \(Y_{\text{obs}}\) is possible. \(L_{\text{sour}}\) specifies a
   !! linear source term, and \(Q_{\text{sour}}\) a constant source term.
   !! Central differences are used to discretize the problem
   !! as discussed in the numerics section of the mean flow chapter of the GOTM manual. The diffusion term,
   !! the linear source term, and the linear part arising from the
   !! relaxation term are treated
   !! with an implicit method, whereas the constant source term is treated
   !! fully explicit.
   !!
   !! The input parameters `Bcup` and `Bcdw` specify the type
   !! of the upper and lower boundary conditions, which can be either
   !! Dirichlet or Neumann-type. `Bcup` and `Bcdw` must have integer
   !! values corresponding to the parameters `Dirichlet` and `Neumann`
   !! defined in the module [[util]].
   !! `Yup` and `Ydw` are the values of the boundary conditions at
   !! the surface and the bottom. Depending on the values of `Bcup` and
   !! `Bcdw`, they represent either fluxes or prescribed values.
   !! The integer `posconc` indicates if a quantity is
   !! non-negative by definition (`posconc`=1, such as for concentrations)
   !! or not (`posconc`=0). For `posconc`=1 and negative
   !! boundary fluxes, the source term linearisation according to
   !! [Patankar (1980)](../page/bibliography.html#Patankar80) is applied.
   !!
   !! Note that fluxes *entering* a boundary cell are counted positive
   !! by convention. The lower and upper position for prescribing these fluxes
   !! are located at the lowest und uppermost grid faces with index "0" and
   !! index "N", respectively. If values are prescribed, they are located at
   !! the centers with index "1" and index "N", respectively.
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
   integer, intent(in) :: posconc
      !! Non-negative concentration (1) or not (0)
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
   real(rk), intent(in) :: nuY(0:N)
      !! diffusivity of Y
   real(rk), intent(in) :: Lsour(0:N)
      !! linear source term (treated implicitly)
   real(rk), intent(in) :: Qsour(0:N)
      !! constant source term (treated explicitly)
   real(rk), intent(in) :: Taur(0:N)
      !! relaxation time (s)
   real(rk), intent(in) :: Yobs(0:N)
      !! observed value of Y
   real(rk), intent(inout) :: Y(0:N)
      !! Physical quantity Y
!
   integer                   :: i
   real(rk)                  :: a,c,l
!  set up matrix

   do i=2,N-1
      c     = 2.0d0*dt*nuY(i)  /(h(i)+h(i+1))/h(i)
      a     = 2.0d0*dt*nuY(i-1)/(h(i)+h(i-1))/h(i)
      l     =     dt*Lsour(i)

      cu(i) =-cnpar*c
      au(i) =-cnpar*a
      bu(i) = 1._rk + cnpar*(a + c) - l
      du(i) = (1._rk - (1._rk-cnpar)*(a + c))*Y(i)                  &
            + (1._rk - cnpar)*( a*Y(i-1) + c*Y(i+1) ) + dt*Qsour(i)
   end do

!   set up upper boundary condition
   select case(Bcup)
   case(Neumann)
      a     = 2.0d0*dt*nuY(N-1)/(h(N)+h(N-1))/h(N)
      l     = dt*Lsour(N)

      au(N) =-cnpar*a
      if (posconc .eq. 1 .and. Yup.lt.0._rk) then ! Patankar (1980) trick
         bu(N) =  1._rk - au(N) - l  - dt*Yup/Y(N)/h(N)
         du(N) = Y(N) + dt*Qsour(N)   &
               + (1._rk - cnpar)*a*(Y(N-1)-Y(N))
      else
         bu(N) =  1._rk - au(N) - l
         du(N) = Y(N) + dt*(Qsour(N)+Yup/h(N))   &
               + (1._rk - cnpar)*a*(Y(N-1)-Y(N))
      end if
   case(Dirichlet)
      au(N) = 0._rk
      bu(N) = 1._rk
      du(N) = Yup
   case default
      FATAL 'invalid boundary condition type for upper boundary'
      error stop  'diff_center.F90'
   end select

!   set up lower boundary condition
   select case(Bcdw)
   case(Neumann)
      c     = 2.0d0*dt*nuY(1)/(h(1)+h(2))/h(1)
      l     = dt*Lsour(1)

      cu(1) =-cnpar*c
      if (posconc.eq.1 .and. Ydw.lt.0._rk) then ! Patankar (1980) trick
         bu(1) = 1._rk - cu(1) - l - dt*Ydw/Y(1)/h(1)
         du(1) = Y(1) + dt*(Qsour(1))   &
               + (1._rk - cnpar)*c*(Y(2)-Y(1))
      else
         bu(1) = 1._rk - cu(1) - l
         du(1) = Y(1) + dt*(Qsour(1)+Ydw/h(1))   &
               + (1._rk - cnpar)*c*(Y(2)-Y(1))
      end if
   case(Dirichlet)
      cu(1) = 0._rk
      bu(1) = 1._rk
      du(1) = Ydw
   case default
      FATAL 'invalid boundary condition type for lower boundary'
      error stop  'diff_center.F90'
   end select

!  relaxation to observed value
   if (minval(Taur).lt.1.d10) then
      do i=1,N
         bu(i)=bu(i)+dt/Taur(i)
         du(i)=du(i)+dt/Taur(i)*Yobs(i)
      end do
   end if

!  solve linear system
   call tridiagonal(N,1,N,Y)

   return
   end subroutine diff_center

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
