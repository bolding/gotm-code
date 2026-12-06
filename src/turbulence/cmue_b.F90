#include"cppdefs.h"
   subroutine cmue_b(nlev)
   !! The non-local, approximate weak-equilibrium stability function
   !!
   !! This subroutine is used to update the quantities
   !! \(c_\mu\), \(c'_\mu\) and \(\Gamma\), defined in \(\eqref{b13}\), from which all turbulent
   !! fluxes can be computed. This done exactly as described in [[cmue_a]], with
   !! the exception that equilibrium \(P+G=\epsilon\) and \(P_b = \epsilon_b\) is assumed
   !! in computing the non-linear terms \({\cal N}\) and \({\cal N}_b\), leading to the particularly
   !! simple expressions
   !! \begin{equation}
   !! \label{NandNbEq}
   !! {\cal N} = \dfrac{c_1}{2} \comma
   !! {\cal N}_b =  c_{b1}
   !! \point
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   use turbulence, only: an,as,at
   use turbulence, only: cmue1,cmue2,gam
   use turbulence, only: cm0
   use turbulence, only: cc1
   use turbulence, only: ct1,ctt
   use turbulence, only: a1,a2,a3,a4,a5
   use turbulence, only: at1,at2,at3,at4,at5

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! number of vertical layers

     integer                 ::   i
     real(rk)                ::   N,Nt
     real(rk)                ::   d0,d1,d2,d3,d4,d5
     real(rk)                ::   n0,n1,n2,n3,nt0,nt1,nt2
     real(rk)                ::   gam0,gam1,gam2
     real(rk)                ::   dCm,nCm,nCmp,nGam,cm3_inv

     N     =   0.5_rk*cc1
     Nt    =   ct1

     d0    =   36._rk* N**3._rk * Nt**2._rk
     d1    =   84._rk*a5*at3 * N**2._rk * Nt
     d2    =   9._rk*(at2**2._rk-at1**2._rk) * N**3._rk - 12._rk*(a2**2._rk-3._rk*a3**2._rk) * N * Nt**2._rk
     d3    =   12._rk*a5*at3*(a2*at1-3._rk*a3*at2) * N + 12._rk*a5*at3*(a3**2._rk-a2**2._rk) * Nt
     d4    =   48._rk*a5**2._rk*at3**2._rk * N
     d5    =   3._rk*(a2**2._rk-3._rk*a3**2._rk)*(at1**2._rk-at2**2._rk) * N


     n0    =   36._rk*a1 * N**2._rk * Nt**2._rk
     n1    = - 12._rk*a5*at3*(at1+at2) * N**2._rk + 8._rk*a5*at3*(6._rk*a1-a2-3._rk*a3) * N * Nt
     n2    =   9._rk*a1*(at2**2._rk-at1**2._rk) * N**2._rk
     n3    =   12._rk*a5*at4*(3._rk*(at1+at2) * N**2._rk + 2._rk*(a2+3._rk*a3) * N * Nt)

     nt0   =   12._rk*at3 * N**3._rk * Nt
     nt1   =   12._rk*a5*at3**2._rk  * N**2._rk
     nt2   =   9._rk*a1*at3*(at1-at2) * N**2._rk + (  6._rk*a1*(a2-3._rk*a3)                         &
             - 4._rk*(a2**2._rk-3._rk*a3**2._rk) )*at3 * N * Nt

     gam0  =   36._rk*at4 * N**3._rk * Nt
     gam1  =   36._rk*a5*at3*at4 * N**2._rk
     gam2  =  -12._rk*at4*(a2**2._rk-3._rk*a3**2._rk) * N * Nt

     cm3_inv = 1._rk/cm0**3._rk

     do i=1,nlev-1

        dCm  =  d0  +  d1*an(i) +  d2*as(i) + d3*an(i)*as(i) + d4*an(i)*an(i) + d5*as(i)*as(i)
        nCm  =  n0  +  n1*an(i) +  n2*as(i) + n3*at(i)
        nCmp =  nt0 + nt1*an(i) + nt2*as(i)

        nGam = ( gam0 + gam1*an(i) + gam2*as(i) )*at(i)

        cmue1(i) =  cm3_inv*nCm /dCm
        cmue2(i) =  cm3_inv*nCmp/dCm
        gam(i)   =          nGam/dCm

     end do


     return
     end subroutine cmue_b

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
