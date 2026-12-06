#include"cppdefs.h"
    subroutine  convert_fluxes(nlev,gravity,swf,shf,ssf,rad,Tsrf,Ssrf,tFlux,sFlux,btFlux,bsFlux,tRad,bRad)

    
    !! Convert between buoyancy fluxes and others
    !!
    !! This subroutine computes the buoyancy fluxes that are due
    !! to
    !!
    !! 1. the surface heat flux,
    !! 2. the surface salinity flux caused by the value of
    !!    P-E (precipitation-evaporation),
    !! 3. and the short wave radiative flux.
    !!
    !! Additionally, it outputs the temperature flux (`tFlux`)
    !! corresponding to the surface heat flux, the salinity flux
    !! (`sFlux`)  corresponding to the value P-E, and the profile
    !! of the temperature flux (`tRad`) corresponding to the profile
    !! of the radiative heat flux.
    !!
    !! This function is only called when the KPP turbulence model is used.
    !! When you call the KPP routines from another model outside GOTM, you
    !! are on your own in computing the  fluxes required by the KPP model, because
    !! they have to be consistent with the equation of state used in your model.
    !!
    !! ### Authors
    !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   use density,        only: rho0,cp
   use density,        only: get_alpha,get_beta
   use density,        only: alpha,beta          

   IMPLICIT NONE

  ! Arguments
  integer,  intent(in) :: nlev
     !! Number of vertical layers
  real(rk), intent(in) :: gravity
     !! Gravitational acceleration (m/s^2)
  real(rk), intent(in) :: swf,shf,ssf
     !! Surface water flux (`swf`), heat flux (`shf`) and salinity flux (`ssf`)
  real(rk), intent(in) :: Tsrf
     !! Surface temperature
  real(rk), intent(in) :: Ssrf
     !! Surface salinity
  real(rk), intent(in) :: rad(0:nlev)
     !! Penetrating short-wave radiation profile (W/m^2)
  real(rk), intent(out) :: tFlux,sFlux
     !! Surface temperature flux (`tFlux`) and salinity flux (`sFlux`)
  real(rk), intent(out) :: btFlux,bsFlux
     !! Surface buoyancy fluxes due to temperature (`btFlux`) and salinity (`bsFlux`)
  real(rk), intent(out) :: tRad(0:nlev)
     !! Profile of the radiative temperature flux
  real(rk), intent(out) :: bRad(0:nlev)
     !! Profile of the radiative buoyancy flux
!
   integer                   :: i
   real(rk)                  :: alpha0,beta0

   ! alpha, beta at surface

   alpha0  = get_alpha(Ssrf,Tsrf,0._rk)
   beta0   = get_beta(Ssrf,Tsrf,0._rk)

   ! temperature flux and associated buoyancy flux
   tFlux   = - shf/(rho0*cp)
   btFlux  = gravity*alpha0*tFlux
   
   ! salinity flux and associated buoyancy flux
   sFlux   = - ssf
   bsFlux  = -gravity*beta0*sFlux   

   ! radiative temperature and buoyancy flux profiles
   tRad    =  rad/(rho0*cp)
   bRad    = gravity*alpha*tRad  


   return
   end subroutine convert_fluxes

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
