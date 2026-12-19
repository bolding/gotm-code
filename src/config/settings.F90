module settings
!! GOTM's configuration settings (gotm.yaml)
!!
!! Extends the generic settings of yaml_settings with GOTM's input settings (constant value or
!! file), so that inputs can be configured in gotm.yaml. `settings_store` holds GOTM's settings.
!!
!! @todo
!! Describe the type hierarchy and how the settings are read and written.
!! @endtodo
   use yaml_settings
   use gotm_kinds, only: rk
   use yaml_types, only: yaml_real_kind => real_kind, type_yaml_node => type_node, type_yaml_scalar => type_scalar, type_yaml_null => type_null, type_yaml_dictionary => type_dictionary, type_yaml_error => type_error, type_yaml_list => type_list
   use input, only: type_input, type_scalar_input, type_profile_input, method_unsupported

   implicit none

   private

   public type_gotm_settings, settings_store, type_input_create

   ! From yaml_settings module:
   public type_settings, option, display_normal, display_advanced, display_hidden, rk, type_header

   ! GOTM's reals (rk, from gotm_kinds) are read and written by fortran-yaml (yaml_real_kind):
   ! the two kinds must be the same (a division by zero at compile time if not)
   integer, parameter :: assert_same_real_kind = 1 / merge(1, 0, rk == yaml_real_kind)

   type,extends(type_settings) :: type_gotm_settings
   contains
      procedure :: create_child
      procedure :: get_typed_child
      procedure :: get_input2
      generic :: get => get_input2
   end type

   type,extends(type_gotm_settings) :: type_input_setting
   end type

   type (type_gotm_settings) :: settings_store

contains

   function create_child(self) result(child)
   !! Create a child setting of the GOTM settings type
   !!
   !! @todo
   !! Describe when the settings tree calls this.
   !! @endtodo
      ! Arguments
      class (type_gotm_settings), intent(in) :: self
         !! Object instance (type_gotm_settings)

      class (type_settings),  pointer   :: child
      allocate(type_gotm_settings::child)
   end function create_child

!-----------------------------------------------------------------------

   function get_typed_child(self, name, long_name, display) result(child)
   !! Get (or create) a child section as GOTM settings
   !!
   !! @todo
   !! Describe the result when the child exists with another type (null).
   !! @endtodo
      ! Arguments
      class (type_gotm_settings), intent(inout) :: self
         !! Object instance (type_gotm_settings)

      character(len=*),           intent(in) :: name
         !! Name string
      character(len=*), optional, intent(in) :: long_name
         !! Long descriptive name of the variable
      integer,          optional, intent(in) :: display
         !! Display level of the setting
      class (type_gotm_settings),  pointer      :: child

      class (type_settings),  pointer :: generic_child

      child => null()
      generic_child => self%get_child(name, long_name, display=display)
      select type (generic_child)
      class is (type_gotm_settings)
         child => generic_child
      end select
   end function get_typed_child

!-----------------------------------------------------------------------

   subroutine get_input2(self, target, name, long_name, units, default, minimum, maximum, description, extra_options, method_off, method_constant, method_file, pchild, treat_as_path, display, default_method, order)
   !! Configure an input (constant value or file) from the setting `name`
   !!
   !! @todo
   !! Describe the yaml keys of an input (method, constant_value, file, column, scale_factor, ...).
   !! @endtodo
      ! Arguments
      class (type_gotm_settings), intent(inout) :: self
         !! Object instance (type_gotm_settings)

      class (type_input), target                :: target
         !! The input to configure
      character(len=*),           intent(in) :: name
         !! Name string
      character(len=*),           intent(in) :: long_name
         !! Long descriptive name of the variable
      character(len=*),           intent(in) :: units
         !! Physical units string
      real(rk),          optional,intent(in) :: default
         !! Default value
      real(rk),          optional,intent(in) :: minimum
         !! Minimum valid value
      real(rk),          optional,intent(in) :: maximum
         !! Maximum valid value
      character(len=*),  optional,intent(in) :: description
         !! Descriptive text
      type (type_option),optional,intent(in) :: extra_options(:)
         !! Additional method options
      integer,           optional,intent(in) :: method_off, method_constant, method_file
         !! Method ids used for off, constant value and file input
      class (type_gotm_settings), optional, pointer :: pchild
         !! The settings section created for the input (returned)
      logical,           optional,intent(in) :: treat_as_path
         !! Whether `name` is a path (`a/b/c`) of nested settings
      integer,           optional,intent(in) :: display
         !! Display level of the setting
      integer,           optional,intent(in) :: default_method
         !! Method selector for default
      integer,           optional,intent(in) :: order
         !! Position of the setting among its siblings

      class (type_settings_node), pointer :: node

      node => self%get_node(name, treat_as_path=treat_as_path, order=order)
      call type_input_create(node, target, long_name, units, default, minimum, maximum, description, extra_options, method_off, method_constant, method_file, pchild, display, default_method)
   end subroutine

