"""Graphs of the CURRENT MX5-T1 tyre model for both base tyres (P2 §6.3 graph list).

Run from the repo root:  python -I tools/tyre_fit/plot_current.py
Writes PNGs to docs/phase2/Tyre_Validation_Graphs/ and a CSV of the numbers behind them.

Every curve here is the model with the DB values as they stand (road mu fitted, Cup mu chained, ADR-037; shape targets ASSUMED;
ADR-027). These are NOT validation plots against data: there is no measured data for either tyre.
Temperature and pressure are not inputs of MX5-T1 v1; those graphs show that honestly (flat lines).
"""
import csv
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

ROOT = os.getcwd()
OUT = os.path.join(ROOT, "docs", "phase2", "Tyre_Validation_Graphs")
CUP_DB = "config/vehicle/mx5_cup_2026.json"
ROAD_DB = "config/vehicle/validation/nd2_road_club_6mt.json"
GARAGE = "config/garage/components/tyres"

# Palette: validated default categorical slots (dataviz palette.md), sequential blue ramp for load.
BLUE, ORANGE, AQUA, YELLOW = "#257de0", "#f47230", "#00b894", "#f2a600"
LOAD_RAMP = ["#9cc3f0", "#5f9fe8", "#257de0", "#164f92"]
TEXT, TEXT2, GRID = "#191919", "#666666", "#e6e6e6"
STAMP = ("MX5-T1 as in the DB on 2026-12-24 (ADR-037): road mu fitted to RR-059 (ESTIMATED); Cup mu = road x 1.136 chain "
         "(ESTIMATED low, not calibrated); shape parameters ASSUMED. Not validated.")
LOADS = [1500.0, 2750.0, 4000.0, 5500.0]  # N; spans inside-wheel to loaded outside-wheel corner loads

plt.rcParams.update({
    "font.size": 9, "axes.edgecolor": TEXT2, "axes.labelcolor": TEXT, "xtick.color": TEXT2,
    "ytick.color": TEXT2, "axes.grid": True, "grid.color": GRID, "grid.linewidth": 0.8,
    "axes.spines.top": False, "axes.spines.right": False, "lines.linewidth": 2.0,
})

rows = []  # (graph, tyre, x_name, x, y_name, y)


def stamp(fig):
    fig.text(0.01, 0.005, STAMP, fontsize=7, color=TEXT2, ha="left", va="bottom")


def save(fig, name):
    stamp(fig)
    fig.savefig(os.path.join(OUT, name), dpi=130)
    plt.close(fig)
    print("wrote", name)


def label_end(ax, x, y, text, color=TEXT):
    ax.annotate(text, (x, y), xytext=(4, 0), textcoords="offset points", fontsize=8, color=color, va="center")


def g_fy(cup, road):
    fig, axes = plt.subplots(1, 2, figsize=(10, 4), sharey=True)
    a = np.radians(np.linspace(0, 20, 401))
    for ax, p in zip(axes, (cup, road)):
        for fn, col in zip(LOADS, LOAD_RAMP):
            fy = mx5t1.pure_fy(p, fn, a)
            clamp = " (clamped)" if fn > p.fz_clamp else ""
            ax.plot(np.degrees(a), fy / 1000, color=col)
            label_end(ax, 20, fy[-1] / 1000, f"{fn/1000:.2f} kN{clamp}")
            rows.extend(("Fy_vs_alpha", p.name, "alpha_deg", float(x), f"Fy_N@{fn:.0f}", float(y))
                        for x, y in zip(np.degrees(a[::20]), fy[::20]))
        ax.set_title(p.name, color=TEXT, loc="left")
        ax.set_xlabel("slip angle α (deg)")
        ax.set_xlim(0, 24)
    axes[0].set_ylabel("lateral force F_y (kN)")
    fig.suptitle("Pure lateral force vs slip angle at four vertical loads (κ = 0, γ = 0)", x=0.01, ha="left", color=TEXT)
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    save(fig, "01_Fy_vs_slip_angle.png")


