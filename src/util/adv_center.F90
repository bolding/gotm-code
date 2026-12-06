#include"cppdefs.h"
   subroutine adv_center(N,dt,h,ho,ww,Bcup,Bcdw,Yup,Ydw,method,mode,Y)
   !! Advection schemes --- grid centers
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   use util

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: N
      !! number of vertical layers
   real(rk), intent(in) :: dt
      !! time step (s)
   real(rk), intent(in) :: h(0:N)
      !! layer thickness (m)
   real(rk), intent(in) :: ho(0:N)
      !! old layer thickness (m)
   real(rk), intent(in) :: ww(0:N)
      !! vertical advection speed
   integer,  intent(in) :: Bcup
      !! type of upper BC
   integer,  intent(in) :: Bcdw
      !! type of lower BC
   real(rk), intent(in) :: Yup
      !! value of upper BC
   real(rk), intent(in) :: Ydw
      !! value of lower BC
   integer,  intent(in) :: method
      !! type of advection scheme
   integer,  intent(in) :: mode
      !! advection mode (0: non-conservative, 1: conservative)
   real(rk), intent(inout) :: Y(0:N)
      !! Physical quantity Y
   real(rk),     parameter             :: one6th=1.0d0/6.0d0
   integer,      parameter             :: itmax=100
!
   integer                              :: i,k,it
   real(rk)                             :: Yu,Yc,Yd
   real(rk)                             :: c,cmax
   real(rk)                             :: cu(0:N)
#ifdef DEBUG
   integer, save :: Ncall = 0

   Ncall = Ncall+1
   write(*,*) 'adv_center # ',Ncall
#endif

!  initialize interface fluxes with zero
   cu   = 0._rk

!  initialize maximum Courant number
   cmax = 0._rk

!  compute maximum Courant number
   do k=1,N-1
      c=abs(ww(k))*dt/(0.5*(h(k)+h(k+1)))
      if (c.gt.cmax) cmax=c
   enddo

   it=min(itmax,int(cmax)+1)

#ifdef DEBUG
   if (it .gt. 1) then
      STDERR 'In adv_center():'
      STDERR 'Maximum Courant number is ',cmax
      STDERR it,' iterations used for vertical advection'
   endif
#endif
   if (it .eq. itmax) then
      STDERR 'adv_center: clipped to maximum number of iterations'
      STDERR '            cfl=',real(cmax/itmax)
   end if

!  splitting loop
   do i=1,it

!     vertical loop
      do k=1,N-1

!        compute the slope ration
         if (ww(k) .gt. 0._rk) then

!           compute Courant number
            c=ww(k)/float(it)*dt/(0.5*(h(k)+h(k+1)))

            if (k .gt. 1) then
               Yu=Y(k-1)                              ! upstream value
            else
               Yu=Y(k)
            end if
            Yc=Y(k  )                                 ! central value
            Yd=Y(k+1)                                 ! downstream value

!        negative speed
         else

!           compute Courant number
            c=-ww(k)/float(it)*dt/(0.5*(h(k)+h(k+1)))

            if (k .lt. N-1) then
               Yu=Y(k+2)                              ! upstream value
            else
               Yu=Y(k+1)
            end if
            Yc=Y(k+1)                                 ! central value
            Yd=Y(k  )                                 ! downstream value

         end if

!        compute the limited flux
         Yc = adv_reconstruct(method,c,Yu,Yc,Yd)
         cu(k) = ww(k) * Yc

      end do

!     do the upper boundary conditions
      select case (Bcup)
      case (flux)
         cu(N) = - Yup              ! flux into the domain is positive
      case (value)
         cu(N) =  ww(N)*Yup
      case (oneSided)
         if (ww(N).ge.0._rk) then
            cu(N) =  ww(N)*Y(N)
         else
            cu(N) = 0._rk
         end if
      case (zeroDivergence)
         cu(N) = cu(N-1)
      case default
         FATAL 'unkown upper boundary condition type in adv_center()'
         stop
      end select


