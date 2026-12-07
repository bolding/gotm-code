#include"cppdefs.h"
   module gotm_capi_turbulence
   !! C interface to GOTM's turbulence closure for many water columns
   !!
   !! For host models (3D models, Python) that compute the mean flow themselves and
   !! use only GOTM's turbulence closure. The configuration (the `turbulence` section
   !! of a yaml file, or GOTM's defaults) is shared by all columns.
   !!
   !! Of the turbulence state, only a few arrays carry information from one time step
   !! to the next: `tke`, `eps`, `L`, `num` and `nuh`, plus `kb` and `epsb` for
   !! second-order closures (see [[gotm_c_turbulence_state_flags]]). (The omega
   !! equation keeps omega in a local array, computed from `tke` and `L`.) Only these are kept per column; all other
   !! arrays are recomputed in every step and are shared by the columns (one work
   !! set). The tests check this for each closure by overwriting the shared arrays
   !! with NaN before every column ([[gotm_c_turbulence_poison]]).
   !!
   !! - Columns ([[gotm_c_turbulence_initialize]], [[gotm_c_turbulence_step]]): the
   !!   persistent arrays of all columns are contiguous arrays of shape (0:nlev, ncols),
   !!   which the host sees directly; nothing is copied.
   !! - 3D hosts ([[gotm_c_turbulence_initialize_3d]], [[gotm_c_turbulence_step_3d]]):
   !!   the persistent arrays are the host's own 3D arrays, copied into the work set
   !!   before and out of it after each column's step, in blocks of columns. GOTM
   !!   keeps no state of its own, so the host's restarts and halo exchanges cover it.
   !!   A column may have fewer layers than `nlev` (z-coordinates, ensembles of
   !!   different depths): `kbot` layers at the bottom of the host's arrays are not part
   !!   of it. The closure then runs on the column's own layers only, with the same
   !!   results as a column initialised with that number of layers.
   !!
   !! The turbulence configuration is module-wide: this interface cannot be used in
   !! the same process as a full GOTM simulation at the same time.
   use gotm_kinds, only: rk

   use, intrinsic :: iso_c_binding
   use, intrinsic :: ieee_arithmetic, only: ieee_value, ieee_quiet_nan
   use turbulence
   use mtridiagonal, only: init_tridiagonal, clean_tridiagonal
   use yaml_settings, only: type_settings

   IMPLICIT NONE
   private

   integer, parameter :: has_kb = 1, has_epsb = 2
      !! Bits of [[gotm_c_turbulence_state_flags]]
   integer, parameter :: block = 32
      !! 3D hosts: number of columns copied at a time

   type (type_settings), pointer, save :: store => null()
   type (type_turbulence_state), save  :: work
      !! The work set: the module's own arrays after initialisation
   type (type_turbulence_state), allocatable, save :: columns(:)
      !! Per column: the work set with the persistent arrays replaced by the column's
   real(c_double), allocatable, target, save :: all_tke(:,:), all_eps(:,:), all_L(:,:), all_num(:,:), all_nuh(:,:)
   real(c_double), allocatable, target, save :: all_kb(:,:), all_epsb(:,:)
   integer, save :: nlev_ = -1, ncols_ = 0, flags = 0
   logical, save :: poison = .false.
   logical, allocatable, save :: wet(:,:)
      !! 3D hosts: points that have a column
   integer, allocatable, save :: kbot(:,:)
      !! 3D hosts: number of layers at the bottom that are not part of the column
   real(rk), save :: cmue1_top, cmue2_top
      !! Surface values of the stability functions after initialisation: a column with
      !! fewer layers gets them at its own surface (GOTM sets them only at
      !! initialisation for some closures)

   contains

   subroutine gotm_c_turbulence_initialize(nlev, ncols, yaml, nyaml) bind(c)
      !! Configure the turbulence closure and create `ncols` columns of `nlev` layers,
      !! all starting from the state after initialisation
      integer(c_int), value,  intent(in) :: nlev, ncols, nyaml
         !! Number of layers; number of columns; length of the yaml path (0: defaults)
      character(kind=c_char), intent(in) :: yaml(*)
         !! Path of a yaml file whose `turbulence` section is used
      integer :: i
      call configure(nlev, yaml, nyaml)
      ncols_ = ncols
      call column_array(all_tke, work%tke)
      call column_array(all_eps, work%eps)
      call column_array(all_L, work%L)
      call column_array(all_num, work%num)
      call column_array(all_nuh, work%nuh)
      if (iand(flags, has_kb) /= 0) call column_array(all_kb, work%kb)
      if (iand(flags, has_epsb) /= 0) call column_array(all_epsb, work%epsb)
      allocate(columns(ncols))
      do i = 1, ncols
         columns(i) = work
         columns(i)%tke(0:nlev) => all_tke(:, i)
         columns(i)%eps(0:nlev) => all_eps(:, i)
         columns(i)%L(0:nlev)   => all_L(:, i)
         columns(i)%num(0:nlev) => all_num(:, i)
         columns(i)%nuh(0:nlev) => all_nuh(:, i)
         if (iand(flags, has_kb) /= 0)    columns(i)%kb(0:nlev)    => all_kb(:, i)
         if (iand(flags, has_epsb) /= 0)  columns(i)%epsb(0:nlev)  => all_epsb(:, i)
      end do
   end subroutine

