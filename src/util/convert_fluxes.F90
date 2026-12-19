#include"cppdefs.h"
    subroutine  convert_fluxes(nlev,gravity,shf,ssf,rad,Tsrf,Ssrf,tFlux,sFlux,btFlux,bsFlux,tRad,bRad)

    
    !! Convert between buoyancy fluxes and others
    !!
    !! This subroutine computes the buoyancy fluxes that are due
    !! to
    !!
    !! 1. the surface heat flux,
    !! 2. the surface salinity flux,
    !! 3. and the short wave radiative flux.
    !!
    !! Additionally, it outputs the temperature flux (`tFlux`)
    !! corresponding to the surface heat flux, the salinity flux
    !! (`sFlux`), and the profile
    !! of the temperature flux (`tRad`) corresponding to the profile
    !! of the radiative heat flux.
    !!
    !! The surface fluxes are positive upward (out of the ocean). The expansion coefficients
    !! at the surface come from [[get_alpha]] and [[get_beta]] at zero pressure; the profile
    !! `bRad` uses the interface values `alpha` of module `density`, so [[do_density]] must
    !! have been called for the current state first.
    !!
    !! GOTM calls this function for CVMix (KPP).
    !! When you call the KPP routines from another model outside GOTM, you
    !! are on your own in computing the  fluxes required by the KPP model, because
    !! they have to be consistent with the equation of state used in your model.
    !!
    !! ### Authors
    !! - Original author(s): Lars Umlauf
   use gotm_kinds, only: rk

   use density,        only: rho0,cp
   use density,        only: get_alpha,get_beta
   use density,        only: alpha

   IMPLICIT NONE

  ! Arguments
  integer,  intent(in) :: nlev
     !! Number of vertical layers
  real(rk), intent(in) :: gravity
     !! Gravitational acceleration (m/s^2)
  real(rk), intent(in) :: shf,ssf
     !! Surface heat flux (`shf`, W/m^2) and salinity flux (`ssf`, g/kg m/s), positive upward
  real(rk), intent(in) :: Tsrf
     !! Surface conservative temperature (degC)
  real(rk), intent(in) :: Ssrf
     !! Surface absolute salinity (g/kg)
  real(rk), intent(in) :: rad(0:nlev)
     !! Penetrating short-wave radiation profile (W/m^2)
  real(rk), intent(out) :: tFlux,sFlux
     !! Surface temperature flux (`tFlux`, K m/s) and salinity flux (`sFlux`, g/kg m/s), positive downward
  real(rk), intent(out) :: btFlux,bsFlux
     !! Surface buoyancy fluxes due to temperature (`btFlux`) and salinity (`bsFlux`) (m^2/s^3)
  real(rk), intent(out) :: tRad(0:nlev)
     !! Profile of the radiative temperature flux (K m/s)
  real(rk), intent(out) :: bRad(0:nlev)
     !! Profile of the radiative buoyancy flux (m^2/s^3)
!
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
