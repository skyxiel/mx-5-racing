"""Two short rallycross circuits of our own, part tarmac and part dirt (ADR-090).

Usage:  python tools/track/build_rallycross.py

Writes the same files as build_uk_circuits.py, so the game loads them the same way: track/geometry/rx_<name>.csv/.json/_scene.json,
track/terrain/rx_<name>_ground.f32/.json, _far_ground.f32, _cover.bin, and the list track/geometry/rx_circuits.json. The same input
always gives the same bytes. The csv has one column more: `surface`, the ground under the road from that sample on (config/sim/surfaces.json).

Everything here is invented: the places do not exist. Length, width and the share of dirt are chosen to be typical of the sport (ASSUMED).
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter1d
from scipy.spatial import cKDTree

from build_uk_circuits import BLEND, DS, FAR_CELL, FAR_REACH, SINK, lap_length, resample, spline

ROOT = Path(__file__).resolve().parents[2]
WIDTH, BARRIER, CELL, MARGIN, PIXEL, PER_M = 12.0, 7.0, 6.0, 200.0, 2.0, 127 / 8
BY = "Invented circuit, made for this game."

# points: the drawing, metres, the start line at (0, 0) and the first straight going north. dirt: from which point to which.
SITES = {
    "clay_pit": {
        "title": "Clay Pit", "hills": 2.0, "wood": 0.15,
        "points": [(0, 0), (0, 70), (14, 104), (42, 112), (66, 92), (72, 52), (90, 22), (122, 18), (144, 42), (150, 84), (172, 116), (206, 112), (222, 78),
                   (214, 20), (206, -40), (180, -84), (138, -92), (100, -66), (62, -62), (40, -96), (14, -104), (0, -70)],
        "dirt": [(4, 10), (15, 19)],
        "corners": [(3, "Kiln"), (7, "Digger"), (11, "The Lip"), (15, "Slurry"), (20, "Gatehouse")],
        "stand": (-32, 10), "sheds": [(116, -20, 0.2), (190, 40, 1.4)],
    },
    "beacon_hill": {
        "title": "Beacon Hill", "hills": 5.0, "wood": 0.30,
        "points": [(0, 0), (0, 80), (-20, 122), (-62, 130), (-96, 104), (-90, 62), (-58, 38), (-46, 4), (-64, -28), (-104, -30), (-140, 0), (-156, 50), (-186, 92),
                   (-226, 84), (-240, 40), (-222, -10), (-196, -60), (-160, -92), (-100, -98), (-44, -110), (-10, -86)],
        "dirt": [(2, 6), (10, 16)],
        "corners": [(2, "Beacon"), (5, "Sheepfold"), (8, "Hollow"), (13, "Long Drop"), (17, "Quarry Bend"), (19, "Last Gate")],
        "stand": (32, 10), "sheds": [(-190, 20, 1.2), (-110, -60, 0.1)],
    },
}


def hills(x, y, size):
    """Gentle ground: a few long waves, the same everywhere for the road and the land."""
    return size * (np.sin(x / 61 + 0.7) * np.cos(y / 74 - 0.4) + 0.5 * np.sin((x + 2 * y) / 97 + 1.9) + 0.35 * np.cos((2 * x - y) / 83))


def patches(x, y, seed):
    """Smooth noise of about -1 to 1, for the edges of the woods."""
    rng = np.random.default_rng(seed)
    out = np.zeros_like(x, dtype=float)
    for size in (90.0, 55.0, 31.0):
        a, b, c = rng.uniform(0, 2 * math.pi, 3)
        out += np.sin((x * math.cos(a) + y * math.sin(a)) / size * 2 + b) * np.sin((y * math.cos(a) - x * math.sin(a)) / size * 2 + c)
    return out / 2


def write_json(path, data, indent=None):
    text = json.dumps(data, ensure_ascii=False, indent=indent, separators=None if indent else (",", ":"))
    path.write_text(text + "\n", encoding="utf-8", newline="\n")


def build(name, site):
    pts = np.array(site["points"], float)
    fine = resample(spline(pts, 1.0), 1.0)
    fine = np.c_[gaussian_filter1d(fine[:, 0], 5, mode="wrap"), gaussian_filter1d(fine[:, 1], 5, mode="wrap")]
    fine -= fine[0]
    p = resample(fine, DS)
    n, length = len(p), lap_length(p)
    ds = length / n
    z = gaussian_filter1d(hills(p[:, 0], p[:, 1], site["hills"]), 6 / ds, mode="wrap")
    z0 = z[0]
    z -= z0
    d1 = (np.roll(p, -1, axis=0) - np.roll(p, 1, axis=0)) / (2 * ds)
    d2 = (np.roll(p, -1, axis=0) - 2 * p + np.roll(p, 1, axis=0)) / ds ** 2
    curv = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
    tree = cKDTree(p)
    at = tree.query(pts - pts[0])[1]                          # lap sample of each drawn point
    dirt = np.zeros(n, bool)
    for a, b in site["dirt"]:
        dirt[at[a]:at[b]] = True
    rmin = 1 / np.abs(curv).max()
    apart = min(np.hypot(*(p[i] - p[j])) for i in range(n) for j in range(i) if min(i - j, n - i + j) * ds > 90)
    if rmin < WIDTH / 2 + 2.5 or apart < WIDTH + 2 * BARRIER + 2:
        raise SystemExit(f"{name}: corner radius {rmin:.1f} m or {apart:.1f} m between two stretches is too tight")
    geo, ter = ROOT / "track/geometry", ROOT / "track/terrain"
    with open(geo / f"rx_{name}.csv", "w", newline="\n") as f:
        f.write("s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad,surface\n")
        for i in range(n):
            f.write(f"{i * ds:.3f},{p[i, 0]:.3f},{p[i, 1]:.3f},{z[i]:.3f},{WIDTH / 2:.2f},{WIDTH / 2:.2f},0.0,{'dirt' if dirt[i] else 'asphalt'}\n")
    ring = [BARRIER] * ((n + 1) // 2)
    corners = [{"name": what, "s_m": round(at[k] * ds, 1), "dir": "left" if curv[at[k]] > 0 else "right"} for k, what in site["corners"]]
    note = "Generated by tools/track/build_rallycross.py; edit that, not this file."
    frame = "ISO 8855 earth frame: x east, y north, z up; metres; origin on the start line"
    write_json(geo / f"rx_{name}.json", {
        "schema_version": 1, "name": site["title"], "layout": "Rallycross", "_note": note, "attribution": BY, "frame": frame, "closed": True, "length_m": round(length, 3),
        "sample_spacing_m": round(ds, 6), "sector_start_s_m": [0.0, round(length / 3, 3), round(2 * length / 3, 3)], "min_radius_m": round(rmin, 2), "width_m": WIDTH,
        "width_status": "ASSUMED", "bank_status": "ASSUMED (flat, 0 rad)", "height_range_m": round(float(np.ptp(z)), 1), "dirt_share": round(float(dirt.mean()), 2),
        "corners": corners, "barrier_every": 2, "barrier_left_m": ring, "barrier_right_m": ring, "verge_left_m": ring, "verge_right_m": ring})

    x0, y0 = np.floor((p.min(axis=0) - MARGIN) / CELL) * CELL
    nx, ny = (np.ceil((p.max(axis=0) + MARGIN - [x0, y0]) / CELL).astype(int) + 1).tolist()
    gx, gy = np.meshgrid(x0 + CELL * np.arange(nx), y0 + CELL * np.arange(ny))
    q = np.c_[gx.ravel(), gy.ravel()]
    land = hills(q[:, 0], q[:, 1], site["hills"]) - z0
    dist, j = tree.query(q, k=8)
    weight = 1 / np.maximum(dist, 0.5) ** 4
    road = (z[j] * weight).sum(axis=1) / weight.sum(axis=1) - SINK
    t = np.clip((dist[:, 0] - WIDTH / 2 - BARRIER - 2) / BLEND, 0, 1)
    m = t * t * (3 - 2 * t)
    (ter / f"rx_{name}_ground.f32").write_bytes((road * (1 - m) + land * m).astype("<f4").tobytes())
    far_x = np.arange(x0 - FAR_REACH, x0 + (nx - 1) * CELL + FAR_REACH + FAR_CELL, FAR_CELL)
    far_y = np.arange(y0 - FAR_REACH, y0 + (ny - 1) * CELL + FAR_REACH + FAR_CELL, FAR_CELL)
    hx, hy = np.meshgrid(far_x, far_y)
    away = np.clip((np.hypot(hx, hy) - 500) / 2000, 0, 1)
    (ter / f"rx_{name}_far_ground.f32").write_bytes((hills(hx, hy, site["hills"]) - z0 + 60 * away * (1 + hills(hx / 9, hy / 9, 0.6))).astype("<f4").tobytes())

    # Ground cover: signed metres to the edge of tarmac, gravel, wood and the mown strip, + = inside.
    cw, ch = int((nx - 1) * CELL / PIXEL), int((ny - 1) * CELL / PIXEL)
    cx, cy = np.meshgrid(x0 + PIXEL * (np.arange(cw) + 0.5), y0 + PIXEL * (np.arange(ch) + 0.5))
    off = tree.query(np.c_[cx.ravel(), cy.ravel()])[0].reshape(ch, cw) - WIDTH / 2
    sx, sy = site["stand"]
    open_ground = np.minimum(np.hypot(cx - sx, cy - sy) - 45, off - 24)
    for bx, by, _ in site["sheds"]:
        open_ground = np.minimum(open_ground, np.hypot(cx - bx, cy - by) - 24)
    wood = np.minimum(open_ground, 14 * (patches(cx, cy, len(name)) + site["wood"] + np.clip(off / 120, 0, 0.9) - 0.5))
    bands = [np.full_like(off, -8), np.full_like(off, -8), wood, BARRIER + 4 - off]
    img = np.stack([np.clip(np.round(128 + b * PER_M), 0, 255) for b in bands], axis=-1).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(ter / f"rx_{name}_cover.bin", format="PNG", optimize=True)

    def place(kind, x, y, half_len, half_wid):
        near = p[tree.query([x, y])[1]]
        yaw = math.atan2(near[1] - y, near[0] - x) + math.pi / 2
        return {"k": kind, "r": [x, y, round(yaw, 4), half_len, half_wid], "to": [round(float(near[0]), 1), round(float(near[1]), 1)], "d": round(float(np.hypot(*(near - [x, y]))), 1)}
    builds = [place("stand", sx, sy, 20.0, 5.0)] + [{**place("shed", x, y, 8.0, 4.5), "r": [x, y, yaw, 8.0, 4.5]} for x, y, yaw in site["sheds"]]
    write_json(geo / f"rx_{name}_scene.json", {"_note": note, "attribution": BY, "buildings": builds, "hedge": [], "fence": [], "wall": [], "trees": [], "lamps": [], "water": [], "bridges": [], "parked": []})
    write_json(ter / f"rx_{name}_ground.json", {
        "schema_version": 1, "_note": note, "attribution": BY, "frame": frame, "track": f"track/geometry/rx_{name}.csv", "heights_file": f"rx_{name}_ground.f32",
        "format": "float32 little-endian, row-major [iy][ix]; node (ix, iy) at (x0 + ix*cell, y0 + iy*cell)", "x0_m": float(x0), "y0_m": float(y0), "cell_m": CELL, "nx": nx, "ny": ny,
        "far": {"file": f"rx_{name}_far_ground.f32", "x0_m": float(far_x[0]), "y0_m": float(far_y[0]), "cell_m": FAR_CELL, "nx": len(far_x), "ny": len(far_y)},
        "cover": {"file": f"rx_{name}_cover.bin", "cell_m": PIXEL, "bands": ["tarmac", "gravel", "wood", "mown"], "zero": 128, "per_m": PER_M}}, 1)
    print(f"{name:12s} {length:5.0f} m  dirt {dirt.mean():.0%}  rmin {rmin:.1f} m  stretches {apart:.0f} m apart  height {np.ptp(z):.1f} m")
    return {"id": name, "title": site["title"], "layout": "Rallycross", "length_m": round(length), "height_range_m": round(float(np.ptp(z)), 1), "corners": len(corners), "dirt_share": round(float(dirt.mean()), 2)}


def main():
    rows = [build(n, s) for n, s in SITES.items()]
    write_json(ROOT / "track/geometry/rx_circuits.json", {"_note": "Rallycross circuits, generated by tools/track/build_rallycross.py.", "circuits": rows}, 1)


if __name__ == "__main__":
    sys.exit(main())
