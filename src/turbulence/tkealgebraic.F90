#include"cppdefs.h"
   subroutine tkealgebraic(nlev,u_taus,u_taub,NN,SS)
   !! The algebraic k-equation
   !!
   !! This subroutine computes the turbulent kinetic energy based
   !! on \(\eqref{tkeA}\), but using the local equilibrium assumption
   !! \begin{equation}
   !! \label{localEQa}
   !! P+G-\epsilon=0
   !! \point
   !! \end{equation}
   !! This statement can be re-expressed in the form
   !! \begin{equation}
   !! \label{localEQb}
   !! k= (c_\mu^0)^{-3} \, l^2 ( c_\mu M^2 - c'_\mu N^2 )
   !! \comma
   !! \end{equation}
   !! were we used the expressions for \(P\) and \(G\) (see [[tkeeq]]) together with
   !! \(\eqref{fluxes}\) and \(\eqref{nu}\).
   !! The rate of dissipaton, \(\epsilon\),
   !! has been expressed in terms of \(l\) via the cascading relation \(\epsilon = (c_\mu^0)^3 k^{3/2}/l\), see [[tkeeq]].
   !! This equation has been implemented to update \(k\) in a diagnostic
   !! way. It is possible to compute the value of \(k\) as the weighted average
   !! of \(\eqref{localEQb}\) and the value of \(k\) at the old timestep. The weighting factor
   !! is defined by the `parameter c_filt`. It is recommended to take this factor
   !! small (e.g. `c_filt = 0.2`) in order to reduce the strong oscillations
   !! associated with this scheme, and to couple it with an algebraically prescribed
   !! length scale with the length scale limitation active (`length_lim=.true.` in
   !! `gotm.yaml`, see [Galperin et al. (1988)](../page/bibliography.html#Galperinetal88)).
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding
   use gotm_kinds, only: rk

   use turbulence,   only: tke,tkeo,L,k_min
   use turbulence,   only: cmue2,cde,cmue1,cm0

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! number of vertical layers
   real(rk), intent(in) :: u_taus,u_taub
      !! surface and bottom friction velocity (m/s)
   real(rk), intent(in) :: NN(0:nlev),SS(0:nlev)
      !! square of shear and buoyancy frequency (1/s^2)
   real(rk) , parameter                :: c_filt=1.0_rk
!
   integer                   :: i
!  save value at old time step

   tkeo = tke

!  compute new tke as the weighted average of old and new value
   do i=1,nlev-1
      tke(i)= c_filt*( L(i)*L(i)/cde*(cmue1(i)*SS(i)-cmue2(i)*NN(i)) )   &
             + (1._rk - c_filt)*tkeo(i)
   end do

!  formally compute BC
   tke(0   ) = u_taub*u_taub/sqrt(cm0*cde)
   tke(nlev) = u_taus*u_taus/sqrt(cm0*cde)


!  clip at k_min
   do i=0,nlev
      tke(i) = max(tke(i),k_min)
   enddo

   return
   end subroutine tkealgebraic

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
