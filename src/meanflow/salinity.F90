#include"cppdefs.h"
   subroutine salinity(nlev,dt,cnpar,wflux,sflux,nus,gams)
   !! The salinity equation
   !!
   !! This subroutine computes the balance of salinity in the form
   !! \begin{equation}
   !! \label{SEq}
   !! \dot{S}
   !! = {\cal D}_S
   !! - \frac{1}{\tau^S_R}(S-S_{obs})
   !! \comma
   !! \end{equation}
   !! where \(\dot{S}\) denotes the material derivative of the salinity \(S\), and
   !! \({\cal D}_S\) is the sum of the turbulent and viscous transport
   !! terms modelled according to
   !! \begin{equation}
   !! \label{DS}
   !! {\cal D}_S
   !! = \frstder{z}
   !! \left(
   !! \left( \nu^S_t + \nu^S \right) \partder{S}{z} - \tilde{\Gamma}_S
   !! \right)
   !! \point
   !! \end{equation}
   !! In this equation, \(\nu^S_t\) and \(\nu^S\) are the turbulent and
   !! molecular diffusivities of salinity, respectively,
   !! and \(\tilde{\Gamma}_S\)
   !! denotes the non-local flux of salinity, see the description of the
   !! turbulence model. In the current version of GOTM,
   !! we set \(\nu^S_t = \nu^\Theta_t\) for simplicity.
   !!
   !! Horizontal advection is optionally
   !! included  (see `gotm.yaml`) by means of prescribed
   !! horizontal gradients \(\partial_xS\) and \(\partial_yS\) and
   !! calculated horizontal mean velocities \(U\) and \(V\).
   !! Relaxation with the time scale \(\tau^S_R\)
   !! towards a precribed (changing in time)
   !! profile \(S_{obs}\) is possible.
   !! Inner sources or sinks are not considered.
   !! The surface freshwater flux is given by means of the precipitation
   !! - evaporation data read in as \(P-E\) (set in `gotm.yaml`):
   !! \begin{equation}
   !! \label{S_sbc}
   !! {\cal D}_S =  S (P-E),
   !! \qquad \mbox{at } z=\zeta,
   !! \end{equation}
   !! with \(P-E\) given as a velocity (note that \({\cal D}_S\) is the flux in the
   !! direction of \(z\), and thus positive for a *loss* of salinity) .
   !! Diffusion is numerically treated implicitly,
   !! see the semi-implicit discretisation of the diffusion equation
   !! described in the GOTM manual.
   !! The tri-diagonal matrix is solved then by a simplified Gauss elimination.
   !! Vertical advection is included, and it must be non-conservative,
   !! which is ensured by setting the local variable `adv_mode=0`,
   !! see [[adv_center]].
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding
   use gotm_kinds, only: rk

   use meanflow,     only: avmols
   use meanflow,     only: h,u,v,w,S,avh
   use meanflow,     only: Sobs
   use observations, only: dsdx_input,dsdy_input,s_adv
   use observations, only: w_adv_discr,w_adv_input
   use observations, only: sprof_input,SRelaxTau
   use util,         only: Dirichlet,Neumann
   use util,         only: oneSided,zeroDivergence

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! number of vertical layers
   real(rk), intent(in) :: dt
      !! time step (s)
   real(rk), intent(in) :: cnpar
      !! numerical "implicitness" parameter
   real(rk), intent(in) :: wflux
      !! precip-evap - or - melt rate under glacial ice (m/s)
   real(rk), intent(in) :: sflux
      !! upward surface salinity flux under glacial ice (psu m/s)
   real(rk), intent(in) :: nus(0:nlev)
      !! diffusivity of salinity (m^2/s)
   real(rk), intent(in) :: gams(0:nlev)
      !! non-local salinity flux (psu m/s)
!
   integer                   :: adv_mode=0
   integer                   :: posconc=1
   integer                   :: i
   integer                   :: DiffBcup,DiffBcdw
   integer                   :: AdvBcup,AdvBcdw
   real(rk)                  :: DiffSup,DiffSdw
   real(rk)                  :: AdvSup,AdvSdw
   real(rk)                  :: Lsour(0:nlev)
   real(rk)                  :: Qsour(0:nlev)
!  set boundary conditions

   DiffBcup       = Neumann
   DiffBcdw       = Neumann
   DiffSup        = -sflux
   DiffSdw        = 0._rk

   AdvBcup       = oneSided
   AdvBcdw       = oneSided
   AdvSup        = 0._rk
   AdvSdw        = 0._rk

!  compute total diffusivity
   do i=0,nlev
      avh(i)=nus(i)+avmolS
   end do

!  add contributions to source term
   Lsour=0._rk
   Qsour=0._rk

   do i=1,nlev
!     from non-local turbulence
      Qsour(i) = Qsour(i) - ( gams(i) - gams(i-1) )/h(i)
   end do

!  ... and from lateral advection
   if (s_adv) then
      do i=1,nlev
         Qsour(i) = Qsour(i) - u(i)*dsdx_input%data(i) - v(i)*dsdy_input%data(i)
      end do
   end if


!  do advection step
   if (w_adv_input%method .ne. 0) then
      call adv_center(nlev,dt,h,h,w,AdvBcup,AdvBcdw,                    &
                          AdvSup,AdvSdw,w_adv_discr,adv_mode,S)
   end if

!  do diffusion step
   call diff_center(nlev,dt,cnpar,posconc,h,DiffBcup,DiffBcdw,          &
                    DiffSup,DiffSdw,avh,LSour,Qsour,SRelaxTau,Sobs,S)
   end subroutine salinity

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
