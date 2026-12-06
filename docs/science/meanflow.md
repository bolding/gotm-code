(sec:meanflowIntro)=
# The mean flow model
## Introduction

This module contains the definitions of the most important
mean flow variables used in geophysical models. In GOTM, these
are

- the mean horizontal velocity components, \(U\) and \(V\)

- the mean potential temperature, \(\Theta\), (or the mean buoyancy, \(B\))

- the mean salinity, \(S\)

Note that in general a variable \(\phi\) describing a turbulent
field can be decomposed into a mean and a fluctuating part. In GOTM,
we use the notation

\begin{equation}
\label{decomposition}
\phi = \mean{\phi} + \phi'
\comma
\end{equation}

where \(\mean{\rule{3mm}{0mm}}\) denotes the ensemble mean and the prime
the fluctuating part. In addition, for brevity, we use the following conventions:

\begin{equation}
\label{decompositionConventions}
\begin{array}{rcl}
U      &=& \mean{u}      \quad \text{for the x-velocity}            \\
V      &=& \mean{v}      \quad \text{for the y-velocity}            \\
P      &=& \mean{p}      \quad \text{for the pressure}              \\
\Theta &=& \mean{\theta} \quad \text{for the potential temperature} \\
B      &=& \mean{b}      \quad \text{for the buoyancy}              \\
S      &=& \mean{s}      \quad \text{for the salinity}
\end{array}
\end{equation}

Note that, if not explicitly mentioned, GOTM uses the units kg, m, s,
K. Further conventions are introduced in the turbulence chapter
{ref}`sec:turbulenceIntro`. All operations on these meanflow variables
are executed and coordinated in the `meanflow` module.

(sec:meanflowIntroPhysics)=

### Physics

Due to the one-dimensional character of GOTM, the state-variables
listed above are assumed to be horizontally homogeneous, depending
only on the vertical \(z\)-coordinate. As a consequence, all
horizontal gradients have to be taken from observations, or they have
to be estimated, parameterised or neglected.

For example, the surface slopes \(\partial_x\zeta\) and
\(\partial_y\zeta\) representing the barotropic pressure-gradients may
be determined by means of local observations or results from
three-dimensional numerical models. It is also possible to prescribe a
time series of the near-bed velocity components for reconstructing the
barotropic pressure gradient, see [@Burchard99]. The
implementation of these options for the external pressure gradient is
carried out in `extpressure.F90`, described in
[[external_pressure]]. The internal pressure-gradient, which results
from horizontal density gradients, can be prescribed from observations
of horizontal gradients of \(\Theta\) and \(S\) or from three-dimensional
model results (see `intpressure.F90` in [[internal_pressure]]).
These gradients may also be used for horizontally advecting \(\Theta\)
and \(S\) (see [[temperature]] and [[salinity]]).

Another option in GOTM for parameterising the advection of \(\Theta\)
and \(S\) is to relax the model results to observations. Evidently, this
raises questions about the physical consistency of the model, but it
might help to provide a more realistic density field for studies of
turbulence dynamics. Nudging is also possible for the horizontal
velocity components. This makes sense in order to initialise inertial
oscillations from observed velocity profiles, see [[uequation]]
and [[vequation]]. In the momentum equations, advection and
horizontal diffusion terms are neglected.

In hydrostatic ocean models, the vertical velocity is calculated by
means of the continuity equation, where the horizontal gradients of
\(U\) and \(V\) are needed. Since these are not available or set to zero,
the assumption of zero vertical velocity would be consistent. In many
applications however, a non-zero vertical velocity is needed in order
to reflect the vertical adiabatic motion of e.g. a thermocline. In
GOTM, we have thus included the option of prescribing a vertical
velocity time series at one height level which might be vertically
moving. Vertical velocities at the surface and at the bottom are
prescribed according to the kinematic boundary conditions (\(w=0\) at
the bottom and \(w=\partial_t\zeta\) at the surface), and between these
locations and the prescribed vertical velocity at a certain height,
linear interpolation is applied, see `updategrid.F90` in
[[updategrid]]. This vertical velocity is then used for the
vertical advection of all prognostic quantities.

Standard relations according to the law of the wall are used for
deriving bottom boundary conditions for the momentum equations (see
`friction.F90` in [[friction]]). At the sea surface, they
have to be prescribed or calculated from meteorological observations
with the aid of bulk formulae using the simulated or observed sea
surface temperature (see [[airsea_driver]]). In `stratification.F90` described in [[stratification]], the
buoyancy,

\begin{equation}
\label{DefBuoyancy}
b = - g \frac{\rho - \rho_0}{\rho_0}
\comma
\end{equation}

with the potential density \(\rho\) and a reference density \(\rho_0\), is calculated by
means of the equation of state (TEOS-10, or the UNESCO equation of state of [@FofonoffMillard83])
or its linearised version. In
special cases, the buoyancy may also be calculated from a simple
transport equation. `stratification.F90` is also used for
calculating the Brunt-Väisälä frequency, \(N\).

The turbulent fluxes are calculated by means of various different
turbulence closure models described in great detail in the `turbulence` module, see [[turbulence]].

Furthermore, the vertical grid is also defined in the meanflow module
(see `updategrid.F90` in [[updategrid]]). Choices for the
numerical grid are so-called \(\sigma\)-coordinates with layers heights
having a fixed portion of the water depth throughout the
simulation. Equidistant and non-equidistant grids are possible.

