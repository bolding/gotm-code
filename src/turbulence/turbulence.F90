#include"cppdefs.h"
   module turbulence
   !! The turbulence closures of GOTM - it's all in here ...
   !!
   !! In this module, variables of the turbulence model and some
   !! member functions to manipulate them are defined. The key-functions
   !! are `init_turbulence()`, which initialises the model, and
   !! `do_turbulence()`, which manages the time step for the
   !! whole procedure. These two functions are the only "public" member
   !! functions i.e. they are callable from outside the module.
   !! There are many more internal functions, for
   !! which descriptions are provided seperately.
   !!
   !! It should be pointed out that the turbulence module of GOTM may be used in
   !! combination with virtually any shallow-wate 3-D circulation model
   !! using a structured grid in the vertical direction.
   !! To this end, a clear interface separating the mean flow and the turbulence
   !! part of GOTM is required. Vertical columns of the three-dimensional fields have
   !! to be copied into one-dimensional vectors, which are passed to GOTM. With the help
   !! of this information, GOTM updates the turbulent fields and returns one-dimensional
   !! vectors of the turbulent diffusivities and/or the turbulent fluxes to the 3-D model.
   !! The "door" between the 3-D model and GOTM is the function `do_turbulence()`,
   !! which has been designed with these ideas in mind.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Hans Burchard, Manuel Ruiz Villarreal, Lars Umlauf
   use gotm_kinds, only: rk

   IMPLICIT NONE

   private
   public init_turbulence,post_init_turbulence,do_turbulence
   public k_bc,q2over2_bc,epsilon_bc,omega_bc,psi_bc,q2l_bc
   public clean_turbulence, stability_functions_level1
   public type_turbulence_state, get_turbulence_state, set_turbulence_state
   public clone_turbulence_state, free_turbulence_state
#ifdef _PRINTSTATE_
   public print_state_turbulence
#endif

   interface init_turbulence
      module procedure init_turbulence_nml
      module procedure init_turbulence_yaml
   end interface

   real(rk), public, dimension(:), pointer, contiguous :: tke => null(), eps => null(), L => null() !! TKE, rate of dissipation, turbulent length-scale
   real(rk), public, dimension(:), pointer, contiguous   :: tkeo => null() !! TKE at old time level
   real(rk), public, dimension(:), pointer, contiguous   :: kb => null(), epsb => null() !! buoyancy variance and its destruction
   real(rk), public, dimension(:), pointer, contiguous   :: P => null(), B => null(), Pb => null() !! shear and buoyancy production of tke and buoyancy variance
   real(rk), public, dimension(:), pointer, contiguous   :: Px => null() !! extra production term
   real(rk), public, dimension(:), pointer, contiguous   :: PSTK => null() !! Stokes production
   real(rk), public, dimension(:), pointer, contiguous :: num => null() !! turbulent diffusivities of momentum, temperature, salinity
   real(rk), public, dimension(:), pointer, contiguous :: nuh => null()
   real(rk), public, dimension(:), pointer, contiguous         :: nus => null()
   real(rk), public, dimension(:), pointer, contiguous         :: nucl => null() !! turbulent eddy coefficient for momentum flux down Stokes gradient in second moment closures with Craik-Leibovich vortex force in the algebraic Reynolds stress and flux models.
   real(rk), public, dimension(:), pointer, contiguous   :: gamu => null(), gamv => null() !! non-local fluxes of momentum
   real(rk), public, dimension(:), pointer, contiguous   :: gamb => null(), gamh => null(), gams => null() !! non-local fluxes of buoyancy, temperature, salinity
   real(rk), public, dimension(:), pointer, contiguous   :: cmue1 => null(), cmue2 => null(), cmue3 => null() !! non-dimensional  stability functions
   real(rk), public, dimension(:), pointer, contiguous   :: sq_var => null(), sl_var => null() !! spatially varying sq and sl for q2over2 and lengthscale
   real(rk), public, dimension(:), pointer, contiguous   :: gam => null() !! non-dimensional counter-gradient term
   real(rk), public, dimension(:), pointer, contiguous   :: as => null(), an => null(), at => null() !! alpha_M, alpha_N, and alpha_B
   real(rk), public, dimension(:), pointer, contiguous   :: av => null(), aw => null() !! alpha_V, alpha_W dimensionless Stokes-Eulerian cross-shear and Stokes shear^2
   real(rk), public, dimension(:), pointer, contiguous   :: SPF => null() !! surface proximity function
   real(rk), public, dimension(:), pointer, contiguous   :: r => null() !! time scale ratio r
   real(rk), public, dimension(:), pointer, contiguous   :: Rig => null() !! the gradient Richardson number
   real(rk), public, dimension(:), pointer, contiguous   :: uu => null(), vv => null(), ww => null() !! turbulent velocity variances

   type type_turbulence_state
      !! The state of the turbulence model in one water column: the arrays that
      !! change during a simulation. Configuration and model constants (the scalars
      !! of this module) are shared by all columns.
      !!
      !! The module-level arrays (`tke`, `eps`, `num`, ...) point to the arrays of the
      !! *current* state, so existing code that uses them works unchanged. Several
      !! columns are run by making each column's state current before its step
      !! ([[set_turbulence_state]]); this re-points the arrays, it copies nothing.
      real(rk), dimension(:), pointer, contiguous :: tke => null()
      real(rk), dimension(:), pointer, contiguous :: eps => null()
      real(rk), dimension(:), pointer, contiguous :: L => null()
      real(rk), dimension(:), pointer, contiguous :: tkeo => null()
      real(rk), dimension(:), pointer, contiguous :: kb => null()
      real(rk), dimension(:), pointer, contiguous :: epsb => null()
      real(rk), dimension(:), pointer, contiguous :: P => null()
      real(rk), dimension(:), pointer, contiguous :: B => null()
      real(rk), dimension(:), pointer, contiguous :: Pb => null()
      real(rk), dimension(:), pointer, contiguous :: Px => null()
      real(rk), dimension(:), pointer, contiguous :: PSTK => null()
      real(rk), dimension(:), pointer, contiguous :: num => null()
      real(rk), dimension(:), pointer, contiguous :: nuh => null()
      real(rk), dimension(:), pointer, contiguous :: nus => null()
      real(rk), dimension(:), pointer, contiguous :: nucl => null()
      real(rk), dimension(:), pointer, contiguous :: gamu => null()
      real(rk), dimension(:), pointer, contiguous :: gamv => null()
      real(rk), dimension(:), pointer, contiguous :: gamb => null()
      real(rk), dimension(:), pointer, contiguous :: gamh => null()
      real(rk), dimension(:), pointer, contiguous :: gams => null()
      real(rk), dimension(:), pointer, contiguous :: cmue1 => null()
      real(rk), dimension(:), pointer, contiguous :: cmue2 => null()
      real(rk), dimension(:), pointer, contiguous :: cmue3 => null()
      real(rk), dimension(:), pointer, contiguous :: sq_var => null()
      real(rk), dimension(:), pointer, contiguous :: sl_var => null()
      real(rk), dimension(:), pointer, contiguous :: gam => null()
      real(rk), dimension(:), pointer, contiguous :: as => null()
      real(rk), dimension(:), pointer, contiguous :: an => null()
      real(rk), dimension(:), pointer, contiguous :: at => null()
      real(rk), dimension(:), pointer, contiguous :: av => null()
      real(rk), dimension(:), pointer, contiguous :: aw => null()
      real(rk), dimension(:), pointer, contiguous :: SPF => null()
      real(rk), dimension(:), pointer, contiguous :: r => null()
      real(rk), dimension(:), pointer, contiguous :: Rig => null()
      real(rk), dimension(:), pointer, contiguous :: uu => null()
      real(rk), dimension(:), pointer, contiguous :: vv => null()
      real(rk), dimension(:), pointer, contiguous :: ww => null()
   end type type_turbulence_state

   real(rk), public                              :: cm0,cmsf,cde,rcm, b1 !! some additional constants
   real(rk), public                              :: Prandtl0 !! Prandtl-number in neutrally stratified flow
   real(rk), public                              :: craig_m,sig_e0 !! parameters for wave-breaking
   integer, public                               :: turb_method !! the 'turbulence' settings
   integer, public                               :: tke_method
   integer, public                               :: len_scale_method
   integer, public                               :: stab_method
   integer, public                               :: k_ubc !! the 'bc' settings
   integer, public                               :: k_lbc
   integer, public                               :: kb_ubc
   integer, public                               :: kb_lbc
   integer, public                               :: psi_ubc
   integer, public                               :: psi_lbc
   integer, public                               :: ubc_type
   integer, public                               :: lbc_type
   real(rk), public                              :: cm0_fix !! the 'turb_param' settings
   real(rk), public                              :: Prandtl0_fix
   real(rk), public                              :: cw
   logical                                       :: compute_kappa
   real(rk), public                              :: kappa
   logical                                       :: compute_c3
   real(rk)                                      :: ri_st
   logical,  public                              :: length_lim
   real(rk), public                              :: galp
   real(rk), public                              :: const_num
   real(rk), public                              :: const_nuh
   real(rk), public                              :: k_min
   real(rk), public                              :: eps_min
   real(rk), public                              :: kb_min
   real(rk), public                              :: epsb_min
   logical                                       :: compute_param !! the 'generic' settings
   real(rk), public                              :: gen_m
   real(rk), public                              :: gen_n
   real(rk), public                              :: gen_p
   real(rk), public                              :: cpsi1
   real(rk), public                              :: cpsi2
   real(rk), public                              :: cpsi3minus
   real(rk), public                              :: cpsi3plus
   real(rk), public                              :: cpsix
   real(rk), public                              :: cpsi4
   real(rk)                                      :: sig_kpsi
   real(rk), public                              :: sig_psi
   real(rk)                                      :: gen_d
   real(rk)                                      :: gen_alpha
   real(rk)                                      :: gen_l
   real(rk), public                              :: ce1 !! the 'keps' settings
   real(rk), public                              :: ce2
   real(rk), public                              :: ce3minus
   real(rk), public                              :: ce3plus
   real(rk), public                              :: cex
   real(rk), public                              :: ce4
   real(rk), public                              :: sig_k
   real(rk), public                              :: sig_e
   logical,  public                              :: sig_peps
   real(rk), public                              :: cw1 !! the 'kw' settings
   real(rk), public                              :: cw2
   real(rk), public                              :: cw3minus
   real(rk), public                              :: cw3plus
   real(rk), public                              :: cwx
   real(rk), public                              :: cw4
   real(rk), public                              :: sig_kw   
   real(rk), public                              :: sig_w
   real(rk), public                              :: e1 !! the 'my' settings
   real(rk), public                              :: e2
   real(rk), public                              :: e3
   real(rk), public                              :: ex
   real(rk), public                              :: e6
   real(rk), public                              :: sq
   real(rk), public                              :: sl
   integer,  public                              :: my_length
   logical,  public                              :: new_constr
   integer                                       ::  scnd_method !! the 'scnd' settings
   integer                                       ::  kb_method
   integer                                       ::  epsb_method
   integer                                       ::  scnd_coeff
   real(rk) ,public                              ::  cc1
   real(rk), public                              ::  ct1,ctt
   real(rk), public                              ::  cc2,cc3,cc4,cc5,cc6
   real(rk), public                              ::  ct2,ct3,ct4,ct5
   real(rk), public                              ::  a1,a2,a3,a4,a5 !! the a_i's for the ASM
   real(rk), public                              ::  at1,at2,at3,at4,at5
   integer,  public                              :: iw_model !! the 'iw' settings
   real(rk), public                              :: alpha
   real(rk), public                              :: klimiw
   real(rk), public                              :: rich_cr
   real(rk), public                              :: numiw
   real(rk), public                              :: nuhiw
   real(rk), public                              :: numshear
   integer, parameter, public                    :: no_model=0 !! general outline of the turbulence model
   integer, parameter, public                    :: algebraic=1
   integer, parameter, public                    :: first_order=2
   integer, parameter, public                    :: second_order=3
   integer, parameter, public                    :: tke_local_eq=1 !! method to update TKE
   integer, parameter, public                    :: tke_keps=2
   integer, parameter, public                    :: tke_MY=3
   integer, parameter, public                    :: Constant=1 !! stability functions
   integer, parameter, public                    :: Munk_Anderson=2
   integer, parameter, public                    :: Schumann_Gerz=3
   integer, parameter, public                    :: ICON=4 !! ICON stability functions (Brueggemann et al., 2024)
   integer, parameter, public                    :: Parabolic=1 !! method to update length scale
   integer, parameter, public                    :: Triangular=2
   integer, parameter, public                    :: Xing_Davies=3
   integer, parameter, public                    :: Robert_Ouellet=4
   integer, parameter, public                    :: Blackadar=5
   integer, parameter, public                    :: Bougeault_Andre=6
   integer, parameter, public                    :: diss_eq=8
   integer, parameter, public                    :: omega_eq=11
   integer, parameter, public                    :: length_eq=9
   integer, parameter, public                    :: generic_eq=10
   integer, parameter, public                    :: Dirichlet=0 !! boundary conditions
   integer, parameter, public                    :: Neumann=1
   integer, parameter, public                    :: viscous=0
   integer, parameter, public                    :: logarithmic=1
   integer, parameter, public                    :: injection=2
   integer, parameter                            :: quasi_Eq=1 !! type of second-order model
   integer, parameter                            :: weak_Eq_Kb_Eq=2
   integer, parameter                            :: weak_Eq_Kb=3
   integer, parameter                            :: quasi_Eq_H15=4
   integer, parameter                            :: kb_algebraic=1 !! method to solve equation for k_b
   integer, parameter                            :: kb_dynamic=2
   integer, parameter                            :: epsb_algebraic=1 !! method to solve equation for epsilon_b
   integer, parameter                            :: epsb_dynamic=2
   integer, parameter                            :: LIST        = 0 !! coefficients of second-order model
   integer, parameter                            :: GL78        = 1
   integer, parameter                            :: MY82        = 2
   integer, parameter                            :: KC94        = 3
   integer, parameter                            :: LDOR96      = 4
   integer, parameter                            :: CHCD01A     = 5
   integer, parameter                            :: CHCD01B     = 6
   integer, parameter                            :: CCH02       = 7

   contains

   subroutine init_turbulence_nml(namlst,fn,nlev)
   !! Initialise the turbulence module from a file `fn` (`gotmturb.nml`, used by GETM)
   !!
   !! Initialises all turbulence related stuff. This routine reads the
   !! configuration and allocates memory for turbulence related vectors.
   !! The core consists of calls to the the internal functions
   !! `generate_model()` and `analyse_model()`, discussed in
   !! great detail in [[generate_model]] and [[analyse_model]], respectively.
   !! The former function computes the model coefficients for the generic two-equation
   !! model (see [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003)) from physically motivated quantities
   !! like the von Kármán constant, \(\kappa\), the decay rate in homogeneous
   !! turbulence, \(d\), the steady-state Richardson number, \(Ri_{st}\),
   !! and many others. The latter function does the inverse:
   !! it computes the physically motivated quantities from the model constants
   !! of any model currently available in GOTM.
   !! After the call to either function, all relevant model parameters
   !! are known to GOTM.
   !! Then, the function `report_model()` is called, which displays all
   !! results on the screen.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Hans Burchard, Manuel Ruiz Villarreal, Lars Umlauf

   IMPLICIT NONE

   ! Arguments
   integer,          intent(in) :: namlst
      !! Namelist file unit number
   character(len=*), intent(in) :: fn
      !! File name
   integer, optional,intent(in) :: nlev
      !! Number of vertical layers
   integer                            :: rc
   namelist /turbulence/    turb_method,tke_method,            &
                            len_scale_method,stab_method
   namelist /bc/            k_ubc,k_lbc,kb_ubc,kb_lbc,         &
                            psi_ubc,psi_lbc,                   &
                            ubc_type,lbc_type
   namelist /turb_param/    cm0_fix,Prandtl0_fix,cw,           &
                            compute_kappa,kappa,               &
                            compute_c3,ri_st,length_lim,galp,  &
                            const_num,const_nuh,k_min,eps_min, &
                            kb_min,epsb_min
   namelist /generic/       compute_param,gen_m,gen_n,gen_p,   &
                            cpsi1,cpsi2,cpsi3minus,cpsi3plus,cpsix,cpsi4, &
                            sig_kpsi,sig_psi,                  &
                            gen_d,gen_alpha,gen_l
   namelist /keps/          ce1,ce2,ce3minus,ce3plus,cex,ce4,  &
                            sig_k,sig_e,sig_peps
   namelist /kw/            cw1,cw2,cw3minus,cw3plus,cwx,cw4,  &
                            sig_kw,sig_w   
   namelist /my/            e1,e2,e3,ex,e6,sq,sl,my_length, new_constr
   namelist /scnd/          scnd_method,kb_method,epsb_method, &
                            scnd_coeff,                        &
                            cc1,cc2,cc3,cc4,cc5,cc6,           &
                            ct1,ct2,ct3,ct4,ct5,ctt
   namelist /iw/            iw_model,alpha,klimiw,rich_cr,     &
                            numiw,nuhiw,numshear
   LEVEL1 'init_turbulence_nml'

   a1 = 0._rk
   a2 = 0._rk
   a3 = 0._rk
   a4 = 0._rk
   a5 = 0._rk

   at1 = 0._rk
   at2 = 0._rk
   at3 = 0._rk
   at4 = 0._rk
   at5 = 0._rk

   cm0 = 0._rk
   cmsf = 0._rk
   cde = 0._rk
   rcm = 0._rk
   b1 = 0._rk

!  Prandtl-number in neutrally stratified flow
   Prandtl0 = 0._rk

!  parameters for wave-breaking
   craig_m = 0._rk
   sig_e0 = 0._rk

   ! Initialize all configuration variables to reasonable defaults.
   turb_method=2
   tke_method=2
   len_scale_method=8
   stab_method=3

!  the 'bc' settings
   k_ubc=1
   k_lbc=1
   kb_ubc=1
   kb_lbc=1
   psi_ubc=1
   psi_lbc=1
   ubc_type=1
   lbc_type=1

!  the 'turb_param' settings
   cm0_fix=0.5477_rk
   Prandtl0_fix=0.74_rk
   cw=100.0_rk
   compute_kappa=.true.
   kappa=0.4_rk
   compute_c3=.true.
   ri_st=0.25_rk
   length_lim=.true.
   galp=0.27_rk
   const_num=5.0e-4_rk
   const_nuh=5.0e-4_rk
   k_min=1.0e-8_rk
   eps_min=1.0e-12_rk
   kb_min=1.0e-8_rk
   epsb_min=1.0e-12_rk

!  the 'generic' settings
   compute_param=.false.
   gen_m=1.5_rk
   gen_n=-1.0_rk
   gen_p=3.0_rk
   cpsi1=1.44_rk
   cpsi2=1.92_rk
   cpsi3minus=0.0_rk
   cpsi3plus=1.0_rk
   cpsix=-1._rk   ! not given: cpsi1 (set after reading)
   cpsi4=0._rk
   sig_kpsi=1.0_rk
   sig_psi=1.3_rk
   gen_d=-1.2_rk
   gen_alpha=-2.0_rk
   gen_l=0.2_rk

!  the 'keps' settings
   ce1=1.44_rk
   ce2=1.92_rk
   ce3minus=0.0_rk
   ce3plus=1.5_rk
   cex=-1._rk     ! not given: ce1
   ce4=0._rk
   sig_k=1.0_rk
   sig_e=1.3_rk
   sig_peps=.false.

!  the 'kw' settings
   cw1=0.555_rk
   cw2=0.833_rk
   cw3minus=0.0_rk
   cw3plus=0.5_rk
   cwx=-1._rk     ! not given: cw1
   cw4=0.15_rk
   sig_kw=2.0_rk
   sig_w=2.0_rk

!  the 'my' settings
   e1=1.8_rk
   e2=1.33_rk
   e3=1.8_rk
   ex=-1._rk      ! not given: e1
   e6=4.0_rk
   sq=0.2_rk
   sl=0.2_rk
   my_length=1
   new_constr=.false.   ! read for old files only, not used

!  the 'scnd' settings
   scnd_method = 0
   kb_method   = 0
   epsb_method = 0
   scnd_coeff  = 0
   cc1 = 0._rk
   ct1 = 0._rk
   ctt = 0._rk
   cc2 = 0._rk
   cc3 = 0._rk
   cc4 = 0._rk
   cc5 = 0._rk
   cc6 = 0._rk
   ct2 = 0._rk
   ct3 = 0._rk
   ct4 = 0._rk
   ct5 = 0._rk

!  the 'iw' settings
   iw_model=0
   alpha=0.0_rk
   klimiw=1e-6_rk
   rich_cr=0.7_rk
   numiw=1.e-4_rk
   nuhiw=5.e-5_rk
   numshear=5.e-3_rk

   ! read the variables from the namelist file
   open(namlst,file=fn,status='old',action='read',err=80)
   read(namlst,nml=turbulence,err=81)

   if (turb_method.eq.100) then
      close (namlst)
   else
      read(namlst,nml=bc,err=82)
      read(namlst,nml=turb_param,err=83)
      read(namlst,nml=generic,err=84)
      read(namlst,nml=keps,err=85)
      select case(len_scale_method)
         case(omega_eq)
            read(namlst,nml=kw,err=86)
         case default
      end select
      read(namlst,nml=my,err=87)
      read(namlst,nml=scnd,err=88)
      read(namlst,nml=iw,err=89)
      close (namlst)
   endif
   ! the coefficients of the extra production follow their model's own, as in the YAML path
   if (cpsix .lt. 0._rk) cpsix=cpsi1
   if (cex .lt. 0._rk) cex=ce1
   if (cwx .lt. 0._rk) cwx=cw1
   if (ex .lt. 0._rk) ex=e1
   LEVEL2 'done.'

   if (present(nlev)) call post_init_turbulence(nlev)

   return

80 FATAL 'I could not open "gotmturb.nml"'
   error stop 'init_turbulence'
81 FATAL 'I could not read "turbulence" namelist'
   error stop 'init_turbulence'
82 FATAL 'I could not read "bc" namelist'
   error stop 'init_turbulence'
83 FATAL 'I could not read "turb_param" namelist'
   error stop 'init_turbulence'
84 FATAL 'I could not read "generic" namelist'
   error stop 'init_turbulence'
85 FATAL 'I could not read "keps" namelist'
   error stop 'init_turbulence'
86 FATAL 'I could not read "kw" namelist'
   error stop 'init_turbulence'   
87 FATAL 'I could not read "my" namelist'
   error stop 'init_turbulence'
88 FATAL 'I could not read "scnd" namelist'
   error stop 'init_turbulence'
89 FATAL 'I could not read "iw" namelist'
   error stop 'init_turbulence'

 end subroutine init_turbulence_nml

