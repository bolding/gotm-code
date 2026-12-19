"""gotm.turbulence: the turbulence closure for many columns (host model use)."""

import json
import subprocess
import sys
from pathlib import Path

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
    points outside the mask are not touched. nx > 32 crosses a copy block."""
    ny, nx = 3, 37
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
        names = tm.state_names
        ref = {k: getattr(tm, k).copy() for k in names}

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
    state = {k: np.full((NLEV + 1, ny, nx), -1.0) for k in names}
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


# Every closure: only the arrays in state_names carry information from one step to
# the next. Each column is run alone (the reference: nothing is shared), then all
# together, as columns and as a 3D grid, with the shared work set overwritten by NaN
# before every column's step. Each configuration runs in its own process (an invalid
# one would stop it).
_S, _F = {"turb_method": "second_order"}, {"turb_method": "first_order"}
CLOSURES = [
    _S,
    {**_S, "scnd": {"method": "quasi_eq"}},
    {**_S, "scnd": {"method": "quasi_eq_h15"}},
    {**_S, "scnd": {"kb_method": "prognostic"}},
    {**_S, "len_scale_method": "omega"},
    {**_S, "len_scale_method": "gls"},
    {**_S, "tke_method": "Mellor_Yamada", "len_scale_method": "Mellor_Yamada"},
    {**_S, "tke_method": "local_eq", "len_scale_method": "Blackadar"},
    {**_S, "iw": {"method": "Mellor"}},
    {**_S, "iw": {"method": "Large"}},
    *({**_F, "stab_method": m} for m in ("constant", "Munk_Anderson", "Schumann_Gerz", "ICON")),
    *({**_F, "tke_method": t, "len_scale_method": m} for t in ("local_eq", "tke")
      for m in ("parabolic", "triangular", "Xing_Davies", "Robert_Ouellet", "Blackadar", "Bougeault_Andre")),
    *({**_F, "len_scale_method": m} for m in ("dissipation", "omega", "gls")),
    {**_F, "tke_method": "Mellor_Yamada", "len_scale_method": "Mellor_Yamada"},
    {"turb_method": "no_model"},
    # review 114 (turb-15): paths no test ran
    {**_S, "len_scale_method": "gls", "generic": {"compute_param": True}},
    {**_S, "len_scale_method": "omega", "bc": {"ubc_type": "tke_injection"}},
    {**_F, "stab_method": "ICON", "turb_param": {"compute_c3": False}},
]


def closure_check(config: dict, yaml_path: str):
    import yaml
    Path(yaml_path).write_text(yaml.safe_dump({"turbulence": config}, default_flow_style=False))
    nlev, ny, nx, nsteps = 30, 2, 3, 300
    nc = ny * nx
    z = np.linspace(0, 1, nlev + 1)
    scale = np.linspace(0.3, 3, nc)
    h = np.full((nc, nlev + 1), 20.0 / nlev)
    h[:, 0] = 0.0
    NN = np.outer(scale, 1e-5 * np.sin(6 * z))
    NN[1] = -NN[1]
    SS = np.outer(scale, 1e-4 * (1 + z)) + 1e-6 * np.random.default_rng(1).random((nc, nlev + 1))
    xP = np.outer(scale, 1e-7 * z)
    col = dict(h=h, D=np.full(nc, 20.0), u_taus=0.01 * scale, u_taub=0.005 * scale, z0s=np.full(nc, 0.02),
               z0b=np.full(nc, 0.001), NN=NN, SS=SS)
    ref = {}
    for c in range(nc):
        with Turbulence(nlev, 1, yaml_path) as tm:
            for _ in range(nsteps):
                tm.step(DT, **{k: v[c:c + 1] for k, v in col.items()}, xP=xP[c:c + 1])
            names = tm.state_names
            for n in names:
                ref.setdefault(n, []).append(getattr(tm, n)[0].copy())
    with Turbulence(nlev, nc, yaml_path) as tm:
        tm._poison()
        for _ in range(nsteps):
            tm.step(DT, **col, xP=xP)
        for n in names:
            assert np.array_equal(getattr(tm, n), np.array(ref[n])), f"columns: {n}"
    to3d = lambda v: np.ascontiguousarray(v.T.reshape(-1, ny, nx))
    f3 = {k: v.reshape(ny, nx) if v.ndim == 1 else to3d(v[:, 1:] if k == "h" else v) for k, v in col.items()}
    with Turbulence3D(nlev, np.ones((ny, nx)), yaml_path) as tm:
        tm._poison()
        state = {n: np.empty((nlev + 1, ny, nx)) for n in tm.state_names}
        tm.fill_initial(**state)
        for _ in range(nsteps):
            tm.step(DT, **f3, **state, xP=to3d(xP))
        for n in names:
            assert np.array_equal(state[n].reshape(nlev + 1, -1).T, np.array(ref[n])), f"3D: {n}"

    # Columns with fewer layers (kbot > 0) in one (nlev+1, 1, nc) grid, as an
    # ensemble: each equals the column alone with nlev - kbot layers
    # (nlev - 2: one unknown in the tridiagonal systems; nlev - 1 and more: no column)
    kbot = np.array([0, 1, nlev // 2, nlev - 2, nlev - 1, nlev + 3])[:nc]
    short = []
    for c in range(nc):
        nk = nlev - kbot[c]
        if nk < 2:
            short.append(None)
            continue
        hc = np.full((1, nk + 1), 20.0 / nlev)
        hc[:, 0] = 0.0
        with Turbulence(nk, 1, yaml_path) as tm:
            for _ in range(nsteps):
                tm.step(DT, hc, np.full(1, nk * 20.0 / nlev), col["u_taus"][c:c + 1], col["u_taub"][c:c + 1],
                        col["z0s"][c:c + 1], col["z0b"][c:c + 1], NN[c:c + 1, :nk + 1], SS[c:c + 1, :nk + 1],
                        xP=xP[c:c + 1, :nk + 1])
            short.append({n: getattr(tm, n)[0].copy() for n in names})
    ens = lambda v: np.ascontiguousarray(v.T[:, np.newaxis, :])  # (nlev+1, 1, nc)
    f3 = {k: v[np.newaxis, :] for k, v in col.items() if v.ndim == 1}
    f3["D"] = np.maximum(nlev - kbot, 0)[np.newaxis, :] * 20.0 / nlev
    f3["h"] = np.full((nlev, 1, nc), 20.0 / nlev)
    # the column's interfaces kbot..nlev get the column's own profiles 0..nk
    NN3, SS3, xP3 = (np.full((nlev + 1, 1, nc), np.nan) for _ in range(3))
    for c in range(nc):
        nk = max(nlev - kbot[c], 0)
        if nk >= 2:
            NN3[kbot[c]:, 0, c], SS3[kbot[c]:, 0, c], xP3[kbot[c]:, 0, c] = NN[c, :nk + 1], SS[c, :nk + 1], xP[c, :nk + 1]
            f3["h"][:kbot[c], 0, c] = np.nan  # layers below the column are not used
    with Turbulence3D(nlev, np.ones((1, nc)), yaml_path, kbot=kbot[np.newaxis, :]) as tm:
        assert tm.ncols == sum(s is not None for s in short)
        tm._poison()
        state = {n: np.empty((nlev + 1, 1, nc)) for n in tm.state_names}
        tm.fill_initial(**state)
        for n in state:
            for c in range(nc):
                state[n][:kbot[c], 0, c] = -1.0
            state[n][:, 0, kbot > nlev - 2] = -2.0
        for _ in range(nsteps):
            tm.step(DT, **f3, NN=NN3, SS=SS3, **state, xP=xP3)
        for n in names:
            for c in range(nc):
                if short[c] is None:
                    assert np.all(state[n][:, 0, c] == -2.0), f"no column (kbot={kbot[c]}): {n}"
                    continue
                assert np.array_equal(state[n][kbot[c]:, 0, c], short[c][n]), f"kbot={kbot[c]}: {n}"
                assert np.all(state[n][:kbot[c], 0, c] == -1.0), f"below kbot={kbot[c]}: {n}"


@pytest.mark.parametrize("config", CLOSURES, ids=lambda c: json.dumps(c, separators=(",", ":")))
def test_state_is_complete(config, tmp_path):
    code = ("import json, sys; sys.path.insert(0, sys.argv[3]); import test_turbulence as t; "
            "t.closure_check(json.loads(sys.argv[1]), sys.argv[2])")
    r = subprocess.run([sys.executable, "-c", code, json.dumps(config), str(tmp_path / "t.yaml"),
                        str(Path(__file__).parent)], capture_output=True, text=True)
    assert r.returncode == 0, r.stdout + r.stderr


def test_kbot_is_checked():
    with pytest.raises(ValueError):
        Turbulence3D(NLEV, np.ones((2, 2)), kbot=np.zeros((2, 3)))
    with pytest.raises(ValueError):
        Turbulence3D(NLEV, np.ones((2, 2)), kbot=-np.ones((2, 2)))


def test_new_model_finishes_the_previous_one():
    first = Turbulence3D(NLEV, np.ones((2, 2)))
    second = Turbulence3D(NLEV, np.ones((3, 3)))  # no finish() of the first
    with pytest.raises(RuntimeError):
        first.initial_profile("tke")
    assert second.initial_profile("tke").shape == (NLEV + 1,)
    second.finish()
