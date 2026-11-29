#include"cppdefs.h"
   REALTYPE function compute_cpsi3(c1,c2,Ri)
   !! Calculate c3 from steady-state Richardson number
   !!
   !! Numerically computes \(c_{\psi 3}\) for two-equation models from  given
   !! steady-state Richardson-number \(Ri_{st}\) and parameters
   !! \(c_{\psi 1}\) and \(c_{\psi 2}\) according to the steady-state Richardson number condition, see [[generate_model]].
   !! A Newton-iteration is used to solve the resulting
   !! implicit non-linear equation.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Lars Umlauf
   use turbulence, only:           an,as,cmue1,cmue2
   use turbulence, only:           cm0,cm0_fix,Prandtl0_fix
   use turbulence, only:           turb_method,stab_method
   use turbulence, only:           Constant
   use turbulence, only:           Munk_Anderson
   use turbulence, only:           Schumann_Gerz
   use turbulence, only:           ICON
   IMPLICIT NONE

   REALTYPE, intent(in) :: c1,c2,Ri
      !! model parameters \(c_{\psi 1}\), \(c_{\psi 2}\) and steady-state Richardson number \(Ri_{st}\)
     integer                       :: i
     integer,parameter             :: imax=100
     REALTYPE                      :: fc,fp,step,ann
     REALTYPE,parameter            :: e=1.e-8
   ann=5.
   do i=0,imax
      an(1)=ann
      as(1)=an(1)/Ri
      if (turb_method.eq.2) then
         select case(stab_method)
            case(Constant)
               cmue1=cm0_fix
               cmue2=cm0_fix/Prandtl0_fix
            case(Munk_Anderson)
               call cmue_ma(2)
            case(Schumann_Gerz)
               call cmue_sg(2)
            case(ICON)
               call cmue_icon(2)
         end select
      else
         call cmue_d(2)
      end if
      fc=cmue1(1)*an(1)/Ri-cmue2(1)*an(1)-cm0**(-3)
      an(1)=ann+e
      as(1)=an(1)/Ri
      if (turb_method.eq.2) then
         select case(stab_method)
            case(Constant)
               cmue1=cm0_fix
               cmue2=cm0_fix/Prandtl0_fix
            case(Munk_Anderson)
               call cmue_ma(2)
            case(Schumann_Gerz)
               call cmue_sg(2)
            case(ICON)
               call cmue_icon(2)               
         end select
      else
         call cmue_d(2)
      end if
      fp=cmue1(1)*an(1)/Ri-cmue2(1)*an(1)-cm0**(-3)
      step=-fc/((fp-fc)/e)
      ann=ann+0.5*step
      if (abs(step).gt.100.) then
         STDERR 'Method for calculating c3 does not converge.'
         STDERR 'Probably, the prescribed steady-state Richardson number'
         STDERR 'is outside the range of the chosen stability function.'
         STDERR 'Please change gotm.yaml accordingly.'
         STDERR 'If the problem persists, then use another'
         STDERR 'stability function or Algebraic Stress Model.'
         STDERR 'Program aborts now in turbulence.F90.'
         stop
      endif
      if (abs(step).lt.1.e-10) goto 111
   end do
111   an(1)=ann
   as(1)=an(1)/Ri
   if (turb_method.eq.2) then
      select case(stab_method)
         case(Constant)
            cmue1=cm0_fix
            cmue2=cm0_fix/Prandtl0_fix
         case(Munk_Anderson)
            call cmue_ma(2)
         case(Schumann_Gerz)
            call cmue_sg(2)
         case(ICON)
            call cmue_icon(2)
      end select
   else
      call cmue_d(2)
   end if

   compute_cpsi3 = c2+(c1-c2)/Ri*cmue1(1)/cmue2(1)

   return
   end function compute_cpsi3


! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
