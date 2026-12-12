---
orphan: true
---

# Northern North Sea (annual)

*Case [`nns_annual`](https://github.com/gotm-model/cases/tree/master/nns_annual), described by Lars Umlauf.*

Here the **annual simulation of the Northern Sea** at 59 deg 20' N and 1 deg
17' E during the year 1998 as discussed by
[Bolding et al. (2002)](http://www.sciencedirect.com/science/article/pii/S027843430200122X)
is
performed. For this simulation, time series of surface slopes were extrapolated
from observations during autumn 1998 based on four partial tides by means of
harmonic analysis. All necessary meteorological data are from the UK
Meteorological Office Model in a 6-hourly temporal resolution (meteo.dat). For
the period of the PROVESS campaign (Sep 7 - Nov 7, 1998, see
[Howarth et al., 2002](http://www.sciencedirect.com/science/article/pii/S1385110102001259)
;
[Bolding et al., 2002](http://www.sciencedirect.com/science/article/pii/S027843430200122X))
higher resolution data (half-hourly) from research vessels are available and
pasted in an extended meteo data file (meteonns.dat). See GOTM test case
nns_seasonal for a shorter term scenario only including the campaign period.
For calculating the resulting surface fluxes, the bulk formulae from
[Kondo (1975)](http://link.springer.com/article/10.1007/BF00232256)
are used here. For
the evolution of the vertical salinity profile, which is known to stabilise
stratification during summer months, a relaxation to results obtained with a
prognostic three-dimensional model of the North Sea (
[Pohlmann, 1996](http://www.sciencedirect.com/science/article/pii/027843439590885S)
). By
doing so, the horizontal advection, which is the dominant process for salinity
dynamics in the Northern North Sea, is parameterised.

```{figure} img/nns_annual.png
:width: 70%

Annual cycle of simulated temperature and NPZD development at the PROVESS-NNS site in the Northern North Sea. This plot was created with [plot_nns_annual.py](https://raw.githubusercontent.com/gotm-model/cases/master/nns_annual/plot_nns_annual.py).
```

The nns_annual scenario is also used as a basis for driving the
NPZD model. This is achieved by choosing fabm_calc = .true. (in gotm_fabm.nml),
and models = 'gotm_npzd' in fabm.nml.
