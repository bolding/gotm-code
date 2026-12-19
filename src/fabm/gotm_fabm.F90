#include "cppdefs.h"
#include "fabm_version.h"

#if _FABM_API_VERSION_ < 3
#  error GOTM needs FABM 3 or later
#endif

   module gotm_fabm
   !! gotm_fabm --- GOTM's coupling to the Framework for Aquatic Biogeochemical Models (FABM)
   !!
   !! Uses FABM's host API (FABM 3). GOTM transports the FABM state variables
   !! (vertical movement and diffusion), integrates their source terms with one of
   !! its ODE schemes, computes the light field, and applies the feedbacks of
   !! biogeochemistry to the physics (light absorption, albedo, surface drag).
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   use fabm, only: type_fabm_model, fabm_create_model, type_fabm_variable, &
                   type_fabm_interior_variable_id, type_fabm_horizontal_variable_id, type_fabm_scalar_variable_id
   use fabm_types, only: rk, standard_variables, type_interior_standard_variable, &
                         output_none, output_instantaneous, output_time_integrated, &
                         source_get_light_extinction, source_get_albedo, source_get_drag
   use fabm_driver, only: type_base_driver, driver
   use fabm_job, only: type_job

   use field_manager

   use gotm_kinds, only: gotmrk => rk   ! GOTM's real kind; rk here is FABM's

   implicit none

   private

   public configure_gotm_fabm, gotm_fabm_create_model, init_gotm_fabm, init_gotm_fabm_state, start_gotm_fabm
   public set_env_gotm_fabm, do_gotm_fabm, clean_gotm_fabm
   public fabm_calc
   public register_observation
   public calculate_conserved_quantities, total0

   ! Passed through from fabm_types, used by GOTM to provide additional inputs
   public standard_variables

   ! Optional additional forcing
   public fabm_airp          ! air pressure in Pa
   public fabm_julianday     ! Julian day
   public fabm_calendar_date ! Subroutine that computes y/m/d from Julian day

   class (type_fabm_model), pointer, save, public :: model => null() !! The one and only model

   type,extends(type_base_driver) :: type_gotm_driver
   contains
      procedure :: fatal_error => gotm_driver_fatal_error
      procedure :: log_message => gotm_driver_log_message
   end type

   ! State of interior, bottom and surface variables in one array (0:nlev, interior + bottom + surface),
   ! so that GOTM's ODE schemes integrate them together. Bottom values are in row 1, surface values in row nlev.
   real(gotmrk), allocatable, dimension(:,:), public, target :: cc

   type type_1d_state_info !! Observed profile and relaxation times of an interior state variable
      real(gotmrk), pointer, dimension(:) :: obs       => null()
      real(gotmrk), pointer, dimension(:) :: relax_tau => null()
      real(gotmrk), allocatable, dimension(:) :: diff_flux
   end type
   type type_0d_state_info !! Observed value and relaxation time of a bottom or surface state variable
      real(gotmrk), pointer :: obs       => null()
      real(gotmrk), pointer :: relax_tau => null()
   end type
   type (type_1d_state_info), allocatable :: cc_info(:)
   type (type_0d_state_info), allocatable :: cc_ben_info(:), cc_sf_info(:)

   interface register_observation
      module procedure register_interior_observation
      module procedure register_horizontal_observation
      module procedure register_scalar_observation
   end interface

   type (type_fabm_interior_variable_id),   save :: temp_id, salt_id, rho_id, h_id, swr_id, par_id, pres_id, nuh_id, extinction_id
   type (type_fabm_horizontal_variable_id), save :: lon_id, lat_id, windspeed_id, par_sf_id, cloud_id, taub_id, swr_sf_id, &
                                                    albedo_id, drag_id

   ! Jobs that compute the attenuation of PAR (for GOTM's light field, from the current state), the surface
   ! albedo and the surface drag (feedbacks to the physics)
   ! GOTM's own FABM jobs; allocated with each model (FABM's finalize does not reset a job, so
   ! a second simulation in the same process needs new ones)
   type (type_job), pointer :: light_extinction_job => null(), albedo_job => null(), drag_job => null()

   ! Configuration
   real(gotmrk) :: cnpar
   integer  :: w_adv_method, w_adv_discr, ode_method, split_factor
   logical  :: fabm_calc, repair_state, bioshade_feedback, bioalbedo_feedback, biodrag_feedback, freshwater_impact, no_surface

   ! Work arrays: vertical movement, boundary fluxes, diffusion sources, relaxation, layer heights, diffusivity
   real(gotmrk), allocatable, dimension(:,:) :: ws
   real(gotmrk), allocatable, dimension(:)   :: sfl, bfl, Qsour, Lsour, DefaultRelaxTau, cc_old, curh, curnuh, iweights
   logical,  allocatable, dimension(:)   :: cc_transport
   integer,  allocatable, dimension(:)   :: posconc

   ! Environmental variables computed here
   real(gotmrk), allocatable, dimension(:), target :: par, pres, swr, z, nuh_ct

   ! GOTM's variables (set_env_gotm_fabm)
   real(gotmrk), target :: dt, dt_eff   ! external and internal time step
   integer  :: w_adv_ctr            ! scheme for vertical advection of the water (0: off)
   real(gotmrk), pointer, dimension(:) :: nuh, h, bioshade, w, rho
   real(gotmrk), pointer :: precip, evap, bio_drag_scale, bio_albedo
   real(gotmrk), pointer :: I_0, A, g1, g2
   integer,  pointer :: yearday, secondsofday
   real(gotmrk), target  :: decimal_yearday
   real(gotmrk), target  :: calendar_year = 0._gotmrk
   logical  :: fabm_ready
   real(gotmrk), pointer :: fabm_airp
   integer,  pointer :: fabm_julianday

   ! Conserved quantities
   logical               :: check_conservation
   real(gotmrk), allocatable :: local(:,:), total0(:), change_in_total(:)

   integer :: repair_interior_count, repair_surface_count, repair_bottom_count
   logical, save :: compute_light = .false.
   logical, save :: ppdd_checked = .false.   ! check_ppdd done (the first step)

   interface
      subroutine calendar_date_interface(julian,yyyy,mm,dd)
         integer :: julian
         integer :: yyyy,mm,dd
      end subroutine
   end interface
   procedure(calendar_date_interface), pointer :: fabm_calendar_date
   character(len=256), public :: yaml_file = 'fabm.yaml'

   contains

