"""What vehicle-level evidence can and cannot say about MX5-T1 friction targets (report §5).

Run from the repo root:  python -I tools/tyre_fit/vehicle_bounds.py
Writes docs/phase2/Tyre_Validation_Graphs/10_vehicle_level_constraints.png and prints the bounds.

Method (quasi-static, deliberately simple; it is a BOUND, not a fit):
* Skidpad: steady state, flat road, no aero. Each axle must supply its share of m*a_y. Lateral load
  transfer m*a_y*h/t is split between axles by the lateral load transfer distribution (LLTD), which the
  sim gets from springs/ARBs/roll centres and which is ESTIMATED/ASSUMED; it is swept here. Both tyres of an
  axle are taken at their own peak at the same time (an upper bound on what a real car reaches), camber 0.
  So a measured a_y gives a LOWER bound on mu_y0 for each load sensitivity p_y.
* 60-0 stop: constant deceleration, ideal brake balance, longitudinal transfer m*a*h/L, all four tyres at
  peak mu_x times an ABS/driver efficiency eta (UNKNOWN; swept 0.85-1.0, not a value). No aero, no rolling
  resistance (both help slightly, so again a lower bound on mu_x0).
Inputs come from the road ND2 DB (mass, CG height, tracks, wheelbase, split: tags as in the DB) and the
published RR-059 figures (0.95 g average lateral, 112 ft 60-0). Nothing here is written back to any DB.
"""
import json
import math
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mx5t1  # noqa: E402

ROAD_DB = "config/vehicle/validation/nd2_road_club_6mt.json"
OUT = os.path.join(os.getcwd(), "docs", "phase2", "Tyre_Validation_Graphs")
G = 9.80665
IN, LB = 0.0254, 0.45359237
BLUE, ORANGE, AQUA = "#257de0", "#f47230", "#00b894"
TEXT, TEXT2, GRID = "#191919", "#666666", "#e6e6e6"
plt.rcParams.update({
    "font.size": 9, "axes.edgecolor": TEXT2, "axes.labelcolor": TEXT, "xtick.color": TEXT2,
    "ytick.color": TEXT2, "axes.grid": True, "grid.color": GRID, "grid.linewidth": 0.8,
    "axes.spines.top": False, "axes.spines.right": False, "lines.linewidth": 2.0,
})

AY_PUBLISHED = 0.95  # g, RR-059 (MotorTrend "average lateral"), PUBLISHED-INCOMPLETE
STOP_FT, V0_MPH = 112.0, 60.0  # RR-059


def road_car():
    d = json.load(open(ROAD_DB, encoding="utf-8"))["parameters"]["dimensions_mass"]
    v = lambda k: d[k]["value"]
    return dict(m=v("sim_total_mass") * LB, h=v("cg_height") * IN, tf=v("track_front_max") * IN,
                tr=v("track_rear_max") * IN, L=v("wheelbase_max") * IN, wf=v("front_weight_fraction_road"))


def mu_lin(mu0, p, fz, fz0):
    return mu0 * (1.0 + p * (fz - fz0) / fz0)


def max_ay(car, mu0, p, fz0, lltd):
    """Largest a_y [m/s^2] both axles can hold (bisection)."""
    m, h = car["m"], car["h"]

    def ok(ay):
        for share, t, wfrac in ((lltd, car["tf"], car["wf"]), (1 - lltd, car["tr"], 1 - car["wf"])):
            fz = m * G * wfrac / 2
            dfz = share * m * ay * h / t
            fo, fi = fz + dfz, max(fz - dfz, 0.0)
            cap = mu_lin(mu0, p, fo, fz0) * fo + mu_lin(mu0, p, fi, fz0) * fi
            if cap < m * wfrac * ay:
                return False
        return True

    lo, hi = 0.0, 3.0 * G
    for _ in range(60):
        mid = 0.5 * (lo + hi)
        lo, hi = (mid, hi) if ok(mid) else (lo, mid)
    return lo


def max_ax(car, mu0, p, fz0, eta):
    """Fixed point a = eta * sum(mu(Fz_i) Fz_i)/m with longitudinal transfer."""
    m, h, L = car["m"], car["h"], car["L"]
    a = G
    for _ in range(200):
        dfz = m * a * h / L / 2
        ff, fr = m * G * car["wf"] / 2 + dfz, m * G * (1 - car["wf"]) / 2 - dfz
        a = eta * 2 * (mu_lin(mu0, p, ff, fz0) * ff + mu_lin(mu0, p, max(fr, 0), fz0) * max(fr, 0)) / m
    return a


