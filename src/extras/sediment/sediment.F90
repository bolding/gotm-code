#include"cppdefs.h"
   module sediment
   !! sediment --- suspended sediment dynamics
   !!
   !! This subroutine computes the transport of sediment, given
   !! by its concentration, \(C\). The transport equation for this
   !! quantity can be written as
   !! \begin{equation}
   !! \label{CEq}
   !! \partder{C}{t} +  \partder{w_s C}{z}
   !! = {\cal D}_C
   !! \comma
   !! \end{equation}
   !! where \(w_s\) is the constant sinking speed of the sediment, and
   !! \({\cal D}_C\) denotes the sum of the turbulent and viscous transport
   !! terms modelled according to
   !! \begin{equation}
   !! \label{DC}
   !! {\cal D}_C
   !! = \frstder{z}
   !! \left(
   !! \nu_t \partder{C}{z}
   !! \right)
   !! \point
   !! \end{equation}
   !! For simplicity, we set the turbulent diffusivity of sediment
   !! equal to \(\nu_t\), the turbulent diffusivity of momentum, see
   !! the description of the turbulence model in the GOTM manual. Surface fluxes and inner sources or
   !! sinks are not considered.
   !!
   !! The sinking speed, \(w_s\), is negative by definition, and may depend
   !! on the grain diameter, molecular viscosity of water
   !! and sediment density as discussed in [[init_sediment]].
   !! Diffusion is discretized implicitly as discussed in [[diff_center]],
   !! advection (settling) is treated explicitely,
   !! see [[adv_center]].
   !!
   !! There is an interesting stationary solution of \(\eqref{CEq}\) for the case of
   !! advection by vertical settling and mixing by diffusion to balance exactly. If
   !! one considers only the region of a turbulent flow near to a rigid wall,
   !! where the law-of-the-wall
   !! relation \(\nu_t = \kappa u_* (z+z_0)\) holds, it is easy to show that
   !! \begin{equation}
   !! \label{rouseProfile}
   !! \dfrac{C}{C_0} = \left( \dfrac{z+z_0}{z_0} \right)^R
   !! \end{equation}
   !! is a solution of \(\eqref{CEq}\). Here, \(C_0\) is the reference sediment
   !! concentration at \(z=0\) and \(R=w_s/(\kappa u_*)\) is the so-called
   !! Rouse number. \(\eqref{rouseProfile}\) can be used to derive boundary
   !! conditions for \(\eqref{CEq}\).
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding
   !! - private data members from here on
   !! - the 'sedi' namelist
   !! - sediment concentration
   !! - sinking speed, observed cocentration, source term
   !! - particle postions for lagragian simulation
   !! - boundary condition types for diffusion and advection
   !! - boundary values for diffusion and advection
   !! - some parameter of the sediment model
   !! - output unit
   use gotm_kinds, only: rk
   use util
   use meanflow,     only:    depth,u_taub,gravity,rho_0,z0b,za
   use meanflow,     only:    h,avh,NN,buoy
   use meanflow,     only:    ho,w_grid,grid_method
   use turbulence,   only:    kappa,num,nuh
   use observations, only:    w_adv_discr,w_adv_method
   use output,       only:    out_fmt,write_results,ts

   IMPLICIT NONE

   private
   public init_sediment, do_sediment, end_sediment
   integer, parameter      :: NoFlux          = 1
   integer, parameter      :: SmithMcLean     = 2

   logical         :: sedi_calc=.false.
   logical         :: sedi_eulerian=.true.
   logical         :: sedi_dens=.false.
   real(rk)        :: rho_sed=2650._rk
   real(rk)        :: size=62.5e-6_rk
   real(rk)        :: init_conc=0.0001_rk
   integer         :: adv_method=1
   real(rk)        :: cnpar=0.5_rk
   integer         :: sedi_method
   integer         :: z0bMethod
   integer         :: sedi_npar=10000
   logical         :: take_mean=.true.
!
!  sediment concentration
   real(rk), dimension(:), allocatable :: C
!
!  sinking speed, observed cocentration, source term
   real(rk), dimension(:), allocatable :: wc,Cobs,Qsour
!
!  particle postions for lagragian simulation
   real(rk), dimension(:), allocatable :: zp
   integer,  dimension(:), allocatable :: zi
!
!  boundary condition types for diffusion and advection
   integer         :: DiffBcup
   integer         :: DiffBcdw
   integer         :: AdvBcup
   integer         :: AdvBcdw
!
!  boundary values for diffusion and advection
   real(rk)        :: DiffCup
   real(rk)        :: DiffCdw
   real(rk)        :: AdvCup
   real(rk)        :: AdvCdw

!  some parameter of the sediment model
   real(rk)        :: ustarc,gs
