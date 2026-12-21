"""Plots for the Phase 2 WP-2 (KL-047) and WP-3 (braking) investigations.

1. Write the full-rate traces (PowerShell):
     $env:MX5_PHASE2_TELEMETRY = "1"; dotnet test tests/Mx5.Sim.Tests --filter "FullyQualifiedName~LowSpeedStability|FullyQualifiedName~BrakingInvestigation"
2. Plot (repo root):  python -I docs/phase2/_generators/plot_phase2_investigations.py
Inputs: telemetry/phase2/**.csv. Outputs: docs/phase2/Low_Speed_Stability_Tests/*.png, docs/phase2/Braking_Test_Results/*.png.
Static images, light surface; categorical colours in fixed order (validated default palette, dataviz skill).
"""
import csv
import glob
import json
import os

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402

S = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17", "#6a4ce2", "#ec4647"]
TXT, TXT2 = "#191919", "#666666"
plt.rcParams.update({
    "font.size": 9, "axes.edgecolor": TXT2, "axes.labelcolor": TXT, "xtick.color": TXT2, "ytick.color": TXT2,
    "axes.grid": True, "grid.color": "#e6e6e6", "grid.linewidth": 0.6, "axes.spines.top": False,
    "axes.spines.right": False, "lines.linewidth": 1.2, "legend.frameon": False, "figure.dpi": 110,
})
TEL = os.path.join("telemetry", "phase2")
KL = os.path.join("docs", "phase2", "Low_Speed_Stability_Tests")
BR = os.path.join("docs", "phase2", "Braking_Test_Results")
DT = 1.0 / 1920


def load(path):
    with open(path, newline="") as f:
        rows = [r for r in csv.reader(f) if r and not r[0].startswith("#")]
    h = rows[0]
    a = np.array([[float(x) for x in r] for r in rows[1:]])
    return {k: a[:, i] for i, k in enumerate(h)}


def hp(x, win=0.05):
    n = int(round(0.5 * win / DT))
    k = np.ones(2 * n + 1) / (2 * n + 1)
    pad = np.pad(x, n, mode="edge")
    return x - np.convolve(pad, k, mode="valid")


def save(fig, folder, name):
    os.makedirs(folder, exist_ok=True)
    fig.tight_layout()
    fig.savefig(os.path.join(folder, name))
    plt.close(fig)
    print("wrote", os.path.join(folder, name))


