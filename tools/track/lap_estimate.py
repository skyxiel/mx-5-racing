"""Point-mass lap-time ESTIMATE for a route of the Vale Proving Ground design.

Usage:  python -I tools/track/lap_estimate.py [route_id ...]     (default: hill_main and the other laps)

Inputs  track/design/vale_pg_v0.json (tools/track/design_vale_pg.py)
        config/vehicle/mx5_cup_2026.json (read only; ADR-019)
Output  research/track_design/vale_pg_lap_estimate.json and .png

Model (textbook quasi-steady point mass, the "speed-profile" or "GG" method):
  1. Path = road centre lines of the route (no racing line), resampled at DS_M,
     plan curvature k(s) from the lightly smoothed centre line, grade from z(s).
  2. Corner limit: v^2 |k| <= mu * g * cos(grade)   (flat road, no bank).
  3. Forward pass (accelerating): m dv/dt = min(F_engine, F_traction_rear,
     friction-circle remainder) - drag - rolling - m g sin(grade).
     F_engine = best gear at that speed: T(rpm) * overall ratio * eta / r.
  4. Backward pass (braking): friction-circle remainder on all four tyres
     + drag + rolling + gravity component.
  5. Closed lap: profile run over two laps, second lap timed (flying lap).

Ignored: load transfer, tyre load sensitivity, aero lift, gear-shift time,
driver, racing line (all make the real car slower or faster; see report).
Everything below is labelled with its source/status.
"""
import json
import sys
from pathlib import Path

import numpy as np
from scipy.ndimage import gaussian_filter1d

ROOT = Path(__file__).resolve().parents[2]
DESIGN = ROOT / "track/design/vale_pg_v0.json"
CAR = ROOT / "config/vehicle/mx5_cup_2026.json"
OUT_JSON = ROOT / "research/track_design/vale_pg_lap_estimate.json"
OUT_PNG = ROOT / "research/track_design/vale_pg_lap_estimate.png"

G = 9.81
DS_M = 2.0
LINE_SIGMA_M = 6.0      # ASSUMED: centre line smoothed a little (a driver cuts the OSM wiggles)
RHO = 1.225             # ASSUMED: ISA sea-level air density, kg/m^3
CRR = 0.012             # ASSUMED: rolling resistance coefficient (DB value is UNKNOWN)
LB = 0.45359237


def car_params():
    P = json.loads(CAR.read_text(encoding="utf-8"))["parameters"]
    v = lambda sec, k: P[sec][k]["value"]
    mass = v("dimensions_mass", "sim_total_mass") * LB          # lb -> kg (ASSUMED in DB, RR-001)
    tq = np.array(v("engine", "wot_torque_curve_below_4000") + v("engine", "wot_torque_curve_4000_7500"), float)
    ratios = np.array(v("transmission", "overall_ratios_1st_to_6th"), float)
    mesh, hyp = v("transmission", "efficiency_per_gear_mesh"), v("transmission", "efficiency_hypoid")
    eta = np.array([mesh ** 2 * hyp] * 5 + [hyp])                  # 6th direct; others: input stage + gear pair
    return {
        "mass_kg": mass, "torque_rpm_nm": tq, "ratios": ratios, "eta": eta,
        "rev_limit_rpm": v("engine", "rev_limit"), "r_wheel_m": v("tyre", "radius_effective_rolling"),
        "mu": min(v("tyre", "mu_x_peak_nominal"), v("tyre", "mu_y_peak_nominal")),
        "front_frac": v("dimensions_mass", "front_weight_fraction_cup"), "CdA": v("aero", "drag_area_CdA"),
    }


def drive_force(c, vel):
    rpm = vel[:, None] / c["r_wheel_m"] * c["ratios"][None, :] * 60 / (2 * np.pi)
    rpm_c = np.clip(rpm, c["torque_rpm_nm"][0, 0], c["rev_limit_rpm"])
    T = np.interp(rpm_c, c["torque_rpm_nm"][:, 0], c["torque_rpm_nm"][:, 1])
    F = T * c["ratios"][None, :] * c["eta"][None, :] / c["r_wheel_m"]
    F[rpm > c["rev_limit_rpm"]] = 0.0
    return F.max(axis=1)