!-----------------------------------------------------------------------

   subroutine column_array(all, initial)
      !! Allocate the (0:nlev, ncols) array of a persistent variable, every column
      !! set to the profile after initialisation
      real(c_double), allocatable, intent(inout) :: all(:,:)
         !! The array, allocated here
      real(rk), intent(in) :: initial(0:)
         !! Profile after initialisation
      integer :: i
      allocate(all(0:nlev_, ncols_))
      do i = 1, ncols_
         all(:, i) = initial
      end do
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_turbulence_initialize_3d(nlev, nx, ny, mask, kb, yaml, nyaml) bind(c)
      !! Configure the turbulence closure for a 3D host: a column of `nlev - kb` layers
      !! at every point of the (nx, ny) grid where `mask` /= 0 and `nlev - kb` >= 2 (in
      !! C: shape (ny, nx))
      integer(c_int), value,  intent(in) :: nlev, nx, ny, nyaml
         !! Number of layers; grid size; length of the yaml path (0: defaults)
      integer(c_int), intent(in) :: mask(nx, ny)
         !! Points that have a column (/= 0)
      integer(c_int), intent(in) :: kb(nx, ny)
         !! Number of layers at the bottom (layers 1..kb, interfaces 0..kb-1) that are
         !! not part of the column (0: all `nlev` layers)
      character(kind=c_char), intent(in) :: yaml(*)
         !! Path of a yaml file whose `turbulence` section is used
      call configure(nlev, yaml, nyaml)
      allocate(wet(nx, ny), kbot(nx, ny))
      kbot = max(kb, 0)
      wet = mask /= 0 .and. nlev - kbot >= 2
      ncols_ = count(wet)
   end subroutine

!-----------------------------------------------------------------------

   subroutine configure(nlev, yaml, nyaml)
      !! Configure the turbulence closure; the module's arrays become the work set
      integer(c_int), intent(in) :: nlev, nyaml
         !! Number of layers; length of the yaml path (0: defaults)
      character(kind=c_char), intent(in) :: yaml(*)
         !! Path of a yaml file whose `turbulence` section is used
      class (type_settings), pointer :: branch
      character(len=1024) :: path
      integer :: i

      allocate(store)
      if (nyaml > 0) then
         path = ''
         do i = 1, min(int(nyaml), len(path))
            path(i:i) = yaml(i)
         end do
         call store%load(trim(path), 61)
         branch => store%get_child('turbulence')
      else
         branch => store
      end if
      call init_turbulence(branch)
      call init_tridiagonal(nlev)
      call post_init_turbulence(nlev)
      call get_turbulence_state(work)
      cmue1_top = work%cmue1(nlev)
      cmue2_top = work%cmue2(nlev)
      nlev_ = nlev
      flags = 0
      if (turb_method == second_order) flags = ior(flags, ior(has_kb, has_epsb))
   end subroutine

!-----------------------------------------------------------------------

   integer(c_int) function gotm_c_turbulence_state_flags() bind(c)
      !! Which arrays besides `tke`, `eps`, `L`, `num` and `nuh` carry information from
      !! one step to the next with this configuration: 1 `kb`, 2 `epsb`
      gotm_c_turbulence_state_flags = flags
   end function

!-----------------------------------------------------------------------

   subroutine gotm_c_turbulence_poison(on) bind(c)
      !! For testing: overwrite the shared (not persistent) arrays with NaN before every
      !! column's step, so that a closure that needs one of them from the previous
      !! step gives NaN
      integer(c_int), value, intent(in) :: on
         !! Non-zero: poison before every column's step
      poison = on /= 0
   end subroutine

