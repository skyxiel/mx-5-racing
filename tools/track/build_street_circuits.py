"""Three street circuits: London, Monaco and the Tokyo bayside expressway. Road line, land, water, buildings, trees.

Usage:  python tools/track/build_street_circuits.py [--tiles CACHE_DIR] [london|monaco|tokyo ...]

Reads track/source/osm/street_osm.json.gz (made by street_source.py) and writes the same files as the British circuits, so the game
loads them the same way: track/geometry/st_<name>.csv/.json/_scene.json, track/terrain/st_<name>_ground.*, _far_ground.f32, _cover.bin,
and the list track/geometry/st_circuits.json. The same input always gives the same bytes.

REAL      Street lines, building outlines, water, parks and trees: (c) OpenStreetMap contributors, ODbL 1.0, through Overture Maps.
          London's lap is our own layout on real streets. Monaco's lap follows the harbour-front streets of the well-known race.
          Tokyo uses both real carriageways of the bayside expressway; the two turns that join them are made up.
ASSUMED   Road widths, walls, kerbs, no camber, all of Monaco's and Tokyo's road heights (see `levels`), heights of buildings the map
          gives none for, everything about how things look. Not a survey, and not endorsed by any city, venue or event.
"""
import argparse
import gzip
import json
import math
import sys

import numpy as np
import shapely
import shapely.geometry
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter1d
from scipy.spatial import cKDTree

from build_uk_circuits import BLEND, CELL, DS, FAR_CELL, FAR_REACH, FAR_ZOOM, HEIGHTS_BY, ROOT, SINK, Heights, lap_length, resample, spline
from uk_scenery import REACH

SOURCE = ROOT / "track/source/osm/street_osm.json.gz"
BY = "Streets, buildings, water and trees © OpenStreetMap contributors (ODbL 1.0), Overture Maps Foundation."
HEADROOM = 5.6                           # [m] from the road to a tunnel's ceiling
GRADE, TRENCH, TUNNEL, BRIDGE, GALLERY = range(5)
KINDS = ["grade", "trench", "tunnel", "bridge", "gallery"]