!-----------------------------------------------------------------------

   subroutine type_input_create(node, target, long_name, units, default, minimum, maximum, description, extra_options, method_off, method_constant, method_file, pchild, display, default_method)
   !! Configure an input from a settings node
   !!
   !! @todo
   !! Describe the methods (off, constant, file) and the defaults.
   !! @endtodo
      ! Arguments
      class (type_settings_node), intent(inout) :: node
         !! Settings node object

      class (type_input), target                :: target
         !! The input to configure
      character(len=*),           intent(in) :: long_name
         !! Long descriptive name of the variable
      character(len=*),           intent(in) :: units
         !! Physical units string
      real(rk),          optional,intent(in) :: default
         !! Default value
      real(rk),          optional,intent(in) :: minimum
         !! Minimum valid value
      real(rk),          optional,intent(in) :: maximum
         !! Maximum valid value
      character(len=*),  optional,intent(in) :: description
         !! Descriptive text
      type (type_option),optional,intent(in) :: extra_options(:)
         !! Additional method options
      integer,           optional,intent(in) :: method_off, method_constant, method_file
         !! Method ids used for off, constant value and file input
      class (type_gotm_settings), optional, pointer :: pchild
         !! The settings section created for the input (returned)
      integer,           optional,intent(in) :: display
         !! Display level of the setting
      integer,           optional,intent(in) :: default_method
         !! Method selector for default

      integer :: default_method_
      integer :: noptions
      type (type_option),allocatable :: options(:)
      real(rk)                            :: constant_value
      logical                             :: has_constant_value
      class (type_input_setting), pointer :: setting
      class(type_yaml_node),      pointer :: node2
      class(type_yaml_scalar),    pointer :: scalar
      type (type_yaml_error),     pointer :: yaml_error
      logical                             :: success
      character(len=:), allocatable       :: path

      select type (value => node%value)
      class is (type_input_setting)
         setting => value
      class default
         allocate(setting)
         call node%set_value(setting)
      end select

      setting%long_name = long_name
      if (units /= '') setting%long_name = setting%long_name // ' [' // units // ']'
      if (present(description)) setting%description = description
      if (present(display)) setting%display = display

      if (present(method_off)) target%method_off = method_off
      if (present(method_constant)) target%method_constant = method_constant
      if (present(method_file)) target%method_file = method_file

      default_method_ = method_unsupported
      has_constant_value = .false.
      if (present(default_method)) default_method_ = default_method
      if (associated(setting%backing_store_node)) then
         select type (yaml_node => setting%backing_store_node)
         class is (type_yaml_dictionary)
            setting%backing_store => yaml_node
         class is (type_yaml_scalar)
            if (target%method_constant == method_unsupported) then
               call setting%report_error(setting%get_path()//' must be a dictionary (constant values are not supported).')
               return
            end if
            constant_value = yaml_node%to_real(default, success)
            if (.not. success) then
               call setting%report_error(setting%get_path()//' is set to a single value "'//trim(yaml_node%string)//'" that cannot be interpreted as a real number.')
               return
            end if
            has_constant_value = .true.
         class is (type_yaml_null)
            call setting%report_error(setting%get_path()//' must be a constant or a dictionary with further information. It cannot be null.')
         class is (type_yaml_list)
            call setting%report_error(setting%get_path()//' must be a constant or a dictionary with further information. It cannot be a list.')
         end select
      end if

      ! Count allowed options
      noptions = 0
      if (target%method_off /= method_unsupported) noptions = noptions + 1
      if (target%method_constant /= method_unsupported) noptions = noptions + 1
      if (target%method_file /= method_unsupported) noptions = noptions + 1
      if (present(extra_options)) noptions = noptions + size(extra_options)

      ! Construct list of options
      allocate(options(noptions))
      noptions = 0
      if (target%method_off /= method_unsupported) then
         noptions = noptions + 1
         options(noptions) = option(target%method_off, 'off', 'off')
      end if
      if (target%method_constant /= method_unsupported) then
         noptions = noptions + 1
         options(noptions) = option(target%method_constant, 'constant', 'constant')
      end if
      if (target%method_file /= method_unsupported) then
         noptions = noptions + 1
         options(noptions) = option(target%method_file, 'from file', 'file')
      end if
      if (present(extra_options)) options(noptions + 1:) = extra_options
      if (default_method_ == method_unsupported) default_method_ = options(1)%value

      call setting%get(target%method, 'method', 'method', options=options, default=default_method_)
      if (target%method_constant /= method_unsupported) then
         call setting%get(target%constant_value, 'constant_value', 'value to use throughout the simulation', units=units, default=default, minimum=minimum, maximum=maximum)
         if (has_constant_value) then
            target%method = target%method_constant
            target%constant_value = constant_value
         end if
      end if
      if (target%method_file /= method_unsupported) then
         select type (target)
         class is (type_profile_input)
            call setting%get(target%path, 'file', 'path to file with series of profiles', default='')
         class default
            call setting%get(target%path, 'file', 'path to file with time series', default='')
         end select
         call setting%get(target%index, 'column', 'index of column to read from', default=1)
         call setting%get(target%scale_factor, 'scale_factor', 'scale factor to be applied to values read from file', '', default=1._rk, display=display_advanced)
         call setting%get(target%add_offset, 'offset', 'offset to be added to values read from file', units=units, default=0._rk, display=display_advanced)
         if (present(minimum)) target%minimum = minimum
         if (present(maximum)) target%maximum = maximum
      end if
      path = setting%get_path(include_file=.false.)
      if (len(path)-1 > len(target%name)) &
         error stop 'type_input_create: the yaml path of an input is longer than maxpathlen'
      target%name = path(2:len(path))
      if (present(pchild)) pchild => setting

   end subroutine type_input_create

end module