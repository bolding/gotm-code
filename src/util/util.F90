#include"cppdefs.h"
   MODULE util
   !! util --- parameters and interfaces for utilities
   !!
   !! This module is an encapsulation of a number of parameters used by different
   !! routines found in the `util` directory. It should make it easier to
   !! read the code, since finding a line like
   !!
   !!
   !!
   !! `if (method.eq.UPSTREAM) then ...`
   !!
   !!
   !!
   !! in a subroutine for advection methods tells you more than reading only
   !!
   !!
   !!
   !! `if (method.eq.1) then ...`
   !!
   !! ### Authors
   !! - Original author(s): Lars Umlauf

   IMPLICIT NONE

   integer,parameter                    :: CENTRAL        =-1 !! type of advection scheme
   integer,parameter                    :: UPSTREAM       = 1
   integer,parameter                    :: P1             = 2
   integer,parameter                    :: P2             = 3
   integer,parameter                    :: Superbee       = 4
   integer,parameter                    :: MUSCL          = 5
   integer,parameter                    :: P2_PDM         = 6
   integer,parameter                    :: SPLMAX13       =13
   integer,parameter                    :: Dirichlet      = 0 !! boundary condition type for diffusion scheme
   integer,parameter                    :: Neumann        = 1
   integer,parameter                    :: flux           = 1 !! boundary condition type for advection schemes
   integer,parameter                    :: value          = 2
   integer,parameter                    :: oneSided       = 3
   integer,parameter                    :: zeroDivergence = 4


   end module util

! Copyright by the GOTM-team under the GNU Public License - www.gnu.org
