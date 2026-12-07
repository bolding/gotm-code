#include"cppdefs.h"
   MODULE density
   !! density --- the equation of state
   !!
   !! Computes the density, \(\mean{\rho}\), and buoyancy from the
   !! salinity, \(S\), the temperature, \(\Theta\), and the thermodynamic
   !! pressure, \(P\), according to an *equation of state*,
   !! \begin{equation}
   !! \label{DefEOS}
   !! \mean{\rho} = \hat{\rho} (S,\Theta,P)
   !! \point
   !! \end{equation}
   !!
   !! The following remark on the thermodynamic interpretation of
   !! density, temperature, and pressure is useful here.  If \(\Theta\) is
   !! identified with the in-situ temperature, and \(P\) with the in-situ
   !! pressure, then \(\mean{\rho}\) will be the in-situ density.  On the
   !! other hand, if \(P\) is identified with the surface pressure, and
   !! \(\Theta\) with the potential temperature, the same equation of
   !! state \(\eqref{DefEOS}\), will yield \(\mean{\rho}\) as the potential
   !! density. Note that the quantity `sigma_t` found in the GOTM output
   !! is simply computed from  \(\mean{\rho}\) - 1000 kg m\(^{-3}\), and may
   !! therefore adopt different meanings.
   !!
   !!
   !! At present, two different models for the equation of state ("modes"),
   !! and four different "methods" how to evalute the equation of state
   !! are implemented.
   !!
   !! Modes:
   !!
   !! 1. The UNESCO equation of state according to [Fofonoff and Millard (1983)](../page/bibliography.html#FofonoffMillard83)
   !! 2. The [Jackett et al. (2005)](../page/bibliography.html#JACKETTea05) equation of state
   !!
   !! Methods:
   !!
   !! 1. the full equation of state --- including pressure effects
   !! 2. the full equation of state --- without pressure effects
   !! 3. the linearised equation of state
   !! 4. a general linear form of the equation of state
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding
   use gotm_kinds, only: rk
   use gsw_mod_teos10_constants, only: gsw_cp0
   use gsw_mod_toolbox, only: gsw_rho,gsw_sigma0,gsw_alpha,gsw_beta
   IMPLICIT NONE
   private

   public init_density, do_density, get_rho, get_alpha, get_beta, clean_density
   public set_density_state, clone_density_state, free_density_state
   integer, public :: density_method
   real(rk), public :: T0,S0,p0,rho0=1027._rk,alpha0,beta0,cp
   type, public :: type_density_state
      !! The state of the equation of state (density, expansion coefficients) in one water column: the variables that change during a
      !! simulation. Configuration (the other variables of this module) is shared.
      !! The module-level names point into the *current* state, so existing code works
      !! unchanged; [[set_density_state]] makes another column's state current.
      real(rk), dimension(:), pointer, contiguous :: alpha => null()
      real(rk), dimension(:), pointer, contiguous :: beta => null()
      real(rk), dimension(:), pointer, contiguous :: rho => null()
      real(rk), dimension(:), pointer, contiguous :: rho_p => null()

   end type type_density_state

   type (type_density_state), public, target, save :: default_density_state
      !! The state used by a single simulation (and the initial current state)
   type (type_density_state), public, pointer :: current_density_state => default_density_state
      !! The current state: the state that the module-level names point to, and
      !! the state that the initialisation sets up
   real(rk), public, dimension(:), pointer, contiguous :: alpha => null(), beta => null()
   real(rk), public, dimension(:), pointer, contiguous :: rho => null(), rho_p => null()
   real(rk) :: rhob
   contains

   subroutine init_density(nlev)
   !! Initialise the equation of state and allocate memory
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Jorn Bruggeman

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers

   integer :: rc

   select case (density_method)
      case(1) ! use gsw_rho(S,T,p) - default p=0
         cp      =  gsw_cp0
         LEVEL3 'rho0=  ',rho0
      case(2) ! S0, T0, p0 are provided - alpha, beta, cp are calculated
         rhob     =  gsw_sigma0(S0,T0) + 1000._rk
         alpha0   =  gsw_alpha(S0,T0,p0)
         beta0    =  gsw_beta(S0,T0,p0)                  
         cp       =  gsw_cp0
         LEVEL2 'Linearized - TEOS10 - using S0, T0, p0'
         LEVEL3 'S0=    ',S0
         LEVEL3 'T0=    ',T0
         LEVEL3 'p0=    ',p0        
         LEVEL3 'rho0=  ',rho0
         LEVEL3 'alpha= ',alpha0
         LEVEL3 'beta=  ',beta0
         LEVEL3 'cp=    ',cp         
      case(3) ! S0, T0, rho0, alpha, beta are all provided
         rhob = rho0
         LEVEL2 'Linearized - custom - using S0, T0, rho0, alpha, beta, cp'
         LEVEL3 'S0=    ',S0
         LEVEL3 'T0=    ',T0
         LEVEL3 'rho0=  ',rho0
         LEVEL3 'alpha= ',alpha0
         LEVEL3 'beta=  ',beta0
         LEVEL3 'cp=    ',cp                  
       case default
   end select

   allocate(alpha(0:nlev),stat=rc)
   if (rc /= 0) STOP 'init_meanflow: Error allocating (alpha)'  
   alpha = alpha0
   allocate(beta(0:nlev),stat=rc)
   if (rc /= 0) STOP 'init_meanflow: Error allocating (beta)'  
   beta =  beta0
   allocate(rho(0:nlev),stat=rc)
   if (rc /= 0) STOP 'init_meanflow: Error allocating (rho)'  
   rho = 0._rk
   allocate(rho_p(0:nlev),stat=rc)
   if (rc /= 0) STOP 'init_meanflow: Error allocating (rho_p)'  
   rho_p = 0._rk

   ! The arrays just allocated belong to the default state
   current_density_state%alpha => alpha
   current_density_state%beta => beta
   current_density_state%rho => rho
   current_density_state%rho_p => rho_p

   LEVEL2 'done.'
   end subroutine init_density

!-----------------------------------------------------------------------

   subroutine do_density(nlev,S,T,p,pi)
   !! Density and related quantities of the water column
   !!
   !! From absolute salinity and conservative temperature: density `rho` and potential density
   !! `rho_p` in the layers, and with TEOS-10 (`density_method = 1`) the thermal expansion and
   !! haline contraction coefficients `alpha` and `beta` at the interfaces. Methods 2 and 3 use a
   !! linear equation of state without pressure.
   !!
   !! @todo
   !! Describe methods 2 and 3 and where `alpha`, `beta` come from for them.
   !! @endtodo

!  Subroutine arguments
   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers

   real(rk), intent(in), dimension(0:nlev) :: S
      !! Absolute salinity (g/kg)
   real(rk), intent(in), dimension(0:nlev) :: T
      !! Conservative temperature (°C)
   real(rk), intent(in), dimension(0:nlev) :: p
      !! Pressure at the layer centres (dbar)
   real(rk), intent(in), dimension(0:nlev) :: pi
      !! Pressure at the interfaces (dbar)


   real(rk), dimension(0:nlev)             :: Si, Ti
      !! interface salnity and temperature
   

   ! compute interface salinity and temperature
   Si(1:nlev-1)         = 0.5_rk*(S(1:nlev-1) + S(2:nlev))
   Ti(1:nlev-1)         = 0.5_rk*(T(1:nlev-1) + T(2:nlev))
   Si(0)                = S(0)
   Si(nlev)             = S(nlev)  
   Ti(0)                = T(0)
   Ti(nlev)             = T(nlev)
   
   select case (density_method)
      case(1)
         rho(1:nlev)     =  gsw_rho(S(1:nlev),T(1:nlev),p(1:nlev))
         rho_p(1:nlev)   =  gsw_sigma0(S(1:nlev),T(1:nlev)) + 1000._rk
         alpha           =  gsw_alpha(Si,Ti,pi)
         beta            =  gsw_beta(Si,Ti,pi)
      case(2,3)
         rho_p(1:nlev)   = rhob*(1._rk - alpha0*(T(1:nlev)-T0) + beta0*(S(1:nlev)-S0) )
         rho             = rho_p   ! Lars: here, we should implement some sort of pressure dependency
      case default
   end select

   end subroutine do_density

!-----------------------------------------------------------------------

   elemental real(rk) function get_rho(S,T,p)
   !! Compute in-situ or potential density
   !!
   !! Compute in-situ density \(\rho\) or potential density \(\rho_p\)  based on absolute salinity, conservative temperature,
   !! and in case - in-situ - the optional parameter pressure.
   !! There are three options at the moment
   !!
   !! 1. Compute \(\rho\) from the full TEOS-10 equation of state
   !! 2. Compute \(\rho\) from a linear equation of state:
   !!    \begin{equation}
   !! \label{eosLinear}
   !! \frac{\rho}{\rho_0} = 1 - \mathtt{alpha} (T - T_0) + \mathtt{beta} (S - S_0)
   !! \comma
   !! \end{equation}
   !!    where  `rho0`, `alpha`, `beta` are computed from TEOS-10 for user-spezified values of
   !!    `T0`,  `S0`,  and `p0`.
   !! 3. Compute \(rho\) from the above linear equation of state for user-specified  values of `rho0`,
   !!    `alpha`, and  `beta`.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   real(rk),intent(in) :: S
      !! Absolute salinity (g/kg)
   real(rk),intent(in) :: T
      !! Conservative temperature (°C)
   real(rk),intent(in), optional :: p
      !! Shear production of TKE (m^2/s^3)
   select case (density_method)
      case(1)
         if (present(p)) then
            get_rho = gsw_rho(S,T,p)
         else
            get_rho = gsw_sigma0(S,T) + 1000._rk
         end if
      case (2,3)
         get_rho = rhob*( 1._rk - alpha0*(T-T0) + beta0*(S-S0) )
         ! Lars: here, we should implement some pressure dependency 
      case default
   end select

   end function get_rho

!-----------------------------------------------------------------------

   elemental real(rk) function get_alpha(S,T,p)
   !! Compute thermal expansion coefficient
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   real(rk),intent(in) :: S
      !! Absolute salinity (g/kg)
   real(rk),intent(in) :: T
      !! Conservative temperature (°C)
   real(rk),intent(in) :: p
      !! Shear production of TKE (m^2/s^3)
   select case (density_method)
      case(1)
         get_alpha = gsw_alpha(S,T,p)
       case (2,3)
         get_alpha = alpha0
      case default
   end select

   end function get_alpha

!-----------------------------------------------------------------------

   elemental real(rk) function get_beta(S,T,p)
   !! Compute haline contraction coefficient
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   real(rk),intent(in) :: S
      !! Absolute salinity (g/kg)
   real(rk),intent(in) :: T
      !! Conservative temperature (°C)
   real(rk),intent(in) :: p
      !! Shear production of TKE (m^2/s^3)
   select case (density_method)
      case(1)
         get_beta = gsw_beta(S,T,p)
       case (2,3)
         get_beta = beta0
      case default
   end select

   end function get_beta

!-----------------------------------------------------------------------

   subroutine clean_density()
   !! Free the density arrays and return to the initial state
   !!
   !! So that a next simulation in the same process starts afresh.

   call set_density_state(default_density_state)
   if (associated(alpha)) deallocate(alpha)
   if (associated(beta)) deallocate(beta)
   if (associated(rho)) deallocate(rho)
   if (associated(rho_p)) deallocate(rho_p)
   ! Back to the initial state, so that a next simulation in the same process
   ! starts as the first did
   default_density_state = type_density_state()
   call set_density_state(default_density_state)

   end subroutine clean_density

!-----------------------------------------------------------------------

   subroutine set_density_state(state)
   !! Make `state` the current state: the module-level names point to its variables.
   !! `state` must be a target that outlives its use.

   IMPLICIT NONE

   type (type_density_state), target, intent(inout) :: state
      !! State of the column to work on
   current_density_state => state
   alpha => state%alpha
   beta => state%beta
   rho => state%rho
   rho_p => state%rho_p
   end subroutine set_density_state

!-----------------------------------------------------------------------

   subroutine clone_density_state(src, dst)
   !! Create the state of a new column as a copy of `src`; `dst` gets its own arrays

   IMPLICIT NONE

   type (type_density_state), intent(in)    :: src
      !! State to copy
   type (type_density_state), intent(inout) :: dst
      !! New state (its arrays are allocated here)
   if (associated(src%alpha)) then
      allocate(dst%alpha(lbound(src%alpha,1):ubound(src%alpha,1)))
      dst%alpha = src%alpha
   end if
   if (associated(src%beta)) then
      allocate(dst%beta(lbound(src%beta,1):ubound(src%beta,1)))
      dst%beta = src%beta
   end if
   if (associated(src%rho)) then
      allocate(dst%rho(lbound(src%rho,1):ubound(src%rho,1)))
      dst%rho = src%rho
   end if
   if (associated(src%rho_p)) then
      allocate(dst%rho_p(lbound(src%rho_p,1):ubound(src%rho_p,1)))
      dst%rho_p = src%rho_p
   end if

   end subroutine clone_density_state

!-----------------------------------------------------------------------

   subroutine free_density_state(state)
   !! Release the arrays of a state created by [[clone_density_state]] (not the
   !! current state)

   IMPLICIT NONE

   type (type_density_state), intent(inout) :: state
      !! State to release
   if (associated(state%alpha)) deallocate(state%alpha)
   if (associated(state%beta)) deallocate(state%beta)
   if (associated(state%rho)) deallocate(state%rho)
   if (associated(state%rho_p)) deallocate(state%rho_p)
   end subroutine free_density_state

   end module density

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