!-----------------------------------------------------------------------

   subroutine poison_work()
   !! For testing: fill the shared work arrays with NaN (see [[gotm_c_turbulence_poison]])
      real(rk) :: nan
      nan = ieee_value(nan, ieee_quiet_nan)
      call fill(work%omega)
      call fill(work%tkeo)
      if (iand(flags, has_kb) == 0) call fill(work%kb)
      if (iand(flags, has_epsb) == 0) call fill(work%epsb)
      ! Not overwritten, as they are constants here: PSTK, av, aw (zero; computed
      ! only if Stokes drift shear is passed, which this interface does not do);
      ! sq_var, sl_var (sq and sl; recomputed only by quasi_eq_h15, every step
      ! before use); the boundary values of cmue1, cmue2 (set at initialisation;
      ! the stability functions compute 1..nlev-1)
      call fill(work%P);    call fill(work%B);     call fill(work%Pb);    call fill(work%Px)
      call fill(work%nus);  call fill(work%nucl)
      call fill(work%gamu); call fill(work%gamv);  call fill(work%gamb);  call fill(work%gamh)
      call fill(work%gams); call fill_interior(work%cmue1); call fill_interior(work%cmue2); call fill(work%cmue3)
      call fill(work%gam)
      call fill(work%as);   call fill(work%an);    call fill(work%at)
      call fill(work%SPF);   call fill(work%r);     call fill(work%Rig)
      call fill(work%xRf);  call fill(work%uu);    call fill(work%vv);    call fill(work%ww)
   contains
      subroutine fill(a)
      !! Fill an array with NaN
         real(rk), pointer, contiguous :: a(:)
            !! Array to fill (if associated)
         if (associated(a)) a = nan
      end subroutine