def route_path(o, rid):
    roads = {r["id"]: r for r in o["roads"]}
    pts = []
    for road_id, sense in o["routes"][rid]["roads"]:
        p = np.array(roads[road_id]["xyz"])
        p = p if sense == "+" else p[::-1]
        pts.append(p if not pts else p[1:])
    p = np.vstack(pts)
    seg = np.hypot(*np.diff(p[:, :2], axis=0).T)
    s = np.concatenate([[0], np.cumsum(seg)])
    t = np.arange(0, s[-1], DS_M)
    q = np.column_stack([np.interp(t, s, p[:, k]) for k in range(3)])
    q[:, :2] = gaussian_filter1d(q[:, :2], LINE_SIGMA_M / DS_M, axis=0, mode="wrap")
    return q


def speed_profile(c, q):
    n = len(q)
    d1 = (np.roll(q, -1, 0) - np.roll(q, 1, 0)) / (2 * DS_M)
    d2 = (np.roll(q, -1, 0) - 2 * q + np.roll(q, 1, 0)) / DS_M ** 2
    k = (d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / np.hypot(d1[:, 0], d1[:, 1]) ** 3
    grade = gaussian_filter1d(d1[:, 2] / np.hypot(d1[:, 0], d1[:, 1]), 2, mode="wrap")
    th = np.arctan(grade)
    m, mu = c["mass_kg"], c["mu"]
    gn = G * np.cos(th)
    vmax = np.sqrt(mu * gn / np.maximum(np.abs(k), 1e-6))
    vmax = np.minimum(vmax, 80.0)
    # two laps: periodic
    K, TH, GN, VM = (np.tile(a, 2) for a in (k, th, gn, vmax))
    N = 2 * n
    v = VM.copy()
    v[0] = 0.0 if False else VM[0]
    for i in range(N - 1):                      # forward: traction / power
        vi = v[i]
        ay = vi * vi * abs(K[i])
        rem = np.sqrt(max((mu * GN[i]) ** 2 - ay ** 2, 0.0)) * m
        f_drive = min(drive_force(c, np.array([vi]))[0], mu * (1 - c["front_frac"]) * m * GN[i], rem)
        f_res = 0.5 * RHO * c["CdA"] * vi * vi + CRR * m * GN[i] + m * G * np.sin(TH[i])
        a = (f_drive - f_res) / m
        v[i + 1] = min(VM[i + 1], np.sqrt(max(vi * vi + 2 * a * DS_M, 0.0)))
    for i in range(N - 1, 0, -1):               # backward: braking
        vi = v[i]
        ay = vi * vi * abs(K[i])
        rem = np.sqrt(max((mu * GN[i]) ** 2 - ay ** 2, 0.0)) * m
        f_res = 0.5 * RHO * c["CdA"] * vi * vi + CRR * m * GN[i] + m * G * np.sin(TH[i])
        a = (rem + f_res) / m
        v[i - 1] = min(v[i - 1], np.sqrt(vi * vi + 2 * max(a, 0.0) * DS_M))
    v2 = v[n:]
    t = float(np.sum(DS_M / np.maximum(0.5 * (v2 + np.roll(v2, -1)), 0.5)))
    return v2, k, grade, t


def main(argv):
    sys.stdout.reconfigure(encoding="utf-8")
    o = json.loads(DESIGN.read_text(encoding="utf-8"))
    c = car_params()
    # Hill loop sub-routes are not timed: they close through T-junction kinks.
    rids = argv[1:] or ["hill_main", "kestrel_lap", "merlin_lap", "town_lap", "bowl_lap"]
    res = {}
    for rid in rids:
        q = route_path(o, rid)
        v, k, grade, t = speed_profile(c, q)
        res[rid] = {"name": o["routes"][rid]["name"], "length_m": round(len(q) * DS_M, 0), "lap_time_s": round(t, 1),
                    "avg_kph": round(len(q) * DS_M / t * 3.6, 1), "vmax_kph": round(float(v.max()) * 3.6, 1),
                    "vmin_kph": round(float(v.min()) * 3.6, 1), "q": q, "v": v, "grade": grade}
        m, s = divmod(t, 60)
        print(f"{rid:18s} {res[rid]['length_m']:6.0f} m  {int(m)}:{s:04.1f}  avg {res[rid]['avg_kph']:5.1f}  "
              f"max {res[rid]['vmax_kph']:5.1f}  min {res[rid]['vmin_kph']:5.1f} km/h")

    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    r = res["hill_main"] if "hill_main" in res else next(iter(res.values()))
    fig = plt.figure(figsize=(15, 9))
    ax1 = fig.add_axes([0.05, 0.08, 0.42, 0.82])
    sc = ax1.scatter(r["q"][:, 0], r["q"][:, 1], c=r["v"] * 3.6, s=4, cmap="turbo")
    ax1.plot(r["q"][0, 0], r["q"][0, 1], "k^", ms=10)
    ax1.annotate("start / finish", r["q"][0, :2], xytext=(15, 10), textcoords="offset points")
    ax1.set_aspect("equal"); ax1.grid(alpha=.3); ax1.set_xlabel("x east of bowl centre (m)"); ax1.set_ylabel("y north (m)")
    fig.colorbar(sc, ax=ax1, shrink=.6, label="estimated speed (km/h)")
    ax1.set_title(f"{r['name']}\nestimated lap {int(r['lap_time_s'] // 60)}:{r['lap_time_s'] % 60:04.1f}  "
                  f"({r['length_m'] / 1000:.2f} km, avg {r['avg_kph']} km/h)")
    ax2 = fig.add_axes([0.55, 0.55, 0.42, 0.35])
    s = np.arange(len(r["v"])) * DS_M
    ax2.plot(s, r["v"] * 3.6, "C0"); ax2.set_ylabel("speed (km/h)"); ax2.grid(alpha=.3)
    ax2.set_title("Speed along the lap (point-mass estimate)")
    ax3 = fig.add_axes([0.55, 0.12, 0.42, 0.33])
    ax3.plot(s, r["q"][:, 2], "C2"); ax3.set_ylabel("height (m OD)"); ax3.set_xlabel("distance (m)"); ax3.grid(alpha=.3)
    rows = [f"{x['name'][:34]:34s} {x['length_m'] / 1000:5.2f} km  {int(x['lap_time_s'] // 60)}:{x['lap_time_s'] % 60:04.1f}"
            for x in res.values()]
    fig.text(0.05, 0.01,
             f"ESTIMATE. Point mass, centre line, mu={c['mu']} (ASSUMED), m={c['mass_kg']:.0f} kg, CdA={c['CdA']} m² (ASSUMED), "
             f"torque curve + ratios from config/vehicle/mx5_cup_2026.json (ESTIMATED/ASSUMED), Crr={CRR}, rho={RHO} (ASSUMED).\n"
             "No load transfer, shift time, banking or racing line. © OpenStreetMap contributors (ODbL); EA LIDAR (OGL v3.0).",
             fontsize=7)
    fig.savefig(OUT_PNG, dpi=110)
    out = {k: {kk: vv for kk, vv in x.items() if kk not in ("q", "v", "grade")} for k, x in res.items()}
    out["_assumptions"] = {"mu": c["mu"], "mass_kg": round(c["mass_kg"], 1), "CdA_m2": c["CdA"], "Crr": CRR, "rho": RHO,
                           "eta": c["eta"].round(3).tolist(), "line": f"centre line smoothed sigma {LINE_SIGMA_M} m",
                           "status": "ESTIMATE — not validated; ignores load transfer, shift time, banking, racing line"}
    OUT_JSON.write_text(json.dumps(out, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT_PNG.relative_to(ROOT)} and {OUT_JSON.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
