#include"cppdefs.h"
   subroutine potentialml(nlev,z0b,z0s,h,depth,NN)

   !! Algebraic length-scale with two master scales
   !!
   !! Computes the length scale by defining two master
   !! length scales \(l_u\) and \(l_d\)
   !! \begin{equation}
   !! \begin{array}{l}
   !! \int_{z_0}^{z_0+l_u(z_0)} (b(z_0)-b(z)) dz =k(z_0) \comma \\[4mm]
   !! \int_{z_0-l_d(z_0)}^{z_0} (b(z)-b(z_0)) dz =k(z_0)
   !! \end{array}
   !! \end{equation}
   !!
   !! From \(l_u\) and \(l_d\) two length--scales are defined: \(l_k\),
   !! a characteristic mixing length,
   !! and \(l_\epsilon\), a characteristic dissipation length.
   !! They are computed according to
   !! \begin{equation}
   !! \begin{array}{l}
   !! l_k(z_0)= \text{Min} ( l_d(z_0),l_u(z_0)) \comma \\[4mm]
   !! l_{\epsilon}(z_0)=\left( l_d(z_0)l_u(z_0)\right)^\frac{1}{2}
   !! \point
   !! \end{array}
   !! \end{equation}
   !!
   !! \(l_k\) is used in `kolpran()` to compute eddy viscosity/difussivity.
   !! \(l_{\epsilon}\) is used to compute the dissipation rate, \(\epsilon\)
   !! according to
   !! \begin{equation}
   !! \epsilon=C_{\epsilon} k^{3/2} l_{\epsilon}^{-1}
   !! \comma
   !! C_{\epsilon}=0.7
   !! \point
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s):  Manuel Ruiz Villarreal, Hans Burchard
   use gotm_kinds, only: rk

   use turbulence, only: L,eps,tke,k_min,eps_min
   use turbulence, only: cde,galp,kappa,length_lim

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! number of vertical layers
   real(rk), intent(in) :: z0b,z0s
      !! bottom and surface roughness (m)
   real(rk), intent(in) :: h(0:nlev)
      !! layer thickness (m)
   real(rk), intent(in) :: depth
      !! local depth (m)
   real(rk), intent(in) :: NN(0:nlev)
      !! buoyancy frequency (1/s^2)
!
   integer                   :: i,j
   real(rk)                  :: ds(0:nlev),db(0:nlev)
   real(rk)                  :: lu(0:nlev),ld(0:nlev)
   real(rk)                  :: lk(0:nlev),leps(0:nlev)
   real(rk)                  :: Lcrit,buoydiff,integral,ceps
   real(rk), parameter       :: NNmin=1.e-8_rk

   db(0)=0._rk
   ds(nlev)=0._rk

   do i=1,nlev-1
      db(i)=db(i-1)+h(i)      ! distance of intercace i from bottom
      ds(i)=depth-db(i)       ! distance of intercace i from surface
   end do
!  Calculation of lu and ld by solving the integral equation following
!  Gaspar (1990). Some other approximations of the integral equation
!  are possible.
! Computation of lupward
   do i=1,nlev-1
      lu(i)=0._rk
      integral=0._rk
      buoydiff=0._rk
      do j=i+1,nlev
         buoydiff=buoydiff+NN(j-1)*0.5_rk*(h(j)+h(j-1))
         integral=integral+buoydiff*h(j)
         if (integral.ge.tke(i)) then
            if(j.ne.nlev) then
               if(j.ne.i+1) then
                  lu(i)=lu(i)-(integral-tke(i))/buoydiff
               else
!           To avoid lu(i) from becoming too large if NN(i) is too small
               if(NN(i).gt.NNmin) then
                     lu(i)=sqrt(2._rk)*sqrt(tke(i))/sqrt(NN(i))
                  else
                     lu(i)=h(i)
                  end if
               end if
               goto 600
            end if
         end if
         lu(i)=lu(i)+h(j)
      end do
600   continue
!     Implicitely done in the do loop: if (lu(i).gt.ds(i)) lu(i)=ds(i)
!     lu limited by distance to surface
   end do

!  Computation of ldownward
   do i=nlev-1,1,-1
      ld(i)=0._rk
      integral=0._rk
      buoydiff=0._rk
      do j=i-1,1,-1
         buoydiff=buoydiff+NN(j)*0.5_rk*(h(j+1)+h(j))
         integral=integral-buoydiff*h(j)
         if (integral.ge.tke(i)) then
            if(j.ne.0) then
               if(j.ne.i-1) then
                  ld(i)=ld(i)-(integral-tke(i))/buoydiff
               else
!              To avoid ld(i) from becoming too large if NN(i) is too small
                  if(NN(i).gt.NNmin) then
                     ld(i)=sqrt(2._rk)*sqrt(tke(i))/sqrt(NN(i))
                  else
                     ld(i)=h(i)
                  end if
               end if
               goto 610
            end if
         end if
         ld(i)=ld(i)+h(j)
      end do
610   continue
!     if (ld(i).gt.db(i)) ld(i)=db(i) !ld limited by distance to bottom
   end do

!   Calculation of lk and leps, mixing and dissipation lengths
   do i=nlev-1,1,-1
!  Suggested by Gaspar:        lk(i)   = min(lu(i),ld(i))
      lk(i)=sqrt(lu(i)*ld(i))
      leps(i) = sqrt(lu(i)*ld(i))
   end do

!  We set L=lk because it is the one we use to calculate num and nuh
   ceps=0.7_rk
   do i=1,nlev-1
      L(i)=lk(i)
   end do

! do the boundaries assuming linear log-law length-scale
   L(0)=kappa*z0b
   L(nlev)=kappa*z0s

   do i=0,nlev

      !  clip the length-scale at the Galperin et al. (1988) value
      !  under stable stratifcitation
      if ((NN(i).gt.0).and.(length_lim)) then
         Lcrit=sqrt(2*galp*galp*tke(i)/NN(i))
         if (L(i).gt.Lcrit) L(i)=Lcrit
      end if

!     compute the dissipation rate
      eps(i)=cde*sqrt(tke(i)*tke(i)*tke(i))/L(i)

      ! substitute minimum value
      if (eps(i).lt.eps_min) then
        eps(i) = eps_min
          L(i) = cde*sqrt(tke(i)*tke(i)*tke(i))/eps_min
      endif

   enddo

   return
   end subroutine potentialml

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
