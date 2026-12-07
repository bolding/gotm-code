#include "cppdefs.h"
   subroutine fairall(sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
   !! Heat and momentum fluxes according to Fairall et al.
   !!
   !! The surface momentum flux vector, \((\tau_x^s,\tau_y^s)\),
   !! in [\(\mathrm{N\,m^{-2}}\)],
   !! the latent heat flux, \(Q_e\),
   !! and the sensible heat flux, \(Q_h\), both in [\(\mathrm{W\,m^{-2}}\)]
   !! are calculated here according to the [Fairall et al. (1996)](../page/bibliography.html#Fairalletal96a) bulk
   !! formulae, which are build on the Liu-Katsaros-Businger
   !! ([Liu et al. (1979)](../page/bibliography.html#Liuetal79)) method.
   !! Cool skin and warm layer effects are considered according to the
   !! suggestions of [Fairall et al. (1996)](../page/bibliography.html#Fairalletal96b).
   !!
   !! The air temperature `airt` and the sea surface temperature
   !! `sst` may be given in Kelvin or Celsius:
   !! if they are \(>\) 100 - Kelvin is assumed.
   !!
   !! This piece of code has been adapted from the COARE code originally
   !! written by David Rutgers and Frank Bradley - see
   !! http://www.coaps.fsu.edu/COARE/flux_algor/flux.html.
   !!
   !! ### Authors
   !! - Original author(s): Adolf Stips
   use gotm_kinds, only: rk

   use airsea_variables, only: kelvin,const06,rgas,rho_0,g,rho_0,kappa
   use airsea_variables, only: qs,qa,rhoa
   use airsea_variables, only: cpa,cpw
   use airsea_variables, only: rain_impact,calc_evaporation

   IMPLICIT NONE

   ! Arguments
   real(rk), intent(in) :: sst
      !! Sea surface temperature (°C)
   real(rk), intent(in) :: airt
      !! Air temperature (°C)
   real(rk), intent(in) :: u10
      !! x-component of wind speed at 10 m height (m/s)
   real(rk), intent(in) :: v10
      !! y-component of wind speed at 10 m height (m/s)
   real(rk), intent(in) :: precip
      !! Precipitation rate (m/s)
   real(rk), intent(inout) :: evap
      !! Evaporation rate (m/s)
   real(rk), intent(out) :: taux
      !! x-component of surface wind stress (N/m^2)
   real(rk), intent(out) :: tauy
      !! y-component of surface wind stress (N/m^2)
   real(rk), intent(out) :: qe
      !! Latent heat flux (W/m^2)
   real(rk), intent(out) :: qh
      !! Sensible heat flux (W/m^2)
   real(rk),parameter        :: fdg = 1.0_rk          ! non-dimensional !! Fairall LKB roughness Reynolds number to Von Karman
   real(rk),parameter        :: beta = 1.2_rk         ! non-dimensional !! Beta parameter evaluated from Fairall low windspeed turbulence data.
   real(rk),parameter        :: Zabl = 600.0_rk       ! in [m] !! Zabl      Height (m) of atmospheric boundary layer.
   real(rk), parameter       :: r3 = 1.0_rk/3.0_rk
   real(rk),parameter, dimension(8,2) :: Liu_a = reshape ( &
                 (/ 0.177_rk,  1.376_rk,    1.026_rk,      1.625_rk,   &
                    4.661_rk, 34.904_rk, 1667.190_rk, 588000.0_rk,     &
                    0.292_rk,  1.808_rk,    1.393_rk,      1.956_rk,   &
                    4.994_rk, 30.709_rk, 1448.680_rk, 298000.0_rk /),  &
                 (/ 8, 2 /) )
   real(rk),parameter, dimension(8,2) :: Liu_b = reshape ( &
                 (/  0.0_rk,    0.929_rk, -0.599_rk, -1.018_rk,        &
                    -1.475_rk, -2.067_rk, -2.907_rk, -3.935_rk,        &
                     0.0_rk,    0.826_rk, -0.528_rk, -0.870_rk,        &
                    -1.297_rk, -1.845_rk, -2.682_rk, -3.616_rk /),     &
                 (/ 8, 2 /) )
   real(rk),parameter, dimension(9) :: Liu_Rr =            &
                 (/    0.0_rk,  0.11_rk,   0.825_rk,   3.0_rk,         &
                      10.0_rk, 30.0_rk,  100.0_rk,   300.0_rk,         &
                    1000.0_rk /)
   real(rk), parameter       ::  zt= 2.0_rk !! Height (m) of surface air temperature measurement.
   real(rk), parameter       ::  zq= 2.0_rk !! Height (m) of surface air humidity measurement
   real(rk), parameter       ::  zw= 10.0_rk !! Height (m) of surface winds measurement
   integer,  parameter       :: itermax = 20
#ifdef GUSTINESS
   real(rk), parameter       :: wgust=0.2_rk
#else
   real(rk), parameter       :: wgust=0.0_rk
#endif
   real(rk),external         :: psi
   real(rk)                  :: tmp,cff,wgus
   real(rk)                  :: L
   real(rk)                  :: Cd
   real(rk)                  :: ta,ta_k,tw,tw_k
   integer                   :: ier,iter,k
   real(rk)                  :: vis_air
   real(rk)                  :: tpsi,qpsi,wpsi,ZWoL,oL,ZToL,ZQoL,ZoW,ZoT, ZoQ
   real(rk)                  :: Wstar,Tstar, Qstar, delQ, delT, rr,rt,rq
   real(rk)                  :: TVstar,Bf, upvel,delw,Wspeed, w
   real(rk)                  :: ri,cd_rain
   real(rk)                  :: x1,x2,x3
   real(rk)                  :: x
   real(rk)                  :: rainfall
   real(rk), parameter       :: eps=1.0e-12_rk

   evap = 0._rk
   w = sqrt(u10*u10+v10*v10)

   if (sst .lt. 100._rk) then
      tw  = sst
      tw_k= sst+kelvin
   else
      tw  = sst-kelvin
      tw_k= sst
   end if

   if (airt .lt. 100._rk) then
      ta_k  = airt + kelvin
      ta = airt
   else
      ta  = airt - kelvin
      ta_k = airt
   end if

!
!  Initialize.
!
   qe   = 0._rk
   qh   = 0._rk
   taux = 0._rk
   tauy = 0._rk
   delw=sqrt(w*w+wgust*wgust)
   if (delw .ne. 0.0_rk) then
!     Compute Monin-Obukhov similarity parameters for wind (Wstar),
!     heat (Tstar), and moisture (Qstar), Liu et al. (1979).

!     Kinematic viscosity of dry air (m2/s), Andreas (1989).
      vis_air=1.326e-5_rk*(1.0_rk+ta*(6.542e-3_rk+ta*(8.301e-6_rk-4.84e-9_rk*ta)))

!     Compute latent heat of vaporization (J/kg) at sea surface
      L = (2.501_rk-0.00237_rk*tw)*1.e6_rk
!
!     Assume that wind is measured relative to sea surface and include
!     gustiness.
!     Initialize.
      ier = 0
      delq=qa-qs
      delt=ta-tw

!     Initial guesses for Monin-Obukhov similarity scales.
      ZWoL=0.0_rk
      ZoW=0.0005_rk
      Wstar=0.04_rk*delw
      Tstar=0.04_rk*delt
      Qstar=0.04_rk*delq
      TVstar=Tstar*(1.0_rk+0.61_rk*qa)+0.61_rk*ta_k*Qstar

!     Compute Richardson number.
      ri=g*zw*(delt+0.61_rk*ta_k*delq)/(ta_k*delw*delw)

!     Fairall computes turbulent fluxes only if Ri< 0.25
      if ( ri .le. 0.25_rk) then
!        Iterate until convergence or when IER is negative.  It usually
!        converges within four iterations.
         do iter=1,itermax
            if ( ier .ge. 0 ) then
!              Compute Monin-Obukhov stability parameter, Z/L.
               oL=g*kappa*TVstar/(ta_k*(1.0_rk+0.61_rk*qa)*Wstar*Wstar)
               ZWoL=zw*oL
               ZToL=zt*oL
               ZQoL=zq*oL

!              Evaluate stability functions at Z/L.
               wpsi=psi(1,ZWoL)
               tpsi=psi(2,ZToL)
               qpsi=psi(2,ZQoL)

!              Compute wind scaling parameters, Wstar.
               ZoW=0.011_rk*Wstar*Wstar/g+0.11_rk*vis_air/Wstar
               Wstar=delw*kappa/(log(zw/ZoW)-wpsi)

!              Computes roughness Reynolds number for wind (Rr), heat (Rt),
!              and moisture (Rq). Use Liu et al. (1976) look-up table to
!              compute "Rt" and "Rq" as function of "Rr".
               rr=ZoW*Wstar/vis_air
               if ((rr .ge. 0.0_rk).and.(rr .lt. 1000.0_rk)) then
                  do k=1,8
                     if ((liu_rr(k).le.rr).and.(rr .lt. liu_rr(k+1))) then
                        rt=liu_a(k,1)*rr**liu_b(k,1)
                        rq=liu_a(k,2)*rr**liu_b(k,2)
                     end if
                  end do

!                Compute heat and moisture scaling parameters,
!                Tstar and Qstar.
                  cff=vis_air/Wstar
                  ZoT=rt*cff
                  ZoQ=rq*cff
                  cff=kappa*fdg
                  Tstar=(delt)*cff/(log(zt/ZoT)-tpsi)
                  Qstar=(delq)*cff/(log(zq/ZoQ)-qpsi)

!                 Compute gustiness in wind speed.
                  TVstar=Tstar*(1.0_rk+0.61_rk*qa)+0.61_rk*ta_k*Qstar
                  bf=-g/ta_k*Wstar*TVstar
                  if (bf .gt. 0) then
                     wgus=beta*(bf*Zabl)**r3
                  else
                     wgus=0._rk
                  end if
                  delw=sqrt(w*w+wgus*wgus)
               else
                  ier = -2
               end if
            end if
         end do

!        Compute transfer coefficients for momentun (Cd), heat (Ch),
!        and moisture (Ce).
         if (ier .ge. 0) then
            Wspeed=sqrt(w*w+wgus*wgus)
            Cd=Wstar*Wstar/(Wspeed*Wspeed)

!           Compute turbulent sensible heat flux (W/m2), qh.
!           out of ocean is negative
            qh=cpa*rhoa*Wstar*Tstar

!           compute sensible heatflux due to rain fall
            if (rain_impact) then
!              units of qs and qa - should be kg/kg
               rainfall=precip * 1000._rk ! (convert from m/s to kg/m2/s)
               x1 = 2.11e-5_rk*(ta_k/kelvin)**1.94_rk
               x2 = 0.02411_rk*(1.0_rk+ta*(3.309e-3_rk-1.44e-6_rk*ta))/(rhoa*cpa)
               x3 = qa * L /(rgas * ta_K * ta_K)
               cd_rain = 1.0_rk/(1.0_rk+const06*(x3*L*x1)/(cpa*x2))
               cd_rain = cd_rain*cpw*((tw-ta) + (qs-qa)*L/cpa)
               qh = qh - rainfall * cd_rain
            end if

!           Compute turbulent latent heat flux (W/m2), qe.
            qe=L*rhoa*Wstar*Qstar

!           Compute Webb correction (Webb effect) to latent heat flux
            upvel=-1.61_rk*Wstar*Qstar-(1.0_rk+1.61_rk*qa)*Wstar*Tstar/ta_k
            qe=qe-rhoa*L*upvel*qa

!           calculation of evaporation/condensation in m/s
            if (rain_impact .and. calc_evaporation) then
               evap = rhoa/rho_0*Wstar*Qstar
            else
               evap = 0._rk
            end if

!           Compute wind stress components (N/m2), Tau.
            cff=rhoa*Cd*Wspeed
            taux=(cff*u10)
            tauy=(cff*v10)

!           Compute momentum flux (N/m2) due to rainfall (kg/m2/s).
!           according to Caldwell and Elliott (1971, JPO)
            if ( rain_impact ) then
               tmp  = 0.85d0 * rainfall
               taux  = taux + tmp * u10
               tauy  = tauy + tmp * v10
            end if

         end if ! ier >0
      end if ! Ri < 0.25
   end if  !delw != 0.0

   return
   end subroutine fairall

!-----------------------------------------------------------------------

   function psi(iflag, ZoL)
   !! Stability function of [Liu et al. (1979)](../page/bibliography.html#Liuetal79)
   !!
   !! For wind speed (`iflag = 1`) or for air temperature and moisture (`iflag = 2`), as a function
   !! of the stability parameter \(z/L\).
!                                                                      !
!  This function evaluates the stability function, PSI, for wind       !
!  speed (iflag=1) or for air temperature and moisture (iflag=2)       !
!  profiles as function of the stability parameter, ZoL (z/L).         !
!                                                                      !
!  Reference:                                                          !
!                                                                      !
!    Liu, W.T., K.B. Katsaros, and J.A. Businger, 1979:  Bulk          !
!        parameterization of the air-sea exchange of heat and          !
!        water vapor including the molecular constraints at            !
!        the interface, J. Atmos. Sci, 36, 1722-1735.                  !
!                                                                      !
!
      use gotm_kinds, only: rk
      real(rk)  :: psi
!
!  Imported variable declarations.
!
   ! Arguments
   integer,  intent(in) :: iflag
      !! Stability function for wind speed (1) or for air temperature and moisture (2)

   real(rk), intent(in) :: ZoL
      !! Stability parameter z/L
!
!  Local variable declarations.
!
   real(rk), parameter :: r3 = 1.0_rk/3.0_rk
   real(rk), parameter :: sqr3 = 1.7320508_rk
   real(rk), parameter :: pi=3.141592653589_rk
   real(rk)            :: Fw, chic, chik, psic, psik

!  Initialize for the zero "ZoL" case.
!
   psi=0.0_rk
!
!  Unstable conditions.
!
   if (ZoL .lt. 0.0_rk) then
      chik=(1.0_rk-16.0_rk*ZoL)**0.25_rk
      if (iflag .eq. 1) then
         psik=2.0_rk*LOG(0.5_rk*(1.0_rk+chik))+LOG(0.5_rk*(1.0_rk+chik*chik))-   &
              2.0_rk*ATAN(chik)+ 0.5_rk*pi
      else if (iflag .eq. 2) then
            psik=2.0_rk*LOG(0.5_rk*(1.0_rk+chik*chik))
      end if
!
!  For very unstable conditions, use free-convection (Fairall).
!
      chic=(1.0_rk-12.87_rk*ZoL)**r3
      psic=1.5_rk*LOG(r3*(1.0_rk+chic+chic*chic))-                    &
         sqr3*ATAN((1.0_rk+2.0_rk*chic)/sqr3)+ pi/sqr3
!
!  Match Kansas and free-convection forms with weighting Fw.
!
      Fw=1.0_rk/(1.0_rk+ZoL*ZoL)
      psi=Fw*psik+(1.0_rk-Fw)*psic
!
!  Stable conditions.
!
   else if (ZoL .gt. 0.0_rk) then
      psi=-4.7_rk*ZoL
   end if

   return
   end function psi

!Copyright (C) 2007 - Adolf Stips