!-----------------------------------------------------------------------

      subroutine fill_interior(a)
      !! Fill an array with NaN except its first and last element
         real(rk), pointer, contiguous :: a(:)
            !! Array whose interior is filled (if associated)
         if (associated(a)) a(lbound(a, 1)+1:ubound(a, 1)-1) = nan
      end subroutine
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_turbulence_array(name, ptr) bind(c)
      !! Pointer to the (0:nlev, ncols) array of `name`: 't' (tke), 'e' (eps), 'l' (L),
      !! 'm' (num), 'h' (nuh), 'k' (kb), 'b' (epsb); null if it has none
      character(kind=c_char), value, intent(in) :: name
         !! One-letter variable code
      type(c_ptr), intent(out) :: ptr
         !! Address of element (0, 1)
      ptr = c_null_ptr
      if (ncols_ == 0 .or. .not. allocated(all_tke)) return
      select case (name)
      case ('t'); ptr = c_loc(all_tke(0, 1))
      case ('e'); ptr = c_loc(all_eps(0, 1))
      case ('l'); ptr = c_loc(all_L(0, 1))
      case ('m'); ptr = c_loc(all_num(0, 1))
      case ('h'); ptr = c_loc(all_nuh(0, 1))
      case ('k'); if (allocated(all_kb)) ptr = c_loc(all_kb(0, 1))
      case ('b'); if (allocated(all_epsb)) ptr = c_loc(all_epsb(0, 1))
      end select
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_turbulence_initial_profile(name, profile) bind(c)
      !! Profile (0:nlev) of `name` (codes as in [[gotm_c_turbulence_array]]) after
      !! initialisation, for a host's initial state
      character(kind=c_char), value, intent(in) :: name
         !! One-letter variable code
      real(c_double), intent(out) :: profile(0:nlev_)
         !! The profile
      profile = 0._rk
      select case (name)
      case ('t'); profile = work%tke
      case ('e'); profile = work%eps
      case ('l'); profile = work%L
      case ('m'); profile = work%num
      case ('h'); profile = work%nuh
      case ('k'); profile = work%kb
      case ('b'); profile = work%epsb
      end select
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_turbulence_step(ncols, nlev, dt, mask, h, D, u_taus, u_taub, z0s, z0b, NN, SS, xP, has_xp) bind(c)
      !! One time step of the turbulence closure in every column with `mask` /= 0
      integer(c_int), value, intent(in) :: ncols, nlev, has_xp
         !! Number of columns and layers; whether `xP` is provided
      real(c_double), value, intent(in) :: dt
         !! Time step (s)
      integer(c_int), intent(in) :: mask(ncols)
         !! Columns to compute (/= 0)
      real(c_double), intent(in) :: h(0:nlev, ncols)
         !! Layer thicknesses (m) (index 0 unused)
      real(c_double), intent(in) :: D(ncols), u_taus(ncols), u_taub(ncols), z0s(ncols), z0b(ncols)
         !! Water depth (m), surface and bottom friction velocity (m/s), surface and bottom roughness length (m)
      real(c_double), intent(in) :: NN(0:nlev, ncols), SS(0:nlev, ncols)
         !! Squared buoyancy and shear frequency at the interfaces (1/s^2)
      real(c_double), intent(in) :: xP(0:nlev, ncols)
         !! Extra turbulence production at the interfaces (m^2/s^3), used if has_xp /= 0
      integer :: i
      if (ncols /= ncols_ .or. nlev /= nlev_ .or. .not. allocated(columns)) &
         stop 'gotm_c_turbulence_step: ncols/nlev differ from initialisation'
      do i = 1, ncols
         if (mask(i) == 0) cycle
         if (poison) call poison_work()
         call set_turbulence_state(columns(i))
         if (has_xp /= 0) then
            call do_turbulence(nlev, dt, D(i), u_taus(i), u_taub(i), z0s(i), z0b(i), h(:, i), NN(:, i), SS(:, i), &
                               xP=xP(:, i))
         else
            call do_turbulence(nlev, dt, D(i), u_taus(i), u_taub(i), z0s(i), z0b(i), h(:, i), NN(:, i), SS(:, i))
         end if
      end do
      call set_turbulence_state(work)
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_turbulence_step_3d(nx, ny, nlev, dt, h, D, u_taus, u_taub, z0s, z0b, NN, SS, xP, has_xp, &
                                        tke3d, eps3d, L3d, num3d, nuh3d, kb3d, epsb3d) bind(c)
      !! One time step of the turbulence closure in every column of a 3D host (all
      !! points that have a column, see [[gotm_c_turbulence_initialize_3d]]). Shapes
      !! are given in Fortran order; in C they are reversed, e.g. (nlev+1, ny, nx).
      !! `kb3d` and `epsb3d` are used only if [[gotm_c_turbulence_state_flags]]
      !! says so (otherwise any address may be passed).
      integer(c_int), value, intent(in) :: nx, ny, nlev, has_xp
         !! Grid size; number of layers; whether `xP` is provided
      real(c_double), value, intent(in) :: dt
         !! Time step (s)
      real(c_double), intent(in) :: h(nx, ny, nlev)
         !! Layer thicknesses (m)
      real(c_double), intent(in) :: D(nx, ny), u_taus(nx, ny), u_taub(nx, ny), z0s(nx, ny), z0b(nx, ny)
         !! Water depth (m), surface and bottom friction velocity (m/s), surface and bottom roughness length (m)
      real(c_double), intent(in) :: NN(nx, ny, 0:nlev), SS(nx, ny, 0:nlev)
         !! Squared buoyancy and shear frequency at the interfaces (1/s^2)
      real(c_double), intent(in) :: xP(nx, ny, 0:nlev)
         !! Extra turbulence production at the interfaces (m^2/s^3), used if has_xp /= 0
      real(c_double), intent(inout) :: tke3d(nx, ny, 0:nlev), eps3d(nx, ny, 0:nlev), L3d(nx, ny, 0:nlev)
         !! Turbulent kinetic energy (m^2/s^2), dissipation rate (m^2/s^3), length scale (m)
      real(c_double), intent(inout) :: num3d(nx, ny, 0:nlev), nuh3d(nx, ny, 0:nlev)
         !! Turbulent viscosity and diffusivity (m^2/s)
      real(c_double), intent(inout) :: kb3d(nx, ny, 0:nlev), epsb3d(nx, ny, 0:nlev)
         !! Buoyancy variance (m^2/s^4) and its destruction rate (m^2/s^5)

      ! A block of up to `block` columns of row j is copied into buffers with the
      ! levels first; reads and writes of the host's arrays are contiguous in x.
      ! The persistent arrays of the work set point into the buffers, column by column.
      real(rk) :: hb(0:nlev, block), NNb(0:nlev, block), SSb(0:nlev, block), xPb(0:nlev, block)
      real(rk), target :: tkeb(0:nlev, block), epsb_(0:nlev, block), Lb(0:nlev, block), numb(0:nlev, block)
      real(rk), target :: nuhb(0:nlev, block), kbb(0:nlev, block), epsbb(0:nlev, block)
      type (type_turbulence_state) :: col
      logical :: hkb, hepsb
      integer :: i, i0, i1, j, k, n, kb, nk
      if (.not. allocated(wet)) stop 'gotm_c_turbulence_step_3d: not initialised for a 3D host'
      if (nx /= size(wet, 1) .or. ny /= size(wet, 2) .or. nlev /= nlev_) &
         stop 'gotm_c_turbulence_step_3d: nx/ny/nlev differ from initialisation'
      hkb = iand(flags, has_kb) /= 0
      hepsb = iand(flags, has_epsb) /= 0
      hb(0, :) = 0._rk
      col = work
      do j = 1, ny
         do i0 = 1, nx, block
            i1 = min(i0 + block - 1, nx)
            if (.not. any(wet(i0:i1, j))) cycle
            n = i1 - i0 + 1
            do k = 0, nlev
               if (k > 0) hb(k, 1:n) = h(i0:i1, j, k)
               NNb(k, 1:n) = NN(i0:i1, j, k)
               SSb(k, 1:n) = SS(i0:i1, j, k)
               if (has_xp /= 0) xPb(k, 1:n) = xP(i0:i1, j, k)
               tkeb(k, 1:n) = tke3d(i0:i1, j, k)
               epsb_(k, 1:n) = eps3d(i0:i1, j, k)
               Lb(k, 1:n) = L3d(i0:i1, j, k)
               numb(k, 1:n) = num3d(i0:i1, j, k)
               nuhb(k, 1:n) = nuh3d(i0:i1, j, k)
               if (hkb) kbb(k, 1:n) = kb3d(i0:i1, j, k)
               if (hepsb) epsbb(k, 1:n) = epsb3d(i0:i1, j, k)
            end do
            do i = 1, n
               if (.not. wet(i0 + i - 1, j)) cycle
               if (poison) call poison_work()
               ! the column: interfaces kb..nlev of the host, as 0..nk
               kb = kbot(i0 + i - 1, j)
               nk = nlev - kb
               hb(kb, i) = 0._rk   ! h(0) of the column (unused)
               if (nk < nlev) then
                  work%cmue1(nk) = cmue1_top
                  work%cmue2(nk) = cmue2_top
               end if
               col%tke(0:nk) => tkeb(kb:nlev, i)
               col%eps(0:nk) => epsb_(kb:nlev, i)
               col%L(0:nk)   => Lb(kb:nlev, i)
               col%num(0:nk) => numb(kb:nlev, i)
               col%nuh(0:nk) => nuhb(kb:nlev, i)
               if (hkb) col%kb(0:nk) => kbb(kb:nlev, i)
               if (hepsb) col%epsb(0:nk) => epsbb(kb:nlev, i)
               call set_turbulence_state(col)
               if (has_xp /= 0) then
                  call do_turbulence(nk, dt, D(i0+i-1, j), u_taus(i0+i-1, j), u_taub(i0+i-1, j), z0s(i0+i-1, j), &
                                     z0b(i0+i-1, j), hb(kb:nlev, i), NNb(kb:nlev, i), SSb(kb:nlev, i), &
                                     xP=xPb(kb:nlev, i))
               else
                  call do_turbulence(nk, dt, D(i0+i-1, j), u_taus(i0+i-1, j), u_taub(i0+i-1, j), z0s(i0+i-1, j), &
                                     z0b(i0+i-1, j), hb(kb:nlev, i), NNb(kb:nlev, i), SSb(kb:nlev, i))
               end if
            end do
            ! points without a column, and interfaces below a column, are written back unchanged
            do k = 0, nlev
               tke3d(i0:i1, j, k) = tkeb(k, 1:n)
               eps3d(i0:i1, j, k) = epsb_(k, 1:n)
               L3d(i0:i1, j, k)   = Lb(k, 1:n)
               num3d(i0:i1, j, k) = numb(k, 1:n)
               nuh3d(i0:i1, j, k) = nuhb(k, 1:n)
               if (hkb) kb3d(i0:i1, j, k) = kbb(k, 1:n)
               if (hepsb) epsb3d(i0:i1, j, k) = epsbb(k, 1:n)
            end do
         end do
      end do
      call set_turbulence_state(work)
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_flush_output() bind(c)
      !! Flush Fortran's standard output and error (before the host redirects them)
      flush(6)
      flush(0)
   end subroutine

!-----------------------------------------------------------------------

   subroutine gotm_c_turbulence_finalize() bind(c)
      !! Release all columns and the turbulence closure
      if (.not. associated(store)) return
      call set_turbulence_state(work)
      if (allocated(columns)) deallocate(columns)
      if (allocated(all_tke)) deallocate(all_tke, all_eps, all_L, all_num, all_nuh)
      if (allocated(all_kb)) deallocate(all_kb)
      if (allocated(all_epsb)) deallocate(all_epsb)
      if (allocated(wet)) deallocate(wet)
      if (allocated(kbot)) deallocate(kbot)
      call clean_turbulence()
      call clean_tridiagonal()
      call store%finalize()
      deallocate(store)
      nullify(store)
      nlev_ = -1
      ncols_ = 0
      flags = 0
      poison = .false.
   end subroutine

   end module gotm_capi_turbulence
