#define _NAME_ ode_solver
#define _LOWI_ 0

#ifdef _ODE_ZEROD_

! Non-spatial system. ODE solvers operate on vector with state only.
#define _SIZE_ numc
#define _INCC_(m,i) (m)
#define _INPP_(m,n,i) (m,n)
#define _ODE_DECLARE_ITERATOR_
#define _ODE_LOOP_BEGIN_
#define _ODE_LOOP_END_

#else

! One spatial dimension. ODE solvers operate on matrix with state and space dimensions.
#define _SIZE_ numc,ni
#define _INCC_(m,i) (i,m)
#define _INPP_(m,n,i) (i,m,n)
#define _ODE_DECLARE_ITERATOR_ integer :: ci
#define _ODE_LOOP_BEGIN_ do ci=1,ni
#define _ODE_LOOP_END_ end do

#endif

! Dimension specifications for procedure arguments
#define _DIMCC_ _INCC_(1:numc,_LOWI_:ni)
#define _DIMPP_ _INPP_(1:numc,1:numc,_LOWI_:ni)

! Dimension specifications for automatic (temporary) arrays
#define _LOCDIMCC_ _DIMCC_
#define _LOCDIMPP_ _DIMPP_

   subroutine _NAME_(solver,_SIZE_,dt,cc,get_rhs,get_ppdd)
   !! General ODE solver
   !!
   !! Here, 10 different numerical solvers for the right hand sides of the
   !! biogeochemical models are implemented for computing the ordinary
   !! differential equations (ODEs) which are calculated as the second
   !! step of the operational split method for the complete biogeochemical
   !! models. The remaining ODE is
   !! \begin{equation}\label{ODESystem}
   !! \partial_t c_i
   !! =   P_i(\vec{c}) -D_i(\vec{c}), \;\; i = 1,\ldots,I,
   !! \end{equation}
   !! with \(c_i\) denoting the concentrations of state variables.
   !! The right hand side denotes the reaction terms,
   !! which are composed of contributions
   !! \(d_{i,j}(\vec{c})\), which represent reactive fluxes from
   !! \(c_i\) to \(c_j\), and in turn, \(p_{i,j}(\vec{c})\) are reactive fluxes from
   !! \(c_j\) received by \(c_i\), see the definition of \(P_i(\vec{c})=\sum_j p_{i,j}(\vec{c})\) and
   !! \(D_i(\vec{c})=\sum_j d_{i,j}(\vec{c})\) in the biogeochemistry chapter of the GOTM manual.
   !!
   !! These methods are:
   !!
   !! 1. First-order explicit (not unconditionally positive)
   !! 2. Second order explicit Runge-Kutta (not unconditionally positive)
   !! 3. Fourth-order explicit Runge-Kutta (not unconditionally positive)
   !! 4. First-order Patankar (not conservative)
   !! 5. Second-order Patankar-Runge-Kutta (not conservative)
   !! 6. Fourth-order Patankar-Runge-Kutta (does not work, not conservative)
   !! 7. First-order Modified Patankar (conservative and positive)
   !! 8. Second-order Modified Patankar-Runge-Kutta (conservative and positive)
   !! 9. Fourth-order Modified Patankar-Runge-Kutta
   !!    (does not work, conservative and positive)
   !! 10. First-order Extended Modified Patankar
   !!     (stoichiometrically conservative and positive)
   !! 11. Second-order Extended Modified Patankar-Runge-Kutta
   !!     (stoichiometrically conservative and positive)
   !!
   !! The schemes 1 - 5 and 7 - 8 have been described in detail by
   !! [Burchard et al. (2003)](../page/bibliography.html#Burchardetal2003b). Later, [Bruggeman et al. (2006)](../page/bibliography.html#Bruggemanetal2005) could
   !! show that the Modified Patankar schemes 7 - 8 are only conservative
   !! for one limiting nutrient and therefore they developed the
   !! Extended Modified Patankar (EMP) schemes 10 and 11 which are also
   !! stoichiometrically conservative. Patankar and Modified Patankar
   !! schemes of fourth order have not yet been developed, such that
   !! choices 6 and 9 do not work yet.
   !!
   !! The call to `ode_solver()` requires a little explanation. The
   !! first argument `solver` is an integer and specifies which solver
   !! to use. The arguments `numc` and `ni` gives the dimensions
   !! of the data structure `cc` i.e. `cc(1:numc,0:ni)`.
   !! `dt` is simply the time step. The last argument is the most
   !! complicated. `right_hand_side` is a subroutine with a fixed
   !! argument list. The subroutine evaluates the right hand side of the ODE
   !! and may be called more than once during one time-step - for higher order
   !! schemes. For an example of a correct `right_hand_side` have a look
   !! at e.g. `do_bio_npzd()`
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding
   use gotm_kinds, only: rk

   IMPLICIT NONE

   ! Arguments
   integer,  intent(in) :: solver,_SIZE_
      !! `solver`: Solver method (1-11); `numc`: Number of state variables; `ni`: Number of spatial points (1-D case only)
   real(rk), intent(in) :: dt
      !! Time step (s)
   real(rk), intent(inout) :: cc _DIMCC_
      !! Concentrations of the state variables
   interface
      subroutine get_ppdd(first,_SIZE_,cc,pp,dd)
         !! Right-hand side as production and destruction matrices `pp` and `dd`
         use gotm_kinds, only: rk
         import
         ! Arguments
         logical,  intent(in) :: first
            !! Whether this is the first evaluation of the right-hand side in the current time step

         integer,  intent(in) :: _SIZE_
            !! Number of state variables (`numc`) and, in the 1-D case, of spatial points (`ni`)
         real(rk), intent(in) :: cc _DIMCC_
            !! Concentrations of the state variables
         real(rk), intent(out), dimension _DIMPP_ :: pp,dd
            !! `pp`: Production terms; `dd`: Day of month (1–31)
      end subroutine
   end interface
   interface
      subroutine get_rhs(first,_SIZE_,cc,rhs)
         !! Right-hand side `rhs` (rate of change) of the concentrations
         use gotm_kinds, only: rk
         import
         ! Arguments
         logical,  intent(in) :: first
            !! Whether this is the first evaluation of the right-hand side in the current time step

         integer,  intent(in) :: _SIZE_
            !! Number of state variables (`numc`) and, in the 1-D case, of spatial points (`ni`)
         real(rk), intent(in) :: cc _DIMCC_
            !! Concentrations of the state variables
         real(rk), intent(out) :: rhs _DIMCC_
            !! Right-hand side of the ODE
      end subroutine
   end interface
   select case (solver)
      case (1)
         call euler_forward()
      case (2)
         call runge_kutta_2()
      case (3)
         call runge_kutta_4()
      case (4)
         call patankar()
      case (5)
         call patankar_runge_kutta_2()
      case (6)
         call patankar_runge_kutta_4()
      case (7)
         call modified_patankar()
      case (8)
         call modified_patankar_2()
      case (9)
         call modified_patankar_4()
      case (10)
         call emp_1()
      case (11)
         call emp_2()
      case default
         error stop "ode_solvers_template: no valid solver method specified in gotm.yaml !"
   end select


   contains
   subroutine euler_forward()
   !! First-order Euler-forward scheme
   !!
   !! Here, the first-order Euler-forward (E1) scheme is coded, with one
   !! evaluation of the right-hand sides per time step:
   !! \begin{equation}\label{eq:am:euler}
   !! \begin{array}{rcl}
   !! c_i^{n+1} &=&
   !! \displaystyle
   !! c_i^n  + \Delta t \left\{P_i\left(\underline{c}^n\right)
   !! - D_i\left(\underline{c}^n\right) \right\}.
   !! \end{array}
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding

   real(rk) :: rhs _LOCDIMCC_
   call get_rhs(.true.,_SIZE_,cc,rhs)
   cc = cc + dt*rhs

   end subroutine euler_forward

!-----------------------------------------------------------------------

   subroutine runge_kutta_2()
   !! Second-order Runge-Kutta scheme
   !!
   !! Here, the second-order Runge-Kutta (RK2) scheme is coded, with two
   !! evaluations of the right hand side per time step:
   !! \begin{equation}\label{eq:am:RK}
   !! \left.
   !! \begin{array}{rcl}
   !! c_i^{(1)} &=&
   !! \displaystyle
   !! c_i^n  + \Delta t \left\{P_i\left(\underline{c}^n\right)
   !! - D_i\left(\underline{c}^n\right) \right), \\ \\[0pt]
   !! c_i^{n+1} &=&
   !! \displaystyle
   !! c_i^n  + \dfrac{\Delta t}{2}
   !! \left\{P_i\left(\underline{c}^n\right) + P_i\left(\underline{c}^{(1)}\right)
   !! - D_i\left(\underline{c}^n\right) - D_i\left(\underline{c}^{(1)}\right)
   !! \right\}.
   !! \end{array}
   !! \right\}
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding

   real(rk),dimension _LOCDIMCC_ :: rhs,cc1
   ! Midpoint method
   call get_rhs(.true.,_SIZE_,cc,rhs)
   cc1 = cc + dt*rhs/2
   call get_rhs(.false.,_SIZE_,cc1,rhs)
   cc = cc + dt*rhs

   end subroutine runge_kutta_2

