#ifdef _SEAGRASS_

#include"cppdefs.h"
   module seagrass
   !! seagrass --- sea grass dynamics
   !!
   !! In this module, seagrass canopies are treated as Lagrangian tracers,
   !! which either advect passively with the horizontal current speed or
   !! rest at their excursion limits and thus exert friction on the mean flow,
   !! see [Verduin and Backhaus (2000)](../page/bibliography.html#VerduinBackhaus2000).
   !! Turbulence generation due to seagrass friction is possible, see
   !! the `seagrass` section of `gotm.yaml`. The extra production term
   !! in the balance of TKE \(\eqref{tkeA}\), is included as described in
   !! [[production]].
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding
   use gotm_kinds, only: rk

   IMPLICIT NONE

   private
   public init_seagrass, post_init_seagrass, do_seagrass, end_seagrass
   logical, public :: seagrass_calc = .false.
   real(rk), public, dimension(:), allocatable :: xx,yy

   real(rk), dimension(:), allocatable :: exc,vfric,grassz,xxP
   integer                   :: method
   character(len=PATH_MAX)   :: grassfile='seagrass.dat'
   real(rk)                  :: alpha
   integer                   :: grassind = 0
   integer                   :: grassn

   contains

   subroutine init_seagrass()
   !! Initialise the sea grass module
   !!
   !! Reading seagrass configuration from YAML-file
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   use settings

   IMPLICIT NONE

   class (type_gotm_settings), pointer :: branch
     !! GOTM settings variable

   branch => settings_store%get_typed_child('seagrass','calculate seagrass effect on turbulence')
   call branch%get(method, 'method', 'seagrass friction', options=(/option(0, 'off'), option(1, 'from file')/), default=0)
   call branch%get(grassfile, 'file', 'path to file with grass specifications', default='seagrass.dat')
   call branch%get(alpha, 'alpha', 'efficiency of turbulence production by the leaves', '',default=0._rk)

   if (method .ne. 0) seagrass_calc = .true.

   if (seagrass_calc) LEVEL2 'seagrass initialise ...'
   end subroutine init_seagrass

!-----------------------------------------------------------------------

   subroutine post_init_seagrass(nlev)
   !! Allocate the sea grass arrays and read the sea grass data
   !!
   !! Seagrass memory is allocated and initialized from file
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   use meanflow, only: h

   IMPLICIT NONE

   ! Arguments
   integer,          intent(in) :: nlev
      !! Number of vertical layers
   integer                   :: i,rc
   integer                   :: iu
   real(rk)                  :: z
   real(rk), parameter       :: miss_val = -999.0_rk  

   if (seagrass_calc) then
      LEVEL2 'post seagrass initialise ...'
      open(newunit=iu,status='unknown',file=grassfile)

      read(iu,*) grassn

      allocate(xx(0:nlev),stat=rc)
      if (rc /= 0) error stop 'init_seagrass: Error allocating (xx)'
      xx = 0._rk

      allocate(yy(0:nlev),stat=rc)
      if (rc /= 0) error stop 'init_seagrass: Error allocating (yy)'
      yy = 0._rk

      allocate(xxP(0:nlev),stat=rc)
      if (rc /= 0) error stop 'init_seagrass: Error allocating (xxP)'
      xxP= 0._rk

      allocate(exc(0:grassn),stat=rc)
      if (rc /= 0) error stop 'init_seagrass: Error allocating (exc)'
      exc = 0._rk

      allocate(vfric(0:grassn),stat=rc)
      if (rc /= 0) error stop 'init_seagrass: Error allocating (vfric)'
      vfric = 0._rk

      allocate(grassz(0:grassn),stat=rc)
      if (rc /= 0) error stop 'init_seagrass: Error allocating (grassz)'
      grassz = 0._rk

      do i=1,grassn
         read(iu,*) grassz(i),exc(i),vfric(i)
      end do

      ! the grass reaches up to cell grassind (0: below the centre of the first cell)
      grassind=0
      z=0.5_rk*h(1)
      if (grassz(grassn).gt.z) grassind=1
      do i=2,nlev
         z=z+0.5_rk*(h(i-1)+h(i))
         if (grassz(grassn).gt.z) grassind=i
      end do

      close(iu)

      xx(grassind+1:nlev) = miss_val
      yy(grassind+1:nlev) = miss_val

   end if
   end subroutine post_init_seagrass

!-----------------------------------------------------------------------

   subroutine do_seagrass(nlev,dt)
   !! Update the sea grass model
   !!
   !! Here the time depending seagrass equation suggested by
   !! [Verduin and Backhaus (2000)](../page/bibliography.html#VerduinBackhaus2000) is calculated. In order to
   !! explain the basic principle, an idealised example is examined here
   !! with a simplified momentum equation,
   !!
   !! \begin{equation}
   !! \partial_t u - \partial_z(\nu_t \partial_z u) = -g\partial_x\zeta-C_fu|u|
   !! \comma
   !! \end{equation}
   !! and the Lagrangian tracer equation for seagrass,
   !! \begin{equation}
   !! \partial_t X =
   !! \left\{
   !! \begin{array}{ll}
   !! u & \mbox{ for } |X|< X_{\max} \mbox{ or } X \cdot u <0,\\[0pt]
   !! 0 & \mbox{ else}
   !! \comma
   !! \end{array}
   !! \right.
   !! \end{equation}
   !! where \(X\) is the Langrangian horizontal excursion of the seagrass.
   !! The seagrass friction coefficient, \(C_f\), is only non--zero at heights
   !! where seagrass tracers are at their excursion limits:
   !!
   !! \begin{equation}
   !! C_f =
   !! \left\{
   !! \begin{array}{ll}
   !! C_f^{\max} & \mbox{ for } |X|=X_{\max} \comma \\[0pt]
   !! 0 & \mbox{ else} \point
   !! \end{array}
   !! \right.
   !! \end{equation}
   !!
   !! The maximum excursion limits \(X_{\max}\) and the friction coefficients
   !! \(C_f^{\max}\) are read from a file.
   !!
   !! The production of turbulence is calculated here as the sum of shear
   !! production and friction loss at the seagrass leaves,
   !! \begin{equation}
   !! \label{sgProduction}
   !! X_P = \alpha_{sg} C_f |u|^3
   !! \comma
   !! \end{equation}
   !! which is added to the usual shear--production term as illustrated in
   !! \(\eqref{computeP}\). The efficiency coefficient of turbulence production
   !! by sea--grass friction, \(\alpha_{sg}\), is `alpha` in the code and the
   !! setting `seagrass: alpha`.
   !! For details and example calculations, see [Burchard and Bolding (2000)](../page/bibliography.html#BurchardBolding2000).
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   use meanflow, only:     u,v,h,drag,xP
   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: dt
      !! Time step (s)
   integer                   :: i
   real(rk)                  :: dist
   real(rk)                  :: grassfric(0:nlev)
   real(rk)                  :: excur(0:nlev)
   real(rk)                  :: z(0:nlev)
   if (seagrass_calc) then

      z(1)=0.5_rk*h(1)
      do i=2,nlev
         z(i)=z(i-1)+0.5_rk*(h(i-1)+h(i))
      end do

!     Interpolate excursion limits and friction to actual grid.

      call gridinterpol(grassn,1,grassz,exc,nlev,z,excur)
      call gridinterpol(grassn,1,grassz,vfric,nlev,z,grassfric)

      do i=1,grassind
         xx(i)=xx(i)+dt*u(i)                ! Motion of seagrass elements with
         yy(i)=yy(i)+dt*v(i)                ! mean flow.
         dist=sqrt(xx(i)*xx(i)+yy(i)*yy(i))
         if (dist .gt. excur(i)) then       ! Excursion limit reached
            xx(i)= excur(i)/dist * xx(i)
            yy(i)= excur(i)/dist * yy(i)

!           Increased drag by seagrass friction
            drag(i)=drag(i)+grassfric(i)

!           Extra turbulence production by seagrass friction
            xxP(i)=alpha*grassfric(i)*(sqrt(u(i)**2+v(i)**2))**3
         else
            xxP(i)=0._rk
         end if
      end do

!     Interpolate onto turbulence grid points
      do i=1,nlev-1
         xP(i)=0.5_rk*(xxP(i)+xxP(i+1))
      end do

   end if
   return
   end subroutine do_seagrass

!-----------------------------------------------------------------------

   subroutine end_seagrass
   !! Finish the sea grass calculations
   !!
   !! Nothing done yet --- supplied for completeness.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   if (seagrass_calc) then
      if (allocated(xx))     deallocate(xx)
      if (allocated(yy))     deallocate(yy)
      if (allocated(xxP))    deallocate(xxP)
      if (allocated(exc))    deallocate(exc)
      if (allocated(vfric))  deallocate(vfric)
      if (allocated(grassz)) deallocate(grassz)
   end if

   return
   end subroutine end_seagrass

   end module seagrass

#endif

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
