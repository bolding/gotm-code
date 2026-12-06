#include"cppdefs.h"
   subroutine cmue_c(nlev)
   !! The local, weak-equilibrium stability functions
   !!
   !! This subroutine updates the explicit solution of
   !! \(\eqref{bijVertical}\) and \(\eqref{giVertical}\) with shape indicated by \(\eqref{b13}\). In addition to the simplifications discussed
   !! in [[cmue_b]], \(P_b = \epsilon_b\) is assumed
   !! in \(\eqref{giVertical}\) to eliminate the dependency on \(\overline{T}\).
   !! As discussed in the GOTM manual (explicit models for vertical shear and stratification),
   !! this implies that the last of \(\eqref{giVertical}\)
   !! is replaced by \(\eqref{giVerticalEq}\). Thus, the \(\Gamma\)-term in \(\eqref{b13}\) drops
   !! out, and the solution is characterized by \(c_\mu\) and \(c'_\mu\) only.
   !!
   !! As a consequence, the numerators and the denominator appearing in \(\eqref{cm}\)
   !! are of somewhat different form compared to the result in [[cmue_a]].
   !! They can be written as
   !! \begin{equation}
   !! \label{vdngEq}
   !! \begin{array}{rcl}
   !! D         &=& d_0
   !! +  d_1 \overline{N}^2  + d_2 \overline{S}^2
   !! +  d_3 \overline{N}^2 \overline{S}^2
   !! + d_4 \overline{N}^4   + d_5 \overline{S}^4                  \comma \\[3mm]
   !! N_n        &=& n_0
   !! +  n_1 \overline{N}^2  + n_2 \overline{S}^2                  \comma \\[3mm]
   !! N_b       &=& n_{b0}
   !! +  n_{b1} \overline{N}^2 + n_{b2} \overline{S}^2
   !! \point
   !! \end{array}
   !! \end{equation}
   !!
   !! The coefficients of \(D\) are given by
   !! \begin{equation}
   !! \label{vdiEq}
   !! \begin{array}{rcl}
   !! d_0 &=& 36 {\cal N}^3 {\cal N}_b^2                                     \comma \\[3mm]
   !! d_1 &=& 84 a_5 a_{b3} {\cal N}^2 {\cal N}_b
   !! +  36 a_{b5} {\cal N}^3 {\cal N}_b                                \comma \\[3mm]
   !! d_2 &=&  9 (a_{b2}^2 - a_{b1}^2) {\cal N}^3
   !! + 12 ( 3 a_3^2 - a_2^2) {\cal N}   {\cal N}_b^2                  \comma \\[3mm]
   !! d_3 &=& 12 (a_2 a_{b1} - 3 a_3 a_{b2} ) a_5 a_{b3}  {\cal N}
   !! + 12 ( a_3^2 - a_2^2)  a_5 a_{b3} {\cal N}_b                            \\[3mm]
   !! &+& 12 ( 3 a_3^2 - a_2^2) a_{b5} {\cal N} {\cal N}_b               \comma \\[3mm]
   !! d_4 &=& 48 a_5^2 a_{b3}^2 {\cal N} + 36 a_5 a_{b3}  a_{b5} {\cal N}^2  \comma \\[3mm]
   !! d_5 &=&  3 ( 3 a_3^2 - a_2^2)(a_{b2}^2 - a_{b1}^2) {\cal N}
   !! \comma
   !! \end{array}
   !! \end{equation}
   !! and the coefficients of the numerators are
   !! \begin{equation}
   !! \label{vniEq}
   !! \begin{array}{rcl}
   !! n_0 &=& 36 a_1 {\cal N}^2 {\cal N}_b^2                                 \comma \\[3mm]
   !! n_1 &=&-12 a_5 a_{b3} (a_{b1}+a_{b2}) {\cal N}^2
   !! -  8 a_5 a_{b3} (-6 a_1+a_2+3 a_3) {\cal N} {\cal N}_b                  \\[3mm]
   !! &+& 36 a_1 a_{b5} {\cal N}^2 {\cal N}_b                            \comma \\[3mm]
   !! n_2 &=& 9 a_1 (a_{b2}^2 - a_{b1}^2){\cal N}^2
   !! \end{array}
   !! \end{equation}
   !! and
   !! \begin{equation}
   !! \label{vnbiEq}
   !! \begin{array}{rcl}
   !! n_{b0} &=& 12 a_{b3} {\cal N}^3 {\cal N}_b                             \comma \\[3mm]
   !! n_{b1} &=& 12 a_5 a_{b3}^2 {\cal N}^2                                  \comma \\[3mm]
   !! n_{b2} &=&  9 a_1 a_{b3} (a_{b1}-a_{b2}) {\cal N}^2
   !! +    a_{b3} (6 a_1 (a_2-3 a_3)
   !! -    4 (a_2^2-3 a_3^2) ) {\cal N} {\cal N}_b                  \comma
   !! \end{array}
   !! \end{equation}
   !!
   !! These polynomials correspond to a slightly generalized form of the solution
   !! suggested by [Canuto et al. (2001)](../page/bibliography.html#Canutoetal2001a) and [Cheng et al. (2002)](../page/bibliography.html#Chengetal2002). For cases with
   !! unstable stratification, the same clipping conditions on \(\alpha_N\) is applied
   !! as described in [[cmue_d]]. For the cases of extreme shear, the
   !! limiter based on the approximate condition for the maximum shear number
   !! (obtained when the terms with \(d_5\) and \(n_2\) are neglected) is active.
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
   real(rk), parameter       :: asLimitFact=1.0d0
   real(rk), parameter       :: anLimitFact=0.5d0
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


     cm3_inv = 1._rk/cm0**3._rk


 !   mininum value of "an" to insure that "as" > 0 in equilibrium
     anMinNum  = -(d1 + nt0) + sqrt((d1+nt0)**2._rk - 4._rk*d0*(d4+nt1))
     anMinDen  = 2._rk*(d4+nt1)
     anMin     = anMinNum / anMinDen


     do i=1,nlev-1

!       clip an at minimum value
        an(i) = max(an(i),anLimitFact*anMin)

!       compute maximum as for shear instability
        asMaxNum  = d0*n0 + (d0*n1+d1*n0)*an(i) + (d1*n1+d4*n0)*an(i)*an(i) + d4*n1*an(i)*an(i)*an(i)
        asMaxDen  = d2*n0 + (d2*n1+d3*n0)*an(i) + d3*n1*an(i)*an(i)
        asMax     = asMaxNum / asMaxDen

!       clip as at miximum value
        as(i) = min(as(i),asLimitFact*asMax)

        dCm  = d0  +  d1*an(i) +  d2*as(i) + d3*an(i)*as(i) + d4*an(i)*an(i) + d5*as(i)*as(i)
        nCm  = n0  +  n1*an(i) +  n2*as(i)
        nCmp = nt0 + nt1*an(i) + nt2*as(i)

        cmue1(i) =  cm3_inv*nCm /dCm
        cmue2(i) =  cm3_inv*nCmp/dCm

     end do


     return
   end subroutine cmue_c



! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
