#include"cppdefs.h"
   subroutine cmue_icon(nlev)
   !! The stability function as implemented in ICON
   !!
   !! This subroutine computes stability functions according to
   !! \begin{equation}
   !! c_{\mu}=c_{\mu}^0,\qquad c'_{\mu}=\frac{c_{\mu}^0}{Pr_t}
   !! \end{equation}
   !! as a function of the turbulent Prandtl number \(Pr_t\), where \(c_{\mu}^0\) is
   !! a constant to be specified in `gotm.yaml`. The turbulent Prandtl number
   !! is specified as
   !! \begin{equation}
   !! Pr_t = \min  \left(1,  \max \left( 10, 6.6*Ri \right)  \right)
   !! \comma
   !! \end{equation}
   !! where \(Ri\) is the gradient Richardson number. This model is part of the
   !! implementation of the model by [Gaspar et al. (1990)](../page/bibliography.html#Gaspardetal1990) in ICON as described in
   !! Brüggemann et al. (2024). The model coefficients by [Gaspar et al. (1990)](../page/bibliography.html#Gaspardetal1990)
   !! translate to \(c_\mu^0=0.514\).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   use turbulence, only: cm0_fix
   use turbulence, only: cmue1,cmue2,as,an

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers

   real(rk)                  :: Ri(0:nlev), Pr(0:nlev)
   real(rk),parameter        :: RiFac =  6.6_rk
   real(rk),parameter        :: PrMin =  1.0_rk, PrMax = 10.0_rk
   real(rk),parameter        :: Small =  1.e-8_rk

   Ri = an / (as + Small)
   Pr = min(PrMax,RiFac*Ri)
   Pr = max(PrMin,Pr)

   Pr(0)    = 1._rk
   Pr(nlev) = 1._rk

   cmue1 = cm0_fix
   cmue2 = cm0_fix/Pr


   return
   end subroutine cmue_icon

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