!-----------------------------------------------------------------------

   subroutine runge_kutta_4()
   !! Fourth-order Runge-Kutta scheme
   !!
   !! Here, the fourth-order Runge-Kutta (RK4) scheme is coded,
   !! with four evaluations
   !! of the right hand sides per time step:
   !! \begin{equation}\label{eq2}
   !! \left.
   !! \begin{array}{rcl}
   !! c_i^{(1)} &=&
   !! \displaystyle
   !! c_i^n+\Delta t \left\{P_i\left(\underline c^n\right)
   !! -D_i\left(\underline c^n\right)\right\} \\ \\[0pt]
   !! c_i^{(2)} &=&
   !! \displaystyle
   !! c_i^n+\Delta t \left\{P_i\left(\frac12\left(\underline c^n+\underline
   !! c^{(1)}\right)\right)-D_i\left(\frac12\left(\underline c^n+\underline
   !! c^{(1)}\right)\right)\right\} \\ \\[0pt]
   !! c_i^{(3)} &=&
   !! \displaystyle
   !! c_i^n+\Delta t \left\{P_i\left(\frac12\left(\underline c^n+\underline
   !! c^{(2)}\right)\right)-D_i\left(\frac12\left(\underline c^n+\underline
   !! c^{(2)}\right)\right)\right\} \\ \\[0pt]
   !! c_i^{(4)} &=&
   !! \displaystyle
   !! c_i^n+\Delta t \left\{P_i\left(\underline c^{(3)}\right)-D_i\left(\underline
   !! c^{(3)}\right)\right\} \\ \\[0pt]
   !! c_i^{n+1} &=&
   !! \displaystyle
   !! \frac16 \left\{c_i^{(1)}+2c_i^{(2)}+2c_i^{(3)}+c_i^{(4)}   \right\}.
   !! \end{array}
   !! \right\}
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding

   real(rk),dimension _LOCDIMCC_ :: rhs,rhs1,cc1
   call get_rhs(.true.,_SIZE_,cc,rhs)
   rhs1 = rhs/2
   cc1 = cc + dt/2*rhs
   call get_rhs(.false.,_SIZE_,cc1,rhs)
   rhs1 = rhs1 + rhs
   cc1 = cc + dt/2*rhs
   call get_rhs(.false.,_SIZE_,cc1,rhs)
   rhs1 = rhs1 + rhs
   cc1 = cc + dt*rhs
   call get_rhs(.false.,_SIZE_,cc1,rhs)
   rhs1 = rhs1 + rhs/2
   cc = cc + dt*rhs1/3

   end subroutine runge_kutta_4

