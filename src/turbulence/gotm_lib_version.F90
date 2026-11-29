#include"cppdefs.h"
      subroutine gotm_lib_version(unit)
      !! Printing GOTM library version
      !!
      !! Simply prints the version number of the GOTM turbulence library to unit.
      !!
      !! ### Authors
      !! - Original author(s): Karsten Bolding & Hans Burchard

   use gotm_version

   IMPLICIT NONE

   ! Arguments
   integer, intent(in) :: unit
      !! Input argument `unit`

!------------------------------------------------------------------------
   write(unit,*) 'GOTM library version: ',git_commit_id

   return
   end

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