SITES = {
    "london": {
        "title": "London", "layout": "Embankment to the Mall", "width": 11.0, "wall": 1.8, "margin": 330.0, "reach": 420.0, "sigma": 4.0, "pixel": 2.0,
        "about": "Our own street circuit: up the Embankment beside the river, along the Strand, through the arch to the Mall, round the park and past the clock tower.",
        "points": [
            (-0.12327, 51.50464), (-0.12298, 51.50544), (-0.12263, 51.50623), (-0.12200, 51.50707), (-0.12132, 51.50786), (-0.12078, 51.50842),
            (-0.11997, 51.50897), (-0.11895, 51.50955), (-0.11794, 51.50995), (-0.11675, 51.51032), (-0.11565, 51.51059), (-0.11520, 51.51086),
            (-0.11455, 51.51109), (-0.11391, 51.51124), (-0.11388, 51.51160), (-0.11410, 51.51202), (-0.11438, 51.51255), (-0.11489, 51.51271),
            (-0.11591, 51.51246), (-0.11701, 51.51205), (-0.11811, 51.51162), (-0.11916, 51.51127), (-0.12105, 51.51058), (-0.12285, 51.50986),
            (-0.12420, 51.50920), (-0.12530, 51.50865), (-0.12623, 51.50820), (-0.12708, 51.50775), (-0.12772, 51.50735), (-0.12835, 51.50692),
            (-0.12945, 51.50642), (-0.13046, 51.50599), (-0.13063, 51.50572), (-0.13012, 51.50553), (-0.12956, 51.50517), (-0.12928, 51.50449),
            (-0.12901, 51.50375), (-0.12914, 51.50333), (-0.12951, 51.50285), (-0.12968, 51.50233), (-0.12978, 51.50148), (-0.12948, 51.50126),
            (-0.12877, 51.50121), (-0.12762, 51.50113), (-0.12708, 51.50105), (-0.12623, 51.50101), (-0.12445, 51.50098), (-0.12413, 51.50122),
            (-0.12403, 51.50201), (-0.12369, 51.50317)],
        "land_min": 5.0, "water": 1.6, "z_sigma": 45.0, "tall": 20.0,
        "corners": [("Temple", -0.11400, 51.51124), ("Strand", -0.11445, 51.51262), ("Charing Cross", -0.12750, 51.50748), ("The Mall", -0.13063, 51.50580),
                    ("Horse Guards", -0.12930, 51.50455), ("Great George Street", -0.12970, 51.50135), ("Bridge Street", -0.12420, 51.50103)],
        "drop": [(-0.12461, 51.50071), (-0.11955, 51.50330)],     # the tower and the wheel: our own models stand there
        "marks": [{"k": "clock_tower", "at": (-0.12461, 51.50071)}, {"k": "wheel", "at": (-0.11955, 51.50330), "yaw": 1.45}, {"k": "column", "at": (-0.12793, 51.50773)},
                  {"k": "gate", "on": (-0.12860, 51.50681)}],
    },
    "monaco": {
        "title": "Monaco", "layout": "Harbour streets", "width": 10.0, "wall": 1.2, "margin": 330.0, "reach": 480.0, "sigma": 3.0, "pixel": 2.0, "published": 3337,
        "about": "The famous harbour streets: up the hill to the casino, down to the hairpin, through the tunnel and along the quay. Barely room for two cars side by side.",
        "points": [
            (7.42118, 43.73523), (7.42115, 43.73568), (7.42119, 43.73607), (7.42129, 43.73643), (7.42142, 43.73669), (7.42162, 43.73691),
            (7.42186, 43.73698), (7.42220, 43.73703), (7.42265, 43.73708), (7.42346, 43.73723), (7.42418, 43.73738), (7.42490, 43.73745),
            (7.42544, 43.73764), (7.42593, 43.73778), (7.42643, 43.73788), (7.42697, 43.73792), (7.42742, 43.73804), (7.42774, 43.73825),
            (7.42785, 43.73848), (7.42780, 43.73877), (7.42765, 43.73903), (7.42735, 43.73929), (7.42722, 43.73951), (7.42731, 43.73972),
            (7.42760, 43.74001), (7.42789, 43.74028), (7.42819, 43.74050), (7.42850, 43.74082), (7.42873, 43.74106), (7.42895, 43.74099),
            (7.42901, 43.74076), (7.42920, 43.74060), (7.42934, 43.74042), (7.42947, 43.74024), (7.42963, 43.74019), (7.42975, 43.74028),
            (7.42967, 43.74042), (7.42947, 43.74059), (7.42935, 43.74076), (7.42944, 43.74090), (7.42980, 43.74101), (7.43012, 43.74108),
            (7.43033, 43.74095), (7.43035, 43.74050), (7.43030, 43.74004), (7.43012, 43.73952), (7.42985, 43.73903), (7.42949, 43.73861),
            (7.42908, 43.73831), (7.42859, 43.73804), (7.42796, 43.73779), (7.42733, 43.73756), (7.42679, 43.73741), (7.42580, 43.73726),
            (7.42490, 43.73717), (7.42418, 43.73710), (7.42373, 43.73706), (7.42346, 43.73698), (7.42310, 43.73687), (7.42260, 43.73681),
            (7.42223, 43.73674), (7.42205, 43.73656), (7.42186, 43.73627), (7.42179, 43.73591), (7.42181, 43.73552), (7.42197, 43.73526),
            (7.42220, 43.73506), (7.42231, 43.73471), (7.42239, 43.73432), (7.42234, 43.73402), (7.42243, 43.73373), (7.42260, 43.73337),
            (7.42288, 43.73309), (7.42319, 43.73289), (7.42343, 43.73274), (7.42344, 43.73256), (7.42319, 43.73243), (7.42288, 43.73238),
            (7.42259, 43.73240), (7.42238, 43.73253), (7.42225, 43.73276), (7.42197, 43.73311), (7.42175, 43.73350), (7.42152, 43.73399),
            (7.42135, 43.73445), (7.42124, 43.73487)],
        # ESTIMATED road heights [m above the sea] at points along the lap: the public height map is too coarse for this cliff.
        "levels": [(7.42118, 43.73523, 6.5), (7.42162, 43.73691, 8.5), (7.42418, 43.73738, 23.0), (7.42643, 43.73788, 37.0), (7.42774, 43.73825, 41.0), (7.42722, 43.73951, 44.0),
                   (7.42819, 43.74050, 40.0), (7.42895, 43.74103, 33.0), (7.42934, 43.74042, 26.0), (7.42967, 43.74020, 22.5), (7.42947, 43.74059, 19.0), (7.43012, 43.74108, 11.0),
                   (7.43030, 43.74004, 9.5), (7.42908, 43.73831, 8.0), (7.42679, 43.73741, 6.0), (7.42373, 43.73706, 3.6), (7.42205, 43.73656, 3.2), (7.42231, 43.73471, 3.0),
                   (7.42343, 43.73274, 3.2), (7.42238, 43.73253, 5.0), (7.42152, 43.73399, 5.8)],
        "land_min": 2.4, "water": 0.0, "z_sigma": 18.0, "tall": 24.0,
        "gallery": [((7.43035, 43.74050), (7.42859, 43.73804))],
        "corners": [("Chapel", 7.42170, 43.73695), ("Hill Top", 7.42774, 43.73825), ("Casino", 7.42722, 43.73951), ("Garden", 7.42881, 43.74106), ("Hairpin", 7.42967, 43.74020),
                    ("Seafront", 7.43016, 43.74107), ("Tunnel", 7.42940, 43.73855), ("Chicane", 7.42359, 43.73703), ("Harbour", 7.42211, 43.73663), ("Pool", 7.42216, 43.73503),
                    ("Old Port", 7.42346, 43.73266), ("Last Corner", 7.42238, 43.73253)],
        "marks": [{"k": "yachts"}],
    },
    "tokyo": {
        "title": "Tokyo Bayside Expressway", "layout": "Both carriageways", "width": 12.6, "wall": 1.1, "margin": 300.0, "reach": 300.0, "sigma": 9.0, "pixel": 3.0,
        "about": "Flat out on Tokyo's bayside expressway: along the bay, down through the tunnel under the harbour, round and back on the other side.",
        "land_flat": 4.0, "land_min": 4.0, "water": 0.0, "z_sigma": 60.0, "tall": 14.0,
        "corners": [("West Turn", 139.7557, 35.6108), ("East Turn", 139.8040, 35.6420)],
        "marks": [{"k": "bay_bridge", "xy": (-1700.0, 250.0), "yaw": 0.785}, {"k": "red_tower", "xy": (-1560.0, -40.0)}],          # nearer the road than the real ones, to be seen from it
    },
}


