"""13 British circuits: centre line, corner names, start line, land heights, and what lies and stands round them.

Usage:  python tools/track/build_uk_circuits.py [--extract OSM_DIR] [--tiles CACHE_DIR] [name ...]

--extract  read <OSM_DIR>/<name>.osm (OSM API 0.6 `map` calls round each site, not kept in the repository), pick the lap
           out of the race-track pieces and write track/source/osm/uk_circuits_osm.json. Only needed to refresh the shapes.
Then, for every circuit: track/geometry/uk_<name>.csv/.json, track/terrain/uk_<name>_ground.f32/.json and the list the
menus read, track/geometry/uk_circuits.json; the ground cover (track/terrain/uk_<name>_cover.bin, a PNG that Godot must not
import), the far hills and track/geometry/uk_<name>_scene.json come from uk_scenery.py. The same input always gives the same bytes.

Sources   Shapes, names, start lines: (c) OpenStreetMap contributors, ODbL 1.0 (the derived file above stays under it).
          Heights: Terrain Tiles (Mapzen/Tilezen, Terrarium format, zoom 15) from the AWS open data registry; see HEIGHTS_BY.
          Lap lengths to compare with: Wikipedia articles, read 2026-12-27.
ASSUMED   Road widths (one per circuit), no banking, no camber, kerbs and barriers. Not a survey.
"""
import argparse
import gzip
import heapq
import io
import json
import math
import sys
import urllib.request
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter1d, map_coordinates
from scipy.spatial import cKDTree

from uk_pits import PITS, lay_out
from uk_scenery import Scenery, extract_site

ROOT = Path(__file__).resolve().parents[2]
OSM_JSON = ROOT / "track/source/osm/uk_circuits_osm.json"
SCENE_JSON = ROOT / "track/source/osm/uk_scenery_osm.json.gz"
FAR_ZOOM, FAR_CELL, FAR_REACH = 12, 80.0, 2560.0
OSM_BY = "Track shape and corner names © OpenStreetMap contributors (ODbL 1.0)."
HEIGHTS_BY = ("Heights: Terrain Tiles by Mapzen, from the AWS open data registry. United Kingdom terrain data © Environment Agency copyright and/or "
              "database right 2015, all rights reserved. Europe terrain data produced using Copernicus data and information funded by the European Union "
              "(EU-DEM layers). Global GMTED2010 and SRTM terrain data courtesy of the U.S. Geological Survey.")
ZOOM, DS, CELL, MARGIN, BLEND, SHOULDER, SINK, BARRIER = 15, 2.0, 6.0, 260.0, 30.0, 6.0, 0.45, 12.0

# name: title, layout, published lap [m], assumed width [m], corners the lap must take (chicanes the race layout uses)
SITES = {
    "silverstone": ("Silverstone", "Grand Prix", 5891, 14.0, []),
    "brands_hatch": ("Brands Hatch", "Grand Prix", 3916, 11.0, []),
    "donington": ("Donington Park", "Grand Prix", 4020, 11.0, []),
    "oulton": ("Oulton Park", "International", 4307, 10.5, ["Britten's", "Hislop's", "Knickerbrook"]),
    "cadwell": ("Cadwell Park", "Full circuit", 3502, 9.5, []),
    "snetterton": ("Snetterton", "300", 4779, 11.0, []),
    "thruxton": ("Thruxton", "Full circuit", 3793, 11.0, []),
    "knockhill": ("Knockhill", "International", 2039, 10.0, []),
    "croft": ("Croft", "Full circuit", 3423, 10.5, []),
    "anglesey": ("Anglesey", "International", 3380, 11.0, []),
    "castle_combe": ("Castle Combe", "Full circuit with chicanes", 2977, 10.5, ["The Esses, Castle Combe Circuit", "Bobbies, Castle Combe Circuit"]),
    "goodwood": ("Goodwood", "Full circuit", 3862, 10.5, ["Chicane"]),
    "dunsfold": ("Dunsfold", "Test track lap", 2820, 11.0, []),
}


