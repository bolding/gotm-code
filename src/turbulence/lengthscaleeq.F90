#include"cppdefs.h"
   subroutine lengthscaleeq(nlev,dt,depth,u_taus,u_taub,z0s,z0b,h,NN,SS)

   !! The dynamic q2l-equation
   !!
   !! Following suggestions of [Rotta (1951)](../page/bibliography.html#Rotta51a), [Mellor and Yamada (1982)](../page/bibliography.html#MellorYamada82)
   !! proposed an equation for the product \(q^2 l\) expressed by
   !! \begin{equation}
   !! \label{MY}
   !! \dot{\overline{q^2 l}}
   !! = {\cal D}_l + l ( E_1  P + E_3 G + E_x P_x + E_6 P_s - E_2  F \epsilon )
   !! \comma
   !! \end{equation}
   !! where \(\dot{\overline{q^2 l}}\) denotes the material derivative of \(q^2 l\).
   !! The production terms \(P\) and \(G\) follow from \(\eqref{PandG}\).
   !! \(P_s\) is Stokes shear production defined in \(\eqref{computePs}\)
   !! and \(P_x\) accounts for extra turbulence production.
   !! \(\epsilon\)
   !! can be computed either directly from the Mellor-Yamada relation \(\epsilon = q^3/(B_1 l)\),
   !! see [[q2over2eq]], or from the cascading relation \(\epsilon = (c_\mu^0)^3 k^{3/2}/l\), see [[tkeeq]],
   !! with the help of the relation between \(B_1\) and \(c_\mu^0\) given in [[q2over2eq]].
   !!
   !! The so-called wall function, \(F\), appearing in \(\eqref{MY}\) is defined by
   !! \begin{equation}
   !! \label{F}
   !! F = 1 + E_2 \left( \dfrac{l}{\kappa {\cal L}_z} \right)^2
   !! \comma
   !! \end{equation}
   !! \(\kappa\) being the von Kármán constant and \({\cal L}_z\) some
   !! measure for the distance from the wall. Different possiblities
   !! for  \({\cal L}_z\) are implemented in GOTM, which can be activated
   !! be setting the parameter `MY_length` in `gotm.yaml` to
   !! appropriate values. Close to the wall, however, one always has
   !! \({\cal L}_z= \overline{z}\), where \(\overline{z}\) is the distance from
   !! the wall.
   !!
   !! For horizontally homogeneous flows, the transport term \({\cal D}_l\)
   !! appearing in the \(q^2 l\)-equation is expressed by a simple gradient formulation,
   !! \begin{equation}
   !! \label{diffusionMYlength}
   !! {\cal D}_l = \frstder{z} \left( q l S_l \partder{q^2 l}{z} \right)
   !! \comma
   !! \end{equation}
   !! where \(S_l\) is a constant of the model. The values for the model
   !! constants recommended by [Mellor and Yamada (1982)](../page/bibliography.html#MellorYamada82) are displayed in
   !! the table below. They can be set in `gotm.yaml`. Note,
   !! that the parameter \(E_3\) in stably stratifed flows is in principle
   !! a function of the so-called steady state Richardson-number,
   !! as discussed by [Burchard (2001)](../page/bibliography.html#Burchard2001c), see discussion in the context
   !! of the steady-state Richardson number condition, see [[generate_model]].
   !!
   !! Constants appearing in the \(q^2 l\)-equation and in the relation
   !! \(\epsilon = q^3/(B_1 l)\) (see [[q2over2eq]]):
   !!
   !! |  | \(B_1\) | \(S_q\) | \(S_l\) | \(E_1\) | \(E_2\) | \(E_3\) |
   !! |---|---|---|---|---|---|---|
   !! | [Mellor and Yamada (1982)](../page/bibliography.html#MellorYamada82) | \(16.6\) | \(0.2\) | \(0.2\) | \(1.8\) | \(1.33\) | \(1.8\) |
   !!
   !! At the end of this routine the length-scale can be constrained according to a
   !! suggestion of [Galperin et al. (1988)](../page/bibliography.html#Galperinetal88). This feature is optional and can be activated
   !! by setting `length_lim = .true.` in `gotm.yaml`.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf (re-write after first version of H. Burchard and K. Bolding
   use gotm_kinds, only: rk

   use turbulence, only: P,B,Px,PSTK
   use turbulence, only: tke,tkeo,k_min,eps,eps_min,L
   use turbulence, only: kappa,e1,e2,e3,ex,e6,b1
   use turbulence, only: MY_length,cm0,cde,galp,length_lim
   use turbulence, only: q2l_bc, psi_ubc, psi_lbc, ubc_type, lbc_type
   use turbulence, only: sl_var
   use util,       only: Dirichlet,Neumann

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! number of vertical layers
   real(rk), intent(in) :: dt
      !! time step (s)
   real(rk), intent(in) :: depth
      !! local water depth (m)
   real(rk), intent(in) :: u_taus,u_taub
      !! surface and bottom friction velocity (m/s)
   real(rk), intent(in) :: z0s,z0b
      !! surface and bottom roughness length (m)
   real(rk), intent(in) :: h(0:nlev)
      !! layer thickness (m)
   real(rk), intent(in) :: NN(0:nlev),SS(0:nlev)
      !! square of shear and buoyancy frequency (1/s^2)
!
   real(rk)                  :: DiffQ2lup,DiffQ2ldw,pos_bc
   real(rk)                  :: prod,buoyan,diss
   real(rk)                  :: prod_pos,prod_neg,buoyan_pos,buoyan_neg
   real(rk)                  :: ki,epslim,NN_pos
   real(rk)                  :: ds,db,Lcrit
   real(rk)                  :: cnpar=1._rk
   real(rk)                  :: q2l(0:nlev),q3(0:nlev)
   real(rk)                  :: avh(0:nlev)
   real(rk)                  :: Lz(0:nlev)
   real(rk)                  :: Lsour(0:nlev),Qsour(0:nlev)

   real(rk)                  :: l_min

   integer                   :: i

! compute lower bound for length scale

  l_min = cde*k_min**1.5_rk/eps_min

!  some quantities in Mellor-Yamada notation
   do i=1,nlev-1
      q2l(i)=2._rk*tkeo(i)*L(i)
      q3 (i)=sqrt(8._rk*tkeo(i)*tkeo(i)*tkeo(i))
   end do

!  diagnostic length scale for wall function
   db=0._rk
   ds=0._rk
   do i=1,nlev-1
      db=db+h(i)
      ds=depth-db
      ! Parabola shape
      if (MY_length.eq.1) Lz(i)=kappa*(ds+z0s)*(db+z0b)/(ds+z0s+db+z0b)
      ! Triangle shape
      if (MY_length.eq.2) Lz(i)=kappa*min(ds+z0s,db+z0b)
      ! For infinite depth
      if (MY_length.eq.3) Lz(i)=kappa*(ds+z0s)
   end do

! prepare the production terms
   do i=1,nlev-1

!     compute diffusivity
      avh(i)      =  sl_var(i) * sqrt(2._rk*tkeo(i))*L(i)

!     compute production terms in q^2 l - equation
      prod        =  L(i) * ( e1*P(i) + ex*Px(i) + e6*PSTK(i) )
      buoyan      =  e3*L(i)*B(i)
      diss        =  q3(i)/b1*(1._rk+e2*(L(i)/Lz(i))*(L(i)/Lz(i)))

!     compute positive and negative parts of RHS
      if (prod+buoyan .gt. 0) then
         Qsour(i) =  prod + buoyan
         Lsour(i) = -diss/q2l(i)
      else
         Qsour(i) =  prod
         Lsour(i) = -(diss-buoyan)/q2l(i)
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
   DiffQ2lup  = q2l_bc(psi_ubc,ubc_type,pos_bc,ki,z0s,u_taus)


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
   DiffQ2ldw  = q2l_bc(psi_lbc,lbc_type,pos_bc,ki,z0b,u_taub)


!  do diffusion step
   call diff_face(nlev,dt,cnpar,h,psi_ubc,psi_lbc,                          &
                  DiffQ2lup,DiffQ2ldw,avh,Lsour,Qsour,q2l)


!  fill top and bottom value with something nice
!  (only for output)
   q2l(nlev)  = q2l_bc(Dirichlet,ubc_type,z0s,tke(nlev),z0s,u_taus)
   q2l(0   )  = q2l_bc(Dirichlet,lbc_type,z0b,tke(0   ),z0b,u_taub)



! compute L and epsilon
  do i=0,nlev
     L(i)=q2l(i)/(2._rk*tke(i))

!    apply the length-scale clipping of Galperin et al. (1988)
     if ((NN(i).gt.0).and.(length_lim)) then
        Lcrit=sqrt(2*galp*galp*tke(i)/NN(i))
        if (L(i).gt.Lcrit) L(i)=Lcrit
     end if

!    check for very small lengh scale
     if (L(i).lt.l_min) L(i)=l_min

!    compute dissipation rate
     eps(i) = cde*sqrt(tke(i)*tke(i)*tke(i))/L(i)

!    substitute minimum value
     if (eps(i).lt.eps_min) then
        eps(i) = eps_min
          L(i) = cde*sqrt(tke(i)*tke(i)*tke(i))/eps_min
     endif
  end do


  return
  end subroutine lengthscaleeq

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
