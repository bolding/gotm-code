#include "cppdefs.h"
   subroutine kondo(sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
   !! Heat and momentum fluxes with the transfer coefficients of Kondo (1975),
   !! see [[bulk_fluxes]].
   IMPLICIT NONE
   REALTYPE, intent(in)    :: sst,airt,u10,v10,precip
   REALTYPE, intent(inout) :: evap
   REALTYPE, intent(out)   :: taux,tauy,qe,qh
   call bulk_fluxes(1,sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
   end subroutine kondo

   subroutine constant_cd(sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
   !! Heat and momentum fluxes with constant transfer coefficients
   !! (`cd_const`, `ch_const`, `ce_const` in airsea_variables), see [[bulk_fluxes]].
   IMPLICIT NONE
   REALTYPE, intent(in)    :: sst,airt,u10,v10,precip
   REALTYPE, intent(inout) :: evap
   REALTYPE, intent(out)   :: taux,tauy,qe,qh
   call bulk_fluxes(3,sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
   end subroutine constant_cd

   subroutine bulk_fluxes(method,sst,airt,u10,v10,precip,evap,taux,tauy,qe,qh)
   !! Heat and momentum fluxes from bulk formulae, with the transfer coefficients
   !! of Kondo (method 1) or constant ones (method 3)
   !!
   !! Based on the model sea surface temperature, the wind vector
   !! at 10 m height, the air pressure at 2 m, the dry air
   !! temperature and the air pressure at 2 m, and the relative
   !! humidity (either directly given or recalculated from the
   !! wet bulb or the dew point temperature),
   !! this routine first computes the transfer coefficients for the surface
   !! momentum flux vector, \((\tau_x^s,\tau_y^s)\) (\(c_{dd}\)),
   !! the latent heat flux, \(Q_e\), (\(c_{ed}\))
   !! and the sensible heat flux, \(Q_h\),
   !! (\(c_{hd}\)) heat flux according to the [Kondo (1975)](../page/bibliography.html#Kondo75)
   !! bulk formulae. Afterwards, these fluxes are calculated according
   !! to the following formulae:
   !!
   !! \[
   !! \begin{array}{rcl}
   !! \tau_x^s &=& c_{dd} \rho_a W_x W
   !! \\ \tau_y^s &=& c_{dd} \rho_a W_y W
   !! \\ Q_e &=& c_{ed} L \rho_a W (q_s-q_a)
   !! \\ Q_h &=& c_{hd} C_{pa} \rho_a W (T_w-T_a)
   !! \end{array}
   !! \]
   !!
   !! with the air density \(\rho_a\), the wind speed at 10 m, \(W\),
   !! the \(x\)- and the \(y\)-component of the wind velocity vector,
   !! \(W_x\) and \(W_y\), respectively, the specific evaporation heat of sea water,
   !! \(L\), the specific saturation humidity, \(q_s\), the actual
   !! specific humidity \(q_a\), the specific heat capacity of air at constant
   !! pressure, \(C_{pa}\), the sea surface temperature, \(T_w\) and the
   !! dry air temperature, \(T_a\).
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard and Karsten Bolding

   use airsea_variables, only: kelvin,const06,rgas,rho_0
   use airsea_variables, only: qs,qa,rhoa
   use airsea_variables, only: cpa,cpw
   use airsea_variables, only: rain_impact,calc_evaporation
   use airsea_variables, only: cd_const,ch_const,ce_const

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: method
      !! 1: Kondo (1975), 3: constant transfer coefficients
   REALTYPE, intent(in) :: sst
      !! Sea surface temperature (°C)
   REALTYPE, intent(in) :: airt
      !! Air temperature (°C)
   REALTYPE, intent(in) :: u10
      !! x-component of wind speed at 10 m height (m/s)
   REALTYPE, intent(in) :: v10
      !! y-component of wind speed at 10 m height (m/s)
   REALTYPE, intent(in) :: precip
      !! Precipitation rate (m/s)
   REALTYPE, intent(inout) :: evap
      !! Evaporation rate (m/s)
   REALTYPE, intent(out) :: taux
      !! x-component of surface wind stress (N/m^2)
   REALTYPE, intent(out) :: tauy
      !! y-component of surface wind stress (N/m^2)
   REALTYPE, intent(out) :: qe
      !! Latent heat flux (W/m^2)
   REALTYPE, intent(out) :: qh
      !! Sensible heat flux (W/m^2)
   REALTYPE                  :: w,L
   REALTYPE                  :: x1,x2,x3
   REALTYPE                  :: ta,ta_k,tw,tw_k
   REALTYPE                  :: cdd,chd,ced
   REALTYPE                  :: tmp,rainfall,cd_rain

   w = sqrt(u10*u10+v10*v10)

   if (sst .lt. 100.) then
      tw  = sst
      tw_k= sst+kelvin
   else
      tw  = sst-kelvin
      tw_k= sst
   end if

   if (airt .lt. 100.) then
      ta_k  = airt + kelvin
      ta = airt
   else
      ta  = airt - kelvin
      ta_k = airt
   end if

!  latent heat of vaporization, from the water temperature in degrees Celsius
   L = (2.5-0.00234*tw)*1.e6

!  Transfer coefficients (Formulae A1-A3, A11, A12), as the airsea package computes them
!  (the same routine in MBW): Kelvin temperatures, so that the stability parameter does
!  not depend on how sst and airt were given.
   select case (method)
      case (1)
         call kondo_coefficients(tw_k, ta_k, w, cdd, chd, ced)
      case (3)
         cdd = cd_const
         chd = ch_const
         ced = ce_const
      case default
         stop 'bulk_fluxes: method must be 1 (Kondo) or 3 (constant)'
   end select

   qh=-chd*cpa*rhoa*w*(tw-ta)          ! sensible
   qe=-ced*L*rhoa*w*(qs-qa)            ! latent

!  compute sensible heatflux correction due to rain fall
   if (rain_impact) then
!     units of qs and qa - should be kg/kg
      rainfall=precip * 1000. ! (convert from m/s to kg/m2/s)
      x1 = 2.11e-5*(ta_k/kelvin)**1.94
      x2 = 0.02411*(1.0+ta*(3.309e-3-1.44e-6*ta))/(rhoa*cpa)
      x3 = qa * L /(rgas * ta_K * ta_K)
      cd_rain = 1.0/(1.0+const06*(x3*L*x1)/(cpa*x2))
      cd_rain = cd_rain*cpw*((tw-ta) + (qs-qa)*L/cpa)
      qh = qh - rainfall * cd_rain
   end if

!  calculation of evaporation/condensation in m/s
   if (rain_impact .and. calc_evaporation) then
!     ced from latent heatflux for moisture flux
      evap = rhoa/rho_0*ced*w*(qa-qs)
   else
      evap = _ZERO_
   end if

   tmp = cdd*rhoa*w
   taux = tmp*u10
   tauy = tmp*v10

!  Compute momentum flux (N/m2) due to rainfall (kg/m2/s).
!  according to Caldwell and Elliott (1971, JPO)
   if ( rain_impact ) then
      tmp  = 0.85d0 * rainfall
      taux  = taux + tmp * u10
      tauy  = tauy + tmp * v10
   end if

   return

   contains

   elemental subroutine kondo_coefficients(sst,airt,w,cdd,chd,ced)
   !! Transfer coefficients after [Kondo (1975)](../page/bibliography.html#Kondo75):
   !! the routine `kondo_` of the airsea package (src/kondo.F90 there), unchanged, so that
   !! GOTM and MBW give the same coefficients bit for bit.
   integer, parameter :: rk = selected_real_kind(13)
   real(rk), intent(in)  :: sst,airt,w
      !! water and air temperature (K, or both in degrees Celsius), wind speed (m/s)
   real(rk), intent(out) :: cdd,chd,ced
      !! transfer coefficients for momentum, sensible and latent heat
   real(rk)                  :: s,s0,x

   ! Numbers from Table AI
   real(rk), parameter, dimension(5) :: ae_d=(/ 0._rk, 0.771_rk, 0.867_rk, 1.2_rk  , 0._rk    /)
   real(rk), parameter, dimension(5) :: ae_h=(/ 0._rk, 0.927_rk, 1.15_rk , 1.17_rk , 1.652_rk /)
   real(rk), parameter, dimension(5) :: ae_e=(/ 0._rk, 0.969_rk, 1.18_rk , 1.196_rk, 1.68_rk  /)

   real(rk), parameter, dimension(5) :: be_d=(/ 1.08_rk , 0.0858_rk, 0.0667_rk, 0.025_rk ,  0.073_rk /)
   real(rk), parameter, dimension(5) :: be_h=(/ 1.185_rk, 0.0546_rk, 0.01_rk  , 0.0075_rk, -0.017_rk /)
   real(rk), parameter, dimension(5) :: be_e=(/ 1.23_rk , 0.0521_rk, 0.01_rk  , 0.008_rk , -0.016_rk /)

   real(rk), parameter, dimension(5) :: ce_h=(/ 0._rk, 0._rk, 0._rk, -0.00045_rk, 0._rk /)
   real(rk), parameter, dimension(5) :: ce_e=(/ 0._rk, 0._rk, 0._rk, -0.0004_rk , 0._rk /)

   real(rk), parameter, dimension(5) :: pe_d=(/ -0.15_rk , 1._rk, 1._rk, 1._rk, 1._rk /)
   real(rk), parameter, dimension(5) :: pe_h=(/ -0.157_rk, 1._rk, 1._rk, 1._rk, 1._rk /)
   real(rk), parameter, dimension(5) :: pe_e=(/ -0.16_rk , 1._rk, 1._rk, 1._rk, 1._rk /)

   real(rk), parameter :: eps = 1.0e-10_rk

! Transfer coefficient for heat and momentum under neutral conditions
! Multiplied by 1000 (hence multiplication by 0.001 later)
! Eqs A1-A3 in Kondo (1975)
   if (w < 2.2_rk) then    ! only valid from w > 0.3 in Kondo (1975)
      cdd = be_d(1) * (w + eps)**pe_d(1)
      chd = be_h(1) * (w + eps)**pe_h(1)
      ced = be_e(1) * (w + eps)**pe_e(1)
   else if (w < 5.0_rk) then
      cdd = ae_d(2) + be_d(2) * w
      chd = ae_h(2) + be_h(2) * w
      ced = ae_e(2) + be_e(2) * w
   else if (w < 8.0_rk) then
      cdd = ae_d(3) + be_d(3) * w
      chd = ae_h(3) + be_h(3) * w
      ced = ae_e(3) + be_e(3) * w
   else if (w < 25.0_rk) then
      cdd = ae_d(4) + be_d(4) * w
      chd = ae_h(4) + be_h(4) * w + ce_h(4) * (w - 8.0_rk)**2
      ced = ae_e(4) + be_e(4) * w + ce_e(4) * (w - 8.0_rk)**2
   else
      cdd = ae_d(5) + be_d(5) * w
      chd = ae_h(5) + be_h(5) * w
      ced = ae_e(5) + be_e(5) * w
   end if

   ! Stability parameter - Eq A11 in Kondo (1975), except we have a prefactor 0.25.
   ! Kondo does include a factor 1 / (1 + log10(10/z))**2, which equals approx. 0.35 for z=2 m.
   ! However, that is not quite 0.25, and as our w is defined at 10 m height while our airt
   ! is at 2 m, it is unclear what z should be.
   s0 = 0.25_rk * (sst - airt) / (w + eps)**2
   s = s0 * abs(s0) / (abs(s0) + 0.01_rk)

   if (s <= -3.3_rk) then
      ! Eq A11 in Kondo (1975)
      cdd = 0.0_rk
      chd = 0.0_rk
      ced = 0.0_rk
   else if(s < 0.0_rk) then
      ! Eq A11 in Kondo (1975)
      x = (0.1_rk + 0.03_rk * s + 0.9_rk * exp(4.8_rk * s)) * 0.001_rk
      cdd = x * cdd
      chd = x * chd
      ced = x * ced
   else
      ! Eq A12 in Kondo (1975)
      cdd = cdd * (1.0_rk + 0.47_rk * sqrt(s)) * 0.001_rk
      x = (1.0_rk + 0.63_rk * sqrt(s)) * 0.001_rk
      chd = chd * x
      ced = ced * x
   end if

   end subroutine kondo_coefficients

   end subroutine bulk_fluxes

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
