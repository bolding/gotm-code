#include"cppdefs.h"
   module gotm_capi
   !! C interface to GOTM for the Python front end
   !!
   !! A thin, C-callable layer over the GOTM driver (module `gotm`).
   !! It exposes the configuration (the command line options of the
   !! executable), initialisation, the stages of a time step and
   !! finalisation, plus access to every variable registered with the
   !! field manager. Arrays are returned as pointers into GOTM's own memory,
   !! so the Python side gets views, not copies.
   !!
   !! GOTM keeps its state in module variables: there is one model per
   !! process.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding
   use gotm_kinds, only: rk

   use, intrinsic :: iso_c_binding
   use time, only: MinN, MaxN, timestepkind, julianday, secondsofday, fsecondsofday
   use gotm
   use register_all_variables, only: fm
   use field_manager, only: type_field
   use input, only: external_file_input, external_input_hook, scalar_inputs, profile_inputs, &
                    type_scalar_input_node, type_profile_input_node
   use gotm_version, only: git_commit_id, git_branch_name
   use airsea_driver, only: fluxes_for_sst
   use meanflow, only: u, v
#ifdef _FABM_
   use fabm, only: fabm_finalize_library
   use fabm_driver, only: driver
#endif
   IMPLICIT NONE
   private

   type type_field_pointer
      type (type_field), pointer :: p => null()
   end type
   type (type_field_pointer), allocatable, save :: fields(:)

   abstract interface
      subroutine c_input_callback(jul, secs, nlev, z) bind(c)
         !! Interface of the input callback provided by the Python front end
         import c_int, c_ptr
         integer(c_int), value :: jul, secs, nlev
         type(c_ptr),    value :: z
      end subroutine
   end interface
   procedure(c_input_callback), pointer, save :: input_callback => null()

   ! Several columns (Python road): each column is allocated on its own, so that its
   ! address (which the modules' pointers use) never changes
   type type_column_pointer
      type (type_column), pointer :: p => null()
   end type
   type (type_column_pointer), allocatable, save :: columns(:)
   integer, save :: ncolumns = 0
   real(c_double), allocatable, target, save :: grid_buffer(:)

   contains

   subroutine c2f_string(cstr, n, fstr)
      !! Copy a C character array of length `n` to a Fortran string
      character(kind=c_char), intent(in)  :: cstr(*)
         !! C characters
      integer(c_int),         intent(in)  :: n
         !! Number of characters in `cstr`
      character(len=*),       intent(out) :: fstr
         !! Fortran string (blank-padded, truncated if too short)
      integer :: i
      fstr = ''
      do i = 1, min(int(n), len(fstr))
         fstr(i:i) = cstr(i)
      end do
   end subroutine

!-----------------------------------------------------------------------

   subroutine f2c_string(fstr, cstr, n)
      !! Copy a Fortran string to a null-terminated C character array of size `n`
      character(len=*),       intent(in)  :: fstr
         !! Fortran string (trailing blanks are dropped)
      character(kind=c_char), intent(out) :: cstr(*)
         !! C character array, null-terminated
      integer(c_int),         intent(in)  :: n
         !! Size of `cstr`, including the terminating null
      integer :: i, l
      l = min(len_trim(fstr), int(n) - 1)
      do i = 1, l
         cstr(i) = fstr(i:i)
      end do
      cstr(l + 1) = c_null_char
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_configure(yaml, nyaml, oid, noid, wyaml, nwyaml, detail, wschema, nwschema, &
                               list_variables, ignore_unknown, ext_input, ext_output) bind(c)
      !! Set the configuration: the same settings as the command line of the executable, plus
      !! the switches of the Python road (inputs read and output written by Python)
      character(kind=c_char), intent(in) :: yaml(*), oid(*), wyaml(*), wschema(*)
         !! Configuration file; output id; path to write the configuration to; path to write the schema to
      integer(c_int), value,  intent(in) :: nyaml, noid, nwyaml, nwschema, detail
         !! Lengths of these four strings; detail level of the written configuration
      integer(c_int), value,  intent(in) :: list_variables, ignore_unknown, ext_input, ext_output
         !! Non-zero: list the output variables; ignore unknown settings; inputs read by Python; output written by Python
      external_file_input = ext_input /= 0
      external_output = ext_output /= 0
      call c2f_string(yaml, nyaml, yaml_file)
      call c2f_string(oid, noid, output_id)
      call c2f_string(wyaml, nwyaml, write_yaml_path)
      call c2f_string(wschema, nwschema, write_schema_path)
      write_yaml_detail = detail
      list_fields = list_variables /= 0
      ignore_unknown_config = ignore_unknown /= 0
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_initialize() bind(c)
      !! Initialise GOTM and collect the registered output fields
      call initialize_gotm()
      call collect_fields()
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_time_range(first, last) bind(c)
      !! Return the first and last time step index of the simulation
      integer(c_int64_t), intent(out) :: first, last
         !! Index of the first and the last time step
      first = MinN
      last  = MaxN
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_get_time(jul, secs, fsecs) bind(c)
      !! Return the current model time
      integer(c_int), intent(out) :: jul, secs
         !! Julian day; seconds of the day
      real(c_double), intent(out) :: fsecs
         !! Seconds of the day, with fraction
      jul = julianday
      secs = secondsofday
      fsecs = fsecondsofday
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_start() bind(c)
      !! Start the time integration (the stages of integrate_gotm follow)
      call start_integration()
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_step_prepare(n) bind(c)
      !! Time step stage: update the model time and prepare step `n`
      integer(c_int64_t), value, intent(in) :: n
         !! Time step index
      call step_prepare(int(n, timestepkind))
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_step_surface() bind(c)
      !! Time step stage: air-sea interaction and surface forcing
      call step_surface()
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_step_meanflow() bind(c)
      !! Time step stage: mean flow equations
      call step_meanflow()
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_step_biogeochemistry(n) bind(c)
      !! Time step stage: biogeochemistry (FABM)
      integer(c_int64_t), value, intent(in) :: n
         !! Time step index
      call step_biogeochemistry(int(n, timestepkind))
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_step_turbulence() bind(c)
      !! Time step stage: turbulence closure
      call step_turbulence()
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_step_diagnostics() bind(c)
      !! Time step stage: diagnostics
      call step_diagnostics()
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_step_output(n) bind(c)
      !! Time step stage: output for step `n`
      integer(c_int64_t), value, intent(in) :: n
         !! Time step index
      call step_output(int(n, timestepkind))
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_finalize() bind(c)
      !! Finalise GOTM: close files and release memory. The FABM library stays
      !! initialised (it cannot be initialised twice), so another simulation can
      !! follow; call gotm_c_finalize_library at the end of the process.
      if (allocated(fields)) deallocate(fields)
      call finalize_gotm()
#ifdef _FABM_
      if (associated(driver)) deallocate(driver)
#endif
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_column_check(message, nstr) bind(c)
      !! After gotm_c_initialize: why the configuration cannot be one of several
      !! columns (an empty string if it can)
      character(kind=c_char), intent(out) :: message(*)
         !! The reason, or an empty string
      integer(c_int), value,  intent(in)  :: nstr
         !! Size of `message`
      call f2c_string(column_count_check(), message, nstr)
   end subroutine

!-----------------------------------------------------------------------

   function gotm_c_column_begin() result(icol) bind(c)
      !! Before gotm_c_initialize: create a new column and make it current, so that the
      !! initialisation sets it up. Returns the column number (1-based).
      integer(c_int) :: icol
      type (type_column_pointer), allocatable :: tmp(:)
      if (.not. allocated(columns)) allocate(columns(16))
      if (ncolumns == size(columns)) then
         allocate(tmp(2*size(columns)))
         tmp(1:ncolumns) = columns(1:ncolumns)
         call move_alloc(tmp, columns)
      end if
      ncolumns = ncolumns + 1
      allocate(columns(ncolumns)%p)
      call column_begin(columns(ncolumns)%p)
      icol = ncolumns
   end function

!-----------------------------------------------------------------------

   function gotm_c_column_capture() result(icol) bind(c)
      !! After gotm_c_column_begin and gotm_c_initialize: complete the column and
      !! prepare for the initialisation of the next one. Returns the column number.
      !! The views of the fields (gotm_c_field_info) taken before stay valid: they
      !! point into the column's memory.
      integer(c_int) :: icol
      if (allocated(fields)) deallocate(fields)
      call column_capture(columns(ncolumns)%p)
#ifdef _FABM_
      if (associated(driver)) deallocate(driver)
#endif
      icol = ncolumns
   end function

!-----------------------------------------------------------------------

   subroutine gotm_c_column_select(icol) bind(c)
      !! Make column `icol` (1-based) current: the stages work on it
      integer(c_int), value, intent(in) :: icol
         !! Column number (1-based)
      call column_select(columns(icol)%p)
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_columns_free() bind(c)
      !! Release all columns (the end of a run with several columns)
      integer :: i
      do i = 1, ncolumns
         call column_free(columns(i)%p)
         deallocate(columns(i)%p)
      end do
      ncolumns = 0
      if (allocated(columns)) deallocate(columns)
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_fluxes_for_sst(sst, fluxes) bind(c)
      !! The bulk fluxes for sea surface temperature `sst` (degC) and the current inputs,
      !! without changing the model state (see fluxes_for_sst in airsea.F90). `fluxes`:
      !! sensible, latent, net longwave (W/m^2), taux, tauy (Pa), evaporation (m/s).
      real(c_double), value, intent(in) :: sst
         !! Sea surface temperature (degC)
      real(c_double), intent(out) :: fluxes(6)
         !! Sensible, latent, net longwave (W/m^2), taux, tauy (Pa), evaporation (m/s)
      real(rk) :: f(6)
      call fluxes_for_sst(real(sst, kind(f)), u(ubound(u, 1)), v(ubound(v, 1)), julianday, secondsofday, &
                          f(1), f(2), f(3), f(4), f(5), f(6))
      fluxes = f
   end subroutine

!-----------------------------------------------------------------------

   subroutine collect_fields()
      !! Collect all scalar and profile fields registered with the field manager
      type (type_field), pointer :: field
      integer :: ibin, n
      n = 0
      do ibin = 1, size(fm%field_table)
         field => fm%field_table(ibin)%first_field
         do while (associated(field))
            if (associated(field%data%p0d) .or. associated(field%data%p1d)) n = n + 1
            field => field%next
         end do
      end do
      if (allocated(fields)) deallocate(fields)
      allocate(fields(n))
      n = 0
      do ibin = 1, size(fm%field_table)
         field => fm%field_table(ibin)%first_field
         do while (associated(field))
            if (associated(field%data%p0d) .or. associated(field%data%p1d)) then
               n = n + 1
               fields(n)%p => field
            end if
            field => field%next
         end do
      end do
   end subroutine

!-----------------------------------------------------------------------

   function gotm_c_field_count() result(n) bind(c)
      !! Return the number of collected fields
      integer(c_int) :: n
      n = 0
      if (allocated(fields)) n = size(fields)
   end function

!-----------------------------------------------------------------------

   subroutine gotm_c_field_info(i, name, units, long_name, nstr, ndim, length, ptr) bind(c)
      !! Metadata and data pointer of field `i` (1-based)
      !!
      !! `ndim` is 0 (scalar) or 1 (profile); `length` is the number of values.
      integer(c_int), value,  intent(in)  :: i, nstr
         !! Field number (1-based); size of the strings
      character(kind=c_char), intent(out) :: name(*), units(*), long_name(*)
         !! Name, units and long name
      integer(c_int),         intent(out) :: ndim, length
         !! 0 for a scalar, 1 for a profile; number of values
      type(c_ptr),            intent(out) :: ptr
         !! Address of the first value
      type (type_field), pointer :: field
      field => fields(i)%p
      call f2c_string(field%name, name, nstr)
      call f2c_string(field%units, units, nstr)
      call f2c_string(field%long_name, long_name, nstr)
      if (associated(field%data%p0d)) then
         ndim = 0
         length = 1
         ptr = c_loc(field%data%p0d)
      else
         ndim = 1
         length = size(field%data%p1d)
         ptr = c_loc(field%data%p1d(lbound(field%data%p1d, 1)))
      end if
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_version(commit, branch, nstr) bind(c)
      !! Return the git commit id and branch name of the GOTM build
      integer(c_int), value,  intent(in)  :: nstr
         !! Size of the strings
      character(kind=c_char), intent(out) :: commit(*), branch(*)
         !! Git commit id; branch name
      call f2c_string(git_commit_id, commit, nstr)
      call f2c_string(git_branch_name, branch, nstr)
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_build_type(build, nstr) bind(c)
      !! Return the build type of the GOTM library (CMAKE_BUILD_TYPE: Release, Debug, ...)
      use gotm_compilation, only: build_type
      integer(c_int), value,  intent(in)  :: nstr
         !! Size of the string
      character(kind=c_char), intent(out) :: build(*)
         !! Build type
      call f2c_string(build_type, build, nstr)
   end subroutine

!-----------------------------------------------------------------------

   function gotm_c_features() result(flags) bind(c)
      !! Bit flags of the optional components compiled in
      !!
      !! 1 = FABM, 2 = CVMix, 4 = STIM (ice), 8 = seagrass
      integer(c_int) :: flags
      flags = 0
#ifdef _FABM_
      flags = ior(flags, 1)
#endif
#ifdef _CVMIX_
      flags = ior(flags, 2)
#endif
#ifdef _ICE_
      flags = ior(flags, 4)
#endif
#ifdef _SEAGRASS_
      flags = ior(flags, 8)
#endif
   end function


!-----------------------------------------------------------------------
!  Python road: field metadata, inputs and the input callback

   subroutine gotm_c_field_meta(i, standard_name, category, dimension, nstr, output_level) bind(c)
      !! Further metadata of field `i` (1-based): standard name, category path,
      !! vertical dimension ("z", "zi" or "" for scalars) and output level
      integer(c_int), value,  intent(in)  :: i, nstr
         !! Field number (1-based); size of the strings
      character(kind=c_char), intent(out) :: standard_name(*), category(*), dimension(*)
         !! Standard name; category path; vertical dimension
      integer(c_int),         intent(out) :: output_level
         !! Output level of the field
      type (type_field), pointer :: field
      integer :: j
      character(len=64) :: dim
      field => fields(i)%p
      call f2c_string(field%standard_name, standard_name, nstr)
      if (associated(field%category)) then
         call f2c_string(field%category%get_path(), category, nstr)
      else
         call f2c_string('', category, nstr)
      end if
      dim = ''
      if (allocated(field%dimensions)) then
         do j = 1, size(field%dimensions)
            if (associated(field%dimensions(j)%p)) then
               if (field%dimensions(j)%p%name == 'z' .or. field%dimensions(j)%p%name == 'zi') &
                  dim = field%dimensions(j)%p%name
            end if
         end do
      end if
      call f2c_string(dim, dimension, nstr)
      output_level = field%output_level
   end subroutine

!-----------------------------------------------------------------------

   function gotm_c_input_count() result(n) bind(c)
      !! Number of registered inputs (scalar inputs first, then profile inputs)
      integer(c_int) :: n
      type (type_scalar_input_node),  pointer :: snode
      type (type_profile_input_node), pointer :: pnode
      n = 0
      snode => scalar_inputs%first
      do while (associated(snode))
         n = n + 1
         snode => snode%next
      end do
      pnode => profile_inputs%first
      do while (associated(pnode))
         n = n + 1
         pnode => pnode%next
      end do
   end function

!-----------------------------------------------------------------------

   subroutine gotm_c_input_info(i, name, path, nstr, kind, method, index, scale_factor, add_offset, &
                                minimum, maximum, ptr, length) bind(c)
      !! Input `i` (1-based): kind 0 = scalar (`ptr` points to its value), 1 = profile
      !! (`ptr` points to data(0:nlev), `length` values); method 0 = constant, 2 = file
      integer(c_int), value,  intent(in)  :: i, nstr
         !! Input number (1-based); size of the strings
      character(kind=c_char), intent(out) :: name(*), path(*)
         !! Name; path of the input file
      integer(c_int),         intent(out) :: kind, method, index, length
         !! 0 scalar, 1 profile; input method; column in the file; number of values
      real(c_double),         intent(out) :: scale_factor, add_offset, minimum, maximum
         !! Scale factor and offset of the values read; valid range
      type(c_ptr),            intent(out) :: ptr
         !! Address of the value (scalar) or of data(0) (profile)
      type (type_scalar_input_node),  pointer :: snode
      type (type_profile_input_node), pointer :: pnode
      integer :: n
      n = 0
      snode => scalar_inputs%first
      do while (associated(snode))
         n = n + 1
         if (n == i) then
            call f2c_string(snode%p%name, name, nstr)
            call f2c_string(snode%p%path, path, nstr)
            kind = 0
            method = snode%p%method
            index = snode%p%index
            scale_factor = snode%p%scale_factor
            add_offset = snode%p%add_offset
            minimum = snode%p%minimum
            maximum = snode%p%maximum
            ptr = c_loc(snode%p%value)
            length = 1
            return
         end if
         snode => snode%next
      end do
      pnode => profile_inputs%first
      do while (associated(pnode))
         n = n + 1
         if (n == i) then
            call f2c_string(pnode%p%name, name, nstr)
            call f2c_string(pnode%p%path, path, nstr)
            kind = 1
            method = pnode%p%method
            index = pnode%p%index
            scale_factor = pnode%p%scale_factor
            add_offset = pnode%p%add_offset
            minimum = pnode%p%minimum
            maximum = pnode%p%maximum
            ptr = c_loc(pnode%p%data(lbound(pnode%p%data, 1)))
            length = size(pnode%p%data)
            return
         end if
         pnode => pnode%next
      end do
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_finalize_library() bind(c)
      !! Final clean-up at the end of the process (FABM library), as the executable
      !! does after its run
#ifdef _FABM_
      call fabm_finalize_library()
#endif
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_set_input_callback(f) bind(c)
      !! Register the function that provides the external inputs (`c_null_funptr` to remove)
      type(c_funptr), value :: f
         !! The C function, or `c_null_funptr`
      if (c_associated(f)) then
         call c_f_procpointer(f, input_callback)
         external_input_hook => call_input_callback
      else
         input_callback => null()
         external_input_hook => null()
      end if
   end subroutine

!-----------------------------------------------------------------------

   subroutine call_input_callback(jul, secs, nlev, z)
      !! Adapter between `external_input_hook` (called by `do_input`) and the C callback
      integer,  intent(in) :: jul, secs, nlev
         !! Julian day; seconds of the day; number of layers (-1 when do_input was called without a grid)
      real(rk), intent(in) :: z(:)
         !! Vertical grid passed to do_input (empty without a grid)
      if (nlev < 0) then
         call input_callback(int(jul, c_int), int(secs, c_int), -1_c_int, c_null_ptr)
         return
      end if
      if (.not. allocated(grid_buffer)) allocate(grid_buffer(size(z)))
      if (size(grid_buffer) /= size(z)) then
         deallocate(grid_buffer)
         allocate(grid_buffer(size(z)))
      end if
      grid_buffer = z
      call input_callback(int(jul, c_int), int(secs, c_int), int(nlev, c_int), c_loc(grid_buffer))
   end subroutine

   end module gotm_capi
! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