!     do the lower boundary conditions
      select case (Bcdw)
      case (flux)
         cu(0) =   Ydw               ! flux into the domain is positive
      case (value)
         cu(0) =  ww(0)*Ydw
      case (oneSided)
         if(ww(0).le.0._rk) then
            cu(0) =  ww(0)*Y(1)
         else
            cu(0) = 0._rk
         end if
      case (zeroDivergence)
         cu(0) = cu(1)
      case default
         FATAL 'unkown lower boundary condition type in adv_center()'
         stop
      end select

!     do the vertical advection step which will be used for prescribed
!     vertical flow velocity and for settling of suspended matter.

      if (mode.eq.0) then ! non-conservative
         do k=1,N
            Y(k)=Y(k)-1./float(it)*dt*((cu(k)-cu(k-1))/        &
                 h(k)-Y(k)*(ww(k)-ww(k-1))/h(k))
         enddo
      else                ! conservative
         do k=1,N
            Y(k)=Y(k)-1./float(it)*dt*((cu(k)-cu(k-1))/h(k))
         enddo
      end if

   end do ! end of the iteration loop


#ifdef DEBUG
   write(*,*) 'Leaving adv_center()'
   write(*,*)
#endif

   contains

   real(rk) function adv_reconstruct(scheme,cfl,fuu,fu,fd)
   !! adv_reconstruct
   !!
   !! ### Authors
   !! - Original author(s): Knut Klingbeil

   IMPLICIT NONE

   integer,intent(in) :: scheme
      !! type of advection scheme
   real(rk),intent(in) :: cfl,fuu,fu,fd
      !! Courant number (`cfl`), and the upstream (`fuu`), central (`fu`) and downstream (`fd`) values
   real(rk),parameter :: one3rd=1._rk/3
   real(rk),parameter :: one6th=1._rk/6
!
   real(rk)           :: ratio,limiter,x,deltaf,deltafu
#ifdef DEBUG
   integer, save :: Ncall = 0

   Ncall = Ncall+1
   write(*,*) 'adv_reconstruct # ',Ncall
#endif

   deltaf  = fd - fu
   deltafu = fu - fuu

   if (deltaf*deltafu .gt. 0._rk) then

      ratio = deltafu / deltaf   ! slope ratio

      select case (scheme)
         case (SUPERBEE)
            limiter = max(min(2._rk*ratio,1._rk),min(ratio,2._rk))
         case (P2_PDM)
            x = one6th*(1._rk-2._rk*cfl)
            limiter = (0.5_rk+x) + (0.5_rk-x)*ratio
            limiter = min(2._rk*ratio/(cfl+1.d-10),limiter,2._rk/(1._rk-cfl))
         case (SPLMAX13)
            limiter = min(2._rk*ratio,one3rd*max(1._rk+2._rk*ratio,2._rk+ratio),2._rk)
         case (MUSCL)
            limiter = min(2._rk*ratio,0.5_rk*(1._rk+ratio),2._rk)
         case (P2)
            x = one6th*(1._rk-2._rk*cfl)
            limiter = (0.5_rk+x) + (0.5_rk-x)*ratio
         case (CENTRAL)
            limiter = 1._rk / ( 1._rk -cfl )
         case default
!           UPSTREAM
            limiter = 0._rk
      end select

      adv_reconstruct = fu + 0.5_rk*limiter*(1._rk-cfl)*deltaf

   else

      select case (scheme)
         case (P2)
            x = one6th*(1._rk-2._rk*cfl)
!           limiter formulation invalid for deltaf=0
            adv_reconstruct = &
                        fu + 0.5_rk*(1._rk-cfl)*(  (0.5_rk+x)*deltaf   &
                                                 + (0.5_rk-x)*deltafu )
         case (CENTRAL)
            adv_reconstruct = 0.5_rk * ( fu + fd )
         case default
!           UPSTREAM
            adv_reconstruct = fu
      end select

   end if

#ifdef DEBUG
   write(*,*) 'Leaving adv_reconstruct()'
   write(*,*)
#endif

   end function adv_reconstruct

   end subroutine adv_center

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
