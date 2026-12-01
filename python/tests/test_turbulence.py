"""gotm.turbulence: the turbulence closure for many columns (host model use)."""

import numpy as np
import pytest

from gotm.turbulence import Turbulence, Turbulence3D

NLEV, DT, DEPTH = 40, 60.0, 40.0


def forcing(ncols, scale):
    h = np.full((ncols, NLEV + 1), DEPTH / NLEV)
    z = np.linspace(0, 1, NLEV + 1)
    NN = np.outer(scale, 1e-5 * z)
    SS = np.outer(scale, 1e-4 * (1 + z))
    col = lambda v: np.full(ncols, v)
    return dict(h=h, D=col(DEPTH), u_taus=0.01 * scale, u_taub=0.005 * scale, z0s=col(0.02), z0b=col(0.001),
                NN=NN, SS=SS)


def run(scales, nsteps=500, xP=None, mask=None):
    scales = np.asarray(scales, dtype=float)
    with Turbulence(NLEV, len(scales)) as tm:
        f = forcing(len(scales), scales)
        for _ in range(nsteps):
            tm.step(DT, **f, xP=xP, mask=mask)
        return {k: getattr(tm, k).copy() for k in ("tke", "eps", "L", "num", "nuh")}


def test_columns_are_independent():
    alone = run([1.0])
    together = run([1.0, 3.0, 0.5])
    for k in alone:
        assert np.array_equal(alone[k][0], together[k][0]), k
    assert not np.array_equal(together["tke"][0], together["tke"][1])


def test_extra_production_and_mask():
    ref = run([1.0, 1.0])
    xP = np.zeros((2, NLEV + 1))
    xP[1, :] = 1e-6
    with_xp = run([1.0, 1.0], xP=xP)
    assert np.array_equal(with_xp["tke"][0], ref["tke"][0])  # xP = 0
    assert np.all(with_xp["tke"][1, 1:-1] > ref["tke"][1, 1:-1])  # extra production raises tke
    masked = run([1.0, 1.0], mask=np.array([1, 0]))
    assert np.array_equal(masked["tke"][0], ref["tke"][0])
    initial = run([1.0, 1.0], nsteps=0)
    assert np.array_equal(masked["tke"][1], initial["tke"][1])  # masked column did not change


def test_shapes_are_checked():
    with Turbulence(NLEV, 2) as tm:
        f = forcing(2, np.ones(2))
        f["NN"] = f["NN"][:, :-1]
        with pytest.raises(ValueError):
            tm.step(DT, **f)


def test_3d_equals_columns():
    """A 3D host's grid gives the same results as the same columns in Turbulence;
    points outside the mask are not touched."""
    ny, nx = 3, 4
    mask = np.ones((ny, nx), dtype=int)
    mask[0, 0] = mask[2, 3] = 0
    scales = np.linspace(0.5, 3.0, ny * nx).reshape(ny, nx)
    xP = np.zeros((NLEV + 1, ny, nx))
    xP[:, 1, 2] = 1e-6

    wet = mask.ravel() != 0
    f = forcing(int(wet.sum()), scales.ravel()[wet])
    f["h"][:, 0] = 0.0  # Turbulence3D passes h(0) = 0 (unused)
    xP_cols = xP.reshape(NLEV + 1, -1)[:, wet].T.copy()
    with Turbulence(NLEV, int(wet.sum())) as tm:
        for _ in range(200):
            tm.step(DT, **f, xP=xP_cols)
        ref = {k: getattr(tm, k).copy() for k in ("tke", "eps", "L", "num", "nuh")}

    f3 = {}
    for k, v in f.items():  # scatter the per-column values onto the wet points
        if v.ndim == 1:
            f3[k] = np.zeros((ny, nx))
            f3[k].ravel()[wet] = v
        elif k == "h":
            f3[k] = np.ones((NLEV, ny, nx))
            f3[k].reshape(NLEV, -1)[:, wet] = v[:, 1:].T
        else:
            f3[k] = np.zeros((NLEV + 1, ny, nx))
            f3[k].reshape(NLEV + 1, -1)[:, wet] = v.T
    state = {k: np.full((NLEV + 1, ny, nx), -1.0) for k in ("tke", "eps", "L", "num", "nuh")}
    with Turbulence3D(NLEV, mask) as tm:
        tm.fill_initial(**state)
        for k in state:
            state[k][:, ~(mask != 0)] = -1.0
        for _ in range(200):
            tm.step(DT, **f3, **state, xP=xP)
    for k in state:
        assert np.array_equal(state[k].reshape(NLEV + 1, -1)[:, wet].T, ref[k]), k
        assert np.all(state[k][:, mask == 0] == -1.0), k


def test_output_goes_to_logger(caplog, capfd):
    import logging
    log = logging.getLogger("test.gotm")
    with caplog.at_level(logging.INFO, logger="test.gotm"):
        with Turbulence3D(NLEV, np.ones((2, 2)), log=log):
            pass
    assert any("init_turbulence" in r.getMessage() for r in caplog.records)
    out, err = capfd.readouterr()
    assert "init_turbulence" not in out + err
