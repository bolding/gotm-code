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
   !! Pr_t = \max  \left(1,  \min \left( 10, 6.6\,Ri \right)  \right)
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

   integer                   :: i
   real(rk)                  :: Ri, Pr
   real(rk),parameter        :: RiFac =  6.6_rk
   real(rk),parameter        :: PrMin =  1.0_rk, PrMax = 10.0_rk
   real(rk),parameter        :: Small =  1.e-8_rk

   ! Only levels 0..nlev: compute_cpsi3 and compute_rist call this with nlev=2 on the
   ! model's arrays (as the other stability functions do)
   do i=1,nlev-1
      Ri = an(i) / (as(i) + Small)
      Pr = max(PrMin,min(PrMax,RiFac*Ri))
      cmue1(i) = cm0_fix
      cmue2(i) = cm0_fix/Pr
   end do

   ! Prandtl number 1 at the boundaries
   cmue1(0)    = cm0_fix
   cmue1(nlev) = cm0_fix
   cmue2(0)    = cm0_fix
   cmue2(nlev) = cm0_fix


   return
   end subroutine cmue_icon

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
