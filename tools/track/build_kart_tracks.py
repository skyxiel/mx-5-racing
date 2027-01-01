"""Daytona Milton Keynes, the kart track (ADR-270).

Usage:  python tools/track/build_kart_tracks.py                      build from the files in the repository
        python tools/track/build_kart_tracks.py --extract FILE.osm    take the track and its surroundings out of an OpenStreetMap file first

Writes the same files as build_uk_circuits.py, so the game loads them the same way: track/geometry/kt_<name>.csv/.json/_scene.json,
track/terrain/kt_<name>_ground.f32/.json, _far_ground.f32, _cover.bin, and the list track/geometry/kt_circuits.json.
Sources: RR-332. The centre line is OpenStreetMap way 160481719 (ODbL); the heights are the elevation tiles build_uk_circuits.py uses.
Its drawn line cuts the corners, so it is moved outwards there (WIDER). Width, start line and direction were checked by eye
against an aerial photograph, which is not part of this project; nothing is traced from it.
"""
import argparse
import gzip
import json
import math
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.spatial import cKDTree

import uk_scenery
from build_uk_circuits import FAR_CELL, FAR_ZOOM, HEIGHTS_BY, OSM_BY, SINK, Heights, lap_length, resample, spline
from uk_scenery import Scenery, extract_site

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "track/source/osm/kart_tracks_osm.json.gz"
DS, CELL, MARGIN, BLEND, BARRIER, FAR_REACH = 1.0, 4.0, 170.0, 14.0, 5.0, 2560.0
WIDER = 1.9          # [m] most the drawn line is moved outwards, in a hairpin
SITES = {
    "daytona_mk": {"title": "Daytona Milton Keynes", "layout": "Kart track", "way": "160481719", "width": 7.5, "published": 1360, "start": (-0.784688, 52.040215), "car_park": (-0.7853, 52.0413), "tent": (-0.7849, 52.04097),
                   "about": "The full-size track of the real kart centre, 1.1 km between the railway and the dual carriageway: hairpins, a chicane and a long flat-out run."}}


def extract(path):
    root = ET.parse(path).getroot()
    nodes = {n.get("id"): [round(float(n.get("lon")), 7), round(float(n.get("lat")), 7)] for n in root.iter("node")}
    out = {"attribution": "© OpenStreetMap contributors. Open Database Licence (ODbL) 1.0. https://www.openstreetmap.org/copyright", "tracks": {}}
    for name, s in SITES.items():
        rails = []
        for w in root.iter("way"):
            t = {x.get("k"): x.get("v") for x in w.iter("tag")}
            pts = [nodes[x.get("ref")] for x in w.iter("nd")]
            if w.get("id") == s["way"]:
                lap = pts[:-1]
            if t.get("railway") == "rail" and t.get("service") != "crossover":
                rails.append(pts)
        out["tracks"][name] = {"lap": lap, "rails": rails, "site": extract_site(path)}
    SOURCE.write_bytes(gzip.compress(json.dumps(out, ensure_ascii=False, separators=(",", ":")).encode(), 9, mtime=0))


def write_json(path, data, indent=None):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=indent, separators=None if indent else (",", ":")) + "\n", encoding="utf-8", newline="\n")


def bend(p, ds):
    d1 = (np.roll(p, -1, axis=0) - np.roll(p, 1, axis=0)) / (2 * ds)
    d2 = (np.roll(p, -1, axis=0) - 2 * p + np.roll(p, 1, axis=0)) / ds ** 2
    return d1, d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]