#include "../src/util/ode_solvers_template.F90"

   subroutine configure_gotm_fabm(cfg)
   !! Read the configuration of the GOTM-FABM coupling (section `fabm` of gotm.yaml)
   !!
   !! Whether FABM is used, its configuration file (`yaml_file`), the feedbacks to the physics
   !! (shade, albedo, surface drag), dilution by precipitation and evaporation, repair of the
   !! state, and the numerics: the ODE scheme for the source terms, the number of substeps, the
   !! advection scheme for vertical movement and the implicitness of diffusion.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   use yaml_settings
   use util, only: UPSTREAM, P2, MUSCL, Superbee, P2_PDM

   class (type_settings), intent(inout) :: cfg
      !! Configuration settings object
   type (type_settings), pointer :: branch
   integer, save :: configuration_method  ! save: the settings keep a pointer to it (--write_yaml)
   logical, save :: save_inputs

   LEVEL1 'init_gotm_fabm_yaml'

   call cfg%get(fabm_calc, 'use', 'enable FABM', &
                default=.false.)
   call cfg%get(yaml_file, 'yaml_file', 'FABM configuration file', &
                default='fabm.yaml', display=display_advanced)
   call cfg%get(freshwater_impact, 'freshwater_impact', 'enable dilution/concentration by precipitation/evaporation', &
                default=.true.) ! disable to check mass conservation
   branch => cfg%get_child('feedbacks', 'feedbacks to physics')
   call branch%get(bioshade_feedback, 'shade', 'interior light absorption', &
                default=.false.)
   call branch%get(bioalbedo_feedback, 'albedo', 'surface albedo', &
                default=.false.)
   call branch%get(biodrag_feedback, 'surface_drag', 'surface drag', &
                default=.false.)
   call cfg%get(repair_state, 'repair_state', 'clip state to minimum/maximum boundaries', &
                default=.false.)
   branch => cfg%get_child('numerics', display=display_advanced)
   call branch%get(ode_method, 'ode_method', 'time integration scheme applied to source terms', &
                options=(/ option(1, 'Forward Euler', 'FE'), option(2, 'Runge-Kutta 2', 'RK2'), option(3, 'Runge-Kutta 4', 'RK4'), &
                option(4, 'first-order Patanker', 'Patankar1'), option(5, 'second-order Patanker', 'Patankar2'), option(7, 'first-order modified Patanker', 'MP1'), &
                option(8, 'second-order modified Patanker', 'MP2'), option(10, 'first-order extended modified Patanker', 'EMP1'), &
                option(11, 'second-order extended modified Patankar', 'EMP2') /), default=1)
   call branch%get(split_factor, 'split_factor', 'number of substeps used for source integration', &
                minimum=1,maximum=100,default=1)
   call branch%get(w_adv_discr, 'w_adv_discr', 'vertical advection scheme for settling/rising', options=&
             (/ option(UPSTREAM, 'first-order upstream', 'upstream'), option(P2, 'third-order upstream-biased polynomial', 'P2'), &
                option(Superbee, 'third-order TVD with Superbee limiter', 'Superbee'), option(MUSCL, 'third-order TVD with MUSCL limiter', 'MUSCL'), &
                option(P2_PDM, 'third-order TVD with ULTIMATE QUICKEST limiter', 'P2_PDM') /), default=P2_PDM)
   call branch%get(cnpar, 'cnpar', '"implicitness" of diffusion scheme', '1', &
                minimum=0._gotmrk,default=1._gotmrk)
   branch => cfg%get_child('debug', display=display_advanced)
   call branch%get(no_surface, 'no_surface', 'disable surface processes', &
                default=.false.) ! disables surface exchange; useful to check mass conservation
   ! Settings that no longer have an effect; still read, so that existing gotm.yaml files remain valid
   call branch%get(save_inputs, 'save_inputs', 'no longer used', default=.false., display=display_hidden)
   call cfg%get(configuration_method, 'configuration_method', 'configuration file (only fabm.yaml is supported)', &
                options=(/option(-1, 'auto-detect (fabm.yaml)', 'auto'), option(0, 'fabm.nml (no longer supported)', 'nml'), option(1, 'fabm.yaml', 'yaml')/), &
                default=-1, display=display_hidden)
   if (fabm_calc .and. configuration_method == 0) then
      FATAL 'fabm/configuration_method: fabm.nml is no longer supported by FABM; use fabm.yaml.'
      stop 1
   end if

   if (fabm_calc) then
      LEVEL2 'Reading configuration from:'
      LEVEL3 trim(yaml_file)
   end if
   LEVEL2 'done.'

   end subroutine configure_gotm_fabm

   subroutine gotm_fabm_create_model()
   !! Create the FABM model from its configuration file, and the jobs GOTM needs for its light
   !! field and the feedbacks

   ! Provide FABM with an object for communication with host
   allocate(type_gotm_driver::driver)

   if (.not. fabm_calc) return

   fabm_ready = .false.
   model => fabm_create_model(trim(yaml_file))

   ! Jobs for the attenuation of PAR (from the current state, for GOTM's light field and the bioshade
   ! feedback), the surface albedo and the surface drag. They are created before model%start and run
   ! with model%process; their results are stored, so GOTM reads them with get_interior_data and
   ! get_horizontal_data.
   extinction_id = model%get_interior_variable_id(standard_variables%attenuation_coefficient_of_photosynthetic_radiative_flux)
   albedo_id = model%get_horizontal_variable_id(standard_variables%surface_albedo)
   drag_id = model%get_horizontal_variable_id(standard_variables%surface_drag_coefficient_in_air)
   allocate(light_extinction_job, albedo_job, drag_job)
   call model%job_manager%create(light_extinction_job, 'gotm_light_extinction', source=source_get_light_extinction, &
                                 previous=model%prepare_inputs_job)
   call model%job_manager%create(albedo_job, 'gotm_albedo', source=source_get_albedo, previous=model%finalize_outputs_job)
   call model%job_manager%create(drag_job, 'gotm_drag', source=source_get_drag, previous=model%finalize_outputs_job)
   call light_extinction_job%request_variable(extinction_id%variable, store=.true.)
   call albedo_job%request_variable(albedo_id%variable, store=.true.)
   call drag_job%request_variable(drag_id%variable, store=.true.)

   end subroutine gotm_fabm_create_model

   subroutine init_gotm_fabm(nlev,dt,field_manager)
   !! Set FABM's domain, allocate the state and work arrays and register FABM's variables with the
   !! field manager

   ! Arguments
   integer,                    intent(in)    :: nlev
      !! Number of vertical layers
   real(gotmrk),                   intent(in)    :: dt
      !! Time step (s)
   class (type_field_manager), intent(inout) :: field_manager
      !! Manager object (field_manager)

   integer :: i
   logical :: in_output

   LEVEL1 'post_init_gotm_fabm'

   if (.not. fabm_calc) then
      LEVEL2 'done.'
      return
   end if

   repair_interior_count = 0
   repair_surface_count = 0
   repair_bottom_count = 0

   call model%set_domain(nlev, dt)

   call report_variables('FABM pelagic state variables:', model%interior_state_variables)
   call report_variables('FABM bottom-bound state variables:', model%bottom_state_variables)
   call report_variables('FABM surface-bound state variables:', model%surface_state_variables)
   call report_variables('FABM diagnostic variables defined on the full model domain:', model%interior_diagnostic_variables)
   call report_variables('FABM diagnostic variables defined on a horizontal slice of the model domain:', &
                         model%horizontal_diagnostic_variables)

   select case (ode_method)
      case (1)
         LEVEL2 'Using euler_forward()'
      case (2)
         LEVEL2 'Using runge_kutta_2()'
      case (3)
         LEVEL2 'Using runge_kutta_4()'
      case (4)
         LEVEL2 'Using patankar()'
      case (5)
         LEVEL2 'Using patankar_runge_kutta_2()'
      case (6)
         LEVEL2 'Using patankar_runge_kutta_4()'
      case (7)
         LEVEL2 'Using modified_patankar()'
      case (8)
         LEVEL2 'Using modified_patankar_2()'
      case (9)
         LEVEL2 'Using modified_patankar_4()'
      case (10)
         LEVEL2 'Using emp_1()'
      case (11)
         LEVEL2 'Using emp_2()'
      case default
         error stop "init_gotm_fabm: no valid ode_method specified in gotm.yaml!"
   end select

   ! Identifiers of standard variables that GOTM provides
   temp_id = model%get_interior_variable_id(standard_variables%temperature)
   salt_id = model%get_interior_variable_id(standard_variables%practical_salinity)
   rho_id  = model%get_interior_variable_id(standard_variables%density)
   h_id    = model%get_interior_variable_id(standard_variables%cell_thickness)
   par_id  = model%get_interior_variable_id(standard_variables%downwelling_photosynthetic_radiative_flux)
   swr_id  = model%get_interior_variable_id(standard_variables%downwelling_shortwave_flux)
   pres_id = model%get_interior_variable_id(standard_variables%pressure)
   nuh_id  = model%get_interior_variable_id(type_interior_standard_variable(name='vertical_tracer_diffusivity', units='m2 s-1'))
   lon_id       = model%get_horizontal_variable_id(standard_variables%longitude)
   lat_id       = model%get_horizontal_variable_id(standard_variables%latitude)
   windspeed_id = model%get_horizontal_variable_id(standard_variables%wind_speed)
   par_sf_id    = model%get_horizontal_variable_id(standard_variables%surface_downwelling_photosynthetic_radiative_flux)
   swr_sf_id    = model%get_horizontal_variable_id(standard_variables%surface_downwelling_shortwave_flux)
   cloud_id     = model%get_horizontal_variable_id(standard_variables%cloud_area_fraction)
   taub_id      = model%get_horizontal_variable_id(standard_variables%bottom_stress)

   ! Optional forcing: off until GOTM provides it
   fabm_airp => null()
   fabm_julianday => null()
   fabm_calendar_date => null()

   call init_var_gotm_fabm(nlev)

   ! Register with the field manager
   do i=1,size(model%conserved_quantities)
      call field_manager%register(trim(model%conserved_quantities(i)%name)//'_ini',  model%conserved_quantities(i)%units, &
          trim(model%conserved_quantities(i)%long_name)//' at simulation start', minimum=model%conserved_quantities(i)%minimum, &
          maximum=model%conserved_quantities(i)%maximum, fill_value=model%conserved_quantities(i)%missing_value, &
          no_default_dimensions=.true., dimensions=(/id_dim_lon, id_dim_lat/), data0d=total0(i), category='fabm', &
          output_level=output_level_debug, part_of_state=.true.)
   end do

   do i=1,size(model%interior_state_variables)
      call register_field(field_manager, model%interior_state_variables(i), dimensions=(/id_dim_z/), data1d=cc(1:,i), &
                          part_of_state=.true.)
      call field_manager%register(trim(model%interior_state_variables(i)%name)//'_diff', &
          trim(model%interior_state_variables(i)%units)//'*m/s', &
          'diffusive flux of '//trim(model%interior_state_variables(i)%long_name), &
          dimensions=(/id_dim_zi/), category='fabm', output_level=output_level_debug, used=in_output)
      if (in_output) then
         allocate(cc_info(i)%diff_flux(0:nlev))
         cc_info(i)%diff_flux = 0._gotmrk
         call field_manager%send_data(trim(model%interior_state_variables(i)%name)//'_diff', cc_info(i)%diff_flux)
      end if
   end do
   do i=1,size(model%bottom_state_variables)
      call register_field(field_manager, model%bottom_state_variables(i), data0d=cc(1,size(model%interior_state_variables)+i), &
                          part_of_state=.true.)
   end do
   do i=1,size(model%surface_state_variables)
      call register_field(field_manager, model%surface_state_variables(i), &
         data0d=cc(nlev,size(model%interior_state_variables)+size(model%bottom_state_variables)+i), part_of_state=.true.)
   end do

   check_conservation = .false.
   do i=1,size(model%conserved_quantities)
      call field_manager%register('int_change_in_'//trim(model%conserved_quantities(i)%name), &
         trim(model%conserved_quantities(i)%units)//'*m', &
         'integrated change in '//trim(model%conserved_quantities(i)%long_name), fill_value=-1d20, &
         data0d=change_in_total(i), category='fabm', output_level=output_level_debug, used=in_output)
      if (in_output) check_conservation = .true.
   end do

   ! Diagnostics: registering tells FABM, through their "save" attribute, which ones to compute.
   ! This must be done before model%start.
   do i=1,size(model%interior_diagnostic_variables)
      call register_field(field_manager, model%interior_diagnostic_variables(i), dimensions=(/id_dim_z/), &
                          used=model%interior_diagnostic_variables(i)%save)
   end do
   do i=1,size(model%horizontal_diagnostic_variables)
      call register_field(field_manager, model%horizontal_diagnostic_variables(i), &
                          used=model%horizontal_diagnostic_variables(i)%save)
   end do
   ! Scalar diagnostics (FABM 3) include FABM's own time tracking for time filters and time-step
   ! averages: their "save" attribute is left as FABM set it.
   do i=1,size(model%scalar_diagnostic_variables)
      call register_field(field_manager, model%scalar_diagnostic_variables(i), no_default_dimensions=.true.)
   end do

   LEVEL2 'done.'

   end subroutine init_gotm_fabm

   subroutine report_variables(title, variables)
   !! List FABM variables (name, units, long name) in the log
   !!
   !! Writes `title` and one line per variable.
   character(len=*),           intent(in) :: title
      !! Heading
   class (type_fabm_variable), intent(in) :: variables(:)
      !! FABM variables
   integer :: i
   LEVEL2 title
   do i=1,size(variables)
      LEVEL3 trim(variables(i)%name), '  ', trim(variables(i)%units),'  ', trim(variables(i)%long_name)
   end do
   end subroutine report_variables

   subroutine init_var_gotm_fabm(nlev)
   !! Allocate the state and work arrays
   !!
   !! Allocates the state array `cc` (interior, bottom and surface state in one array) and the
   !! work arrays, and links the variables of GOTM that FABM needs: PAR, shortwave radiation,
   !! pressure, diffusivity, depth and the day of the year.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
   integer :: i, n, nb

   n = size(model%interior_state_variables)
   nb = size(model%bottom_state_variables)

   ! State: interior, bottom and surface variables together (see cc). Wasteful for bottom and surface
   ! variables, but GOTM's multi-step ODE schemes need all values in one array.
   allocate(cc(0:nlev, 1:n + nb + size(model%surface_state_variables)))
   cc = 0._gotmrk
   do i = 1, n
      cc(:, i) = model%interior_state_variables(i)%initial_value
   end do
   do i = 1, nb
      cc(1, n + i) = model%bottom_state_variables(i)%initial_value
   end do
   do i = 1, size(model%surface_state_variables)
      cc(nlev, n + nb + i) = model%surface_state_variables(i)%initial_value
   end do
   call link_state(nlev, cc)

   ! Conserved quantities
   allocate(local(1:nlev,1:size(model%conserved_quantities)))
   allocate(total0(1:size(model%conserved_quantities)))
   total0 = huge(0._gotmrk)
   allocate(change_in_total(1:size(model%conserved_quantities)))
   change_in_total = 0

   ! Observations and relaxation (associated by register_observation)
   allocate(cc_info(1:n))
   allocate(cc_ben_info(1:nb))
   allocate(cc_sf_info(1:size(model%surface_state_variables)))

   ! Vertical movement (m/s, positive upwards) and boundary fluxes
   allocate(ws(0:nlev,1:n))
   ws = 0._gotmrk
   allocate(sfl(1:n))
   sfl = 0._gotmrk
   allocate(bfl(1:n))
   bfl = 0._gotmrk

   allocate(cc_transport(1:n))
   do i=1,n
      cc_transport(i) = .not.model%interior_state_variables(i)%properties%get_logical('disable_transport',default=.false.)
   end do

   ! Light: computed here if FABM needs PAR, shortwave radiation or the attenuation of PAR
   compute_light = model%variable_needs_values(par_id) .or. model%variable_needs_values(swr_id) &
      .or. model%variable_needs_values(extinction_id)
   allocate(par(1:nlev))
   par = 0._gotmrk
   if (model%variable_needs_values(par_id)) call model%link_interior_data(par_id,par)
   allocate(swr(1:nlev))
   swr = 0._gotmrk
   if (model%variable_needs_values(swr_id)) call model%link_interior_data(swr_id,swr)

   ! Pressure, from layer heights and density
   if (model%variable_needs_values(pres_id)) then
      allocate(pres(1:nlev))
      pres = 0._gotmrk
      call model%link_interior_data(pres_id,pres)
   end if

   ! Turbulent diffusivity at layer centres
   if (model%variable_needs_values(nuh_id)) then
      allocate(nuh_ct(1:nlev))
      nuh_ct = 0._gotmrk
      call model%link_interior_data(nuh_id, nuh_ct)
   end if

   ! Depth below the surface, from layer heights
   allocate(z(1:nlev))
   z = 0._gotmrk
   call model%link_interior_data(standard_variables%depth,z)

   ! Day of the year
   decimal_yearday = 0._gotmrk
   calendar_year = 0._gotmrk
   call model%link_scalar(standard_variables%number_of_days_since_start_of_the_year,decimal_yearday)

   ! Work arrays for transport
   allocate(Qsour(0:nlev))
   Qsour = 0._gotmrk
   allocate(Lsour(0:nlev))
   Lsour = 0._gotmrk
   allocate(DefaultRelaxTau(0:nlev))
   DefaultRelaxTau = 1.d15
   allocate(curh(0:nlev))
   curh = 0._gotmrk
   allocate(curnuh(0:nlev))
   curnuh = 0._gotmrk
   allocate(cc_old(1:nlev))
   allocate(iweights(0:nlev))
   iweights = 0._gotmrk

   allocate(posconc(1:n))
   posconc = 0
   do i=1,n
      if (model%interior_state_variables(i)%minimum>=0._gotmrk) posconc(i) = 1
   end do

   end subroutine init_var_gotm_fabm

   subroutine link_state(nlev, state)
   !! Point FABM to the interior, bottom and surface state in `state` (shaped like cc)
   !!
   !! The ODE schemes evaluate the source terms for intermediate states, so FABM is pointed to the
   !! state before each evaluation, and back to `cc` after the time integration.
   integer,  intent(in)         :: nlev
      !! Number of vertical layers
   real(gotmrk), intent(in), target :: state(0:,:)
      !! State (0:nlev, interior + bottom + surface)
   integer :: n, nb
   n = size(model%interior_state_variables)
   nb = size(model%bottom_state_variables)
   call model%link_all_interior_state_data(state(1:nlev, 1:n))
   call model%link_all_bottom_state_data(state(1, n + 1:n + nb))
   call model%link_all_surface_state_data(state(nlev, n + nb + 1:))
   end subroutine link_state

   subroutine register_field(field_manager,variable,dimensions,data0d,data1d,part_of_state,no_default_dimensions,used)
   !! Register a FABM variable with the field manager
   !!
   !! Registers the variable under its FABM name with its units, long name, range and fill value;
   !! variables that FABM does not output by default are registered at debug output level. The
   !! data are given here (`data0d`, `data1d`) when they exist at registration (the state
   !! variables); the data of diagnostics, which FABM allocates in `model%start`, are sent later
   !! (`start_gotm_fabm`).
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   class (type_field_manager), intent(inout) :: field_manager
      !! Manager object (field_manager)
   class (type_fabm_variable), intent(in)    :: variable
      !! FABM variable to register
   integer,  optional,         intent(in)    :: dimensions(:)
      !! Dimension ids of the field
   real(gotmrk), target, optional                :: data0d, data1d(:)
      !! Data (if available now; else it is sent later)
   logical,  optional,         intent(in)    :: part_of_state, no_default_dimensions
      !! Part of the model state (restart); without the default dimensions
   logical,  optional,         intent(out)   :: used
      !! Whether the field is used in output
   integer :: output_level
   output_level = output_level_default
   if (variable%output==output_none) output_level = output_level_debug
   call field_manager%register(variable%name, variable%units, variable%long_name, &
      minimum=variable%minimum, maximum=variable%maximum, fill_value=variable%missing_value, &
      dimensions=dimensions, data0d=data0d, data1d=data1d, category='fabm'//variable%target%owner%get_path(), &
      output_level=output_level, part_of_state=part_of_state, no_default_dimensions=no_default_dimensions, used=used)
   end subroutine register_field

   subroutine register_scalar_observation(scalar_id,data)
   !! Link a scalar input to a FABM variable
   !!
   !! FABM then reads the variable from `data`.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman
   type(type_fabm_scalar_variable_id), intent(inout) :: scalar_id
      !! FABM identifier of the scalar variable
   real(gotmrk), target                                  :: data
      !! Input value
   call model%link_scalar(scalar_id,data)
   end subroutine register_scalar_observation

   subroutine register_interior_observation(id,data,relax_tau)
   !! Link an input profile to a FABM variable: for a state variable, the initial value and, with a
   !! relaxation time, relaxation; otherwise the variable's value

   type(type_fabm_interior_variable_id), intent(inout) :: id
      !! FABM identifier of the interior variable
   real(gotmrk), target, dimension(0:) _CONTIGUOUS_ :: data, relax_tau
      !! Input profile and relaxation times (s)
   integer :: i
   do i=1,size(model%interior_state_variables)
      if (associated(id%variable, model%interior_state_variables(i)%target)) then
         cc_info(i)%obs => data
         cc_info(i)%relax_tau => relax_tau
         return
      end if
   end do
   call model%link_interior_data(id,data(1:))
   end subroutine register_interior_observation

   subroutine register_horizontal_observation(horizontal_id,data,relax_tau)
   !! Link an input value to a horizontal FABM variable: for a bottom or surface state variable, the
   !! initial value and, with a relaxation time, relaxation; otherwise the variable's value

   type(type_fabm_horizontal_variable_id), intent(inout) :: horizontal_id
      !! FABM identifier of the horizontal variable
   real(gotmrk), target :: data, relax_tau
      !! Input value and relaxation time (s)
   integer :: i
   do i=1,size(model%bottom_state_variables)
      if (associated(horizontal_id%variable, model%bottom_state_variables(i)%target)) then
         cc_ben_info(i)%obs => data
         cc_ben_info(i)%relax_tau => relax_tau
         return
      end if
   end do
   do i=1,size(model%surface_state_variables)
      if (associated(horizontal_id%variable, model%surface_state_variables(i)%target)) then
         cc_sf_info(i)%obs => data
         cc_sf_info(i)%relax_tau => relax_tau
         return
      end if
   end do
   call model%link_horizontal_data(horizontal_id,data)
   end subroutine register_horizontal_observation

   subroutine init_gotm_fabm_state(nlev)
   !! Start FABM and set the initial state: FABM's, then values from inputs
   !!
   !! Links the calendar year if a model needs it and starts FABM: from here on every variable
   !! FABM needs must have data. The models then set their initial state, and initial values given
   !! as inputs (`fabm/input` in gotm.yaml) replace it.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   integer,intent(in) :: nlev
      !! Number of vertical layers
   integer :: i, n, nb

   if ( model%variable_needs_values( standard_variables%calendar_year ) ) then
      if ( associated(fabm_calendar_date) .and. associated(fabm_julianday) ) then
         call model%link_scalar( standard_variables%calendar_year, calendar_year )
      end if
   end if

   call start_model()

   ! Initial state from the biogeochemical models
   call model%initialize_interior_state(1,nlev)
   call model%initialize_surface_state()
   call model%initialize_bottom_state()

   ! Initial values from inputs (fabm/input in gotm.yaml) replace them
   n = size(model%interior_state_variables)
   nb = size(model%bottom_state_variables)
   do i=1,n
      if (associated(cc_info(i)%obs)) cc(:,i) = cc_info(i)%obs
   end do
   do i=1,nb
      if (associated(cc_ben_info(i)%obs)) cc(1,n+i) = cc_ben_info(i)%obs
   end do
   do i=1,size(model%surface_state_variables)
      if (associated(cc_sf_info(i)%obs)) cc(nlev,n+nb+i) = cc_sf_info(i)%obs
   end do

   end subroutine init_gotm_fabm_state

   subroutine start_model()
   !! Start FABM: from here on all its variables must have data
   !!
   !! Done once (`fabm_ready`).
   call model%start()
   fabm_ready = .true.
   end subroutine start_model

   subroutine start_gotm_fabm(nlev, field_manager)
   !! Accept the initial state: diagnostics for output, initial totals of conserved quantities
   !!
   !! Sends the data of the diagnostics that are output to the field manager, evaluates the
   !! source terms once so that every diagnostic has an initial value, and stores the initial
   !! totals of the conserved quantities (unless a restart provided them).
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   integer,                    intent(in)    :: nlev
      !! Number of vertical layers
   class (type_field_manager), intent(inout) :: field_manager
      !! Manager object (field_manager)
   integer :: i
   real(gotmrk) :: rhs(1:nlev,1:size(model%interior_state_variables))
   real(gotmrk) :: bottom_flux(size(model%bottom_state_variables)), surface_flux(size(model%surface_state_variables))
   real(gotmrk) :: total(size(model%conserved_quantities))
   real(gotmrk), pointer :: p0d, p1d(:)

   if (.not. fabm_calc) return

   ! FABM now has all state, input and GOTM variables; anything still missing is an error
   if (.not.fabm_ready) call start_model()

   ! Data of the diagnostics that are output. The data go through a pointer variable: passed
   ! directly, the result of a type-bound pointer function can arrive as a temporary copy
   ! (gfortran does this for scalars), and the output would keep the address of that copy.
   do i=1,size(model%interior_diagnostic_variables)
      if (model%interior_diagnostic_variables(i)%save) then
         p1d => model%get_interior_diagnostic_data(i)
         call field_manager%send_data(model%interior_diagnostic_variables(i)%name, p1d)
      end if
   end do
   do i=1,size(model%horizontal_diagnostic_variables)
      if (model%horizontal_diagnostic_variables(i)%save) then
         p0d => model%get_horizontal_diagnostic_data(i)
         call field_manager%send_data(model%horizontal_diagnostic_variables(i)%name, p0d)
      end if
   end do
   do i=1,size(model%scalar_diagnostic_variables)
      if (model%scalar_diagnostic_variables(i)%save) then
         p0d => model%get_scalar_diagnostic_data(i)
         call field_manager%send_data(model%scalar_diagnostic_variables(i)%name, p0d)
      end if
   end do

   ! Pressure, depth, day of the year
   call calculate_derived_input(nlev)

   call model%prepare_inputs(0._gotmrk)

   ! Source terms once, so that all diagnostics have an initial value (rhs is not used)
   rhs = 0._gotmrk
   call model%get_bottom_sources(rhs(1,:),bottom_flux)
   call model%get_surface_sources(rhs(nlev,:),surface_flux)
   call model%get_interior_sources(1,nlev,rhs)
   call model%finalize_outputs()

   ! Totals of conserved quantities, unless provided by a restart
   call calculate_conserved_quantities(nlev, total)
   do i=1,size(model%conserved_quantities)
      if (total0(i) == huge(0._gotmrk)) total0(i) = total(i)
   end do

   end subroutine start_gotm_fabm

   subroutine set_env_gotm_fabm(latitude,longitude,dt_,w_adv_method_,w_adv_ctr_,temp,salt_,rho_,nuh_,h_,w_, &
                                bioshade_,I_0_,cloud,taub,wnd,precip_,evap_,A_,g1_,g2_, &
                                yearday_,secondsofday_,bio_albedo_,bio_drag_scale_)
   !! Give FABM GOTM's physical environment
   !!
   !! Called once: FABM and this module keep pointers to GOTM's variables.

   real(gotmrk), intent(in),target :: latitude,longitude
      !! Latitude and longitude (degrees)
   real(gotmrk), intent(in) :: dt_
      !! Time step (s)
   integer,  intent(in) :: w_adv_method_,w_adv_ctr_
      !! Vertical advection method; discretisation scheme for vertical advection
   real(gotmrk), intent(in),target,dimension(:) _CONTIGUOUS_ :: temp,salt_,rho_,nuh_,h_,w_,bioshade_
      !! Profiles of temperature, salinity, density, diffusivity (0:nlev), layer thickness (0:nlev),
      !! vertical velocity (0:nlev) and bioshade
   real(gotmrk), intent(in),target :: I_0_
      !! Surface short-wave radiation (W/m^2)
   real(gotmrk), intent(in),target :: cloud
      !! Cloud cover fraction (0–1)
   real(gotmrk), intent(in),target :: taub
      !! Bottom stress (Pa)
   real(gotmrk), intent(in),target :: wnd
      !! Wind speed (m/s)
   real(gotmrk), intent(in),target :: precip_, evap_
      !! Precipitation and evaporation (m/s)
   real(gotmrk), intent(in),target :: A_, g1_, g2_
      !! Light: non-visible fraction of shortwave radiation; e-folding depths of non-visible and visible light (m)
   integer,  intent(in),target :: yearday_,secondsofday_
      !! Day of the year; seconds since midnight
   real(gotmrk), intent(in),target :: bio_albedo_,bio_drag_scale_
      !! Albedo due to biogeochemistry; scale factor for surface drag due to biogeochemistry

   if (.not. fabm_calc) return

   call model%link_interior_data  (temp_id,     temp)
   call model%link_interior_data  (salt_id,     salt_)
   call model%link_interior_data  (rho_id,      rho_)
   call model%link_interior_data  (h_id,        h_(2:))
   call model%link_horizontal_data(lon_id,      longitude)
   call model%link_horizontal_data(lat_id,      latitude)
   call model%link_horizontal_data(windspeed_id,wnd)
   call model%link_horizontal_data(par_sf_id,   I_0_)
   call model%link_horizontal_data(swr_sf_id,   I_0_)
   call model%link_horizontal_data(cloud_id,    cloud)
   call model%link_horizontal_data(taub_id,     taub)

   ! GOTM's variables needed in do_gotm_fabm
   nuh      => nuh_        ! turbulent diffusivity, for diffusion of the FABM variables
   h        => h_          ! layer heights, for advection and diffusion
   w        => w_          ! vertical velocity of the water, for advection
   bioshade => bioshade_   ! biogeochemical light absorption: feedback to the physics
   precip   => precip_     ! precipitation, for dilution
   evap     => evap_       ! evaporation, for concentration
   rho      => rho_        ! density, for pressure

   if (biodrag_feedback) then
      bio_drag_scale => bio_drag_scale_
   else
      nullify(bio_drag_scale)
   end if
   if (bioalbedo_feedback) then
      bio_albedo => bio_albedo_
   else
      nullify(bio_albedo)
   end if

   dt = dt_
   w_adv_method = w_adv_method_
   w_adv_ctr = w_adv_ctr_

   ! Internal time step
   dt_eff = dt/split_factor
   call model%link_scalar( standard_variables%maximum_time_step, dt_eff )

   I_0 => I_0_
   A => A_
   g1 => g1_
   g2 => g2_

   yearday => yearday_
   secondsofday => secondsofday_

   end subroutine set_env_gotm_fabm

   subroutine calculate_derived_input(nlev)
   !! Inputs derived from GOTM's variables: layer heights, diffusivity, pressure, depth, day of the year
   !!
   !! Computed before FABM uses them: at the start and in every time step.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   integer, intent(in) :: nlev
      !! Number of vertical layers
   integer :: i
   integer :: yyyy, mm, dd
   real(gotmrk),parameter :: gravity = 9.81_gotmrk
   real(gotmrk) :: p0

   ! Contiguous copies of layer heights and diffusivity, for adv_center and diff_center
   curh   = h
   curnuh = nuh

   if (allocated(pres)) then
      ! Air pressure in dbar (10 kPa)
      if (associated(fabm_airp)) then
          p0 = fabm_airp * 1e-4_gotmrk
      else
          p0 = 10.1325_gotmrk
      end if

      ! Pressure in dbar from layer heights and density
      pres(nlev) = rho(nlev)*curh(nlev)/2
      do i=nlev-1,1,-1
         pres(i) = pres(i+1) + (rho(i)*curh(i)+rho(i+1)*curh(i+1))/2
      end do
      pres(1:nlev) = p0 + pres(1:nlev)*gravity/10000
   end if

   if (allocated(nuh_ct)) then
      do i=1,nlev
         nuh_ct(i) = 0.5_gotmrk * (curnuh(i - 1) + curnuh(i))
      end do
   end if

   ! Depth below the surface (layer centres)
   z(nlev) = curh(nlev)/2
   do i=nlev-1,1,-1
      z(i) = z(i+1) + (curh(i)+curh(i+1))/2
   end do

   ! Day of the year (1 Jan 00:00 = 0)
   decimal_yearday = yearday - 1 + real(secondsofday, gotmrk) / 86400

   ! Calendar year, before prepare_inputs (FABM reads it there)
   if (associated(fabm_calendar_date) .and. associated(fabm_julianday)) then
      call fabm_calendar_date(fabm_julianday, yyyy, mm, dd)
      calendar_year = real(yyyy, gotmrk)
   end if

   end subroutine calculate_derived_input

   subroutine do_gotm_fabm(nlev,itime)
   !! One time step of the FABM variables: freshwater dilution, vertical movement and diffusion,
   !! source terms (with `split_factor` substeps), feedbacks to the physics

   use util,only: flux,Neumann
   integer, intent(in) :: nlev
      !! Number of vertical layers
   real(gotmrk),intent(in),optional :: itime
      !! Model time passed to FABM
   integer, parameter        :: adv_mode_0=0
   integer, parameter        :: adv_mode_1=1
   real(gotmrk),dimension(0:nlev):: ws1d
   real(gotmrk)                  :: dilution
   integer                   :: i, ilev
   integer                   :: split
   real(gotmrk)                  :: bioext
   real(gotmrk)                  :: localexts(1:nlev)
   logical                   :: has_date
   integer                   :: yyyy, mm, dd

   if (.not. fabm_calc) return

   call calculate_derived_input(nlev)
   has_date = associated(fabm_calendar_date) .and. associated(fabm_julianday)
   if (has_date) call fabm_calendar_date(fabm_julianday, yyyy, mm, dd)

   ! Vertical movement (m/s, positive upwards)
   call model%get_vertical_movement(1,nlev,ws(1:nlev,:))

   ! Surface flux due to dilution by precipitation/concentration by evaporation (m/s); fluxes due to
   ! biogeochemical processes are part of the source terms
   sfl = 0._gotmrk
   dilution = precip+evap
   do i=1,size(model%interior_state_variables)
      if (freshwater_impact .and. .not. model%interior_state_variables(i)%no_precipitation_dilution) then
         sfl(i) = sfl(i)-cc(nlev,i)*dilution
      end if
   end do

   ! Vertical advection: movement relative to the water (sinking/floating), and the water's vertical velocity
   ws1d(0   ) = 0._gotmrk
   ws1d(nlev) = 0._gotmrk
   iweights(1:nlev-1) = curh(2:nlev) / ( curh(1:nlev-1) + curh(2:nlev) )
   do i=1,size(model%interior_state_variables)
      if (cc_transport(i)) then
         ws1d(1:nlev-1) = iweights(1:nlev-1)*ws(1:nlev-1,i) + (1._gotmrk-iweights(1:nlev-1))*ws(2:nlev,i)
         call adv_center(nlev,dt,curh,curh,ws1d,flux,flux,0._gotmrk,0._gotmrk,w_adv_discr,adv_mode_1,cc(:,i))
         if (w_adv_method/=0) call adv_center(nlev,dt,curh,curh,w,flux,flux,0._gotmrk,0._gotmrk,w_adv_ctr,adv_mode_0,cc(:,i))
      end if
   end do

   ! Vertical diffusion, with relaxation to observed profiles where given
   do i=1,size(model%interior_state_variables)
      if (cc_transport(i)) then
         if (allocated(cc_info(i)%diff_flux)) cc_old(:) = cc(1:nlev,i)
         if (associated(cc_info(i)%obs)) then
            call diff_center(nlev,dt,cnpar,posconc(i),curh,Neumann,Neumann,&
               sfl(i),bfl(i),curnuh,Lsour,Qsour,cc_info(i)%relax_tau,cc_info(i)%obs,cc(:,i))
         else
            call diff_center(nlev,dt,cnpar,posconc(i),curh,Neumann,Neumann,&
               sfl(i),bfl(i),curnuh,Lsour,Qsour,DefaultRelaxTau,cc(:,i),cc(:,i))
         end if
         if (allocated(cc_info(i)%diff_flux)) then
            do ilev=1,nlev-1
               cc_info(i)%diff_flux(ilev) = (cc_old(ilev) - cc(ilev,i)) * curh(ilev) / dt + cc_info(i)%diff_flux(ilev - 1)
            end do
         end if
      end if
   end do

   call do_repair_state(nlev,'gotm_fabm::do_gotm_fabm, after advection/diffusion')

   ! Source terms
   if (.not. ppdd_checked) then
      ppdd_checked = .true.
      if (ode_method >= 4 .and. ode_method <= 9) call check_ppdd(nlev)
   end if
   do split=1,split_factor
      if (has_date) then
         call model%prepare_inputs(itime, yyyy, mm, dd, real(secondsofday, gotmrk))
      else
         call model%prepare_inputs(itime)
      end if

      ! Light field (self-shading changes with the state)
      if (compute_light) call light(nlev)

      call ode_solver(ode_method,size(cc,2),nlev,dt_eff,cc,right_hand_side_rhs,right_hand_side_ppdd)
      call relax_boundary_states(nlev,dt_eff,cc)

      ! FABM back to the state (the ODE scheme pointed it to intermediate states)
      call link_state(nlev, cc)

      call do_repair_state(nlev,'gotm_fabm::do_gotm_fabm, after time integration')
   end do

   if (check_conservation) then
      call calculate_conserved_quantities(nlev,change_in_total)
      change_in_total = change_in_total - total0
   end if

   ! Feedbacks to the physics
   if (associated(bio_albedo)) then
      call model%process(albedo_job)
      bio_albedo = model%get_horizontal_data(albedo_id)
   end if
   if (associated(bio_drag_scale)) then
      call model%process(drag_job)
      ! FABM gives the sum of the biogeochemical contributions to the drag (0: none); GOTM needs
      ! the factor that scales its drag, as FABM's former fabm_get_drag gave it
      bio_drag_scale = 1._gotmrk + model%get_horizontal_data(drag_id)
   end if
   if (bioshade_feedback) then
      bioext = 0
      call get_light_extinction(nlev, localexts)
      do i = nlev, 1, -1
         bioext = bioext + localexts(i) * curh(i)
         bioshade(i) = exp(-bioext)
      end do
   end if

   call model%finalize_outputs()

   end subroutine do_gotm_fabm

   subroutine get_light_extinction(nlev, extinction)
   !! Attenuation of PAR by biogeochemistry (1/m), from the current state
   !!
   !! Runs GOTM's light-extinction job: the contributions of all models, summed by FABM.
   integer,  intent(in)  :: nlev
      !! Number of vertical layers
   real(gotmrk), intent(out) :: extinction(1:nlev)
      !! Attenuation coefficient per layer (1/m)
   call model%process(light_extinction_job)
   extinction = model%get_interior_data(extinction_id)
   end subroutine get_light_extinction

   subroutine do_repair_state(nlev,location)
   !! Check the state; repair it if allowed (`repair_state`), otherwise stop if it is invalid
   !!
   !! Checks the interior, surface and bottom state. Repairs are counted and reported by
   !! `clean_gotm_fabm`.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   integer,         intent(in) :: nlev
      !! Number of vertical layers
   character(len=*),intent(in) :: location
      !! Source code location identifier
   logical :: valid,tmpvalid
   call model%check_interior_state(1,nlev,repair_state,valid)
   if (repair_state.and..not.valid) repair_interior_count = repair_interior_count + 1
   if (valid .or. repair_state) then
      call model%check_surface_state(repair_state,tmpvalid)
      if (repair_state.and..not.tmpvalid) repair_surface_count = repair_surface_count + 1
      valid = valid.and.tmpvalid
   end if
   if (valid .or. repair_state) then
      call model%check_bottom_state(repair_state,tmpvalid)
      if (repair_state.and..not.tmpvalid) repair_bottom_count = repair_bottom_count + 1
      valid = valid.and.tmpvalid
   end if
   if (.not. (valid .or. repair_state)) then
      LEVEL0 'One or more state variables have an invalid value in ' // trim(location)
      LEVEL0 'To allow GOTM to automatically clip variables to the nearest valid value,'
      LEVEL0 'set repair_state: true in the fabm section of gotm.yaml'
      FATAL 'Model state is invalid and repair is not allowed.'
      stop 1
   end if

   end subroutine do_repair_state

   subroutine check_ppdd(nlev)
   !! The schemes with production and destruction terms (`ode_method` 4 to 9) need models that
   !! provide them (`do_ppdd`). A model that gives only rates (`do`) has no interior processes in
   !! these schemes, silently. So once, at the first step: the net of production and destruction
   !! must equal the rates for every interior variable; otherwise stop.
   integer, intent(in) :: nlev
      !! Number of vertical layers
   real(gotmrk), allocatable :: rhs(:,:), pp(:,:,:), dd(:,:,:)
   real(gotmrk) :: scale
   integer :: i, n, nbad
   character(len=1024) :: names

   n = size(model%interior_state_variables)
   if (n == 0) return
   allocate(rhs(1:nlev,n), pp(1:nlev,n,n), dd(1:nlev,n,n))
   call link_state(nlev, cc)
   rhs = 0._gotmrk
   pp = 0._gotmrk
   dd = 0._gotmrk
   call model%get_interior_sources(1,nlev,rhs)
   call model%get_interior_sources(1,nlev,pp,dd)
   nbad = 0
   names = ''
   do i=1,n
      scale = maxval(abs(rhs(:,i)))
      if (scale == 0._gotmrk) cycle
      if (maxval(abs(rhs(:,i) - (sum(pp(:,i,:),2) - sum(dd(:,i,:),2)))) > 1.e-6_gotmrk*scale) then
         nbad = nbad + 1
         if (len_trim(names) < 900) names = trim(names)//' '//trim(model%interior_state_variables(i)%name)
      end if
   end do
   if (nbad > 0) then
      LEVEL0 'FATAL ERROR: fabm: numerics: ode_method ',ode_method,' (a Patankar scheme) needs production and'
      LEVEL0 'destruction terms, but the model gives only rates for:',trim(names)
      LEVEL0 'Use FE, RK2, RK4, EMP1 or EMP2 for this model.'
      stop 1
   end if
   end subroutine check_ppdd

   subroutine relax_boundary_states(nlev, dt, cc)
   !! Relaxation of bottom and surface state variables to observed values, after the source terms
   !!
   !! Variables given as inputs (`fabm/input`) are relaxed with their time scale (`relax_tau`):
   !! \(c \leftarrow c_{obs} + (c - c_{obs})\, e^{-\Delta t/\tau}\), the exact solution of
   !! \(\mathrm{d}c/\mathrm{d}t = (c_{obs} - c)/\tau\). Stable for any \(\tau\); inside the
   !! explicit ODE schemes the relaxation was stable only for \(\tau\) well above \(\Delta t\)
   !! (the interior variables are relaxed implicitly with the diffusion).
   integer,  intent(in)    :: nlev
      !! Number of vertical layers
   real(gotmrk), intent(in)    :: dt
      !! Time step (s)
   real(gotmrk), intent(inout) :: cc(0:,:)
      !! State
   integer :: i, n, nb
   n = size(model%interior_state_variables)
   nb = size(model%bottom_state_variables)
   do i=1,nb
      if (associated(cc_ben_info(i)%obs)) then
         if (cc_ben_info(i)%relax_tau < 1.e15_gotmrk) cc(1,n+i) = cc_ben_info(i)%obs &
            + (cc(1,n+i) - cc_ben_info(i)%obs)*exp(-dt/cc_ben_info(i)%relax_tau)
      end if
   end do
   do i=1,size(model%surface_state_variables)
      if (associated(cc_sf_info(i)%obs)) then
         if (cc_sf_info(i)%relax_tau < 1.e15_gotmrk) cc(nlev,n+nb+i) = cc_sf_info(i)%obs &
            + (cc(nlev,n+nb+i) - cc_sf_info(i)%obs)*exp(-dt/cc_sf_info(i)%relax_tau)
      end if
   end do
   end subroutine relax_boundary_states

   subroutine right_hand_side_rhs(first,numc,nlev,cc,rhs)
   !! Source terms as temporal derivatives
   !!
   !! Called by the ODE scheme, possibly several times per step for intermediate states. The
   !! fluxes of the bottom and surface processes into the water are spread over the bottom and
   !! surface layers; observed boundary states are relaxed to.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   logical, intent(in) :: first
      !! First stage of a (multi-stage) scheme
   integer, intent(in) :: numc
      !! Number of components
   integer, intent(in) :: nlev
      !! Number of vertical layers
   real(gotmrk), intent(in) :: cc(0:nlev,1:numc)
      !! State
   real(gotmrk), intent(out) :: rhs(0:nlev,1:numc)
      !! Temporal derivatives
   integer :: n, nb

   n = size(model%interior_state_variables)
   nb = size(model%bottom_state_variables)
   call link_state(nlev, cc)

   ! Intermediate states of multi-stage schemes must be valid
   if (.not. first) call do_repair_state(nlev,'gotm_fabm::right_hand_side_rhs')

   ! Models add to the derivatives
   rhs = 0._gotmrk

   ! Bottom processes; fluxes into the water are spread over the bottom layer
   call model%get_bottom_sources(rhs(1,1:n),rhs(1,n+1:n+nb))
   rhs(1,1:n) = rhs(1,1:n)/curh(1)

   if (.not.no_surface) then
      ! Surface processes; fluxes into the water are spread over the surface layer
      call model%get_surface_sources(rhs(nlev,1:n),rhs(nlev,n+nb+1:))
      rhs(nlev,1:n) = rhs(nlev,1:n)/curh(nlev)
   end if

   ! Interior processes
   call model%get_interior_sources(1,nlev,rhs(1:nlev,1:n))

   end subroutine right_hand_side_rhs

   subroutine right_hand_side_ppdd(first,numc,nlev,cc,pp,dd)
   !! Source terms as production and destruction matrices ([Burchard et al. (2003)](../page/bibliography.html#Burchardetal2003b))
   !!
   !! As `right_hand_side_rhs`, for the positive and conservative (Patankar) schemes.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   logical,  intent(in) :: first
      !! First stage of a (multi-stage) scheme
   integer,  intent(in) :: numc
      !! Number of components
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(gotmrk), intent(in) :: cc(0:nlev,1:numc)
      !! State
   real(gotmrk), intent(out),dimension(0:nlev,1:numc,1:numc) :: pp,dd
      !! Production and destruction matrices
   real(gotmrk) :: rate(0:nlev,1:numc)
   integer :: i, n, nb

   n = size(model%interior_state_variables)
   nb = size(model%bottom_state_variables)
   call link_state(nlev, cc)

   if (.not. first) call do_repair_state(nlev,'gotm_fabm::right_hand_side_ppdd')

   pp = 0._gotmrk
   dd = 0._gotmrk

   ! Bottom processes; fluxes into the water are spread over the bottom layer
   call model%get_bottom_sources(pp(1,:,:),dd(1,:,:),n)
   pp(1,1:n,:) = pp(1,1:n,:)/curh(1)
   dd(1,1:n,:) = dd(1,1:n,:)/curh(1)

   ! Surface processes are rates, not exchanges between variables: positive parts go on the
   ! diagonal of pp, negative parts on the diagonal of dd (as rate/concentration times concentration).
   ! The relaxation of bottom and surface states follows the ODE step (relax_boundary_states).
   rate = 0._gotmrk
   if (.not.no_surface) then
      call model%get_surface_sources(rate(nlev,1:n),rate(nlev,n+nb+1:))
      rate(nlev,1:n) = rate(nlev,1:n)/curh(nlev)
   end if
   do i=1,numc
      pp(:,i,i) = pp(:,i,i) + max(rate(:,i), 0._gotmrk)
      dd(:,i,i) = dd(:,i,i) + max(-rate(:,i), 0._gotmrk)
   end do

   ! Interior processes
   call model%get_interior_sources(1,nlev,pp(1:nlev,1:n,1:n),dd(1:nlev,1:n,1:n))

   end subroutine right_hand_side_ppdd

   subroutine light(nlev)
   !! Light over the column: PAR and shortwave radiation from surface shortwave radiation, background and
   !! biogeochemical attenuation (at layer centres)

   integer, intent(in) :: nlev
      !! Number of vertical layers
   integer :: i
   real(gotmrk) :: bioext
   real(gotmrk) :: localexts(1:nlev)

   bioext = 0
   call get_light_extinction(nlev, localexts)
   do i=nlev,1,-1
      ! extinction of the upper half of the layer
      bioext = bioext+localexts(i)*curh(i)/2
      par(i) = I_0*(1-A)*exp(-z(i)/g2-bioext)
      swr(i) = par(i)+I_0*A*exp(-z(i)/g1)
      ! extinction of the lower half of the layer
      bioext = bioext+localexts(i)*curh(i)/2
   end do
   end subroutine light

   subroutine clean_gotm_fabm
   !! Report and release memory
   !!
   !! Reports the number of state repairs, finalizes FABM and deallocates everything, so that
   !! another simulation can follow in the same process.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   if (.not. fabm_calc) return

   LEVEL1 'clean_gotm_fabm'

   if (repair_state) then
      LEVEL1 'FABM interior state was repaired',repair_interior_count,'times.'
      LEVEL1 'FABM surface state was repaired',repair_surface_count,'times.'
      LEVEL1 'FABM bottom state was repaired',repair_bottom_count,'times.'
   end if

   if (associated(model)) then
      call model%finalize()
      deallocate(model)
      if (associated(light_extinction_job)) deallocate(light_extinction_job)
      if (associated(albedo_job))           deallocate(albedo_job)
      if (associated(drag_job))             deallocate(drag_job)
   end if

   ppdd_checked = .false.

   if (allocated(cc))          deallocate(cc)
   if (allocated(cc_info))     deallocate(cc_info)
   if (allocated(cc_ben_info)) deallocate(cc_ben_info)
   if (allocated(cc_sf_info))  deallocate(cc_sf_info)

   if (allocated(ws))              deallocate(ws)
   if (allocated(sfl))             deallocate(sfl)
   if (allocated(bfl))             deallocate(bfl)
   if (allocated(Qsour))           deallocate(Qsour)
   if (allocated(Lsour))           deallocate(Lsour)
   if (allocated(DefaultRelaxTau)) deallocate(DefaultRelaxTau)
   if (allocated(curh))            deallocate(curh)
   if (allocated(curnuh))          deallocate(curnuh)
   if (allocated(cc_old))          deallocate(cc_old)
   if (allocated(cc_transport))    deallocate(cc_transport)
   if (allocated(iweights))        deallocate(iweights)
   if (allocated(posconc))         deallocate(posconc)
   if (allocated(local))           deallocate(local)
   if (allocated(total0))          deallocate(total0)
   if (allocated(change_in_total)) deallocate(change_in_total)

   if (allocated(par))    deallocate(par)
   if (allocated(swr))    deallocate(swr)
   if (allocated(pres))   deallocate(pres)
   if (allocated(z))      deallocate(z)
   if (allocated(nuh_ct)) deallocate(nuh_ct)

   nullify(nuh, h, bioshade, w, rho, precip, evap, bio_drag_scale, bio_albedo, I_0, A, g1, g2, yearday, secondsofday)

   LEVEL1 'done.'

   end subroutine clean_gotm_fabm

   subroutine gotm_driver_fatal_error(self,location,message)
   !! Report a fatal error from FABM and stop
   !!
   !! Called by FABM through GOTM's FABM driver.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman
   class (type_gotm_driver), intent(inout) :: self
      !! Object instance (type_gotm_driver)
   character(len=*),  intent(in) :: location
      !! Source code location identifier
   character(len=*),  intent(in) :: message
      !! Error message
   FATAL trim(location)//': '//trim(message)
   stop 1
   end subroutine gotm_driver_fatal_error

   subroutine gotm_driver_log_message(self,message)
   !! Write a log message from FABM
   !!
   !! Called by FABM through GOTM's FABM driver.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman
   class (type_gotm_driver), intent(inout) :: self
      !! Object instance (type_gotm_driver)
   character(len=*),  intent(in) :: message
      !! Message
   STDOUT trim(message)
   end subroutine gotm_driver_log_message

   subroutine calculate_conserved_quantities(nlev,total)
   !! Depth-integrated totals of the conserved quantities
   !!
   !! The interior values times the layer thicknesses, plus the surface and bottom values (per m^2).
   integer,  intent(in)  :: nlev
      !! Number of vertical layers
   real(gotmrk), intent(out) :: total(:)
      !! Totals (per m^2)
   integer :: n

   ! At the bottom and surface (per m^2)
   call model%get_horizontal_conserved_quantities(total)

   call model%get_interior_conserved_quantities(1,nlev,local)
   do n=1,size(model%conserved_quantities)
      ! h has lower bound 1 here, while GOTM's array starts at 0: element k of GOTM's h is h(k+1)
      total(n) = total(n) + sum(h(2:nlev+1)*local(1:nlev,n))
   end do
   end subroutine calculate_conserved_quantities

   end module gotm_fabm

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
