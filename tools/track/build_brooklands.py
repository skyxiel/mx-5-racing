"""Brooklands as it was before 1939: the Outer Circuit, the only oval in the game. Files as build_uk_circuits.py makes them.

Usage:  python tools/track/build_brooklands.py [--tiles CACHE_DIR] [--plan PICTURE.png]

The track closed in 1939 and only parts of it stand, so it is not in the map data the other circuits come from.
Published   lap 2 miles 1,350 yards, width 100 ft, inner radii 1,000 and 1,500 ft, bankings 28 ft 8 in and 21 ft high, turning angles.
Measured    where it lay and how the land rises and falls along it: from the bankings still standing (trace_brooklands.py) and
            the open height tiles. The track drops some 15 m from the Members' Banking to the Railway Straight.
ASSUMED     the parabola across the banking (with the published height and width it gives the published 30 degrees at the top of the
            Members' Banking), how a banking begins and ends, the bump at the river, the start line, pit lane, barriers,
            buildings and trees: drawn by hand from descriptions, in roughly the right places.
Sources     RESEARCH_REGISTER RR-270.
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter1d, median_filter
from scipy.spatial import cKDTree

from build_uk_circuits import CELL, FAR_CELL, FAR_REACH, FAR_ZOOM, HEIGHTS_BY, MARGIN, SHOULDER, SINK, Heights
from trace_brooklands import FT, HALF, LAT0, LON0, MX, MY, OUT, shape
from uk_pits import lay_out
from uk_scenery import Scenery

ROOT = Path(__file__).resolve().parents[2]
NAME = "brooklands"
BY = "Layout: published dimensions, fitted to the remains of the track; not a survey. "
WIDTH = 100 * FT
RISE_HOME, RISE_BYFLEET = (28 + 8 / 12) * FT, 21 * FT
RAMP = 165.0             # [m] a banking takes this long to rise and to fall: makes 1.25 miles of full banking out of the two bends' 2.68 km
START = 1470.0           # [m] after the start of the Members' Banking: middle of the Railway Straight
LIFT_MS = 130 * 0.44704  # heavy cars left the ground at the Wey bridge from 130 mph: sets the height of the bump
BUMP_LONG = 44.0
GRASS, LIP = 10.0, 1.0   # [m] from the road's edge to the barrier: on the level, and at the top of a banking


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def build(cache, plan):
    h, far_h = Heights(cache), Heights(cache, FAR_ZOOM)
    trace = json.loads(OUT.read_text(encoding="utf-8"))
    q, t, at, ds = shape(trace["p"])
    n = len(q) - 1
    q = q[:-1] - (q[-1] - q[0]) * (np.arange(n) / n)[:, None]            # the last millimetres of the gap
    s = np.arange(n) * ds
    land_at = lambda w: h.at(LON0 + w[:, 0] / MX, LAT0 + w[:, 1] / MY)
    left = np.c_[-np.sin(t), np.cos(t)]
    # Height of the level inner edge: the lower ground inside the lip, without holes, bridges and later roads.
    a = np.percentile([land_at(q + left * o) for o in np.arange(-2, 21, 2.0)], 15, axis=0)
    toe = gaussian_filter1d(median_filter(a, int(120 / ds), mode="wrap"), 45 / ds, mode="wrap")
    rise = np.zeros(n)
    for s0, s1, top in ((at[0], at[1], RISE_HOME), (at[3], at[4], RISE_BYFLEET)):
        rise += top * smooth((s - s0) / RAMP) * smooth((s1 - s) / RAMP)
    river = at[1] - 26.0                                                  # where the height data shows the Wey
    top = 9.81 / LIFT_MS ** 2 * BUMP_LONG ** 2 / (2 * math.pi ** 2)        # a cosine wave this high has the crest that lifts a car at LIFT_MS
    toe = toe + np.where(abs(s - river) < BUMP_LONG / 2, 0.5 * top * (1 + np.cos(2 * math.pi * (s - river) / BUMP_LONG)), 0)
    k0 = int(round(START / ds))
    q, t, left, toe, rise = (np.roll(v, -k0, axis=0) for v in (q, t, left, toe, rise))
    at = (at[:-1] - k0 * ds) % (n * ds)                                   # start of every piece, from the start line
    o0, z0 = q[0].copy(), float(toe[0])
    p, toe = q - o0, toe - z0
    z, half, lap = toe + rise / 4, WIDTH / 2, n * ds                      # the middle of the road lies a quarter of the rise up
    lon0, lat0 = LON0 + o0[0] / MX, LAT0 + o0[1] / MY
    spot = lambda s_, o: p[int(round(s_ / ds)) % n] + left[int(round(s_ / ds)) % n] * o

    x0, y0 = np.floor((p.min(axis=0) - MARGIN) / CELL) * CELL
    nx, ny = (np.ceil((p.max(axis=0) + MARGIN - [x0, y0]) / CELL).astype(int) + 1).tolist()
    rect = (x0, y0, x0 + (nx - 1) * CELL, y0 + (ny - 1) * CELL)
    tree = cKDTree(p)

    # Finishing Straight: on from the end of the Byfleet Banking where the lap turns right, up to the foot of the Members' Banking.
    i5 = int(at[5] / ds)
    u = np.array([math.cos(t[i5]), math.sin(t[i5])])
    run = np.arange(0, 1400, 4.0)
    line = p[i5] + u * run[:, None]
    hit = np.flatnonzero((run > 300) & (tree.query(line)[0] < 1.5 * half))
    line, run = line[: hit[0] + 1], run[: hit[0] + 1]
    level = gaussian_filter1d(land_at(line + o0) - z0, 8, mode="nearest")
    level[0], level[-1] = toe[i5], toe[tree.query(line[-1])[1]]
    level = gaussian_filter1d(level, 6, mode="nearest")
    e = smooth(run / 60)
    level = toe[i5] * (1 - e) + level * e
    e = smooth((run[-1] - run) / 40)
    level = level * e + toe[tree.query(line[-1])[1]] * (1 - e)

    site = things_by_hand(spot, at, line, u, o0)
    scene = Scenery(site, lambda w: np.array(w, dtype=float), rect, p, half, left, ds, False)
    every = 2
    lip = smooth(rise[::every] / 1.2)
    verge = {"left": [GRASS] * len(lip), "right": [round(float(GRASS * (1 - v) + LIP * v), 1) for v in lip]}
    pit, verge["left"], lane = lay_out(NAME, None, p, left, ds, half, scene, verge["left"])
    scene.add_pit(lane, pit["side"], pit["from_i"], len(pit["mid_m"]))

    corners = [{"name": c, "s_m": round(float(v), 1), "dir": d} for c, v, d in
               (("Byfleet Banking", at[3] + 200, "left"), ("The Fork", at[5] + 90, "right"), ("Members' Banking", at[0] + 200, "left"))]
    geo, ter = ROOT / "track/geometry", ROOT / "track/terrain"
    with open(geo / f"uk_{NAME}.csv", "w", newline="\n") as f:
        f.write("s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad,bowl_m\n")
        for i in range(n):
            f.write(f"{i * ds:.3f},{p[i, 0]:.3f},{p[i, 1]:.3f},{z[i]:.3f},{half:.2f},{half:.2f},0.0,{-rise[i] + 0.0:.3f}\n")
    steep = float(np.abs(np.roll(z, -1) - z).max() / ds * 100)
    meta = {"schema_version": 1, "name": "Brooklands", "layout": "Outer Circuit, 1907 to 1939",
            "_note": "Generated by tools/track/build_brooklands.py; edit that, not this file. Not a survey and not endorsed by Brooklands Museum.",
            "attribution": BY + HEIGHTS_BY, "frame": "ISO 8855 earth frame: x east, y north, z up; metres; origin on the start line",
            "origin_lon": round(lon0, 7), "origin_lat": round(lat0, 7), "origin_height_m": round(z0, 2), "closed": True, "length_m": round(lap, 3), "published_length_m": 4453,
            "sample_spacing_m": round(ds, 6), "sector_start_s_m": [0.0, round(lap / 3, 3), round(2 * lap / 3, 3)], "start_basis": "ASSUMED: middle of the Railway Straight",
            "min_radius_m": round(1050 * FT, 1), "width_m": round(WIDTH, 2), "width_status": "PUBLISHED (100 ft)", "surface_look": "concrete",
            "bank_status": "bowl_m = rise of the right edge: 28 ft 8 in and 21 ft PUBLISHED; the parabola and the ends of the bankings ASSUMED",
            "height_range_m": round(float(np.ptp(z)), 1), "max_grade_pct": round(steep, 1), "corners": corners, "barrier_every": every,
            "barrier_left_m": verge["left"], "barrier_right_m": verge["right"], "verge_left_m": verge["left"], "verge_right_m": verge["right"], "pit": pit,
            "finishing_straight": {"half_m": round(half, 2), "xyz_m": [[round(float(v), 2) for v in (*a_, b_)] for a_, b_ in zip(line[::3], level[::3])]},
            "members_bridge_s_m": round(float((at[0] + 0.42 * (at[1] - at[0])) % lap), 1)}
    (geo / f"uk_{NAME}.json").write_text(json.dumps(meta, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")

    # Ground: the land, brought to under the level inner edge, the bankings and the Finishing Straight.
    gx, gy = np.meshgrid(x0 + CELL * np.arange(nx), y0 + CELL * np.arange(ny))
    g = np.c_[gx.ravel(), gy.ravel()]
    land = land_at(g + o0) - z0
    dist, j = tree.query(g, k=12)
    w = 1 / np.maximum(dist, 0.5) ** 4
    road = (toe[j] * w).sum(axis=1) / w.sum(axis=1) - SINK
    inside = np.sum((g - p[j[:, 0]]) * left[j[:, 0]], axis=1) > 0
    k2 = (j[:, 0] // every) % len(lip)
    flat = np.where(inside, np.array(verge["left"])[k2], np.array(verge["right"])[k2] + 7 * lip[k2])
    m = smooth(np.maximum(dist[:, 0] - half - np.maximum(flat + 2.0, SHOULDER), 0) / 30.0)
    # The remains of the real banking would stand beside the new one.
    old = smooth((70 - dist[:, 0]) / 30) * (~inside) * lip[k2]
    land = land * (1 - old) + np.minimum(land, road + SINK + 0.35 * rise[j[:, 0]]) * old
    fd, fj = cKDTree(line).query(g)
    mf = smooth((fd - half - 4) / 25)
    land = land * mf + (level[fj] - 0.35) * (1 - mf)
    ground = (road * (1 - m) + land * m).astype("<f4")
    (ter / f"uk_{NAME}_ground.f32").write_bytes(ground.tobytes())
    fx, fy = np.arange(rect[0] - FAR_REACH, rect[2] + FAR_REACH + FAR_CELL, FAR_CELL), np.arange(rect[1] - FAR_REACH, rect[3] + FAR_REACH + FAR_CELL, FAR_CELL)
    hx, hy = np.meshgrid(fx, fy)
    far = (far_h.at(LON0 + (hx.ravel() + o0[0]) / MX, LAT0 + (hy.ravel() + o0[1]) / MY) - z0).astype("<f4")
    (ter / f"uk_{NAME}_far_ground.f32").write_bytes(far.tobytes())
    scene.cover(verge["left"], verge["right"]).save(ter / f"uk_{NAME}_cover.bin", format="PNG", optimize=True)
    things = scene.things(verge["left"], verge["right"])
    things["water"] = [[[round(float(c), 1) for c in a_] for a_ in w_[1]] for w_ in site["water"]]      # the river runs under the track, not beside it
    things["buildings"] += scene.extra_stands(verge["left"], verge["right"], np.zeros(n), pit["side"], things["buildings"], most=4)
    b = int(pit["boxes_s_m"][len(pit["boxes_s_m"]) // 2] / ds) % n
    things["parked"] = scene.parked(p[b] + left[b] * (max(pit["outer_m"]) + 45), float(t[b]), things["buildings"])
    by = BY.strip()
    (geo / f"uk_{NAME}_scene.json").write_text(json.dumps({"_note": "Generated by tools/track/build_brooklands.py. ISO x, y [m] from the start line. Everything here is placed by hand (ASSUMED).",
                                                          "attribution": by, **things}, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    head = {"schema_version": 1, "_note": "Generated by tools/track/build_brooklands.py; edit that, not this file.", "attribution": meta["attribution"], "frame": meta["frame"],
            "track": f"track/geometry/uk_{NAME}.csv", "heights_file": f"uk_{NAME}_ground.f32",
            "format": "float32 little-endian, row-major [iy][ix]; node (ix, iy) at (x0 + ix*cell, y0 + iy*cell)", "x0_m": float(x0), "y0_m": float(y0), "cell_m": CELL, "nx": nx, "ny": ny,
            "far": {"file": f"uk_{NAME}_far_ground.f32", "x0_m": float(fx[0]), "y0_m": float(fy[0]), "cell_m": FAR_CELL, "nx": len(fx), "ny": len(fy)},
            "cover": {"file": f"uk_{NAME}_cover.bin", "cell_m": 2.0, "bands": ["tarmac", "gravel", "wood", "mown"], "zero": 128, "per_m": 127 / 8}}
    (ter / f"uk_{NAME}_ground.json").write_text(json.dumps(head, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    listed = geo / "uk_circuits.json"
    menu = json.loads(listed.read_text(encoding="utf-8"))
    menu["circuits"] = [r for r in menu["circuits"] if r["id"] != NAME] + [{"id": NAME, "title": "Brooklands", "layout": meta["layout"], "length_m": round(lap),
                       "height_range_m": meta["height_range_m"], "corners": len(corners),
                       "about": "The first banked circuit, as it was before 1939: 100 feet of concrete, bankings up to 8.7 m high. The only oval."}]
    listed.write_text(json.dumps(menu, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{lap:.0f} m, height {np.ptp(z):.1f} m, steepest {steep:.1f} %, bump {top * 100:.0f} cm, Finishing Straight {run[-1]:.0f} m, pieces at {at.round(0)}, ground {nx}x{ny}, "
          + ", ".join(f"{k} {len(v)}" for k, v in things.items() if isinstance(v, list)))
    if plan:
        draw(plan, rect, ground.reshape(ny, nx), p, left, half, line, things, site)


def things_by_hand(spot, at, line, u, o0):
    """Buildings, river, roads and woods, in metres from the start line. Everything ASSUMED: placed by hand from descriptions and old photographs."""
    away = np.array([-u[1], u[0]])                                        # left of the Finishing Straight, the side of the Clubhouse
    here = lambda s_, o: line[0] + u * s_ + away * o
    end = float(np.hypot(*(line[-1] - line[0])))

    def box(c, d, long, deep):
        d = np.array(d) / np.hypot(*d)
        w = np.array([-d[1], d[0]])
        return [list(c + d * a * long / 2 + w * b * deep / 2) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1))]

    def map_(x, y):                                                       # metres on the trace's own map
        return np.array([x, y], dtype=float) - o0

    build = []
    add = lambda kind, tall, c, d, long, deep: build.append([[kind, tall], box(c, d, long, deep)])
    add("office", 8.5, here(end - 190, 48), u, 34, 14)                    # Clubhouse, 1907
    for k in range(5):
        add("shed", 4.4, here(end - 260 - k * 34, 62), u, 28, 9)          # paddock sheds
        add("shed", 4.4, here(end - 260 - k * 34, 92), u, 28, 9)
    add("house", 5.0, here(end - 150, 78), u, 16, 9)
    for k in range(3):                                                    # aircraft works beside the Fork
        add("shed", 8.0, here(70 + k * 72, 66), u, 62, 34)
    add("shed", 7.0, here(110, 116), u, 90, 26)
    for k in range(5):                                                    # flying village, inside the Byfleet Banking
        c = spot(at[3] + 520 + k * 46, 62)
        add("shed", 6.0, c, spot(at[3] + 524 + k * 46, 62) - c, 26, 20)
    c = spot(at[3] + 860, 80)
    add("office", 7.5, c, spot(at[3] + 868, 80) - c, 26, 12)              # Aero Clubhouse, 1932
    for k, s_ in enumerate((at[0] + 300, at[0] + 370, at[0] + 440)):      # stands on Members' Hill
        c = spot(s_, 42)
        add("stand", 0, c, spot(s_ + 8, 42) - c, 46, 9)
    c = spot(at[2] + 180, -36)
    add("stand", 0, c, spot(at[2] + 190, -36) - c, 46, 9)

    river = [(400, 1010), (440, 890), (478, 780), (482, 700), (462, 560), (442, 380), (414, 200), (384, 60), (344, -20), (338, -90), (366, -160), (430, -250), (478, -320), (468, -400), (456, -480),
             (470, -640), (520, -800)]
    r = np.array([map_(*c) for c in river])
    d = np.r_[0, np.cumsum(np.hypot(*np.diff(r, axis=0).T))]
    f = np.arange(0, d[-1], 26.0)
    r = np.c_[gaussian_filter1d(np.interp(f, d, r[:, 0]), 1.2, mode="nearest"), gaussian_filter1d(np.interp(f, d, r[:, 1]), 1.2, mode="nearest")]
    side = np.gradient(r, axis=0)
    side = np.c_[-side[:, 1], side[:, 0]] / np.hypot(*side.T)[:, None] * 7.0
    lap = np.array([spot(v, 0) for v in np.arange(0, 4450, 8.0)])
    clear = cKDTree(np.vstack([lap, line])).query(r)[0] > HALF + 16
    water = [[0, [list(r[k] + side[k]), list(r[k + 1] + side[k + 1]), list(r[k + 1] - side[k + 1]), list(r[k] - side[k])]] for k in range(len(r) - 1) if clear[k] and clear[k + 1]]

    ring = lambda s0, s1, o0_, o1_: [list(spot(v, o0_)) for v in np.arange(s0, s1, 20)] + [list(spot(v, o1_)) for v in np.arange(s1, s0, -20)]
    wood = [[0, w + w[:1]] for w in (ring(at[0] + 60, at[0] + 620, -34, -150), ring(at[3] + 300, at[3] + 760, -40, -120), ring(at[3] + 1150, at[3] + 1560, -44, -130), ring(at[2] + 380, at[2] + 700, -70, -130),
                                     ring(at[0] + 330, at[0] + 560, 66, 120), ring(at[6] + 60, at[6] + 330, -40, -170))]
    drive = [[7.0, [list(here(end - 210, 34)), list(here(end - 430, 34))]], [6.0, [list(here(end - 240, 77)), list(here(end - 430, 77))]], [6.0, [list(here(30, 90)), list(here(290, 90))]],
             [8.0, [list(spot(at[3] + 500, 42)), list(spot(at[3] + 620, 44)), list(spot(at[3] + 740, 42)), list(spot(at[3] + 860, 60))]]]
    paved = [[0, [list(here(a, b)) for a, b in ((end - 430, 24), (end - 215, 24), (end - 215, 100), (end - 430, 100), (end - 430, 24))]]]
    trees = [list(spot(at[2] + v, -32)) for v in range(300, 820, 16)] + [list(here(v, -34)) for v in range(60, int(end) - 260, 22)]
    w = HALF
    strip = [list(line[0] - away * w), list(line[-1] - away * w), list(line[-1] + away * w), list(line[0] + away * w), list(line[0] - away * w)]
    return {"build": build, "water": [[0, a[1] + a[1][:1]] for a in water], "wood": wood, "road": drive, "paved": paved, "runoff": [[0, strip]],
            "fence": [[0, [list(spot(v, 34)) for v in np.arange(at[3] + 60, at[3] + 480, 10)]]], "spots": {"tree": trees, "lamp": [], "tower": []}}


def draw(path, rect, ground, p, left, half, line, things, site):
    """A plan, to check the places by eye."""
    f = 0.6
    size = (int((rect[2] - rect[0]) * f), int((rect[3] - rect[1]) * f))
    gy, gx = np.gradient(ground, CELL)
    sh = np.clip(0.6 - 2.0 * (gx - gy) * 0.7, 0, 1)
    im = Image.fromarray((np.dstack([sh * 0.75, sh * 0.85, sh * 0.6]) * 255).astype(np.uint8)).resize(size).transpose(Image.FLIP_TOP_BOTTOM)
    d = ImageDraw.Draw(im)
    at = lambda q: [((x - rect[0]) * f, size[1] - (y - rect[1]) * f) for x, y in q]
    for _, w in site["wood"]:
        d.line(at(w), fill=(20, 90, 20), width=2)
    for w in things["water"]:
        d.polygon(at(w), fill=(90, 140, 200))
    for o in (half, -half):
        d.line(at(np.vstack([p, p[:1]]) + np.vstack([left, left[:1]]) * o), fill=(250, 250, 250), width=2)
    d.line(at(line), fill=(230, 230, 220), width=int(2 * half * f))
    for b in things["buildings"]:
        x, y, a, ln, wd = b["r"]
        c, s = math.cos(a), math.sin(a)
        d.polygon(at([(x + c * i * ln / 2 - s * k * wd / 2, y + s * i * ln / 2 + c * k * wd / 2) for i, k in ((-1, -1), (1, -1), (1, 1), (-1, 1))]), fill=(200, 60, 40) if b["k"] != "stand" else (60, 60, 220))
    for v in things["parked"]:
        d.point(at([v[:2]]), fill=(0, 0, 0))
    d.ellipse([c - 5 if i < 2 else c + 5 for i, c in enumerate(at(p[:1])[0] * 2)], outline=(255, 0, 0), width=2)
    im.save(path)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--tiles", default=str(ROOT / "track/source/terrain_tiles"))
    ap.add_argument("--plan")
    a = ap.parse_args()
    build(a.tiles, a.plan)
