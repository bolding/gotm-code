#include"cppdefs.h"
   module gotm_capi_turbulence
   !! C interface to GOTM's turbulence closure for many water columns
   !!
   !! For host models (3D models, Python) that compute the mean flow themselves and
   !! use only GOTM's turbulence closure. Every column has its own
   !! [[type_turbulence_state]]; the configuration (the `turbulence` section of a
   !! yaml file, or GOTM's defaults) is shared by all columns.
   !!
   !! `tke`, `eps`, `L`, `num` and `nuh` of all columns live in contiguous arrays of
   !! shape (0:nlev, ncols), which the host sees directly: the columns' states point
   !! into them, so nothing is copied.
   !!
   !! The turbulence configuration is module-wide: this interface cannot be used in
   !! the same process as a full GOTM simulation at the same time.

   use, intrinsic :: iso_c_binding
   use turbulence
   use mtridiagonal, only: init_tridiagonal, clean_tridiagonal
   use yaml_settings, only: type_settings

   IMPLICIT NONE
   private

   type (type_settings), pointer, save :: store => null()
   type (type_turbulence_state), save  :: initial_state
   type (type_turbulence_state), allocatable, save :: columns(:)
   real(c_double), allocatable, target, save :: all_tke(:,:), all_eps(:,:), all_L(:,:), all_num(:,:), all_nuh(:,:)
   integer, save :: nlev_ = -1, ncols_ = 0

   contains

   subroutine gotm_c_turbulence_initialize(nlev, ncols, yaml, nyaml) bind(c)
      !! Configure the turbulence closure and create `ncols` columns of `nlev` layers,
      !! all starting from the state after initialisation
      integer(c_int), value,  intent(in) :: nlev, ncols, nyaml
         !! Number of layers; number of columns; length of the yaml path (0: defaults)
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
      call get_turbulence_state(initial_state)

      nlev_ = nlev
      ncols_ = ncols
      allocate(all_tke(0:nlev, ncols), all_eps(0:nlev, ncols), all_L(0:nlev, ncols))
      allocate(all_num(0:nlev, ncols), all_nuh(0:nlev, ncols))
      allocate(columns(ncols))
      do i = 1, ncols
         call clone_turbulence_state(initial_state, columns(i))
         call share(columns(i)%tke, all_tke, i)
         call share(columns(i)%eps, all_eps, i)
         call share(columns(i)%L,   all_L,   i)
         call share(columns(i)%num, all_num, i)
         call share(columns(i)%nuh, all_nuh, i)
      end do
      call set_turbulence_state(initial_state)
   end subroutine

   subroutine share(component, all, i)
      !! Move a state array of column `i` into column `i` of the shared array `all`
      REALTYPE, dimension(:), pointer, contiguous, intent(inout) :: component
         !! State array (allocated by clone_turbulence_state)
      real(c_double), target, intent(inout) :: all(0:, :)
         !! Shared array (0:nlev, ncols)
      integer, intent(in) :: i
         !! Column index
      all(:, i) = component
      deallocate(component)
      component(0:size(all, 1) - 1) => all(:, i)
   end subroutine

   subroutine gotm_c_turbulence_array(name, ptr) bind(c)
      !! Pointer to the shared (0:nlev, ncols) array of `name`: 't' (tke), 'e' (eps),
      !! 'l' (L), 'm' (num) or 'h' (nuh)
      character(kind=c_char), value, intent(in) :: name
         !! One-letter variable code
      type(c_ptr), intent(out) :: ptr
         !! Address of element (0, 1)
      select case (name)
      case ('t'); ptr = c_loc(all_tke(0, 1))
      case ('e'); ptr = c_loc(all_eps(0, 1))
      case ('l'); ptr = c_loc(all_L(0, 1))
      case ('m'); ptr = c_loc(all_num(0, 1))
      case ('h'); ptr = c_loc(all_nuh(0, 1))
      case default; ptr = c_null_ptr
      end select
   end subroutine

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
      if (ncols /= ncols_ .or. nlev /= nlev_) stop 'gotm_c_turbulence_step: ncols/nlev differ from initialisation'
      do i = 1, ncols
         if (mask(i) == 0) cycle
         call set_turbulence_state(columns(i))
         if (has_xp /= 0) then
            call do_turbulence(nlev, dt, D(i), u_taus(i), u_taub(i), z0s(i), z0b(i), h(:, i), NN(:, i), SS(:, i), &
                               xP=xP(:, i))
         else
            call do_turbulence(nlev, dt, D(i), u_taus(i), u_taub(i), z0s(i), z0b(i), h(:, i), NN(:, i), SS(:, i))
         end if
      end do
      call set_turbulence_state(initial_state)
   end subroutine

   subroutine gotm_c_turbulence_finalize() bind(c)
      !! Release all columns and the turbulence closure
      integer :: i
      if (.not. allocated(columns)) return
      call set_turbulence_state(initial_state)
      do i = 1, size(columns)
         ! these point into the shared arrays, which are released below
         nullify(columns(i)%tke, columns(i)%eps, columns(i)%L, columns(i)%num, columns(i)%nuh)
         call free_turbulence_state(columns(i))
      end do
      deallocate(columns, all_tke, all_eps, all_L, all_num, all_nuh)
      call clean_turbulence()
      call clean_tridiagonal()
      call store%finalize()
      deallocate(store)
      nlev_ = -1
      ncols_ = 0
   end subroutine

   end module gotm_capi_turbulence
