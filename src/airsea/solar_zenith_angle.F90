#include "cppdefs.h"
   real(rk) function solar_zenith_angle(yday,hh,dlon,dlat)
   !! Calculate the solar zenith angle
   !!
   !! This subroutine calculates the solar zenith angle as being used both
   !! in albedo_water() and shortwave_radiation(). The result is in degrees.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding
   use gotm_kinds, only: rk

   IMPLICIT NONE

   integer, intent(in) :: yday
      !! Year day (1–365/366)
   real(rk), intent(in) :: hh
      !! Hour (0–23)
   real(rk), intent(in) :: dlon,dlat
      !! Longitude and latitude (degrees)
   real(rk), parameter       :: pi=3.14159265358979323846_rk
   real(rk), parameter       :: deg2rad=pi/180._rk
   real(rk), parameter       :: rad2deg=180._rk/pi
   real(rk)                  :: rlon,rlat
   real(rk)                  :: yrdays
   real(rk)                  :: th0,th02,th03,sundec
   real(rk)                  :: thsun,coszen
!  from now on everything in radians
   rlon = deg2rad*dlon
   rlat = deg2rad*dlat

   yrdays=365.25_rk

   th0 = 2._rk*pi*yday/yrdays
   th02 = 2._rk*th0
   th03 = 3._rk*th0
!  sun declination :
   sundec = 0.006918_rk - 0.399912_rk*cos(th0) + 0.070257_rk*sin(th0)         &
           - 0.006758_rk*cos(th02) + 0.000907_rk*sin(th02)                 &
           - 0.002697_rk*cos(th03) + 0.001480_rk*sin(th03)
!  sun hour angle :
   thsun = (hh-12._rk)*15._rk*deg2rad + rlon

!  cosine of the solar zenith angle :
   coszen =sin(rlat)*sin(sundec)+cos(rlat)*cos(sundec)*cos(thsun)
   if (coszen .lt. 0._rk) coszen = 0._rk

   solar_zenith_angle = rad2deg*acos(coszen)

   return
   end function solar_zenith_angle

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