!-----------------------------------------------------------------------

   subroutine patankar()
   !! First-order Patankar scheme
   !!
   !! Here, the first-order Patankar-Euler scheme (PE1) scheme is coded,
   !! with one evaluation of the right hand sides per time step:
   !! \begin{equation}\label{eq:am:patankar}
   !! \begin{array}{rcl}
   !! c_i^{n+1} &=&
   !! \displaystyle
   !! c_i^n  + \Delta t \left\{P_i\left(\underline{c}^n\right)
   !! - D_i\left(\underline{c}^n\right)
   !! \frac{c_i^{n+1}}{c_i^n} \right\}.
   !! \end{array}
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding

   real(rk) :: ppsum,ddsum
   real(rk), dimension _LOCDIMPP_ :: pp,dd
   integer  :: i,j
   _ODE_DECLARE_ITERATOR_
   call get_ppdd(.true.,_SIZE_,cc,pp,dd)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         ppsum=0._rk
         ddsum=0._rk
         do j=1,numc
            ppsum=ppsum+pp _INPP_(i,j,ci)
            ddsum=ddsum+dd _INPP_(i,j,ci)
         end do
         cc _INCC_(i,ci)=(cc _INCC_(i,ci)+dt*ppsum)/(1._rk+dt*ddsum/cc _INCC_(i,ci))
      end do
   _ODE_LOOP_END_

   end subroutine patankar

!-----------------------------------------------------------------------

   subroutine patankar_runge_kutta_2()
   !! Second-order Patankar-Runge-Kutta scheme
   !!
   !! Here, the second-order Patankar-Runge-Kutta (PRK2) scheme is coded,
   !! with two evaluations of the right hand sides per time step:
   !!
   !! \begin{equation}\label{eq:am:PRK}
   !! \left.
   !! \begin{array}{rcl}
   !! c_i^{(1)} &=&
   !! \displaystyle
   !! c_i^n  + \Delta t
   !! \left\{P_i\left(\underline{c}^n\right)
   !! - D_i\left(\underline{c}^n\right)
   !! \dfrac{c_i^{(1)}}{c_i^n}\right\},
   !! \\ \\[0pt]
   !! c_i^{n+1} &=&
   !! \displaystyle
   !! c_i^n  + \dfrac{\Delta t}{2}
   !! \left\{P_i\left(\underline{c}^n\right)
   !! + P_i\left(\underline{c}^{(1)}\right)
   !! - \left( D_i\left(\underline{c}^n\right)
   !! + D_i\left(\underline{c}^{(1)}\right)\right)
   !! \dfrac{c_i^{n+1}}{c_i^{(1)}}
   !! \right\}.
   !! \end{array}
   !! \right\}
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding

   real(rk), dimension _LOCDIMPP_ :: pp,dd
   real(rk), dimension _LOCDIMCC_ :: cc1,ppsum,ddsum
   integer  :: i,j
   _ODE_DECLARE_ITERATOR_
   call get_ppdd(.true.,_SIZE_,cc,pp,dd)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         ppsum _INCC_(i,ci)=0._rk
         ddsum _INCC_(i,ci)=0._rk
         do j=1,numc
            ppsum _INCC_(i,ci)=ppsum _INCC_(i,ci)+pp _INPP_(i,j,ci)
            ddsum _INCC_(i,ci)=ddsum _INCC_(i,ci)+dd _INPP_(i,j,ci)
         end do
         cc1 _INCC_(i,ci)=(cc _INCC_(i,ci)+dt*ppsum _INCC_(i,ci))/(1._rk+dt*ddsum _INCC_(i,ci)/cc _INCC_(i,ci))
      end do
   _ODE_LOOP_END_

   call get_ppdd(.false.,_SIZE_,cc1,pp,dd)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         do j=1,numc
            ppsum _INCC_(i,ci)=ppsum _INCC_(i,ci)+pp _INPP_(i,j,ci)
            ddsum _INCC_(i,ci)=ddsum _INCC_(i,ci)+dd _INPP_(i,j,ci)
         end do
         cc _INCC_(i,ci)=(cc _INCC_(i,ci)+dt/2*ppsum _INCC_(i,ci))/(1._rk+dt/2*ddsum _INCC_(i,ci)/cc1 _INCC_(i,ci))
      end do
   _ODE_LOOP_END_

   end subroutine patankar_runge_kutta_2