(SectionNumericsMean)=

### Numerics

For the spatial discretisation, the water column is divided into \(N_i\)
layers of not necessarily equal thickness \(h_i\),

\begin{equation}
\label{grid}
h_i=(\gamma_i-\gamma_{i-1})D, \qquad i=1,\dots,N_i
\comma
\end{equation}

with nondimensional interfaces \(\gamma_i\) with \(\gamma_0=-1\),
\(\gamma_{i-1}< \gamma_i\) and \(\gamma_{N_i}=0\),
see [@BurchardPetersen97].

The discrete values for the mean flow quantities \(U\), \(V\), \(\Theta\),
and \(S\) represent interval means and are therefore located at the
centres of the intervals, and the turbulent quantities like \(k\), \(L\),
\(\epsilon\), \(\nu_t\), \(\nu'_t\), \(N\), \(P\), \(G\), \(c_{\mu}\), and
\(c_{\mu}'\) are positioned at the interfaces of the intervals (see
[[turbulence]]). The indexing is such, that the interface
above an interval has the same index as the interval itself. This
means that mean flow quantities range from \(i=1,..,N_i\) while
turbulent quantities range from \(i=0,..,N_i\) (see the table below).

```{note}
Figure not available yet (the GOTM 6 manual's figure is lost): Spatial organisation and indexing of the numerical grid.
```

The staggering of the grid allows for a
straight-forward discretisation of the vertical fluxes of momentum
and tracers without averaging. However, for the vertical fluxes of
e.g. \(k\) and \(\epsilon\), averaging of the eddy diffusivities is
necessary. This is only problematic for the fluxes near the surface
and the bottom, where viscosities at the boundaries have to be
considered for the averaging. These can however be derived from the
law of the wall.

```{note}
Figure not available yet (the GOTM 6 manual's figure is lost): Temporal organisation and indexing of the numerical grid. Here, a time stepping slightly more implicit than the Crank-Nicolson scheme of [@CrankNicolson47], with \(\sigma=0.6\), is shown.
```

The time stepping is equidistant, based on two time levels and not
limited by Courant numbers, because of the absence of advection and an
implicit treatment of vertical diffusion, see the table below. In
the following, the discretisation of a simple diffusion equation,

\begin{equation}
\label{simpleDiffusion}
\partder{X}{t} - \partder{}{z} \left( \nu \partder{X}{z} \right) = 0
\comma
\end{equation}

will be illustrated for Neumann-type
boundary conditions

\begin{equation}
\nu \partder{X}{z} = F_s
\qquad \mbox{for } z=\zeta,\qquad
\end{equation}

and

\begin{equation}
\nu \partder{X}{z} = F_b
\qquad \mbox{for } z=-H.\qquad
\end{equation}

The semi-implicit discretisation of \(\eqref{simpleDiffusion}\)
can then be written as

\begin{equation}\label{sigmafirst}
\displaystyle
\frac{X^{n+1}_{N_i}-X^n_{N_i}}{\Delta t}
-\frac{F_s
-\nu^n_{N_i-1}\frac{X^{n+\sigma}_{N_i}-X^{n+\sigma}_{N_i-1}}{0.5(h^{n+1}_{N_i}+h^{n+1}_{N_i-1})}}{h^{n
+1}_{N_i}}
=
\comma
\end{equation}

\begin{equation}\label{Xdiscrete}
\displaystyle
\frac{X^{n+1}_i-X^n_i}{\Delta t}
-\frac{\nu^n_i\frac{X^{n+\sigma}_{i+1}-X^{n+\sigma}_{i}}{0.5(h^{n+1}_{i+1}+h^{n+1}_i)}
-\nu^n_{i-1}\frac{X^{n+\sigma}_{i}-X^{n+\sigma}_{i-1}}{0.5(h^{n+1}_i+h^{n+1}_{i-1})}}{h^{n
+1}_i}
=0
\comma
\end{equation}

\begin{equation}\label{sigmalast}
\displaystyle
\frac{X^{n+1}_1-X^n_1}{\Delta t}
-\frac{\nu^n_1\frac{X^{n+\sigma}_{2}-X^{n+\sigma}_{1}}{0.5(h^{n+1}_{2}+h^{n+1}_1)}
-F_b}{h^{n+1}_1}
=0
\comma
\end{equation}

for \(1<i<N_i\). Here, the semi-implicit time level is defined by

\begin{equation}
X^{n+\sigma}=\sigma X^{n+1}+(1-\sigma)X^n.
\end{equation}

Thus, for \(\sigma=0\), a fully explicit, for \(\sigma=1\) a fully
implicit, and for \(\sigma=0.5\) the [@CrankNicolson47]
second-order scheme are obtained. the table below shows an
example for \(\sigma=0.6\). It should be noted that often a time
stepping is preferable which is slightly more implicit than the
[@CrankNicolson47] scheme in order to obtain
asymptotic stability. The resulting linear system of equations
([\[sigmafirst\]](#sigmafirst){reference-type="ref" reference="sigmafirst"}) – ([\[sigmalast\]](#sigmalast){reference-type="ref" reference="sigmalast"}) with tri-diagonal matrix
structure is solved by means of the simplified Gaussian elimination.

With the same strategy, a very similar system of equations can be
derived for variables located at the interfaces of the grid cells,
i.e. variables describing turbulence.