def kl047():
    # 1. damping ratio vs speed
    fig, ax = plt.subplots(1, 2, figsize=(10, 3.6))
    for j, (f, lab) in enumerate([("summary_front.csv", "front wheel, free"), ("summary_rear_neutral.csv", "rear pair, clutch decoupled")]):
        p = os.path.join(TEL, "kl047_free_decay", f)
        if not os.path.exists(p):
            continue
        d = load(p)
        a = ax[j]
        a.plot(d["v_ms"], d["zeta_cont"], color=S[0], label="analytic, continuous (physics of the model)")
        a.plot(d["v_ms"], d["zeta_disc"], color=S[1], linestyle="--", label="analytic, sim's discrete scheme")
        a.plot(d["v_ms"], d["zeta_sim"], "o", color=S[2], markersize=5, label="sim free decay (AR(2) fit)")
        a.axvspan(2.5, 5.0, color="#f2f2f2", zorder=0)
        a.set_xscale("log"); a.set_xlabel("speed V [m/s]"); a.set_ylabel("damping ratio of wheel+tread mode [-]")
        a.set_title(f"Cup, {lab}: f_n ~ {np.nanmedian(d['fn_sim_hz']):.1f} Hz", color=TXT)
        a.set_ylim(0, 0.65)
        if j == 0:
            a.legend(loc="upper center", fontsize=8)
    save(fig, KL, "kl047_damping_vs_speed.png")

    # 2. replication traces: baseline vs no low-speed damping vs never-fading damping
    cases = [("toggle_baseline.csv", "baseline (DB values)"),
             ("toggle_H1_low-speed_damping_ratio_0.5_-__0__none_.csv", "low-speed damping 0"),
             ("toggle_H1_blend_speed_3_-__1e6_m_s__never_fades_.csv", "low-speed damping never fades")]
    fig, ax = plt.subplots(3, 1, figsize=(10, 7.5), sharex=True)
    for j, (f, lab) in enumerate(cases):
        p = os.path.join(TEL, "kl047_toggles", f)
        if not os.path.exists(p):
            continue
        d = load(p)
        m = (d["t_s"] > 1.0) & (d["t_s"] < 2.6)
        ax[j].plot(d["t_s"][m], d["rl_omega_rads"][m], color=S[0], label="RL wheel spin Omega [rad/s]")
        ax[j].plot(d["t_s"][m], d["vx_ms"][m] / 0.3, color=S[1], label="V / R_e [rad/s]")
        ax[j].plot(d["t_s"][m], 10 * d["throttle"][m], color=S[2], linewidth=0.8, label="10 x throttle [-]")
        ax[j].set_title(lab, color=TXT, loc="left")
        ax[j].set_ylabel("rad/s")
        if j == 0:
            ax[j].legend(loc="upper left", fontsize=8, ncol=3)
    ax[-1].set_xlabel("time [s] (launch at 1.0 s)")
    save(fig, KL, "kl047_replication_traces.png")

    # 3. zoom + spectrum of the baseline replication
    p = os.path.join(TEL, "kl047_toggles", "toggle_baseline.csv")
    if os.path.exists(p):
        d = load(p)
        fig, ax = plt.subplots(1, 3, figsize=(12, 3.4))
        m = (d["vx_ms"] > 2.5) & (d["vx_ms"] < 4.5) & (d["t_s"] > 1.0)
        t = d["t_s"][m]
        i0 = np.argmax(m)
        z = (d["t_s"] >= d["t_s"][i0]) & (d["t_s"] < d["t_s"][i0] + 0.25)
        ax[0].plot(d["t_s"][z], d["rl_omega_rads"][z], color=S[0], label="Omega RL")
        ax[0].plot(d["t_s"][z], d["rr_omega_rads"][z], color=S[1], linestyle="--", label="Omega RR")
        ax[0].set_xlabel("time [s]"); ax[0].set_ylabel("rad/s"); ax[0].legend(fontsize=8)
        ax[0].set_title("0.25 s zoom at V = 2.5 m/s", color=TXT, loc="left")
        ax[1].plot(d["t_s"][z], d["rl_fx_n"][z], color=S[0], label="tyre Fx RL [N]")
        ax[1].plot(d["t_s"][z], d["rl_drive_tq_nm"][z] / 0.3, color=S[2], label="drive torque / R_e [N]")
        ax[1].set_xlabel("time [s]"); ax[1].legend(fontsize=8); ax[1].set_title("force and drive torque", color=TXT, loc="left")
        x = d["rl_omega_rads"][m] - np.polyval(np.polyfit(t, d["rl_omega_rads"][m], 2), t)
        w = np.hanning(len(x))
        X = np.abs(np.fft.rfft(x * w)) * 2 / w.sum()
        fr = np.fft.rfftfreq(len(x), DT)
        k = (fr > 2) & (fr < 120)
        ax[2].plot(fr[k], X[k], color=S[0])
        ax[2].set_xlabel("frequency [Hz]"); ax[2].set_ylabel("amplitude of Omega RL [rad/s]")
        ax[2].set_title("spectrum, V 2.5-4.5 m/s", color=TXT, loc="left")
        save(fig, KL, "kl047_replication_zoom_spectrum.png")

        # 4. HP amplitude vs speed bins for the three cases
        fig, ax = plt.subplots(figsize=(7, 3.4))
        bins = np.arange(0, 6.01, 0.5)
        for j, (f, lab) in enumerate(cases):
            pp = os.path.join(TEL, "kl047_toggles", f)
            if not os.path.exists(pp):
                continue
            dd = load(pp)
            h = hp(dd["rl_omega_rads"])
            r = []
            for lo in bins[:-1]:
                mm = (dd["vx_ms"] >= lo) & (dd["vx_ms"] < lo + 0.5) & (dd["t_s"] > 1.1)
                r.append(np.sqrt(np.mean(h[mm] ** 2)) if mm.sum() > 10 else np.nan)
            ax.plot(bins[:-1] + 0.25, r, "o-", color=S[j], markersize=5, label=lab)
        ax.set_xlabel("vehicle speed [m/s]"); ax.set_ylabel("RMS of Omega_RL above ~15 Hz [rad/s]")
        ax.legend(fontsize=8)
        save(fig, KL, "kl047_oscillation_vs_speed.png")

    # 5. stall spring-back transient (open loop)
    p = os.path.join(TEL, "kl047_open_loop", "cup_2026_kl047_very_low_throttle.csv")
    if os.path.exists(p):
        d = load(p)
        m = (d["t_s"] > 0.92) & (d["t_s"] < 1.02)
        fig, ax = plt.subplots(1, 2, figsize=(10, 3.2))
        ax[0].plot(d["t_s"][m], d["rl_omega_rads"][m], color=S[0], label="Omega RL [rad/s]")
        ax[0].plot(d["t_s"][m], d["vx_ms"][m] / 0.3, color=S[1], label="V / R_e [rad/s]")
        ax[0].axhline(0, color=TXT2, linewidth=0.6)
        ax[0].legend(fontsize=8); ax[0].set_xlabel("time [s]")
        ax[0].set_title("engine stalls: drive torque removed in one substep", color=TXT, loc="left")
        ax[1].plot(d["t_s"][m], 1000 * d["rl_kappa_lag"][m], color=S[2], label="lagged slip kappa' x 1000")
        ax[1].plot(d["t_s"][m], d["rl_fx_n"][m] / 100, color=S[0], label="Fx RL / 100 [N]")
        ax[1].plot(d["t_s"][m], d["clutch_tq_nm"][m] / 10, color=S[3], label="clutch torque / 10 [N m]")
        ax[1].legend(fontsize=8); ax[1].set_xlabel("time [s]")
        save(fig, KL, "kl047_stall_springback.png")


