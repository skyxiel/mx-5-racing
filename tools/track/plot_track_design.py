"""Design sheet for the custom circuit: plan on the real ground, gradient, height profile.

Usage: python -I tools/track/plot_track_design.py   (after build_custom_circuit.py)
"""
import json
import textwrap
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import tifffile
from matplotlib.collections import LineCollection
from scipy.ndimage import map_coordinates

ROOT = Path(__file__).resolve().parents[2]
CSV = ROOT / "track/geometry/custom_circuit_v1.csv"
META = ROOT / "track/geometry/custom_circuit_v1.json"
DTM = ROOT / "track/source/terrain/ea_dtm_1m_custom_circuit.tif"
OUT = ROOT / "research/track_design/custom_circuit_v1_design.png"
DTM_E0, DTM_N0, DTM_E1, DTM_N1 = 499100.0, 239400.0, 500400.0, 238300.0


def main():
    d = np.loadtxt(CSV, delimiter=",", skiprows=1)
    s, x, y, z = d[:, 0], d[:, 1], d[:, 2], d[:, 3]
    m = json.loads(META.read_text(encoding="utf-8"))
    e0, n0, z0 = m["origin_bng_easting_m"], m["origin_bng_northing_m"], m["origin_height_od_m"]
    ds = m["sample_spacing_m"]
    dtm = tifffile.imread(DTM).astype(float)
    ground = map_coordinates(dtm, [(DTM_N0 - (y + n0)) - 0.5, (x + e0 - DTM_E0) - 0.5], order=1, mode="nearest")
    road = z + z0
    g = np.gradient(z, ds) * 100
    xy = np.column_stack([x, y])
    d1 = (np.roll(xy, -1, 0) - np.roll(xy, 1, 0)) / (2 * ds)
    d2 = (np.roll(xy, -1, 0) - 2 * xy + np.roll(xy, 1, 0)) / ds ** 2
    r = 1 / np.maximum(np.abs((d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / np.hypot(*d1.T) ** 3), 1e-9)

    ext = [DTM_E0 - e0, DTM_E1 - e0, DTM_N1 - n0, DTM_N0 - n0]
    fig = plt.figure(figsize=(16, 11), dpi=90)
    ax = fig.add_axes([0.04, 0.33, 0.62, 0.63])
    im = ax.imshow(dtm, extent=ext, cmap="terrain", vmin=40, vmax=140, origin="upper")
    ax.contour(np.linspace(ext[0], ext[1], dtm.shape[1]), np.linspace(ext[3], ext[2], dtm.shape[0]), dtm,
               levels=np.arange(50, 140, 5), colors="k", linewidths=0.3, alpha=0.5)
    pts = xy.reshape(-1, 1, 2)
    lc = LineCollection(np.concatenate([pts[:-1], pts[1:]], 1), cmap="RdYlGn_r",
                        norm=plt.Normalize(-15, 15), linewidths=3.5)
    lc.set_array(g[:-1])
    ax.add_collection(lc)
    for sm in range(0, int(s[-1]), 500):
        i = int(sm / ds)
        ax.annotate(f"{sm} m", (x[i], y[i]), xytext=(6, 6), textcoords="offset points", fontsize=8,
                    bbox=dict(fc="w", alpha=0.8, lw=0))
    ax.plot(x[0], y[0], "ks", ms=9)
    ax.annotate("START", (x[0], y[0]), xytext=(-40, -16), textcoords="offset points", fontweight="bold")
    i = int(40 / ds)
    ax.annotate("", xy=(x[i], y[i]), xytext=(x[0], y[0]), arrowprops=dict(arrowstyle="->", lw=2))
    for i in np.where(r < 15)[0][::3]:
        ax.plot(x[i], y[i], "o", mfc="none", mec="m", ms=12, mew=1.5)
    ax.set_title("Custom circuit v1 on real ground (EA LIDAR 1 m DTM): road coloured by gradient, "
                 "magenta = radius < 15 m", fontsize=10)
    ax.set_xlabel("x east [m] from start line")
    ax.set_ylabel("y north [m]")
    ax.set_aspect("equal")
    fig.colorbar(im, ax=ax, fraction=0.03, pad=0.01).set_label("ground height [m above OD]")
    fig.colorbar(lc, cax=fig.add_axes([0.70, 0.64, 0.012, 0.3])).set_label("road gradient [%] (+ uphill)")

    ax2 = fig.add_axes([0.06, 0.07, 0.88, 0.2])
    ax2.fill_between(s, road, ground, where=road < ground, color="#c96", alpha=0.7, label="cutting")
    ax2.fill_between(s, road, ground, where=road > ground, color="#69c", alpha=0.7, label="embankment")
    ax2.plot(s, ground, color="0.4", lw=0.8, label="ground")
    ax2.plot(s, road, "k", lw=1.3, label="road")
    ax2.set_xlim(0, s[-1])
    ax2.set_xlabel("distance from start [m]")
    ax2.set_ylabel("height [m OD]")
    ax2.grid(alpha=0.3)
    ax2.legend(loc="upper right", fontsize=8, ncol=4)
    ax2.set_title(f"Height profile: length {m['length_m']:.0f} m (design {m['design_length_m']:.0f}), "
                  f"rise and fall {m['height_range_m']:.0f} m, max grade {m['max_grade_pct']:.0f}% "
                  f"(ground {m['raw_ground_max_grade_pct']:.0f}%), max cut/fill {m['max_cut_fill_m']:.1f} m",
                  fontsize=10)

    tx = fig.add_axes([0.72, 0.33, 0.26, 0.26])
    tx.axis("off")
    tx.text(0, 1, textwrap.fill(m["attribution"], 46) + "\n\nTrack traced from the owner's design\n"
            "(racetrackdesigner.com). Width 10 m and flat\ncross-section are ASSUMED. Gradient eased\n"
            "to 15% by cut and fill (owner's choice).", va="top", fontsize=9)
    fig.savefig(OUT)
    print(f"wrote {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
