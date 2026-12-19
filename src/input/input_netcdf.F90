#include "cppdefs.h"
   module input_netcdf
   !! input_netcdf
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding and Jorn Bruggeman
   use gotm_kinds, only: rk
   use time, only: julianday, secondsofday
   use time, only: read_time_string, write_time_string
#ifdef NETCDF_FMT
   use netcdf

   implicit none

   private
   public open_restart, close_restart, check_restart_time, read_restart_data

!  PRIVATE TYPES
   integer,parameter,public :: maxpathlen=256

!  Information on an observed variable

!  PRIVATE DATA MEMBERS
!  Pointers to first files with observed profiles and observed scalars.
!
!  PRIVATE PARAMETERS
   integer                     :: ncid=-1
!

   contains

   subroutine init_input_netcdf(n)
   !! Initialise the NetCDF input module
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding and Jorn Bruggeman

   ! Arguments
   integer,intent(in),optional :: n
      !! Size or count
!
   LEVEL1 'init_input'

   LEVEL1 'done'

   end subroutine init_input_netcdf

!-----------------------------------------------------------------------

   subroutine open_restart(fn)
   !! Open the NetCDF restart file
   !! ### Authors
   !! - Original author(s): Karsten Bolding and Jorn Bruggeman

   ! Arguments
   character(len=*), intent(in) :: fn
      !! File name
   integer                   :: ierr
   ierr = nf90_open(trim(fn) // '.nc',NF90_NOWRITE,ncid)
   if (ierr /= NF90_NOERR) call handle_err(ierr)

   end subroutine open_restart

!-----------------------------------------------------------------------

   subroutine close_restart()
   !! Close the NetCDF restart file
   !! ### Authors
   !! - Original author(s): Karsten Bolding and Jorn Bruggeman

   integer                   :: ierr
   ierr = nf90_close(ncid)
   if (ierr /= NF90_NOERR) call handle_err(ierr)

   end subroutine close_restart

!-----------------------------------------------------------------------

   subroutine check_restart_time(var_name)
   !! Check that the time in the restart file matches the start time
   !! ### Authors
   !! - Original author(s): Karsten Bolding and Jorn Bruggeman

   ! Arguments
   character(len=*), intent(in) :: var_name
      !! Variable name string
   integer                   :: ierr, id
   integer                   :: jd,secs
   character(len=256)        :: units,timestr_out
   ierr = nf90_inq_varid(ncid, trim(var_name), id)
   if (ierr /= NF90_NOERR) then
      FATAL 'Could not find time-variable in restart file'
      error stop 'restart_file()'
   else
      ierr = nf90_get_att(ncid, id, 'units', units)
      call read_time_string(trim(units(15:)),jd,secs)
   end if

   if (jd .ne. julianday .or. secs .ne. secondsofday) then
      FATAL 'start time given in gotm.yaml does not match time'
      FATAL 'read from restart file'
      FATAL 'from gotm.yaml: ',julianday,secondsofday
      call write_time_string(julianday,secondsofday,timestr_out)
      LEVEL3 trim(timestr_out)
      FATAL 'from hotstart: ',jd,secs
      call write_time_string(jd,secs,timestr_out)
      LEVEL3 trim(timestr_out)
      error stop 'restart_file()'
   else
      call write_time_string(jd,secs,timestr_out)
      LEVEL2 'restart time ',trim(timestr_out)
   end if
   return

   end subroutine check_restart_time

!-----------------------------------------------------------------------

   subroutine read_restart_data(var_name,allow_missing_variable,data_0d,data_1d)
   !! Read a scalar or profile variable from the restart file
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding and Jorn Bruggeman

   ! Arguments
   character(len=*), intent(in) :: var_name
      !! Variable name string
   logical                             :: allow_missing_variable
      !! Whether a missing variable is skipped with a message (otherwise an error)
   real(rk), optional                  :: data_0d
      !! Scalar to read into
   real(rk), optional                  :: data_1d(:)
      !! Profile to read into
   integer                   :: ierr, id
   integer                   :: start(4), edges(4)
   ierr = nf90_inq_varid(ncid, trim(var_name), id)
   if (ierr /= NF90_NOERR) then
      if (.not. allow_missing_variable) then
         call handle_err(ierr,var_name)
      else
         LEVEL2 'variable ',trim(var_name),' not found - continuing'
         return
      end if
   end if

   if (present(data_0d)) then
      ierr = nf90_get_var(ncid, id, data_0d)
      if (ierr /= NF90_NOERR) then
         call handle_err(ierr)
      end if
   end if

   if (present(data_1d)) then
      start = 1 ; edges = 1; edges(3) = size(data_1d)
      ierr = nf90_get_var(ncid,id,data_1d,start,edges)
      if (ierr /= NF90_NOERR) then
         call handle_err(ierr)
      end if
   end if

   end subroutine read_restart_data

!-----------------------------------------------------------------------

   subroutine handle_err(ierr,msg)
   !! Report a NetCDF error while reading the restart file and stop
   ! Arguments
   integer, intent(in) :: ierr
      !! Error code (0 = success)

   character(len=*), optional :: msg
      !! Additional text, e.g. the variable name
   LEVEL2 'read_restart_data(): error'
   if (present(msg)) then
      LEVEL3 trim(nf90_strerror(ierr)),' - ',trim(msg)
   else
      LEVEL3 trim(nf90_strerror(ierr))
   end if
   error stop
   end subroutine handle_err

#endif
   end module input_netcdf

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org