def braking():
    p = os.path.join(TEL, "braking", "matrix.json")
    if not os.path.exists(p):
        return
    with open(p) as f:
        runs = json.load(f)
    # traces of selected runs
    sel = [r for r in runs if r.get("plot")]
    fig, ax = plt.subplots(2, 2, figsize=(11, 6.5))
    for j, r in enumerate(sel[:4]):
        tp = os.path.join(TEL, "braking", r["csv"] + ".csv")
        if not os.path.exists(tp):
            continue
        d = load(tp)
        a = ax.flat[j]
        a.plot(d["t_s"], d["vx_ms"], color=S[1], linewidth=1.6, label="vehicle V")
        for i, n in enumerate(["fl", "fr", "rl", "rr"]):
            if n in ("fr", "rr"):
                continue
            a.plot(d["t_s"], d[f"{n}_wheel_v_ms"], color=S[[0, 0, 2, 2][i]], linestyle="-" if n == "fl" else "--",
                   label=f"{n.upper()} wheel speed R_e Omega")
        a.set_title(f"{r['label']}: {r['dist_m']:.1f} m", color=TXT, loc="left", fontsize=9)
        a.set_xlabel("time [s]"); a.set_ylabel("m/s")
        if j == 0:
            a.legend(fontsize=8)
    save(fig, BR, "brk_speed_traces.png")
    # distance bars
    fig, ax = plt.subplots(figsize=(9, 0.32 * len(runs) + 1))
    labs = [r["label"] for r in runs][::-1]
    dist = [r["dist_m"] for r in runs][::-1]
    ax.barh(labs, dist, color=S[0], height=0.6)
    ax.axvline(34.1, color=S[1], linewidth=1.5, label="B1 magazine reference 34.1 m (road ND2)")
    for y, v in enumerate(dist):
        ax.text(v + 0.3, y, f"{v:.1f}", va="center", color=TXT, fontsize=7)
    ax.set_xlabel("60-0 mph stopping distance [m]"); ax.legend(fontsize=8, loc="lower right")
    ax.grid(axis="y", visible=False)
    save(fig, BR, "brk_matrix_distances.png")


if __name__ == "__main__":
    kl047()
    braking()