!-----------------------------------------------------------------------

   subroutine init_turbulence_yaml(branch)
   !! Initialise the turbulence module from the YAML configuration
   !!
   !! Initialises all turbulence related stuff. This routine reads the
   !! configuration and allocates memory for turbulence related vectors.
   !! The core consists of calls to the the internal functions
   !! `generate_model()` and `analyse_model()`, discussed in
   !! great detail in [[generate_model]] and [[analyse_model]], respectively.
   !! The former function computes the model coefficients for the generic two-equation
   !! model (see [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003)) from physically motivated quantities
   !! like the von Kármán constant, \(\kappa\), the decay rate in homogeneous
   !! turbulence, \(d\), the steady-state Richardson number, \(Ri_{st}\),
   !! and many others. The latter function does the inverse:
   !! it computes the physically motivated quantities from the model constants
   !! of any model currently available in GOTM.
   !! After the call to either function, all relevant model parameters
   !! are known to GOTM.
   !! Then, the function `report_model()` is called, which displays all
   !! results on the screen.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Hans Burchard, Manuel Ruiz Villarreal, Lars Umlauf

   use yaml_settings

   IMPLICIT NONE

   ! Arguments
   class (type_settings), intent(inout) :: branch
      !! Settings branch object
   class (type_settings), pointer :: twig
   integer                            :: rc
   LEVEL1 'init_turbulence_yaml'

   call branch%get(turb_method, 'turb_method', 'turbulence closure', &
                   options=(/option(no_model, 'constant nuh and num', 'no_model'), option(first_order, 'first-order', 'first_order'), option(second_order, 'second-order', 'second_order'), option(100, 'cvmix', 'cvmix')/),default=second_order)
   call branch%get(tke_method, 'tke_method', 'turbulent kinetic energy equation', &
                   options=(/option(tke_local_eq, 'algebraic length scale equation', 'local_eq'), option(tke_keps, 'differential equation for tke (k-eps or k-w style)', 'tke'), option(tke_MY, 'differential equation for q^2/2 (Mellor-Yamada style)', 'Mellor_Yamada')/),default=tke_keps)
   call branch%get(len_scale_method, 'len_scale_method', 'dissipative length scale', &
                   options=(/option(parabolic, 'parabolic', 'parabolic'), option(triangular, 'triangular', 'triangular'), option(Xing_Davies, 'Xing and Davies (1995)', 'Xing_Davies'), option(Robert_Ouellet, 'Robert and Ouellet (1987)', 'Robert_Ouellet'), option(Blackadar, 'Blackadar (two boundaries) (1962)', 'Blackadar'), option(Bougeault_Andre, 'Bougeault and Andre (1986)', 'Bougeault_Andre'), option(diss_eq, 'dynamic dissipation rate equation', 'dissipation'),  option(omega_eq, 'dynamic omega equation', 'omega'), option(length_eq, 'dynamic Mellor-Yamada q^2 l-equation', 'Mellor_Yamada'), option(generic_eq, 'generic length scale (GLS)', 'gls')/),default=diss_eq)
   call branch%get(stab_method, 'stab_method', 'stability functions', &
                   options=(/option(1, 'constant', 'constant'), option(Munk_Anderson, 'Munk and Anderson (1954)', 'Munk_Anderson'), option(Schumann_Gerz, 'Schumann and Gerz (1995)', 'Schumann_Gerz'), option(ICON, 'Brueggemann et al. (2024)', 'ICON')/),default=1)

   twig => branch%get_child('bc', 'boundary conditions')
   call twig%get(k_ubc, 'k_ubc', 'upper boundary condition for k-equation', &
                   options=(/option(Dirichlet, 'Dirichlet', 'Dirichlet'), option(Neumann, 'Neumann', 'Neumann')/), default=Neumann)
   call twig%get(k_lbc, 'k_lbc', 'lower boundary condition for k-equation', &
                   options=(/option(Dirichlet, 'Dirichlet', 'Dirichlet'), option(Neumann, 'Neumann', 'Neumann')/), default=Neumann)
   call twig%get(psi_ubc, 'psi_ubc', 'upper boundary condition for length-scale equation', &
                   options=(/option(Dirichlet, 'Dirichlet', 'Dirichlet'), option(Neumann, 'Neumann', 'Neumann')/), default=Neumann)
   call twig%get(psi_lbc, 'psi_lbc', 'lower boundary condition for length-scale equation', &
                   options=(/option(Dirichlet, 'Dirichlet', 'Dirichlet'), option(Neumann, 'Neumann', 'Neumann')/), default=Neumann)
   call twig%get(ubc_type, 'ubc_type', 'upper boundary layer', &
                   options=(/option(logarithmic, 'logarithmic law of the wall', 'logarithmic'), option(injection, 'tke-injection (breaking waves)', 'tke_injection')/),default=logarithmic)
   call twig%get(lbc_type, 'lbc_type', 'lower boundary layer', &
                   options=(/option(logarithmic, 'logarithmic law of the wall', 'logarithmic')/),default=logarithmic)


   twig => branch%get_child('turb_param')
   call twig%get(cm0_fix, 'cm0_fix', 'value of the stability function in the log-law', '-', &
                   minimum=0._rk,default=0.5477_rk)
   call twig%get(Prandtl0_fix, 'Prandtl0_fix', 'turbulent Prandtl-number', '-', &
                   minimum=0._rk,default=0.74_rk)
   call twig%get(cw, 'cw', 'constant of the wave-breaking model', '-', &
                   minimum=0._rk,default=100._rk)
   call twig%get(compute_kappa, 'compute_kappa', 'compute von Karman constant from model parameters', &
                   default=.true.)
   call twig%get(kappa, 'kappa', 'von Karman constant', '-', &
                   minimum=0._rk,default=0.4_rk)
   call twig%get(compute_c3, 'compute_c3', 'compute c3 (E3 for Mellor-Yamada) from steady-state Richardson number', &
                   default=.true.)
   call twig%get(Ri_st, 'Ri_st', 'desired steady-state Richardson number', '-', &
                   minimum=0._rk,default=0.25_rk)
   call twig%get(length_lim, 'length_lim', 'apply Galperin et al. (1988) length scale limitation', &
                   default=.true.)
   call twig%get(galp, 'galp', 'coefficient for length scale limitation', '-', &
                   minimum=0._rk,default=0.27_rk)
   call twig%get(const_num, 'const_num', 'constant eddy diffusivity', 'm^2/s', &
                   minimum=0._rk,default=0.0005_rk)
   call twig%get(const_nuh, 'const_nuh', 'constant heat diffusivity', 'm^2/s', &
                   minimum=0._rk,default=0.0005_rk)
   call twig%get(k_min, 'k_min', 'minimum turbulent kinetic energy', 'm^2/s^2', &
                   minimum=0._rk,default=1.e-10_rk)
   call twig%get(eps_min, 'eps_min', 'minimum dissipation rate', 'm^2/s^3', &
                   minimum=0._rk,default=1.e-12_rk)
   call twig%get(kb_min, 'kb_min', 'minimum buoyancy variance', 'm^2/s^4', &
                   minimum=0._rk,default=1.e-10_rk)
   call twig%get(epsb_min, 'epsb_min', 'minimum buoyancy variance destruction rate', 'm^2/s^5', &
                   minimum=0._rk,default=1.e-14_rk)

   twig => branch%get_child('generic', 'generic length scale (GLS) model')
   call twig%get(compute_param, 'compute_param', 'compute the model parameters', &
                   default=.false.)
   call twig%get(gen_m, 'gen_m', 'exponent for k', '-', &
                   default=1.5_rk)
   call twig%get(gen_n, 'gen_n', 'exponent for l', '-', &
                   default=-1._rk)
   call twig%get(gen_p, 'gen_p', 'exponent for cm0', '-', &
                   default=3._rk)
   call twig%get(cpsi1, 'cpsi1', 'empirical coefficient cpsi1 in psi equation', '-', &
                   default=1.44_rk)
   call twig%get(cpsi2, 'cpsi2', 'empirical coefficient cpsi2 in psi equation', '-', &
                   default=1.92_rk)
   call twig%get(cpsi3minus, 'cpsi3minus', 'cpsi3 for stable stratification', '-', &
                   default=0.0_rk)
   call twig%get(cpsi3plus, 'cpsi3plus', 'cpsi3 for unstable stratification', '-', &
                   default=1._rk)
   call twig%get(cpsix, 'cpsix', 'empirical coefficient cpsix in psi equation', '-', &
                   default=cpsi1)
   call twig%get(cpsi4, 'cpsi4', 'empirical coefficient cpsi4 in psi equation', '-', &
                   default=0.00_rk)   
   call twig%get(sig_kpsi, 'sig_kpsi', 'Schmidt number for TKE diffusivity', '-', &
                   default=1._rk)
   call twig%get(sig_psi, 'sig_psi', 'Schmidt number for psi diffusivity', '-', &
                   default=1.3_rk)
   call twig%get(gen_d, 'gen_d', 'temporal decay rate d in homogeneous turbulence', '-', &
                   default=-1.2_rk)
   call twig%get(gen_alpha, 'gen_alpha', 'decay exponent alpha', '-', &
                   default=-2._rk)
   call twig%get(gen_l, 'gen_l', 'slope L of the length scale in shear-free turbulence', '-', &
                   default=0.2_rk)

   twig => branch%get_child('keps', 'k-epsilon model')
   call twig%get(ce1, 'ce1', 'empirical coefficient ce1 in dissipation equation', '-', &
                   default=1.44_rk)
   call twig%get(ce2, 'ce2', 'empirical coefficient ce2 in dissipation equation', '-', &
                   default=1.92_rk)
   call twig%get(ce3minus, 'ce3minus', 'ce3 for stable stratification', '-', &
                   default=0._rk)
   call twig%get(ce3plus, 'ce3plus', 'ce3 for unstable stratification', '-', &
                   default=1.5_rk)
   call twig%get(cex, 'cex', 'empirical coefficient cex in dissipation equation', '-', &
                   default=ce1)
   call twig%get(ce4, 'ce4', 'empirical coefficient ce4 in dissipation equation', '-', &
                   default=0.0_rk)
   call twig%get(sig_k, 'sig_k', 'Schmidt number for TKE diffusivity', '-', &
                   default=1.0_rk)
   call twig%get(sig_e, 'sig_e', 'Schmidt number for dissipation diffusivity', '-', &
                   default=1.3_rk)
   call twig%get(sig_peps, 'sig_peps', 'use Burchard (2001) wave breaking parameterisation', &
                 default=.false.)
   
   twig => branch%get_child('kw', 'k-omega model')
   call twig%get(cw1, 'cw1', 'empirical coefficient cw1 in omega equation', '-', &
                   default=0.555_rk)
   call twig%get(cw2, 'cw2', 'empirical coefficient cw2 in omega equation', '-', &
                   default=0.833_rk)
   call twig%get(cw3minus, 'cw3minus', 'cw3 for stable stratification', '-', &
                   default=0.0_rk)
   call twig%get(cw3plus, 'cw3plus', 'cw3 for unstable stratification', '-', &
                   default=0.5_rk)
   call twig%get(cwx, 'cwx', 'empirical coefficient cwx in omega equation', '-', &
                   default=cw1)

   call twig%get(cw4, 'cw4', 'empirical coefficient cw4 in omega equation', '-', &
                   default=0.15_rk)
   call twig%get(sig_kw, 'sig_kw', 'Schmidt number for TKE diffusivity', '-', &
                   default=2.0_rk)
   call twig%get(sig_w, 'sig_w', 'Schmidt number for omega diffusivity', '-', &
                   default=2.0_rk)

   twig => branch%get_child('my', 'Mellor-Yamada model')
   call twig%get(e1, 'e1', 'coefficient e1 in q^2 l equation', '-', &
                   default=1.8_rk)
   call twig%get(e2, 'e2', 'coefficient e2 in q^2 l equation', '-', &
                   default=1.33_rk)
   call twig%get(e3, 'e3', 'coefficient e3 in q^2 l equation', '-', &
                   default=1.8_rk)
   call twig%get(ex, 'ex', 'coefficient ex in q^2 l equation', '-', &
                   default=e1)
   call twig%get(e6, 'e6', 'coefficient e6 in q^2 l equation', '-', &
                   default=4.0_rk)
   call twig%get(sq, 'sq', 'turbulent diffusivities of q^2 (= 2k)', '-', &
                   default=0.2_rk)
   call twig%get(sl, 'sl', 'turbulent diffusivities of q^2 l', '-', &
                   default=0.2_rk)
   call twig%get(my_length, 'length', 'barotropic length scale in q^2 l equation', &
                   options=(/option(1, 'parabolic', 'parabolic'), option(2, 'triangular', 'triangular'), option(3, 'linear from surface', 'linear')/),default=1)

   twig => branch%get_child('scnd', 'second-order model')
   call twig%get(scnd_method, 'method', 'method', &
                   options=(/option(quasi_eq, 'quasi-equilibrium', 'quasi_eq'), option(weak_eq_kb_eq, 'weak equilibrium with algebraic buoyancy variance', 'weak_eq_kb_eq'),option(quasi_eq_h15, 'quasi-equilibrium with Langmuir (Harcourt, 2015)', 'quasi_eq_h15')/), default=weak_eq_kb_eq)
   call twig%get(kb_method, 'kb_method', 'equation for buoyancy variance', &
                   options=(/option(kb_algebraic, 'algebraic', 'algebraic'), option(kb_dynamic, 'prognostic', 'prognostic')/), default=1, display=display_advanced)
   call twig%get(epsb_method, 'epsb_method', 'equation for variance destruction', &
                   options=(/option(epsb_algebraic, 'algebraic', 'algebraic')/), default=epsb_algebraic, display=display_advanced)
   call twig%get(scnd_coeff, 'scnd_coeff', 'coefficients of second-order model', &
                   options=(/option(LIST, 'custom', 'custom'), option(GL78, 'Gibson and Launder (1978)', 'Gibson_Launder'), option(MY82, 'Mellor and Yamada (1982)', 'Mellor_Yamada'), option(KC94, 'Kantha and Clayson (1994)', 'Kantha_Clayson'), option(LDOR96, 'Luyten et al. (1996)', 'Luyten'), option(CHCD01A, 'Canuto et al. (2001) (version A)', 'Canuto-A'), option(CHCD01B, 'Canuto et al. (2001) (version B)', 'Canuto-B'), option(CCH02, 'Cheng et al. (2002)', 'Cheng')/),default=CHCD01A)
   call twig%get(cc1, 'cc1', 'cc1', '-', &
                   default=3.6_rk, display=display_advanced)
   call twig%get(cc2, 'cc2', 'cc2', '-', &
                   default=0.8_rk, display=display_advanced)
   call twig%get(cc3, 'cc3', 'cc3', '-', &
                   default=1.2_rk, display=display_advanced)
   call twig%get(cc4, 'cc4', 'cc4', '-', &
                   default=1.2_rk, display=display_advanced)
   call twig%get(cc5, 'cc5', 'cc5', '-', &
                   default=0.0_rk, display=display_advanced)
   call twig%get(cc6, 'cc6', 'cc6', '-', &
                   default=0.5_rk, display=display_advanced)
   call twig%get(ct1, 'ct1', 'ct1', '-', &
                   default=3.0_rk, display=display_advanced)
   call twig%get(ct2, 'ct2', 'ct2', '-', &
                   default=0.33_rk, display=display_advanced)
   call twig%get(ct3, 'ct3', 'ct3', '-', &
                   default=0.33_rk, display=display_advanced)
   call twig%get(ct4, 'ct4', 'ct4', '-', &
                   default=0.0_rk, display=display_advanced)
   call twig%get(ct5, 'ct5', 'ct5', '-', &
                   default=0.33_rk, display=display_advanced)
   call twig%get(ctt, 'ctt', 'ctt', '-', &
                   default=0.8_rk, display=display_advanced)

   twig => branch%get_child('iw', 'internal wave mixing', display=display_advanced)
   call twig%get(iw_model, 'method', 'method', &
                   options=(/option(0, 'off', 'off'), option(1, 'Mellor (1989)', 'Mellor'), option(2, 'Large et al. (1994)', 'Large')/), default=0)
   call twig%get(alpha, 'alpha', 'coefficient for Mellor internal wave model', '-', &
                   default=0._rk)
   call twig%get(klimiw, 'klim', 'critical value of TKE', 'm^2/s^2', &
                   default=1.e-6_rk)
   call twig%get(rich_cr, 'rich_cr', 'critical Richardson number for shear instability', '-', &
                   default=0.7_rk)
   call twig%get(numshear, 'numshear', 'background diffusivity for shear instability', 'm^2/s', &
                   default=5.e-3_rk)
   call twig%get(numiw, 'num', 'background viscosity for internal wave breaking', 'm^2/s', &
                   default=1.e-4_rk)
   call twig%get(nuhiw, 'nuh', 'background diffusivity for internal wave breaking', 'm^2/s', &
                   default=1.e-5_rk)
   LEVEL2 'done.'
   return

 end subroutine init_turbulence_yaml

!-----------------------------------------------------------------------

   subroutine post_init_turbulence(nlev)
   !! Allocate memory and set up the turbulence model after configuration
   !!
   !! Initialises all turbulence related stuff. This routine reads the
   !! configuration and allocates memory for turbulence related vectors.
   !! The core consists of calls to the the internal functions
   !! `generate_model()` and `analyse_model()`, discussed in
   !! great detail in [[generate_model]] and [[analyse_model]], respectively.
   !! The former function computes the model coefficients for the generic two-equation
   !! model (see [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003)) from physically motivated quantities
   !! like the von Kármán constant, \(\kappa\), the decay rate in homogeneous
   !! turbulence, \(d\), the steady-state Richardson number, \(Ri_{st}\),
   !! and many others. The latter function does the inverse:
   !! it computes the physically motivated quantities from the model constants
   !! of any model currently available in GOTM.
   !! After the call to either function, all relevant model parameters
   !! are known to GOTM.
   !! Then, the function `report_model()` is called, which displays all
   !! results on the screen.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Hans Burchard, Manuel Ruiz Villarreal, Lars Umlauf

   IMPLICIT NONE

   ! Arguments
   integer,          intent(in) :: nlev
      !! Number of vertical layers
   integer                            :: rc
   real(rk)                           :: cpsi1_read
   real(rk)                           :: L_min
   LEVEL1 'post_init_turbulence'

#if 0

   a1 = 0._rk
   a2 = 0._rk
   a3 = 0._rk
   a4 = 0._rk
   a5 = 0._rk

   at1 = 0._rk
   at2 = 0._rk
   at3 = 0._rk
   at4 = 0._rk
   at5 = 0._rk

   cm0 = 0._rk
   cmsf = 0._rk
   cde = 0._rk
   rcm = 0._rk
   b1 = 0._rk

!  Prandtl-number in neutrally stratified flow
   Prandtl0 = 0._rk

!  parameters for wave-breaking
   craig_m = 0._rk
   sig_e0 = 0._rk

   ! Initialize all configuration variables to reasonable defaults.
   turb_method=2
   tke_method=2
   len_scale_method=8
   stab_method=3
#endif