!-----------------------------------------------------------------------

   subroutine patankar_runge_kutta_4()
   !! Fourth-order Patankar-Runge-Kutta scheme
   !!
   !! This subroutine should become the fourth-order Patankar Runge-Kutta
   !! scheme, but it does not yet work.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding

   real(rk), dimension _LOCDIMCC_ :: cc1,ppsum,ddsum,ppsum1,ddsum1,ppsum2,ddsum2,ppsum3,ddsum3
   real(rk), dimension _LOCDIMPP_ :: pp,dd
   integer  :: i,j
   _ODE_DECLARE_ITERATOR_
   call get_ppdd(.true.,_SIZE_,cc,pp,dd)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         ppsum _INCC_(i,ci)=0._rk
         ddsum _INCC_(i,ci)=0._rk
         do j=1,numc
            ppsum _INCC_(i,ci)=ppsum _INCC_(i,ci)+pp _INPP_(i,j,ci)
            ddsum _INCC_(i,ci)=ddsum _INCC_(i,ci)+dd _INPP_(i,j,ci)
         end do
         cc1 _INCC_(i,ci)=(cc _INCC_(i,ci)+dt*ppsum _INCC_(i,ci))/(1._rk+dt*ddsum _INCC_(i,ci)/cc _INCC_(i,ci))
      end do
   _ODE_LOOP_END_

   call get_ppdd(.false.,_SIZE_,cc1,pp,dd)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         ppsum1 _INCC_(i,ci)=0._rk
         ddsum1 _INCC_(i,ci)=0._rk
         do j=1,numc
            ppsum1 _INCC_(i,ci)=ppsum1 _INCC_(i,ci)+pp _INPP_(i,j,ci)
            ddsum1 _INCC_(i,ci)=ddsum1 _INCC_(i,ci)+dd _INPP_(i,j,ci)
         end do
         cc1 _INCC_(i,ci)=(cc _INCC_(i,ci)+dt*ppsum1 _INCC_(i,ci))/(1._rk+dt*ddsum1 _INCC_(i,ci)/cc1 _INCC_(i,ci))
      end do
   _ODE_LOOP_END_

   call get_ppdd(.false.,_SIZE_,cc1,pp,dd)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         ppsum2 _INCC_(i,ci)=0._rk
         ddsum2 _INCC_(i,ci)=0._rk
         do j=1,numc
            ppsum2 _INCC_(i,ci)=ppsum2 _INCC_(i,ci)+pp _INPP_(i,j,ci)
            ddsum2 _INCC_(i,ci)=ddsum2 _INCC_(i,ci)+dd _INPP_(i,j,ci)
         end do
         cc1 _INCC_(i,ci)=(cc _INCC_(i,ci)+dt*ppsum2 _INCC_(i,ci))/(1._rk+dt*ddsum2 _INCC_(i,ci)/cc1 _INCC_(i,ci))
      end do
   _ODE_LOOP_END_

   call get_ppdd(.false.,_SIZE_,cc1,pp,dd)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         ppsum3 _INCC_(i,ci)=0._rk
         ddsum3 _INCC_(i,ci)=0._rk
         do j=1,numc
            ppsum3 _INCC_(i,ci)=ppsum3 _INCC_(i,ci)+pp _INPP_(i,j,ci)
            ddsum3 _INCC_(i,ci)=ddsum3 _INCC_(i,ci)+dd _INPP_(i,j,ci)
         end do
         ppsum _INCC_(i,ci)=(ppsum _INCC_(i,ci)/2+ppsum1 _INCC_(i,ci)+ppsum2 _INCC_(i,ci)+ppsum3 _INCC_(i,ci)/2)/3
         ddsum _INCC_(i,ci)=(ddsum _INCC_(i,ci)/2+ddsum1 _INCC_(i,ci)+ddsum2 _INCC_(i,ci)+ddsum3 _INCC_(i,ci)/2)/3
         cc _INCC_(i,ci)=(cc _INCC_(i,ci)+dt*ppsum _INCC_(i,ci))/(1._rk+dt*ddsum _INCC_(i,ci)/cc1 _INCC_(i,ci))
      end do
   _ODE_LOOP_END_

   end subroutine patankar_runge_kutta_4

!-----------------------------------------------------------------------

   subroutine modified_patankar()
   !! First-order Modified Patankar scheme
   !!
   !! Here, the first-order Modified Patankar-Euler scheme (MPE1) scheme is coded,
   !! with one evaluation of the right hand side per time step:
   !! \begin{equation}\label{eq:am:MP}
   !! \begin{array}{rcl}
   !! c_i^{n+1} &=&
   !! \displaystyle
   !! c_i^n
   !! + \Delta t \left\{ \sum\limits_{\stackrel{j=1}{j \not= i}}^I
   !! p_{i,j}\left(\underline{c}^n\right) \dfrac{c_j^{n+1}}{c_j^n}
   !! + p_{i,i}\left(\underline{c}^n\right)
   !! - \sum_{j=1}^I d_{i,j}\left(\underline{c}^n\right)
   !! \dfrac{c_i^{n+1}}{c_i^n} \right\}.
   !! \end{array}
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding

   real(rk),dimension _LOCDIMPP_ :: pp,dd
   real(rk) :: a(1:numc,1:numc),r(1:numc)
   integer  :: i,j
   _ODE_DECLARE_ITERATOR_
   call get_ppdd(.true.,_SIZE_,cc,pp,dd)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         a(i,i)=0._rk
         do j=1,numc
            a(i,i)=a(i,i)+dd _INPP_(i,j,ci)
            if (i.ne.j) a(i,j)=-dt*pp _INPP_(i,j,ci)/cc _INCC_(j,ci)
         end do
         a(i,i)=dt*a(i,i)/cc _INCC_(i,ci)
         a(i,i)=1._rk+a(i,i)
         r(i)=cc _INCC_(i,ci)+dt*pp _INPP_(i,i,ci)
      end do
      call matrix(numc,a,r,cc _INCC_(:,ci))
   _ODE_LOOP_END_

   end subroutine modified_patankar

