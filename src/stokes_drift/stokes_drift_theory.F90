#include"cppdefs.h"
   subroutine stokes_drift_theory(nlev,z,zi,u10,v10,gravity)
   !! Stokes drift profile from surface wind (theory-wave approximation)
   !!
   !! Calculate the Stokes drift profile from surface wind using the 'theory-wave'
   !! approximation described in Li et al., 2017.
   !!
   !! ### Authors
   !! - Original author(s): Qing Li
   use gotm_kinds, only: rk

   use stokes_drift, only:   usprof, vsprof
   use stokes_drift, only:   us0, vs0, ds

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: z(0:nlev)
      !! Height of layer centres above bottom (m)
   real(rk), intent(in) :: zi(0:nlev)
      !! Height of layer interfaces above bottom (m)
   real(rk), intent(in) :: u10
      !! x-component of wind speed at 10 m height (m/s)
   real(rk), intent(in) :: v10
      !! y-component of wind speed at 10 m height (m/s)
   real(rk), intent(in) :: gravity
      !! Gravitational acceleration (m/s^2)
!
   ! ratio of surface Stokes drift to U10
   real(rk), parameter :: us0_to_u10 = 0.0162_rk

   integer :: k
   real(rk) :: stokes_srf(0:nlev), wind_speed, xcomp, ycomp, tmp
!  initialization
   usprof%data = 0._rk
   vsprof%data = 0._rk
   us0%value = 0._rk
   vs0%value = 0._rk
   ds%value = 0._rk

   wind_speed = sqrt(u10**2+v10**2)

   if (wind_speed .gt. 0._rk) then

!  wind direction
   xcomp = u10 / wind_speed
   ycomp = v10 / wind_speed

!  compute surface layer averaged Stokes drift
   do k=0,nlev-1
      call stokes_drift_theory_srf(wind_speed,(zi(nlev)-zi(k)),gravity,us0_to_u10,stokes_srf(k))
   enddo
   stokes_srf(nlev) = 0._rk

!  compute Stokes drift profile
   do k=1,nlev
      tmp = ( stokes_srf(k-1)*(zi(nlev)-zi(k-1))-stokes_srf(k)*(zi(nlev)-zi(k)) ) / (zi(k) - zi(k-1))
      usprof%data(k) = tmp * xcomp
      vsprof%data(k) = tmp * ycomp
   enddo
   us0%value = us0_to_u10 * u10
   vs0%value = us0_to_u10 * v10
   ds%value = stokes_srf(0)*(zi(nlev)-zi(0))/max(SMALL, sqrt(us0%value**2._rk+vs0%value**2._rk))

   end if

   return

   end subroutine stokes_drift_theory

!-----------------------------------------------------------------------

   subroutine stokes_drift_theory_srf(u10,z_srf,gravity,us0_to_u10,stokes_srf)
   !! Surface-layer averaged Stokes drift from surface wind (theory-wave approximation)
   !!
   !! Return the Stokes drift averaged over the surface layer
   !!
   !! ### Authors
   !! - Original author(s): Qing Li
   !! - (Re)added to GOTM: Brandon Reichl
   use gotm_kinds, only: rk

   use stokes_drift, only:   pi

   IMPLICIT NONE

   ! Arguments
   real(rk), intent(in) :: u10
      !! 10 meter wind (m/s)
   real(rk), intent(in) :: z_srf
      !! depth of  the layer for averaging (m)
   real(rk), intent(in) :: gravity
      !! Gravitational acceleration (m/s^2)
   real(rk), intent(in) :: us0_to_u10
      !! ratio of surface Stokes drift to U10
   real(rk), intent(out) :: stokes_srf
      !! Stokes drift averaged over the surface layer (m/s)
   real(rk), parameter :: &
   ! ratio of U19.5 to U10 (Holthuijsen, 2007)

   u19p5_to_u10 = 1.075_rk, &
   ! ratio of mean frequency to peak frequency for
   ! Pierson-Moskowitz spectrum (Webb, 2011)
   fm_to_fp = 1.296_rk, &
   ! loss ratio of Stokes transport
   r_loss = 0.667_rk

   real(rk) :: us0, hm0, fm, fp, stokes_trans, kphil, kstar
   real(rk) :: z0, z0i, r1, r2, r3, r4, tmp
   stokes_srf = 0._rk

   if (u10 .gt. 0._rk) then

      ! surface Stokes drift
      us0 = us0_to_u10 * u10
      !
      ! significant wave height from Pierson-Moskowitz
      ! spectrum (Bouws, 1998)
      hm0 = 0.0246_rk * u10**2
      !
      ! peak frequency (PM, Bouws, 1998)
      tmp = 2.0_rk *  pi * u19p5_to_u10 * u10
      fp = 0.877_rk * gravity/tmp
      !
      ! mean frequency
      fm = fm_to_fp * fp
      !
      ! total Stokes transport (a factor r_loss is applied to account
      !  for the effect of directional spreading, multidirectional waves
      !  and the use of PM peak frequency and PM significant wave height
      !  on estimating the Stokes transport)
      stokes_trans = 0.125_rk * pi * r_loss * fm * hm0**2
      !
      ! the general peak wavenumber for Phillips' spectrum
      ! (Breivik et al., 2016) with correction of directional spreading
      kphil = 0.176_rk * us0 / stokes_trans
      !
      ! surface layer averaged Stokes dirft with Stokes drift profile
      ! estimated from Phillips' spectrum (Breivik et al., 2016)
      ! the directional spreading effect from Webb and Fox-Kemper, 2015
      ! is also included
      kstar = kphil * 2.56_rk
      !
      ! stokes integral to z_srf
      z0 = abs(z_srf)
      if (z0>1.e-4_rk) then
         z0i = abs(1._rk/z0)
         ! term 1 to 4
         r1 = (0.151_rk / kphil * z0i - 0.84_rk) &
              *(1._rk - exp(-2.0_rk * kphil * z0))
         r2 = -(0.84_rk + 0.0591_rk / kphil * z0i) &
              *sqrt(2.0_rk * pi * kphil * z0) &
              *erfc(sqrt(2.0_rk * kphil * z0))
         r3 = (0.0632_rk / kstar * z0i + 0.125_rk) &
              *(1._rk - exp(-2.0_rk * kstar * z0))
         r4 = (0.125_rk + 0.0946_rk / kstar * z0i) &
              *sqrt(2.0_rk * pi * kstar * z0) &
              *erfc(sqrt(2.0_rk * kstar * z0))
         stokes_srf = us0*(0.715_rk + r1 + r2 + r3 + r4)
      else
         stokes_srf = 0._rk
      endif
   endif

   return

   end subroutine stokes_drift_theory_srf

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
