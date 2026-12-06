#include"cppdefs.h"
   subroutine epsbalgebraic(nlev)
   !! The algebraic epsilonb-equation
   !!
   !! The algebraic equation for \(\epsilon_b\), the molecular rate of
   !! destruction of buoyancy variance, see \(\eqref{kbeq}\), simply assumes a
   !! constant time scale ratio \(r=c_b\), where \(r\) is the ratio of the dissipation time scales
   !! of \(k_b\) and \(k\). From
   !! this assumption, it follows immediately that
   !! \begin{equation}
   !! \label{epsbAgebraic}
   !! \epsilon_b = \dfrac{1}{c_b} \dfrac{\epsilon}{k} k_b
   !! \point
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
  use gotm_kinds, only: rk

  use turbulence,  only:     tke,eps,kb,epsb
  use turbulence,  only:     ctt,epsb_min

  IMPLICIT NONE

  ! Arguments
  integer,  intent(in) :: nlev
     !! number of vertical layers
  real(rk)                             :: one_over_ctt
  integer                              :: i

  one_over_ctt=1.0D0/ctt

  do i=0,nlev
     epsb(i) = one_over_ctt*eps(i)/tke(i)*kb(i)

!     clip at epsb_min
     epsb(i) = max(epsb(i),epsb_min)
  enddo

  return
  end subroutine epsbalgebraic

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
