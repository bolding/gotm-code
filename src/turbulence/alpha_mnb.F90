#include"cppdefs.h"
   subroutine alpha_mnb(nlev,NN,SS, SSCSTK, SSSTK)
   !! Update dimensionless alpha's
   !!
   !! This subroutine updates the dimensionless numbers \(\alpha_M\), \(\alpha_N\),
   !! and \(\alpha_b\) according to \(\eqref{alphaMN}\). Note that according to \(\eqref{Nbar}\) and \(\eqref{NbarVertical}\)
   !! the following identities are valid
   !! \begin{equation}
   !! \label{alphaIdentities}
   !! \alpha_M = \overline{S}^2 \comma
   !! \alpha_N = \overline{N}^2 \comma
   !! \alpha_b = \overline{T}   \point
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
  use gotm_kinds, only: rk

  use turbulence,  only:     tke,eps,kb
  use turbulence,  only:     as,an,at
  use turbulence,  only:     av, aw

  IMPLICIT NONE

  ! Arguments
  integer,  intent(in) :: nlev
     !! Number of vertical layers
  real(rk), intent(in) :: NN(0:nlev)
     !! Buoyancy frequency squared (1/s^2)
  real(rk), intent(in) :: SS(0:nlev)
     !! Shear frequency squared (1/s^2)
   real(rk), intent(in), optional :: SSCSTK(0:nlev)
      !! Stokes-Eulerian cross-shear (1/s^2)
   real(rk), intent(in), optional :: SSSTK (0:nlev)
      !! Stokes shear squared (1/s^2)
  integer              :: i
  real(rk)             :: tau2(0:nlev)

   do i=0,nlev
      tau2(i) = tke(i)*tke(i) / ( eps(i)*eps(i) )
      as(i)   = tau2(i) * SS(i)
      an(i)   = tau2(i) * NN(i)
      at(i)   = tke(i)/eps(i) * kb(i)/eps(i)

!     clip negative values
      as(i) = max(as(i),1.e-10_rk*1._rk)
      at(i) = max(at(i),1.e-10_rk*1._rk)
   end do

   if (present(SSCSTK) .and. present(SSSTK)) then
      do i=0,nlev
         av(i)  = tau2(i) * SSCSTK(i)
         aw(i)  = tau2(i) * SSSTK(i)

!        clip negative values
         aw(i) = max(aw(i),1.e-10_rk*1._rk)
      end do
   end if

  return
end subroutine alpha_mnb


! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
