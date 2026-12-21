#ifdef _FABM_

#include "cppdefs.h"
#include "fabm_version.h"

   module gotm_fabm_input
   !! gotm_fabm_input
   !!
   !! This module contains routines for initializing and reading one or more
   !! data files containing observed profiles for (a subset of) FABM state
   !! variables.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman
   use gotm_kinds, only: rk
   use fabm, only: type_fabm_interior_variable_id, type_fabm_horizontal_variable_id, type_fabm_scalar_variable_id
   use fabm_types, only: attribute_length
   use gotm_fabm,only:fabm_calc,model,register_observation
   use input,only: register_input, type_scalar_input, type_profile_input
   use settings
   use yaml_settings

   implicit none

   private
   public configure_gotm_fabm_input, init_gotm_fabm_input
   public type_input_variable,first_input_variable
!
!  PRIVATE TYPES

   integer,parameter :: maxpathlen=256

!  Information on an observed variable
   type type_input_variable
      type (type_scalar_input)                :: scalar_input
      type (type_profile_input)               :: profile_input
      type (type_fabm_interior_variable_id)   :: interior_id          ! FABM identifier of pelagic variable (not associated if variable is not pelagic)
      type (type_fabm_horizontal_variable_id) :: horizontal_id        ! FABM identifier of horizontal variable (not associated if variable is not horizontal)
      type (type_fabm_scalar_variable_id)     :: scalar_id            ! FABM identifier of scalar variable (not associated if variable is not scalar)
      integer                                 :: ncid = -1            ! NetCDF id in output file (only used if this variable is included in output)
      real(rk)                                :: relax_tau = 1.e15_rk      ! Relaxation times (1e15: no relaxation)
      real(rk)                                :: relax_tau_bot = 1.e15_rk  ! Relaxation times for bottom layer (depth-dependent variables only)
      real(rk)                                :: relax_tau_surf = 1.e15_rk ! Relaxation times for surface layer (depth-dependent variables only)
      real(rk)                                :: h_bot = 0._rk, h_surf = 0._rk ! Thickness of bottom and surface layers (for relaxation rates that vary per layer)
      real(rk), allocatable,dimension(:)      :: relax_tau_1d         ! Relaxation times for profiles (depth-dependent variables)
      type (type_input_variable),pointer      :: next => null()       ! Next variable in current input file
   end type

!  PRIVATE DATA MEMBERS
   type (type_input_variable), pointer, save :: first_input_variable => null()
   type (type_input_variable), pointer, save :: last_input_variable  => null()
!
!  PRIVATE PARAMETERS
   integer,parameter :: max_variable_count_per_file = 256

   type, extends(type_dictionary_populator) :: type_fabm_input_populator
   contains
      procedure :: create => fabm_input_create
   end type
   type (type_fabm_input_populator) :: fabm_input_populator

   contains

   subroutine configure_gotm_fabm_input()
   !! Read the FABM inputs from the section `fabm/input` of gotm.yaml
   !!
   !! @todo
   !! Describe the yaml format of the FABM inputs.
   !! @endtodo

      class (type_settings), pointer :: cfg

      cfg => settings_store%get_child('fabm/input', populator=fabm_input_populator)
   end subroutine configure_gotm_fabm_input

!-----------------------------------------------------------------------

   subroutine append_input(input_variable)
   !! Append an input variable to the list of FABM inputs
      type (type_input_variable), target :: input_variable
         !! The input variable to append

      if (.not. associated(first_input_variable)) then
         first_input_variable => input_variable
      else
         last_input_variable%next => input_variable
      end if
      last_input_variable => input_variable
   end subroutine

