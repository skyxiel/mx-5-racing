"""Before/after slope map and cross-gore height profiles of a Vale junction (default J032), from two builds of the
drive surface. Usage: python tools/track/plot_junction_grade.py BEFORE.f32 AFTER.f32 [out.png]"""
import json
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from scipy.ndimage import map_coordinates

ROOT = Path(__file__).resolve().parents[2]
H = json.loads((ROOT / "track/terrain/vale_pg_v1_ground.json").read_text())
NX, NY, X0, Y0 = H["nx"], H["ny"], H["x0_m"], H["y0_m"]
CX, CY, W = -588.0, -885.0, 45          # J032 / J014 window (m)
CUTS = [((-590.0, -872.0), (-576.0, -870.0), "A: gore 12 m N of J032"),
        ((-589.0, -864.0), (-568.0, -861.0), "B: gore 20 m N of J032"),
        ((-600.0, -912.0), (-580.0, -906.0), "C: J014 / circuit")]


def load(p):
    return np.fromfile(p, "<f4").reshape(NY, NX)


def main():
    fb, fa = load(sys.argv[1]), load(sys.argv[2])
    out = sys.argv[3] if len(sys.argv) > 3 else str(ROOT / "docs/screenshots/map/j032_grade_before_after.png")
    i0, j0 = int(CY - Y0), int(CX - X0)
    ext = [CX - W, CX + W, CY - W, CY + W]
    fig, ax = plt.subplots(1, 3, figsize=(16, 5.2))
    for k, (f, name) in enumerate(((fb, "before"), (fa, "after"))):
        gy, gx = np.gradient(f)
        sl = np.hypot(gx, gy)[i0 - W:i0 + W, j0 - W:j0 + W] * 100
        im = ax[k].imshow(sl, origin="lower", extent=ext, vmin=0, vmax=60, cmap="magma")
        ax[k].set_title(f"slope {name} (max {sl.max():.0f} %)")
        for (p, q, lab) in CUTS:
            ax[k].plot([p[0], q[0]], [p[1], q[1]], "c-", lw=1)
            ax[k].text(p[0], p[1], lab[0], color="c")
    fig.colorbar(im, ax=ax[:2], label="ground slope %", shrink=0.8)
    for (p, q, lab), st in zip(CUTS, ("-", "--", ":")):
        t = np.linspace(0, 1, 120)
        x, y = p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t
        d = t * np.hypot(q[0] - p[0], q[1] - p[1])
        for f, col in ((fb, "tab:red"), (fa, "tab:green")):
            z = map_coordinates(f, [y - Y0, x - X0], order=1)
            ax[2].plot(d, z - z[0], st, color=col)
        ax[2].plot([], [], st, color="k", label=lab)
    ax[2].plot([], [], color="tab:red", label="before")
    ax[2].plot([], [], color="tab:green", label="after")
    ax[2].set_xlabel("distance across (m)")
    ax[2].set_ylabel("height change (m)")
    ax[2].set_title("cross-gore profiles")
    ax[2].legend(fontsize=8)
    fig.savefig(out, dpi=90)
    print(out)


if __name__ == "__main__":
    main()
