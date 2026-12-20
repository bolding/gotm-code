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
   ! The variables of the bulk formulae of one column (several columns: each has its own,
   ! see type_airsea_state in airsea.F90; set_airsea_variables makes them current)
   type, public :: type_airsea_variables
      real(rk) :: es = 0._rk
      real(rk) :: ea = 0._rk
      real(rk) :: qs = 0._rk
      real(rk) :: qa = 0._rk
      real(rk) :: L = 0._rk
      real(rk) :: rhoa = 0._rk
      real(rk) :: ta = 0._rk
   end type
   type (type_airsea_variables), public, target, save :: default_airsea_variables
   real(rk), public, pointer           :: es => default_airsea_variables%es
   real(rk), public, pointer           :: ea => default_airsea_variables%ea
   real(rk), public, pointer           :: qs => default_airsea_variables%qs
   real(rk), public, pointer           :: qa => default_airsea_variables%qa   ! specific humidity (kg/kg)
   real(rk), public, pointer           :: L => default_airsea_variables%L
   real(rk), public, pointer           :: rhoa => default_airsea_variables%rhoa
   real(rk), public, pointer           :: ta => default_airsea_variables%ta   ! 2m air temperature (degree_Celsius)
   public set_airsea_variables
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

   contains

   subroutine set_airsea_variables(v)
   !! Make `v` current: es, ea, qs, qa, L, rhoa and ta point to its variables
   type (type_airsea_variables), target, intent(inout) :: v
      !! The variables of the column to work on
   es => v%es
   ea => v%ea
   qs => v%qs
   qa => v%qa
   L => v%L
   rhoa => v%rhoa
   ta => v%ta
   end subroutine set_airsea_variables

   end module airsea_variables

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
