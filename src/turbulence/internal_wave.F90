#include"cppdefs.h"
   subroutine internal_wave(nlev,NN,SS)
   !! Update internal wave mixing
   !!
   !! Imposes eddy viscosity and diffusivity characteristic
   !! of internal wave activity and shear instability when there is extinction
   !! of turbulence as suggested by [Kantha and Clayson (1994)](../page/bibliography.html#KanthaClayson94).
   !! In this case, the new values of \(\nu_t\) and \(\nu'_t=\nu^B_t\),
   !! defined in \(\eqref{fluxes}\),
   !! are used instead of those computed with the model.
   !!
   !! When k is small (extinction of turbulence, diagnosed by
   !! \(k<\)`klimiw`),
   !! \(\nu_t\) and \(\nu'_t\) are set to empirical values typical
   !! in the presence of internal wave activity (IW) and shear
   !! instability (SI). This model is described by
   !! \begin{equation}
   !! \nu_t = \nu_t^{IW}  + \nu_t^{SI}      \comma
   !! \nu'_t= \nu'^{IW}_t + \nu'^{SI}_t     \comma
   !! \end{equation}
   !! where
   !! \begin{equation}
   !! \nu_t^{IW}  =         10^{-4}          \comma
   !! \nu'^{IW}_t = 5 \cdot 10^{-5}          \point
   !! \end{equation}
   !! The "SI" parts are functions of the Richardson number according to
   !! \begin{eqnarray}
   !! \nu_t^{SI} = \nu'^{SI}_t = 0              \comma
   !! & R_i>0.7 \comma \\[4mm]
   !! \nu_t^{SI} = \nu'^{SI}_t = 5 \cdot 10^{-3} \left( 1-\left(\frac {R_i}
   !! {0.7}\right)^2\right)^3                    \comma
   !! & 0<R_i<0.7 \comma \\[4mm]
   !! \nu_t^{SI} = \nu'^{SI}_t = 5 \cdot 10^{-3} \comma
   !! & R_i < 0
   !! \point
   !! \end{eqnarray}
   !! The unit of all diffusivities is m\(^2\)s\(^{-1}\).
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Hans Burchard, Manuel Ruiz Villarreal
   use gotm_kinds, only: rk

   use turbulence,    only:            iw_model,alpha,klimiw,rich_cr
   use turbulence,    only:            numiw,nuhiw,numshear
   use turbulence,    only:            tke,num,nuh

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: NN(0:nlev)
      !! Buoyancy frequency squared (1/s^2)
   real(rk), intent(in) :: SS(0:nlev)
      !! Shear frequency squared (1/s^2)
   real(rk)              :: rich(0:nlev)
   real(rk)              :: rich2,pot,x
   integer               :: i

   if (iw_model.eq.2) then
      rich2 = rich_cr*rich_cr
      do i=1,nlev-1
         if (tke(i).le.klimiw) then
            rich(i)=NN(i)/(SS(i)+1.e-10_rk)
            if (rich(i).lt.rich_cr) then
               if (rich(i).gt.0) then
                  pot=1-rich(i)*rich(i)/rich2
                  x=numshear*pot*pot*pot
                  num(i)=numiw+x
                  nuh(i)=nuhiw+x
               else
                  num(i)=numiw+numshear
                  nuh(i)=nuhiw+numshear
               end if
            else
               num(i)=numiw
               nuh(i)=nuhiw
            end if
         end if
      end do
   end if

   return
   end subroutine internal_wave


! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
