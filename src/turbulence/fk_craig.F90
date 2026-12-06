#include"cppdefs.h"
   real(rk)  function fk_craig(u_tau,eta)
   !! TKE flux from wave-breaking
   !!
   !! This functions returns the flux of \(k\) caused by breaking surface waves
   !! according to
   !! \begin{equation}
   !! \label{craig}
   !! F_k = \eta u_*^3
   !! \point
   !! \end{equation}
   !! This form has also been used by [Craig and Banner (1994)](../page/bibliography.html#CraigBanner94), who suggested
   !! \(\eta \approx 100\).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   IMPLICIT NONE

   real(rk), intent(in) :: u_tau
      !! friction velocity (m/s)
   real(rk), intent(in) :: eta
      !! empirical wave-breaking parameter \(\eta\) (-)
   fk_craig = eta*u_tau**3._rk

   end function fk_craig

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