def mercator(lon0, lat0):
    e2, a = 0.00669437999, 6378137.0
    w = 1 - e2 * math.sin(math.radians(lat0)) ** 2
    return np.array([math.radians(1) * a / math.sqrt(w) * math.cos(math.radians(lat0)), math.radians(1) * a * (1 - e2) / w ** 1.5])


def bend(p, ds):
    d1 = (np.roll(p, -1, axis=0) - np.roll(p, 1, axis=0)) / (2 * ds)
    d2 = (np.roll(p, -1, axis=0) - 2 * p + np.roll(p, 1, axis=0)) / ds ** 2
    return (d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / np.hypot(*d1.T) ** 3


def round_off(fine, sigma, rmin):
    """Smooth the drawn line; corners that stay tighter than rmin get more, and only those."""
    p = resample(np.c_[gaussian_filter1d(fine[:, 0], sigma, mode="wrap"), gaussian_filter1d(fine[:, 1], sigma, mode="wrap")], 1.0)
    for _ in range(600):
        tight = np.abs(bend(p, 1.0)) > 1 / rmin
        if not tight.any():
            break
        w = np.clip(gaussian_filter1d(tight.astype(float), 5, mode="wrap") * 4, 0, 1)[:, None]
        q = np.c_[gaussian_filter1d(p[:, 0], 3, mode="wrap"), gaussian_filter1d(p[:, 1], 3, mode="wrap")]
        p = resample(p + (q - p) * w, 1.0)
    return p


def expressway(lane, to_xy):
    """Out on one carriageway, back on the other. Each end is a made-up turn: the road swings out to its left, then round to the right."""
    west, east = to_xy(lane["west"]), to_xy(lane["east"])
    east = east[east[:, 0] > west[-1, 0] + 60]            # both ends level with each other
    west = west[west[:, 0] < east[-1, 0] - 60]

    def turn(a, b, r=34.0):
        u = (a[-1] - a[-2]) / np.hypot(*(a[-1] - a[-2])) - (b[1] - b[0]) / np.hypot(*(b[1] - b[0]))
        u /= np.hypot(*u)
        left, c = np.array([-u[1], u[0]]), (a[-1] + b[0]) / 2 + u * 110.0
        return [c + r * (math.cos(t) * left + math.sin(t) * u) for t in np.radians([-8, 22, 56, 90, 124, 158, 188])]
    pts = np.vstack([west, turn(west, east), east, turn(east, west)])
    out = []
    for a, b in zip(pts, np.roll(pts, -1, axis=0)):       # the map's straights have few points of their own
        n = max(1, int(np.hypot(*(b - a)) / 40))
        out += [a + (b - a) * k / n for k in range(n)]
    out = np.array(out)
    return np.roll(out, -int(np.argmin(np.hypot(*(out - (west[0] + (west[-1] - west[0]) * 0.17)).T))), axis=0)


def polys(rows, to_xy):
    out = []
    for r in rows:
        g = shapely.make_valid(shapely.Polygon(to_xy(r)))
        out += [q for q in getattr(g, "geoms", [g]) if q.geom_type == "Polygon" and q.area > 1]
    return out


def seen_from(road, z, builds, every=24.0, reach=700.0):
    """Which buildings show above what stands before them, from 2.5 m over the road. builds: [polygon, base, top]."""
    tree = shapely.STRtree([b[0] for b in builds])
    base, top = np.array([b[1] for b in builds]), np.array([b[2] for b in builds])
    out, turn = np.zeros(len(builds), bool), np.radians(np.arange(0, 360, 1.5))
    for i in range(0, len(road), max(1, int(every / DS))):
        o = road[i]
        ends = o + reach * np.c_[np.cos(turn), np.sin(turn)]
        rays = shapely.linestrings(np.stack([np.repeat(o[None], len(turn), 0), ends], axis=1))
        r, b = tree.query(rays, predicate="intersects")
        cut = shapely.distance(shapely.intersection(rays[r], np.array(tree.geometries)[b]), shapely.points(o))
        up = (top[b] - z[i] - 2.5) / np.maximum(cut, 1.0)
        order = np.lexsort((cut, r))
        last, high = -1, 0.0
        for k in order:
            if r[k] != last:
                last, high = r[k], -9.0
            if up[k] > high:
                out[b[k]] = True
                high = up[k]
    return out


def build(name, src, heights, far_heights):
    t, site = SITES[name], src["sites"][name]
    width, half, wall = t["width"], t["width"] / 2, t["wall"]
    first = t["points"][0] if "points" in t else site["lane"]["west"][0]
    lon0, lat0 = first
    scale = mercator(lon0, lat0)
    drawn = (np.array(t["points"]) - first) * scale if "points" in t else expressway(site["lane"], lambda q: (np.array(q) - first) * scale)
    fine = round_off(resample(spline(drawn, 1.0), 1.0), t["sigma"], half + wall + 3.2)
    k = int(np.argmin(np.hypot(*(fine - drawn[0]).T)))
    fine = np.roll(fine, -k, axis=0)
    lon0, lat0 = np.array([lon0, lat0]) + fine[0] / scale
    p = resample(fine - fine[0], DS)
    to_xy = lambda q: (np.array(q) - [lon0, lat0]) * scale
    geod = lambda q: (lon0 + q[:, 0] / scale[0], lat0 + q[:, 1] / scale[1])
    n, L = len(p), lap_length(p)
    ds = L / n
    s = np.arange(n) * ds
    tree = cKDTree(p)
    curv = bend(p, ds)
    d1 = (np.roll(p, -1, axis=0) - np.roll(p, 1, axis=0)) / (2 * ds)
    left = np.c_[-d1[:, 1], d1[:, 0]]
    rmin = 1 / np.abs(curv).max()
    apart = min([np.hypot(*(p[i] - p[j])) for i in range(0, n, 2) for j in tree.query_ball_point(p[i], 40) if min(abs(i - j), n - abs(i - j)) * ds > 70] + [40.0])
    if rmin < half + wall + 1 or apart < width + 2 * wall + 0.6:
        raise SystemExit(f"{name}: corner radius {rmin:.1f} m or {apart:.1f} m between two stretches is too tight")

    margin, reach = t["margin"], t["reach"]
    x0, y0 = np.floor((p.min(axis=0) - margin) / CELL) * CELL
    nx, ny = (np.ceil((p.max(axis=0) + margin - [x0, y0]) / CELL).astype(int) + 1).tolist()
    rect = (x0, y0, x0 + (nx - 1) * CELL, y0 + (ny - 1) * CELL)
    ring_wet = [shapely.Polygon(to_xy(o), [to_xy(h) for h in holes if len(h) > 2]) for o, holes in site["water"] if len(o) > 2]
    wet_all = shapely.union_all([shapely.make_valid(w) for w in ring_wet if w.area > 900])
    wet = shapely.intersection(wet_all, shapely.box(*rect))
    lap = shapely.LinearRing(p)
    corridor = shapely.Polygon(p).exterior.buffer(half + wall + 0.5)

    # Road height above the sea.
    ground_at = lambda q: np.full(len(q), t["land_flat"]) if "land_flat" in t else np.maximum(heights.at(*geod(q)), t["land_min"])
    kind = np.full(n, GRADE)
    over = shapely.contains_xy(wet, p[:, 0], p[:, 1])
    if "levels" in t:
        at = [(tree.query(to_xy([q[:2]])[0])[1] * ds, q[2]) for q in t["levels"]]
        at = sorted(at)
        z = np.interp(s, [a for a, _ in at] + [at[0][0] + L], [h for _, h in at] + [at[0][1]], left=None)
        early = s < at[0][0]
        z[early] = np.interp(s[early] + L, [at[-1][0], at[0][0] + L], [at[-1][1], at[0][1]])
    elif name == "tokyo":
        # The harbour crossing (the longest stretch of water, once each way) is a tunnel, the other canals are bridges.
        run, edges = [], np.flatnonzero(np.diff(np.r_[over[-1], over].astype(int)))
        for a in edges:
            if over[a]:
                b = next(e for e in list(edges) + [q + n for q in edges] if e > a)
                run.append((a, b))
        under = sorted(run, key=lambda q: q[0] - q[1])[:2]
        z = np.full(n, t["land_flat"])
        for a, b in run:
            i = np.arange(a - 90, b + 90) % n
            if (a, b) in under:
                # 4 % down from 330 m before the water, level under it at -9 m, and up again.
                m = np.arange(-300 // DS, (b - a) + 300 // DS + 1).astype(int)
                d = np.minimum(m, (b - a) - m) * ds
                z[(a + m) % n] = np.minimum(z[(a + m) % n], np.maximum(-9.0, 4.0 - 13.0 * np.clip((d + 300) / 325, 0, 1)))
            else:
                z[i] = np.maximum(z[i], 6.2)
    else:
        z = ground_at(p)
    z = gaussian_filter1d(z, t["z_sigma"] / ds, mode="wrap")
    z0 = float(z[0])
    if name == "tokyo":
        deep = t["land_flat"] - z
        kind[deep > 0.5] = TRENCH
        kind[deep > HEADROOM + 1.0] = TUNNEL
        kind[(kind == GRADE) & over] = BRIDGE
    for a, b in t.get("gallery", []):
        i, j = (int(tree.query(to_xy([q])[0])[1]) for q in (a, b))
        kind[np.arange(i, j if j > i else j + n) % n] = GALLERY
    kind[(kind == GRADE) & over] = BRIDGE
    grade = np.abs(np.roll(z, -1) - z).max() / ds * 100
    z -= z0
    water = t["water"] - z0

    # Buildings: the road's corridor is cut out of them; only those that can be seen from the road are kept.
    raw, cut, rng = [], 0.0, np.random.default_rng(11)
    open_air = shapely.union_all([shapely.LineString(p[np.arange(a - 1, b + 1) % n]).buffer(half + wall + 1.2) for a, b in spans(kind != TUNNEL)])
    dropped = [shapely.Point(to_xy([q])[0]) for q in t.get("drop", [])]
    for h, what, r in site["build"]:
        if len(r) < 3:
            continue
        g = shapely.make_valid(shapely.Polygon(to_xy(r)))
        for q in getattr(g, "geoms", [g]):
            if q.geom_type != "Polygon" or q.area < 24 or any(q.contains(d) for d in dropped):
                continue
            d = q.distance(lap)
            if d > reach and (h < 45 or d > 1600):
                continue
            if q.intersects(open_air):
                cut += q.intersection(open_air).area
                q = max((e for e in getattr(q.difference(open_air), "geoms", [q.difference(open_air)]) if e.geom_type == "Polygon"), key=lambda e: e.area, default=None)
                if q is None or q.area < 40:
                    continue
            q = shapely.Polygon(q.exterior).simplify(0.5 if d < 80 else 1.2)
            if d > 220:
                q = q.minimum_rotated_rectangle
            if q.geom_type != "Polygon" or q.area < 24:
                continue
            tall = h if h > 2.5 else (4.5 if what == "roof" or q.area < 60 else t["tall"] * float(rng.uniform(0.7, 1.15)) * (0.55 if q.area < 160 else 1.0))
            raw.append([q, float(ground_at(np.array([q.centroid.coords[0]]))[0]) - z0, tall, what, d])
    for b in raw:
        if b[4] < 60 and "levels" in t:               # beside the road the land is brought to the road's own height
            b[1] = float(z[tree.query(b[0].centroid.coords[0])[1]])
    show = seen_from(p, z, [[b[0], b[1], b[1] + b[2]] for b in raw])
    kept = [b for b, v in zip(raw, show) if v]
    stock = shapely.STRtree([b[0] for b in kept])
    builds, walls = [], 0
    for m, (q, base, tall, what, d) in enumerate(kept):
        c = shapely.get_coordinates(shapely.geometry.polygon.orient(q).exterior)[:-1]
        hidden = []
        for i in range(len(c)):                        # a wall against a neighbour that is at least as tall
            e = c[(i + 1) % len(c)] - c[i]
            ln = max(np.hypot(*e), 1e-6)
            out = np.array([e[1], -e[0]]) / ln * 0.8
            if all(any(o != m and kept[o][1] + kept[o][2] >= base + tall - 1.5 for o in stock.query(shapely.Point(c[i] + e * f + out), predicate="intersects")) for f in (0.12, 0.5, 0.88)):
                hidden.append(i)
        walls += len(c) - len(hidden)
        row = {"p": [[round(float(a), 1), round(float(b), 1)] for a, b in c], "h": round(tall, 1), "s": style(name, what, tall, q.area, rng), "d": round(d)}
        if hidden:
            row["x"] = hidden
        builds.append(row)

    wall_row = [wall] * ((n + 1) // 2)
    corners = []
    for what, *ll in t["corners"]:
        i = int(tree.query(to_xy([ll])[0])[1])
        near = np.arange(i - 14, i + 15) % n
        a = int(near[np.argmax(np.abs(curv[near]))])
        corners.append({"name": what, "s_m": round(a * ds, 1), "dir": "left" if curv[a] > 0 else "right"})
    corners.sort(key=lambda q: q["s_m"])
    ident, geo, ter = "st_" + name, ROOT / "track/geometry", ROOT / "track/terrain"
    note = "Generated by tools/track/build_street_circuits.py; edit that, not this file. Not a survey and not endorsed by any city, venue or event."
    frame = "ISO 8855 earth frame: x east, y north, z up; metres; origin on the start line"
    by = f"{BY} {HEIGHTS_BY}" if "land_flat" not in t else BY
    with open(geo / f"{ident}.csv", "w", newline="\n") as f:
        f.write("s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad\n")
        for i in range(n):
            f.write(f"{s[i]:.3f},{p[i, 0]:.3f},{p[i, 1]:.3f},{z[i]:.3f},{half:.2f},{half:.2f},0.0\n")
    write(geo / f"{ident}.json", {
        "schema_version": 1, "name": t["title"], "layout": t["layout"], "_note": note, "attribution": by, "frame": frame, "origin_lon": round(float(lon0), 7), "origin_lat": round(float(lat0), 7),
        "origin_height_m": round(z0, 2), "closed": True, "length_m": round(L, 3), "published_length_m": t.get("published", round(L)), "sample_spacing_m": round(ds, 6),
        "sector_start_s_m": [0.0, round(L / 3, 3), round(2 * L / 3, 3)], "min_radius_m": round(float(rmin), 2), "width_m": width, "width_status": "ASSUMED", "bank_status": "ASSUMED (flat, 0 rad)",
        "height_status": "ESTIMATED by hand" if "levels" in t else "ASSUMED" if "land_flat" in t else "from the public height map, smoothed", "height_range_m": round(float(np.ptp(z)), 1),
        "max_grade_pct": round(float(grade), 1), "corners": corners, "barrier_every": 2, "barrier_left_m": wall_row, "barrier_right_m": wall_row, "verge_left_m": wall_row, "verge_right_m": wall_row,
        "city": name, "sections": [{"kind": KINDS[c], "from_i": int(a), "to_i": int(b)} for c in range(1, 5) for a, b in spans(kind == c)]})

    # Land: brought to just under the road, except where the road runs in a trench, a tunnel or on a bridge.
    gx, gy = np.meshgrid(x0 + CELL * np.arange(nx), y0 + CELL * np.arange(ny))
    q = np.c_[gx.ravel(), gy.ravel()]
    land = ground_at(q) - z0
    dist, j = tree.query(q, k=12)
    weight = 1 / np.maximum(dist, 0.5) ** 4
    under = (z[j] * weight).sum(axis=1) / weight.sum(axis=1) - SINK
    for a, near in enumerate(tree.query_ball_point(q, half + 7.0)):          # two stretches close together: under the lower one
        if near:
            under[a] = min(under[a], z[near].min() - SINK / 2)
    e = np.clip((dist[:, 0] - half - wall - 6.0) / (BLEND * (2.0 if "levels" in t else 1.0)), 0, 1)
    m = e * e * (3 - 2 * e)
    m[np.isin(kind[j[:, 0]], (TRENCH, TUNNEL, BRIDGE))] = 1
    g = (under * (1 - m) + land * m).reshape(ny, nx)
    (ter / f"{ident}_ground.f32").write_bytes(g.astype("<f4").tobytes())
    fx, fy = np.arange(rect[0] - FAR_REACH, rect[2] + FAR_REACH + FAR_CELL, FAR_CELL), np.arange(rect[1] - FAR_REACH, rect[3] + FAR_REACH + FAR_CELL, FAR_CELL)
    hx, hy = np.meshgrid(fx, fy)
    fq = np.c_[hx.ravel(), hy.ravel()]
    far = np.maximum(far_heights.at(*geod(fq)), t["land_min"]) - z0 if "land_flat" not in t else np.full(len(fq), t["land_flat"] - z0)
    far = np.where(shapely.contains_xy(wet_all, fq[:, 0], fq[:, 1]), water - 6.0, far - 0.8)
    (ter / f"{ident}_far_ground.f32").write_bytes(far.astype("<f4").tobytes())

    # Ground map, signed metres: tarmac, hole (water, or the road's own trench), park, paving.
    px = t["pixel"] / 2
    size = (int(round((rect[2] - rect[0]) / t["pixel"])) * 2, int(round((rect[3] - rect[1]) / t["pixel"])) * 2)
    pix = lambda c: [((x - rect[0]) / px, (y - rect[1]) / px) for x, y in c]

    def raster(shapes=(), lines=()):
        im = Image.new("1", size)
        d = ImageDraw.Draw(im)
        for r in shapes:
            for part in getattr(r, "geoms", [r]):
                if part.geom_type == "Polygon":
                    d.polygon(pix(part.exterior.coords), fill=1)
                    for h in part.interiors:
                        d.polygon(pix(h.coords), fill=0)
        for w, c in lines:
            d.line(pix(c), fill=1, width=max(1, round(w / px)), joint="curve")
        return np.array(im, bool)
    roads = raster(lines=[(w, to_xy(r)) for w, r in site["road"]])
    parks = raster(polys(site["park"], to_xy))
    river = raster([wet])
    if (kind == TRENCH).any():
        sunk = (kind == TRENCH) | ((kind == TUNNEL) & (np.convolve(np.r_[kind[-8:], kind, kind[:8]] == TRENCH, np.ones(17), "valid") > 0))
        river_or_hole = river | raster([shapely.LineString(p[np.arange(a - 6, b + 7) % n]).buffer(half + wall + 0.35, cap_style="flat") for a, b in spans(sunk)])
    else:
        river_or_hole = river
    strip = raster([corridor])
    bands = []
    for mask in (roads & ~strip, river_or_hole, parks & ~roads & ~strip, (~parks & ~roads & ~river) | strip):
        d = (distance_transform_edt(mask) - distance_transform_edt(~mask)) * px if mask.any() else np.full(mask.shape, -REACH)
        d = d.reshape(size[1] // 2, 2, size[0] // 2, 2).mean(axis=(1, 3))
        bands.append(np.clip(np.round(128 + d * 127 / REACH), 0, 255).astype(np.uint8))
    Image.fromarray(np.dstack(bands), "RGBA").save(ter / f"{ident}_cover.bin", format="PNG", optimize=True)

    quay = []
    for part in getattr(wet.simplify(0.6), "geoms", [wet]):
        for r in [part.exterior, *part.interiors] if part.geom_type == "Polygon" else []:
            c, now = shapely.get_coordinates(r), []
            for a, b in zip(c, c[1:]):
                mid = (a + b) / 2
                rim = min(mid[0] - rect[0], mid[1] - rect[1], rect[2] - mid[0], rect[3] - mid[1]) < 2
                if rim or tree.query(mid)[0] > 420 or np.hypot(*(b - a)) < 0.2:
                    if len(now) > 1:
                        quay.append(now)
                    now = []
                    continue
                now = now or [a.round(1).tolist()]
                now.append(b.round(1).tolist())
            if len(now) > 1:
                quay.append(now)
    full = shapely.union_all([b[0] for b in raw if b[4] < 150])
    trees = []
    for ll in site["tree"]:
        q = to_xy([ll])[0]
        d = tree.query(q)[0]
        if half + wall + 1.6 < d < 120 and not shapely.contains_xy(full, *q) and not shapely.contains_xy(wet, *q):
            trees.append([round(float(v), 1) for v in q])
    marks = []
    for a in t["marks"]:
        row = {"k": a["k"]}
        if "at" in a:
            row["at"] = [round(float(v), 1) for v in to_xy([a["at"]])[0]]
        if "xy" in a:
            row["at"] = list(a["xy"])
        if "on" in a:
            row["i"] = int(tree.query(to_xy([a["on"]])[0])[1])
        marks.append({**row, **({"yaw": a["yaw"]} if "yaw" in a else {})})
    write(geo / f"{ident}_scene.json", {"_note": note, "attribution": BY, "buildings": builds, "quay": quay, "trees": trees, "marks": marks,
                                        "hedge": [], "fence": [], "wall": [], "lamps": [], "water": [], "bridges": [], "parked": []})
    write(ter / f"{ident}_ground.json", {
        "schema_version": 1, "_note": note, "attribution": by, "frame": frame, "track": f"track/geometry/{ident}.csv", "heights_file": f"{ident}_ground.f32",
        "format": "float32 little-endian, row-major [iy][ix]; node (ix, iy) at (x0 + ix*cell, y0 + iy*cell)", "x0_m": float(x0), "y0_m": float(y0), "cell_m": CELL, "nx": nx, "ny": ny,
        "far": {"file": f"{ident}_far_ground.f32", "x0_m": float(fx[0]), "y0_m": float(fy[0]), "cell_m": FAR_CELL, "nx": len(fx), "ny": len(fy)},
        "cover": {"file": f"{ident}_cover.bin", "cell_m": t["pixel"], "bands": ["tarmac", "hole", "park", "paving"], "zero": 128, "per_m": 127 / 8},
        "city": name, "sea_level_m": round(water, 2)}, 1)
    area = 0.5 * float(np.sum(p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1]))
    print(f"{name:7s} {L:6.0f} m  rmin {rmin:4.1f}  apart {apart:.1f}  height {np.ptp(z):4.1f}  steepest {grade:4.1f} %  {'clockwise' if area < 0 else 'anticlockwise'}  ground {nx}x{ny}  "
          f"buildings {len(builds)} of {len(raw)}, {walls} walls, {cut:.0f} m2 cut away  quay {len(quay)}  trees {len(trees)}  " + ", ".join(f"{c['name']} {c['s_m']:.0f} {c['dir'][0]}" for c in corners)
          + "  " + ", ".join(f"{KINDS[c]} {a * ds:.0f}-{b * ds:.0f}" for c in range(1, 5) for a, b in spans(kind == c)))
    return {"id": name, "title": t["title"], "layout": t["layout"], "length_m": round(L), "height_range_m": round(float(np.ptp(z)), 1), "corners": len(corners), "about": t["about"]}


def spans(on):
    """[from, to) runs of True round the lap; one that runs over the start line ends past n."""
    n = len(on)
    if on.all():
        return [(0, n)]
    first = int(np.flatnonzero(~on)[0])
    out, a = [], None
    for k in range(first, first + n + 1):
        if on[k % n] and a is None:
            a = k
        elif not on[k % n] and a is not None:
            out.append((a, k) if a < n else (a - n, k - n))
            a = None
    return out


def style(name, what, tall, area, rng):
    """How a front looks (city_building.gdshader): 0 stone, 1 brick, 2 glass, 3 seaside flats, 4 concrete office, 5 shed. MADE UP."""
    roll = float(rng.random())
    if name == "london":
        return 2 if tall > 42 or roll > 0.93 else 1 if what == "house" or roll > 0.70 else 0
    if name == "monaco":
        return 2 if roll > 0.96 else 3
    return 5 if what in ("work", "roof") or tall < 8 else 2 if tall > 60 and roll < 0.6 or roll > 0.85 else 3 if what == "house" or roll < 0.2 else 4


def write(path, data, indent=None):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=indent, separators=None if indent else (",", ":")) + "\n", encoding="utf-8", newline="\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--tiles", default=str(ROOT / "track/source/terrain_tiles"))
    ap.add_argument("names", nargs="*")
    a = ap.parse_args()
    src = json.loads(gzip.decompress(SOURCE.read_bytes()))
    near, far = Heights(a.tiles), Heights(a.tiles, FAR_ZOOM)
    rows = {n: build(n, src, near, far) for n in (a.names or SITES)}
    listed = ROOT / "track/geometry/st_circuits.json"
    for r in json.loads(listed.read_text(encoding="utf-8"))["circuits"] if listed.exists() else []:
        rows.setdefault(r["id"], r)
    write(listed, {"_note": "Street circuits, generated by tools/track/build_street_circuits.py.", "circuits": [rows[n] for n in SITES if n in rows]}, 1)


if __name__ == "__main__":
    sys.exit(main())