!-----------------------------------------------------------------------

   subroutine modified_patankar_2()
   !! Second-order Modified Patankar-Runge-Kutta scheme
   !!
   !! Here, the second-order Modified Patankar-Runge-Kutta (MPRK2) scheme is coded,
   !! with two evaluations of the right hand sides per time step:
   !!
   !! \begin{equation}\label{eq:am:MPRK}
   !! \left. \begin{array}{rcl}
   !! c_i^{(1)} &=&
   !! \displaystyle
   !! c_i^n  + \Delta t
   !! \left\{
   !! \sum\limits_{\stackrel{j=1}{j \not= i}}^I p_{i,j}\left(\underline{c}^n\right)
   !! \dfrac{c_j^{(1)}}{c_j^n}
   !! + p_{i,i}\left(\underline{c}^n\right)
   !! - \sum_{j=1}^I d_{i,j}\left(\underline{c}^n\right)
   !! \dfrac{c_i^{(1)}}{c_i^n}
   !! \right\},
   !! \\ \\[0pt]
   !! c_i^{n+1} &=&
   !! \displaystyle
   !! c_i^n  + \dfrac{\Delta t}{2}
   !! \left\{
   !! \sum\limits_{\stackrel{j=1}{j \not= i}}^I
   !! \left(p_{i,j}\left(\underline{c}^n\right)
   !! + p_{i,j}\left(\underline{c}^{(1)}\right)
   !! \right) \dfrac{c_j^{n+1}}{c_j^{(1)}}
   !! + p_{i,i}\left(\underline{c}^n\right)
   !! + p_{i,i}\left(\underline{c}^{(1)}\right)
   !! \right.\\ \\[0pt]
   !! & &
   !! \displaystyle
   !! \left.\phantom{c_i^n  + \dfrac{\Delta t}{2} }
   !! - \sum_{j=1}^I
   !! \left(d_{i,j}\left(\underline{c}^n\right)
   !! + d_{i,j}\left(\underline{c}^{(1)}\right)
   !! \right) \dfrac{c_i^{n+1}}{c_i^{(1)}}
   !! \right\}.
   !! \end{array}
   !! \right\}
   !! \end{equation}
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding

   real(rk),dimension _LOCDIMPP_ :: pp,dd,pp1,dd1
   real(rk) :: a(1:numc,1:numc),r(1:numc)
   real(rk) :: cc1 _LOCDIMCC_
   integer  :: i,j
   _ODE_DECLARE_ITERATOR_
   call get_ppdd(.true.,_SIZE_,cc,pp,dd)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         a(i,i)=0._rk
         do j=1,numc
            a(i,i)=a(i,i)+dd _INPP_(i,j,ci)
            if (i.ne.j) a(i,j)=-dt*pp _INPP_(i,j,ci)/cc _INCC_(j,ci)
         end do
         a(i,i)=dt*a(i,i)/cc _INCC_(i,ci)
         a(i,i)=1._rk+a(i,i)
         r(i)=cc _INCC_(i,ci)+dt*pp _INPP_(i,i,ci)
      end do
      call matrix(numc,a,r,cc1 _INCC_(:,ci))
   _ODE_LOOP_END_

   call get_ppdd(.false.,_SIZE_,cc1,pp1,dd1)

   pp=(pp+pp1)/2
   dd=(dd+dd1)/2

   _ODE_LOOP_BEGIN_
      do i=1,numc
         a(i,i)=0._rk
         do j=1,numc
            a(i,i)=a(i,i)+dd _INPP_(i,j,ci)
            if (i.ne.j) a(i,j)=-dt*pp _INPP_(i,j,ci)/cc1 _INCC_(j,ci)
         end do
         a(i,i)=dt*a(i,i)/cc1 _INCC_(i,ci)
         a(i,i)=1._rk+a(i,i)
         r(i)=cc _INCC_(i,ci)+dt*pp _INPP_(i,i,ci)
      end do
      call matrix(numc,a,r,cc _INCC_(:,ci))
   _ODE_LOOP_END_

   end subroutine modified_patankar_2

