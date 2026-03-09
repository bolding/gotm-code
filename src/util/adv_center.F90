#include"cppdefs.h"
   subroutine adv_center(N,dt,h,ho,ww,Bcup,Bcdw,Yup,Ydw,method,mode,Y)
   !! Advection schemes --- grid centers
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   use util

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: N
      !! number of vertical layers
   REALTYPE, intent(in) :: dt
      !! time step (s)
   REALTYPE, intent(in) :: h(0:N)
      !! layer thickness (m)
   REALTYPE, intent(in) :: ho(0:N)
      !! old layer thickness (m)
   REALTYPE, intent(in) :: ww(0:N)
      !! vertical advection speed
   integer,  intent(in) :: Bcup
      !! type of upper BC
   integer,  intent(in) :: Bcdw
      !! type of lower BC
   REALTYPE, intent(in) :: Yup
      !! value of upper BC
   REALTYPE, intent(in) :: Ydw
      !! value of lower BC
   integer,  intent(in) :: method
      !! type of advection scheme
   integer,  intent(in) :: mode
      !! advection mode (0: non-conservative, 1: conservative)
   REALTYPE, intent(inout) :: Y(0:N)
      !! Physical quantity Y
   REALTYPE,     parameter             :: one6th=1.0d0/6.0d0
   integer,      parameter             :: itmax=100
!
   integer                              :: i,k,it
   REALTYPE                             :: Yu,Yc,Yd
   REALTYPE                             :: c,cmax
   REALTYPE                             :: cu(0:N)
#ifdef DEBUG
   integer, save :: Ncall = 0

!------------------------------------------------------------------------
   Ncall = Ncall+1
   write(*,*) 'adv_center # ',Ncall
#endif

!  initialize interface fluxes with zero
   cu   = _ZERO_

!  initialize maximum Courant number
   cmax = _ZERO_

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
         if (ww(k) .gt. _ZERO_) then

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
         if (ww(N).ge._ZERO_) then
            cu(N) =  ww(N)*Y(N)
         else
            cu(N) = _ZERO_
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
         if(ww(0).le._ZERO_) then
            cu(0) =  ww(0)*Y(1)
         else
            cu(0) = _ZERO_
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

   REALTYPE function adv_reconstruct(scheme,cfl,fuu,fu,fd)
   !! adv_reconstruct
   !!
   !! ### Authors
   !! - Original author(s): Knut Klingbeil

   IMPLICIT NONE

   integer,intent(in) :: scheme
      !! Input argument `scheme`
   REALTYPE,intent(in) :: cfl,fuu,fu,fd
      !! Input argument: `cfl`, `fuu`, `fu`, `fd`
#define _TWO_ 2.0d0
   REALTYPE,parameter :: one3rd=_ONE_/3
   REALTYPE,parameter :: one6th=_ONE_/6
!
   REALTYPE           :: ratio,limiter,x,deltaf,deltafu
#ifdef DEBUG
   integer, save :: Ncall = 0

!------------------------------------------------------------------------
   Ncall = Ncall+1
   write(*,*) 'adv_reconstruct # ',Ncall
#endif

   deltaf  = fd - fu
   deltafu = fu - fuu

   if (deltaf*deltafu .gt. _ZERO_) then

      ratio = deltafu / deltaf   ! slope ratio

      select case (scheme)
         case (SUPERBEE)
            limiter = max(min(_TWO_*ratio,_ONE_),min(ratio,_TWO_))
         case (P2_PDM)
            x = one6th*(_ONE_-_TWO_*cfl)
            limiter = (_HALF_+x) + (_HALF_-x)*ratio
            limiter = min(_TWO_*ratio/(cfl+1.d-10),limiter,_TWO_/(_ONE_-cfl))
         case (SPLMAX13)
            limiter = min(_TWO_*ratio,one3rd*max(_ONE_+_TWO_*ratio,_TWO_+ratio),_TWO_)
         case (MUSCL)
            limiter = min(_TWO_*ratio,_HALF_*(_ONE_+ratio),_TWO_)
         case (P2)
            x = one6th*(_ONE_-_TWO_*cfl)
            limiter = (_HALF_+x) + (_HALF_-x)*ratio
         case (CENTRAL)
            limiter = _ONE_ / ( _ONE_ -cfl )
         case default
!           UPSTREAM
            limiter = _ZERO_
      end select

      adv_reconstruct = fu + _HALF_*limiter*(_ONE_-cfl)*deltaf

   else

      select case (scheme)
         case (P2)
            x = one6th*(_ONE_-_TWO_*cfl)
!           limiter formulation invalid for deltaf=0
            adv_reconstruct = &
                        fu + _HALF_*(_ONE_-cfl)*(  (_HALF_+x)*deltaf   &
                                                 + (_HALF_-x)*deltafu )
         case (CENTRAL)
            adv_reconstruct = _HALF_ * ( fu + fd )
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
