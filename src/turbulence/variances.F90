#include"cppdefs.h"
   subroutine variances(nlev,SSU,SSV)
   !! The algebraic velocity variances
   !!
   !! Using \(\eqref{bijVertical}\) and their solution
   !! in \(\eqref{b13}\) and
   !! the variances of the turbulent velocity fluctations can be
   !! evaluated according to
   !! \begin{equation}
   !! \label{variances}
   !! \begin{array}{rcl}
   !! \dfrac{\langle u'^2 \rangle}{k}
   !! &=& \dfrac23 + \dfrac{1}{\mathcal{N}\eps} \left(
   !! \left(\dfrac{a_2}{3}+a_3\right) \nu_t \left( \partder{U}{z} \right)^2
   !! -\dfrac23 a_2 \nu_t \left( \partder{V}{z} \right)^2
   !! -\dfrac43 a_5 G \right)
   !! \comma
   !! \\[7mm]
   !! \dfrac{\langle v'^2 \rangle}{k}
   !! &=& \dfrac23
   !! +\dfrac{1}{\mathcal{N}\eps} \left(
   !! \left(\dfrac{a_2}{3}+a_3\right) \nu_t \left(\partder{V}{z}\right)^2
   !! -\dfrac23 a_2 \nu_t \left(\partder{U}{z}\right)^2
   !! -\dfrac43 a_5 G \right)
   !! \comma
   !! \\[7mm]
   !! \dfrac{\langle w'^2 \rangle}{k}
   !! &=& \dfrac23
   !! +\dfrac{1}{\mathcal{N}\eps} \left(
   !! \left(\dfrac{a_2}{3}-a_3\right) P
   !! +\dfrac83 a_5 G
   !! \right)
   !! \comma
   !! \end{array}
   !! \end{equation}
   !! where the diffusivities are computed as the product of stability functions, \(\sqrt{2k}\) and \(l\)
   !! (also see [[cmue_c]] and [[cmue_d]]),
   !! and the buoyancy production, \(G\), follows from \(\eqref{computeG}\).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
  use gotm_kinds, only: rk

  use turbulence,  only:     uu,vv,ww
  use turbulence,  only:     tke,eps,P,B,Px,num
  use turbulence,  only:     cc1,ct1,a2,a3,a5

  IMPLICIT NONE

  ! Arguments
  integer,  intent(in) :: nlev
     !! number of vertical layers
  real(rk), intent(in) :: SSU(0:nlev),SSV(0:nlev)
     !! square of shear frequency (1/s^2) (from u- and v-component)

   integer                             :: i
   real(rk)                            :: N,Nt
   real(rk)                            :: fac1,fac2,fac3,fac4,fac5

   N    =   0.5_rk*cc1
   Nt   =   ct1

   do i=0,nlev

      fac1 = 2._rk/3._rk
      fac2 = 1.0_rk/( N*eps(i) )
      fac3 = a2/3.0_rk + a3
      fac4 = a2/3.0_rk - a3
      fac5 = 2._rk/3._rk*a2

      uu(i) = tke(i)*( fac1 + fac2*( fac3*num(i)*SSU(i)                &
                          - fac5*num(i)*SSV(i) - 4._rk/3._rk*a5*B(i) ) )

      vv(i) = tke(i)*( fac1 + fac2*( fac3*num(i)*SSV(i)                &
                          - fac5*num(i)*SSU(i) - 4._rk/3._rk*a5*B(i) ) )

      ww(i) = tke(i)*( fac1 + fac2*( fac4*(P(i)+Px(i)) + 8._rk/3._rk*a5*B(i) ) )

   enddo

   return
   end subroutine variances


! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