def metres(a, b):
    return math.hypot((b[0] - a[0]) * 111320 * math.cos(math.radians(a[1])), (b[1] - a[1]) * 111320)


# ------------------------------------------------------------------------------------------- the lap out of OSM --

def read_ways(path):
    root = ET.parse(path).getroot()
    nodes = {n.get("id"): (float(n.get("lon")), float(n.get("lat"))) for n in root.iter("node")}
    starts = [n.get("id") for n in root.iter("node") for t in n.iter("tag")
              if (t.get("k") == "raceway" and "start" in t.get("v")) or (t.get("k") == "name" and t.get("v") == "Start/Finish")]
    ways = []
    for w in root.iter("way"):
        t = {x.get("k"): x.get("v") for x in w.iter("tag")}
        name = t.get("name", "")
        if t.get("highway") != "raceway" or t.get("area") == "yes" or "kart" in (t.get("sport", "") + name).lower() or "pit lane" in name.lower():
            continue
        ways.append((w.get("id"), t, [x.get("ref") for x in w.iter("nd") if x.get("ref") in nodes]))
    return nodes, starts, ways


def pick_lap(nodes, starts, ways, length, must):
    """The one-way loop from the start line through the race-track pieces whose length is nearest to the published one."""
    on = sorted({a for _, _, r in ways for a in r})
    gates = {s if s in on else min(on, key=lambda a: metres(nodes[a], nodes[s])) for s in starts}
    use = defaultdict(int)
    for _, _, r in ways:
        for i, a in enumerate(r):
            use[a] += 2 if i in (0, len(r) - 1) or a in gates else 1
    out, back = defaultdict(list), defaultdict(list)
    for wid, t, r in ways:
        cut = [i for i, a in enumerate(r) if i in (0, len(r) - 1) or use[a] > 1]
        for i, j in zip(cut, cut[1:]):
            for seg, bar in ((r[i:j + 1], "-1"), (r[i:j + 1][::-1], "yes")):
                if t.get("oneway") != bar:
                    ln = sum(metres(nodes[a], nodes[b]) for a, b in zip(seg, seg[1:]))
                    out[seg[0]].append((seg[-1], ln, wid, t.get("name"), seg))
                    back[seg[-1]].append((seg[0], ln))
    found = []
    for gate in sorted(gates):
        home, queue = {gate: 0.0}, [(0.0, gate)]          # shortest way home from every junction
        while queue:
            d, at = heapq.heappop(queue)
            for a, ln in back[at]:
                if d + ln < home.get(a, 1e9):
                    home[a] = d + ln
                    heapq.heappush(queue, (d + ln, a))

        def walk(at, ln, path, seen):
            for step in out[at]:
                if ln + step[1] + home.get(step[0], 1e9) > length * 1.04 or (path and path[-1][4] == step[4][::-1]):
                    continue
                if step[0] == gate:
                    names = {p[3] for p in path + [step]}
                    pts = [nodes[a] for p in path + [step] for a in p[4][:-1]]
                    clockwise = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1])) < 0      # all of these run clockwise
                    if clockwise and abs(ln + step[1] - length) < 0.04 * length and all(m in names for m in must):
                        found.append((round(abs(ln + step[1] - length), 1), path + [step]))
                elif step[0] not in seen:
                    walk(step[0], ln + step[1], path + [step], seen | {step[0]})

        walk(gate, 0.0, [], {gate})
    return min(found, key=lambda f: (f[0], [p[2] for p in f[1]]))[1]