!  allocate memory
   LEVEL2 'allocation turbulence memory..'
   allocate(tke(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (tke)'
   tke = k_min

   allocate(tkeo(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (tkeo)'
   tkeo = k_min

   allocate(eps(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (eps)'
   eps = eps_min

   allocate(L(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (L)'
   L = 0._rk

   allocate(kb(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (kb)'
   kb = kb_min

   allocate(epsb(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (epsb)'
   epsb = epsb_min

   allocate(P(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (P)'
   P = 0._rk

   allocate(B(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (B)'
   B = 0._rk

   allocate(Pb(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (Pb)'
   Pb = 0._rk

   allocate(Px(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (Px)'
   Px = 0._rk

   ! Stokes production
   allocate(PSTK(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (PSTK)'
   PSTK = 0._rk

   allocate(num(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (num)'
   num = 1.0D-6

   allocate(nuh(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (nuh)'
   nuh = 1.0D-6

   allocate(nus(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (nus)'
   nus = 1.0D-6

   allocate(nucl(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (nucl)'
   nucl = 0._rk

   allocate(gamu(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (gamu)'
   gamu = 0._rk

   allocate(gamv(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (gamv)'
   gamv = 0._rk

   allocate(gamb(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (gamb)'
   gamb = 0._rk

   allocate(gamh(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (gamh)'
   gamh = 0._rk

   allocate(gams(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (gams)'
   gams = 0._rk

   allocate(cmue1(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (cmue1)'
   cmue1 = 0._rk

   allocate(cmue2(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (cmue2)'
   cmue2 = 0._rk

   allocate(cmue3(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (cmue3)'
   cmue3 = 0._rk

   allocate(sq_var(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (sq_var)'
   sq_var = sq

   allocate(sl_var(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (sl_var)'
   sl_var = sl

   allocate(gam(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (gam)'
   gam = 0._rk

   allocate(an(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (an)'
   an = 0._rk

   allocate(as(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (as)'
   as = 0._rk

   allocate(at(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (at)'
   at = 0._rk

   allocate(av(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (av)'
   av = 0._rk

   allocate(aw(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (aw)'
   aw = 0._rk

   allocate(SPF(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (SPF)'
   SPF = 1._rk

   allocate(r(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (r)'
   r = 0._rk

   allocate(Rig(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (Rig)'
   Rig = 0._rk


   allocate(uu(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (uu)'
   uu = 0._rk

   allocate(vv(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (vv)'
   vv = 0._rk

   allocate(ww(0:nlev),stat=rc)
   if (rc /= 0) error stop 'init_turbulence: Error allocating (ww)'
   ww = 0._rk

   LEVEL2 'done.'

   if (turb_method .eq. no_model) then
      nuh = const_nuh
      num = const_num
      return
   end if

   if (turb_method .eq. 100) return

!  initialize the parameters of the second-order closure
   if (turb_method.eq.second_order) then
      call init_scnd(scnd_coeff)
   end if

!  cm0 (the value in the log-layer) and cmsf (the shear-free value)
!  are set by the stability functions
   call compute_cm0(turb_method,stab_method,scnd_method)

!  compute auxiliary constants
   cde  = cm0**3._rk
   rcm  = cm0/cmsf

!  cm0 is related to B1 of Mellor and Yamada (1982)
   b1   = 2._rk**1.5_rk/cde

!  initialise some things
   L_min=cde*k_min**1.5_rk/eps_min
   L=L_min

!  generate or analyse the model constants
   if ((len_scale_method.eq.generic_eq).and.compute_param) then
      cpsi1_read = cpsi1
      call generate_model
      ! cpsix (extra production xP) follows cpsi1 unless it was set to another value
      if (cpsix == cpsi1_read) cpsix = cpsi1
   else
      call analyse_model
   endif

!  report on parameters and properties of the model
   call report_model
   return
 end subroutine post_init_turbulence

!-----------------------------------------------------------------------

   subroutine init_scnd(scnd_coeff)
   !! Initialize the second-order model
   !!
   !! This subroutine computes the \(a_i\)'s defined in \(\eqref{bASM}\) and
   !! the \(a_bi\)'s defined in \(\eqref{gammaASM}\)
   !! from the model parameters
   !! of the pressure redistribution models \(\eqref{Phi}\) and \(\eqref{Phib}\).
   !! Parameter sets from different authors are converted to the GOTM
   !! notation according to the parameter conversion relations given in the GOTM manual.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: scnd_coeff
      !! Selector for the set of second-order model coefficients
   real(rk),  parameter                :: cc1GL78     =  3.6000_rk
   real(rk),  parameter                :: cc2GL78     =  0.8000_rk
   real(rk),  parameter                :: cc3GL78     =  1.2000_rk
   real(rk),  parameter                :: cc4GL78     =  1.2000_rk
   real(rk),  parameter                :: cc5GL78     =  0.0000_rk
   real(rk),  parameter                :: cc6GL78     =  0.5000_rk
   real(rk),  parameter                :: ct1GL78     =  3.0000_rk
   real(rk),  parameter                :: ct2GL78     =  0.3333_rk
   real(rk),  parameter                :: ct3GL78     =  0.3333_rk
   real(rk),  parameter                :: ct4GL78     =  0.0000_rk
   real(rk),  parameter                :: ct5GL78     =  0.3333_rk
   real(rk),  parameter                :: cttGL78     =  0.8000_rk
   real(rk),  parameter                :: cc1MY82     =  6.0000_rk
   real(rk),  parameter                :: cc2MY82     =  0.3200_rk
   real(rk),  parameter                :: cc3MY82     =  0.0000_rk
   real(rk),  parameter                :: cc4MY82     =  0.0000_rk
   real(rk),  parameter                :: cc5MY82     =  0.0000_rk
   real(rk),  parameter                :: cc6MY82     =  0.0000_rk
   real(rk),  parameter                :: ct1MY82     =  3.7280_rk
   real(rk),  parameter                :: ct2MY82     =  0.0000_rk
   real(rk),  parameter                :: ct3MY82     =  0.0000_rk
   real(rk),  parameter                :: ct4MY82     =  0.0000_rk
   real(rk),  parameter                :: ct5MY82     =  0.0000_rk
   real(rk),  parameter                :: cttMY82     =  0.6102_rk
   real(rk),  parameter                :: cc1KC94     =  6.0000_rk
   real(rk),  parameter                :: cc2KC94     =  0.3200_rk
   real(rk),  parameter                :: cc3KC94     =  0.0000_rk
   real(rk),  parameter                :: cc4KC94     =  0.0000_rk
   real(rk),  parameter                :: cc5KC94     =  0.0000_rk
   real(rk),  parameter                :: cc6KC94     =  0.0000_rk
   real(rk),  parameter                :: ct1KC94     =  3.7280_rk
   real(rk),  parameter                :: ct2KC94     =  0.7000_rk
   real(rk),  parameter                :: ct3KC94     =  0.7000_rk
   real(rk),  parameter                :: ct4KC94     =  0.0000_rk
   real(rk),  parameter                :: ct5KC94     =  0.2000_rk
   real(rk),  parameter                :: cttKC94     =  0.6102_rk
   real(rk),  parameter                :: cc1LDOR96   =  3.0000_rk
   real(rk),  parameter                :: cc2LDOR96   =  0.8000_rk
   real(rk),  parameter                :: cc3LDOR96   =  2.0000_rk
   real(rk),  parameter                :: cc4LDOR96   =  1.1180_rk
   real(rk),  parameter                :: cc5LDOR96   =  0.0000_rk
   real(rk),  parameter                :: cc6LDOR96   =  0.5000_rk
   real(rk),  parameter                :: ct1LDOR96   =  3.0000_rk
   real(rk),  parameter                :: ct2LDOR96   =  0.3333_rk
   real(rk),  parameter                :: ct3LDOR96   =  0.3333_rk
   real(rk),  parameter                :: ct4LDOR96   =  0.0000_rk
   real(rk),  parameter                :: ct5LDOR96   =  0.3333_rk
   real(rk),  parameter                :: cttLDOR96   =  0.8000_rk
   real(rk),  parameter                :: cc1CHCD01A  =  5.0000_rk
   real(rk),  parameter                :: cc2CHCD01A  =  0.8000_rk
   real(rk),  parameter                :: cc3CHCD01A  =  1.9680_rk
   real(rk),  parameter                :: cc4CHCD01A  =  1.1360_rk
   real(rk),  parameter                :: cc5CHCD01A  =  0.0000_rk
   real(rk),  parameter                :: cc6CHCD01A  =  0.4000_rk
   real(rk),  parameter                :: ct1CHCD01A  =  5.9500_rk
   real(rk),  parameter                :: ct2CHCD01A  =  0.6000_rk
   real(rk),  parameter                :: ct3CHCD01A  =  1.0000_rk
   real(rk),  parameter                :: ct4CHCD01A  =  0.0000_rk
   real(rk),  parameter                :: ct5CHCD01A  =  0.3333_rk
   real(rk),  parameter                :: cttCHCD01A  =  0.7200_rk
   real(rk),  parameter                :: cc1CHCD01B  =  5.0000_rk
   real(rk),  parameter                :: cc2CHCD01B  =  0.6983_rk
   real(rk),  parameter                :: cc3CHCD01B  =  1.9664_rk
   real(rk),  parameter                :: cc4CHCD01B  =  1.0940_rk
   real(rk),  parameter                :: cc5CHCD01B  =  0.0000_rk
   real(rk),  parameter                :: cc6CHCD01B  =  0.4950_rk
   real(rk),  parameter                :: ct1CHCD01B  =  5.6000_rk
   real(rk),  parameter                :: ct2CHCD01B  =  0.6000_rk
   real(rk),  parameter                :: ct3CHCD01B  =  1.0000_rk
   real(rk),  parameter                :: ct4CHCD01B  =  0.0000_rk
   real(rk),  parameter                :: ct5CHCD01B  =  0.3333_rk
   real(rk),  parameter                :: cttCHCD01B  =  0.4770_rk
   real(rk),  parameter                :: cc1CCH02    =  5.0000_rk
   real(rk),  parameter                :: cc2CCH02    =  0.7983_rk
   real(rk),  parameter                :: cc3CCH02    =  1.9680_rk
   real(rk),  parameter                :: cc4CCH02    =  1.1360_rk
   real(rk),  parameter                :: cc5CCH02    =  0.0000_rk
   real(rk),  parameter                :: cc6CCH02    =  0.5000_rk
   real(rk),  parameter                :: ct1CCH02    =  5.5200_rk
   real(rk),  parameter                :: ct2CCH02    =  0.2134_rk
   real(rk),  parameter                :: ct3CCH02    =  0.3570_rk
   real(rk),  parameter                :: ct4CCH02    =  0.0000_rk
   real(rk),  parameter                :: ct5CCH02    =  0.3333_rk
   real(rk),  parameter                :: cttCCH02    =  0.8200_rk
!

   select case (scnd_coeff)
   case (LIST)
      !  do nothing, parameters are read from the configuration
   case (GL78)
      cc1     =    cc1GL78
      cc2     =    cc2GL78
      cc3     =    cc3GL78
      cc4     =    cc4GL78
      cc5     =    cc5GL78
      cc6     =    cc6GL78
      ct1     =    ct1GL78
      ct2     =    ct2GL78
      ct3     =    ct3GL78
      ct4     =    ct4GL78
      ct5     =    ct5GL78
      ctt     =    cttGL78
   case (MY82)
      cc1     =    cc1MY82
      cc2     =    cc2MY82
      cc3     =    cc3MY82
      cc4     =    cc4MY82
      cc5     =    cc5MY82
      cc6     =    cc6MY82
      ct1     =    ct1MY82
      ct2     =    ct2MY82
      ct3     =    ct3MY82
      ct4     =    ct4MY82
      ct5     =    ct5MY82
      ctt     =    cttMY82
   case (KC94)
      cc1     =    cc1KC94
      cc2     =    cc2KC94
      cc3     =    cc3KC94
      cc4     =    cc4KC94
      cc5     =    cc5KC94
      cc6     =    cc6KC94
      ct1     =    ct1KC94
      ct2     =    ct2KC94
      ct3     =    ct3KC94
      ct4     =    ct4KC94
      ct5     =    ct5KC94
      ctt     =    cttKC94
   case (LDOR96)
      cc1     =    cc1LDOR96
      cc2     =    cc2LDOR96
      cc3     =    cc3LDOR96
      cc4     =    cc4LDOR96
      cc5     =    cc5LDOR96
      cc6     =    cc6LDOR96
      ct1     =    ct1LDOR96
      ct2     =    ct2LDOR96
      ct3     =    ct3LDOR96
      ct4     =    ct4LDOR96
      ct5     =    ct5LDOR96
      ctt     =    cttLDOR96
   case (CHCD01A)
      cc1     =    cc1CHCD01A
      cc2     =    cc2CHCD01A
      cc3     =    cc3CHCD01A
      cc4     =    cc4CHCD01A
      cc5     =    cc5CHCD01A
      cc6     =    cc6CHCD01A
      ct1     =    ct1CHCD01A
      ct2     =    ct2CHCD01A
      ct3     =    ct3CHCD01A
      ct4     =    ct4CHCD01A
      ct5     =    ct5CHCD01A
      ctt     =    cttCHCD01A
   case (CHCD01B)
      cc1     =    cc1CHCD01B
      cc2     =    cc2CHCD01B
      cc3     =    cc3CHCD01B
      cc4     =    cc4CHCD01B
      cc5     =    cc5CHCD01B
      cc6     =    cc6CHCD01B
      ct1     =    ct1CHCD01B
      ct2     =    ct2CHCD01B
      ct3     =    ct3CHCD01B
      ct4     =    ct4CHCD01B
      ct5     =    ct5CHCD01B
      ctt     =    cttCHCD01B
   case (CCH02)
      cc1     =    cc1CCH02
      cc2     =    cc2CCH02
      cc3     =    cc3CCH02
      cc4     =    cc4CCH02
      cc5     =    cc5CCH02
      cc6     =    cc6CCH02
      ct1     =    ct1CCH02
      ct2     =    ct2CCH02
      ct3     =    ct3CCH02
      ct4     =    ct4CCH02
      ct5     =    ct5CCH02
      ctt     =    cttCCH02
   case default
      STDERR '... not a valid parameter set'
      STDERR 'Choose different value for scnd_coeff'
      STDERR 'Program execution stopped ...'
      error stop 'turbulence.F90'
   end select


   !  compute the a_i's for the Algebraic Stress Model

   a1   =  2._rk/3._rk - cc2/2._rk
   a2   =  1._rk    - cc3/2._rk
   a3   =  1._rk    - cc4/2._rk
   a4   =          cc5/2._rk
   a5   =  1._rk/2._rk - cc6/2._rk

   at1  =           1._rk - ct2
   at2  =           1._rk - ct3
   at3  =  2._rk *   ( 1._rk - ct4)
   at4  =  2._rk *   ( 1._rk - ct5)
   at5  =  2._rk*ctt*( 1._rk - ct5)

   return
 end subroutine init_scnd

!-----------------------------------------------------------------------

   subroutine generate_model
   !! Generate a two-equation model
   !!
   !! Computes the parameters of an instance of the "generic" two-equation
   !! model according to the specifications in the configuration. This model
   !! solves \(\eqref{tkeA}\) for \(k\) and the generic length-scale
   !! equation (see [[genericeq]]) together with an Algebraic Stress Model. For several
   !! simple turbulent flows, analytical solutions of this models exist and
   !! can be used to calibrate the model coefficients. The method is described
   !! in great detail in [Umlauf and Burchard (2003)](../page/bibliography.html#UmlaufBurchard2003). Also users that are
   !! not interested in the generic part of GOTM should have a look in
   !! this section, because results derived here are referenced in later
   !! parts of the manual.
   !!
   !! After the call to `generate_model()`, all parameters of the generic
   !! two-equation model are known. The user has full
   !! control over specific  properties of the resulting model (see [[genericeq]]).
   !!
   !! In the following sections, the effects of model parameters on the behaviour of
   !! two-equation models in specific situations are briefly reviewed. For a more
   !! in-depth discussion, see [Umlauf and Burchard (2003)](../page/bibliography.html#UmlaufBurchard2003).
   !!
   !!
   !! #### The logarithmic boundary layer
   !!
   !!
   !! In the logarithmic boundary layer one has \(P=\epsilon\) and
   !! \(k\propto u^2_*\) by defintion. Under these conditions it is easy
   !! to show that a solution of \(\eqref{tkeA}\) is
   !! \begin{equation}
   !! \label{kLog}
   !! k = \dfrac{u_*^2}{(c_\mu^0)^2}
   !! \comma
   !! \end{equation}
   !! and a solution of \(\eqref{generic}\) can only be obtained if the condition
   !! \begin{equation}
   !! \label{psiLog}
   !! \sigma_\psi = \dfrac{n^2 \kappa^2}{(c_\mu^0)^2 (c_{\psi 2}-c_{\psi 1})}
   !! \end{equation}
   !! is satisfied. \(\eqref{kLog}\) can be conveniently used to obtain boundary conditions
   !! for \(k\), whereas \(\eqref{psiLog}\) yields for example the value for the turbulent
   !! Schmidt-number \(\sigma_\psi\) as a function of the von Kármán constant
   !! (provided, of course, that the other constants are known). The
   !! value of the von Kármán constant is usually assumed to be
   !! \(\kappa \approx 0.4\).
   !!
   !!
   !! #### Decay of homogeneous turbulence
   !!
   !!
   !! Another example of a simple but fundamental turbulent situation is the
   !! temporal decay of isotropic, homogeneous turbulence (approximated by
   !! the spatial decay of turbulence behind grids in laboratory settings).
   !! At large times, \(t\), data from many experiments are well described by
   !! a power law of the form
   !! \begin{equation}
   !! \label{decay}
   !! \frac{k}{k_0} = A \left( \frac{t}{\tau_0} \right)^d
   !! \comma
   !! \end{equation}
   !! with constant \(A\) and initial values of the kinetic energy, \(k_0\), and
   !! the *eddy turnover time*, \(\tau_0\). The decay rates, \(d\), have
   !! been thoroughly documented. Experiments ([Bradshaw (1975)](../page/bibliography.html#Bradshaw75),
   !! [Townsend (1976)](../page/bibliography.html#Townsend76), [Domaradzki and Mellor (1984)](../page/bibliography.html#DomaradzkiMellor84), [Mohamed and Larue (1990)](../page/bibliography.html#Mohamed90))
   !! suggest that \(d\) is in the range \(-1.3 < d < -1\).  DNS, generally
   !! conducted at low Reynolds numbers, produce consistently higher values.
   !! For example, [Briggs et al. (1996)](../page/bibliography.html#Briggsetal96) obtain a value near \(-1.5\) from their
   !! DNS.
   !!
   !! In homogeneous decaying turbulence, the equations for \(k\) and \(\psi\) reduce
   !! to a balance between the rate and dissipation terms, respectively. The
   !! coupled system of ordinary differential equations can be solved for
   !! given initial values \(k_0\) and \(\psi_0\) (see e.g. [Wilcox (1998)](../page/bibliography.html#Wilcox98)).
   !! The solution can be shown to reduce to \(\eqref{decay}\) at large times.
   !! Then, the decay exponent, \(d\), is determined by
   !! \begin{equation}
   !! \label{d}
   !! d = - \frac{2n}{2m+n-2c_{\psi 2}}
   !! \comma
   !! \end{equation}
   !! and thus depends only on the exponents \(m\) and \(n\) defined in the definition
   !! of \(\psi\) (see [[genericeq]]) and
   !! the model constant \(c_{\psi 2}\). For given exponents \(m\) and \(n\), the
   !! experimental values of \(d\) can be used to derive the value of the
   !! model constant \(c_{\psi 2}\).
   !! Note, that the predicted decay rate, \(d\), is
   !! completely independent of the ASM (or the stability functions in other
   !! words).
   !!
   !!
   !! #### Homogeneous turbulent shear-flows
   !!
   !!
   !! A natural extension of decaying homogeneous turbulence is the
   !! inclusion of a homogeneous shear and an aligned homogeneous
   !! stratification.  Since turbulence is still assumed to be homogeneous,
   !! the divergence of any turbulent transport term vanishes and the
   !! interplay between the stabilizing effects of stratification
   !! and the destabilizing action of shear can be isolated. Thus, it is not
   !! surprising that this interesting special case of turbulence has
   !! been explored extensively by laboratory experiments
   !! (Tavoularis and Corrsin (1981a, 1981b),
   !! [Tavoularis and Karnik (1989)](../page/bibliography.html#TavoularisKarnik89), [Rohr et al. (1988)](../page/bibliography.html#Rohretal88)), by Direct Numerical
   !! Simulation ([Gerz et al. (1989)](../page/bibliography.html#Gerzetal89), [Holt et al. (1991)](../page/bibliography.html#Holtetal92),
   !! [Jacobitz et al. (1997)](../page/bibliography.html#Jacobitzetal97), [Shih et al. (2000)](../page/bibliography.html#Shihetal2000)) and by Large-Eddy
   !! Simulation ([Kaltenbach et al. (1994)](../page/bibliography.html#Kaltenbachetal94)).  That flows of this kind are
   !! crucial also in many oceanographic flows has been pointed out
   !! by [Baumert and Peters (2000)](../page/bibliography.html#BaumertPeters2000).
   !!
   !! In the context of the generic two-equation model, this turbulent flow
   !! is mathematically established by neglecting the turbulent transport
   !! terms and the advective part of the material time derivative. Then,
   !! the equations for \(k\) and \(\psi\) reduce to a set of ordinary differential
   !! equations. Using the chain rule of differentiation, the relation
   !! \begin{equation}
   !! \label{GE_l_chain_rule}
   !! \frac{1}{l} \deriv{l}{t} =
   !! \frac{1}{n} \frac{1}{\psi} \deriv{\psi}{t} -
   !! \frac{m}{n} \frac{1}{k}    \deriv{k}{t}
   !! \end{equation}
   !! for the mixing length, \(l\), follows immediately from the definition of
   !! \(\psi\) (see [[genericeq]]). With
   !! \(\eqref{GE_l_chain_rule}\), the generic model expressed by the equations for \(k\) and
   !! \(\psi\) can be used to derive an evolution equation for the
   !! integral length scale, \(l\),
   !! \begin{equation}
   !! \label{GE_length_homogeneous}
   !! \begin{array}{rcl}
   !! \dfrac{1}{l} \deriv{l}{t}
   !! &=&
   !! - \left( \dfrac{1}{n} c_{\psi_2} - \dfrac{m}{n}  \right) \dfrac{\epsilon}{k}
   !! \\[5mm]
   !! &+&
   !! \dfrac{1}{k}
   !! \left(
   !! \left( \dfrac{1}{n} c_{\psi_1} - \dfrac{m}{n}  \right) P +
   !! \left( \dfrac{1}{n} c_{\psi_3} - \dfrac{m}{n}  \right) G
   !! \right)
   !! \point
   !! \end{array}
   !! \end{equation}
   !!
   !! [Tennekes (1989)](../page/bibliography.html#Tennekes89) derived an equation similar to
   !! \(\eqref{GE_length_homogeneous}\), however only for the special case of the
   !! \(k\)-\(\epsilon\) model applied to unstratified flows, and stated that
   !! *"on dimensional grounds, \(l\) cannot depend upon the shear because the
   !! shear is homogeneous and cannot impose a length scale"*. This argument
   !! requires immediately
   !! \begin{equation}
   !! \label{c_psi1}
   !! c_{\psi 1} = m
   !! \comma
   !! \end{equation}
   !! which is used in the subroutine to determine the model parameter
   !! \(c_{\psi 1}\). A more detailed discussion of this method is given
   !! in [Umlauf and Burchard (2003)](../page/bibliography.html#UmlaufBurchard2003).
   !!
   !!
   !! #### Shear-free turbulence, wave-breaking
   !!
   !!
   !! The first step in understanding the behaviour of two-equation models
   !! in the surface layer affected by breaking gravity waves is the
   !! investigation of a special case, in which turbulence decays spatially
   !! away from a planar source *without mean shear*.  Turbulence generated by
   !! an oscillating grid in a water tank has been used in various
   !! laboratory settings to study the spatial decay of velocity
   !! fluctuations in this basic turbulent flow, where turbulent transport
   !! and dissipation balance exactly. For a summary of these results,
   !! see [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003).
   !!
   !! All grid stirring experiments confirmed a power
   !! law for the decay of \(k\) and a linear increase of the length scale, \(l\),
   !! according to
   !! \begin{equation}
   !! \label{power_law}
   !! k = K (z+z_0)^\alpha \comma l = L(z+z_0)
   !! \comma
   !! \end{equation}
   !! where \(K\), \(L\), and \(z_0\) are constants, and the source of turbulence
   !! has been assumed to be at \(z=0\).  In these experiments, \(z_0 = l / L\)
   !! at \(z=0\) is not related to any kind of surface roughness length.
   !! Rather, it is connected to the length scale of injected turbulence,
   !! uniquely determined by the spectral properties of turbulence
   !! at the source. Experiments suggest that the decay rate for the
   !! turbulent kinetic energy is likely to be in the range \(-3<\alpha<-2\). The
   !! value of \(L\), i.e. the slope of the turbulent length scale, \(l\),
   !! was found to be consistently smaller than in wall-bounded shear flows,
   !! \(L < \kappa \approx 0.4\), see [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003).
   !!
   !! In stationary, shear-free, unstratified turbulence, the generic model
   !! simplifies to a balance between the turbulent transport terms and the
   !! dissipative terms in the equations for \(k\) and \(\psi\). Using the definition
   !! of \(\psi\) in \(\eqref{psi_l}\) and the scaling for the rate of
   !! dissipation \(\eqref{epsilon}\), the transport and dissipation of \(k\) and
   !! \(\psi\) are balanced according to
   !! \begin{equation}
   !! \begin{array}{rcl}
   !! \label{GE_shear_free}
   !! \frstderiv{z} \left( \dfrac{c_\mu}{\sigma_k^{\psi}}
   !! k^{\frac{1}{2}} l  \deriv{k}{z} \right)
   !! &=&
   !! (c_\mu^0)^3 \dfrac{k^{\frac{3}{2}}}{l}
   !! \comma  \\[5mm]
   !! \frstderiv{z} \left( \dfrac{c_\mu}{\sigma_{\psi}}
   !! k^{\frac{1}{2}} l  \frstderiv{z} \left(  (c_\mu^0)^p k^m l^n \right) \right)
   !! &=&
   !! c_{\psi 2} (c_\mu^0)^{p+3} k^{m+\frac{1}{2}} l^{n-1}
   !! \point
   !! \end{array}
   !! \end{equation}
   !! Note, that in shear-free turbulence, the shear-number \(\alpha_M\)
   !! is \(\alpha_M=0\) by
   !! definition, and stability functions always reduce to a constant which
   !! is, however, different from the constant \(c_\mu^0\) approached in the
   !! logarithmic boundary layer, see [[compute_cm0]].
   !!
   !! For the solution of this non-linear system , we inserted the
   !! power-law expressions for \(k\) and \(l\) given above into this system. From \(\eqref{epsilon}\) and \(\eqref{nu}\), power-laws follow then also for \(\epsilon = E(z+z_0)^\beta\)
   !! and \(\nu_t = N (z+z_0)^\gamma\).
   !!
   !! Inserting \(\eqref{power_law}\) into the first equation of this system yields the
   !! equation
   !! \begin{equation}
   !! \label{GE_alphaL_1}
   !! (\alpha L)^2 = \frac{2}{3}   (c_\mu^0)^2 R \, \sigma_k^\psi
   !! \comma
   !! \end{equation}
   !! where the constant ratio \(R=c_\mu^0/c_\mu\) follows uniquely from the
   !! respective ASM.  The power-law \(\eqref{power_law}\) can also be inserted in
   !! the second equation of the system to yield
   !! \begin{equation}
   !! \label{GE_alphaL_2}
   !! \left( \alpha m + n \right) \left( \left( \dfrac{1}{2}
   !! + m \right) \alpha + n \right) L^2
   !! =
   !! \left(c_\mu^0 \right)^2 R \, \sigma_\psi  c_{\psi 2}
   !! \point
   !! \end{equation}
   !!
   !! We note that with the help of the relations for \(d\) and \(c_{\psi 1}\) derived above, the
   !! log-layer relation for \(\sigma_\psi\) can be rewritten as
   !! \begin{equation}
   !! \label{psiLog2}
   !! \sigma_\psi = \frac{2 \kappa^2 d}{(c_\mu^0)^2 (d+2)} n
   !! \point
   !! \end{equation}
   !! Expressing now \(\sigma_\psi\) with \(\eqref{psiLog2}\) and \(c_{\psi 2}\) with the help
   !! of the relation for \(d\) on the right hand side of \(\eqref{GE_alphaL_2}\),
   !! an equation expressing the exponent \(m\) in terms of
   !! \(n\) (or vice-versa) can be obtained. The result for \(n\) can be written
   !! as
   !! \begin{equation}
   !! \label{GE_n}
   !! \begin{array}{rcl}
   !! n &=& - \dfrac{1}{4 (2+d) (\kappa^2 R - L^2)}
   !! \Bigg(
   !! 4 d \kappa^2 R \,  m - (1+4m) (2+d) \alpha L^2
   !! \\[0pt]
   !! &+&
   !! \left.  \sqrt{ 8 m (1+2m) (2+d)^2 (\kappa^2 R - L^2) \alpha^2 L^2
   !! + \Big( - 4 d \kappa^2 R \ m + (2+d) (1+4m) \alpha L^2   \Big)^2
   !! }
   !! \right)
   !! \point
   !! \end{array}
   !! \end{equation}
   !!
   !! After assigning appropriate values for the von Kármán
   !! constant, \(\kappa\), the decay coefficient of homogeneous turbulence,
   !! \(d\), the spatial decay rate, \(\alpha\), and the slope, \(L\), an infinite
   !! number of pairs of \(m\) and \(n\) satisfying \(\eqref{GE_n}\) can be derived.
   !! Each corresponds to a different two-equation model.  Some example are
   !! given in the table below (see [Umlauf and Burchard (2003)](../page/bibliography.html#UmlaufBurchard2003)).
   !!
   !! | \(\alpha\) | \(L\)  | \(m\)  | \(n\)   | \(c_{\psi 2}\) | \(\sigma_k^\psi\) | \(\sigma_\psi\) |
   !! |-----------:|-------:|-------:|--------:|---------------:|------------------:|----------------:|
   !! | \(-2.0\)   | \(0.20\) | \(1.00\) | \(-0.67\) | \(1.22\) | \(0.80\) | \(1.07\) |
   !! | \(-2.0\)   | \(0.20\) | \(2.00\) | \(-1.09\) | \(2.36\) | \(0.80\) | \(1.75\) |
   !! | \(-2.5\)   | \(0.20\) | \(1.00\) | \(-1.05\) | \(1.35\) | \(1.25\) | \(1.68\) |
   !! | \(-2.5\)   | \(0.20\) | \(2.00\) | \(-1.74\) | \(2.58\) | \(1.25\) | \(2.78\) |
   !!
   !! Some parameter sets for the generic model with \(\kappa = 0.4\),
   !! \(d = -1.2\), \((c_\mu^0)^2=0.3\), \(c_{\psi_1}=m\) and obeying the log-layer
   !! compatibility relation for \(\sigma_\psi\) given above.
   !!
   !! Even though each line in this table represents a different
   !! two-equation model with completely different model constants, each of
   !! the two groups of models (with \(\alpha=-2.0\) and \(\alpha=-2.5\),
   !! respectively) *performs completely identical in all situations
   !! discussed until here.* Thus, the generic model allows for the
   !! formulation of groups of two-equation models with fully controlled
   !! properties from the outset. As discussed by [Umlauf and Burchard (2003)](../page/bibliography.html#UmlaufBurchard2003),
   !! one more constraint is necessary to obtain the final values of all
   !! parameters, including the exponents \(m\) and \(n\). These authors suggested
   !! that the first line in the table above yields a model with excellent
   !! properties in all flows they considered.
   !!
   !!
   !! #### Mixed layer deepening
   !!
   !!
   !! The correct prediction of mixed layer deepening into a stratified
   !! fluid due to a wind stress at the surface is one of the most crucial
   !! requirements for an oceanic turbulence model. This situation has been
   !! frequently interpreted by analogy with the classical experiment of
   !! [Kato and Phillips (1969)](../page/bibliography.html#KatoPhillips69) and its re-interpretation by [Price (1979)](../page/bibliography.html#Price79), in
   !! which the entrainment in a linearly stratified fluid subject to a
   !! constant surface stress was investigated. The results of this
   !! experiment have been used by numerous authors to calibrate their
   !! turbulence models.
   !!
   !! In particular, it has been shown by [Burchard and Bolding (2001)](../page/bibliography.html#BurchardBolding2001) for the
   !! \(k\)-\(\epsilon\) model of [Rodi (1987)](../page/bibliography.html#Rodi87), by [Burchard (2001)](../page/bibliography.html#Burchard2001c) for the
   !! \(q^2 l\) model of [Mellor and Yamada (1982)](../page/bibliography.html#MellorYamada82), and by [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003)
   !! for the \(k\)-\(\omega\) model of [Wilcox (1988)](../page/bibliography.html#Wilcox88) that, remarkably, the mixed
   !! layer depth predicted by these models depends almost exclusively on
   !! the value of the Richardson number, \(Ri=N^2/M^2\), computed in a
   !! *homogeneous*, stratified shear-flow in steady-state. This value is
   !! usually referred to as the steady-state Richardson number, \(Ri_{st}\)
   !! ([Rohr et al. (1988)](../page/bibliography.html#Rohretal88), [Kaltenbach et al. (1994)](../page/bibliography.html#Kaltenbachetal94), [Jacobitz et al. (1997)](../page/bibliography.html#Jacobitzetal97),
   !! [Shih et al. (2000)](../page/bibliography.html#Shihetal2000)).
   !!
   !! [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003) showed that in the context of models considered
   !! in GOTM, the steady-state Richardson number is determined by the
   !! relation
   !! \begin{equation}
   !! \label{Ri_st}
   !! Ri_{st}=\dfrac{c_\mu}{{c_\mu}'} \dfrac{c_{\psi 2} - c_{\psi 1}}{c_{\psi 2} - c_{\psi 3}}
   !! \point
   !! \end{equation}
   !! Since it is well-known that, with the equilibrium assumption \(P+G=\epsilon\),
   !! stability functions reduce to functions of \(Ri\) only
   !! ([Mellor and Yamada (1974)](../page/bibliography.html#MellorYamada74), [Galperin et al. (1988)](../page/bibliography.html#Galperinetal88)), \(\eqref{Ri_st}\) is a
   !! non-linear equation for the model constant \(c_{\psi 3}\) for given
   !! \(Ri_{st}\). Note, that the structure parameters, \(m\) and \(n\), do not
   !! appear in \(\eqref{Ri_st}\). This implies that the type of the two-equation
   !! model is irrelevant for the prediction of the mixed layer depth, as
   !! long as \(\eqref{Ri_st}\) is fulfilled for identical \(Ri_{st}\). Numerical
   !! examples with very different values of \(m\) and \(n\) confirmed indeed
   !! that the mixed layer depth only depends on \(Ri_{st}\).
   !! The experiment of [Kato and Phillips (1969)](../page/bibliography.html#KatoPhillips69) could almost perfectly be
   !! reproduced, provided the parameter \(c_{\psi 3}\) was chosen to
   !! correspond to \(Ri_{st}\approx0.25\), see [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003).
   !! Note, that in instable
   !! situations, a different value of the parameter \(c_{\psi 3}\) needs to
   !! be used. This does not cause a discontinuity in the model because the
   !! buoyancy term in \(\eqref{generic}\) is zero at the transition.  An
   !! evaluation of the length-scale equations in convective flows, however,
   !! is intimately related to the third-order modelling of the triple
   !! correlation terms, a topic outside the scope of this documentation.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

  IMPLICIT NONE

!
   real(rk)                   ::  rad
   real(rk), external         ::  compute_cpsi3,compute_rist
! do some checks

   if (tke_method.ne.tke_keps) then
      STDERR 'The generic scale equation should be used only'
      STDERR 'in connection with the dynamic equation for'
      STDERR 'the tke (use tke_method = 2).'
      STDERR 'Please change the turbulence configuration accordingly'
      STDERR 'Program aborts now in turbulence.F90'
      error stop
   endif

   if (gen_d.gt.0._rk) then
      STDERR 'Temporal decay rate d in homogeneous'
      STDERR 'turbulence has to be negative.'
      STDERR 'Measured values are: -1.0 < d < -1.3'
      STDERR 'Please change the turbulence configuration accordingly'
      STDERR 'Program aborts now in turbulence.F90'
      error stop
   endif

   if (gen_alpha.gt.0._rk) then
      STDERR 'Decay exponent alpha has to be negative.'
      STDERR 'Measured values are: -3 < alpha < -2'
      STDERR 'Please change the turbulence configuration accordingly'
      STDERR 'Program aborts now in turbulence.F90'
      error stop
   endif

   if (gen_l.lt.0._rk) then
      STDERR 'Slope L of the length scale in shear-free'
      STDERR 'turbulence has to be positive.'
      STDERR 'Measured values are: 0.15 < L < 0.25'
      STDERR 'Please change the turbulence configuration accordingly'
      STDERR 'Program aborts now in turbulence.F90'
      error stop
   endif

! compute the parameters as decribed in
! Umlauf and Burchard, J. Mar. Res., 2003
   cpsi1    = gen_m
   sig_kpsi = 1.5_rk*(gen_alpha*gen_l)**2/(rcm*cm0**2)
   sig_k    = sig_kpsi

   rad      = 8._rk*gen_alpha**2._rk*gen_l**2._rk*(2._rk+gen_d)**2._rk* &
                   (rcm*kappa**2._rk-gen_l**2._rk)*gen_m*(1._rk+2._rk*gen_m) + &
                   ( -4._rk*gen_d*rcm*kappa**2._rk*gen_m &
                     +gen_alpha*gen_l**2._rk*(2._rk+gen_d)*(1._rk+4._rk*gen_m) )**2._rk

! check for negative radicand and compute n
   if (rad.gt.0) then
      gen_n = -1._rk/( 4._rk*(2._rk+gen_d)*(rcm*kappa**2._rk-gen_l**2._rk) )* &
           ( 4._rk*gen_d*rcm*kappa**2._rk*gen_m &
             -gen_alpha*gen_l**2._rk*(2._rk+gen_d)*(1._rk+4._rk*gen_m) + sqrt(rad) )

   else
      STDERR 'Negative radicand discovered in computing'
      STDERR 'exponent n of the generic model.'
      STDERR 'Please choose other value for gen_m in the turbulence configuration'
      STDERR 'Program aborts now in turbulence.F90'
      error stop
   endif

! check for positive exponent n
   if (gen_n.gt.0._rk) then
      STDERR 'A positive exponent n of the lengt scale l'
      STDERR 'has been computed. This indicates that the model'
      STDERR 'would require a wall-function.'
      STDERR 'Please change the turbulence configuration accordingly'
      STDERR 'Program aborts now in turbulence.F90'
      error stop
   endif

! compute Schmidt-number for psi
   sig_psi  = 2._rk*kappa**2._rk*gen_d*gen_n/(cm0**2*(gen_d+2._rk))

! check for negative Schmidt-number sig_psi
   if (sig_psi.lt.0._rk) then
      STDERR 'A negative Schmidt-number sig_psi has been'
      STDERR 'computed. Physically, that does not make sense.'
      STDERR 'Possible reason: You set gen_d < -2 in the turbulence configuration?'
      STDERR 'Please change the turbulence configuration accordingly'
      STDERR 'Program aborts now in turbulence.F90'
      error stop
   endif
   cpsi2    = gen_n**2*kappa**2/(cm0**2*sig_psi)+cpsi1

! compute c3 from given steady-state Richardson-number, or vice-versa
   if (compute_c3)  then
      cpsi3minus = compute_cpsi3(cpsi1,cpsi2,Ri_st)
   else
      ri_st      = compute_rist(cpsi1,cpsi2,cpsi3minus)
   endif

! compute c3 for unstable stratification corresponding to a certain
! ce3 in the k-epsilon model

   cpsi3plus=(1.5_rk-ce3plus)*gen_n+gen_m

   return
   end subroutine generate_model

!-----------------------------------------------------------------------

   subroutine analyse_model
   !! Analyse the turbulence models
   !!
   !! This routine analyses all models in GOTM for their physical properties
   !! implied by chosen model parameters. These results can be displayed by
   !! calling the internal routine `report_model()`, also defined in the
   !! `turbulence` module (see [[report_model]]).
   !!
   !! In most cases, the relations connecting model parameters and physical
   !! properties have already been derived in [[generate_model]]:
   !! the von Kármán constant, \(\kappa\), follows from the log-layer relation for \(\sigma_\psi\),
   !! the decay rate in homogeneous turbulence , \(d\), from the relation for \(d\), and
   !! the steady-state Richardson-number from the relation for \(Ri_{st}\). These relations have
   !! been obtained in "generic" form (see [[genericeq]]), but relations
   !! for specific models, like the \(k\)-\(\epsilon\) model or the \(k\)-\(\omega\) model,
   !! can be derived by simply adopting the exponents and model constants
   !! compiled in the tables in [[genericeq]].
   !!
   !! The decay rates \(\alpha\) and \(L\) in shear-free turbulence follow from
   !! the physically meaningful roots of \(\eqref{GE_alphaL_1}\) and \(\eqref{GE_alphaL_2}\),
   !! which are
   !! \begin{equation}
   !! \label{GE_alphaL}
   !! \begin{array}{rcl}
   !! \alpha
   !! &=& -
   !! \dfrac{4 n {(\sigma_k^\psi)}^\frac{1}{2}}
   !! { (1+4m) {(\sigma_k^\psi)}^\frac{1}{2} - {(\sigma_k^\psi + 24 \sigma_\psi c_{\psi 2} )}^\frac{1}{2}} \comma \\[8mm]
   !! L
   !! &=&
   !! c_\mu^0 R^{\frac{1}{2}} \left(
   !! \dfrac{ (1+4m+8m^2) \sigma_k^\psi
   !! + 12 \sigma_\psi c_{\psi 2}
   !! - (1+4m) ( {\sigma_k^\psi} ( \sigma_k^\psi
   !! + 24 \sigma_\psi c_{\psi 2} ))^\frac{1}{2}  }{12 n^2}
   !! \right)^\frac{1}{2}
   !! \comma
   !! \end{array}
   !! \end{equation}
   !! where it should be recalled that \(R=c_\mu^0/c_\mu\).
   !! For the standard models (without ASM), \(R=1\) may be assumed. Then,
   !! with the values from the tables in [[genericeq]],
   !! solutions for the \(k\)-\(\epsilon\) model of [Rodi (1987)](../page/bibliography.html#Rodi87),
   !! and the \(k\)-\(\omega\) model of [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003) can be directly
   !! recovered as special cases of this equation.
   !!
   !! Due to its wall-functions, the model of [Mellor and Yamada (1982)](../page/bibliography.html#MellorYamada82) described
   !! in [[lengthscaleeq]] requires a slightly more complicated
   !! analysis. For this model, the von Kármán constant is computed
   !! according to
   !! \begin{equation}
   !! \label{kappaMY}
   !! \kappa = \sqrt{\dfrac{E_2 - E_1 + 1}{S_l B_1}}
   !! \point
   !! \end{equation}
   !!
   !! The decay rates in shear-free turbulence can be shown to be
   !! \begin{equation}
   !! \label{MY_alphaL}
   !! \begin{array}{rcl}
   !! \alpha
   !! &=& \dfrac{5 \kappa B_1^{\frac{1}{2}} S_l
   !! + \left( 12 E_2 \left( 2 S_l - S_q \right)
   !! +  B_1 \kappa^2 S_l \left(S_l + 12 S_q \right) \right)^{\frac{1}{2}}}{
   !! 3 \kappa B_1^{\frac{1}{2}} (S_q - 2 S_l)  }  \\[0pt]
   !! L
   !! &=&
   !! \kappa \left(
   !! \dfrac{\cal N }{
   !! 6 S_q (E_2 - B_1 \kappa^2 S_l )^2}
   !! \right)^\frac{1}{2}
   !! \comma
   !! \end{array}
   !! \end{equation}
   !! where we introduced the abbreviation
   !! \begin{equation}
   !! \begin{array}{rcl}
   !! {\cal N}
   !! &=&
   !! 6 E_2 \left( 2 S_l - S_q \right)
   !! + B_1 \kappa^2 S_l \left( 13 S_l + 6 S_q \right) \\[2mm]
   !! &-& 5 B_1^\frac{1}{2} \kappa S_l \left( 12 E_2 (2 S_l-S_q)
   !! + B_1 \kappa^2 S_l (S_l + 12 S_q )\right)^\frac{1}{2}
   !! \point
   !! \end{array}
   !! \end{equation}
   !! These equations replace \(\eqref{GE_alphaL}\) for the model of [Mellor and Yamada (1982)](../page/bibliography.html#MellorYamada82).
   !! Decay-rates for this model do not at all depend on the stability
   !! functions. However, they depend on the parameter \(E_2\) of the
   !! wall-functions. This parameter, however, has been derived for
   !! wall-bounded shear flows, and it is not very plausible to find it in an
   !! expression for *shear-free* flows.
   !!
   !! The routine `analyse_model()` works also for one-equation models,
   !! where the length-scale, \(l\), is prescribed by an analytical expression
   !! (see [[algebraiclength]]).  However, some attention has to be paid
   !! in interpreting the results. First, it is clear that these models cannot
   !! predict homogeneous turbulence, simply because all formulations rely on
   !! some type of modified boundary layer expressions for the length-scale.
   !! This impies that a well-defined decay rate, \(d\), and a steady-state
   !! Richardson-number, \(Ri_{st}\), cannot be computed. Second, the von
   !! Kármán constant, \(\kappa\), does not follow from the log-layer relation for
   !! \(\sigma_\psi\) (see [[generate_model]]) or from the relation for \(\kappa\) of the
   !! Mellor-Yamada model given above, because \(\kappa\) now relates directly to
   !! the prescribed slope of the length-scale close to the bottom or the surface.
   !! Third, in shear-free flows, \(\eqref{GE_alphaL}\)\(_1\) \(\alpha\) given above
   !! (generic and Mellor-Yamada model) remain
   !! valid, provided the planar source of the spatially decaying turbulence
   !! is located at \(z=0\). Then, the slope of the length-scale, \(L\),
   !! defined in \(\eqref{power_law}\) can be identified
   !! with the prescribed slope, \(\kappa\), and these expressions for \(\alpha\) are identical
   !! to the solutions suggested by [Craig and Banner (1994)](../page/bibliography.html#CraigBanner94).
   !!
   !! In this context, it should be pointed out that the
   !! shear-free solutions also have a
   !! direct relation to an important oceanic situation. If the planar
   !! source of turbulence is assumed to be located at \(z=0\),
   !! and if the injected turbulence is identified with turbulence caused
   !! by breaking surface-waves, then it can be shown that \(\eqref{GE_alphaL}\) or \(\eqref{MY_alphaL}\) are valid in a thin boundary layer adjacent to the
   !! suface. Further below, to classical law of the wall determines the
   !! flow, see [Craig and Banner (1994)](../page/bibliography.html#CraigBanner94) and [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

!
   real(rk)                   :: rad,one=1.0_rk
   real(rk), external         :: compute_cpsi3,compute_rist
!  compute the basic properties of all models available

   select case(len_scale_method)
   case(Parabolic)

      if (compute_kappa) kappa=0.4_rk
      gen_l     = kappa
      gen_alpha = -sqrt(2._rk/3._rk*cm0**2._rk*rcm*sig_k/gen_l**2._rk)

   case(Triangular)

      if (compute_kappa) kappa=0.4_rk
      gen_l     = kappa
      gen_alpha = -sqrt(2._rk/3._rk*cm0**2._rk*rcm*sig_k/gen_l**2._rk)

   case(Xing_Davies)

      if (compute_kappa) kappa=0.4_rk
      gen_l     = kappa
      gen_alpha = -sqrt(2._rk/3._rk*cm0**2._rk*rcm*sig_k/gen_l**2._rk)

   case(Robert_Ouellet)

      if (compute_kappa) kappa=0.4_rk
      ! Slope at the surface computed from the analytical profile
      ! of Robert and Ouellet (1987) (see algebraiclength.F90):
      ! gen_l and gen_alpha will not be computed since they require
      ! the depth, and the surface and bed roughness length, three
      ! quantities which are not available in init_turbulence when
      ! the GOTM turbulence module is coupled to 3D models.

   case(Blackadar)

      if (compute_kappa) kappa=0.4_rk
      gen_l     = kappa
      gen_alpha = -sqrt(2._rk/3._rk*cm0**2._rk*rcm*sig_k/gen_l**2._rk)

   case(Bougeault_Andre)

      !     This needs a check
      if (compute_kappa) kappa=0.4_rk
      gen_l     = kappa
      gen_alpha = -sqrt(2._rk/3._rk*cm0**2._rk*rcm*sig_k/gen_l**2._rk)

   case(diss_eq)

      ! compute kappa from the parameters
      if (compute_kappa)  then
         rad=sig_e*(ce2-ce1)
         if (rad .gt. 0) then
            kappa=cm0*sqrt(rad)
         else
            STDERR 'Negative radicand discovered in computing'
            STDERR 'kappa for the k-epsilon model.'
            STDERR 'Possible reason: you took ce2 < ce1 '
            STDERR 'Please change the turbulence configuration accordingly.'
            STDERR 'Program aborts now in turbulence.F90'
            error stop
         endif
         if (sig_peps) then
            STDERR 'For using the Craig & Banner 1994 parameterisation'
            STDERR 'by Burchard (2001) kappa must be prescribed.'
            STDERR 'For doing so, compute_kappa=.false. must be set.'
            STDERR 'Please change the turbulence configuration accordingly.'
            STDERR 'Program aborts now in turbulence.F90'
            error stop
         end if

         sig_e0=sig_e  ! use constant Schmidt-number always

      ! or compute the Schmidt-number for given kappa
      else

         sig_e= kappa**2/(ce2-ce1)/cm0**2

         ! compute Schmidt-number for Burchard (2001) wave-breaking
         if (sig_peps) then
            craig_m=sqrt(1.5_rk*cmsf**2*sig_k/kappa**2)
            sig_e0=(4._rk/3._rk*craig_m+1._rk)*(craig_m+1._rk)*kappa**2/(ce2*cmsf**2)
         else
            sig_e0=sig_e
         endif
      endif


      ! compute model propeties
      gen_d      = 1._rk/(1._rk-ce2)
      gen_alpha  = 4._rk*sqrt(sig_k)/(7._rk*sqrt(sig_k)-sqrt(sig_k+24._rk*sig_e0*ce2))
      gen_l      = cm0*sqrt(rcm)*sqrt( (25._rk*sig_k+12._rk*sig_e0*ce2 -  &
                   7._rk*sqrt(sig_k*(sig_k+24._rk*sig_e0*ce2 ) ) ) / 12._rk )

      ! compute c3 from given steady-state Richardson-number, or vice-versa
      if (compute_c3)  then
         ce3minus  =  compute_cpsi3(ce1,ce2,Ri_st)
      else
         ri_st     =  compute_rist(ce1,ce2,ce3minus)
      endif
      
   case(omega_eq)

      ! compute kappa from the parameters
      if (compute_kappa)  then
         rad=sig_w*(cw2-cw1)
         if (rad .gt. 0) then
            kappa=cm0*sqrt(rad)
         else
            STDERR 'Negative radicand discovered in computing'
            STDERR 'kappa for the k-omega model.'
            STDERR 'Possible reason: you took cw2 < cw1 '
            STDERR 'Please change the turbulence configuration accordingly.'
            STDERR 'Program aborts now in turbulence.F90'
            error stop
         endif

      ! or compute the Schmidt-number for given kappa
      else
         sig_w= kappa**2/(cw2-cw1)/cm0**2
      endif


      ! compute model propeties
      sig_k      = sig_kw
      gen_d      = - 1._rk/cw2
      gen_alpha  = 4._rk*sqrt(sig_k)/(3._rk*sqrt(sig_k)-sqrt(sig_k+24._rk*sig_w*cw2))
      gen_l      = cm0*sqrt(rcm)*sqrt( (5._rk*sig_k+12._rk*sig_w*cw2 -  &
                   3._rk*sqrt(sig_k*(sig_k+24._rk*sig_w*cw2 ) ) ) / 12._rk )

      ! compute c3 from given steady-state Richardson-number, or vice-versa
      if (compute_c3)  then
         cw3minus  =  compute_cpsi3(cw1,cw2,Ri_st)
      else
         ri_st     =  compute_rist(cw1,cw2,cw3minus)
      endif
      
   case(generic_eq)
      rad=sig_psi*(cpsi2-cpsi1)/gen_n**2._rk
      if (rad.gt.0) then
         kappa=cm0*sqrt(rad)
      else
         STDERR 'Negative radicand discovered in computing'
         STDERR 'kappa for the generic model.'
         STDERR 'Possible reason: you took cpsi2 < cpsi1'
         STDERR 'Please change the turbulence configuration accordingly.'
         STDERR 'Program aborts now in turbulence.F90'
         error stop
      endif
      
      ! compute model propeties
      sig_k      = sig_kpsi
      gen_d      = -2._rk*gen_n/(2._rk*gen_m + gen_n - 2._rk*cpsi2)
      gen_alpha  = -4._rk*gen_n*sqrt(sig_k) / &
                    ( (1._rk+4._rk*gen_m)*sqrt(sig_k) &
                     - sqrt(sig_k + 24._rk*sig_psi*cpsi2 ) )
      gen_l      = cm0*sqrt(rcm)* &
                  sqrt( ( (1._rk+4._rk*gen_m+8._rk*gen_m**2)*sig_k &
                         + 12._rk*sig_psi*cpsi2 &
                         - (1._rk+4._rk*gen_m) &
                            *sqrt(sig_k*(sig_k+24._rk*sig_psi*cpsi2)) ) &
                       /(12._rk*gen_n**2._rk) )

      ! compute c3 from given steady-state Richardson-number, or vice-versa
      if (compute_c3)  then
         cpsi3minus  =  compute_cpsi3(cpsi1,cpsi2,Ri_st)
      else
         ri_st       =  compute_rist(cpsi1,cpsi2,cpsi3minus)
      endif

      ! compute c3 for unstable stratification from corresponding value of
      ! ce3 for the k-epsilon model
      cpsi3plus=(1.5_rk-ce3plus)*gen_n+gen_m


   case(length_eq)
      ! compute kappa from the parameters or vice-versa
      if (compute_kappa)  then
         rad = (e2-e1+1._rk)/(sl*b1)
         if (rad.gt.0) then
            kappa=sqrt(rad)
         else
            STDERR 'Negative radicand discovered in computing'
            STDERR 'kappa for the Mellor-Yamada model.'
            STDERR 'Possible reason: you took E2 < E1-1 '
            STDERR 'Please change the turbulence configuration accordingly.'
            STDERR 'Program aborts now in turbulence.F90'
            error stop
         endif
      else
         ! E_2 instead of S_l is used here to tune kappa
         e2=kappa**2*b1*sl+e1-1._rk
      endif
      ! d=-1 always for the Mellor-Yamada (1982) model
      gen_d      = -1._rk

      ! spatial decay rates of turbulence from a planar source are
      ! given here for the Mellor-Yamada model with (!) function.
      ! This corresponds to the wave-breaking case.
      gen_alpha  = ( 5._rk*kappa*sqrt(b1)*sl &
                    +sqrt(12._rk*e2*(2._rk*sl-sq)+b1*kappa**2._rk*sl*(sl+12._rk*sq) ) ) &
                  /( 3._rk*kappa*sqrt(b1)*(sq-2*sl) )
      gen_l = kappa*sqrt( ( 6._rk*e2*(2._rk*sl-sq)+b1*kappa**2._rk*sl*(13._rk*sl+6._rk*sq) &
                           -5._rk*sqrt(b1)*kappa*sl*sqrt( 12._rk*e2*(2._rk*sl-sq) &
                           +b1*kappa**2._rk*sl*(sl+12._rk*sq) ) ) &
                              /(6._rk*sq*(e2-b1*kappa**2._rk*sl)**2._rk) )

      ! compute E3 from given steady-state Richardson-number, or vice-versa
      if (compute_c3)  then
         e3      = compute_cpsi3(e1,one,Ri_st)
      else
         ri_st   = compute_rist(e1,one,e3)
      endif

   case default
   end select

   return
   end subroutine analyse_model

!-----------------------------------------------------------------------

   subroutine report_model
   !! Report turbulence model
   !!
   !! This routine reports on the parameters and the propeties
   !! of all turbulence models implemented in GOTM. Results are
   !! written to the screen.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

! Report on the properties of each model

   select case(len_scale_method)
      case(Parabolic)
         LEVEL2 ' '
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 'You are using a one-equation model'
         LEVEL2 'with a parabolic prescribed length-scale.'
         LEVEL2 'The properties of this model are:'
         LEVEL2 ' '
         LEVEL3 'Schmidt-number for k,          sig_k =', sig_k
         LEVEL3 'von Karman constant,           kappa =', kappa
         LEVEL2 ' '

         LEVEL3 'Value of the stability function'
         LEVEL3 'in the log-law,                   cm0 =', cm0
         LEVEL3 'in shear-free turbulence,        cmsf =', cmsf
         LEVEL2 ' '
         LEVEL3 'At the surface:'
         LEVEL3 'spatial decay rate (no shear), alpha =', gen_alpha
         LEVEL3 'length-scale slope (no shear), L     =', gen_l
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 ' '
      case(Triangular)
         LEVEL2 ' '
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 'You are using a one-equation model'
         LEVEL2 'with a triangular prescribed length-scale.'
         LEVEL2 'The properties of this model are:'
         LEVEL2 ' '
         LEVEL3 'Schmidt-number for k,          sig_k =', sig_k
         LEVEL3 'von Karman constant,           kappa =', kappa
         LEVEL2 ' '
         LEVEL3 'Value of the stability function'
         LEVEL3 'in the log-law,                   cm0 =', cm0
         LEVEL3 'in shear-free turbulence,        cmsf =', cmsf
         LEVEL2 ' '
         LEVEL3 'At the surface:'
         LEVEL3 'spatial decay rate (no shear), alpha =', gen_alpha
         LEVEL3 'length-scale slope (no shear), L     =', gen_l
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 ' '
       case(Xing_Davies)
         LEVEL2 ' '
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 'You are using a one-equation model'
         LEVEL2 'with the prescribed length-scale of Xing and Davies (1995)'
         LEVEL2 'The properties of this model are:'
         LEVEL2 ' '
         LEVEL3 'Schmidt-number for k,          sig_k =', sig_k
         LEVEL3 'von Karman constant,           kappa =', kappa
         LEVEL2 ' '
         LEVEL3 'Value of the stability function'
         LEVEL3 'in the log-law,                   cm0 =', cm0
         LEVEL3 'in shear-free turbulence,        cmsf =', cmsf
         LEVEL2 ' '
         LEVEL3 'At the surface:'
         LEVEL3 'spatial decay rate (no shear), alpha =', gen_alpha
         LEVEL3 'length-scale slope (no shear), L     =', gen_l
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 ' '
      case(Robert_Ouellet)
         LEVEL2 ' '
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 'You are using a one-equation model'
         LEVEL2 'with the prescribed length-scale of Robert and Ouellet (1987)'
         LEVEL2 ' '
         LEVEL2 'The properties of this model are:'
         LEVEL3 'Schmidt-number for k,          sig_k =', sig_k
         LEVEL3 'von Karman constant,           kappa =', kappa
         LEVEL2 ' '
         LEVEL3 'Value of the stability function'
         LEVEL3 'in the log-law,                   cm0 =', cm0
         LEVEL3 'in shear-free turbulence,        cmsf =', cmsf
         LEVEL2 ' '
         LEVEL3 'At the surface:'
         LEVEL3 'spatial decay rate (no shear), alpha = not computed'
         LEVEL3 'length-scale slope (no shear),     L = not computed'
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 ' '
      case(Blackadar)
         LEVEL2 ' '
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 'You are using a one-equation model'
         LEVEL2 'with the length-scale of Blackadar (1962)'
         LEVEL2 'The properties of this model are:'
         LEVEL2 ' '
         LEVEL3 'Schmidt-number for k,          sig_k =', sig_k
         LEVEL3 'von Karman constant,           kappa =', kappa
         LEVEL2 ' '
         LEVEL3 'Value of the stability function'
         LEVEL3 'in the log-law,                   cm0 =', cm0
         LEVEL3 'in shear-free turbulence,        cmsf =', cmsf
         LEVEL2 ' '
         LEVEL3 'At the surface:'
         LEVEL3 'spatial decay rate (no shear), alpha =', gen_alpha
         LEVEL3 'length-scale slope (no shear),     L =', gen_l
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 ' '
      case(Bougeault_Andre)
         LEVEL2 ' '
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 'You are using a one-equation model'
         LEVEL2 'with the length-scale of Bougeault and Andre (1986)'
         LEVEL2 'The properties of this model are:'
         LEVEL2 ' '
         LEVEL3 'Schmidt-number for k,          sig_k =', sig_k
         LEVEL3 'von Karman constant,           kappa =', kappa
         LEVEL2 ' '
      case(diss_eq)
         LEVEL2 ' '
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 'You are using the k-epsilon model'
         LEVEL2 'with the following properties:'
         LEVEL2 ' '
         LEVEL3 'ce1                                  =', ce1
         LEVEL3 'ce2                                  =', ce2
         LEVEL3 'ce3minus                             =', ce3minus
         LEVEL3 'ce3plus                              =', ce3plus
         LEVEL3 'cex                                  =', cex
         LEVEL3 'ce4                                  =', ce4
         LEVEL3 'sig_k                                =', sig_k
         LEVEL3 'sig_e                                =', sig_e
         LEVEL2 ' '
         LEVEL3 'Value of the stability function'
         LEVEL3 'in the log-law,                   cm0 =', cm0
         LEVEL3 'in shear-free turbulence,        cmsf =', cmsf
         LEVEL2 ' '
         LEVEL3 'von Karman constant,           kappa =', kappa
         LEVEL3 'homogeneous decay rate,            d =', gen_d
         LEVEL3 'spatial decay rate (no shear), alpha =', gen_alpha
         LEVEL3 'length-scale slope (no shear),     L =', gen_l
         LEVEL3 'steady-state Richardson-number, Ri_st=', ri_st
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 ' '
      case(omega_eq)
         LEVEL2 ' '
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 'You are using the k-omega model'
         LEVEL2 'with the following properties:'
         LEVEL2 ' '
         LEVEL3 'cw1                                  =', cw1
         LEVEL3 'cw2                                  =', cw2
         LEVEL3 'cw3minus                             =', cw3minus
         LEVEL3 'cw3plus                              =', cw3plus
         LEVEL3 'cwx                                  =', cwx
         LEVEL3 'cw4                                  =', cw4
         LEVEL3 'sig_k                                =', sig_k
         LEVEL3 'sig_w                                =', sig_w
         LEVEL2 ' '
         LEVEL3 'Value of the stability function'
         LEVEL3 'in the log-law,                   cm0 =', cm0
         LEVEL3 'in shear-free turbulence,        cmsf =', cmsf
         LEVEL2 ' '
         LEVEL3 'von Karman constant,           kappa =', kappa
         LEVEL3 'homogeneous decay rate,            d =', gen_d
         LEVEL3 'spatial decay rate (no shear), alpha =', gen_alpha
         LEVEL3 'length-scale slope (no shear),     L =', gen_l
         LEVEL3 'steady-state Richardson-number, Ri_st=', ri_st
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 ' '
      case(length_eq)
         LEVEL2 ' '
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 'You are using the Mellor-Yamada model'
         LEVEL2 'with the following properties:'
         LEVEL2 ' '
         LEVEL3 'B1                                   =', b1
         LEVEL3 'E1                                   =', e1
         LEVEL3 'E2                                   =', e2
         LEVEL3 'E3                                   =', e3
         LEVEL3 'Ex                                   =', ex
         LEVEL3 'E6                                   =', e6
         LEVEL3 'Sq                                   =', sq
         LEVEL3 'Sl                                   =', sl
         LEVEL2 ' '
         LEVEL3 'Value of the stability function'
         LEVEL3 'in the log-law,                   cm0 =', cm0
         LEVEL3 'in shear-free turbulence,        cmsf =', cmsf
         LEVEL2 ' '
         LEVEL3 'von Karman constant,           kappa =', kappa
         LEVEL3 'homogeneous decay rate,            d =', gen_d
         LEVEL3 'steady-state Richardson-number, Ri_st=', ri_st
         LEVEL2 ' '
         LEVEL3 'At the surface (i.e. with wall-function):'
         LEVEL3 'spatial decay rate (no shear), alpha =', gen_alpha
         LEVEL3 'length-scale slope (no shear),     L =', gen_l
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 ' '
      case(generic_eq)
         LEVEL2 ' '
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 'You are using the generic two-equation model'
         LEVEL2 'with the following properties:'
         LEVEL2 ' '
         LEVEL3 'exponent of k in psi-equation,    m  =', gen_m
         LEVEL3 'exponent of l in psi-equation,    n  =', gen_n
         LEVEL3 'exponent of cm0 in psi-equation,  p  =', gen_p
         LEVEL3 'cpsi1                                =', cpsi1
         LEVEL3 'cpsi2                                =', cpsi2
         LEVEL3 'cpsi3minus                           =', cpsi3minus
         LEVEL3 'cpsi3plus                            =', cpsi3plus
         LEVEL3 'cpsix                                =', cpsix
         LEVEL3 'cpsi4                                =', cpsi4
         LEVEL3 'sig_k                                =', sig_kpsi
         LEVEL3 'sig_psi                              =', sig_psi
         LEVEL2 ' '
         LEVEL3 'Value of the stability function'
         LEVEL3 'in the log-law,                   cm0 =', cm0
         LEVEL3 'in shear-free turbulence,        cmsf =', cmsf
         LEVEL2 ' '
         LEVEL3 'von Karman constant,           kappa =', kappa
         LEVEL3 'homogeneous decay rate,            d =', gen_d
         LEVEL3 'spatial decay rate (no shear), alpha =', gen_alpha
         LEVEL3 'length-scale slope (no shear),     L =', gen_l
         LEVEL3 'steady-state Richardson-number, Ri_st=', ri_st
         LEVEL2 '--------------------------------------------------------'
         LEVEL2 ' '
      case default
   end select

   return
   end subroutine report_model

!-----------------------------------------------------------------------

   subroutine do_turbulence(nlev,dt,depth,u_taus,u_taub,z0s,z0b,h,      &
                            NN,SS,xP, SSCSTK, SSSTK)
   !! Manage turbulence time-stepping
   !!
   !! turbulence scheme. It determines the order, in which
   !! turbulence variables are updated, and calls
   !! other member functions updating
   !! the TKE, the length-scale, the dissipation rate, the ASM etc.
   !! Note, that the list of arguments in `do_turbulence()` corresponds
   !! exactly to those mean flow and grid-related variables required to update
   !! the turbulent quantities. These variables have to be passed
   !! from a 3-D model, if the `turbulence` module of GOTM is used
   !! for the computation of the turbulent fluxes. Do not forget to call
   !! `init_turbulence()` from the 3-D model before the first call to
   !! `do_turbulence()`.
   !!
   !!
   !! The variable `turb_method` determines the essential structure
   !! of the calls in `do_turbulence()`. At the moment, the following
   !! model types are available:
   !!
   !! - `turb_method: no_model` (0): constant diffusivities (`turb_param: const_num`,
   !!   `const_nuh`).
   !! - `turb_method: first_order` (2) corresponds to models computing the diffusivities
   !!   from the TKE and the turbulent length scale according to \(\eqref{nu}\). TKE and length scale
   !!   are computed from dynamic PDEs or algebraic relations, an empirical (i.e. not
   !!   derived from a second-order model) stability function is used, see
   !!   [[stabilityfunctions]].
   !! - `turb_method: second_order` (3) corresponds to a second-order model for the
   !!   turbulent fluxes.
   !! - `turb_method: cvmix` (100): the diffusivities come from CVMix (computed outside
   !!   this module; `do_turbulence` is not called).
   !!
   !! The second-order models fall into different categories, depending on the
   !! value of `second_method`. These models, discussed in detail
   !! in the section on explicit models for vertical shear and stratification
   !! in the GOTM manual, are listed in the following.
   !!
   !! - `second_method = 1` corresponds to algebraic quasi-equilibrium models
   !!   with scaling in the spirit of [Galperin et al. (1988)](../page/bibliography.html#Galperinetal88), see [[cmue_d]].
   !! - `second_method = 2` corresponds to algebraic models
   !!   assuming \(P_b=\epsilon_b\), and hence using the equilibrium expression
   !!   \(\overline{T} = r \gamma_3 \overline{N}^2\). Furthermore,
   !!   full equilibrium \(P+G=\epsilon\) and \(P_b=\epsilon_b\) is assumed for the
   !!   computation of the non-linear terms \({\cal N}\) and \({\cal N}_b\) in \(\eqref{NandNb}\), see [[cmue_c]]
   !! - `second_method = 3` corresponds to algebraic models assuming
   !!   full equilibrium \(P+G=\epsilon\) and \(P_b=\epsilon_b\) for the
   !!   computation of the non-linear terms \({\cal N}\) and \({\cal N}_b\) in \(\eqref{NandNb}\). Now, however,
   !!   also an equation for (half) the buoyancy variance \(k_b\) is solved,
   !!   leading to the appearance of the counter-gradient term \(\Gamma\) in \(\eqref{b13}\), see [[cmue_b]].
   !!   This model is not yet fully tested and therefore not available.
   !!
   !! Depending on the values of `kb_method` and `epsb_method`, different
   !! algebraic or differential equations for \(k_b\) and \(\epsilon_b\) are solved for
   !! `second_method = 3,4`.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Hans Burchard, Lars Umlauf

   IMPLICIT NONE

   interface
      subroutine production(nlev,NN,SS,xP, SSCSTK, SSSTK)
        ! Arguments
        use gotm_kinds, only: rk
        integer,  intent(in) :: nlev
           !! Number of vertical layers

        real(rk), intent(in) :: NN(0:nlev)
           !! Buoyancy frequency squared (1/s^2)
        real(rk), intent(in) :: SS(0:nlev)
           !! Shear frequency squared (1/s^2)
        real(rk), intent(in), optional :: xP(0:nlev)
           !! Extra production of TKE (m^2/s^3)
        real(rk), intent(in), optional :: SSCSTK(0:nlev)
           !! Stokes-Eulerian cross-shear squared (1/s^2)
        real(rk), intent(in), optional :: SSSTK (0:nlev)
           !! Stokes shear squared (1/s^2)
      end subroutine production

!-----------------------------------------------------------------------

      subroutine alpha_mnb(nlev,NN,SS, SSCSTK, SSSTK)
        ! Arguments
        use gotm_kinds, only: rk
        integer,  intent(in) :: nlev
           !! Number of vertical layers

        real(rk), intent(in) :: NN(0:nlev)
           !! Buoyancy frequency squared (1/s^2)
        real(rk), intent(in) :: SS(0:nlev)
           !! Shear frequency squared (1/s^2)
        real(rk), intent(in), optional :: SSCSTK(0:nlev)
           !! Stokes-Eulerian cross-shear squared (1/s^2)
        real(rk), intent(in), optional :: SSSTK (0:nlev)
           !! Stokes shear squared (1/s^2)
      end subroutine alpha_mnb
   end interface

   integer,  intent(in) :: nlev
      !! number of vertical layers
   real(rk), intent(in) :: dt
      !! time step (s)
   real(rk), intent(in) :: depth
      !! distance between surface and bottom(m)
   real(rk), intent(in) :: u_taus,u_taub
      !! surface and bottom friction velocity (m/s)
   real(rk), intent(in) :: z0s,z0b
      !! surface and bottom roughness length (m)
   real(rk), intent(in) :: h(0:nlev)
      !! layer thickness (m)
   real(rk), intent(in) :: NN(0:nlev)
      !! boyancy frequency squared (1/s^2)
   real(rk), intent(in) :: SS(0:nlev)
      !! shear-frequency squared (1/s^2)
   real(rk), intent(in), optional :: xP(0:nlev)
      !! TKE production due to seagrass friction (m^2/s^3)
   real(rk), intent(in), optional :: SSCSTK(0:nlev)
      !! Stokes-Eulerian cross-shear (1/s^2)
   real(rk), intent(in), optional :: SSSTK (0:nlev)
      !! Stokes shear squared (1/s^2)

   select case (turb_method)
   case (no_model)
      return
   case (algebraic)
!  solve a model for algebraically described diffusity

      STDERR '----------------------------------------------------------'
      STDERR 'Model for turb_method=1 not coded yet.'
      STDERR 'Choose turb_method: no_model, first_order, second_order or cvmix'
      STDERR 'Program execution stopped ...'
      error stop 'turbulence.F90'
      STDERR '----------------------------------------------------------'

   case (first_order)
!  solve a model for tke, length scale
!  empirical stability function

      call production(nlev,NN,SS, xP=xP, SSCSTK=SSCSTK, SSSTK=SSSTK)

      call alpha_mnb(nlev,NN,SS)
      call stabilityfunctions(nlev)
      call do_tke(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
      call do_lengthscale(nlev,dt,depth,u_taus,u_taub,z0s,z0b,h,NN,SS)
      call kolpran(nlev)

      call internal_wave(nlev,NN,SS)


   case (second_order)

!  solve a model for the second moments

      call production(nlev,NN,SS, xP=xP, SSCSTK=SSCSTK, SSSTK=SSSTK)

      select case(scnd_method)
      case (quasi_Eq)
         ! quasi-equilibrium model

         call alpha_mnb(nlev,NN,SS)
         call cmue_d(nlev)
         call do_tke(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call do_kb(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call do_lengthscale(nlev,dt,depth,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call do_epsb(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call alpha_mnb(nlev,NN,SS)
         call kolpran(nlev)

      case (weak_Eq_Kb_Eq)

         call alpha_mnb(nlev,NN,SS)
         call cmue_c(nlev)
         call do_tke(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call do_kb(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call do_lengthscale(nlev,dt,depth,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call do_epsb(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call alpha_mnb(nlev,NN,SS)
         call kolpran(nlev)

      case (weak_Eq_Kb)

      STDERR 'This second-order model is not yet tested.'
      STDERR 'Choose scnd_method=1,2 in the turbulence configuration.'
      STDERR 'Program execution stopped ...'
      error stop 'turbulence.F90'

      case (quasi_Eq_H15)
         ! quasi-equilibrium model
         ! SMC model of Langmuir turbulence (Harcourt, 2015)
!        KK-TODO: test whether SSCSTK and SSSTK are present?

         call alpha_mnb(nlev,NN,SS, SSCSTK=SSCSTK, SSSTK=SSSTK)
         call surface_proximity_function(nlev,depth,h)
         call cmue_d_h15(nlev)
         call do_tke(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call do_kb(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call do_lengthscale(nlev,dt,depth,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call do_epsb(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
         call alpha_mnb(nlev,NN,SS, SSCSTK=SSCSTK, SSSTK=SSSTK)
         call kolpran(nlev)

      case default

      STDERR 'Not a valid method for second-order model'
      STDERR 'Choose scnd_method=1,2,3 in the turbulence configuration.'
      STDERR 'Program execution stopped ...'
      error stop 'turbulence.F90'

      end select

   case default

      STDERR 'Not a valid method for turbulence calculation'
      STDERR 'Choose turb_method: no_model, first_order or second_order'
      STDERR 'Program execution stopped ...'
      error stop 'turbulence.F90'

   end select

   return
 end subroutine do_turbulence

!-----------------------------------------------------------------------

   subroutine do_tke(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
   !! Update the turbulent kinetic energy
   !!
   !! Based on user input, this routine calls the appropriate routines for
   !! calculating the turbulent kinetic energy. The user has the choice
   !! between an algebraic equation described in [[tkealgebraic]], and two
   !! versions of the dynamic transport equation of the TKE described
   !! in [[tkeeq]] and [[q2over2eq]]. The former uses
   !! \(k\)-\(\epsilon\) notation, the latter the notation of
   !! [Mellor and Yamada (1982)](../page/bibliography.html#MellorYamada82). Apart from this, both equations
   !! are identical and update the vectors `tke` and `tkeo`, which
   !! is the value of the tke at the old time step.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Hans Burchard, Manuel Ruiz Villarreal, Lars Umlauf

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: dt
      !! Time step (s)
   real(rk), intent(in) :: u_taus
      !! Surface friction velocity (m/s)
   real(rk), intent(in) :: u_taub
      !! Bottom friction velocity (m/s)
   real(rk), intent(in) :: z0s
      !! Surface roughness length (m)
   real(rk), intent(in) :: z0b
      !! Bottom roughness length (m)
   real(rk), intent(in) :: h(0:nlev)
      !! Layer thickness (m)
   real(rk), intent(in) :: NN(0:nlev)
      !! Buoyancy frequency squared (1/s^2)
   real(rk), intent(in) :: SS(0:nlev)
      !! Shear frequency squared (1/s^2)

   select case (tke_method)
      case(tke_local_eq)
         ! use algebraic length scale equation
          call tkealgebraic(nlev,u_taus,u_taub,NN,SS)
      case(tke_keps)
         ! use differential equation for tke (k-epsilon style)
         call tkeeq(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
      case(tke_MY)
         ! use differential equation for q^2/2 (Mellor-Yamada style)
         call q2over2eq(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
      case default
   end select

   return
 end subroutine do_tke

!-----------------------------------------------------------------------

   subroutine do_kb(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
   !! Update the buoyancy variance
   !!
   !! Based on the value of `kb_method`,
   !! this routine calls the appropriate routines for
   !! calculating (half) the buoyancy variance \(k_b\) defined as \(k_b = \langle b'^2 \rangle/2\).
   !! The user has the choice between a simple algebraic expression,
   !! described in [[kbalgebraic]], and
   !! a dynamic equation for \(k_b\), described in [[kbeq]].
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: dt
      !! Time step (s)
   real(rk), intent(in) :: u_taus
      !! Surface friction velocity (m/s)
   real(rk), intent(in) :: u_taub
      !! Bottom friction velocity (m/s)
   real(rk), intent(in) :: z0s
      !! Surface roughness length (m)
   real(rk), intent(in) :: z0b
      !! Bottom roughness length (m)
   real(rk), intent(in) :: h(0:nlev)
      !! Layer thickness (m)
   real(rk), intent(in) :: NN(0:nlev)
      !! Buoyancy frequency squared (1/s^2)
   real(rk), intent(in) :: SS(0:nlev)
      !! Shear frequency squared (1/s^2)

   select case (kb_method)
      case(kb_algebraic)
         call kbalgebraic(nlev)
      case(kb_dynamic)
         call kbeq(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
      case default

      STDERR '... not a valid method to compute kb'
      STDERR 'Choose  kb_method=1,2 in the turbulence configuration'
      STDERR 'Program execution stopped ...'
      error stop 'turbulence.F90'


   end select

   return
 end subroutine do_kb

!-----------------------------------------------------------------------

   subroutine do_lengthscale(nlev,dt,depth,u_taus,u_taub, z0s,z0b,h,NN,SS)
 !! Update the dissipation length-scale
 !!
 !! Based on the value of `len_scale_method`,
 !! this routine calls the appropriate routines for
 !! calculating the turbulent length-scale, \(l\), and the rate of
 !! dissipation, \(\epsilon\).  The user has the choice
 !! between several algebraic equations described in [[algebraiclength]],
 !! and several differential transport equations for a length-scale
 !! determining variable. At the moment, GOTM implements equations
 !! for the rate of dissipation, described in [[dissipationeq]],
 !! for the Mellor-Yamada model described in [[lengthscaleeq]], and
 !! for the generic scale formulated by [Umlauf and Burchard (2003)](../page/bibliography.html#UmlaufBurchard2003) and described
 !! in [[genericeq]]. This last transport equation generalises all of the
 !! previously mentioned models. For example, the \(k\)-\(\epsilon\) model
 !! and the \(k\)-\(\omega\) model  can be recovered as special cases of the
 !! generic equation, see [Umlauf and Burchard (2003)](../page/bibliography.html#UmlaufBurchard2003).
 !!
 !! ### Authors
 !! - Original author(s): Karsten Bolding, Hans Burchard, Manuel Ruiz Villarreal, Lars Umlauf

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: dt
      !! Time step (s)
   real(rk), intent(in) :: depth
      !! Water depth (m)
   real(rk), intent(in) :: u_taus
      !! Surface friction velocity (m/s)
   real(rk), intent(in) :: u_taub
      !! Bottom friction velocity (m/s)
   real(rk), intent(in) :: z0s
      !! Surface roughness length (m)
   real(rk), intent(in) :: z0b
      !! Bottom roughness length (m)
   real(rk), intent(in) :: h(0:nlev)
      !! Layer thickness (m)
   real(rk), intent(in) :: NN(0:nlev)
      !! Buoyancy frequency squared (1/s^2)
   real(rk), intent(in) :: SS(0:nlev)
      !! Shear frequency squared (1/s^2)

   select case(len_scale_method)
      case(diss_eq)
         call dissipationeq(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
      case(omega_eq)
         call omegaeq(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)         
      case(generic_eq)
         call genericeq(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
      case(length_eq)
         call lengthscaleeq(nlev,dt,depth,u_taus,u_taub,z0s,z0b,h,NN,SS)
      case(Bougeault_Andre)
         call potentialml(nlev,z0b,z0s,h,depth,NN)
      case default
         call algebraiclength(len_scale_method,nlev,z0b,z0s,depth,h,NN)
   end select

   return
   end subroutine do_lengthscale

!-----------------------------------------------------------------------

   subroutine do_epsb(nlev,dt,u_taus,u_taub,z0s,z0b,h,NN,SS)
   !! Update the destruction rate of buoyancy variance
   !!
   !! Based on the value of `epsb_method`,
   !! this routine calls the appropriate routines for
   !! calculating the molecular destruction rate of \(k_b\), \(\epsilon_b\), appearing in the \(k_b\)-equation (see [[kbeq]]).
   !! Presently, only a simple algebraic expression,
   !! described in [[epsbalgebraic]], is available in GOTM.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: dt
      !! Time step (s)
   real(rk), intent(in) :: u_taus
      !! Surface friction velocity (m/s)
   real(rk), intent(in) :: u_taub
      !! Bottom friction velocity (m/s)
   real(rk), intent(in) :: z0s
      !! Surface roughness length (m)
   real(rk), intent(in) :: z0b
      !! Bottom roughness length (m)
   real(rk), intent(in) :: h(0:nlev)
      !! Layer thickness (m)
   real(rk), intent(in) :: NN(0:nlev)
      !! Buoyancy frequency squared (1/s^2)
   real(rk), intent(in) :: SS(0:nlev)
      !! Shear frequency squared (1/s^2)

   select case (epsb_method)
      case(epsb_algebraic)

         call epsbalgebraic(nlev)

      case(epsb_dynamic)

         STDERR '... sorry, epsb_method = 2 not yet implemented.'
         STDERR 'Choose  epsb_method=1 in the turbulence configuration'
         STDERR 'Program execution stopped ...'
         error stop 'turbulence.F90'

      case default

         STDERR '... not a valid method to compute epsb'
         STDERR 'Choose  epsb_method=1,2 in the turbulence configuration'
         STDERR 'Program execution stopped ...'
         error stop 'turbulence.F90'

   end select

   return
 end subroutine do_epsb

!-----------------------------------------------------------------------

   subroutine kolpran(nlev)
   !! Update diffusivities (Kolmogorov-Prandtl relation)
   !!
   !! Eddy viscosity and diffusivity are calculated by means of the relation of
   !! Kolmogorov and Prandtl from the updated values of \(k\), \(l\) and the
   !! stability functions according to \(\nu_t = c_\mu k^{1/2} l\), \(\nu^B_t = c_\mu' k^{1/2} l\).
   !! In addition, the counter-gradient
   !! term \(\tilde{\Gamma}_B = \epsilon \Gamma\) is updated, see the turbulent diffusivities
   !! and the counter-gradient term of the explicit algebraic stress models, \(\eqref{nuke}\).
   !!
   !! Note, that this routine relies on the fact that the lowest and
   !! uppermost values of the stability functions and of \(k\), \(l\), and \(\Gamma\)
   !! have been computed using the correct boundary conditions. No
   !! special treatment of \(\nu_t\), \(\nu^B_t\), and \(\tilde{\Gamma}_B\)
   !! at the boundaries is processed.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding, Hans Burchard, Manuel Ruiz Villarreal, Lars Umlauf

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
!
   integer                   :: i
   real(rk)                  :: x

!  update the turbulent diffusivities

   do i=0,nlev
      x        =  sqrt(tke(i))*L(i)
!     momentum
      num(i)   =  cmue1(i)*x
!     heat
      nuh(i)   =  cmue2(i)*x
!     salinity
      nus(i)   =  cmue2(i)*x
!     momentum down Stokes gradient
      nucl(i)  =  cmue3(i)*x
   end do

   return
   end subroutine kolpran

!-----------------------------------------------------------------------

   subroutine stabilityfunctions(nlev)
   !! Update stability functions
   !!
   !! Based on the user's specifications in the configuration, this internal
   !! routine selects the desired stability functions \(c_\mu\) and \(c_\mu'\)
   !! appearing in \(\eqref{nu}\).
   !! These simple functions depend on the shear and buoyancy numbers
   !! \(\alpha_M = k^2 M^2/\epsilon^2\) and \(\alpha_N = k^2 N^2/\epsilon^2\),
   !! which are in most cases only used to compute the
   !! Richardson-number
   !! \begin{equation}
   !! \label{DefRi}
   !! Ri = \dfrac{\alpha_N}{\alpha_M}
   !! \point
   !! \end{equation}
   !! A description of individual stability functions starts from [[cmue_ma]].
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bollding, Lars Umlauf

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: nlev
      !! Number of vertical layers
!

   select case(stab_method)
      case(Constant)
         cmue1=cm0_fix
         cmue2=cm0_fix/Prandtl0_fix
      case(Munk_Anderson)
         call cmue_ma(nlev)
      case(Schumann_Gerz)
         call cmue_sg(nlev)
      case(ICON)
         call cmue_icon(nlev)
      case default

      STDERR '... not a valid stability function'
      STDERR 'Choose different value for stab_method'
      STDERR 'Program execution stopped ...'
      error stop 'turbulence.F90'

   end select

! formally set the values at the boundaries
   cmue1(0)      = cmue1(1)
   cmue1(nlev)   = cmue1(nlev-1)
   cmue2(0)      = cmue2(1)
   cmue2(nlev)   = cmue2(nlev-1)

   return
   end subroutine stabilityfunctions

!-----------------------------------------------------------------------

   subroutine stability_functions_level1()
   !! The stability functions at level 1 of a two-layer column, from `an(1)` and `as(1)`
   !! set by the caller: for the steady-state Richardson number and \(c_{\psi 3}\)
   !! ([[compute_rist]], [[compute_cpsi3]])

   IMPLICIT NONE

   if (turb_method.eq.2) then
      select case(stab_method)
         case(Constant)
            cmue1=cm0_fix
            cmue2=cm0_fix/Prandtl0_fix
         case(Munk_Anderson)
            call cmue_ma(2)
         case(Schumann_Gerz)
            call cmue_sg(2)
         case(ICON)
            call cmue_icon(2)
      end select
   else
      call cmue_d(2)
   end if
   end subroutine stability_functions_level1

!-----------------------------------------------------------------------

   subroutine compute_cm0(turb_method,stab_method,scnd_method)
   !! Compute special values of stability functions
   !!
   !! Computes the values of the stability function \(c_\mu\) defined in \(\eqref{nu}\)
   !! in the logarithmic boundary-layer, \(c_\mu^0\), and in
   !! shear-free, spatially decaying turbulence, \(c_\mu^\text{sf}\) (see
   !! [[analyse_model]]).
   !!
   !! \(c_\mu^0\) is the value of \(c_\mu\)  in unstratified
   !! equilibrium flows, i.e. in the logarithmic wall region. It can be obtained
   !! from the relation \(P=\epsilon\), according to \(\eqref{PeVertical}\) written in the production-to-dissipation
   !! ratio for vertical shear,
   !! \begin{equation}
   !! \label{PeEquilibrium}
   !! \dfrac{P}{\epsilon} = \hat{c}_\mu \alpha_M = 1
   !! \point
   !! \end{equation}
   !! In unstratified flows, \(\hat{c}_\mu\)
   !! only depends on \(\alpha_M\) (see [[cmue_a]], [[cmue_b]] and \(\eqref{PeEquilibrium}\) is a polynomial equation for the value of
   !! \(\alpha_M\) in equilibrium. Its solution is
   !! \begin{equation}
   !! \label{alphaEquilibrium}
   !! \alpha_M  = \dfrac{3 {\cal N}^2}{a_2^2 - 3 a_3^2 + 3 a_1 {\cal N}}
   !! \comma
   !! \end{equation}
   !! where, according to the definition of \({\cal N}\) in the algebraic stress
   !! model, in equilibrium \({\cal N} = (c_1 + c^*_1)/2\).
   !! The value of the stability function in equilibrium follows directly from
   !! the equation for \(P/\epsilon\) above,
   !! \begin{equation}
   !! \label{cmEquilibrium}
   !! \hat{c}_\mu^0  = \dfrac{a_2^2 - 3 a_3^2 + 3 a_1 {\cal N}}{3 {\cal N}^2}
   !! \point
   !! \end{equation}
   !! Note that \(\hat{c}_\mu^0 = (c_\mu^0)^4\) according to the conversion
   !! relation \(\hat{c}_\mu = (c^0_\mu)^3 c_\mu\).
   !!
   !! Algebraic Stress Models exhibit an interesting behaviour in unstratified,
   !! shear-free turbulence. Clearly, in the absence of shear, these models predict
   !! isotropic turbulence, \(b_{ij} = 0\), according to the algebraic equation for
   !! the anisotropy tensor \(b_{ij}\). This is a direct consequence of the
   !! weak-equilibrium assumption \(\eqref{Rodi}\),
   !! implying an infinitely small return-to-isotropy time scale.
   !! Formally, however, the limit of the stability function \(\hat{c}_\mu\) for
   !! \(\alpha_M  \rightarrow 0\) follows from \(\eqref{b13}\) and the definitions
   !! given in [[cmue_a]], [[cmue_b]] and [[cmue_c]]. The limiting value is
   !! \begin{equation}
   !! \label{cmShearfree}
   !! \lim_{\alpha_M \rightarrow 0} \hat{c}_\mu = \hat{c}_\mu^\text{sf}  = \dfrac{a_1}{{\cal N}}
   !! \comma
   !! \end{equation}
   !! where, according to the definition of \({\cal N}\), one has either \({\cal N} = c_1/2-1\) or
   !! \({\cal N} = (c_1 + c^*_1)/2\),
   !! see [[cmue_a]] and [[cmue_c]], respectively.
   !! The above limit corresponds to nearly isotropic turbulence supporting a very
   !! small momentum flux caused by a very small shear.
   !! Note that \(\hat{c}_\mu^\text{sf} = (c_\mu^0)^3 c_\mu^\text{sf}\) according to
   !! the conversion relation \(\hat{c}_\mu = (c^0_\mu)^3 c_\mu\).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: turb_method
      !! Type of turbulence closure (`turb_method`)
   integer, intent(in) :: stab_method
      !! Type of stability function (`stab_method`)
   integer, intent(in) :: scnd_method
      !! Type of second-order model (`scnd_method`)
!
     real(rk)                :: a1,a3,N

     if (turb_method.eq.first_order) then

        select case(stab_method)
        case(Constant)
           cm0  = cm0_fix
           cmsf = cm0_fix
        case(Munk_Anderson)
           cm0  = cm0_fix
           cmsf = cm0_fix
        case(Schumann_Gerz)
           cm0  = cm0_fix
           cmsf = cm0_fix
        case(ICON)
           cm0  = cm0_fix
           cmsf = cm0_fix           
        case default

           STDERR '... not a valid stability function to compute cm0'
             STDERR 'Choose different value for stab_method'
             STDERR 'Program execution stopped ...'
             error stop 'turbulence.F90'

          end select
       endif

       if (turb_method.eq.second_order) then

          a1    =  2._rk/3._rk - cc2/2._rk
          a3    =  1._rk    - cc4/2._rk

          N     =  cc1/2._rk

          cm0   =  ( (a2**2._rk - 3._rk*a3**2._rk + 3._rk*a1*N)/(3._rk* N**2._rk) )**0.25_rk
          cmsf  =   a1/N/cm0**3

       endif

       return
     end subroutine compute_cm0

!-----------------------------------------------------------------------

   subroutine surface_proximity_function(nlev,depth,h)
   !! Compute the surface proximity function
   !!
   !! Compute the surface proximity function (SPF) used the second moment
   !! closure model of Langmuir turbulence (Harcourt (2015)). SPF is defined
   !! as \(\mathrm{SPF} = 1-f_z^S\), where
   !! \begin{equation}
   !! f_z^S=1+\tanh\left(C_l^S z/l^S\right),
   !! \end{equation}
   !! with \(C_l^S=0.25\). The length scale \(l^S\) is an average of the dissipation
   !! length scale weighted by positive CL vortex production,
   !! \begin{equation}
   !! l^S=\langle l \rangle_{P^S>0}\equiv\frac{\int l P^S_+ dz}{\int P^S_+ dz}
   !! \end{equation}
   !! where \(P^S_+=\max(0,P^S)\).
   !!
   !! ### Authors
   !! - Original author(s): Qing Li

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: nlev
      !! Number of vertical layers
   real(rk), intent(in) :: depth
      !! Water depth (m)
   real(rk), intent(in) :: h(0:nlev)
      !! Layer thickness (m)
!
   integer                  :: i
   real(rk)                 :: lS, znrm, dz
   real(rk)                 :: zz(0:nlev)
   real(rk), parameter      :: ClS = 0.25_rk

   ! find the length scale

   lS = 0._rk
   znrm = 0._rk
   do i=1,nlev-1
      dz = 0.5_rk*(h(i)+h(i+1))
      znrm = znrm + max(0._rk,PSTK(i))*dz
      lS = lS + L(i)*max(0._rk,PSTK(i))*dz
   end do
   znrm = znrm + 0.5_rk*max(0._rk,PSTK(nlev))*h(nlev)
   lS = lS + 0.5_rk*L(nlev)*max(0._rk,PSTK(nlev))*h(nlev)

   ! no Stokes production: the limit lS -> 0 (1 below the surface, 0 at it)
   if (znrm .le. 0._rk) then
      SPF(0:nlev-1) = 1._rk
      SPF(nlev) = 0._rk
      return
   end if
   lS = lS/znrm

   ! get depth at cell interface
   zz(0) = -depth
   do i=1,nlev
      zz(i) = zz(i-1) + h(i)
   end do

   ! surface proximity function 1 - fzS with fzS = 1 + tanh(ClS z/lS)
   do i=0,nlev
      SPF(i) = 1._rk - (1._rk + tanh(ClS*zz(i)/lS))
   end do

   end subroutine surface_proximity_function

!-----------------------------------------------------------------------

   real(rk) function k_bc(bc,type,zi,z0,u_tau)
 !! Boundary conditions for the k-equation (k-epsilon style)
 !!
 !! Computes prescribed and flux boundary conditions for  the transport
 !! equation \(\eqref{tkeA}\). The formal parameter `bc` determines
 !! whether `Dirichlet` or `Neumann`-type boundary conditions
 !! are computed. Depending on the physical properties of the
 !! boundary-layer, the parameter `type` relates either to a `visous`,
 !! a `logarithmic`, or an `injection`-type boundary-layer.
 !! In the latter case, the flux of TKE caused by breaking surface waves
 !! has to be specified. Presently, there is only one possibility
 !! to do so implemented in GOTM. It is described in [[fk_craig]].
 !! All parameters that determine the boundary layer have to be
 !! set in the configuration.
 !!
 !! Note that  in this section, for brevity, \(z\) denotes the distance
 !! from the wall (or the surface), and *not* the standard
 !! coordinate of the same name used in GOTM.
 !!
 !!
 !! #### Viscous boundary-layers
 !!
 !!
 !! This type is not implemented yet in GOTM.
 !!
 !!
 !! #### Logarithmic boundary-layers
 !!
 !!
 !! The Dirichlet (prescribed) boundary condition follows from the log-layer
 !! solution for \(k\) (see [[generate_model]]) as
 !! \begin{equation}
 !! \label{KE_k_Dirichlet}
 !! k= \dfrac{u_*^2}{(c_\mu^0)^2}
 !! \point
 !! \end{equation}
 !!
 !! The Neumann (flux) boundary condition can be derived from
 !! the constancy of  \(k\) in the logarithmic region. This fact
 !! can be written as
 !! \begin{equation}
 !! \label{KE_k_Neumann}
 !! F_k = - \dfrac{\nu_t}{\sigma_k} \partder{k}{z} = 0
 !! \point
 !! \end{equation}
 !!
 !!
 !! #### Shear-free boundary-layers with injection of TKE
 !!
 !!
 !! The Dirichlet (prescribed) boundary condition follows simply
 !! from the power-law in \(\eqref{power_law}\),
 !! \begin{equation}
 !! \label{KE_k_wave_Dirichlet}
 !! k= K (z+z_0)^\alpha
 !! \point
 !! \end{equation}
 !!
 !! The Neumann (flux) boundary condition can be written as
 !! \begin{equation}
 !! \label{KE_k_wave_Neumann}
 !! F_k = - \dfrac{\nu_t}{\sigma_k} \partder{k}{z} =
 !! - \dfrac{c_\mu}{\sigma_k} K^\frac{3}{2} L \alpha (z+z_0)^{\frac{3}{2} \alpha}
 !! \comma
 !! \end{equation}
 !! which follows immediately from \(\eqref{power_law}\) and the expression for
 !! the turbulent diffusivity \(\eqref{nu}\). The parameter \(K\) can be determined
 !! from an evaluation of \(\eqref{KE_k_wave_Neumann}\) at \(z=0\). The result is
 !! \begin{equation}
 !! \label{K}
 !! K = \left( -\dfrac{\sigma_k}{c_\mu \alpha L} F_k \right)^\frac{2}{3} \dfrac{1}{z_0^\alpha}
 !! \comma
 !! \end{equation}
 !! where the specification of the flux \(F_k\) and the value of \(z_0\) have to be
 !! determined from a suitable model of the wave breaking process.
 !!
 !! ### Authors
 !! - Original author(s): Lars Umlauf

     IMPLICIT NONE

   integer, intent(in) :: bc
      !! Boundary condition type
   integer, intent(in) :: type
      !! Type selector
   real(rk), intent(in) :: zi
      !! Distance from the boundary (m)
   real(rk), intent(in) :: z0
      !! Roughness length of the boundary (m)
   real(rk), intent(in) :: u_tau
      !! Friction velocity at the boundary (m/s)
!
   real(rk)                  :: K
   real(rk)                  :: f_k
   real(rk), external        :: fk_craig
! check for correct function call

   select case(type)

      case(viscous)
         STDERR 'Sorry, viscous boundary layers not yet implemented.'
         STDERR 'Please change the turbulence configuration accordingly'
         STDERR 'Program aborts now in turbulence.F90'
         error stop

      case(logarithmic)
         if (bc.eq.Dirichlet) then
            k_bc = u_tau**2._rk/cm0**2._rk
         else
            k_bc = 0._rk
         endif

      case(injection)
         ! compute the capital K from the analytical solution
         ! for shear-free flows

         ! compute the flux of k from the wave-breaking model
         f_k  = fk_craig(u_tau,cw)

         K    = (-sig_k*f_k/(cmsf*gen_alpha*gen_l) )**(2._rk/3._rk) / z0**gen_alpha

         if (bc.eq.Dirichlet) then
            k_bc = K*(zi+z0)**gen_alpha
         else
            k_bc = -cmsf/sig_k*K**1.5_rk*gen_alpha*gen_l*(zi+z0)**(1.5_rk*gen_alpha)
         endif

      case default
   end select

   return
   end function k_bc

!-----------------------------------------------------------------------

   real(rk) function  q2over2_bc(bc,type,zi,z0,u_tau)
   !! Boundary conditions for the k-equation (Mellor-Yamada style)
   !!
   !! Computes prescribed and flux boundary conditions for  the transport
   !! equation for \(q^2/2\) (see [[q2over2eq]]). The formal parameter `bc` determines
   !! whether `Dirichlet` or `Neumann`-type boundary conditions
   !! are computed. Depending on the physical properties of the
   !! boundary-layer, the parameter `type` relates either to a `visous`,
   !! a `logarithmic`, or an `injection`-type boundary-layer.
   !! In the latter case, the flux of TKE caused by breaking surface waves
   !! has to be specified. Presently, there is only one possibility
   !! to do so implemented in GOTM. It is described in [[fk_craig]].
   !! All parameters that determine the boundary layer have to be
   !! set in the configuration.
   !!
   !! Note that  in this section, for brevity, \(z\) denotes the distance
   !! from the wall (or the surface), and *not* the standard
   !! coordinate of the same name used in GOTM.
   !!
   !!
   !! #### Viscous boundary-layers
   !!
   !!
   !! This type is not implemented yet in GOTM.
   !!
   !!
   !! #### Logarithmic boundary-layers
   !!
   !!
   !! The Dirichlet (prescribed) boundary condition follows from the log-layer
   !! solution for \(k\) (see [[generate_model]])
   !! and the definition of \(B_1\) (see [[q2over2eq]]) as
   !! \begin{equation}
   !! \label{MY_k_Dirichlet}
   !! q^2/2= \dfrac{u_*^2 B_1^\frac{2}{3}}{2}
   !! \point
   !! \end{equation}
   !!
   !! The Neumann (flux) boundary condition can be derived from
   !! the constancy of  \(q^2/2\) in the logarithmic region. This fact
   !! can be written as
   !! \begin{equation}
   !! \label{MY_k_Neumann}
   !! F_q = - S_q q l \partder{k}{z} = 0
   !! \point
   !! \end{equation}
   !!
   !!
   !! #### Shear-free boundary-layers with injection of TKE
   !!
   !!
   !! The Dirichlet (prescribed) boundary condition follows simply
   !! from the power-law in \(\eqref{power_law}\),
   !! \begin{equation}
   !! \label{MY_k_wave_Dirichlet}
   !! \frac{q^2}{2} = k = K (z+z_0)^\alpha
   !! \point
   !! \end{equation}
   !!
   !! The Neumann (flux) boundary condition can be written as
   !! \begin{equation}
   !! \label{MY_k_wave_Neumann}
   !! F_q = - S_q q l \partder{k}{z} =
   !! - \sqrt{2} S_q  K^\frac{3}{2} \alpha L (z+ z_0)^{\frac{3}{2} \alpha}
   !! \comma
   !! \end{equation}
   !! which follows immediately from \(\eqref{power_law}\).
   !! The parameter \(K\) can be determined
   !! from an evaluation of \(\eqref{MY_k_wave_Neumann}\) at \(z=0\). The result is
   !! \begin{equation}
   !! \label{MY_K}
   !! K = \left( - \dfrac{F_q}{\sqrt{2} S_q \alpha L} \right)^\frac{2}{3}
   !! \dfrac{1}{z_0^\alpha}
   !! \comma
   !! \end{equation}
   !! where the specification of the flux \(F_q\) and the value of \(z_0\) have to be
   !! determined from a suitable model of the wave breaking process.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

     IMPLICIT NONE

  integer, intent(in) :: bc
     !! Boundary condition type
  integer, intent(in) :: type
     !! Type selector
  real(rk), intent(in) :: zi
     !! Distance from the boundary (m)
  real(rk), intent(in) :: z0
     !! Roughness length of the boundary (m)
  real(rk), intent(in) :: u_tau
     !! Friction velocity at the boundary (m/s)
!
      real(rk)               :: K
      real(rk)               :: f_k
      real(rk), external     :: fk_craig
! Compute the boundary conditions
   select case(type)

      case(viscous)
         STDERR 'Sorry, viscous boundary layers not yet implemented.'
         STDERR 'Please change the turbulence configuration accordingly'
         STDERR 'Program aborts now in turbulence.F90'
         error stop

      case(logarithmic)
         if (bc.eq.Dirichlet) then
            q2over2_bc = u_tau**2._rk*b1**(2._rk/3._rk)/2._rk
         else
            q2over2_bc = 0._rk
         endif

      case(injection)
         ! compute the capital K from the analytical solution
         ! of shear-free flows and from f_k given by the wave-breaking model

         ! compute the flux of k from the wave-breaking model
         f_k  = fk_craig(u_tau,cw)

         K = ( -f_k/(sqrt(2._rk)*sq*gen_alpha*gen_l) )**(2._rk/3._rk) / z0**gen_alpha

         if (bc.eq.Dirichlet) then
            q2over2_bc = K*(zi+z0)**gen_alpha
         else
            q2over2_bc = -sqrt(2._rk)*sq*K**1.5_rk*gen_alpha*gen_l* &
                         (zi+z0)**(1.5_rk*gen_alpha)
         endif

      case default
   end select
   end function q2over2_bc

!-----------------------------------------------------------------------

   real(rk) function  epsilon_bc(bc,type,zi,ki,z0,u_tau)
   !! Boundary conditions for the epsilon-equation
   !!
   !! Computes prescribed and flux boundary conditions for  the transport
   !! equation \(\eqref{dissipation}\). The formal parameter `bc` determines
   !! whether `Dirichlet` or `Neumann`-type boundary conditions
   !! are computed. Depending on the physical properties of the
   !! boundary-layer, the parameter `type` relates either to a `visous`,
   !! a `logarithmic`, or an `injection`-type boundary-layer.
   !! In the latter case, the flux of TKE caused by breaking surface waves
   !! has to be specified. Presently, there is only one possibility
   !! to do so implemented in GOTM. It is described in [[fk_craig]].
   !! All parameters that determine the boundary layer have to be
   !! set in the configuration.
   !!
   !! Note that  in this section, for brevity, \(z\) denotes the distance
   !! from the wall (or the surface), and *not* the standard
   !! coordinate of the same name used in GOTM.
   !! #### Viscous boundary-layers
   !! This type is not implemented yet in GOTM.
   !! #### Logarithmic boundary-layers
   !! The Dirichlet (prescribed) boundary condition follows from \(\eqref{epsilon}\) as
   !! \begin{equation}
   !! \label{KE_e_Dirichlet}
   !! \epsilon= \dfrac{(c_\mu^0)^3 k^\frac{3}{2}}{\kappa (z+z_0)}
   !! \comma
   !! \end{equation}
   !! where we used the law-of-the-wall relation \(l=\kappa(z+z_0)\).
   !!
   !! The Neumann (flux) boundary condition can be expressed as
   !! \begin{equation}
   !! \label{KE_e_Neumann}
   !! F_\epsilon = - \dfrac{\nu_t}{\sigma_\epsilon} \partder{\epsilon}{z}
   !! = \dfrac{(c_\mu^0)^4}{\sigma_\epsilon}  \dfrac{k^2}{z+z_0}
   !! \comma
   !! \end{equation}
   !! by inserting \(l=\kappa(z+z_0)\) into the expression for the
   !! diffusivity in \(\eqref{nu}\). Note, that in \(\eqref{KE_e_Dirichlet}\) and
   !! \(\eqref{KE_e_Neumann}\), we use `ki`, the value of \(k\) at the current time
   !! step, to compute the boundary conditions. By means of
   !! \(\eqref{kLog}\), it would have been also possible to express the boundary
   !! conditions in terms of the friction velocity, \(u_*\). This, however,
   !! causes numerical difficulties in case of a stress-free surface
   !! boundary-layer as for example in the pressure-driven open channel
   !! flow.
   !! #### Shear-free boundary-layers with injection of TKE
   !! The Dirichlet (prescribed) boundary condition follows simply
   !! from the power-law \(\eqref{power_law}\) inserted in \(\eqref{epsilon}\). This
   !! yields
   !! \begin{equation}
   !! \label{KE_e_wave_Dirichlet}
   !! \epsilon= (c_\mu^0)^3 K^\frac{3}{2} L^{-1} (z+z_0)^{\frac{3}{2}\alpha - 1}
   !! \point
   !! \end{equation}
   !!
   !! The Neumann (flux) boundary condition is
   !! \begin{equation}
   !! \label{KE_e_wave_Neumann}
   !! F_\epsilon = - \dfrac{\nu_t}{\sigma_\epsilon} \partder{\epsilon}{z} =
   !! - \dfrac{c_\mu (c_\mu^0)^3}{\sigma_\epsilon} K^2 \left( \dfrac{3}{2}
   !! \alpha -1  \right) (z+z_0)^{2\alpha-1}
   !! \comma
   !! \end{equation}
   !! which follows from \(\eqref{power_law}\) and \(\eqref{nu}\). The parameter \(K\) is
   !! computed as described in the context of \(\eqref{K}\).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   integer, intent(in) :: bc
      !! Boundary condition type
   integer, intent(in) :: type
      !! Type selector
   real(rk), intent(in) :: zi
      !! Distance from the boundary (m)
   real(rk), intent(in) :: ki
      !! TKE at the distance `zi` from the boundary (m^2/s^2)
   real(rk), intent(in) :: z0
      !! Roughness length of the boundary (m)
   real(rk), intent(in) :: u_tau
      !! Friction velocity at the boundary (m/s)
!
     real(rk)                :: K
     real(rk)                :: f_k
     real(rk), external      :: fk_craig
! Compute the boundary conditions
   select case(type)
      case(viscous)
         STDERR 'Sorry, viscous boundary layers not yet implemented.'
         STDERR 'Please change the turbulence configuration accordingly'
         STDERR 'Program aborts now in turbulence.F90'
         error stop
      case(logarithmic)
         if (bc.eq.Dirichlet) then
            epsilon_bc = cde*ki**1.5_rk/(kappa*(zi+z0))
         else
            epsilon_bc = cm0**4._rk*ki**2._rk/(sig_e*(zi+z0))
         endif
      case(injection)
         ! compute the capital K from the analytical solution
         ! for shear-free flows
         ! compute the flux of k from the wave-breaking model
         f_k  = fk_craig(u_tau,cw)

         K    = (-sig_k*f_k/(cmsf*gen_alpha*gen_l) )**(2._rk/3._rk) / z0**gen_alpha

         if (bc.eq.Dirichlet) then
            epsilon_bc = cde*K**1.5_rk/gen_l*(zi+z0)**(1.5_rk*gen_alpha-1._rk)
         else
            epsilon_bc = -cmsf*cde/sig_e0*K**2._rk &
                         *(1.5_rk*gen_alpha-1._rk)*(zi+z0)**(2._rk*gen_alpha-1._rk)
         endif
      case default
   end select
    end function epsilon_bc

!-----------------------------------------------------------------------

   real(rk) function  omega_bc(bc,type,zi,ki,z0,u_tau)
   !! Boundary conditions for the omega-equation
   !!
   !! Under construction. Please refer to [Umlauf et al. (2003)](../page/bibliography.html#Umlaufetal2003) and [Umlauf and Burchard (2003)](../page/bibliography.html#UmlaufBurchard2003)
   !! for the basic documentation of the \(k\)-\(\omega\) model and its boundary conditions.
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   integer, intent(in) :: bc
      !! Boundary condition type
   integer, intent(in) :: type
      !! Type selector
   real(rk), intent(in) :: zi
      !! Distance from the boundary (m)
   real(rk), intent(in) :: ki
      !! TKE at the distance `zi` from the boundary (m^2/s^2)
   real(rk), intent(in) :: z0
      !! Roughness length of the boundary (m)
   real(rk), intent(in) :: u_tau
      !! Friction velocity at the boundary (m/s)
!
     real(rk)                :: K
     real(rk)                :: f_k
     real(rk), external      :: fk_craig
! Compute the boundary conditions
   select case(type)
      case(viscous)
         STDERR 'Sorry, viscous boundary layers not yet implemented.'
         STDERR 'Please change the turbulence configuration accordingly'
         STDERR 'Program aborts now in turbulence.F90'
         error stop
      case(logarithmic)
         if (bc.eq.Dirichlet) then
            omega_bc = ki**0.5_rk/(cm0*kappa*(zi+z0))
         else
            omega_bc = ki/(sig_w*(zi+z0))
         endif
      case(injection)
         ! compute the capital K from the analytical solution
         ! for shear-free flows
         ! compute the flux of k from the wave-breaking model
         f_k  = fk_craig(u_tau,cw)

         K    = (-sig_k*f_k/(cmsf*gen_alpha*gen_l) )**(2._rk/3._rk) / z0**gen_alpha

         if (bc.eq.Dirichlet) then
            omega_bc = K**0.5_rk/(cm0*gen_l)*(zi+z0)**(0.5_rk*gen_alpha-1._rk)
         else
            omega_bc = -cmsf*K*(0.5_rk*gen_alpha-1._rk)/(sig_w*cm0) &
                         *(zi+z0)**(gen_alpha-1._rk)
         endif
      case default
   end select
    end function omega_bc

!-----------------------------------------------------------------------

   real(rk) function  psi_bc(bc,type,zi,ki,z0,u_tau)
   !! Boundary conditions for the psi-equation
   !!
   !! Computes prescribed and flux boundary conditions for  the transport
   !! equation \(\eqref{generic}\). The formal parameter `bc` determines
   !! whether `Dirichlet` or `Neumann`-type boundary conditions
   !! are computed. Depending on the physical properties of the
   !! boundary-layer, the parameter `type` relates either to a `visous`,
   !! a `logarithmic`, or an `injection`-type boundary-layer.
   !! In the latter case, the flux of TKE caused by breaking surface waves
   !! has to be specified. Presently, there is only one possibility
   !! to do so implemented in GOTM. It is described in [[fk_craig]].
   !! All parameters that determine the boundary layer have to be
   !! set in the configuration.
   !!
   !! Note that  in this section, for brevity, \(z\) denotes the distance
   !! from the wall (or the surface), and *not* the standard
   !! coordinate of the same name used in GOTM.
   !! #### Viscous boundary-layers
   !! This type is not implemented yet in GOTM.
   !! #### Logarithmic boundary-layers
   !! The Dirichlet (prescribed) boundary condition follows from \(\eqref{psi_l}\) as
   !! \begin{equation}
   !! \label{GE_psi_Dirichlet}
   !! \psi = (c_\mu^0)^p \kappa^n k^m \left( z+z_0 \right)^n
   !! \comma
   !! \end{equation}
   !! where we used the law-of-the-wall relation \(l=\kappa(z+z_0)\).
   !!
   !! Neumann (flux) boundary condition can be written as
   !! \begin{equation}
   !! \label{GE_psi_Neumann}
   !! F_\psi = - \dfrac{\nu_t}{\sigma_\psi} \partder{\psi}{z} =
   !! - \dfrac{ n (c_\mu^0)^{p+1} \kappa^{n+1}}{\sigma_\psi} k^{m+\frac{1}{2}} (z+z_0)^n
   !! \end{equation}
   !! by inserting \(l=\kappa(z+z_0)\) into the expression for the
   !! diffusivity in \(\eqref{nu}\). Note, that in \(\eqref{GE_psi_Dirichlet}\) and
   !! \(\eqref{GE_psi_Neumann}\), we use `ki`, the value of \(k\) at the current time
   !! step, to compute the boundary conditions. By means of
   !! \(\eqref{kLog}\), it would have been also possible to express the boundary
   !! conditions in terms of the friction velocity, \(u_*\). This, however,
   !! causes numerical difficulties in case of a stress-free surface
   !! boundary-layer as for example in the pressure-driven open channel
   !! flow.
   !! #### Shear-free boundary-layers with injection of TKE
   !! The Dirichlet (prescribed) boundary condition follows simply
   !! from the power-law \(\eqref{power_law}\) inserted in \(\eqref{psi_l}\). This
   !! yields
   !! \begin{equation}
   !! \label{GE_psi_wave_Dirichlet}
   !! \psi= (c_\mu^0)^p K^m  L^n (z+z_0)^{m \alpha + n}
   !! \point
   !! \end{equation}
   !!
   !! The Neumann (flux) boundary condition is
   !! \begin{equation}
   !! \label{GE_psi_wave_Neumann}
   !! F_\psi = - \dfrac{\nu_t}{\sigma_\psi} \partder{\psi}{z} =
   !! - \dfrac{c_\mu (c_\mu^0)^p}{\sigma_\psi} \left(m\alpha + n  \right)
   !! K^{m+\frac{1}{2}} L^{n+1}
   !! (z+z_0)^{(m+\frac{1}{2})\alpha+n}
   !! \comma
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   integer, intent(in) :: bc
      !! Boundary condition type
   integer, intent(in) :: type
      !! Type selector
   real(rk), intent(in) :: zi
      !! Distance from the boundary (m)
   real(rk), intent(in) :: ki
      !! TKE at the distance `zi` from the boundary (m^2/s^2)
   real(rk), intent(in) :: z0
      !! Roughness length of the boundary (m)
   real(rk), intent(in) :: u_tau
      !! Friction velocity at the boundary (m/s)
!
     real(rk)                            :: K
     real(rk)                            :: f_k
     real(rk), EXTERNAL                  :: fk_craig
! Compute the boundary conditions
   select case(type)
      case(viscous)
         STDERR 'Sorry, viscous boundary layers not yet implemented.'
         STDERR 'Please change the turbulence configuration accordingly'
         STDERR 'Program aborts now in turbulence.F90'
         error stop
      case(logarithmic)
         if (bc.eq.Dirichlet) then
            psi_bc = cm0**gen_p*kappa**gen_n*ki**gen_m*(zi+z0)**gen_n
         else
            psi_bc = - gen_n*cm0**(gen_p+1._rk)*kappa**(gen_n+1._rk)/sig_psi      &
                       *ki**(gen_m+0.5_rk)*(zi+z0)**gen_n
         endif
      case(injection)
         ! compute the capital K from the analytical solution
         ! of shear-free flows and from f_k given by the wave-breaking model

         ! compute the flux of k from the wave-breaking model
         f_k  = fk_craig(u_tau,cw)

         K    = (-sig_k*f_k/(cmsf*gen_alpha*gen_l) )**(2._rk/3._rk) / z0**gen_alpha

         if (bc.eq.Dirichlet) then
            psi_bc = cm0**gen_p*K**gen_m*gen_l**gen_n &
                     *(zi+z0)**(gen_m*gen_alpha+gen_n)
         else
            psi_bc = - (gen_m*gen_alpha+gen_n)*cmsf*cm0**gen_p/sig_psi &
                         *K**(gen_m+0.5_rk)*gen_l**(gen_n+1._rk) &
                         *(zi+z0)**((gen_m+0.5_rk)*gen_alpha+gen_n)
         endif
      case default
   end select
   end function psi_bc

!-----------------------------------------------------------------------

   real(rk) function  q2l_bc(bc,type,zi,ki,z0,u_tau)
   !! Boundary conditions for the q2l-equation
   !!
   !! Computes prescribed and flux boundary conditions for  the transport
   !! equation for \(q^2 l\) (see [[lengthscaleeq]]). The formal parameter `bc` determines
   !! whether `Dirichlet` or `Neumann`-type boundary conditions
   !! are computed. Depending on the physical properties of the
   !! boundary-layer, the parameter `type` relates either to a `visous`,
   !! a `logarithmic`, or an `injection`-type boundary-layer.
   !! In the latter case, the flux of TKE caused by breaking surface waves
   !! has to be specified. Presently, there is only one possibility
   !! to do so implemented in GOTM. It is described in [[fk_craig]].
   !! All parameters that determine the boundary layer have to be
   !! set in the configuration.
   !!
   !! Note that  in this section, for brevity, \(z\) denotes the distance
   !! from the wall (or the surface), and *not* the standard
   !! coordinate of the same name used in GOTM.
   !!
   !!
   !! #### Viscous boundary-layers
   !!
   !!
   !! This type is not implemented yet in GOTM.
   !!
   !!
   !! #### Logarithmic boundary-layers
   !!
   !!
   !! The Dirichlet (prescribed) boundary conditions can be written as
   !! \begin{equation}
   !! \label{MY_q2l_Dirichlet}
   !! q^2 l = 2 \kappa k (z+z_0)
   !! \comma
   !! \end{equation}
   !! where we used the law-of-the-wall relation \(l=\kappa(z+z_0)\).
   !!
   !! Neumann (flux) boundary condition can be written as
   !! \begin{equation}
   !! \label{MY_q2l_Neumann}
   !! F_l = - S_l q l \partder{q^2 l}{z}
   !! = - 2 \sqrt{2} S_l \kappa^2 k^\frac{3}{2} (z+z_0)
   !! \end{equation}
   !! by inserting \(l=\kappa(z+z_0)\) (\(q\) is constant in the log-layer).
   !! Note, that in \(\eqref{MY_q2l_Dirichlet}\) and \(\eqref{MY_q2l_Neumann}\),
   !! we use `ki`, the value of \(k\) at the current time
   !! step, to compute the boundary conditions. By means of
   !! the log-layer solution for \(k\) (see [[generate_model]]), it would have been also possible to express the boundary
   !! conditions in terms of the friction velocity, \(u_*\). This, however,
   !! causes numerical difficulties in case of a stress-free surface
   !! boundary-layer as for example in the pressure-driven open channel
   !! flow.
   !!
   !!
   !! #### Shear-free boundary-layers with injection of TKE
   !!
   !!
   !! The Dirichlet (prescribed) boundary condition follows simply
   !! from the power-law \(\eqref{power_law}\), yielding
   !! \begin{equation}
   !! \label{MY_q2l_wave_Dirichlet}
   !! q^2 l = 2 K  L (z+z_0)^{\alpha + 1}
   !! \point
   !! \end{equation}
   !!
   !! Neumann (flux) boundary condition is
   !! \begin{equation}
   !! \label{MY_q2l_wave_Neumann}
   !! F_l = - S_l q l \partder{q^2 l}{z} =
   !! - 2 \sqrt{2} S_l  (\alpha+1) K^\frac{3}{2}  L^2 (z+ z_0)^{\frac{3}{2} \alpha + 1}
   !! \comma
   !! \end{equation}
   !! which follows from \(\eqref{power_law}\). The parameter \(K\) is
   !! computed as described in the context of \(\eqref{MY_K}\).
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   integer, intent(in) :: bc
      !! Boundary condition type
   integer, intent(in) :: type
      !! Type selector
   real(rk), intent(in) :: zi
      !! Distance from the boundary (m)
   real(rk), intent(in) :: ki
      !! TKE at the distance `zi` from the boundary (m^2/s^2)
   real(rk), intent(in) :: z0
      !! Roughness length of the boundary (m)
   real(rk), intent(in) :: u_tau
      !! Friction velocity at the boundary (m/s)
!
     real(rk)                            :: K
     real(rk)                            :: f_k
     real(rk), EXTERNAL                  :: fk_craig
! Compute the boundary conditions
   select case(type)
      case(viscous)
         STDERR 'Sorry, viscous boundary layers not yet implemented.'
         STDERR 'Please change the turbulence configuration accordingly'
         STDERR 'Program aborts now in turbulence.F90'
         error stop
      case(logarithmic)
         if (bc.eq.Dirichlet) then
            q2l_bc = 2._rk*kappa*ki*(zi+z0)
         else
            q2l_bc = -2._rk*sqrt(2._rk)*sl*kappa**2._rk*ki**1.5_rk*(zi+z0)
         endif
      case(injection)
         ! compute the capital K from the analytical solution
         ! of shear-free flows and from f_k given by the wave-breaking model

         ! compute the flux of k from the wave-breaking model
         f_k  = fk_craig(u_tau,cw)

         K = ( -f_k/(sqrt(2._rk)*sq*gen_alpha*gen_l) )**(2._rk/3._rk) / z0**gen_alpha

         if (bc.eq.Dirichlet) then
            q2l_bc = 2._rk*K*gen_l*(zi+z0)**(gen_alpha+1._rk)
         else
            q2l_bc = -2._rk*sqrt(2._rk)*sl*(gen_alpha+1._rk)*K**1.5_rk &
                        *gen_l**2._rk*(zi+z0)**(1.5_rk*gen_alpha+1._rk)
         endif
      case default
   end select
   end function q2l_bc

!-----------------------------------------------------------------------

   subroutine clean_turbulence()
   !! Clean up the turbulence module
   !!
   !! De-allocate all memory allocated in init_turbulence().
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   IMPLICIT NONE

   LEVEL1 'clean_turbulence'

   LEVEL2 'de-allocating turbulence memory ...'

   if (associated(tke)) deallocate(tke)
   if (associated(tkeo)) deallocate(tkeo)
   if (associated(eps)) deallocate(eps)
   if (associated(L)) deallocate(L)
   if (associated(kb)) deallocate(kb)
   if (associated(epsb)) deallocate(epsb)
   if (associated(P)) deallocate(P)
   if (associated(B)) deallocate(B)
   if (associated(Pb)) deallocate(Pb)
   if (associated(Px)) deallocate(Px)
   if (associated(PSTK)) deallocate(PSTK)
   if (associated(num)) deallocate(num)
   if (associated(nuh)) deallocate(nuh)
   if (associated(nus)) deallocate(nus)
   if (associated(nucl)) deallocate(nucl)
   if (associated(gamu)) deallocate(gamu)
   if (associated(gamv)) deallocate(gamv)
   if (associated(gamb)) deallocate(gamb)
   if (associated(gamh)) deallocate(gamh)
   if (associated(gams)) deallocate(gams)
   if (associated(cmue1)) deallocate(cmue1)
   if (associated(cmue2)) deallocate(cmue2)
   if (associated(cmue3)) deallocate(cmue3)
   if (associated(sq_var)) deallocate(sq_var)
   if (associated(sl_var)) deallocate(sl_var)
   if (associated(gam)) deallocate(gam)
   if (associated(an)) deallocate(an)
   if (associated(as)) deallocate(as)
   if (associated(at)) deallocate(at)
   if (associated(av)) deallocate(av)
   if (associated(aw)) deallocate(aw)
   if (associated(SPF)) deallocate(SPF)
   if (associated(r)) deallocate(r)
   if (associated(Rig)) deallocate(Rig)
   if (associated(uu)) deallocate(uu)
   if (associated(vv)) deallocate(vv)
   if (associated(ww)) deallocate(ww)
   LEVEL2 'done.'

   return
   end subroutine clean_turbulence

!-----------------------------------------------------------------------

#ifdef _PRINTSTATE_
   subroutine print_state_turbulence()
   !! Print the current state of the turbulence module.
   !!
   !! This routine writes the value of all module-level variables to screen.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   IMPLICIT NONE

   if (turb_method.eq.100) return

   LEVEL1 'State of turbulence module:'
   LEVEL2 'tke,eps,L',tke,eps,L
   LEVEL2 'tkeo',tkeo
   LEVEL2 'kb,epsb',kb,epsb
   LEVEL2 'P,B,Pb,Px,PSTK',P,B,Pb,Px, PSTK
   LEVEL2 'num,nuh,nus,nucl',num,nuh,nus, nucl
   LEVEL2 'gamu,gamv',gamu,gamv
   LEVEL2 'gamb,gamh,gams',gamb,gamh,gams
   LEVEL2 'cmue1,cmue2,cmue3',cmue1,cmue2, cmue3
   LEVEL2 'gam',gam
   LEVEL2 'as,an,at',as,an,at
   LEVEL2 'av aw', av, aw
   LEVEL2 'SPF', SPF
   LEVEL2 'r',r
   LEVEL2 'Rig',Rig
   LEVEL2 'uu,vv,ww',uu,vv,ww
   LEVEL2 'cm0,cmsf,cde,rcm, b1',cm0,cmsf,cde,rcm, b1
   LEVEL2 'Prandtl0',Prandtl0
   LEVEL2 'craig_m,sig_e0',craig_m,sig_e0

   LEVEL2 'turbulence', turb_method,tke_method,       &
                            len_scale_method,stab_method

   LEVEL2 'bc',    k_ubc,k_lbc,kb_ubc,kb_lbc,         &
                            psi_ubc,psi_lbc,                   &
                            ubc_type,lbc_type

   LEVEL2 'turb_param', cm0_fix,Prandtl0_fix,cw,      &
                            compute_kappa,kappa,               &
                            compute_c3,ri_st,length_lim,galp,  &
                            const_num,const_nuh,k_min,eps_min, &
                            kb_min,epsb_min

   LEVEL2 'generic', compute_param,gen_m,gen_n,gen_p, &
                            cpsi1,cpsi2,cpsi3minus,cpsi3plus,  &
                            cpsix,cpsi4,sig_kpsi,sig_psi,      &
                            gen_d,gen_alpha,gen_l

   LEVEL2 'keps',  ce1,ce2,ce3minus,ce3plus,cex,ce4,  &
                            sig_k,sig_e,sig_peps

   LEVEL2 'kw',    cw1,cw2,cw3minus,cw3plus,cwx,cw4,  &
                            sig_kw,sig_w

   LEVEL2 'my',    e1,e2,e3,ex,e6,sq,sl,my_length,new_constr

   LEVEL2 'scnd',  scnd_method,kb_method,epsb_method, &
                            scnd_coeff,                        &
                            cc1,cc2,cc3,cc4,cc5,cc6,           &
                            ct1,ct2,ct3,ct4,ct5,ctt

   LEVEL2 'a1,a2,a3,a4,a5',a1,a2,a3,a4,a5
   LEVEL2 'at1,at2,at3,at4,at5',at1,at2,at3,at4,at5

   LEVEL2 'iw',    iw_model,alpha,klimiw,rich_cr,     &
                            numiw,nuhiw,numshear

   end subroutine print_state_turbulence
#endif

!-----------------------------------------------------------------------

   subroutine get_turbulence_state(state)
   !! Store the current state (the arrays the module-level names point to) in `state`

   IMPLICIT NONE

   type (type_turbulence_state), intent(inout) :: state
      !! Receives pointers to the current arrays
   state%tke => tke
   state%eps => eps
   state%L => L
   state%tkeo => tkeo
   state%kb => kb
   state%epsb => epsb
   state%P => P
   state%B => B
   state%Pb => Pb
   state%Px => Px
   state%PSTK => PSTK
   state%num => num
   state%nuh => nuh
   state%nus => nus
   state%nucl => nucl
   state%gamu => gamu
   state%gamv => gamv
   state%gamb => gamb
   state%gamh => gamh
   state%gams => gams
   state%cmue1 => cmue1
   state%cmue2 => cmue2
   state%cmue3 => cmue3
   state%sq_var => sq_var
   state%sl_var => sl_var
   state%gam => gam
   state%as => as
   state%an => an
   state%at => at
   state%av => av
   state%aw => aw
   state%SPF => SPF
   state%r => r
   state%Rig => Rig
   state%uu => uu
   state%vv => vv
   state%ww => ww
   end subroutine get_turbulence_state

!-----------------------------------------------------------------------

   subroutine set_turbulence_state(state)
   !! Make `state` the current state: the module-level arrays point to its arrays

   IMPLICIT NONE

   type (type_turbulence_state), intent(in) :: state
      !! State of the column to work on
   tke => state%tke
   eps => state%eps
   L => state%L
   tkeo => state%tkeo
   kb => state%kb
   epsb => state%epsb
   P => state%P
   B => state%B
   Pb => state%Pb
   Px => state%Px
   PSTK => state%PSTK
   num => state%num
   nuh => state%nuh
   nus => state%nus
   nucl => state%nucl
   gamu => state%gamu
   gamv => state%gamv
   gamb => state%gamb
   gamh => state%gamh
   gams => state%gams
   cmue1 => state%cmue1
   cmue2 => state%cmue2
   cmue3 => state%cmue3
   sq_var => state%sq_var
   sl_var => state%sl_var
   gam => state%gam
   as => state%as
   an => state%an
   at => state%at
   av => state%av
   aw => state%aw
   SPF => state%SPF
   r => state%r
   Rig => state%Rig
   uu => state%uu
   vv => state%vv
   ww => state%ww
   end subroutine set_turbulence_state

!-----------------------------------------------------------------------

   subroutine clone_turbulence_state(src, dst)
   !! Create the state of a new column as a copy of `src` (e.g. the state right
   !! after initialisation); `dst` gets its own arrays

   IMPLICIT NONE

   type (type_turbulence_state), intent(in)    :: src
      !! State to copy
   type (type_turbulence_state), intent(inout) :: dst
      !! New state (its arrays are allocated here)
   ! a state cloned before gets new arrays: release the old ones
   call free_turbulence_state(dst)
   if (associated(src%tke)) then
      allocate(dst%tke(lbound(src%tke,1):ubound(src%tke,1)))
      dst%tke = src%tke
   end if
   if (associated(src%eps)) then
      allocate(dst%eps(lbound(src%eps,1):ubound(src%eps,1)))
      dst%eps = src%eps
   end if
   if (associated(src%L)) then
      allocate(dst%L(lbound(src%L,1):ubound(src%L,1)))
      dst%L = src%L
   end if
   if (associated(src%tkeo)) then
      allocate(dst%tkeo(lbound(src%tkeo,1):ubound(src%tkeo,1)))
      dst%tkeo = src%tkeo
   end if
   if (associated(src%kb)) then
      allocate(dst%kb(lbound(src%kb,1):ubound(src%kb,1)))
      dst%kb = src%kb
   end if
   if (associated(src%epsb)) then
      allocate(dst%epsb(lbound(src%epsb,1):ubound(src%epsb,1)))
      dst%epsb = src%epsb
   end if
   if (associated(src%P)) then
      allocate(dst%P(lbound(src%P,1):ubound(src%P,1)))
      dst%P = src%P
   end if
   if (associated(src%B)) then
      allocate(dst%B(lbound(src%B,1):ubound(src%B,1)))
      dst%B = src%B
   end if
   if (associated(src%Pb)) then
      allocate(dst%Pb(lbound(src%Pb,1):ubound(src%Pb,1)))
      dst%Pb = src%Pb
   end if
   if (associated(src%Px)) then
      allocate(dst%Px(lbound(src%Px,1):ubound(src%Px,1)))
      dst%Px = src%Px
   end if
   if (associated(src%PSTK)) then
      allocate(dst%PSTK(lbound(src%PSTK,1):ubound(src%PSTK,1)))
      dst%PSTK = src%PSTK
   end if
   if (associated(src%num)) then
      allocate(dst%num(lbound(src%num,1):ubound(src%num,1)))
      dst%num = src%num
   end if
   if (associated(src%nuh)) then
      allocate(dst%nuh(lbound(src%nuh,1):ubound(src%nuh,1)))
      dst%nuh = src%nuh
   end if
   if (associated(src%nus)) then
      allocate(dst%nus(lbound(src%nus,1):ubound(src%nus,1)))
      dst%nus = src%nus
   end if
   if (associated(src%nucl)) then
      allocate(dst%nucl(lbound(src%nucl,1):ubound(src%nucl,1)))
      dst%nucl = src%nucl
   end if
   if (associated(src%gamu)) then
      allocate(dst%gamu(lbound(src%gamu,1):ubound(src%gamu,1)))
      dst%gamu = src%gamu
   end if
   if (associated(src%gamv)) then
      allocate(dst%gamv(lbound(src%gamv,1):ubound(src%gamv,1)))
      dst%gamv = src%gamv
   end if
   if (associated(src%gamb)) then
      allocate(dst%gamb(lbound(src%gamb,1):ubound(src%gamb,1)))
      dst%gamb = src%gamb
   end if
   if (associated(src%gamh)) then
      allocate(dst%gamh(lbound(src%gamh,1):ubound(src%gamh,1)))
      dst%gamh = src%gamh
   end if
   if (associated(src%gams)) then
      allocate(dst%gams(lbound(src%gams,1):ubound(src%gams,1)))
      dst%gams = src%gams
   end if
   if (associated(src%cmue1)) then
      allocate(dst%cmue1(lbound(src%cmue1,1):ubound(src%cmue1,1)))
      dst%cmue1 = src%cmue1
   end if
   if (associated(src%cmue2)) then
      allocate(dst%cmue2(lbound(src%cmue2,1):ubound(src%cmue2,1)))
      dst%cmue2 = src%cmue2
   end if
   if (associated(src%cmue3)) then
      allocate(dst%cmue3(lbound(src%cmue3,1):ubound(src%cmue3,1)))
      dst%cmue3 = src%cmue3
   end if
   if (associated(src%sq_var)) then
      allocate(dst%sq_var(lbound(src%sq_var,1):ubound(src%sq_var,1)))
      dst%sq_var = src%sq_var
   end if
   if (associated(src%sl_var)) then
      allocate(dst%sl_var(lbound(src%sl_var,1):ubound(src%sl_var,1)))
      dst%sl_var = src%sl_var
   end if
   if (associated(src%gam)) then
      allocate(dst%gam(lbound(src%gam,1):ubound(src%gam,1)))
      dst%gam = src%gam
   end if
   if (associated(src%as)) then
      allocate(dst%as(lbound(src%as,1):ubound(src%as,1)))
      dst%as = src%as
   end if
   if (associated(src%an)) then
      allocate(dst%an(lbound(src%an,1):ubound(src%an,1)))
      dst%an = src%an
   end if
   if (associated(src%at)) then
      allocate(dst%at(lbound(src%at,1):ubound(src%at,1)))
      dst%at = src%at
   end if
   if (associated(src%av)) then
      allocate(dst%av(lbound(src%av,1):ubound(src%av,1)))
      dst%av = src%av
   end if
   if (associated(src%aw)) then
      allocate(dst%aw(lbound(src%aw,1):ubound(src%aw,1)))
      dst%aw = src%aw
   end if
   if (associated(src%SPF)) then
      allocate(dst%SPF(lbound(src%SPF,1):ubound(src%SPF,1)))
      dst%SPF = src%SPF
   end if
   if (associated(src%r)) then
      allocate(dst%r(lbound(src%r,1):ubound(src%r,1)))
      dst%r = src%r
   end if
   if (associated(src%Rig)) then
      allocate(dst%Rig(lbound(src%Rig,1):ubound(src%Rig,1)))
      dst%Rig = src%Rig
   end if
   if (associated(src%uu)) then
      allocate(dst%uu(lbound(src%uu,1):ubound(src%uu,1)))
      dst%uu = src%uu
   end if
   if (associated(src%vv)) then
      allocate(dst%vv(lbound(src%vv,1):ubound(src%vv,1)))
      dst%vv = src%vv
   end if
   if (associated(src%ww)) then
      allocate(dst%ww(lbound(src%ww,1):ubound(src%ww,1)))
      dst%ww = src%ww
   end if
   end subroutine clone_turbulence_state

!-----------------------------------------------------------------------

   subroutine free_turbulence_state(state)
   !! Release the arrays of a state created by [[clone_turbulence_state]]. Do not
   !! free the current state; make another state current first.

   IMPLICIT NONE

   type (type_turbulence_state), intent(inout) :: state
      !! State to release
   if (associated(state%tke)) deallocate(state%tke)
   if (associated(state%eps)) deallocate(state%eps)
   if (associated(state%L)) deallocate(state%L)
   if (associated(state%tkeo)) deallocate(state%tkeo)
   if (associated(state%kb)) deallocate(state%kb)
   if (associated(state%epsb)) deallocate(state%epsb)
   if (associated(state%P)) deallocate(state%P)
   if (associated(state%B)) deallocate(state%B)
   if (associated(state%Pb)) deallocate(state%Pb)
   if (associated(state%Px)) deallocate(state%Px)
   if (associated(state%PSTK)) deallocate(state%PSTK)
   if (associated(state%num)) deallocate(state%num)
   if (associated(state%nuh)) deallocate(state%nuh)
   if (associated(state%nus)) deallocate(state%nus)
   if (associated(state%nucl)) deallocate(state%nucl)
   if (associated(state%gamu)) deallocate(state%gamu)
   if (associated(state%gamv)) deallocate(state%gamv)
   if (associated(state%gamb)) deallocate(state%gamb)
   if (associated(state%gamh)) deallocate(state%gamh)
   if (associated(state%gams)) deallocate(state%gams)
   if (associated(state%cmue1)) deallocate(state%cmue1)
   if (associated(state%cmue2)) deallocate(state%cmue2)
   if (associated(state%cmue3)) deallocate(state%cmue3)
   if (associated(state%sq_var)) deallocate(state%sq_var)
   if (associated(state%sl_var)) deallocate(state%sl_var)
   if (associated(state%gam)) deallocate(state%gam)
   if (associated(state%as)) deallocate(state%as)
   if (associated(state%an)) deallocate(state%an)
   if (associated(state%at)) deallocate(state%at)
   if (associated(state%av)) deallocate(state%av)
   if (associated(state%aw)) deallocate(state%aw)
   if (associated(state%SPF)) deallocate(state%SPF)
   if (associated(state%r)) deallocate(state%r)
   if (associated(state%Rig)) deallocate(state%Rig)
   if (associated(state%uu)) deallocate(state%uu)
   if (associated(state%vv)) deallocate(state%vv)
   if (associated(state%ww)) deallocate(state%ww)
   end subroutine free_turbulence_state

 end module turbulence

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
