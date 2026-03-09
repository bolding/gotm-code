#include "cppdefs.h"
   MODULE time
   !! time --- keep control of time
   !!
   !! This module provides a number of routines/functions and variables
   !! related to the mode time in GOTM.
   !! The basic concept used in this module is that time is expressed
   !! as two integers --- one is the true Julian day and the other is
   !! seconds since midnight. All calculations with time then become
   !! very simple operations on integers.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   private
   public                              :: init_time, calendar_date
   public                              :: julian_day, update_time
   public                              :: read_time_string
   public                              :: write_time_string
   public                              :: time_diff
   public                              :: sunrise_sunset
   public                              :: in_time_interval
#ifdef _PRINTSTATE_
   public                              :: print_state_time
#endif
   character(len=19), public           :: timestr
   character(len=19), public           :: start
   character(len=19), public           :: stop
   REALTYPE,          public           :: timestep
   REALTYPE,          public           :: fsecs,simtime,fsecondsofday
   integer,target,    public           :: julianday,secondsofday
   integer,target,    public           :: yearday
   integer,           public           :: timefmt
   integer,parameter, public           :: timestepkind = selected_int_kind(12)
   integer(kind=timestepkind), public  :: MinN,MaxN
   integer, public                     :: jul1,secs1
   integer, public                     :: jul2,secs2
!
! !PRIVATE DATA MEMBERS:
   logical                   :: HasRealTime
   integer                   :: jul0,secs0
!
!
   contains

   subroutine init_time(MinN,MaxN)
   !! Initialise the time system
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   ! Arguments
   integer(kind=timestepkind), intent(inout) :: MinN,MaxN
      !! `MinN`: Input/output argument `MinN`; `MaxN`: Input/output argument `MaxN`
!
   integer(kind=timestepkind) :: nsecs
   integer                    :: ndays
!  Read time specific things from the gotm.yaml
   LEVEL1 'init_time'
!  Calculate MaxN -> MinN is 1 if not changed by HotStart

!------------------------------------------------------------------------
   MinN = 1
   LEVEL2 'Time step:      ',timestep,' seconds'
   LEVEL2 'Time format:    ',timefmt
   select case (timefmt)
      case (1)
         HasRealTime=.false.
         LEVEL2 '# of timesteps: ',MaxN
         start='2000-01-01 00:00:00'
         call read_time_string(start,jul1,secs1)
         LEVEL2 'Fake start:     ',start
      case (2)
         HasRealTime=.true.
         LEVEL2 'Start:          ',start
         LEVEL2 'Stop:           ',stop
         call read_time_string(start,jul1,secs1)
         call read_time_string(stop,jul2,secs2)

         nsecs = time_diff(jul2,secs2,jul1,secs1)
         MaxN  = nint(nsecs/timestep,kind=timestepkind)

         ndays = nsecs/86400
         nsecs = nsecs - 86400*ndays
         STDERR '        ==> ',ndays,' day(s) and ',nsecs,' seconds ==> ',MaxN,' micro time steps'
      case (3)
         HasRealTime=.true.
         LEVEL2 'Start:          ',start
         LEVEL2 '# of timesteps: ',MaxN

         call read_time_string(start,jul1,secs1)

         nsecs = nint(MaxN*timestep,kind=timestepkind) + secs1
         ndays = nsecs/86400
         jul2  = jul1 + ndays
         secs2 = mod(nsecs,86400_timestepkind)

         call write_time_string(jul2,secs2,stop)
         LEVEL2 'Stop:           ',stop
      case default
         STDERR 'Fatal error: A non valid input format has been chosen'
         stop 'init_time'
   end select

   jul0  = jul1
   secs0 = secs1

   call update_time(0_timestepkind)

   simtime = timestep*(MaxN-MinN+1)

   return
   end subroutine init_time

   subroutine calendar_date(julian,yyyy,mm,dd)
   !! Convert true Julian day to calendar date
   !!
   !! Converts a Julian day to a calendar date --- year, month and day.
   !! Based on a similar routine in \emph{Numerical Recipes}.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   integer                             :: julian
   integer                             :: yyyy,mm,dd
