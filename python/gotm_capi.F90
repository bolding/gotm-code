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

   use, intrinsic :: iso_c_binding
   use time, only: MinN, MaxN, timestepkind, julianday, secondsofday, fsecondsofday
   use gotm
   use register_all_variables, only: fm
   use field_manager, only: type_field
   use gotm_version, only: git_commit_id, git_branch_name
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

   contains

   subroutine c2f_string(cstr, n, fstr)
      !! Copy a C character array of length `n` to a Fortran string
      character(kind=c_char), intent(in)  :: cstr(*)
      integer(c_int),         intent(in)  :: n
      character(len=*),       intent(out) :: fstr
      integer :: i
      fstr = ''
      do i = 1, min(int(n), len(fstr))
         fstr(i:i) = cstr(i)
      end do
   end subroutine

   subroutine f2c_string(fstr, cstr, n)
      !! Copy a Fortran string to a null-terminated C character array of size `n`
      character(len=*),       intent(in)  :: fstr
      character(kind=c_char), intent(out) :: cstr(*)
      integer(c_int),         intent(in)  :: n
      integer :: i, l
      l = min(len_trim(fstr), int(n) - 1)
      do i = 1, l
         cstr(i) = fstr(i:i)
      end do
      cstr(l + 1) = c_null_char
   end subroutine

   subroutine gotm_c_configure(yaml, nyaml, oid, noid, wyaml, nwyaml, detail, wschema, nwschema, &
                               list_variables, ignore_unknown) bind(c)
      !! Configuration: the same settings as the command line of the executable
      character(kind=c_char), intent(in) :: yaml(*), oid(*), wyaml(*), wschema(*)
      integer(c_int), value,  intent(in) :: nyaml, noid, nwyaml, nwschema, detail
      integer(c_int), value,  intent(in) :: list_variables, ignore_unknown
      call c2f_string(yaml, nyaml, yaml_file)
      call c2f_string(oid, noid, output_id)
      call c2f_string(wyaml, nwyaml, write_yaml_path)
      call c2f_string(wschema, nwschema, write_schema_path)
      write_yaml_detail = detail
      list_fields = list_variables /= 0
      ignore_unknown_config = ignore_unknown /= 0
   end subroutine

   subroutine gotm_c_initialize() bind(c)
      !! Initialise GOTM and collect the registered output fields
      call initialize_gotm()
      call collect_fields()
   end subroutine

   subroutine gotm_c_time_range(first, last) bind(c)
      !! Return the first and last time step index of the simulation
      integer(c_int64_t), intent(out) :: first, last
      first = MinN
      last  = MaxN
   end subroutine

   subroutine gotm_c_get_time(jul, secs, fsecs) bind(c)
      !! Return the current model time
      integer(c_int), intent(out) :: jul, secs
      real(c_double), intent(out) :: fsecs
      jul = julianday
      secs = secondsofday
      fsecs = fsecondsofday
   end subroutine

   subroutine gotm_c_start() bind(c)
      !! Start the time integration (the stages of integrate_gotm follow)
      call start_integration()
   end subroutine

   subroutine gotm_c_step_prepare(n) bind(c)
      !! Time step stage: update the model time and prepare step `n`
      integer(c_int64_t), value, intent(in) :: n
      call step_prepare(int(n, timestepkind))
   end subroutine

   subroutine gotm_c_step_surface() bind(c)
      !! Time step stage: air-sea interaction and surface forcing
      call step_surface()
   end subroutine

   subroutine gotm_c_step_meanflow() bind(c)
      !! Time step stage: mean flow equations
      call step_meanflow()
   end subroutine

   subroutine gotm_c_step_biogeochemistry(n) bind(c)
      !! Time step stage: biogeochemistry (FABM)
      integer(c_int64_t), value, intent(in) :: n
      call step_biogeochemistry(int(n, timestepkind))
   end subroutine

   subroutine gotm_c_step_turbulence() bind(c)
      !! Time step stage: turbulence closure
      call step_turbulence()
   end subroutine

   subroutine gotm_c_step_diagnostics() bind(c)
      !! Time step stage: diagnostics
      call step_diagnostics()
   end subroutine

   subroutine gotm_c_step_output(n) bind(c)
      !! Time step stage: output for step `n`
      integer(c_int64_t), value, intent(in) :: n
      call step_output(int(n, timestepkind))
   end subroutine

   subroutine gotm_c_finalize() bind(c)
      !! Finalise GOTM (and FABM) and release the field list
      if (allocated(fields)) deallocate(fields)
      call finalize_gotm()
#ifdef _FABM_
      call fabm_finalize_library()
      if (associated(driver)) deallocate(driver)
#endif
   end subroutine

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

   function gotm_c_field_count() result(n) bind(c)
      !! Return the number of collected fields
      integer(c_int) :: n
      n = 0
      if (allocated(fields)) n = size(fields)
   end function

   subroutine gotm_c_field_info(i, name, units, long_name, nstr, ndim, length, ptr) bind(c)
      !! Metadata and data pointer of field `i` (1-based)
      !!
      !! `ndim` is 0 (scalar) or 1 (profile); `length` is the number of values.
      integer(c_int), value,  intent(in)  :: i, nstr
      character(kind=c_char), intent(out) :: name(*), units(*), long_name(*)
      integer(c_int),         intent(out) :: ndim, length
      type(c_ptr),            intent(out) :: ptr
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

   subroutine gotm_c_version(commit, branch, nstr) bind(c)
      !! Return the git commit id and branch name of the GOTM build
      integer(c_int), value,  intent(in)  :: nstr
      character(kind=c_char), intent(out) :: commit(*), branch(*)
      call f2c_string(git_commit_id, commit, nstr)
      call f2c_string(git_branch_name, branch, nstr)
   end subroutine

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

   end module gotm_capi
! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
