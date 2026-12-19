#!/usr/bin/env python
"""Plot the density of the three equations of state against salinity, at 10 degC.

The data come from the unit test test_eqstate (tests/test_eqstate.F90), which writes
eqstate.dat in the directory it runs in:

    cmake --build build --target gotm_tests
    cd build/tests && ./test_eqstate && python ../../scripts/python/plot_eqstate.py
"""

import sys

import matplotlib.pyplot as plt
import numpy as np

fname = sys.argv[1] if len(sys.argv) > 1 else "eqstate.dat"
data = np.loadtxt(fname)
for col, label in enumerate(("TEOS-10", "linear (TEOS-10 at S=35, T=10)", "linear (custom)"), start=1):
    plt.plot(data[:, 0], data[:, col], label=label)
plt.xlabel("Salinity")
plt.ylabel("Density - 1000 (kg/m3)")
plt.title("Density as function of salinity at 10 degC")
plt.legend()
plt.savefig("rho_t=10.png")
plt.show()