!
!  output unit
   integer         :: out_unit

   contains

   subroutine init_sediment(namlst,fname,unit,nlev,g,rho_0)
   !! Initialise the sediment module
   !!
   !! This routine reads the sediment namelist from `sediment.nml`
   !! and allocates memory for the sediment-related vectors.
   !! Further, depending on the sediment model, the settling velocity, \(w_s\),
   !! and the critical friction velocity, \(u_*^c\), are calculated here.
   !! The settling velocity is based on a formula proposed
   !! by [Zanke (1977)](../page/bibliography.html#Zanke77) which is valid for spherical particles.
   !! The critical friction velocity is a function of the settling
   !! velocity and the particle size (see [Smith and McLean (1977)](../page/bibliography.html#SmithMcLean77)).
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   ! Arguments
   integer,intent(in) :: namlst
      !! Namelist file unit number
   character(len=*), intent(in) :: fname
      !! File name
   integer,intent(in) :: unit
      !! Output unit number
   integer,intent(in) :: nlev
      !! Number of vertical layers
   real(rk),intent(in) :: g,rho_0
      !! Gravitational acceleration (m/s^2); reference density (kg/m^3)
   integer          :: rc
   integer          :: i,n
   real(rk)         :: x,Dsize,avmolu=1.3e-6_rk
   namelist /sedi/ sedi_calc,sedi_eulerian,sedi_dens, &
                   rho_sed,size,init_conc, &
                   adv_method,cnpar,sedi_method,z0bMethod, &
                   sedi_npar,take_mean
   real(rk)        :: zlev(0:nlev)
   LEVEL1 'init_sediment'

!  Open and read the namelist

   open(namlst,file=fname,action='read',status='old',err=98)
   read(namlst,nml=sedi,err=99)
   close(namlst)

   if (sedi_calc) then
      out_unit = unit

      allocate(C(0:nlev),stat=rc)
      if (rc /= 0) STOP 'InitSediment: Error allocating (C)'
      C = 0._rk

      allocate(wc(0:nlev),stat=rc)
      if (rc /= 0) STOP 'InitSediment: Error allocating (wc)'
      wc = 0._rk

      allocate(Cobs(0:nlev),stat=rc)
      if (rc /= 0) STOP 'InitSediment: Error allocating (Cobs)'
      Cobs = 0._rk

      allocate(Qsour(0:nlev),stat=rc)
      if (rc /= 0) STOP 'InitSediment: Error allocating (Qsour)'

      Qsour = 0._rk
      C     = init_conc

      ! reduced gravity
      gs=g*(rho_sed-rho_0)/rho_0

      ! Zanke formula for fall velocity of sediment
      x = -10.0_rk*avmolu/size*(sqrt(1+(0.01_rk*gs*size**3)/avmolu/avmolu)-1.0_rk)
      wc= x

      if (sedi_eulerian) then
         LEVEL2 'Using eulerian approach'
         select case(sedi_method)
            case(NoFlux)
               LEVEL2 'Assuming no net flux across the lowest interface'
            case(SmithMcLean)
               LEVEL2 'Computing sediment concentration in lowest box'
               LEVEL2 'according to Smith and McLean (1977)'
               Dsize=size*(gs/avmolu/avmolu)**0.3333333_rk
               if (Dsize.gt.10.0_rk) then
                  ustarc=-0.4_rk*wc(1)
               else
                  ustarc=-4.0_rk/Dsize*wc(1)
               endif
            case default
               FATAL "unkown method to compute sediment flux"
               stop "init sediment"
         end select
      else
         LEVEL2 'Using lagragian approach..'
         LEVEL3 sedi_npar,' particles'
         allocate(zp(sedi_npar),stat=rc)
         if (rc /= 0) stop 'init_sediment: Error allocating (zp)'
         allocate(zi(sedi_npar),stat=rc)
         if (rc /= 0) stop 'init_sediment: Error allocating (zi)'

         do n=1,sedi_npar
!           Equidist. particle distribution
            zp(n)=-depth+n/real(sedi_npar+1,rk)*depth
         end do
         zlev(0)=-depth
         do n=1,nlev
            zlev(n)=zlev(n-1)+h(n)
         end do
         do n=1,sedi_npar
            do i=1,nlev
               if (zlev(i) .gt. zp(n)) EXIT
            end do
            zi(n)=i
         end do
      end if
   end if

   return
98 LEVEL2 'I could not open sediment.nml'
   LEVEL2 'Ill continue but set sedi_calc to false.'
   LEVEL2 'If thats not what you want you have to supply sediment.nml'
   LEVEL2 'See the Rouse example on www.gotm.net for a working sediment.nml'
   sedi_calc = .false.
   return
99 FATAL 'I could not read sediment.nml'
   stop 'init_sediment'
   end subroutine init_sediment

!-----------------------------------------------------------------------

   subroutine do_sediment(nlev,dt)
   !! Do the sediment calculations for one time step
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: dt
      !! Time step (s)
   integer         :: n
   real(rk)        :: dcdz,rho_mean
   real(rk)        :: rho(0:nlev)

   if (sedi_calc) then
      if( sedi_eulerian ) then
         call sediment_eulerian(nlev,dt)
      else
         call sediment_lagrangian(nlev,dt)
      end if

      if (sedi_dens) then   ! Update buoyancy and NN.
         do n=1,nlev
            rho(n)  = rho_0*(1.0_rk-buoy(n)/gravity)
            buoy(n) = -gravity*((1.0_rk-C(n))*rho(n) &
                      +C(n)*rho_sed - rho_0)/rho_0
         end do
         do n=1,nlev-1
            rho_mean = 0.5_rk*(rho(n+1)+rho(n))
            dcdz     = (C(n+1)-C(n))/(0.5_rk*(h(n+1)+h(n)))
            NN(n)=(1-C(n))*NN(n) &
                 -gravity/rho_0*(rho_sed-rho_mean)*dcdz
         end do
      end if

      if (write_results) then
         call save_sediment()
      end if

   end if
   return
   end subroutine do_sediment

!-----------------------------------------------------------------------

   subroutine sediment_eulerian(nlev,dt)
   !! Eularian sediment transport calculation
   !!
   !! In this subroutine, the dynamical equation for sediment \(\eqref{CEq}\)
   !! including turbulent diffusion and settling of suspended matter  is updated.
   !!
   !! The models to compute the boundary  conditions at the lowest grid box are
   !! set by the parameter `sedi_method` in `sediment.nml`.
   !! Currently, there are the following models available in GOTM:
   !!
   !! - zero-flux at the lowest interface (`sedi_method = 1`).
   !! With this option, no sediment can
   !! leave the domain. The net zero-flux boundary condition is implemented as zero-flux
   !! for both, advection and diffusion. Note, that this boundary condition
   !! results in the Rouse-profile \(\eqref{rouseProfile}\), however, with unkown
   !! reference concentration \(C_0\).
   !! - Dirichlet boundary condition suggested by [Smith and McLean (1977)](../page/bibliography.html#SmithMcLean77)
   !! (`sedi_method = 2`). These authors set the concentration
   !! at the lowest interface to zero, unless
   !! the friction velocity is larger than a threshold, \(u_*^c\). Then, they
   !! assume that the concentration at the lowest interface, \(C_0\), is a
   !! quadratic function of the ratio \(u_*/u_*^c\). In GOTM, the Rouse profile
   !! \(\eqref{rouseProfile}\) is assumed to interpolate the value of \(C_0\) (located
   !! at the lowest interface) to the center of the lowest grid cell.
   !!
   !! The sediment induced bottom roughness \(z_a\) (also see [[friction]]) can
   !! be either ignored (`z0bMethod = 1`) or updated from empirical formulae
   !! as suggested for example by [Smith and McLean (1977)](../page/bibliography.html#SmithMcLean77) (`z0bMethod = 2`).
   !! If `sedi_dens = .true.`, the effect of sediment on the density
   !! stratifiction (and hence on turbulence) is considered in the code.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: dt
      !! Time step (s)
   real(rk), parameter                 :: g1 =  1.56E-3_rk
   real(rk), parameter                 :: a0 = 26.3_rk
   real(rk)                  :: CBott,Cbalg
   real(rk)                  :: y,z,ya
   real(rk)                  :: dcdz,rho_mean
   real(rk)                  :: rho(0:nlev)
   real(rk),save             :: Cb
   real(rk)                  :: RelaxT(0:nlev)
   integer                   :: i,flag
   real(rk)                  :: Cint
   real(rk)                  :: rouse

   select case(sedi_method)
      case(NoFlux)

         za       = 0._rk      ! no model to update za

         DiffBcup = Neumann
         DiffBcdw = Neumann
         DiffCup  = 0._rk
         DiffCdw  = 0._rk

         AdvBcup  = flux
         AdvBcdw  = flux
         AdvCup   = 0._rk
         AdvCdw   = 0._rk

      case(SmithMcLean)

         if (u_taub .ge. ustarc) then

            ! compute reference level
            if (z0bMethod.ne.1) then
               za = a0/gs*(u_taub**2-ustarc**2)
            else
               za = 0._rk
            end if

            ! Compute reference concentration at the interface
            Cbott = g1*((u_taub/ustarc)**2-1)

            ! compute Rouse number
            rouse = wc(1)/kappa/u_taub
         else
            Cbott = 0._rk
            za    = 0._rk
            rouse = 0._rk
         end if

         DiffBcup = Neumann
         DiffBcdw = Dirichlet
         DiffCup  = 0._rk
         DiffCdw  = Cbott*((0.5_rk*h(1)+z0b)/z0b)**rouse

         AdvBcup  = flux
         AdvBcdw  = oneSided     ! allow for sinking sediment to leave domain
         AdvCup   = 0._rk
         AdvCdw   = 0._rk       ! not used

      case default
         FATAL 'Invalid method for sedi_calc'
         stop  'sediment.F90'
   end select

!  Does not work for prescribed vertical current velocity and
!  adaptive grids!!

   if (w_adv_method .ne. 0) then
      FATAL 'w_adv_method=0 in obs.nml is required for sediment'
      stop 'sediment.F90'
   endif

   if (grid_method .eq. 3) then
      FATAL 'adaptive grids do not yet work with sediment.'
      stop 'sediment.F90'
   endif

   call advection_mean(nlev,dt,h,h,wc,AdvBcup,AdvBcdw,AdvCup,AdvCdw,adv_method,conserv,C)

   RelaxT = 1.e15_rk  ! no relaxation to observed value

   call diffusion_mean(nlev,dt,cnpar,h,DiffBcup,DiffBcdw,DiffCup,DiffCdw,        &
        num,Qsour,RelaxT,Cobs,C)

   return
 end subroutine sediment_eulerian

!-----------------------------------------------------------------------

   subroutine sediment_lagrangian(nlev,dt)
   !! Lagrangian sediment transport calculation
   !!
   !! In this subroutine, the dynamical equation for sediment \(\eqref{CEq}\)
   !! including turbulent diffusion and settling of suspended matter is
   !! this routine uses a lagrangian approach.
   !! Should contain more info (KBK).
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: dt
      !! Time step (s)
   integer         :: n,np
   integer, save   :: count=0
   logical, save   :: set_C_zero=.true.
   logical         :: active(sedi_npar)
   real(rk)        :: zlev(0:nlev)

   zlev(0)=-depth
   do n=1,nlev
      zlev(n)=zlev(n-1)+h(n)
   end do

   active=.true.
   call lagrange(nlev,dt,zlev,nuh,wc(1),sedi_npar,active,zi,zp)
   active=.true.
   if (write_results .or. take_mean) then
      if (set_C_zero) then
         C=0._rk
         set_C_zero=.false.
      end if

      do np=1,sedi_npar
         if (active(np)) then
            n=zi(np)
            C(n) = C(n)+1._rk
            active(np)=.false.
         end if
      end do
      if (take_mean) then
         count=count+1
      else
         count=1
      end if
      if (write_results) then
         do n=1,nlev
            C(n) = init_conc*C(n)/sedi_npar*depth/h(n)/count
         end do
         count=0
         set_C_zero=.true.
      end if
   end if

   return
   end subroutine sediment_lagrangian

!-----------------------------------------------------------------------

   subroutine end_sediment
   !! Finish  sediment calculations
   !!
   !! Nothing done yet --- supplied for completeness.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   IMPLICIT NONE

   return
   end subroutine end_sediment

!-----------------------------------------------------------------------

   subroutine save_sediment
   !! Storing the results
   !!
   !! Here, the storing of the sediment profiles to an ascii or a
   !! netCDF file is managed.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding & Hans Burchard

   use output,  only:    out_fmt
#ifdef NETCDF_FMT
   use ncdfout, only:    ncid
   use ncdfout, only:    lon_dim,lat_dim,z_dim,time_dim,dims
   use ncdfout, only:    define_mode,new_nc_variable,set_attributes,store_data
#endif

   IMPLICIT NONE

#ifdef NETCDF_FMT
#endif
!
   logical, save             :: first=.true.
   integer, save             :: sedi_id,n
   integer                   :: i,iret
   real(rk)                  :: z

   select case (out_fmt)
      case (ASCII)
         if(first) then
            open(out_unit,file='sediment.out',status='unknown')
            n = ubound(C,1)
            first = .false.
         end if
         write(out_unit,*) trim(ts)
         z = 0._rk
         do i=n,1,-1
            z=z-0.5_rk*h(i)
            write(out_unit,*) z,C(i)
            z=z-0.5_rk*h(i)
         end do
      case (NETCDF)
#ifdef NETCDF_FMT
         if(first) then
            dims(1) = lon_dim
            dims(2) = lat_dim
            dims(3) = z_dim
            dims(4) = time_dim
            iret = define_mode(ncid,.true.)
            iret = new_nc_variable(ncid,'sediment',NF_REAL,4,dims,sedi_id)
            iret = set_attributes(ncid,sedi_id,units='-',  &
                                  long_name='sediment concentration')
            iret = define_mode(ncid,.false.)
            n = ubound(C,1)
            first = .false.
         end if
         iret = store_data(ncid,sedi_id,XYZT_SHAPE,n,array=C)
#endif
      case default
         FATAL 'A non valid output format has been chosen'
         stop 'save_sediment'
   end select
   return
   end subroutine save_sediment


   end module sediment

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
