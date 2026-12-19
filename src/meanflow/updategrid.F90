#include"cppdefs.h"
   subroutine updategrid(nlev,dt,zeta)
   !! The vertical grid
   !!
   !! This subroutine calculates for each time step new layer thicknesses
   !! in order to fit them to the changing water depth.
   !! Three different grids can be specified:
   !!
   !! 1. Equidistant grid with possible zooming towards surface and bottom.
   !!     The number of layers, `nlev`, and the zooming factors,
   !!     `ddu`=\(d_u\) and  `ddl`=\(d_l\),
   !!     are specified in `gotm.yaml`.
   !!     Zooming is applied according to the formula
   !!     \begin{equation}\label{formula_Antoine}
   !! \gamma_i = \frac{\mbox{tanh}\left( (d_l+d_u)\frac{i}{M}-d_l\right)
   !! +\mbox{tanh}(d_l)}{\mbox{tanh}(d_l)+\mbox{tanh}(d_u)}-1
   !! \point
   !! \end{equation}
   !!     with \(\gamma_i\) being the non-dimensional vertical position of the
   !!     \(i\)-th interface, which defines the layer thicknesses
   !!     \(h_i=(\gamma_i-\gamma_{i-1})D\) for the water depth \(D\).
   !!
   !!     From this formula, the following grids are constructed:
   !!
   !!     - \(d_l=d_u=0\) results in equidistant discretisations.
   !!     - \(d_l>0, d_u=0\) results in zooming near the bottom.
   !!     - \(d_l=0, d_u>0\) results in zooming near the surface.
   !!     - \(d_l>0, d_u>0\) results in double zooming nea both,
   !!       the surface and the bottom.
   !!
   !! 2. Sigma-layers. The fraction that every layer occupies is
   !!     read-in from file, see `gotm.yaml`.
   !! 3. Cartesian layers. The height of every layer is read in from file,
   !!     see `gotm.yaml`.
   !!     This method is not recommended when a varying sea surface is considered.
   !!
   !! Furthermore, vertical velocity profiles are calculated here, if
   !! `w_adv_method` is 1 or 2, which has to be chosen in the
   !! `w_advspec` in `gotm.yaml`. The profiles of vertical
   !! velocity are determined by two values,
   !! the height of maximum absolute value of vertical velocity, `w_height`,
   !! and the vertical velocity at this height, `w_adv`. From `w_height`,
   !! the vertical velocity is linearly decreasing towards the surface and
   !! the bottom, where its value is zero.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding
   use gotm_kinds, only: rk

   use meanflow,     only: grid_ready
   use meanflow,     only: depth0,depth
   use meanflow,     only: ga,z,zi,h,ho,ddu,ddl,grid_method
   use meanflow,     only: grid_file,w
   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: dt
      !! Time step (s)
   real(rk), intent(in) :: zeta
      !! Sea surface elevation (m)
!
   integer                   :: i,j,nlayers
   integer, parameter        :: grid_unit = 101

   if (.not. grid_ready) then ! Build up dimensionless grid (0<=ga<=1)
      select case (grid_method)
      case(0) !Equidistant grid with possible zooming to surface and bottom
         LEVEL2 "sigma coordinates (zooming possible)"
         if (ddu .le. 0 .and. ddl .le. 0) then
            do i=1,nlev
               ga(i)=ga(i-1)+1._rk/nlev
            end do
         else
            do i=1,nlev ! This zooming routine is from Antoine Garapon, ICCH, DK
               ga(i)=tanh((ddl+ddu)*i/nlev-ddl)+tanh(ddl)
               ga(i)=ga(i)/(tanh(ddl)+tanh(ddu))
            end do
         end if
         depth = depth0 + Zeta
         do i=1,nlev
            h(i)=(ga(i)-ga(i-1))*depth
         end do
      case(1) !Sigma, the fraction each layer occupies is specified.
         LEVEL2 "external specified sigma coordinates"
         open (grid_unit,FILE =grid_file,status='unknown',ERR=100)
         read (grid_unit,*) nlayers
         if (nlayers /= nlev) then
            FATAL "number of layers spefified in file <> # of model layers"
            error stop 'updategrid'
         end if
         depth = 0._rk
         j = 0
         do i=nlev,1,-1 !The first layer to be read is at the surface
            read(grid_unit,*,ERR=101,END=101) ga(i)
            depth = depth + ga(i)
            j=j+1
         end do
         if (j /= nlayers) then
            FATAL "number of layers read from file <> # of model layers"
            error stop 'updategrid'
         end if
         close (grid_unit)
         if (abs(depth-1._rk).gt.1.e-8_rk) then
            FATAL "sum of all layers in grid_file should be 1."
            error stop 'updategrid'
         end if
     case(2) !Cartesian, the layer thickness is read from file
         LEVEL2 "external specified cartesian coordinates"
         open (grid_unit,FILE =grid_file,ERR=100)
! Observations is called after meanflow is initialised, and we don#t have
! zeta_method
!        if (zeta%method /= 0) then
!          stop "You are using Cartesian coordinates with varying surface elevation"
!        end if
         read (grid_unit,*) nlayers
         if(nlayers /= nlev) then
            FATAL "nlev must be equal to the number of layers in: ", &
                   trim(grid_file)
            error stop 'updategrid'
         end if
         depth = 0._rk
         j=0
         do i=nlev,1,-1 !The first layer read is the surface
            read(grid_unit,*,ERR=101) h(i)
            depth = depth + h(i)
            j=j+1
         end do
         if (j /= nlayers) then
            FATAL "number of layers read from file <> # of model layers"
            error stop 'updategrid'
         end if
         close (grid_unit)
         if (abs(depth-depth0).gt.1.e-5_rk) then
            FATAL "sum of all layers should be equal to the total depth",depth0,depth
            error stop 'updategrid'
         end if
     case(3) ! Adaptive grid
          ga(0)=-1._rk
          if (ddu.le.0.and.ddl.le.0) then
             do i=1,nlev
                ga(i)=ga(i-1)+1._rk/real(nlev,rk)
             end do
          else
             do i=1,nlev ! This zooming is from Antoine Garapon, ICCH, DK
                ga(i)=tanh((ddl+ddu)*i/nlev-ddl)+tanh(ddl)
                ga(i)=ga(i)/(tanh(ddl)+tanh(ddu))-1._rk
             end do
          end if
          depth = depth0 + Zeta
          do i=1,nlev
             h(i)  = (ga(i)-ga(i-1)) * depth
          end do
     case default
         error stop "updategrid: No valid grid_method specified"
     end select

     grid_ready=.true.  !  Grid is now initialised !
   end if

   depth = depth0 + zeta

   select case(grid_method)
   case (0)
      do i=1,nlev
         ho(i) = h(i)
         h(i)  = (ga(i)-ga(i-1)) * depth
      end do
   case (1)
      ho = h
      h = ga *depth
   case (2)
      ho=h
    case default
         error stop "updategrid: No valid grid_method specified"
   end select

   zi(0) = -depth0
   do i=1,nlev
      zi(i) = zi(i-1) +     h(i)
      z (i) = zi(i-1) + 0.5_rk*h(i)
   end do

   return

100 FATAL 'Unable to open ',trim(grid_file),' for reading'
   error stop 'updategrid'
101 FATAL 'Error reading grid file ',trim(grid_file)
   error stop 'updategrid'

   end subroutine updategrid

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