!-----------------------------------------------------------------------

   subroutine modified_patankar_4()
   !! Fourth-order Modified Patankar-Runge-Kutta scheme
   !!
   !! This subroutine should become the fourth-order Modified Patankar Runge-Kutta
   !! scheme, but it does not yet work.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding

   logical  :: first
   real(rk),dimension _LOCDIMPP_ :: pp,dd,pp1,dd1,pp2,dd2,pp3,dd3
   real(rk) :: a(1:numc,1:numc),r(1:numc)
   real(rk) :: cc1 _LOCDIMCC_
   integer  :: i,j
   _ODE_DECLARE_ITERATOR_
   first=.true.
   call get_ppdd(first,_SIZE_,cc,pp,dd)
   first=.false.

   _ODE_LOOP_BEGIN_
      do i=1,numc
         a(i,i)=0._rk
         do j=1,numc
            a(i,i)=a(i,i)+dd _INPP_(i,j,ci)
            if (i.ne.j) a(i,j)=-dt*pp _INPP_(i,j,ci)/cc _INCC_(j,ci)
         end do
         a(i,i)=dt*a(i,i)/cc _INCC_(i,ci)
         a(i,i)=1._rk+a(i,i)
         r(i)=cc _INCC_(i,ci)+dt*pp _INPP_(i,i,ci)
      end do
      call matrix(numc,a,r,cc1 _INCC_(:,ci))
   _ODE_LOOP_END_

   call get_ppdd(first,_SIZE_,cc1,pp1,dd1)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         a(i,i)=0._rk
         do j=1,numc
            a(i,i)=a(i,i)+dd1 _INPP_(i,j,ci)
            if (i.ne.j) a(i,j)=-dt*pp1 _INPP_(i,j,ci)/cc1 _INCC_(j,ci)
         end do
         a(i,i)=dt*a(i,i)/cc1 _INCC_(i,ci)
         a(i,i)=1._rk+a(i,i)
         r(i)=cc _INCC_(i,ci)+dt*pp1 _INPP_(i,i,ci)
      end do
      call matrix(numc,a,r,cc1 _INCC_(:,ci))
   _ODE_LOOP_END_

   call get_ppdd(first,_SIZE_,cc1,pp2,dd2)

   _ODE_LOOP_BEGIN_
      do i=1,numc
         a(i,i)=0._rk
         do j=1,numc
            a(i,i)=a(i,i)+dd2 _INPP_(i,j,ci)
            if (i.ne.j) a(i,j)=-dt*pp2 _INPP_(i,j,ci)/cc1 _INCC_(j,ci)
         end do
         a(i,i)=dt*a(i,i)/cc1 _INCC_(i,ci)
         a(i,i)=1._rk+a(i,i)
         r(i)=cc _INCC_(i,ci)+dt*pp2 _INPP_(i,i,ci)
      end do
      call matrix(numc,a,r,cc1 _INCC_(:,ci))
   _ODE_LOOP_END_

   call get_ppdd(first,_SIZE_,cc1,pp3,dd3)

   pp=(pp/2+pp1+pp2+pp3/2)/3
   dd=(dd/2+dd1+dd2+dd3/2)/3

   _ODE_LOOP_BEGIN_
      do i=1,numc
         a(i,i)=0._rk
         do j=1,numc
            a(i,i)=a(i,i)+dd _INPP_(i,j,ci)
            if (i.ne.j) a(i,j)=-dt*pp _INPP_(i,j,ci)/cc1 _INCC_(j,ci)
         end do
         a(i,i)=dt*a(i,i)/cc1 _INCC_(i,ci)
         a(i,i)=1._rk+a(i,i)
         r(i)=cc _INCC_(i,ci)+dt*pp _INPP_(i,i,ci)
      end do
      call matrix(numc,a,r,cc _INCC_(:,ci))
   _ODE_LOOP_END_

   end subroutine modified_patankar_4