def pick_chain(nodes, ways):
    """Dunsfold: the lap crosses itself, so it is the route that uses every piece once, straightest on at each crossing."""
    left = {w[0]: w for w in ways}
    crooner, gambon = (next(w[2] for w in ways if w[1].get("name") == n) for n in ("Crooner", "Gambon"))
    first = next(w for w in ways if {w[2][0], w[2][-1]} & {crooner[0], crooner[-1]} and {w[2][0], w[2][-1]} & {gambon[0], gambon[-1]})
    seg = first[2] if first[2][-1] in (crooner[0], crooner[-1]) else first[2][::-1]
    path = []
    wid, tags = first[0], first[1]
    while True:
        del left[wid]
        path.append((seg[-1], sum(metres(nodes[a], nodes[b]) for a, b in zip(seg, seg[1:])), wid, tags.get("name"), seg))
        options = []
        for w in left.values():
            for s in (w[2], w[2][::-1]):
                if s[0] == seg[-1]:
                    a, b, c = nodes[seg[-2]], nodes[seg[-1]], nodes[s[1]]
                    turn = abs((math.atan2(c[1] - b[1], (c[0] - b[0]) * 0.63) - math.atan2(b[1] - a[1], (b[0] - a[0]) * 0.63) + math.pi) % (2 * math.pi) - math.pi)
                    options.append((turn, w[0], w[1], s))
        if not options:
            return path
        _, wid, tags, seg = min(options, key=lambda o: o[0])


def extract(folder):
    out = {"attribution": OSM_BY, "licence": "Open Database Licence 1.0, https://opendatacommons.org/licenses/odbl/1-0/",
           "note": "Derived from OSM API 0.6 `map` calls of 2026-12-27 by tools/track/build_uk_circuits.py --extract. lon, lat in driving order.", "circuits": {}}
    for name, (_, _, length, _, must) in SITES.items():
        nodes, starts, ways = read_ways(Path(folder) / f"{name}.osm")
        guess = not starts and name != "dunsfold"
        if guess:                                         # Cadwell: the start is on the straight before Coppice
            starts = [next(w[2][0] for w in ways if w[1].get("name") == "Coppice")]
        lap = pick_chain(nodes, ways) if name == "dunsfold" else pick_lap(nodes, starts, ways, length, must)
        ids = [a for p in lap for a in p[4][:-1]]
        pts = [nodes[a] for a in ids]
        at = [i for i, a in enumerate(ids) if a in starts]
        if name == "dunsfold":
            start, how = 0, "ASSUMED: after Gambon, the last corner (Wikipedia: the lap starts on the perimeter road before Crooner)"
        elif guess:
            start, how = at[-1], "ASSUMED: start of the piece named Coppice; no start line in OSM"
        elif at:
            start, how = at[-1], "OSM start-finish node"
        else:
            start, dist = min(((i, metres(nodes[s], p)) for s in starts for i, p in enumerate(pts)), key=lambda x: x[1])
            how = f"nearest point to the OSM start node, {dist:.0f} m away"
        corners, k = [], 0
        for p in lap:
            if p[3]:
                corners.append({"name": p[3].split(",")[0].split(".")[0] if "Combe" in p[3] or "Goodwood Motor" in p[3] else p[3], "from": k, "count": len(p[4]) - 1})
            k += len(p[4]) - 1
        out["circuits"][name] = {"way_ids": [int(p[2]) for p in lap], "start_index": start, "start_basis": how, "corners": corners,
                                 "lon_lat": [[round(a, 7), round(b, 7)] for a, b in pts]}
        print(f"{name}: {len(pts)} points, start: {how}")
        way = str(PITS[name][0])
        root = ET.parse(Path(folder) / f"{name}.osm").getroot()
        refs = [x.get("ref") for w in root.iter("way") if w.get("id") == way for x in w.iter("nd")]
        if refs:
            out["circuits"][name]["pit_lon_lat"] = [[round(c, 7) for c in nodes[r]] for r in refs]
    sites = {"attribution": OSM_BY, "licence": out["licence"], "circuits": {n: extract_site(Path(folder) / f"{n}.osm") for n in SITES}}
    SCENE_JSON.write_bytes(gzip.compress(json.dumps(sites, ensure_ascii=False, separators=(",", ":")).encode(), 9, mtime=0))
    OSM_JSON.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")


