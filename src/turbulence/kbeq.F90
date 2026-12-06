#include"cppdefs.h"
   subroutine kbeq(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)

   !! The dynamic kb-equation
   !!
   !! The transport equation for (half the) buoyancy variance,
   !! \(k_b=\mean{b'^2}/2\),
   !! follows from the equation for the buoyancy fluctations (see [Sander (1998)](../page/bibliography.html#Sander98a)).
   !! In the case of a Boussinesq-fluid, this equation can
   !! be written as
   !! \begin{equation}
   !! \label{kbeq}
   !! \dot{k_b}
   !! =
   !! {\cal D}_b +  P_b - \epsilon_b
   !! \comma
   !! \end{equation}
   !! where \(\dot{k_b}\) denotes the material derivative of \(k_b\). \(P_b\) is
   !! the production of \(k_b\) be mean density gradients,  and
   !! \(\epsilon_b\) the rate of molecular destruction. \({\cal D}_b\) represents
   !! the sum of the viscous and turbulent transport terms. It is presently
   !! evaluated with a simple down gradient model in GOTM.
   !!
   !! The production of buoyancy variance by the vertical density gradient
   !! is
   !! \begin{equation}
   !! \label{Pbvertical}
   !! P_b = - \mean{w'b'} \partder{B}{z} = -\mean{w'b'} N^2
   !! \point
   !! \end{equation}
   !! Its computation is discussed in [[production]].
   !!
   !! The rate of molecular destruction, \(\epsilon_b\),  can be computed
   !! from either a transport equation or a algebraic expression, see [[do_epsb]].
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   use turbulence,   only: Pb,epsb,nuh
   use turbulence,   only: kb,kb_min
   use turbulence,   only: k_ubc, k_lbc, ubc_type, lbc_type
   use util,         only: Dirichlet,Neumann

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
   real(rk)                  :: DiffKbup,DiffKbdw,pos_bc
   real(rk)                  :: prod,diss
   real(rk)                  :: prod_pos,prod_neg
   real(rk)                  :: cnpar=1._rk
   real(rk)                  :: avh(0:nlev)
   real(rk)                  :: Lsour(0:nlev),Qsour(0:nlev)

   integer                   :: i
!  compute diffusivity

   avh = nuh

   do i=1,nlev-1

!     compute production terms in k-equation
      prod     = Pb(i)
      diss     = epsb(i)

!     compute positive and negative parts of RHS
      prod_pos    =  0.5_rk*( prod   + abs(prod  ) )
      prod_neg    = prod    - prod_pos

!     compose source terms
      Qsour(i) =   prod_pos
      Lsour(i) =  (prod_neg - diss)/kb(i)

   end do



!  position for upper BC
   if (k_ubc.eq.Neumann) then
!     flux at center "nlev"
      pos_bc = 0.5_rk*h(nlev)
   else
!     value at face "nlev-1"
      pos_bc = h(nlev)
   end if

!  obtain BC for upper boundary of type "ubc_type"
   DiffKbup  = 0._rk


!  position for lower BC
   if (k_lbc.eq.Neumann) then
!     flux at center "1"
      pos_bc = 0.5_rk*h(1)
   else
!     value at face "1"
      pos_bc = h(1)
   end if

!  obtain BC for lower boundary of type "lbc_type"
   DiffKbdw  = 0._rk


!  do diffusion step
   call diff_face(nlev,dt,cnpar,h,k_ubc,k_lbc,                          &
                  DiffKbup,DiffKbdw,avh,Lsour,Qsour,kb)


!  fill top and bottom value with something nice
!  (only for output)
   kb(nlev)  = 0._rk
   kb(0   )  = 0._rk

!  clip at k_min
   do i=0,nlev
      kb(i) = max(kb(i),kb_min)
   enddo

   return
   end subroutine kbeq

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
