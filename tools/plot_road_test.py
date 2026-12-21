"""Plot speed vs time, sim vs hand calc vs published road-test bands (PB Stage 1, road_test_reference.md §5).

Run from the repo root after the runner has written the traces:
    dotnet run --project tools/Mx5.Sim.Runner -- tools/scenarios/ct1_cup_0_60.json -o telemetry/road_test/ct1_cup_0_60.csv
    dotnet run --project tools/Mx5.Sim.Runner -- tools/scenarios/rt1_rt3_road_quarter_mile.json -o telemetry/road_test/rt1_rt3_road_quarter_mile.csv
    python -I tools/plot_road_test.py
Time axis: from the moment the car has moved 1 ft (0.3048 m rollout), the US magazine convention (ASSUMED, reference §2.4).
"""
import csv
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = os.getcwd()
TRACES = os.path.join(ROOT, "telemetry", "road_test")
OUT = os.path.join(ROOT, "docs", "research", "img", "road_test_speed_vs_time.png")
MPH = 0.44704
ROLLOUT = 0.3048
BLUE, ORANGE, AQUA, YELLOW = "#257de0", "#f47230", "#00b894", "#f2a600"
TEXT, TEXT2, GRID = "#191919", "#666666", "#e6e6e6"


def load(name):
    series = {}
    with open(os.path.join(TRACES, name), newline="", encoding="utf-8") as f:
        rows = (r for r in f if not r.startswith("#"))
        for r in csv.DictReader(rows):
            series.setdefault(r["series"], []).append((float(r["t_s"]), float(r["x_m"]), float(r["v_ms"])))
    out = {}
    for k, pts in series.items():
        t0 = next((t for t, x, _ in pts if x >= ROLLOUT), 0.0)
        out[k] = ([t - t0 for t, x, _ in pts if x >= ROLLOUT], [v / MPH for t, x, v in pts if x >= ROLLOUT])
    return out


def panel(ax, data, curves, title, xmax):
    for key, label, color, style in curves:
        if key not in data:
            continue
        t, v = data[key]
        ax.plot(t, v, color=color, lw=2, ls=style, label=label)
    ax.set_xlim(0, xmax)
    ax.set_ylim(0, None)
    ax.set_title(title, loc="left", fontsize=11, color=TEXT)
    ax.set_xlabel("time after 1-ft rollout [s]", color=TEXT2)
    ax.set_ylabel("speed [mph]", color=TEXT2)
    ax.grid(True, color=GRID, lw=0.8)
    ax.tick_params(colors=TEXT2)
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    for s in ("left", "bottom"):
        ax.spines[s].set_color(GRID)


def main():
    cup = load("ct1_cup_0_60.csv")
    road = load("rt1_rt3_road_quarter_mile.csv")
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(12, 4.8), dpi=150)
    panel(a1, cup, [
        ("sim_best", "sim, best launch (5500 rpm hold), shift 7450", BLUE, "-"),
        ("M2", "hand calc M2, same inputs as sim", AQUA, "--"),
        ("M2_note43", "hand calc, reference-note §4.3 variant", YELLOW, ":"),
    ], "CT-1 Cup car 0-60 mph (theory check: no real Cup data)", 8)
    a1.axhline(60, color=TEXT2, lw=0.8)
    a1.axvspan(6.0, 6.3, color="#cccccc", alpha=0.5, lw=0)
    a1.text(5.9, 30, "note's hand calc\n6.0-6.3 s\n(no rollout,\nshown as printed)", ha="right", fontsize=8, color=TEXT2)
    a1.legend(loc="upper left", fontsize=8, frameon=False)

    panel(a2, road, [
        ("sim_best", "sim, best launch (2500 rpm hold), shift 7450", BLUE, "-"),
        ("sim_best_shift7500", "sim, same launch, shift on limiter", ORANGE, "-"),
        ("M2", "hand calc M2, same inputs as sim", AQUA, "--"),
    ], "RT-2/RT-3 road ND2 Club 6MT (no aero in sim, tyre uncalibrated)", 16)
    a2.axhline(60, color=TEXT2, lw=0.8)
    a2.axvspan(5.4, 5.9, ymin=0, ymax=1, color="#cccccc", alpha=0.5, lw=0)
    a2.text(5.3, 8, "magazines\n0-60 5.4-5.9 s", ha="right", fontsize=8, color=TEXT2)
    a2.add_patch(plt.Rectangle((14.2, 94.1), 0.3, 2.9, color=TEXT, fill=False, lw=1.2))
    a2.annotate("magazines ¼ mile\n14.2-14.5 s @ 94.1-97.0 mph", (14.35, 94.1), (10.2, 70), fontsize=8, color=TEXT2,
                arrowprops=dict(arrowstyle="-", color=TEXT2, lw=0.8))
    a2.legend(loc="upper left", fontsize=8, frameon=False)
    fig.text(0.01, 0.01, "Sim: 240 Hz x 8, flat road, no aero model, placeholder tyres (mu 1.0 ASSUMED). Hand calc: point mass, "
             "independent code. Magazine bands: road_test_reference.md §2.1 A1-A10 (rollout ASSUMED).", fontsize=7, color=TEXT2)
    fig.tight_layout(rect=(0, 0.04, 1, 1))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    fig.savefig(OUT)
    print(OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