!
   integer, parameter        :: IGREG=2299161
   integer                   :: ja,jb,jc,jd,je
   REAL                      :: x

!------------------------------------------------------------------------
   if(julian .ge. IGREG ) then
      x = ((julian-1867216)-0.25)/36524.25
      ja = julian+1+int(x)-int(0.25*x)
   else
      ja = julian
   end if

   jb = ja+1524
   jc = int(6680 + ((jb-2439870)-122.1)/365.25)
   jd = int(365*jc+(0.25*jc))
   je = int((jb-jd)/30.6001)

   dd = jb-jd-int(30.6001*je)
   mm = je-1
   if (mm .gt. 12) mm = mm-12
   yyyy = jc - 4715
   if (mm .gt. 2) yyyy = yyyy-1
   if (yyyy .le. 0) yyyy = yyyy-1

   return
   end subroutine calendar_date

   subroutine julian_day(yyyy,mm,dd,julian)
   !! Convert a calendar date to true Julian day
   !!
   !! Converts a calendar date to a Julian day.
   !! Based on a similar routine in \emph{Numerical Recipes}.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   integer                             :: yyyy,mm,dd
   integer                             :: julian
!
   integer, PARAMETER        :: IGREG=15+31*(10+12*1582)
   integer                   :: ja,jy,jm

!------------------------------------------------------------------------
   jy = yyyy
   if(jy .lt. 0) jy = jy+1
   if (mm .gt. 2) then
      jm = mm+1
   else
      jy = jy-1
      jm = mm+13
   end if
   julian = int(floor(365.25*jy)+floor(30.6001*jm)+dd+1720995)
   if (dd+31*(mm+12*yyyy) .ge. IGREG) then
      ja = int(0.01*jy)
      julian = julian+2-ja+int(0.25*ja)
   end if

   return
   end subroutine julian_day

   subroutine update_time(n)
   !! Keep track of time (Julian days and seconds)
   !!
   !! Based on a starting time this routine calculates the actual time
   !! in a model integration using the number of time steps, `n`,
   !! and the size of the time step, `timestep`. More public variables
   !! can be updated here if necessary.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   ! Arguments
   integer(kind=timestepkind), intent(in) :: n
      !! Size or count
!
   integer(kind=timestepkind) :: nsecs
   integer                    :: yyyy,mm,dd,jd_firstjan

!------------------------------------------------------------------------
   nsecs = nint(n*timestep,kind=timestepkind) + secs0
   fsecs = n*timestep + secs0
   julianday    = jul0 + nsecs/86400
   secondsofday = mod(nsecs,86400_timestepkind)
   fsecondsofday = mod(fsecs,real(86400,kind(_ONE_)))

   call calendar_date(julianday,yyyy,mm,dd)
   call julian_day(yyyy,1,1,jd_firstjan)
   yearday = julianday-jd_firstjan+1

   return
   end subroutine update_time

   subroutine read_time_string(timestr,jul,secs)
   !! Convert a time string to Julian day and seconds
   !!
   !! Converts a time string to the true Julian day and seconds of that day.
   !! The format of the time string must be: `yyyy-mm-dd hh:hh:ss `.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   character(len=19)                   :: timestr
   ! Arguments
   integer, intent(out) :: jul
      !! Julian day
   integer, intent(out) :: secs
      !! Seconds of day
!
   character                 :: c1,c2,c3,c4
   integer                   :: yy,mm,dd,hh,min,ss

!------------------------------------------------------------------------
   read(timestr,'(i4,a1,i2,a1,i2,1x,i2,a1,i2,a1,i2)')  &
                          yy,c1,mm,c2,dd,hh,c3,min,c4,ss
   call julian_day(yy,mm,dd,jul)
   secs = 3600*hh + 60*min + ss

   return
   end subroutine read_time_string

   subroutine write_time_string(jul,secs,timestr)
   !! Convert Julian day and seconds into a time string
   !!
   !! Formats Julian day and seconds of that day to a nice looking
   !! character string.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: jul
      !! Julian day
   integer, intent(in) :: secs
      !! Seconds of day
   character(len=19)                   :: timestr
