#include"cppdefs.h"
   real(rk) function  compute_rist(c1,c2,c3)
   !! Calculate steady-state Richardson number from c3
   !!
   !! Numerically computes the steady-state Richardson-number \(Ri_{st}\)
   !! for two-equations models from the given
   !! \(c_{\psi 3}\) and the parameters
   !! \(c_{\psi 1}\) and \(c_{\psi 2}\) according to \(\eqref{Ri_st}\).
   !! A (very tricky) double Newton-iteration is used to solve the resulting
   !! implicit non-linear equation.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Lars Umlauf
   use gotm_kinds, only: rk
   use turbulence, only:           as,an,cmue1,cmue2
   use turbulence, only:           cm0
   use turbulence, only:           turb_method,stab_method
   use turbulence, only:           cm0_fix,Prandtl0_fix
   use turbulence, only:           Constant
   use turbulence, only:           Munk_Anderson
   use turbulence, only:           Schumann_Gerz
   use turbulence, only:           ICON
   IMPLICIT NONE

   real(rk), intent(in) :: c1,c2,c3
      !! model parameters \(c_{\psi 1}\), \(c_{\psi 2}\), \(c_{\psi 3}\)
     integer                      :: i,j
     integer,parameter            :: imax=100
     real(rk)                     :: cc3,fc,fp,step,ann
     real(rk)                     :: ffc,ffp,Ri,Rii
     real(rk)                     :: NN(0:2),SS(0:2)
     logical                      :: converged
     real(rk),parameter           :: e=1.e-9_rk,ee=1.e-4_rk
   NN=0._rk
   SS=0._rk
   Ri=0.18_rk  ! Initial guess for Rist
   converged = .true.

   do j=0,imax
      Rii=Ri
      ann=0.1_rk
      do i=0,imax
         an(1)=ann
         as(1)=an(1)/Rii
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
         fc=cmue1(1)*an(1)/Rii-cmue2(1)*an(1)-cm0**(-3)
         an(1)=ann+e
         as(1)=an(1)/Rii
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
         fp=cmue1(1)*an(1)/Rii-cmue2(1)*an(1)-cm0**(-3)
         step=-fc/((fp-fc)/e)
         ann=ann+0.5_rk*step

         if (abs(step).gt.100._rk) then
            STDERR '                                                 '
            STDERR 'Method for calculating the steady-state Richardson'
            STDERR 'number Rist does not converge.'
            STDERR 'Probably, the prescribed value for c3'
            STDERR 'is outside the range of the chosen stability function.'
            STDERR 'Please change gotm.yaml accordingly.'
            STDERR 'You have chosen the stability function no.',stab_method
            STDERR 'If the problem persists, then use another'
            STDERR 'stability function.'
            STDERR 'I will continue anyway. Good luck!'
            STDERR '                                                 '
            converged=.false.
            goto 333
         endif

         if (abs(step).lt.1.e-10_rk) goto 111
      end do
111   an(1)=ann
      as(1)=an(1)/Rii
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
      cc3=c2+(c1-c2)/Rii*cmue1(1)/cmue2(1)
      ffc=cc3-c3

      Rii=Ri+ee
      ann=0.1_rk
      do i=0,imax
         an(1)=ann
         as(1)=an(1)/Rii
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
         fc=cmue1(1)*an(1)/Rii-cmue2(1)*an(1)-cm0**(-3)
         an(1)=ann+e
         as(1)=an(1)/Rii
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
         fp=cmue1(1)*an(1)/Rii-cmue2(1)*an(1)-cm0**(-3)
         step=-fc/((fp-fc)/e)
         ann=ann+0.5_rk*step
         if (abs(step).gt.100._rk) then
            STDERR 'Method for calculating the steady-state Richardson'
            STDERR 'number Rist does not converge.'
            STDERR 'Probably, the prescribed value for c3'
            STDERR 'is outside the range of the chosen stability function.'
            STDERR 'Please change gotm.yaml accordingly.'
            STDERR 'You have chosen the stability function no.',stab_method
            STDERR 'If the problem persists, then use another'
            STDERR 'stability function.'
            STDERR 'I will continue anyway. Good luck!'
            STDERR '                                                 '
            converged=.false.
            goto 333
         endif
         if (abs(step).lt.1.e-10_rk) goto 222
      end do
222   an(1)=ann
      as(1)=an(1)/Rii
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
      cc3=c2+(c1-c2)/Rii*cmue1(1)/cmue2(1)
      ffp=cc3-c3

      step=-ffc/((ffp-ffc)/ee)
      Ri=Ri+0.25_rk*step
      if (abs(step).gt.100._rk) then
         STDERR '                                                 '
         STDERR 'Method for calculating the steady-state Richardson'
         STDERR 'number Rist does not converge.'
         STDERR 'Probably, the prescribed value for c3'
         STDERR 'is outside the range of the chosen stability function.'
         STDERR 'Please change gotm.yaml accordingly.'
         STDERR 'You have chosen the stability function no.',stab_method
         STDERR 'If the problem persists, then use another'
         STDERR 'stability function.'
         STDERR 'I will continue anyway. Good luck!'
         STDERR '                                                 '
         converged=.false.
         goto 333
    endif
      if (abs(step).lt.1.e-10_rk) goto 333
   end do

333   compute_rist=Ri

   if (.not.converged) compute_rist=-999._rk

   return
   end function compute_rist
! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
