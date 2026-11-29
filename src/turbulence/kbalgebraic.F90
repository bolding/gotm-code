#include"cppdefs.h"
   subroutine kbalgebraic(nlev)
   !! The algebraic kb-equation
   !!
   !! The algebraic equation for $k_b$ simply assumes equilibrium in Eq. (kbeq),
   !! \begin{equation}
   !!
   !! P_b = \epsilon_b
   !! .
   !! \end{equation}
   !! This equation can be re-written as
   !! \begin{equation}
   !!
   !! k_b = \dfrac{k_b \epsilon}{k \epsilon_b} \dfrac{k}{\epsilon} P_b
   !! = r \dfrac{k}{\epsilon} P_b = c_b \dfrac{k}{\epsilon} P_b
   !! ,
   !! \end{equation}
   !! where we used the definition of the time scale ratio $r$ in
   !! Eq. (DefR), and assumed that $r=c_b$ is a constant.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   use turbulence,  only:     tke,eps,kb,Pb
   use turbulence,  only:     ctt,kb_min

  IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! number of vertical layers

   integer                             :: i

!------------------------------------------------------------------------
   do i=0,nlev
      kb(i) = ctt*tke(i)/eps(i)*Pb(i)

      !  clip at kb_min
      kb(i) = max(kb(i),kb_min)
   enddo

   return
   end subroutine kbalgebraic


! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
