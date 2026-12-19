#include"cppdefs.h"
   subroutine adv_center(N,dt,h,ho,ww,Bcup,Bcdw,Yup,Ydw,method,mode,Y)
   !! Advection schemes --- grid centers
   !!
   !! This subroutine solves a one-dimensional advection equation. There are two
   !! options, depending whether the advection should be conservative or not.
   !! Conservative advection has to be applied when settling of sediment or
   !! rising of phytoplankton is considered. In this case the advection is of
   !! the form
   !! \begin{equation}
   !! \label{Yadvection_cons}
   !! \partder{Y}{t} = - \partder{F}{z}
   !! \comma
   !! \end{equation}
   !! where \(F=wY\) is the flux caused by the advective velocity, \(w\).
   !!
   !! Non-conservative advective transport has to be applied, when the water
   !! has a non-zero vertical velocity. In three-dimensional applications,
   !! this transport would be conservative, since vertical divergence would be
   !! compensated by horizontal convergence and vice versa. However, the
   !! key assumption of one-dimensional modelling is horizontal homogeneity,
   !! such that we indeed have to apply a vertically non-conservative method,
   !! which is of the form
   !! \begin{equation}
   !! \label{Yadvection_noncons}
   !! \partder{Y}{t} = - w\partder{Y}{z}
   !! = - \left(\partder{F}{z} - Y\partder{w}{z} \right).
   !! \end{equation}
   !!
   !! The discretized form of \(\eqref{Yadvection_cons}\) is
   !! \begin{equation}
   !! \label{advDiscretized_cons}
   !! Y_i^{n+1} = Y_i^n
   !! - \dfrac{\Delta t}{h_i}
   !! \left( F^n_{i} - F^n_{i-1} \right)
   !! \comma
   !! \end{equation}
   !! where the integers \(n\) and \(i\) correspond to the present time and space
   !! level, respectively.
   !!
   !! For the non-conservative form \(\eqref{Yadvection_noncons}\),
   !! an extra term needs to be included:
   !! \begin{equation}
   !! \label{advDiscretized_noncons}
   !! Y_i^{n+1} = Y_i^n
   !! - \dfrac{\Delta t}{h_i}
   !! \left( F^n_{i} - F^n_{i-1} -Y_i^n \left(w_k-w_{k-1}  \right)\right).
   !! \end{equation}
   !!
   !! Which advection method is applied is decided by the flag `mode`,
   !! which gives conservative advection \(\eqref{advDiscretized_cons}\)
   !! for `mode=1` and
   !! non-conservative advection \(\eqref{advDiscretized_noncons}\) for `mode=0`.
   !!
   !! Fluxes are defined at the grid faces, the variable \(Y_i\) is defined at the
   !! grid centers. The fluxes are computed in an upstream-biased way,
   !! \begin{equation}
   !! \label{upstream}
   !! F^n_{i} = \dfrac{1}{\Delta t}
   !! \int_{z^\text{Face}_{i} - w \Delta t}^{z^\text{Face}_{i}} Y(z') dz'
   !! \point
   !! \end{equation}
   !! For a third-order polynomial approximation of \(Y\) (see [Pietrzak (1998)](../page/bibliography.html#Pietrzak98)),
   !! these fluxes can be written the in so-called Lax-Wendroff form as
   !! \begin{equation}
   !! \label{fluxDiscretized}
   !! \begin{array}{rcll}
   !! F_{i} &=& w_{i} \left(Y_i +  \dfrac{1}{2} \Phi^+_{i}
   !! \left(1-\magn{c_{i}} \right) \left( Y_{i+1} - Y_i \right) \right)
   !! \quad & \text{for} \quad w_{i} > 0
   !! \comma  \\[5mm]
   !! F_{i} &=& w_{i} \left(Y_{i+1} +  \dfrac{1}{2} \Phi^-_{i}
   !! \left(1-\magn{c_{i}} \right) \left( Y_i - Y_{i+1} \right) \right)
   !! \quad & \text{for} \quad w_{i} < 0
   !! \comma
   !! \end{array}
   !! \end{equation}
   !! where \(c_{i} = 2 w_{i} \Delta t / (h_i+h_{i+1})\) is the Courant number.
   !! The factors appearing in \(\eqref{fluxDiscretized}\) are defined as
   !! \begin{equation}
   !! \label{phiDiscretized}
   !! \Phi^+_{i} =  \alpha_{i} +  \beta_{i}  r^+_{i}
   !! \comma
   !! \Phi^-_{i} =  \alpha_{i} +  \beta_{i}  r^-_{i}
   !! \comma
   !! \end{equation}
   !! where
   !! \begin{equation}
   !! \label{alphaDiscretized}
   !! \alpha_{i} = \dfrac{1}{2}
   !! + \dfrac{1}{6} \left( 1- 2 \magn{c_{i}} \right) \comma
   !! \beta_{i} = \dfrac{1}{2}
   !! - \dfrac{1}{6} \left( 1- 2 \magn{c_{i}} \right)
   !! \point
   !! \end{equation}
   !! The upstream and downstream slope parameters are
   !! \begin{equation}
   !! \label{slopeDiscretized}
   !! r^+_{i} = \dfrac{Y_i - Y_{i-1}}{Y_{i+1}-Y_{i}}  \comma
   !! r^-_{i} = \dfrac{Y_{i+2} - Y_{i+1}}{Y_{i+1}-Y_{i}}
   !! \point
   !! \end{equation}
   !!
   !! To obtain monotonic and positive schemes also in the presence of strong
   !! gradients, so-called slope limiters are aplied for the factors \(\Phi^+_{i}\)
   !! and \(\Phi^-_{i}\). The two most obvious cases are
   !! the first-order upstream discretisation with \(\Phi^+_{i}=\Phi^-_{i}=0\)
   !! and the Lax-Wendroff scheme with  \(\Phi^+_{i}=\Phi^-_{i}=1\).
   !! The subroutine `adv_center` provides six different slope-limiters,
   !! all discussed in detail by [Pietrzak (1998)](../page/bibliography.html#Pietrzak98):
   !! - first-order upstream (`method=UPSTREAM`)
   !! - second-order upstream-biased polynomial scheme (`method=P1`, not yet implemented)
   !! - third-order upstream-biased polynomial scheme (`method=P2`)
   !! - third-order scheme (TVD) with Superbee limiter (`method=Superbee`)
   !! - third-order scheme (TVD) with MUSCL limiter (`method=MUSCL`)
   !! - third-order scheme (TVD) with ULTIMATE QUICKEST limiter (`method=P2_PDM`)
   !!
   !! If during a certain time step the maximum Courant number is larger
   !! than one, a split iteration will be carried out which guarantees that the
   !! split step Courant numbers are just smaller than 1.
   !!
   !! Several kinds of boundary conditions are implemented for the upper
   !! and lower boundaries. They are set by the integer values `Bcup`
   !! and `Bcdw`, that have to correspond to the parameters defined
   !! in the module `util`, see [[util]]. The
   !! following choices exist at the moment:
   !!
   !! For the value `flux`, the boundary values `Yup` and `Ydw` are
   !! interpreted as specified fluxes at the uppermost and lowest interface.
   !! Fluxes into the boundary cells are counted positive by convention.
   !! For the value `value`, `Yup` and `Ydw` specify the value
   !! of \(Y\) at the interfaces, and the flux is computed by multiplying with
   !! the (known) speed  at the interface. For the value `oneSided`,
   !! `Yup` and `Ydw` are ignored and the flux is computed
   !! from a one-sided first-order upstream discretisation using the speed
   !! at the interface and the value of \(Y\) at the center of the boundary cell.
   !! For the value `zeroDivergence`, the fluxes into and out of the
   !! respective boundary cell are set equal.
   !! This corresponds to a zero-gradient formulation, or to zero
   !! flux divergence in the boundary cells.
   !!
   !! Be careful that your boundary conditions are mathematically well defined.
   !! For example, specifying an inflow into the boundary cell with the
   !! speed at the boundary being directed outward does not make sense.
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
      c=abs(ww(k))*dt/(0.5_rk*(h(k)+h(k+1)))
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
            c=ww(k)/real(it,rk)*dt/(0.5_rk*(h(k)+h(k+1)))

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
            c=-ww(k)/real(it,rk)*dt/(0.5_rk*(h(k)+h(k+1)))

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
         error stop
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
         error stop
      end select

!     do the vertical advection step which will be used for prescribed
!     vertical flow velocity and for settling of suspended matter.

      if (mode.eq.0) then ! non-conservative
         do k=1,N
            Y(k)=Y(k)-1._rk/real(it,rk)*dt*((cu(k)-cu(k-1))/        &
                 h(k)-Y(k)*(ww(k)-ww(k-1))/h(k))
         enddo
      else                ! conservative
         do k=1,N
            Y(k)=Y(k)-1._rk/real(it,rk)*dt*((cu(k)-cu(k-1))/h(k))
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