def g_fx(cup, road):
    fig, axes = plt.subplots(1, 2, figsize=(10, 4), sharey=True)
    k = np.linspace(0, 1.0, 501)
    for ax, p in zip(axes, (cup, road)):
        for fn, col in zip(LOADS, LOAD_RAMP):
            fx = mx5t1.pure_fx(p, fn, k)
            ax.plot(k, fx / 1000, color=col)
            label_end(ax, 1.0, fx[-1] / 1000, f"{fn/1000:.2f} kN")
            rows.extend(("Fx_vs_kappa", p.name, "kappa", float(x), f"Fx_N@{fn:.0f}", float(y))
                        for x, y in zip(k[::25], fx[::25]))
        ax.set_title(p.name, color=TEXT, loc="left")
        ax.set_xlabel("slip ratio κ (–), 1 = locked")
        ax.set_xlim(0, 1.18)
    axes[0].set_ylabel("longitudinal force F_x (kN)")
    fig.suptitle("Pure longitudinal force vs slip ratio at four vertical loads (α = 0)", x=0.01, ha="left", color=TEXT)
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    save(fig, "02_Fx_vs_slip_ratio.png")


def g_load(cup, road):
    fig, axes = plt.subplots(1, 2, figsize=(10, 4))
    fn = np.linspace(250, 7500, 300)
    for p, col in ((cup, BLUE), (road, ORANGE)):
        mu = np.array([mx5t1.peak_mu(p, f)[1] for f in fn])
        fpk = mu * np.minimum(fn, p.fz_clamp)
        axes[0].plot(fn / 1000, mu, color=col)
        axes[1].plot(fn / 1000, fpk / 1000, color=col)
        label_end(axes[0], fn[-1] / 1000, mu[-1], p.name)
        label_end(axes[1], fn[-1] / 1000, fpk[-1] / 1000, p.name)
        axes[0].axvline(p.fz0 / 1000, color=col, lw=0.8, ls=":")
        rows.extend(("mu_vs_load", p.name, "Fz_N", float(x), "mu_y_peak", float(y)) for x, y in zip(fn[::10], mu[::10]))
    axes[0].set_xlabel("vertical load F_z (kN)"); axes[0].set_ylabel("peak μ_y (= peak μ_x here)")
    axes[0].set_title("Peak friction coefficient vs load (dotted: each DB's F_z0)", loc="left", color=TEXT)
    axes[1].set_xlabel("vertical load F_z (kN)"); axes[1].set_ylabel("peak lateral force (kN)")
    axes[1].set_title("Peak force vs load (Cup flat above its 5850 N clamp)", loc="left", color=TEXT)
    for ax in axes:
        ax.set_xlim(0, 9.8)
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    save(fig, "03_grip_vs_vertical_load.png")


def g_combined(cup):
    fn = cup.fz0
    fig, ax = plt.subplots(figsize=(8, 5.6))
    alphas = [1, 2, 4, 6, 10]
    for adeg, col in zip(alphas, ["#c6dcf6", "#9cc3f0", "#5f9fe8", "#257de0", "#164f92"]):
        ks = np.linspace(-1, 1, 401)
        pts = np.array([mx5t1.combined(cup, fn, kk, math.tan(math.radians(adeg)))[:2] for kk in ks])
        ax.plot(pts[:, 0] / 1000, pts[:, 1] / 1000, color=col, label=f"constant α = {adeg}°, κ swept −1…1")
        rows.extend(("combined_const_alpha", cup.name, f"Fx_N@alpha{adeg}", float(x), "Fy_N", float(y)) for x, y in pts[::20])
    for i, kap in enumerate([0.02, 0.05, 0.1, 0.3]):
        al = np.radians(np.linspace(0, 20, 300))
        pts = np.array([mx5t1.combined(cup, fn, kap, math.tan(a))[:2] for a in al])
        ax.plot(pts[:, 0] / 1000, pts[:, 1] / 1000, color=ORANGE, lw=1.2, ls="--",
                label="constant κ = 0.02, 0.05, 0.1, 0.3; α swept 0…20°" if i == 0 else None)
    th = np.linspace(0, 2 * math.pi, 400)
    mux, muy = mx5t1.peak_mu(cup, fn)
    ax.plot(mux * fn * np.cos(th) / 1000, muy * fn * np.sin(th) / 1000, color=TEXT2, lw=1, ls=":", label="μ·F_z friction circle")
    ax.legend(loc="upper center", fontsize=7, frameon=False, bbox_to_anchor=(0.5, -0.12), ncol=2)
    ax.set_xlabel("F_x (kN)  (– braking, + driving)"); ax.set_ylabel("F_y (kN)")
    ax.set_title(f"Combined slip, Cup tyre at F_z0 = {fn:.0f} N", loc="left", color=TEXT, fontsize=9)
    ax.set_ylim(-0.3, 3.2)
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    save(fig, "04_combined_slip_envelope.png")