# ----------------------------------------------------------------------------------------------------- heights --

class Heights:
    def __init__(self, cache, zoom=ZOOM):
        self.cache, self.tiles, self.zoom = Path(cache), {}, zoom

    def tile(self, x, y):
        if (x, y) not in self.tiles:
            f = self.cache / f"{self.zoom}_{x}_{y}.png"
            if not f.exists():
                self.cache.mkdir(parents=True, exist_ok=True)
                with urllib.request.urlopen(f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{self.zoom}/{x}/{y}.png", timeout=30) as r:
                    f.write_bytes(r.read())
            a = np.asarray(Image.open(io.BytesIO(f.read_bytes())).convert("RGB"), dtype=np.float64)
            self.tiles[(x, y)] = a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768
        return self.tiles[(x, y)]

    def at(self, lon, lat):
        n = 2 ** self.zoom * 256
        u = (np.asarray(lon) + 180) / 360 * n - 0.5
        v = (1 - np.arcsinh(np.tan(np.radians(lat))) / math.pi) / 2 * n - 0.5
        x0, y0 = int(u.min()) // 256, int(v.min()) // 256
        x1, y1 = int(u.max() + 1) // 256, int(v.max() + 1) // 256
        from concurrent.futures import ThreadPoolExecutor
        want = [(x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1)]
        with ThreadPoolExecutor(8) as ex:
            list(ex.map(lambda t: self.tile(*t), want))
        big = np.block([[self.tile(x, y) for x in range(x0, x1 + 1)] for y in range(y0, y1 + 1)])
        return map_coordinates(big, [v - y0 * 256, u - x0 * 256], order=1, mode="nearest")


# ------------------------------------------------------------------------------------------------ one circuit --

def spline(p, step):
    """Closed centripetal Catmull-Rom through the OSM points: rounds the corners of the drawing without overshooting."""
    n, out = len(p), []
    for i in range(n):
        q = [p[(i + k) % n] for k in (-1, 0, 1, 2)]
        t = [0.0]
        for a, b in zip(q, q[1:]):
            t.append(t[-1] + max(np.hypot(*(b - a)), 1e-6) ** 0.5)
        for s in np.linspace(t[1], t[2], max(2, int(np.hypot(*(q[2] - q[1])) / step) + 1), endpoint=False):
            A = [((t[k + 1] - s) * q[k] + (s - t[k]) * q[k + 1]) / (t[k + 1] - t[k]) for k in range(3)]
            B = [((t[k + 2] - s) * A[k] + (s - t[k]) * A[k + 1]) / (t[k + 2] - t[k]) for k in range(2)]
            out.append(((t[2] - s) * B[0] + (s - t[1]) * B[1]) / (t[2] - t[1]))
    return np.array(out)


def resample(p, step):
    q = np.vstack([p, p[:1]])
    s = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]
    n = int(round(s[-1] / step))
    at = np.arange(n) * s[-1] / n
    return np.c_[np.interp(at, s, q[:, 0]), np.interp(at, s, q[:, 1])]


def lap_length(p):
    return float(np.hypot(*(np.roll(p, -1, axis=0) - p).T).sum())


