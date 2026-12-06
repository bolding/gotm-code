#include"cppdefs.h"
   subroutine dissipationeq(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)

   !! The dynamic epsilon-equation
   !!
   !! The \(k\)-\(\epsilon\) model in its form suggested by [Rodi (1987)](../page/bibliography.html#Rodi87) has been
   !! implemented in GOTM.
   !! In this model, the rate of dissipation is balanced according to
   !! \begin{equation}
   !! \label{dissipation}
   !! \dot{\epsilon}
   !! =
   !! {\cal D}_\epsilon
   !! + \frac{\epsilon}{k} ( c_{\epsilon 1} P + c_{\epsilon 3} G
   !! + c_{\epsilon x} P_x
   !! + c_{\epsilon 4} P_s
   !! - c_{\epsilon 2} \epsilon )
   !! \comma
   !! \end{equation}
   !! where \(\dot{\epsilon}\) denotes the material derivative of \(\epsilon\).
   !! The production terms \(P\) and \(G\) follow from \(\eqref{PandG}\).
   !! \(P_s\) is Stokes shear production defined in \(\eqref{computePs}\)
   !! and \(P_x\) accounts for extra turbulence production.
   !! \({\cal D}_\epsilon\) represents the sum of the viscous and turbulent
   !! transport terms.
   !!
   !! For horizontally homogeneous flows, the transport term \({\cal D}_\epsilon\)
   !! appearing in \(\eqref{dissipation}\) is presently expressed by a simple
   !! gradient formulation,
   !! \begin{equation}
   !! \label{diffusionEps}
   !! {\cal D}_\epsilon = \frstder{z}
   !! \left( \dfrac{\nu_t}{\sigma_\epsilon} \partder{\epsilon}{z} \right)
   !! \comma
   !! \end{equation}
   !! where \(\sigma_\epsilon\) is the constant Schmidt-number for \(\epsilon\).
   !!
   !! It should be pointed out that not all authors retain the buoyancy term
   !! in the \(\epsilon\)-equation, see e.g. [Gibson and Launder (1976)](../page/bibliography.html#GibsonLaunder76).  Similar to the
   !! model of [Mellor and Yamada (1982)](../page/bibliography.html#MellorYamada82), [Craft et al. (1996)](../page/bibliography.html#Craftetal96a) set
   !! \(c_{\epsilon 1}=c_{\epsilon 3}\).
   !! However, in both cases, the \(k\)-\(\epsilon\) model cannot
   !! predict a proper state of full equilibrium in stratified flows at a
   !! predefined value of the Richardson number (see
   !! [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003) and discussion around \(\eqref{Ri_st}\)).
   !! Model constants appearing in the \(\epsilon\)-equation and in the cascading
   !! relation for \(\epsilon\) (see [[tkeeq]]) are summarised in the following table:
   !!
   !! |  | \(c_\mu^0\) | \(\sigma_k\) | \(\sigma_\epsilon\) | \(c_{\epsilon 1}\) | \(c_{\epsilon 2}\) |
   !! |---|---|---|---|---|---|
   !! | [Rodi (1987)](../page/bibliography.html#Rodi87) | \(0.5577\) | \(1.0\) | \(1.3\) | \(1.44\) | \(1.92\) |
   !!
   !! At the end of this routine the length-scale can be constrained according to a
   !! suggestion of [Galperin et al. (1988)](../page/bibliography.html#Galperinetal88). This feature is optional and can be activated
   !! by setting `length_lim = .true.` in `gotm.yaml`.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf (re-write after first version of H. Burchard and K. Bolding
   use gotm_kinds, only: rk

   use turbulence, only: P,B,Px,PSTK,num
   use turbulence, only: tke,tkeo,k_min,eps,eps_min,L
   use turbulence, only: ce1,ce2,ce3plus,ce3minus,cex,ce4
   use turbulence, only: cm0,cde,galp,length_lim
   use turbulence, only: epsilon_bc, psi_ubc, psi_lbc, ubc_type, lbc_type
   use turbulence, only: sig_e,sig_e0,sig_peps
   use util,       only: Dirichlet,Neumann

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! number of vertical layers
   real(rk), intent(in) :: dt
      !! time step (s)
   real(rk), intent(in) :: u_taus,u_taub
      !! surface and bottom friction velocity (m/s)
   real(rk), intent(in) :: z0s,z0b
      !! surface and bottom roughness length (m)
   real(rk), intent(in) :: h(0:nlev)
      !! layer thickness (m)
   real(rk), intent(in) :: NN(0:nlev),SS(0:nlev)
      !! square of shear and buoyancy frequency (1/s^2)
!
   real(rk)                  :: DiffEpsup,DiffEpsdw,pos_bc
   real(rk)                  :: prod,buoyan,diss
   real(rk)                  :: prod_pos,prod_neg,buoyan_pos,buoyan_neg
   real(rk)                  :: ki,epslim,peps,EpsOverTke,NN_pos
   real(rk)                  :: cnpar=1._rk
   real(rk)                  :: avh(0:nlev),sig_eff(0:nlev)
   real(rk)                  :: Lsour(0:nlev),Qsour(0:nlev)
   real(rk)                  :: ce3

   integer                   :: i
!  Determination of the turbulent Schmidt number for the Craig & Banner (1994)
!  parameterisation for breaking surface waves suggested by Burchard (2001):

   if (sig_peps) then          ! With wave breaking
      sig_eff(nlev)=sig_e0
      do i=1,nlev-1
         peps=(P(i)+Px(i)+B(i))/eps(i)
         if (peps .gt. 1._rk) peps=1._rk
         sig_eff(i)=peps*sig_e+(1._rk-peps)*sig_e0
      end do
      sig_eff(0)=sig_e
   else                        ! No wave breaking
      do i=1,nlev-1
         sig_eff(i)=sig_e
      enddo
   end if

!  compute RHS
   do i=1,nlev-1

!     compute epsilon diffusivity
      avh(i) = num(i)/sig_eff(i)

!     compute production terms in eps-equation
      if (B(i).gt.0) then
         ce3=ce3plus
      else
         ce3=ce3minus
      end if

      EpsOverTke  = eps(i)/tkeo(i)
      prod        = EpsOverTke * ( ce1*P(i) + cex*Px(i) + ce4*PSTK(i) )
      buoyan      = ce3*EpsOverTke*B(i)
      diss        = ce2*EpsOverTke*eps(i)

      if (prod+buoyan.gt.0) then
         Qsour(i)  = prod+buoyan
         Lsour(i) = -diss/eps(i)
      else
         Qsour(i)  = prod
         Lsour(i) = -(diss-buoyan)/eps(i)
      end if

   end do


!  TKE and position for upper BC
   if (psi_ubc.eq.Neumann) then
!     tke at center "nlev"
      ki = tke(nlev-1)

!     flux at center "nlev"
      pos_bc = 0.5_rk*h(nlev)
   else
!     tke at face "nlev-1"
      ki = tke(nlev-1)

!     value at face "nlev-1"
      pos_bc = h(nlev)
   end if

!  obtain BC for upper boundary of type "ubc_type"
   DiffEpsup  = epsilon_bc(psi_ubc,ubc_type,pos_bc,ki,z0s,u_taus)


!  TKE and position for lower BC
   if (psi_lbc.eq.Neumann) then
!     tke at center "1"
      ki = tke(1)

!     flux at center "1"
      pos_bc = 0.5_rk*h(1)
   else
!     tke at face "1"
      ki = tke(1)

!     value at face "1"
      pos_bc = h(1)
   end if

!  obtain BC for lower boundary of type "lbc_type"
   DiffEpsdw  = epsilon_bc(psi_lbc,lbc_type,pos_bc,ki,z0b,u_taub)


!  do diffusion step
   call diff_face(nlev,dt,cnpar,h,psi_ubc,psi_lbc,                          &
                  DiffEpsup,DiffEpsdw,avh,Lsour,Qsour,eps)


!  fill top and bottom value with something nice
!  (only for output)
   eps(nlev)  = epsilon_bc(Dirichlet,ubc_type,z0s,tke(nlev),z0s,u_taus)
   eps(0   )  = epsilon_bc(Dirichlet,lbc_type,z0b,tke(0   ),z0b,u_taub)

!  clip at eps_min
   do i=0,nlev
      eps(i) = max(eps(i),eps_min)
   enddo

!  limit dissipation rate under stable stratification,
!  see Galperin et al. (1988)
   if (length_lim) then
      do i=0,nlev

 !       look for N^2 > 0
         NN_pos = 0.5_rk*( NN(i) + abs( NN(i) ) )

!        compute limit
         epslim = cde/sqrt(2._rk)/galp*tke(i)*sqrt(NN_pos)

!        clip at limit
         eps(i) = max(eps(i),epslim)

      end do
   endif

      do i=0,nlev
!        compute dissipative scale
         L(i) = cde*sqrt(tke(i)*tke(i)*tke(i))/eps(i)
      enddo

   return
   end subroutine dissipationeq

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