!-----------------------------------------------------------------------

   subroutine emp_1()
   !! First-order Extended Modified Patankar scheme
   !!
   !! Here, the first-order Extended Modified Patankar scheme for
   !! biogeochemical models is coded, with one evaluation of the right-hand
   !! side per time step:
   !!
   !! \begin{eqnarray}
   !! \lefteqn{\vec{c}^{n + 1} = \vec{c}^n + \Delta t \: \vec{f}(t^n,\vec{c}^n)\prod\limits_{j \in J^n} {\frac{c_j^{n + 1} }{c_j^n}}} \nonumber \\[0pt]
   !! & & \mbox{with } J^n = \left\{ {i:f_i (t^n,\vec{c}^n) < 0,i \in \{1,...,I\}} \right\}
   !! \end{eqnarray}
   !!
   !! This system of non-linear implicit equations is solved in auxiliary subroutine
   !! findp_bisection, using the fact this system can be reduced to a polynomial in one
   !! unknown, and additionally using the restrictions imposed by the requirement of positivity.
   !! For more details, see [Bruggeman et al. (2006)](../page/bibliography.html#Bruggemanetal2005).
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   real(rk) :: derivative _LOCDIMCC_
   _ODE_DECLARE_ITERATOR_
   real(rk) :: pi
   call get_rhs(.true.,_SIZE_,cc,derivative)

   _ODE_LOOP_BEGIN_
      call findp_bisection(numc, cc _INCC_(:,ci), derivative _INCC_(:,ci), dt, 1.d-9, pi)
      cc _INCC_(:,ci) = cc _INCC_(:,ci) + dt*derivative _INCC_(:,ci)*pi
   _ODE_LOOP_END_

   end subroutine emp_1

!-----------------------------------------------------------------------

   subroutine emp_2()
   !! Second-order Extended Modified Patankar scheme
   !!
   !! Here, the second-order Extended Modified Patankar scheme for
   !! biogeochemical models is coded, with two evaluations of the right-hand
   !! side per time step:
   !!
   !! \begin{eqnarray}
   !! \vec{c}^{(1)} & = & \vec{c}^n  + \Delta t \: \vec{f}(t^n ,\vec{c}^n )\prod\limits_{j \in J^n } {\frac{{c_j^{(1)} }}{{c_j^n }}} \nonumber \\[0pt]
   !! \vec{c}^{n + 1} & = & \vec{c}^n  + \frac{{\Delta t}}{2}\left( {\vec{f}(t^n ,\vec{c}^n ) + \vec{f}(t^{n + 1} ,\vec{c}^{(1)} )} \right)\prod\limits_{k \in K^n } {\frac{{c_k^{n + 1} }}{{c_k^{(1)} }}}
   !! \end{eqnarray}
   !!
   !! where
   !!
   !! \begin{eqnarray}
   !! J^n & = & \left\{ {i:f_i (t^n ,\vec{c}^n ) < 0, i \in \{ 1,...,I\} } \right\} \nonumber \\[0pt]
   !! K^n & = & \left\{ {i:f_i (t^n ,\vec{c}^n ) + f_i (t^{n+1} ,\vec{c}^{(1)} ) < 0, i \in \{ 1,...,I\} } \right\}.
   !! \end{eqnarray}
   !!
   !! The first step is identical to a step with the first-order EMP scheme. The second step mathmatically identical to
   !! a step with the first-order scheme if we rewrite it as
   !!
   !! \begin{eqnarray}
   !! \lefteqn{\vec{c}^{n + 1} = \vec{c}^n + \Delta t \: \vec{h}(t^n,t^{n + 1},\vec{c}^n,\vec{c}^{(1)})\prod\limits_{k \in
   !! K^n} {\frac{c_k^{n + 1} }{c_k^n }}} \nonumber \\[0pt]
   !! & & \mbox{with }\vec{h}(t^n,t^{n + 1},\vec{c}^n,\vec{c}^{(1)}) = \frac{1}{2}\left( {\vec{f}(t^n,\vec{c}^n) + \vec{f}(t^{n + 1},\vec{c}^{(1)})} \right)\prod\limits_{k \in K^n} {\frac{c_k^n }{c_k^{(1)} }}.
   !! \end{eqnarray}
   !!
   !! Therefore, this scheme can be implemented as two consecutive steps with the first-order scheme, the second using
   !! \(\vec{h}(t^n,t^{n + 1},\vec{c}^n,\vec{c}^{(1)})\). The non-linear problem of each consecutive step is solved
   !! in auxiliary subroutine findp_bisection.
   !!
   !! For more details, see [Bruggeman et al. (2006)](../page/bibliography.html#Bruggemanetal2005).
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   integer  :: i
   _ODE_DECLARE_ITERATOR_
   real(rk) :: pi, rhs _LOCDIMCC_, cc_med _LOCDIMCC_, rhs_med _LOCDIMCC_
   call get_rhs(.true.,_SIZE_,cc,rhs)

   _ODE_LOOP_BEGIN_
      call findp_bisection(numc, cc _INCC_(:,ci), rhs _INCC_(:,ci), dt, 1.d-9, pi)
      cc_med _INCC_(:,ci) = cc _INCC_(:,ci) + dt*rhs _INCC_(:,ci)*pi
   _ODE_LOOP_END_

   call get_rhs(.false.,_SIZE_,cc_med,rhs_med)

   _ODE_LOOP_BEGIN_
      rhs _INCC_(:,ci) = (rhs _INCC_(:,ci) + rhs_med _INCC_(:,ci))/2

      ! Correct for the state variables that will be included in 'p'.
      do i=1,numc
         if (rhs _INCC_(i,ci) .lt. 0._rk) rhs _INCC_(:,ci) = rhs _INCC_(:,ci) * cc _INCC_(i,ci)/cc_med _INCC_(i,ci)
      end do

      call findp_bisection(numc, cc _INCC_(:,ci), rhs _INCC_(:,ci), dt, 1.d-9, pi)

      cc _INCC_(:,ci) = cc _INCC_(:,ci) + dt*rhs _INCC_(:,ci)*pi
   _ODE_LOOP_END_ ! ci (z-levels)

   end subroutine emp_2

!-----------------------------------------------------------------------

   subroutine findp_bisection(numc, cc, derivative, dt, accuracy, pi)
   !! Calculation of the EMP product term 'p'
   !!
   !! Auxiliary subroutine for finding the Extended Modified Patankar
   !! product term \(p\) with the bisection technique.
   !!
   !! This subroutine solves the non-linear problem
   !!
   !! \begin{eqnarray}
   !! \lefteqn{\vec{c}^{n + 1} = \vec{c}^n + \Delta t \: \vec{f}(t^n,\vec{c}^n)\prod\limits_{j \in J^n} {\frac{c_j^{n + 1} }{c_j^n}}} \nonumber \\[0pt]
   !! & & \mbox{with } J^n = \left\{ {i:f_i (t^n,\vec{c}^n) < 0,i \in \{1,...,I\}} \right\}
   !! \end{eqnarray}
   !!
   !! using the fact that it can be reduced to the problem of finding the root of a polynomial
   !! in one unknown \(p: = \prod\limits_{j \in J^n}{{c_j^{n + 1}}/{c_j^n}}\):
   !!
   !! \begin{equation}
   !! g(p) = \prod\limits_{j \in J^n} {\left( {1 + \frac{\Delta t \: f_j(t^n,\vec{c}^n)}{c_j^n }p} \right)} - p = 0,
   !! \end{equation}
   !!
   !! with
   !!
   !! \begin{equation}
   !! J^n = \left\{ {i:f_i (t^n,\vec{c}^n) < 0,i \in \{1,...,I\}} \right\},
   !! \end{equation}
   !!
   !! Additionally, it makes use of the the positivity requirement \(\vec{c}^{n+1}_i>0\ \forall\ i\), which
   !! imposes restriction
   !!
   !! \begin{equation}
   !! p \in \left( 0, \min \left( {1,\mathop {\min }\limits_{j \in J^n} \left( { -
   !! \frac{c_j^n }{\Delta t \: f_j (t^n,\vec{c}^n)}} \right)} \right) \right).
   !! \end{equation}
   !!
   !! It has been proved that there exists exactly one \(p\) for which the above is
   !! true, see [Bruggeman et al. (2006)](../page/bibliography.html#Bruggemanetal2005).
   !! The resulting problem is solved using the bisection scheme, which is guaranteed to converge.
   !!
   !! ### Authors
   !! - Original author(s): Jorn Bruggeman

   ! Arguments
   integer, intent(in) :: numc
      !! Number of components
   real(rk), intent(in) :: cc(1:numc), derivative(1:numc)
      !! Concentrations (`cc`) and their time derivatives (`derivative`)
   real(rk), intent(in) :: dt
      !! Time step (s)
   real(rk), intent(in) :: accuracy
      !! Relative accuracy of \(p\) at which the bisection stops
   real(rk), intent(out) :: pi
      !! Extended Modified Patankar product term \(p\)
   real(rk) :: pileft, piright, fnow
   real(rk) :: relderivative(1:numc)
   integer  :: iter, i, potnegcount
! Sort the supplied derivatives (find out which are negative).
   potnegcount = 0
   piright = 1._rk
   do i=1,numc

      if (derivative(i).lt.0._rk) then
!        State variable could become zero or less; include it in the
!        J set of the EMP scheme.
         ! cc(i) = 0: relderivative = -Inf, so piright = 0 (no step), which is the right answer
         if (cc(i).eq.0._rk) write (*,*) "Warning: state variable ",i," is zero and has negative derivative"
         potnegcount = potnegcount+1
         relderivative(potnegcount) = dt*derivative(i)/cc(i)

!        Derivative is negative, and therefore places an upper bound on pi.
         if (-1._rk/relderivative(potnegcount).lt.piright) piright = -1._rk/relderivative(potnegcount)
     end if

   end do

   if (potnegcount.eq.0) then
!     All derivatives are positive, just do Euler.
      pi = 1._rk
      return
   end if

   pileft = 0._rk      ! polynomial(0) = 1

!  Determine maximum number of bisection iterations from
!  requested accuracy.
!  maxiter = -int(ceiling(dlog10(accuracy)/dlog10(2.D0)))

   do iter=1,20
!     New pi to test is middle of current pi-domain.
      pi = (piright+pileft)/2

!     Calculate polynomial value.
      fnow = 1._rk
      do i=1,potnegcount
         fnow = fnow*(1._rk+relderivative(i)*pi)
      end do

      if (fnow>pi) then
!        Polynomial(pi)>0; we have a new left bound for pi.
         pileft = pi
      elseif (fnow<pi) then
!       Polynomial(pi)<0; we have a new right bound for pi.
        piright = pi
      else
!       Freak occurrence: polynomial(pi)=0, we happened to pinpoint
!       the exact pi.
        exit
      end if
!     Check if we now pi accurately enough (accuracy refers to the
!     number of decimals we know).
      if ((piright-pileft)/pi<accuracy) exit
   end do

!  Low pi values imply very large negative relative derivative. This happens
!  for stiff systems (or very high delta_t), and for non-positive systems.
!  Then EMP is not suitable (it will stall state variable values), so warn user.
   if (pi.lt.1.d-4) then
     write (*,*) "Warning: small pi=",pi," in Extended Modified Patankar slows down system!"
!    write (*,*) "relative derivatives: ",derivative(:)*dt/cc(:)
!    write (*,*) "You system may be stiff or non-positive, or you time step is too large."
!    stop "ode_solvers::findp_bisection"
   end if

   end subroutine findp_bisection

!-----------------------------------------------------------------------

   subroutine matrix(n,a,r,c)
   !! Matrix solver
   !!
   !! This is a Gaussian solver for multi-dimensional linear equations.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard, Karsten Bolding

   ! Arguments
   integer, intent(in) :: n
      !! Size or count
   real(rk)                            :: a(1:n,1:n),r(1:n) !! Matrix (`a`) and right-hand side (`r`) of the linear system, both are overwritten
   real(rk), intent(out) :: c(1:n)
      !! Solution vector
   integer  :: i,j,k
   do i=1,n
      if (a(i,i) .eq. 0._rk) error stop 'ode_solvers matrix: zero pivot (Gauss elimination without pivoting)'
      r(i)=r(i)/a(i,i)
      do j=n,i,-1
         a(i,j)=a(i,j)/a(i,i)
      end do
      do k=i+1,n
         r(k)=r(k)-a(k,i)*r(i)
         do j=i+1,n
            a(k,j)=a(k,j)-a(k,i)*a(i,j)
         end do
      end do
   end do

   do i=n,1,-1
      c(i)=r(i)
      do j=i+1,n
         c(i)=c(i)-a(i,j)*c(j)
      end do
   end do

   end subroutine matrix
   end subroutine _NAME_

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