!-----------------------------------------------------------------------

   subroutine fabm_input_create(self, pair)
   !! Create the input for one entry of `fabm/input`
   !!
   !! @todo
   !! Describe how the FABM variable is found (interior, horizontal, scalar) and the settings read.
   !! @endtodo
      ! Arguments
      class (type_fabm_input_populator), intent(inout) :: self
         !! Object instance (type_fabm_input_populator)

      type (type_key_value_pair),        intent(inout) :: pair
         !! Configuration key-value pair of the input variable

      type (type_input_variable), pointer :: input_variable
      class (type_gotm_settings), pointer :: branch
      character(len=attribute_length)     :: fabm_name
      integer :: i

      if (.not. associated(model)) then
         ! FABM is off (fabm: use: false): the input's settings are read, so that they are
         ! known, and not used
         block
         type (type_scalar_input), pointer :: unused
         real(rk) :: tau
         allocate(unused)
         call type_input_create(pair, unused, pair%name, '', default=0._rk, pchild=branch)
         call branch%get(tau, 'relax_tau', 'relaxation time scale', 's', minimum=0._rk, default=1.e15_rk)
         call branch%get(tau, 'relax_tau_bot', 'relaxation time scale for bottom layer', 's', minimum=0._rk, default=1.e15_rk)
         call branch%get(tau, 'relax_tau_surf', 'relaxation time scale for surface layer', 's', minimum=0._rk, default=1.e15_rk)
         call branch%get(tau, 'thickness_bot', 'thickness of bottom relaxation layer', 'm', minimum=0._rk, default=0._rk)
         call branch%get(tau, 'thickness_surf', 'thickness of surface relaxation layer', 'm', minimum=0._rk, default=0._rk)
         end block
         return
      end if

      allocate(input_variable)

      input_variable%interior_id = model%get_interior_variable_id(pair%name)

      if (model%is_variable_used(input_variable%interior_id)) then
         fabm_name = model%get_variable_name(input_variable%interior_id)
         call type_input_create(pair, input_variable%profile_input, trim(input_variable%interior_id%variable%long_name), trim(input_variable%interior_id%variable%units), default=0._rk, pchild=branch)
         do i = 1, size(model%interior_state_variables)
            if (fabm_name == model%interior_state_variables(i)%name) then
               call branch%get(input_variable%relax_tau, 'relax_tau', 'relaxation time scale', 's', minimum=0._rk, default=1.e15_rk)
               call branch%get(input_variable%relax_tau_bot, 'relax_tau_bot', 'relaxation time scale for bottom layer', 's', minimum=0._rk, default=1.e15_rk)
               call branch%get(input_variable%relax_tau_surf, 'relax_tau_surf', 'relaxation time scale for surface layer', 's', minimum=0._rk, default=1.e15_rk)
               call branch%get(input_variable%h_bot, 'thickness_bot', 'thickness of bottom relaxation layer', 'm', minimum=0._rk, default=0._rk)
               call branch%get(input_variable%h_surf, 'thickness_surf', 'thickness of surface relaxation layer', 'm', minimum=0._rk, default=0._rk)
               exit
            end if
         end do
      else
         input_variable%horizontal_id = model%get_horizontal_variable_id(pair%name)
         if (model%is_variable_used(input_variable%horizontal_id)) then
            fabm_name = model%get_variable_name(input_variable%horizontal_id)
            call type_input_create(pair, input_variable%scalar_input, trim(input_variable%horizontal_id%variable%long_name), trim(input_variable%horizontal_id%variable%units), default=0._rk, pchild=branch)
            do i = 1, size(model%bottom_state_variables)
               if (fabm_name == model%bottom_state_variables(i)%name) then
                  call branch%get(input_variable%relax_tau, 'relax_tau', 'relaxation time scale', 's', minimum=0._rk, default=1.e15_rk)
                  exit
               end if
            end do
            do i = 1, size(model%surface_state_variables)
               if (fabm_name == model%surface_state_variables(i)%name) then
                  call branch%get(input_variable%relax_tau, 'relax_tau', 'relaxation time scale', 's', minimum=0._rk, default=1.e15_rk)
                  exit
               end if
            end do
         else
            input_variable%scalar_id = model%get_scalar_variable_id(pair%name)
            if (.not. model%is_variable_used(input_variable%scalar_id)) then
               FATAL 'Variable '//pair%name//', referenced among FABM inputs was not found in model.'
               error stop 'gotm_fabm_input:init_gotm_fabm_input'
            end if
            call type_input_create(pair, input_variable%scalar_input, trim(input_variable%scalar_id%variable%long_name), trim(input_variable%scalar_id%variable%units), default=0._rk, pchild=branch)
         end if
      end if
      call append_input(input_variable)
   end subroutine fabm_input_create

!-----------------------------------------------------------------------

   subroutine init_gotm_fabm_input(nlev,h)
   !! Initialise the input of observed FABM variables
   !!
   !! Initialize files with observations on FABM variables.

   use settings
   ! Arguments
   integer,          intent(in) :: nlev
      !! Number of vertical layers
   real(rk),         intent(in) :: h(1:nlev)
      !! Layer thickness (m)
!
   type (type_input_variable), pointer :: curvariable
   integer                             :: k
   real(rk)                            :: db,ds,depth
!  Calculate depth (used to determine whether in surface/bottom/bulk for relaxation times)
   depth = sum(h)

   curvariable => first_input_variable
   do while (associated(curvariable))
      if (model%is_variable_used(curvariable%interior_id)) then
         call register_input(curvariable%profile_input)

         allocate(curvariable%relax_tau_1d(0:nlev))
         curvariable%relax_tau_1d = curvariable%relax_tau

!        Apply separate relaxation times for bottom and surface layer, if specified.
         db = 0._rk
         ds = depth
         do k=1,nlev
            db = db+0.5_rk*h(k)
            ds = ds-0.5_rk*h(k)
            if (db<=curvariable%h_bot) curvariable%relax_tau_1d(k) = curvariable%relax_tau_bot
            if (ds<=curvariable%h_surf) curvariable%relax_tau_1d(k) = curvariable%relax_tau_surf
            db = db+0.5_rk*h(k)
            ds = ds-0.5_rk*h(k)
         end do

!        Register observed variable with the GOTM-FABM driver.
         call register_observation(curvariable%interior_id, curvariable%profile_input%data, curvariable%relax_tau_1d)
      else
         call register_input(curvariable%scalar_input)
         if (model%is_variable_used(curvariable%horizontal_id)) then
            ! Horizontal variable
            call register_observation(curvariable%horizontal_id, curvariable%scalar_input%value, curvariable%relax_tau)
         else
            ! Scalar variable
            call register_observation(curvariable%scalar_id, curvariable%scalar_input%value)
         end if
      end if
      curvariable => curvariable%next
   end do

   end subroutine init_gotm_fabm_input


   end module gotm_fabm_input

#endif

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org