def build(name, src, heights, far_heights, sites):
    title, layout, published, width, _ = SITES[name]
    c = src["circuits"][name]
    ll = np.array(c["lon_lat"])
    k = c["start_index"]
    lon0, lat0 = ll[k]
    # Flat map round the start line (WGS84 radii): under 1 cm off over 2 km.
    e2, a = 0.00669437999, 6378137.0
    w = 1 - e2 * math.sin(math.radians(lat0)) ** 2
    my, mx = math.radians(1) * a * (1 - e2) / w ** 1.5, math.radians(1) * a / math.sqrt(w) * math.cos(math.radians(lat0))
    xy = np.roll(np.c_[(ll[:, 0] - lon0) * mx, (ll[:, 1] - lat0) * my], -k, axis=0)
    fine = resample(spline(xy, 1.0), 1.0)
    fine = np.c_[gaussian_filter1d(fine[:, 0], 5, mode="wrap"), gaussian_filter1d(fine[:, 1], 5, mode="wrap")]
    p = resample(fine, DS)
    n, L = len(p), lap_length(p)
    ds = L / n
    z0 = float(heights.at([lon0], [lat0])[0])
    # Bridges, trees and pixels are smoothed out along the lap.
    z = gaussian_filter1d(heights.at(lon0 + p[:, 0] / mx, lat0 + p[:, 1] / my) - z0, 14.0 / ds, mode="wrap")
    if name == "dunsfold":      # where the lap crosses itself both passes need one height
        t = cKDTree(p)
        for i in range(n):
            near = [j for j in t.query_ball_point(p[i], 12) if min(abs(i - j), n - abs(i - j)) > 60 / ds]
            if near:
                z[i] = 0.5 * (z[i] + z[near].mean())
        z = gaussian_filter1d(z, 10.0 / ds, mode="wrap")
    z -= z[0]
    d1 = (np.roll(p, -1, axis=0) - np.roll(p, 1, axis=0)) / (2 * ds)
    d2 = (np.roll(p, -1, axis=0) - 2 * p + np.roll(p, 1, axis=0)) / ds ** 2
    curv = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
    rmin = 1 / np.abs(curv).max()
    if rmin < 0.5 * width + 2.5:
        raise SystemExit(f"{name}: corner radius {rmin:.1f} m is too tight for a {width} m road")
    grade = np.abs(np.roll(z, -1) - z).max() / ds * 100
    s = np.arange(n) * ds
    geo, ter = ROOT / "track/geometry", ROOT / "track/terrain"
    with open(geo / f"uk_{name}.csv", "w", newline="\n") as f:
        f.write("s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad\n")
        for i in range(n):
            f.write(f"{s[i]:.3f},{p[i, 0]:.3f},{p[i, 1]:.3f},{z[i]:.3f},{width / 2:.2f},{width / 2:.2f},0.0\n")
    tree = cKDTree(p)
    # Barriers: at least BARRIER m outside each edge, past the run-off; closer where something else is close; 0 = none.
    left = np.c_[-d1[:, 1], d1[:, 0]]
    x0, y0 = np.floor((p.min(axis=0) - MARGIN) / CELL) * CELL
    nx, ny = (np.ceil((p.max(axis=0) + MARGIN - [x0, y0]) / CELL).astype(int) + 1).tolist()
    rect = (x0, y0, x0 + (nx - 1) * CELL, y0 + (ny - 1) * CELL)
    to_xy = lambda q: (np.array(q) - [lon0, lat0]) * [mx, my]
    scene = Scenery(sites["circuits"][name], to_xy, rect, p, width / 2, left, ds, name == "dunsfold")
    verge = {"left": scene.reach(1, BARRIER), "right": scene.reach(-1, BARRIER)}
    side = "left" if PITS[name][1] > 0 else "right"
    pit, verge[side], lane = lay_out(name, to_xy(c["pit_lon_lat"]) if "pit_lon_lat" in c else None, p, left, ds, width / 2, scene, verge[side])
    scene.add_pit(lane, pit["side"], pit["from_i"], len(pit["mid_m"]))
    fence = verge if name != "dunsfold" else {k: [0.0] * len(v) for k, v in verge.items()}      # an airfield has none
    corners = []
    for q in c["corners"]:
        ids = [(q["from"] + i - k) % len(xy) for i in range(q["count"] + 1)]
        at = tree.query(xy[ids])[1]
        span = int((at[-1] - at[0]) % n)
        run = (at[0] + np.arange(span + 1)) % n
        apex = int(run[np.argmax(np.abs(curv[run]))])
        if abs(curv[apex]) > 1 / 400:                     # straights have names too: no board for those
            corners.append({"name": q["name"], "s_m": round(float(s[apex]), 1), "dir": "left" if curv[apex] > 0 else "right"})
    seen = {}
    for q in sorted(corners, key=lambda q: q["s_m"]):
        if q["name"] not in seen:
            seen[q["name"]] = q
    meta = {"schema_version": 1, "name": title, "layout": layout,
            "_note": "Generated by tools/track/build_uk_circuits.py; edit that, not this file. Not a survey and not endorsed by the circuit.",
            "attribution": f"{OSM_BY} {HEIGHTS_BY}", "frame": "ISO 8855 earth frame: x east, y north, z up; metres; origin on the start line",
            "origin_lon": lon0, "origin_lat": lat0, "origin_height_m": round(z0, 2), "closed": True, "length_m": round(L, 3), "published_length_m": published,
            "sample_spacing_m": round(ds, 6), "sector_start_s_m": [0.0, round(L / 3, 3), round(2 * L / 3, 3)], "start_basis": c["start_basis"],
            "min_radius_m": round(rmin, 2), "width_m": width, "width_status": "ASSUMED", "bank_status": "ASSUMED (flat, 0 rad)",
            "height_range_m": round(float(np.ptp(z)), 1), "max_grade_pct": round(float(grade), 1), "corners": list(seen.values()), "barrier_every": 2, "barrier_left_m": fence["left"], "barrier_right_m": fence["right"],
            "verge_left_m": verge["left"], "verge_right_m": verge["right"], "pit": pit}
    (geo / f"uk_{name}.json").write_text(json.dumps(meta, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")

    # Ground: the land, brought to under the road and its grass verge (CircuitDressing draws the verge itself). Between two stretches the nearer one wins.
    gx, gy = np.meshgrid(x0 + CELL * np.arange(nx), y0 + CELL * np.arange(ny))
    q = np.c_[gx.ravel(), gy.ravel()]
    land = heights.at(lon0 + q[:, 0] / mx, lat0 + q[:, 1] / my) - z0
    off = float(np.median(land[tree.query(q)[0] < 6])) - float(np.median(z))
    dist, j = tree.query(q, k=12)
    weight = 1 / np.maximum(dist, 0.5) ** 4
    road = (z[j] * weight).sum(axis=1) / weight.sum(axis=1) - SINK
    # The level strip reaches just past the barrier on each side.
    side = np.sum((q - p[j[:, 0]]) * left[j[:, 0]], axis=1) > 0
    k2 = (j[:, 0] // 2) % len(verge["left"])
    flat = np.where(side, np.array(verge["left"])[k2], np.array(verge["right"])[k2])
    edge = np.maximum(dist[:, 0] - width / 2 - np.maximum(flat + 2.0, SHOULDER), 0) / BLEND
    m = np.clip(edge, 0, 1) ** 2 * (3 - 2 * np.clip(edge, 0, 1))
    g = (road * (1 - m) + (land - off) * m).astype("<f4")
    (ter / f"uk_{name}_ground.f32").write_bytes(g.tobytes())
    # The hills beyond, coarse: only the horizon.
    fx, fy = np.arange(rect[0] - FAR_REACH, rect[2] + FAR_REACH + FAR_CELL, FAR_CELL), np.arange(rect[1] - FAR_REACH, rect[3] + FAR_REACH + FAR_CELL, FAR_CELL)
    hx, hy = np.meshgrid(fx, fy)
    far = (far_heights.at(lon0 + hx.ravel() / mx, lat0 + hy.ravel() / my) - z0 - off).astype("<f4")
    (ter / f"uk_{name}_far_ground.f32").write_bytes(far.tobytes())
    scene.cover(verge["left"], verge["right"]).save(ter / f"uk_{name}_cover.bin", format="PNG", optimize=True)
    things = scene.things(verge["left"], verge["right"])
    if name != "dunsfold":
        things["buildings"] += scene.extra_stands(verge["left"], verge["right"], curv, pit["side"], things["buildings"])
    at = pit["boxes_s_m"][len(pit["boxes_s_m"]) // 2]
    i = int(round(at / ds)) % n
    f = p[(i + 3) % n] - p[i - 3]
    things["parked"] = scene.parked(p[i] + left[i] * pit["side"] * (max(pit["outer_m"]) + 45), math.atan2(f[1], f[0]), things["buildings"])
    things = {"_note": "Generated by tools/track/build_uk_circuits.py (uk_scenery.py). ISO x, y [m] from the start line.", "attribution": OSM_BY, **things}
    (geo / f"uk_{name}_scene.json").write_text(json.dumps(things, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    head = {"schema_version": 1, "_note": "Generated by tools/track/build_uk_circuits.py; edit that, not this file.", "attribution": meta["attribution"], "frame": meta["frame"],
            "track": f"track/geometry/uk_{name}.csv", "heights_file": f"uk_{name}_ground.f32",
            "format": "float32 little-endian, row-major [iy][ix]; node (ix, iy) at (x0 + ix*cell, y0 + iy*cell)", "x0_m": float(x0), "y0_m": float(y0), "cell_m": CELL, "nx": nx, "ny": ny, 
            "far": {"file": f"uk_{name}_far_ground.f32", "x0_m": float(fx[0]), "y0_m": float(fy[0]), "cell_m": FAR_CELL, "nx": len(fx), "ny": len(fy)},
            "cover": {"file": f"uk_{name}_cover.bin", "cell_m": 2.0, "bands": ["tarmac", "gravel", "wood", "mown"], "zero": 128, "per_m": 127 / 8},
            **({"sea_level_m": round(-z0 - off, 2)} if sites["circuits"][name].get("coast") else {})}
    (ter / f"uk_{name}_ground.json").write_text(json.dumps(head, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    area = 0.5 * float(np.sum(p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1]))
    print(f"{name:13s} {L:6.0f} m ({100 * (L / published - 1):+.1f} %)  rmin {rmin:5.1f}  height {np.ptp(z):5.1f} m  steepest {grade:4.1f} %  {'clockwise' if area < 0 else 'ANTICLOCKWISE'}  ground {nx}x{ny}  corners {len(seen)}  " + "  ".join(f"{k} {len(v)}" for k, v in things.items() if isinstance(v, list)) + f"  widest run-off {max(verge['left'] + verge['right'])}")
    return {"id": name, "title": title, "layout": layout, "length_m": round(L), "height_range_m": meta["height_range_m"], "corners": len(seen)}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--extract")
    ap.add_argument("--tiles", default=str(ROOT / "track/source/terrain_tiles"))
    ap.add_argument("names", nargs="*")
    a = ap.parse_args()
    if a.extract:
        extract(a.extract)
    src = json.loads(OSM_JSON.read_text(encoding="utf-8"))
    h, far = Heights(a.tiles), Heights(a.tiles, FAR_ZOOM)
    sites = json.loads(gzip.decompress(SCENE_JSON.read_bytes()))
    rows = [build(n, src, h, far, sites) for n in (a.names or SITES)]
    if not a.names:
        listed = json.loads((ROOT / "track/geometry/uk_circuits.json").read_text(encoding="utf-8"))["circuits"]
        rows += [r for r in listed if r["id"] not in SITES]          # Brooklands has its own tool
        (ROOT / "track/geometry/uk_circuits.json").write_text(json.dumps({"_note": "Menu list, generated by tools/track/build_uk_circuits.py.", "circuits": rows}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    sys.exit(main())