def build(name, src, heights, far_heights):
    s, c = SITES[name], src["tracks"][name]
    lon0, lat0 = s["start"]
    e2, a = 0.00669437999, 6378137.0
    w = 1 - e2 * math.sin(math.radians(lat0)) ** 2
    my, mx = math.radians(1) * a * (1 - e2) / w ** 1.5, math.radians(1) * a / math.sqrt(w) * math.cos(math.radians(lat0))
    to_xy = lambda q: (np.array(q) - [lon0, lat0]) * [mx, my]
    smooth = lambda p, m: np.c_[gaussian_filter1d(p[:, 0], m, mode="wrap"), gaussian_filter1d(p[:, 1], m, mode="wrap")]
    fine = smooth(resample(spline(to_xy(c["lap"]), 0.5), 0.5), 5)
    d1, k = bend(fine, 0.5)
    k = gaussian_filter1d(k, 8, mode="wrap")
    fine = smooth(fine + np.c_[d1[:, 1], -d1[:, 0]] * (WIDER * np.clip(k * 11, -1, 1))[:, None], 3)
    fine = np.roll(fine, -int(np.argmin(np.hypot(*fine.T))), axis=0)
    shift = fine[0].copy()                                  # the start line is the origin
    fine -= shift
    xy = lambda q: to_xy(q) - shift
    p = resample(fine, DS)
    n, length = len(p), lap_length(p)
    ds, width = length / n, s["width"]
    d1, curv = bend(p, ds)
    rmin = 1 / np.abs(curv).max()
    if rmin < width / 2 + 1.5:
        raise SystemExit(f"{name}: corner radius {rmin:.1f} m is too tight")
    ll = lambda q: (lon0 + (q[:, 0] + shift[0]) / mx, lat0 + (q[:, 1] + shift[1]) / my)
    z0 = float(heights.at(*ll(p[:1]))[0])
    z = gaussian_filter1d(heights.at(*ll(p)) - z0, 9 / ds, mode="wrap")
    lift = float(z[0])
    z -= lift
    grade = float(np.abs(np.roll(z, -1) - z).max() / ds * 100)
    geo, ter, out = ROOT / "track/geometry", ROOT / "track/terrain", f"kt_{name}"
    with open(geo / f"{out}.csv", "w", newline="\n") as f:
        f.write("s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad\n")
        for i in range(n):
            f.write(f"{i * ds:.3f},{p[i, 0]:.3f},{p[i, 1]:.3f},{z[i]:.3f},{width / 2:.2f},{width / 2:.2f},0.0\n")
    left = np.c_[-d1[:, 1], d1[:, 0]]
    x0, y0 = np.floor((p.min(axis=0) - MARGIN) / CELL) * CELL
    nx, ny = (np.ceil((p.max(axis=0) + MARGIN - [x0, y0]) / CELL).astype(int) + 1).tolist()
    rect = (x0, y0, x0 + (nx - 1) * CELL, y0 + (ny - 1) * CELL)
    scene = Scenery(c["site"], xy, rect, p, width / 2, left, ds, False)
    scene.lane, scene.pit = np.zeros_like(scene.paved), (1, 0, -1)          # no pit lane
    verge = {"left": scene.reach(1, BARRIER), "right": scene.reach(-1, BARRIER)}
    # Corners, numbered from the start line: bends of more than 30 degrees in all; two bends the same way with less than 22 m between are one.
    soft = gaussian_filter1d(curv, 4 / ds, mode="wrap")
    runs, i = [], 0
    while i < n:
        j = i
        while j < n and abs(soft[j]) > 1 / 60 and soft[j] * soft[i] > 0:
            j += 1
        if j - i > 3:
            if runs and soft[runs[-1][0]] * soft[i] > 0 and (i - runs[-1][1]) * ds < 22:
                runs[-1][1] = j
            else:
                runs.append([i, j])
        i = max(j, i + 1)
    corners = []
    for i, j in runs:
        if abs(soft[i:j].sum() * ds) > math.radians(30):
            at = i + int(np.argmax(np.abs(soft[i:j])))
            corners.append({"name": f"Turn {len(corners) + 1}", "s_m": round(at * ds, 1), "dir": "left" if soft[at] > 0 else "right"})
    note = "Generated by tools/track/build_kart_tracks.py; edit that, not this file."
    by, frame = f"{OSM_BY} {HEIGHTS_BY}", "ISO 8855 earth frame: x east, y north, z up; metres; origin on the start line"
    write_json(geo / f"{out}.json", {
        "schema_version": 1, "name": s["title"], "layout": s["layout"], "_note": note + " Not a survey and not endorsed by the track.", "attribution": by, "frame": frame, "origin_lon": lon0, "origin_lat": lat0,
        "closed": True, "length_m": round(length, 3), "published_length_m": s["published"], "sample_spacing_m": round(ds, 6), "sector_start_s_m": [0.0, round(length / 3, 3), round(2 * length / 3, 3)],
        "start_basis": "ESTIMATED: at the front of the painted grid", "min_radius_m": round(rmin, 2), "width_m": width, "width_status": "ESTIMATED", "bank_status": "ASSUMED (flat, 0 rad)",
        "height_range_m": round(float(np.ptp(z)), 1), "max_grade_pct": round(grade, 1), "corners": corners, "barrier_every": 2,
        "barrier_left_m": verge["left"], "barrier_right_m": verge["right"], "verge_left_m": verge["left"], "verge_right_m": verge["right"]})
    # Ground: the land, brought to under the road and the grass beside it.
    gx, gy = np.meshgrid(x0 + CELL * np.arange(nx), y0 + CELL * np.arange(ny))
    q = np.c_[gx.ravel(), gy.ravel()]
    land = heights.at(*ll(q)) - z0 - lift
    dist, j = cKDTree(p).query(q, k=12)
    weight = 1 / np.maximum(dist, 0.5) ** 4
    road = (z[j] * weight).sum(axis=1) / weight.sum(axis=1) - SINK
    side = np.sum((q - p[j[:, 0]]) * left[j[:, 0]], axis=1) > 0
    at = (j[:, 0] // 2) % len(verge["left"])
    flat = np.where(side, np.array(verge["left"])[at], np.array(verge["right"])[at])
    m = np.clip((dist[:, 0] - width / 2 - np.maximum(flat + 2.0, 6.0)) / BLEND, 0, 1)
    m = m * m * (3 - 2 * m)
    (ter / f"{out}_ground.f32").write_bytes((road * (1 - m) + land * m).astype("<f4").tobytes())
    fx, fy = np.arange(rect[0] - FAR_REACH, rect[2] + FAR_REACH + FAR_CELL, FAR_CELL), np.arange(rect[1] - FAR_REACH, rect[3] + FAR_REACH + FAR_CELL, FAR_CELL)
    hx, hy = np.meshgrid(fx, fy)
    (ter / f"{out}_far_ground.f32").write_bytes((far_heights.at(*ll(np.c_[hx.ravel(), hy.ravel()])) - z0 - lift).astype("<f4").tobytes())
    # The bed of the railway is stones.
    R = lambda v: [round(float(t), 1) for t in v]
    rails = []
    bed = []
    for r in c["rails"]:
        t = xy(r)
        d = np.r_[0, np.cumsum(np.hypot(*np.diff(t, axis=0).T))]
        g = np.linspace(0, d[-1], max(2, int(d[-1] / 8) + 1))
        t = np.c_[np.interp(g, d, t[:, 0]), np.interp(g, d, t[:, 1])]
        t = t[scene._in(t, each=True)]
        if len(t) > 3:
            rails.append([R(v) for v in t])
            bed.append(t)
    from PIL import Image, ImageDraw
    im = Image.new("1", scene.size)
    for t in bed:
        ImageDraw.Draw(im).line(scene._pix(t), fill=1, width=round(5.0 / scene.px))
    stones = np.array(im, dtype=bool)
    scene.gravel |= stones & ~scene.paved
    scene.wood &= ~stones
    scene.cover(verge["left"], verge["right"]).save(ter / f"{out}_cover.bin", format="PNG", optimize=True)
    things = scene.things(verge["left"], verge["right"], 230.0)
    things["parked"] = [v for v in scene.parked(xy([s["car_park"]])[0], -0.9, things["buildings"]) if v[3] < 2 and np.hypot(v[0] - xy([s["car_park"]])[0][0], v[1] - xy([s["car_park"]])[0][1]) < 130]
    # The big top beside the car park is a round tent and not a shed.
    tents = [b for b in things["buildings"] if b["k"] == "shed" and np.hypot(*(np.array(b["r"][:2]) - xy([s["tent"]])[0])) < 15]
    things["buildings"] = [b for b in things["buildings"] if b not in tents]
    write_json(geo / f"{out}_scene.json", {"_note": note, "attribution": OSM_BY, **things, "rails": rails, "tents": [b["r"][:2] + [round(b["r"][3] / 2, 1)] for b in tents]})
    write_json(ter / f"{out}_ground.json", {
        "schema_version": 1, "_note": note, "attribution": by, "frame": frame, "track": f"track/geometry/{out}.csv", "heights_file": f"{out}_ground.f32",
        "format": "float32 little-endian, row-major [iy][ix]; node (ix, iy) at (x0 + ix*cell, y0 + iy*cell)", "x0_m": float(x0), "y0_m": float(y0), "cell_m": CELL, "nx": nx, "ny": ny,
        "far": {"file": f"{out}_far_ground.f32", "x0_m": float(fx[0]), "y0_m": float(fy[0]), "cell_m": FAR_CELL, "nx": len(fx), "ny": len(fy)},
        "cover": {"file": f"{out}_cover.bin", "cell_m": uk_scenery.COVER, "bands": ["tarmac", "gravel", "wood", "mown"], "zero": 128, "per_m": 127 / 8}}, 1)
    print(f"{name} {length:.0f} m  rmin {rmin:.1f}  height {np.ptp(z):.1f} m  steepest {grade:.1f} %  ground {nx}x{ny}  rails {len(rails)}  " + "  ".join(f"{a} {len(b)}" for a, b in things.items()) + f"  barriers {min(verge['left'] + verge['right'])} to {max(verge['left'] + verge['right'])}, none at {(np.array(verge['left'] + verge['right']) == 0).sum()}")
    print("  " + ", ".join(f"{q['name'][5:]} {q['dir']} {q['s_m']:.0f}" for q in corners))
    return {"id": name, "title": s["title"], "layout": s["layout"], "length_m": round(length), "height_range_m": round(float(np.ptp(z)), 1), "corners": len(corners), "about": s["about"]}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--extract")
    ap.add_argument("--tiles", default=str(ROOT / "track/source/terrain_tiles"))
    a = ap.parse_args()
    if a.extract:
        extract(a.extract)
    src = json.loads(gzip.decompress(SOURCE.read_bytes()))
    h, far = Heights(a.tiles), Heights(a.tiles, FAR_ZOOM)
    write_json(ROOT / "track/geometry/kt_circuits.json", {"_note": "Kart tracks, generated by tools/track/build_kart_tracks.py.", "circuits": [build(n, src, h, far) for n in SITES]}, 1)


if __name__ == "__main__":
    sys.exit(main())