!
   integer                   :: ss,min,hh,dd,mm,yy

!------------------------------------------------------------------------
   hh   = secs/3600
   min  = (secs-hh*3600)/60
   ss   = secs - 3600*hh - 60*min

   call calendar_date(jul,yy,mm,dd)

   write(timestr,'(i4.4,a1,i2.2,a1,i2.2,1x,i2.2,a1,i2.2,a1,i2.2)')  &
                        yy,'-',mm,'-',dd,hh,':',min,':',ss

   return
   end subroutine write_time_string

   REALTYPE FUNCTION time_diff(jul1,secs1,jul2,secs2)
   !! Return the time difference in seconds
   !!
   !! This functions returns the time difference between two
   !! dates in seconds. The dates are given as Julian day and seconds
   !! of that day.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   integer, intent(in) :: jul1
      !! Julian day number (start)
   integer, intent(in) :: secs1
      !! Seconds of day (start)
   integer, intent(in) :: jul2
      !! Julian day number (end)
   integer, intent(in) :: secs2
      !! Seconds of day (end)
   time_diff = 86400.0d0 *(jul1-jul2) + _ONE_*(secs1-secs2)

   return
   end function  time_diff

   subroutine sunrise_sunset(latitude,declination,sunrise,sunset)
   !! Return the times of sunrise and sunset
   !!
   !! This functions returns the time difference between two
   !! dates in seconds. The dates are given as Julian day and seconds
   !! of that day.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   ! Arguments
   REALTYPE, intent(in) :: latitude,declination
      !! `latitude`; `declination`
   REALTYPE, intent(out) :: sunrise,sunset
      !! `sunrise`; `sunset`
   REALTYPE                  :: omega,hour

!------------------------------------------------------------------------
   omega = acos(-tan(latitude*3.141516/180.)*tan(declination*3.141516/180.))
   hour  = omega*180/3.141516/15.
   sunrise = 12. - hour
   sunset  = 12. + hour
   return
   end subroutine  sunrise_sunset

   logical function in_time_interval(j1,s1,j,s,j2,s2)
   !! in_interval()
   !!
   !! ### Authors
   !! - 22Nov Author name Initial code
   integer, intent(in) :: j1
      !! Julian day (start)
   integer, intent(in) :: s1
      !! Seconds (start)
   integer, intent(in) :: j
      !! Julian day
   integer, intent(in) :: s
      !! Absolute salinity (g/kg)
   integer, intent(in) :: j2
      !! Julian day (end)
   integer, intent(in) :: s2
      !! Seconds (end)
   logical         :: before,after

   before = (j .lt. j1) .or. ( j .eq. j1 .and. (s .lt. s1) )
   after  = (j .gt. j2) .or. ( j .eq. j2 .and. (s .gt. s2) )

   in_time_interval = ( .not. before ) .and. ( .not. after )
   return
   end function in_time_interval


#ifdef _PRINTSTATE_
   subroutine print_state_time()
   !! Print the current state of the time module.
   !!
   !! This routine writes the value of all module-level variables to screen.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   IMPLICIT NONE

   LEVEL1 'State of time module:'
   LEVEL2 'timestr',timestr
   LEVEL2 'start',start
   LEVEL2 'stop',stop
   LEVEL2 'timestep',timestep
   LEVEL2 'fsecs,simtime',fsecs,simtime
   LEVEL2 'julianday,secondsofday',julianday,secondsofday
   LEVEL2 'yearday',yearday
   LEVEL2 'timefmt',timefmt
   LEVEL2 'MinN,MaxN',MinN,MaxN
   LEVEL2 'HasRealTime',HasRealTime
   LEVEL2 'jul0,secs0',jul0,secs0

   end subroutine print_state_time
#endif


   end module time

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
