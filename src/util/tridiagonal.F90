#include"cppdefs.h"
   MODULE mtridiagonal
   !! mtridiagonal --- solving the system
   !!
   !! Solves a linear system of equations with a tridiagonal matrix
   !! using Gaussian elimination.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding
   use gotm_kinds, only: rk
   public init_tridiagonal, tridiagonal, clean_tridiagonal
   real(rk), dimension(:), allocatable     :: au,bu,cu,du
!
!  private data members
   real(rk), private, dimension(:),allocatable  ::  ru,qu
!

   contains

   subroutine init_tridiagonal(N)
   !! Allocate memory
   !!
   !! This routines allocates memory necessary to perform the Gaussian
   !! elimination.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: N
      !! Size or count
!
   integer                   :: rc
   LEVEL1 'init_tridiagonal'

   allocate(au(0:N),stat=rc)
   if (rc /= 0) error stop 'init_tridiagonal: Error allocating au)'
   au = 0._rk

   allocate(bu(0:N),stat=rc)
   if (rc /= 0) error stop 'init_tridiagonal: Error allocating bu)'
   bu = 0._rk

   allocate(cu(0:N),stat=rc)
   if (rc /= 0) error stop 'init_tridiagonal: Error allocating cu)'
   cu = 0._rk

   allocate(du(0:N),stat=rc)
   if (rc /= 0) error stop 'init_tridiagonal: Error allocating du)'
   du = 0._rk

   allocate(ru(0:N),stat=rc)
   if (rc /= 0) error stop 'init_tridiagonal: Error allocating ru)'
   ru = 0._rk

   allocate(qu(0:N),stat=rc)
   if (rc /= 0) error stop 'init_tridiagonal: Error allocating qu)'
   qu = 0._rk

   return
   end subroutine init_tridiagonal

!-----------------------------------------------------------------------

   subroutine tridiagonal(N,fi,lt,value)
   !! Simplified Gaussian elimination
   !!
   !! A linear equation with tridiagonal matrix structure is solved here. The main
   !! diagonal is stored on `bu`, the upper diagonal on `au`, and the
   !! lower diagonal on `cu`, the right hand side is stored on `du`.
   !! The method used here is the simplified Gauss elimination, also called
   !! *Thomas algorithm*.
   !!
   !! ### Authors
   !! - Original author(s): Hans Burchard & Karsten Bolding

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: N
      !! Size or count
   integer, intent(in) :: fi
      !! Number of first interior layer
   integer, intent(in) :: lt
      !! Number of last interior layer
   real(rk)                            :: value(0:N)
      !! Solution; only `value(fi:lt)` is set
!
   integer                   :: i

   if (lt < fi) return   ! no unknowns

   ru(lt)=au(lt)/bu(lt)
   qu(lt)=du(lt)/bu(lt)

   do i=lt-1,fi+1,-1
      ru(i)=au(i)/(bu(i)-cu(i)*ru(i+1))
      qu(i)=(du(i)-cu(i)*qu(i+1))/(bu(i)-cu(i)*ru(i+1))
   end do

!  With one unknown (fi = lt), qu(fi) is du/bu from above: qu(fi+1) and ru(fi+1)
!  are not computed in this call (they would be left over from an earlier call)
   if (lt > fi) qu(fi)=(du(fi)-cu(fi)*qu(fi+1))/(bu(fi)-cu(fi)*ru(fi+1))

   value(fi)=qu(fi)
   do i=fi+1,lt
      value(i)=qu(i)-ru(i)*value(i-1)
   end do


   return
   end subroutine tridiagonal

!-----------------------------------------------------------------------

   subroutine clean_tridiagonal()
   !! De-allocate memory
   !!
   !! De-allocates memory allocated in init_tridiagonal.
   !!
   !! ### Authors
   !! - Original author(s): Karsten Bolding

   IMPLICIT NONE

   LEVEL1 'clean_tridiagonal'

   if (allocated(au)) deallocate(au)

   if (allocated(bu)) deallocate(bu)

   if (allocated(cu)) deallocate(cu)

   if (allocated(du)) deallocate(du)

   if (allocated(ru)) deallocate(ru)

   if (allocated(qu)) deallocate(qu)

   return
   end subroutine clean_tridiagonal

   end module mtridiagonal

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
