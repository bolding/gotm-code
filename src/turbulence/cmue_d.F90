#include"cppdefs.h"
   subroutine cmue_d(nlev)
   !! The quasi-equilibrium stability functions
   !!
   !! This subroutine updates the explicit solution of
   !! \(\eqref{bijVertical}\) and \(\eqref{giVertical}\) under the same assumptions as those discussed in [[cmue_c]]. Now, however, an additional
   !! equilibrium assumption is invoked. With the help of \(\eqref{PeVertical}\),
   !! one can write the equilibrium condition for the TKE as
   !! \begin{equation}
   !! \label{quasiEquilibrium}
   !! \dfrac{P+G}{\epsilon} =
   !! \hat{c}_\mu(\alpha_M,\alpha_N) \alpha_M
   !! - \hat{c}'_\mu(\alpha_M,\alpha_N) \alpha_N = 1
   !! \comma
   !! \end{equation}
   !! where \(\eqref{alphaIdentities}\) has been used. This is an implicit relation
   !! to determine \(\alpha_M\) as a function of \(\alpha_N\).
   !! With the definitions given in [[cmue_c]], it turns out that
   !! \(\alpha_M(\alpha_N)\) is a quadratic polynomial that is easily solved.
   !! The resulting value for \(\alpha_M\) is substituted into the stability
   !! functions described in [[cmue_c]]. For negative \(\alpha_N\)
   !! (convection) the shear number \(\alpha_M\) computed in this way may
   !! become negative. The value of \(\alpha_N\) is limited such that this
   !! does not happen, see [Umlauf and Burchard (2005)](../page/bibliography.html#UmlaufBurchard2005a).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   use turbulence, only: an,as,at
   use turbulence, only: cmue1,cmue2
   use turbulence, only: cm0
   use turbulence, only: cc1
   use turbulence, only: ct1,ctt
   use turbulence, only: a1,a2,a3,a4,a5
   use turbulence, only: at1,at2,at3,at4,at5

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! number of vertical layers
   real(rk), parameter       :: anLimitFact = 0.5D0
   real(rk), parameter       :: small       = 1.0D-10
     integer                 ::   i
     real(rk)                ::   N,Nt
     real(rk)                ::   d0,d1,d2,d3,d4,d5
     real(rk)                ::   n0,n1,n2,nt0,nt1,nt2
     real(rk)                ::   dCm,nCm,nCmp,cm3_inv
     real(rk)                ::   tmp0,tmp1,tmp2
     real(rk)                ::   asMax,asMaxNum,asMaxDen
     real(rk)                ::   anMin,anMinNum,anMinDen

     N    =   0.5_rk*cc1
     Nt   =   ct1

     d0   =   36._rk* N**3._rk * Nt**2._rk
     d1   =   84._rk*a5*at3 * N**2._rk * Nt  + 36._rk*at5 * N**3._rk * Nt
     d2   =   9._rk*(at2**2._rk-at1**2._rk) * N**3._rk - 12._rk*(a2**2._rk-3._rk*a3**2._rk) * N * Nt**2._rk
     d3   =   12._rk*a5*at3*(a2*at1-3._rk*a3*at2) * N + 12._rk*a5*at3*(a3**2._rk-a2**2._rk) * Nt       &
            + 12._rk*at5*(3._rk*a3**2._rk-a2**2._rk) * N * Nt
     d4   =   48._rk*a5**2._rk*at3**2._rk * N + 36._rk*a5*at3*at5 * N**2._rk
     d5   =   3._rk*(a2**2._rk-3._rk*a3**2._rk)*(at1**2._rk-at2**2._rk) * N


     n0   =   36._rk*a1 * N**2._rk * Nt**2._rk
     n1   = - 12._rk*a5*at3*(at1+at2) * N**2._rk + 8._rk*a5*at3*(6._rk*a1-a2-3._rk*a3) * N * Nt        &
            + 36._rk*a1*at5 * N**2._rk * Nt
     n2   =   9._rk*a1*(at2**2._rk-at1**2._rk) * N**2._rk

     nt0  =   12._rk*at3 * N**3._rk * Nt
     nt1  =   12._rk*a5*at3**2._rk  * N**2._rk
     nt2  =   9._rk*a1*at3*(at1-at2) * N**2._rk + (  6._rk*a1*(a2-3._rk*a3)                         &
            - 4._rk*(a2**2._rk-3._rk*a3**2._rk) )*at3 * N * Nt

     cm3_inv = 1._rk/cm0**3


 !   mininum value of "an" to insure that "as" > 0 in equilibrium
     anMinNum  = -(d1 + nt0) + sqrt((d1+nt0)**2._rk - 4._rk*d0*(d4+nt1))
     anMinDen  = 2._rk*(d4+nt1)
     anMin     = anMinNum / anMinDen

     if (abs(n2-d5).lt.small) then
!       (special treatment to  avoid a singularity)

        do i=1,nlev-1

!          clip an at minimum value
           an(i) = max(an(i),anLimitFact*anMin)

!          compute the equilibrium value of as
           tmp0  = -d0 - (d1 + nt0)*an(i) - (d4 + nt1)*an(i)*an(i)
           tmp1  = -d2 + n0 +  (n1-d3-nt2)*an(i)

           as(i) =  - tmp0/tmp1

!          compute stability function
           dCm  = d0  +  d1*an(i) +  d2*as(i) + d3*an(i)*as(i) + d4*an(i)*an(i) + d5*as(i)*as(i)
           nCm  = n0  +  n1*an(i) +  n2*as(i)
           nCmp = nt0 + nt1*an(i) + nt2*as(i)

           cmue1(i) =  cm3_inv*nCm /dCm
           cmue2(i) =  cm3_inv*nCmp/dCm

        end do

     else

        do i=1,nlev-1

           an(i) = max(an(i),anLimitFact*anMin)

!          compute the equilibrium value of as
           tmp0  = -d0 - (d1 + nt0)*an(i) - (d4 + nt1)*an(i)*an(i)
           tmp1  = -d2 + n0 + (n1-d3-nt2)*an(i)
           tmp2  =  n2-d5

           as(i) =  (-tmp1 + sqrt(tmp1*tmp1-4._rk*tmp0*tmp2) ) / (2._rk*tmp2)

!          compute stability function
           dCm  = d0  +  d1*an(i) +  d2*as(i) + d3*an(i)*as(i) + d4*an(i)*an(i) + d5*as(i)*as(i)
           nCm  = n0  +  n1*an(i) +  n2*as(i)
           nCmp = nt0 + nt1*an(i) + nt2*as(i)

           cmue1(i) =  cm3_inv*nCm /dCm
           cmue2(i) =  cm3_inv*nCmp/dCm

        end do

     endif

     return
   end subroutine cmue_d



! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
