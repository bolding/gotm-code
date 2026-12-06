#include "cppdefs.h"
   module airsea_variables
   !! airsea_variables
   !!
   !! Here, number of public variables in the airsea module is declared.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Hans Burchard
   use gotm_kinds, only: rk

   IMPLICIT NONE

   private
   real(rk), public, parameter         :: cpa=1008._rk
   real(rk), public, parameter         :: cpw=3985._rk
   real(rk), public, parameter         :: emiss=0.97_rk
   real(rk), public, parameter         :: bolz=5.670374419e-8_rk
   real(rk), public, parameter         :: kelvin=273.15_rk
   real(rk), public, parameter         :: const06=0.62198_rk
   real(rk), public, parameter         :: rgas = 287.1_rk    !
   real(rk), public, parameter         :: g = 9.81_rk        ! [m/s2]
   real(rk), public, parameter         :: rho_0 = 1025._rk   ! [kg/m3]
   real(rk), public, parameter         :: kappa = 0.41_rk    ! von Karman
   real(rk), public                    :: es
   real(rk), public                    :: ea
   real(rk), public                    :: qs
   real(rk), public, target            :: qa              ! specific humidity (kg/kg)
   real(rk), public                    :: L
   real(rk), public                    :: rhoa
   real(rk), public, target            :: ta              ! 2m air temperature (degree_Celsius)
   logical, public                     :: rain_impact
   logical, public                     :: calc_evaporation
   ! Albedo
   integer, public,  parameter         :: CONST=0
   integer, public,  parameter         :: PAYNE=1
   integer, public,  parameter         :: COGLEY=2
   ! Longwave radiation
   integer, public,  parameter         :: CLARK = 3               ! Clark et al, 1974
   integer, public,  parameter         :: HASTENRATH_LAMB = 4     ! Hastenrath and Lamb, 1978
   integer, public,  parameter         :: BIGNAMI = 5             ! Bignami et al., 1995 - Medsea
   integer, public,  parameter         :: BERLIAND_BERLIAND = 6   ! Berliand and Berliand, 1952 - ROMS
   integer, public,  parameter         :: JOSEY1 = 7              ! Josey 2003, (J1,9)
   integer, public,  parameter         :: JOSEY2 = 8              ! Josey 2003, (J2,14)

   end module airsea_variables

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
