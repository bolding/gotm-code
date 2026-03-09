#include"cppdefs.h"
   subroutine variances(nlev,SSU,SSV)
   !! The algebraic velocity variances
   !!
   !! Using Eq. (bijVertical) and the solution shown in Eq. (b13) and
   !! the variances of the turbulent velocity fluctations can be
   !! evaluated according to
   !! \begin{equation}
   !!
   !! \begin{array}{rcl}
   !! \dfrac{\langle u'^2 \rangle}{k}
   !! &=& \dfrac23 + \dfrac{1}{\mathcal{N}\eps} \left(
   !! \left(\dfrac{a_2}{3}+a_3\right) \nu_t \left( dU/dz \right)^2
   !! -\dfrac23 a_2 \nu_t \left( dV/dz \right)^2
   !! -\dfrac43 a_5 G \right)
   !! ,
   !! \\[7mm]
   !! \dfrac{\langle v'^2 \rangle}{k}
   !! &=& \dfrac23
   !! +\dfrac{1}{\mathcal{N}\eps} \left(
   !! \left(\dfrac{a_2}{3}+a_3\right) \nu_t \left(dV/dz\right)^2
   !! -\dfrac23 a_2 \nu_t \left(dU/dz\right)^2
   !! -\dfrac43 a_5 G \right)
   !! ,
   !! \\[7mm]
   !! \dfrac{\langle w'^2 \rangle}{k}
   !! &=& \dfrac23
   !! +\dfrac{1}{\mathcal{N}\eps} \left(
   !! \left(\dfrac{a_2}{3}-a_3\right) P
   !! +\dfrac83 a_5 G
   !! \right)
   !! ,
   !! \end{array}
   !! \end{equation}
   !! where the diffusivities are computed according to Eq. (nu)
   !! (also see Sec. sec:cmueC and Sec. sec:cmueD),
   !! and the buoyancy production, $G$, follows from Eq. (computeG).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

  use turbulence,  only:     uu,vv,ww
  use turbulence,  only:     tke,eps,P,B,Px,num
  use turbulence,  only:     cc1,ct1,a2,a3,a5

  IMPLICIT NONE

  ! Arguments
  integer,  intent(in) :: nlev
     !! number of vertical layers
  REALTYPE, intent(in) :: SSU(0:nlev),SSV(0:nlev)
     !! square of shear frequency (1/s^2) (from u- and v-component)

   integer                             :: i
   REALTYPE                            :: N,Nt
   REALTYPE                            :: fac1,fac2,fac3,fac4,fac5

!------------------------------------------------------------------------
   N    =   0.5*cc1
   Nt   =   ct1

   do i=0,nlev

      fac1 = 2./3.
      fac2 = 1.0/( N*eps(i) )
      fac3 = a2/3.0 + a3
      fac4 = a2/3.0 - a3
      fac5 = 2./3.*a2

      uu(i) = tke(i)*( fac1 + fac2*( fac3*num(i)*SSU(i)                &
                          - fac5*num(i)*SSV(i) - 4./3.*a5*B(i) ) )

      vv(i) = tke(i)*( fac1 + fac2*( fac3*num(i)*SSV(i)                &
                          - fac5*num(i)*SSU(i) - 4./3.*a5*B(i) ) )

      ww(i) = tke(i)*( fac1 + fac2*( fac4*(P(i)+Px(i)) + 8./3.*a5*B(i) ) )

   enddo

   return
   end subroutine variances


! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