def solve_mu0(fun, target, lo=0.5, hi=2.0):
    for _ in range(60):
        mid = 0.5 * (lo + hi)
        lo, hi = (mid, hi) if fun(mid) < target else (lo, mid)
    return 0.5 * (lo + hi)


def main():
    os.makedirs(OUT, exist_ok=True)
    car = road_car()
    tyre = mx5t1.load_db(ROAD_DB)
    fz0 = tyre.fz0
    ps = np.linspace(-0.25, 0.0, 26)
    v0 = V0_MPH * 0.44704
    d = STOP_FT * 0.3048
    ax_pub = v0 * v0 / (2 * d)
    print(f"Road car: m {car['m']:.1f} kg, h {car['h']:.3f} m, L {car['L']:.3f} m, wf {car['wf']}, F_z0 {fz0:.0f} N")
    print(f"Published 60-0 {STOP_FT} ft -> mean decel {ax_pub:.2f} m/s^2 = {ax_pub/G:.3f} g (no rollout/reaction correction)")

    fig, axes = plt.subplots(1, 2, figsize=(11, 4.3))
    for lltd, col in ((0.55, "#9cc3f0"), (0.60, "#257de0"), (0.65, "#164f92")):
        need = [solve_mu0(lambda mu: max_ay(car, mu, p, fz0, lltd), AY_PUBLISHED * G) for p in ps]
        axes[0].plot(ps, need, color=col)
        axes[0].annotate(f"LLTD front {lltd:.2f}", (ps[0], need[0]), xytext=(-4, 0), textcoords="offset points",
                         fontsize=8, color=TEXT, va="center", ha="right")
        print(f"skidpad 0.95 g, LLTD {lltd}: mu_y0 >= {need[-1]:.3f} (p=0) ... {need[0]:.3f} (p=-0.25);"
              f" at p=-0.1: {np.interp(-0.1, ps, need):.3f}")
    axes[0].axhline(tyre.mu_y0, color=TEXT2, ls=":", lw=1)
    axes[0].text(-0.12, tyre.mu_y0 + 0.004, f"DB μ_y0 = {tyre.mu_y0:.3f} (ADR-037 fit, p = {tyre.p_muy:.3f})", fontsize=7.5, color=TEXT2)
    axes[0].set_xlabel("load sensitivity p_μy (–)")
    axes[0].set_ylabel(f"minimum μ_y0 at F_z0 = {tyre.fz0:.0f} N")
    axes[0].set_title("Skidpad 0.95 g (RR-059): lower bound on μ_y0", loc="left", color=TEXT)
    axes[0].set_xlim(-0.36, 0.005)

    for eta, col in ((1.0, "#9cc3f0"), (0.95, "#5f9fe8"), (0.90, "#257de0"), (0.85, "#164f92")):
        need = [solve_mu0(lambda mu: max_ax(car, mu, p, fz0, eta), ax_pub) for p in ps]
        axes[1].plot(ps, need, color=col)
        axes[1].annotate(f"η = {eta:.2f}", (ps[0], need[0]), xytext=(-4, 0), textcoords="offset points",
                         fontsize=8, color=TEXT, va="center", ha="right")
        print(f"60-0 112 ft, eta {eta}: mu_x0 >= {need[-1]:.3f} (p=0) ... {need[0]:.3f} (p=-0.25)")
    axes[1].axhline(tyre.mu_x0, color=TEXT2, ls=":", lw=1)
    axes[1].text(-0.12, tyre.mu_x0 + 0.004, f"DB μ_x0 = {tyre.mu_x0:.3f} (ADR-037 fit, p = {tyre.p_mux:.3f})", fontsize=7.5, color=TEXT2)
    axes[1].set_xlabel("load sensitivity p_μx (–)")
    axes[1].set_ylabel(f"minimum μ_x0 at F_z0 = {tyre.fz0:.0f} N")
    axes[1].set_title(f"60–0 mph in 112 ft ({ax_pub/G:.2f} g mean): bound on μ_x0", loc="left", color=TEXT)
    axes[1].set_xlim(-0.36, 0.005)
    fig.text(0.01, 0.005, "Quasi-static bounds on the road ND2 DB (mass/CG/LLTD tags as in DB; LLTD and ABS efficiency η swept, "
             "not known). A vehicle number constrains a curve in (μ0, p), never a point.", fontsize=7, color=TEXT2)
    fig.tight_layout(rect=(0, 0.04, 1, 1))
    fig.savefig(os.path.join(OUT, "10_vehicle_level_constraints.png"), dpi=130)
    print("wrote 10_vehicle_level_constraints.png")


if __name__ == "__main__":
    main()
