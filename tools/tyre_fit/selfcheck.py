"""Self-check of mx5t1.py against the MX5-T1 construction rules (tyres.md §4.4) for both base tyres.

Run from the repo root:  python -I tools/tyre_fit/selfcheck.py
Checks: peak of each pure curve sits at the target slip with value mu*F_N (0.5 %), slope at 0 equals K,
E < 1 (single peak), |F| <= max(mu_x, mu_y) F_N on a combined grid. A leaning tyre: force without slip and
at the peak as PHYSICS_MODEL §7.20.4 says. Exit code 1 on any failure.
These mirror T-TY-01/03/07 so the Python oracle can be trusted for plots and fits.
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mx5t1  # noqa: E402

DBS = {
    "Cup (mx5_cup_2026)": "config/vehicle/mx5_cup_2026.json",
    "Road ND2 Club": "config/vehicle/validation/nd2_road_club_6mt.json",
}

fails = 0
for label, path in DBS.items():
    p = mx5t1.load_db(path, label)
    for mult in (0.5, 1.0, 1.5, 2.0):
        fn = mult * p.fz0
        k = mx5t1.coefficients(p, mx5t1.clamp_load(p, fn))
        if not (k["ex"] < 1 and k["ey"] < 1):
            print(f"FAIL {label} {mult}x: E >= 1 ({k['ex']:.3f}, {k['ey']:.3f})"); fails += 1
        fnc = mx5t1.clamp_load(p, fn)
        a = np.linspace(1e-4, 0.6, 60001)
        fy = mx5t1.pure_fy(p, fn, a)
        i = int(np.argmax(fy))
        ok_y = abs(fy[i] / (k["mu_y"] * fnc) - 1) < 5e-3 and abs(a[i] / p.alpha_m - 1) < 5e-3
        s = np.linspace(1e-5, 0.6, 60001)
        fx = mx5t1.pure_fx(p, fn, s)
        j = int(np.argmax(fx))
        ok_x = abs(fx[j] / (k["mu_x"] * fnc) - 1) < 5e-3 and abs(s[j] / p.kappa_m - 1) < 5e-3
        slope = (mx5t1.pure_fx(p, fn, 1e-7) / 1e-7) / k["kx"]
        ok_s = abs(slope - 1) < 1e-3
        if not (ok_y and ok_x and ok_s):
            print(f"FAIL {label} {mult}x: peak_y {ok_y} peak_x {ok_x} slope {ok_s}"); fails += 1
    worst = 0.0
    fn = p.fz0
    mux, muy = mx5t1.peak_mu(p, fn)
    for kap in np.linspace(-1, 1, 81):
        for al in np.linspace(-0.5, 0.5, 81):
            fx, fy, _ = mx5t1.combined(p, fn, kap, math.tan(al))
            worst = max(worst, math.hypot(fx, fy) / (max(mux, muy) * fn))
    if worst > 1 + 1e-9:
        print(f"FAIL {label}: envelope {worst:.6f}"); fails += 1
    lean = math.sin(math.radians(3.0))  # top to the right: pulls to the right (-)
    fn, k = p.fz0, mx5t1.coefficients(p, p.fz0, lean)
    at_zero = mx5t1.combined(p, fn, 0.0, 0.0, lean)[1] / (-p.c_gamma * lean * fn) if p.c_gamma else 1.0
    most = -min(mx5t1.pure_fy(p, fn, -a, lean)) / (k["mu_y"] * fn + p.at_peak * p.c_gamma * lean * fn)
    if abs(at_zero - 1) > 2e-2 or abs(most - 1) > 1e-6:
        print(f"FAIL {label}: camber, without slip x{at_zero:.4f}, at the peak x{most:.6f}"); fails += 1
    print(f"{label}: checks done, worst |F|/(mu F_N) = {worst:.6f}")

print("SELFCHECK", "FAILED" if fails else "PASSED", f"({fails} failures)")
sys.exit(1 if fails else 0)
