#include"cppdefs.h"
   subroutine cmue_ma(nlev)
   !! The Munk and Anderson (1948) stability function
   !!
   !! This subroutine computes the stability functions
   !! according to [Munk and Anderson (1948)](../page/bibliography.html#MunkAnderson48). These are expressed
   !! by the empirical relations
   !! \begin{equation}
   !! \begin{array}{ll}
   !! c_{\mu} = c_\mu^0                          \comma             \\[3mm]
   !! c_{\mu}'= \dfrac{c_{\mu}}{Pr_t^0} \,
   !! \dfrac{(1+10 Ri)^{1/2}}{(1+3.33 Ri)^{3/2}} \comma &  Ri \geq 0 \\[0pt]
   !! c_{\mu}'= c_{\mu}                          \comma &  Ri  <   0
   !! \comma
   !! \end{array}
   !! \end{equation}
   !! where where \(Ri\) is the gradient Richardson-number and \(Pr_t^0\)
   !! is the turbulent Prandtl-number for \(Ri \rightarrow 0\). \(Pr_t^0\)
   !! and the fixed value \(c_\mu^0\) have to be set in `gotm.yaml`.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding
   use gotm_kinds, only: rk

   use turbulence, only: cm0_fix,Prandtl0_fix
   use turbulence, only: cmue1,cmue2,as,an

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
!
   integer                   :: i
   real(rk)                  :: Ri,Prandtl

   do i=1,nlev-1
      Ri=an(i)/(as(i)+1e-8_rk)   ! Gradient Richardson number
      if (Ri.ge.1e-10_rk) then
         Prandtl=Prandtl0_fix*(1._rk+3.33_rk*Ri)**1.5_rk/sqrt(1._rk+10.0_rk*Ri)
      else
         Prandtl=Prandtl0_fix
      end if
      cmue1(i)=cm0_fix
      cmue2(i)=cm0_fix/Prandtl
   end do

   return
   end subroutine cmue_ma

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