def g_flat(cup, road, name, xlabel, x, bands, title, note):
    fig, ax = plt.subplots(figsize=(7.5, 3.8))
    for p, col in ((cup, BLUE), (road, ORANGE)):
        mu = mx5t1.peak_mu(p, p.fz0)[1]
        ax.plot(x, np.full_like(x, mu), color=col, lw=2.0 if col == BLUE else 1.4, ls="-" if col == BLUE else "--")
        rows.extend((name, p.name, xlabel, float(v), "mu_y_peak", float(mu)) for v in x[::max(1, len(x) // 10)])
    label_end(ax, x[-1], mx5t1.peak_mu(cup, cup.fz0)[1], "Cup (solid) and road (dashed):\nidentical, μ_y0 = 1.00")
    for lo, hi, txt in bands:
        ax.axvspan(lo, hi, color=GRID, alpha=0.9, lw=0)
        ax.text((lo + hi) / 2, 0.62, txt, fontsize=7, color=TEXT2, ha="center", va="bottom")
    ax.set_ylim(0.6, 1.2); ax.set_xlim(x[0], x[-1] + (x[-1] - x[0]) * 0.32)
    ax.set_xlabel(xlabel); ax.set_ylabel("peak μ_y at F_z0")
    ax.set_title(title, loc="left", color=TEXT)
    ax.text(0.01, 0.97, note, transform=ax.transAxes, fontsize=8, color=TEXT, va="top")
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    save(fig, name)


def g_camber(cup):
    fig, ax = plt.subplots(figsize=(7.5, 3.8))
    a = np.radians(np.linspace(0, 15, 301))
    for gdeg, col, ls in ((0, BLUE, "-"), (-2.8, ORANGE, "--"), (-3.8, AQUA, ":")):
        fy = np.array([mx5t1.combined(cup, cup.fz0, 0.0, math.tan(x), math.radians(gdeg))[1] for x in a])
        ax.plot(np.degrees(a), fy / 1000, color=col, ls=ls)
    label_end(ax, 15, fy[-1] / 1000, "γ = 0, −2.8°, −3.8°\n(identical)")
    ax.set_xlim(0, 19); ax.set_xlabel("slip angle α (deg)"); ax.set_ylabel("F_y (kN)")
    ax.set_title("Camber: F_y at γ = 0, −2.8° (front limit) and −3.8° (rear limit), Cup tyre at F_z0",
                 loc="left", color=TEXT)
    ax.text(0.01, 0.97, "camber_stiffness = camber_mu_loss = 0 (ASSUMED): the three curves coincide.\n"
            "Michelin's camber/stint table (RR-004) shows camber matters to the real tyre.",
            transform=ax.transAxes, fontsize=8, color=TEXT, va="bottom", position=(0.3, 0.08))
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    save(fig, "07_camber_sensitivity.png")


def g_transient(cup):
    """First-order relaxation used by the sim (tyres.md §4.7): dq'/dt = (|V_x|/sigma)(q - q'). Step in q at V_x."""
    fig, ax = plt.subplots(figsize=(7.5, 3.8))
    sig = 0.30  # DB relaxation_length_lat, both tyres (ESTIMATED, RR-022/RR-027)
    x = np.linspace(0, 1.5, 300)
    ax.plot(x, 1 - np.exp(-x / sig), color=BLUE)
    label_end(ax, 1.5, 1 - math.exp(-1.5 / sig), "both tyres, σ = 0.30 m")
    ax.axvline(sig, color=TEXT2, lw=0.8, ls=":")
    ax.text(sig, 0.05, " 63 % after σ", fontsize=8, color=TEXT2)
    ax.set_xlim(0, 1.9); ax.set_ylim(0, 1.05)
    ax.set_xlabel("distance rolled after a slip-angle step (m)")
    ax.set_ylabel("F_y / F_y,steady (linear range)")
    ax.set_title("Transient slip response: relaxation-length lag (same σ for Cup and road)", loc="left", color=TEXT)
    ax.text(0.35, 0.35, "Racing tyres are expected to have a shorter σ\n(stiffer carcass); no data for either tyre.",
            transform=ax.transAxes, fontsize=8, color=TEXT)
    rows.extend(("transient", "both", "x_m", float(v), "Fy_frac", float(1 - math.exp(-v / sig))) for v in x[::30])
    fig.tight_layout(rect=(0, 0.03, 1, 1))
    save(fig, "08_transient_relaxation.png")


def garage_mu():
    """Absolute peak mu_y each garage tyre ends up with today, per base (GarageService 'scale' rule:
    a component with reference_base takes the value from that base's DB, x factor)."""
    dbs = {"cup_2026": mx5t1.load_db(CUP_DB), "road_nd2_club": mx5t1.load_db(ROAD_DB)}
    out = []
    for fn in sorted(os.listdir(GARAGE)):
        with open(os.path.join(GARAGE, fn), encoding="utf-8") as f:
            c = json.load(f)
        bases = c["compatible"]["bases"]
        ref = c.get("reference_base")
        f_y = next((e["value"] for e in c["effects"] if e["key"] == "tyre.mu_y_peak_nominal"), None)
        for b in bases:
            src = dbs[ref] if ref else dbs[b]
            mu = src.mu_y0 * (f_y if f_y is not None else 1.0)
            out.append((c["name"], b, mu, ref or b))
    return out


def g_ladder():
    data = garage_mu()
    data.sort(key=lambda r: (r[1] != "road_nd2_club", -r[2]))
    fig, ax = plt.subplots(figsize=(10, 4.2))
    y = np.arange(len(data))[::-1]
    for yi, (n, b, mu, ref) in zip(y, data):
        col = BLUE if b == "cup_2026" else ORANGE
        ax.plot([mu], [yi], "o", color=col, ms=8)
        ax.text(mu + 0.006, yi, f"{mu:.2f}  (μ from {ref} DB)", va="center", fontsize=7.5, color=TEXT)
        rows.append(("garage_ladder", n, "base", b, "mu_y0", mu))
    short = [f"[{'Cup' if d[1] == 'cup_2026' else 'Road'} base] " + d[0].split("(")[0].strip()[:44] for d in data]
    ax.set_yticks(y); ax.set_yticklabels(short, fontsize=7.5)
    mus = [d[2] for d in data]
    ax.set_xlim(min(mus) - 0.05, max(mus) + 0.12); ax.set_ylim(-0.7, len(data) - 0.3); ax.set_xlabel("absolute peak μ_y0 used by the sim")
    ax.set_title("Garage tyres: absolute peak μ_y0 by base (orange: road base, blue: Cup base)",
                 loc="left", color=TEXT)
    fig.text(0.01, 0.035, "One evidence chain rooted at the fitted OE road tyre (ADR-037 F2/P-7): each tyre has the same mu on both bases (T-TC-15).",
             fontsize=7.5, color=TEXT)
    fig.tight_layout(rect=(0, 0.06, 1, 1))
    save(fig, "09_garage_grip_ladder_today.png")


def main():
    os.makedirs(OUT, exist_ok=True)
    cup = mx5t1.load_db(CUP_DB, "Cup: Michelin 20/61-17 H")
    road = mx5t1.load_db(ROAD_DB, "Road: OE 205/45 R17")
    g_fy(cup, road)
    g_fx(cup, road)
    g_load(cup, road)
    g_combined(cup)
    g_flat(cup, road, "05_grip_vs_temperature.png", "tread temperature (°C)", np.linspace(10, 120, 111), [],
           "Grip vs temperature", "MX5-T1 v1 has no temperature input: grip is constant (deferred, tyres.md §8; P2 §5.7).")
    g_flat(cup, road, "06_grip_vs_pressure.png", "hot inflation pressure (bar)", np.linspace(1.5, 2.8, 131),
           [(2.0, 2.5, "Michelin min-hot band\n(Cup, RR-004)")],
           "Grip vs pressure",
           "MX5-T1 v1 has no pressure input (contact_pressure only sets the trail): grip is constant (P2 §5.6).")
    g_camber(cup)
    g_transient(cup)
    g_ladder()
    with open(os.path.join(OUT, "current_model_values.csv"), "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["# " + STAMP])
        w.writerow(["graph", "tyre", "x_name", "x", "y_name", "y"])
        w.writerows(rows)
    print("wrote current_model_values.csv")


if __name__ == "__main__":
    main()
