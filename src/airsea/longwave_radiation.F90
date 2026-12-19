#include "cppdefs.h"
   subroutine longwave_radiation(method,dlat,tw,ta,cloud,ql)
   !! Calculate the net longwave radiation
   !!
   !! Here, the net longwave radiation is calculated by means of one out
   !! of six methods, which depend on the value given to the parameter
   !! `method`:
   !! `method`=3: [Clark et al. (1974)](../page/bibliography.html#Clarketal74),
   !! `method`=4: [Hastenrath and Lamb (1978)](../page/bibliography.html#HastenrathLamb78),
   !! `method`=5: [Bignami et al. (1995)](../page/bibliography.html#Bignamietal95),
   !! `method`=6: [Berliand and Berliand (1952)](../page/bibliography.html#BerliandBerliand52).
   !! `method`=7: [Josey et al. (2003)](../page/bibliography.html#Joseyetal2003) - (J1,9).
   !! `method`=8: [Josey et al. (2003)](../page/bibliography.html#Joseyetal2003) - (J2,14).
   !! It should be noted that the latitude must here be given in degrees.
   !!
   !! ### Authors
   !! - Original author(s): Adolf Stips, Hans Burchard & Karsten Bolding
   use gotm_kinds, only: rk

   use airsea_variables, only: emiss,bolz
   use airsea_variables, only: ea,qa
   use airsea_variables, only: CLARK, HASTENRATH_LAMB, BIGNAMI, BERLIAND_BERLIAND, JOSEY1, JOSEY2

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: method
      !! Method selector (integer code)
   real(rk), intent(in) :: dlat,tw,ta,cloud
      !! `dlat`: Latitude (degrees); `tw`: Water (sea surface) temperature (°C); `ta`: Air temperature (°C or K); `cloud`: Cloud cover fraction (0–1)
   real(rk), intent(inout) :: ql
      !! Net longwave radiation (W/m^2)
   real(rk), parameter, dimension(91)  :: cloud_correction_factor = (/ &
     0.497202_rk,     0.501885_rk,     0.506568_rk,     0.511250_rk,     0.515933_rk, &
     0.520616_rk,     0.525299_rk,     0.529982_rk,     0.534665_rk,     0.539348_rk, &
     0.544031_rk,     0.548714_rk,     0.553397_rk,     0.558080_rk,     0.562763_rk, &
     0.567446_rk,     0.572129_rk,     0.576812_rk,     0.581495_rk,     0.586178_rk, &
     0.590861_rk,     0.595544_rk,     0.600227_rk,     0.604910_rk,     0.609593_rk, &
     0.614276_rk,     0.618959_rk,     0.623641_rk,     0.628324_rk,     0.633007_rk, &
     0.637690_rk,     0.642373_rk,     0.647056_rk,     0.651739_rk,     0.656422_rk, &
     0.661105_rk,     0.665788_rk,     0.670471_rk,     0.675154_rk,     0.679837_rk, &
     0.684520_rk,     0.689203_rk,     0.693886_rk,     0.698569_rk,     0.703252_rk, &
     0.707935_rk,     0.712618_rk,     0.717301_rk,     0.721984_rk,     0.726667_rk, &
     0.731350_rk,     0.736032_rk,     0.740715_rk,     0.745398_rk,     0.750081_rk, &
     0.754764_rk,     0.759447_rk,     0.764130_rk,     0.768813_rk,     0.773496_rk, &
     0.778179_rk,     0.782862_rk,     0.787545_rk,     0.792228_rk,     0.796911_rk, &
     0.801594_rk,     0.806277_rk,     0.810960_rk,     0.815643_rk,     0.820326_rk, &
     0.825009_rk,     0.829692_rk,     0.834375_rk,     0.839058_rk,     0.843741_rk, &
     0.848423_rk,     0.853106_rk,     0.857789_rk,     0.862472_rk,     0.867155_rk, &
     0.871838_rk,     0.876521_rk,     0.881204_rk,     0.885887_rk,     0.890570_rk, &
     0.895253_rk,     0.899936_rk,     0.904619_rk,     0.909302_rk,     0.913985_rk, &
     0.918668_rk /)
   real(rk)                  :: ccf
   real(rk)                  :: x1,x2,x3
!  calculate cloud correction factor,fortran counts from 1 !

   ccf= cloud_correction_factor(nint(abs(dlat))+1)

   select case(method)
      case(CLARK)
!        Clark et al. (1974) formula.
!        unit of ea is Pascal, must hPa
!        Black body defect term, clouds, water vapor correction
         x1=(1.0_rk-ccf*cloud*cloud)*(tw**4)
         x2=(0.39_rk-0.05_rk*sqrt(ea*0.01_rk))
!        temperature jump term
         x3=4.0_rk*(tw**3)*(tw-ta)
         ql=-emiss*bolz*(x1*x2+x3)
      case(HASTENRATH_LAMB) ! qa in g(water)/kg(wet air)
!        Hastenrath and Lamb (1978) formula.
         x1=(1.0_rk-ccf*cloud*cloud)*(tw**4)
         x2=(0.39_rk-0.056_rk*sqrt(1000.0_rk*qa))
         x3=4.0_rk*(tw**3)*(tw-ta)
         ql=-emiss*bolz*(x1*x2+x3)
      case(BIGNAMI)
!        Bignami et al. (1995) formula (Med Sea).
!        unit of ea is Pascal, must hPa
         ccf=0.1762_rk
         x1=(1.0_rk+ccf*cloud*cloud)*ta**4
         x2=(0.653_rk+0.00535_rk*(ea*0.01_rk))
         x3= emiss*(tw**4)
         ql=-bolz*(-x1*x2+x3)
      case(BERLIAND_BERLIAND)
!        Berliand & Berliand (1952) formula (ROMS).
         x1=(1.0_rk-0.6823_rk*cloud*cloud)*ta**4
         x2=(0.39_rk-0.05_rk*sqrt(0.01_rk*ea))
         x3=4.0_rk*ta**3*(tw-ta)
         ql=-emiss*bolz*(x1*x2+x3)
      case(JOSEY1)
!        Use Josey et.al. 2003 - (J1,9)
         x1=emiss*tw**4
         x2=(10.77_rk*cloud+2.34_rk)*cloud-18.44_rk
         x3=0.955_rk*(ta+x2)**4
         ql=-bolz*(x1-x3)
      case(JOSEY2)
!        Use Josey et.al. 2003 - (J2,14)
         x1=emiss*tw**4
         ! AS avoid zero trap, limit to about 1% rel. humidity ~ 10Pa
         if ( ea .lt. 10.0_rk ) ea = 10.0_rk
         x2=34.07_rk+4157.0_rk/(log(2.1718e10_rk/ea))
         x2=(10.77_rk*cloud+2.34_rk)*cloud-18.44_rk+0.84_rk*(x2-ta+4.01_rk)
         x3=0.955_rk*(ta+x2)**4
         ql=-bolz*(x1-x3)
      case default
         error stop 'longwave_radiation: illegal longwave_radiation_method'
   end select

   return
   end subroutine longwave_radiation

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
