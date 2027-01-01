"""The off-road test ground: one loop of dirt whose stretches each work the suspension in their own way (ADR-210).

Usage:  python tools/track/build_offroad.py

Writes the same files as build_rallycross.py, so the game loads them the same way: track/geometry/or_<name>.csv/.json/_scene.json,
track/terrain/or_<name>_ground.f32/.json, _far_ground.f32, _cover.bin, and the list track/geometry/or_circuits.json. The same input
always gives the same bytes. Samples are 0.5 m apart, because the bumps are short; `bank_rad` tips the road from side to side.

Everything here is invented: the place does not exist. Sizes of the bumps are ASSUMED, chosen against the 35 to 120 mm of bump
travel the game's cars have. Nothing is shorter than 3 m, because the tyre touches the ground at one point (KL-019).
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter1d, minimum_filter1d
from scipy.optimize import least_squares
from scipy.spatial import cKDTree

from build_rallycross import patches, write_json
from build_uk_circuits import BLEND, FAR_CELL, FAR_REACH, SINK

ROOT = Path(__file__).resolve().parents[2]
NAME, TITLE, BY = "marl_pit", "Marl Pit", "Invented test ground, made for this game."
STEP, HALF, BARRIER = 0.5, 4.5, 2.4               # sample spacing, half the road, road edge to the earth bank [m]
CELL, MARGIN, PIXEL, PER_M = 6.0, 180.0, 2.0, 127 / 8
EASE = 18.0                                        # straight into and out of bends over this length [m], so the steering is not a jerk

# The way round: ("name", length) is straight; (degrees, radius) is a bend, + = left. None: length that closes the loop.
WAY = [("washboard", 250), (-90, 30), ("twister", 262), (-90, 30), ("jumps", 292), (-90, 28), ("rest", 25),
       (95, 20), ("bends1", 22), (-115, 19), ("bends2", 26), (110, 19), ("bends3", 22), (-90, 20), ("steps", None), (-90, 30), ("home", None)]


def centre_line():
    """x, y every STEP metres, and the station where each named stretch starts."""
    def lay(free):
        k, out, names, s = iter(free), [], {}, 0.0
        for a, b in WAY:
            if isinstance(a, str):
                n = b if b is not None else next(k)
                names[a] = (s, s + n)
                out.append((n, 0.0))
                s += n
            else:
                arc = abs(math.radians(a)) * b
                names.setdefault("bends", []).append((s, s + arc + EASE))
                out.append((arc + EASE, math.radians(a)))
                s += arc + EASE
        # Curvature along the way: each bend rises and falls over EASE.
        ds = s / 16000
        at = (np.arange(16000) + 0.5) * ds
        curv, start = np.zeros_like(at), 0.0
        for n, turn in out:
            if turn and n > 0:
                u = at - start
                shape = np.clip(np.minimum(u, n - u) / EASE, 0, 1)
                shape = np.where((u > 0) & (u < n), shape * shape * (3 - 2 * shape), 0)
                curv += turn * shape / (shape.sum() * ds)
            start += n
        head = math.pi / 2 + np.cumsum(curv) * ds - curv * ds / 2
        return np.cumsum(np.cos(head)) * ds, np.cumsum(np.sin(head)) * ds, s, names

    fit = least_squares(lambda f: [lay(f)[0][-1], lay(f)[1][-1]], [120.0, 120.0], diff_step=1e-3)
    x, y, s, names = lay(fit.x)
    if abs(x[-1]) + abs(y[-1]) > 0.01 or min(fit.x) < 60:
        raise SystemExit(f"the loop does not close: {fit.x}")
    n = int(round(s / STEP))
    far = np.linspace(0, s, len(x) + 1)
    want = np.arange(n) * s / n
    return np.c_[np.interp(want, far, np.r_[0, x]), np.interp(want, far, np.r_[0, y])], s, names


def land(x, y):
    """Gentle ground with one hill in the south-west, where the steps climb."""
    roll = 0.9 * np.sin(x / 71 + 0.4) * np.cos(y / 83) + 0.6 * np.sin((x + y) / 104 + 1.0)
    return roll + 11.0 * np.exp(-((x - 5) ** 2 + (y + 212) ** 2) / (2 * 62.0 ** 2))


def window(s, a, b, ease=6.0):
    """1 between a and b, easing in and out inside that stretch."""
    t = np.clip(np.minimum(s - a, b - s) / ease, 0, 1)
    return t * t * (3 - 2 * t)


def crest(s, at, high, up, flat, down):
    """A mound with smooth feet: up, along the top, down."""
    u = s - at
    rise = np.clip(u / up, 0, 1)
    fall = np.clip((u - up - flat) / down, 0, 1)
    return high * (0.5 - 0.5 * np.cos(math.pi * rise)) * (0.5 + 0.5 * np.cos(math.pi * fall))


def bumps(s, names):
    """What the suspension has to deal with: height [m] and tilt [rad, + = left edge up] added to the plain road."""
    z, tilt = np.zeros_like(s), np.zeros_like(s)
    # Washboard: ripples that get longer, 3.5 to 11 m, so that every car meets its own worst spot at some speed.
    a, b = names["washboard"][0] + 40, names["washboard"][0] + 200
    u = np.clip((s - a) / (b - a), 0, 1)
    wave = 3.5 * (11.0 / 3.5) ** u
    turns = np.cumsum(np.where((s > a) & (s < b), 1 / wave, 0)) * (s[1] - s[0])
    z += window(s, a, b) * 0.0085 * wave * np.sin(2 * math.pi * turns)
    # Twister: the road tips left and right, so that the axles turn against each other. The humps get closer together.
    a, b = names["twister"][0] + 24, names["twister"][0] + 214
    wave = 14.0 * (8.0 / 14.0) ** np.clip((s - a) / (b - a), 0, 1)
    turns = np.cumsum(np.where((s > a) & (s < b), 1 / wave, 0)) * (s[1] - s[0])
    tilt += window(s, a, b, 8) * math.radians(2.3) * np.sin(2 * math.pi * turns)
    # Jumps: a low one, a table top, and a big one.
    a = names["jumps"][0]
    for at, high, up, flat, down in [(50, 0.45, 9, 0, 12), (118, 0.75, 11, 5, 15), (206, 1.05, 13, 0, 21)]:
        z += crest(s, a + at, high, up, flat, down)
    # Broken bends: no two bumps the same, and never the same on both sides.
    a, b = names["rest"][0] + 8, names["bends3"][1] + 42
    on = window(s, a, b, 10)
    for k, (w, h, t) in enumerate([(3.7, 0.004, 0.2), (5.3, 0.008, 0.4), (7.9, 0.013, 0.65), (12.1, 0.022, 0.8)]):
        z += on * h * np.sin(2 * math.pi * s / w + 1.7 * k)
        tilt += on * math.radians(t) * np.sin(2 * math.pi * s / (w * 1.13) + 2.9 * k + 0.6)
    # Steps: ledges up the hill, each a metre and a half long.
    a, b = names["steps"]
    for k, high in enumerate([0.14, 0.18, 0.22, 0.26]):
        at = a + 24 + k * 17
        z += high * (0.5 - 0.5 * np.cos(math.pi * np.clip((s - at) / 2.2, 0, 1))) * (0.5 + 0.5 * np.cos(math.pi * np.clip((s - at - 2.2) / 13.5, 0, 1)))
    return z, tilt


def main():
    p, length, names = centre_line()
    n = len(p)
    s = np.arange(n) * length / n
    # The plain road follows the land, without its short waves.
    base = gaussian_filter1d(land(p[:, 0], p[:, 1]), 9 / STEP, mode="wrap")
    base -= base[0]
    low = land(p[:1, 0], p[:1, 1])[0]
    extra, tilt = bumps(s, names)
    z = base + extra
    d1 = (np.roll(p, -1, axis=0) - np.roll(p, 1, axis=0)) / (2 * STEP)
    head = np.unwrap(np.arctan2(d1[:, 1], d1[:, 0]))
    curv = np.gradient(head, length / n)
    tree = cKDTree(p)
    near = tree.query_pairs(2 * (HALF + BARRIER) + 8)
    close = [(i, j) for i, j in near if min(j - i, n - j + i) * STEP > 70]
    if close:
        raise SystemExit(f"two stretches run too close at {s[close[0][0]]:.0f} and {s[close[0][1]]:.0f} m")

    geo, ter = ROOT / "track/geometry", ROOT / "track/terrain"
    with open(geo / f"or_{NAME}.csv", "w", newline="\n") as f:
        f.write("s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad,surface\n")
        for i in range(n):
            f.write(f"{s[i]:.3f},{p[i, 0]:.3f},{p[i, 1]:.3f},{z[i]:.4f},{HALF:.2f},{HALF:.2f},{tilt[i]:.5f},dirt\n")
    first = {k: round(v[0], 1) for k, v in names.items() if k != "bends"}
    last = {k: round(v[1], 1) for k, v in names.items() if k != "bends"}
    # Each stretch: where a run over it starts and how long it is. The challenges in config/events/events.json name them.
    stretches = {
        "washboard": {"title": "Washboard", "start_m": 14.0, "length_m": 210.0},
        "twister": {"title": "Twister", "start_m": first["twister"] + 2, "length_m": 222.0},
        "jumps": {"title": "Three jumps", "start_m": first["jumps"] + 6, "length_m": 265.0},
        "broken": {"title": "Broken bends", "start_m": first["rest"] - 4, "length_m": round(last["bends3"] + 46 - first["rest"], 1)},
        "steps": {"title": "Hill steps", "start_m": first["steps"] + 4, "length_m": 92.0},
        "lap": {"title": "The whole lap", "start_m": 14.0, "length_m": round(length - 24, 1)},
    }
    note = "Generated by tools/track/build_offroad.py; edit that, not this file."
    frame = "ISO 8855 earth frame: x east, y north, z up; metres; origin on the start line"
    write_json(geo / f"or_{NAME}.json", {
        "schema_version": 1, "name": TITLE, "layout": "Off-road test ground", "_note": note, "attribution": BY, "frame": frame, "closed": True, "length_m": round(length, 3),
        "sample_spacing_m": round(length / n, 6), "sector_start_s_m": [0.0, round(length / 3, 3), round(2 * length / 3, 3)], "min_radius_m": round(1 / np.abs(curv).max(), 2), "width_m": 2 * HALF,
        "width_status": "ASSUMED", "bank_status": "ASSUMED", "height_range_m": round(float(np.ptp(z)), 1), "offroad": stretches, "corners": [],
        "barrier_every": 8, "barrier_left_m": [BARRIER], "barrier_right_m": [BARRIER]})

    x0, y0 = np.floor((p.min(axis=0) - MARGIN) / CELL) * CELL
    nx, ny = (np.ceil((p.max(axis=0) + MARGIN - [x0, y0]) / CELL).astype(int) + 1).tolist()
    gx, gy = np.meshgrid(x0 + CELL * np.arange(nx), y0 + CELL * np.arange(ny))
    q = np.c_[gx.ravel(), gy.ravel()]
    # Under the road the land stays below the deepest hollow and the lowest edge nearby.
    floor = minimum_filter1d(z - (HALF + BARRIER) * np.abs(np.tan(tilt)), int(14 / STEP), mode="wrap")
    dist, j = tree.query(q, k=16)
    weight = 1 / np.maximum(dist, 0.5) ** 4
    road = (floor[j] * weight).sum(axis=1) / weight.sum(axis=1) - SINK - 0.1
    t = np.clip((dist[:, 0] - HALF - BARRIER - 3) / BLEND, 0, 1)
    m = t * t * (3 - 2 * t)
    (ter / f"or_{NAME}_ground.f32").write_bytes((road * (1 - m) + (land(q[:, 0], q[:, 1]) - low) * m).astype("<f4").tobytes())
    far_x = np.arange(x0 - FAR_REACH, x0 + (nx - 1) * CELL + FAR_REACH + FAR_CELL, FAR_CELL)
    far_y = np.arange(y0 - FAR_REACH, y0 + (ny - 1) * CELL + FAR_REACH + FAR_CELL, FAR_CELL)
    hx, hy = np.meshgrid(far_x, far_y)
    away = np.clip((np.hypot(hx, hy) - 500) / 2000, 0, 1)
    (ter / f"or_{NAME}_far_ground.f32").write_bytes((land(hx, hy) - low + 70 * away * (1 + 0.5 * np.sin(hx / 610) * np.cos(hy / 540))).astype("<f4").tobytes())

    # Ground cover: signed metres to the edge of tarmac, bare earth, wood and the kept strip, + = inside.
    cw, ch = int((nx - 1) * CELL / PIXEL), int((ny - 1) * CELL / PIXEL)
    cx, cy = np.meshgrid(x0 + PIXEL * (np.arange(cw) + 0.5), y0 + PIXEL * (np.arange(ch) + 0.5))
    off = tree.query(np.c_[cx.ravel(), cy.ravel()])[0].reshape(ch, cw) - HALF
    noise = patches(cx, cy, 11)
    bare = np.minimum(off - BARRIER - 1, 9 + 9 * noise - off)
    wood = np.minimum(off - 26, 14 * (patches(cx, cy, 5) + 0.1 + np.clip(off / 120, 0, 0.9) - 0.5))
    bands = [np.full_like(off, -8), bare, wood, BARRIER + 3 - off]
    img = np.stack([np.clip(np.round(128 + b * PER_M), 0, 255) for b in bands], axis=-1).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(ter / f"or_{NAME}_cover.bin", format="PNG", optimize=True)
    write_json(geo / f"or_{NAME}_scene.json", {"_note": note, "attribution": BY, "buildings": [], "hedge": [], "fence": [], "wall": [], "trees": [], "lamps": [], "water": [], "bridges": [], "parked": []})
    write_json(ter / f"or_{NAME}_ground.json", {
        "schema_version": 1, "_note": note, "attribution": BY, "frame": frame, "track": f"track/geometry/or_{NAME}.csv", "heights_file": f"or_{NAME}_ground.f32",
        "format": "float32 little-endian, row-major [iy][ix]; node (ix, iy) at (x0 + ix*cell, y0 + iy*cell)", "x0_m": float(x0), "y0_m": float(y0), "cell_m": CELL, "nx": nx, "ny": ny,
        "far": {"file": f"or_{NAME}_far_ground.f32", "x0_m": float(far_x[0]), "y0_m": float(far_y[0]), "cell_m": FAR_CELL, "nx": len(far_x), "ny": len(far_y)},
        "cover": {"file": f"or_{NAME}_cover.bin", "cell_m": PIXEL, "bands": ["tarmac", "gravel", "wood", "mown"], "zero": 128, "per_m": PER_M}}, 1)
    write_json(geo / "or_circuits.json", {"_note": "Off-road test ground, generated by tools/track/build_offroad.py.", "circuits": [
        {"id": NAME, "title": TITLE, "layout": "Off-road test ground", "length_m": round(length), "height_range_m": round(float(np.ptp(z)), 1), "corners": 7, "dirt_share": 1.0,
         "about": f"Off-road test ground, {round(length)} m of ripples, humps, jumps, broken bends and steps. Our own place."}]}, 1)
    print(f"{NAME}: {length:.0f} m, {n} samples, rmin {1 / np.abs(curv).max():.1f} m, height {np.ptp(z):.1f} m, steepest {np.abs(np.gradient(base, length / n)).max():.0%}")
    for k, v in stretches.items():
        print(f"  {k:10s} from {v['start_m']:7.1f} for {v['length_m']:6.1f} m")
    return p, z, tilt, s


if __name__ == "__main__":
    sys.exit(main() and 0)
