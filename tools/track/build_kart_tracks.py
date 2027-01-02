"""Daytona Milton Keynes, the kart track (ADR-270).

Usage:  python tools/track/build_kart_tracks.py                      build from the files in the repository
        python tools/track/build_kart_tracks.py --extract FILE.osm    take the track and its surroundings out of an OpenStreetMap file first

Writes the same files as build_uk_circuits.py, so the game loads them the same way: track/geometry/kt_<name>.csv/.json/_scene.json,
track/terrain/kt_<name>_ground.f32/.json, _far_ground.f32, _cover.bin, and the list track/geometry/kt_circuits.json.
Sources: RR-332. The centre line is OpenStreetMap way 160481719 (ODbL); the heights are the elevation tiles build_uk_circuits.py uses.
Its drawn line cuts the corners, so it is moved outwards there (WIDER). Length, width and the places of things beside the track
were measured against aerial pictures and onboard videos (docs/MK_DAYTONA_RESEARCH.md, ADR-341, ADR-342); the pictures and the
traces made from them are not part of this project. The pit lane is OpenStreetMap ways 333967033 and 333967037 (ODbL) and, from
there past the pit building back to the track, our own estimate. The layout follows the owner's marked-up picture.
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
from scipy.spatial import Delaunay, cKDTree

import uk_scenery
from build_uk_circuits import FAR_CELL, FAR_ZOOM, HEIGHTS_BY, OSM_BY, SINK, Heights, lap_length, resample, spline
from uk_scenery import Scenery, extract_site

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "track/source/osm/kart_tracks_osm.json.gz"
DS, CELL, MARGIN, BLEND, BARRIER, FAR_REACH = 1.0, 4.0, 170.0, 14.0, 5.0, 720.0     # the far fields are cut back (owner): a kart never sees further
WIDER = 0.65         # [m] most the drawn line is moved outwards, in a hairpin
SITES = {
    "daytona_mk": {"title": "Daytona Milton Keynes", "layout": "Kart track", "way": "160481719", "width": 6.5, "published": 1360, "start": (-0.784688, 52.040215), "car_park": (-0.7853, 52.0413), "tent": (-0.7849, 52.04097),
                   "about": "The full-size track of the real kart centre, 1.1 km between the railway and the dual carriageway: hairpins, a chicane, a pit lane and an uphill run beside the line.",
                   # The pit lane, in driving order. It leaves the outside of the final turn (owner, 2027-01-02): first our estimate of the mouth
                   # as (metres from the start line, metres right of the middle of the road), then OSM way 333967037 (lon, lat) round the
                   # north loop, then our estimate of the paddock part.
                   "lane_in": [(1032.0, 1.6), (1040.0, 3.4)],
                   "lane_osm": [(-0.7842081, 52.0408475), (-0.7842779, 52.0408673), (-0.784412, 52.0408079), (-0.7845139, 52.0407452), (-0.7845675, 52.0407023),
                                (-0.7845962, 52.0406477), (-0.7846123, 52.0405784), (-0.7846802, 52.0404946)],
                   # The white line on the road that leads into the pits (owner's picture), same form as lane_in. ESTIMATED.
                   "entry_line": [(1004.0, 0.2), (1016.0, 0.5), (1026.0, 1.0), (1034.0, 1.9), (1042.0, 3.8)],
                   "lane_own": [(-18.0, 15.0), (-5.0, 11.0), (9.0, 10.0), (21.0, 8.0), (30.0, 4.5), (38.0, 1.2)],
                   "lane_half": 2.0,            # ASSUMED: 4 m wide
                   "lane_limit_mph": 2,         # RR-401
                   # Kart kerbs: narrow, flat blocks, nearly flush. Their height and slope are data for the kerb physics (2.5): nothing
                   # is drawn raised until it can be driven. Judged from pictures; ASSUMED (no measurement exists).
                   "look": {"kerb_width_m": 0.5,
                            # Colours from the owner's video stills (worn grey tarmac, dry summer grass). Drawn by us.
                            "road": [0.43, 0.43, 0.44], "grain": 0.24, "grass_a": [0.42, 0.45, 0.21], "grass_b": [0.58, 0.52, 0.28],
                            "grass_dry": [0.68, 0.57, 0.34], "mown": [0.56, 0.51, 0.27], "concrete": [0.68, 0.66, 0.61]},
                   "kerb_profile": {"width_m": 0.5, "height_m": 0.02, "inner_edge_m": 0.0, "slope_deg": 2.3, "status": "ASSUMED from pictures; not built into the road"},
                   # A kart grid: [m] from the line to the front of the first box, and from one place to the next.
                   "grid": {"first_m": 2.5, "gap_m": 2.5, "car_half_len_m": 0.95, "box_half_width_m": 0.75},
                   # Banners on the outer barrier: made-up names only (the repository is public).
                   "banners": ["APEX FUELS", "NORTHWAY TYRES", "KERBSIDE COFFEE", "BRIGHTLINE PRINT", "OXBOW BREWING", "PITSTOP PIES", "MILLGATE MOTORS", "GREENFLAG HIRE"],
                   # Things beside the track: (kind, metres from the start line, metres left of the middle of the road). RR-402, RR-404, +-5 m.
                   "props": [("floodlight", 865, 8.0), ("floodlight", 648, 16.0), ("lamp", 1128, -7.0), ("hut", 281, 16.0),
                             ("pylon", 12, 7.0), ("pylon", 20, 7.0), ("pylon", 28, 7.0),
                             # More floodlights and the board in the middle, as in the venue's evening picture (ESTIMATED places).
                             ("floodlight", 60, -7.5), ("floodlight", 215, -8.0), ("floodlight", 340, 9.0), ("floodlight", 460, -8.0), ("floodlight", 545, -8.0),
                             ("floodlight", 750, -9.0), ("floodlight", 975, 8.0), ("board", 300, 9.0)],
                   "close_wall": [(397, 443, "left", 1.5)],      # T6: a tyre wall close on the right-hander (owner, RR-405)
                   # Kerbs and painted concrete where the owner and the videos put them (RR-404, RR-405). Data only: their
                   # height and shape wait for the kerb physics (roadmap 2.5). Side as the driver sees it; ESTIMATED.
                   "kerbs": [("kerb", 96, 112, "left", "heavy, at the apex of turn 2"), ("none", 137, 160, "left", "turn 3 has no kerb on the way out"),
                             ("kerb", 180, 196, "left", "turn 4, driven over on the way in"), ("coloured_concrete", 180, 198, "left", "beyond that kerb, to be avoided"),
                             ("kerb", 203, 220, "right", "turn 4, on the way out"), ("concrete", 170, 200, "left", "rough concrete inside turn 4"),
                             ("kerb", 878, 895, "left", "turn 10, clipped at the apex"), ("concrete", 1045, 1076, "left", "turn 13, driven over"),
                             # Turn 13 as in the owner's video still: no painted kerb either side, a low black tyre wall inside.
                             ("none", 1030, 1080, "left", "no painted kerb at turn 13"), ("none", 1030, 1080, "right", "no painted kerb at turn 13"),
                             ("black_wall", 1030, 1080, "left", "black tyre wall at turn 13")]},
}


def open_spline(p, step):
    """Smooth open line through p, sampled about every `step` metres."""
    q = [2 * p[0] - p[1], *p, 2 * p[-1] - p[-2]]
    out = []
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1:i + 3]
        t = [0.0]
        for u, v in ((a, b), (b, c), (c, d)):
            t.append(t[-1] + max(np.hypot(*(v - u)), 1e-6) ** 0.5)
        for x in np.linspace(t[1], t[2], max(2, int(np.hypot(*(c - b)) / step) + 1), endpoint=False):
            A = [((t[k + 1] - x) * (a, b, c)[k] + (x - t[k]) * (b, c, d)[k]) / (t[k + 1] - t[k]) for k in range(3)]
            B = [((t[k + 2] - x) * A[k] + (x - t[k]) * A[k + 1]) / (t[k + 2] - t[k]) for k in range(2)]
            out.append(((t[2] - x) * B[0] + (x - t[1]) * B[1]) / (t[2] - t[1]))
    out.append(p[-1])
    return np.array(out)


def runs_of(points, keep):
    """The stretches of a line where `keep` holds, as lists of at least two points."""
    out, run = [], []
    for q, ok in zip(points, keep):
        if ok:
            run.append([round(float(q[0]), 2), round(float(q[1]), 2)])
        elif run:
            out.append(run)
            run = []
    out.append(run)
    return [r for r in out if len(r) > 1]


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
    # Inside the site OSM's raceway lines are drawn 7 to 10 m wide: the lap itself is our road (so that line is left out),
    # and the link roads of the other layouts are narrower (about 6 m in the aerial pictures; ESTIMATED).
    from scipy.spatial import ConvexHull, Delaunay
    own = cKDTree(p)
    within = Delaunay(p[ConvexHull(p).vertices])
    roads = []
    for w_, line_ll in c["site"].get("road", []):
        q_ = xy(line_ll)
        if (within.find_simplex(q_) >= 0).mean() > 0.5:
            if w_ >= 7.0:
                if np.median(own.query(q_)[0]) < 5.0:
                    continue
                w_ = 6.0
        roads.append([w_, line_ll])
    scene = Scenery({**c["site"], "road": roads}, xy, rect, p, width / 2, left, ds, False)
    # A point beside the track: at_s metres round the lap, off metres left of the middle.
    place = lambda at_s, off: p[int(round(at_s / ds)) % n] + left[int(round(at_s / ds)) % n] * off
    lane_half = s["lane_half"]
    lane = open_spline(np.vstack([[place(a, -b) for a, b in s["lane_in"]], xy(s["lane_osm"]), [place(a, -b) for a, b in s["lane_own"]]]), 1.5)
    entry = open_spline(np.array([place(a, -b) for a, b in s["entry_line"]]), 1.0)
    centre = cKDTree(p)
    # Past the mouth the lane is eased away from the final turn where needed, so that there is a strip and a wall
    # between the two (ESTIMATED).
    run = np.r_[0, np.cumsum(np.hypot(*np.diff(lane, axis=0).T))]
    t = np.gradient(lane, axis=0)
    away = np.c_[t[:, 1], -t[:, 0]] / np.linalg.norm(t, axis=1)[:, None]
    need = np.zeros(len(lane))
    for i in np.flatnonzero((run > 20) & (run < 60)):
        need[i] = next(o for o in np.arange(0.0, 20.0, 0.25) if centre.query(lane[i] + away[i] * o)[0] >= width / 2 + lane_half + 1.6)
    from scipy.ndimage import maximum_filter1d
    lane = lane + away * gaussian_filter1d(maximum_filter1d(need, 9), 4)[:, None]
    lane_tree = cKDTree(lane)
    verge = {"left": scene.reach(1, BARRIER), "right": scene.reach(-1, BARRIER)}
    barrier = {side: list(row) for side, row in verge.items()}
    for side, sign in (("left", 1.0), ("right", -1.0)):
        for k, reach_ in enumerate(verge[side]):
            i = (k * 2) % n
            # Where the pit lane lies inside the barrier line, the lane's own walls take over; the ground stays flat past it.
            for o in np.arange(0.5, max(reach_, 2.0) + lane_half + 2.5, 0.5):
                q = p[i] + left[i] * sign * (width / 2 + o)
                if lane_tree.query(q)[0] < lane_half + 0.6:
                    barrier[side][k] = 0.0
                    verge[side][k] = round(max(reach_, float(o) + 2 * lane_half + 1.0), 1) if reach_ else reach_
                    break
        for a, b, which, off in s["close_wall"]:
            if which == side:
                for k in range(len(barrier[side])):
                    if a <= k * 2 * ds <= b and barrier[side][k] > off:
                        barrier[side][k] = off
    # The pit lane is tarmac (the physics reads the same map).
    from PIL import Image, ImageDraw
    mask = Image.new("1", scene.size)
    ImageDraw.Draw(mask).line(scene._pix(lane), fill=1, width=round(2 * lane_half / scene.px), joint="curve")
    scene.lane = np.array(mask, dtype=bool)
    scene.pit = (1, 0, -1)
    scene.paved |= scene.lane
    scene.gravel &= ~scene.lane
    scene.wood &= ~scene.lane
    # Walls along both sides of the lane, where they stay off the road and off the lane itself.
    d_lane = np.gradient(lane, axis=0)
    d_lane /= np.linalg.norm(d_lane, axis=1)[:, None]
    normal = np.c_[-d_lane[:, 1], d_lane[:, 0]]
    walls = []
    for sign in (1.0, -1.0):
        edge = lane + normal * sign * (lane_half + 0.35)
        keep = (centre.query(edge)[0] > width / 2 + 1.2) & (lane_tree.query(edge)[0] > lane_half + 0.2)
        walls += runs_of(edge, keep)
    # Corners, numbered from the start line: bends of more than 35 degrees in all; two bends the same way with less than 22 m between are one.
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
        if abs(soft[i:j].sum() * ds) > math.radians(35):
            at = i + int(np.argmax(np.abs(soft[i:j])))
            corners.append({"name": f"Turn {len(corners) + 1}", "s_m": round(at * ds, 1), "dir": "left" if soft[at] > 0 else "right"})
    note = "Generated by tools/track/build_kart_tracks.py; edit that, not this file."
    by, frame = f"{OSM_BY} {HEIGHTS_BY}", "ISO 8855 earth frame: x east, y north, z up; metres; origin on the start line"
    write_json(geo / f"{out}.json", {
        "schema_version": 1, "name": s["title"], "layout": s["layout"], "_note": note + " Not a survey and not endorsed by the track.", "attribution": by, "frame": frame, "origin_lon": lon0, "origin_lat": lat0,
        "closed": True, "length_m": round(length, 3), "published_length_m": s["published"], "sample_spacing_m": round(ds, 6), "sector_start_s_m": [0.0, round(length / 3, 3), round(2 * length / 3, 3)],
        "start_basis": "ESTIMATED: at the front of the painted grid", "min_radius_m": round(rmin, 2), "width_m": width, "width_status": "ESTIMATED", "bank_status": "ASSUMED (flat, 0 rad)",
        "height_range_m": round(float(np.ptp(z)), 1), "max_grade_pct": round(grade, 1), "corners": corners, "barrier_every": 2,
        "barrier_left_m": barrier["left"], "barrier_right_m": barrier["right"], "verge_left_m": verge["left"], "verge_right_m": verge["right"],
        "look": s["look"], "grid": s["grid"], "kerb_profile": s["kerb_profile"],
        "lane": {"half_m": lane_half, "limit_mph": s["lane_limit_mph"], "points": [[round(float(a), 2), round(float(b), 2)] for a, b in lane],
                 "entry_line": [[round(float(a), 2), round(float(b), 2)] for a, b in entry]},
        "kerbs": [{"kind": k_, "from_s_m": a, "to_s_m": b, "side": side, "note": what, "status": "ESTIMATED place; height and shape UNKNOWN"} for k_, a, b, side, what in s["kerbs"]]})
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
    # Flat to the road beside the track and under the pit lane: the physics takes the road's height there.
    off_flat = np.minimum(dist[:, 0] - width / 2 - np.maximum(flat + 2.0, 6.0), lane_tree.query(q)[0] - lane_half - 3.0)
    m = np.clip(off_flat / BLEND, 0, 1)
    m = m * m * (3 - 2 * m)
    # Away from the verge the land itself is what shows under the pit lane: bring it up to the road's height, where the physics drives.
    high = (lane_tree.query(q)[0] < lane_half + 1.5 * CELL) & (dist[:, 0] > width / 2 + 1.5 * CELL)
    ground = road * (1 - m) + land * m + np.where(high, SINK - 0.04, 0.0)
    (ter / f"{out}_ground.f32").write_bytes(ground.astype("<f4").tobytes())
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
    # The pit building (the map's garages) is drawn as its own: two storeys and a tower at each end.
    pits = [b for b in things["buildings"] if b["k"] == "garages"]
    things["buildings"] = [b for b in things["buildings"] if b["k"] != "garages"]
    clear = lambda q, by: lane_tree.query(q)[0] > lane_half + by
    for key in ("trees", "lamps"):
        things[key] = [v for v in things[key] if clear(v, 1.5)]
    things["parked"] = [v for v in things["parked"] if clear(v[:2], 5.0)]
    for key in ("fence", "hedge", "wall"):
        things[key] = [r for line in things[key] for r in runs_of(line, [clear(v, 2.0) for v in line])]
    # Gazebos in the paddock, between the lane and the pit building (ESTIMATED places).
    gazebos = []
    for at_s, off in ((-14, 22), (-6, 19), (2, 18), (10, 17), (18, 15)):
        q = place(at_s, -off)
        if clear(q, 2.0):
            gazebos.append([round(float(q[0]), 1), round(float(q[1]), 1), round(float(np.arctan2(d1[int(at_s / ds) % n, 1], d1[int(at_s / ds) % n, 0])), 3)])
    # The white fence along the two long sides of the site (A5 side and railway side): the outline round everything driven on.
    driven = np.vstack([p, lane])
    hull = driven[ConvexHull(driven).vertices]
    fence = []
    for a, b in zip(hull, np.roll(hull, -1, axis=0)):
        e = b - a
        ln = float(np.hypot(*e))
        out_ = np.array([e[1], -e[0]]) / ln                              # the hull runs anticlockwise
        if ln < 12 or abs(out_ @ np.array([0.707, 0.707])) < 0.75:        # the long sides face south-west and north-east
            continue
        line = [a + e * t + out_ * 11.0 for t in np.linspace(0, 1, int(ln / 4) + 2)]
        fence += runs_of(line, [clear(v, 3.0) and centre.query(v)[0] > width / 2 + 7.0 for v in line])
    props = []
    for kind, at_s, off in s["props"]:
        q = place(at_s, off)
        f = d1[int(round(at_s / ds)) % n]
        props.append({"k": kind, "x": round(float(q[0]), 1), "y": round(float(q[1]), 1), "yaw": round(float(np.arctan2(f[1], f[0])), 3)})
    # By the mouth: a "PIT LANE" board beyond the far wall, facing the karts, and loose tyre stacks between lane and road.
    run = np.r_[0, np.cumsum(np.hypot(*np.diff(lane, axis=0).T))]
    t = np.gradient(lane, axis=0)
    right = np.c_[t[:, 1], -t[:, 0]] / np.linalg.norm(t, axis=1)[:, None]
    i = int(np.searchsorted(run, 14.0))
    q = lane[i] + right[i] * (lane_half + 1.2)
    props.append({"k": "pit_sign", "x": round(float(q[0]), 1), "y": round(float(q[1]), 1), "yaw": round(float(np.arctan2(t[i, 1], t[i, 0])), 3)})
    gap = centre.query(lane - right * (lane_half + 0.35))[0] - width / 2          # grass between the road and the lane's inner side
    i = int(np.flatnonzero((run > 10) & (gap > 2.2))[0])
    for k in (0, 1, 2):
        q = lane[i + k] - right[i + k] * (lane_half + 1.1)
        props.append({"k": "tyre_stack", "x": round(float(q[0]), 1), "y": round(float(q[1]), 1), "yaw": 0.0})
    # The edge of the site: a low steel barrier all round what is driven on, a hedge of bushes behind it and a line of trees behind that.
    def ring(off, step):
        centre_ = driven[hull_at].mean(axis=0)
        pts = driven[hull_at]
        out_pts = []
        for a, b in zip(pts, np.roll(pts, -1, axis=0)):
            e = b - a
            ln = float(np.hypot(*e))
            if ln < 1e-6:
                continue
            nrm = np.array([e[1], -e[0]]) / ln
            for t_ in np.arange(0, ln, step):
                out_pts.append(a + e * t_ / ln + nrm * off)
        return np.array(out_pts)
    hull_at = ConvexHull(driven).vertices
    built_ = cKDTree(np.array([b["r"][:2] for b in things["buildings"] + pits] + [[g[0], g[1]] for g in gazebos] or [[1e6, 1e6]]))
    free = lambda v, by: clear(v, by) and centre.query(v)[0] > width / 2 + by + 2.0 and built_.query(v)[0] > 14.0 and np.hypot(*(v - xy([s["tent"]])[0])) > 22 and not scene._at(scene.built, v)
    r9 = ring(9.0, 3.0)
    guard = runs_of(r9, [free(v, 2.5) and not scene._at(scene.paved, v) for v in r9])
    rng = np.random.default_rng(1360)
    bushes, trees = [], []
    for off, step, keep_, out_list, low, high in ((13.5, 2.4, 0.9, bushes, 0.8, 1.5), (17.0, 3.1, 0.7, bushes, 0.9, 1.8), (19.0, 5.5, 0.85, trees, 0.9, 1.4), (25.0, 6.5, 0.8, trees, 1.0, 1.6)):
        for v in ring(off, step):
            v = v + rng.uniform(-1.2, 1.2, 2)
            if rng.random() < keep_ and free(v, 2.5) and not scene._at(scene.paved, v):
                out_list.append([round(float(v[0]), 1), round(float(v[1]), 1), round(float(rng.uniform(low, high)), 2)])
    # Low bushes dotted over the grass inside the lap, clear of the road, the pit lane and the walls.
    inside = Delaunay(driven[hull_at])
    lo_, hi_ = driven.min(axis=0), driven.max(axis=0)
    wall_tree = cKDTree(np.concatenate([np.array(w_line) for w_line in walls])) if walls else None
    got = []
    for v in rng.uniform(lo_, hi_, (2500, 2)):
        if inside.find_simplex(v) < 0 or centre.query(v)[0] < width / 2 + 8.5 or lane_tree.query(v)[0] < lane_half + 4:
            continue
        if (wall_tree is not None and wall_tree.query(v)[0] < 2) or (got and np.hypot(*(np.array(got) - v).T).min() < 6.3) or scene._at(scene.paved, v):
            continue
        got.append(v)
        bushes.append([round(float(v[0]), 1), round(float(v[1]), 1), round(float(rng.uniform(0.35, 0.75)), 2)])
    # Banners on the outer barrier, facing in.
    banners = []
    spots = [(a, b) for line_ in guard for a, b in zip(line_, line_[1:])]
    for k, (a, b) in enumerate(spots[3::max(1, len(spots) // 16)]):
        a, b = np.array(a), np.array(b)
        e = (b - a) / np.linalg.norm(b - a)
        m_ = (a + b) / 2 + np.array([-e[1], e[0]]) * 0.25
        banners.append({"x": round(float(m_[0]), 1), "y": round(float(m_[1]), 1), "yaw": round(float(np.arctan2(e[1], e[0])), 3), "text": s["banners"][k % len(s["banners"])]})
    # Karts waiting in a row in the paddock, and two containers behind the pit building.
    parked_karts = []
    for k in range(14):
        v = place(-22 + 2.0 * k, -(27.0 - 0.3 * k))
        if clear(v, 1.5) and centre.query(v)[0] > width / 2 + 6:
            f = d1[int(round((-22 + 2.0 * k) / ds)) % n]
            parked_karts.append([round(float(v[0]), 1), round(float(v[1]), 1), round(float(np.arctan2(f[1], f[0]) + np.pi / 2), 3)])
    for b in pits:
        u_ = np.array([np.cos(b["r"][2]), np.sin(b["r"][2])])
        w_ = np.array([-u_[1], u_[0]])
        if centre.query(np.array(b["r"][:2]) + w_ * 10)[0] < centre.query(np.array(b["r"][:2]) - w_ * 10)[0]:
            w_ = -w_
        for k in (-1, 1):
            v = np.array(b["r"][:2]) + w_ * 13 + u_ * 9 * k
            props.append({"k": "container", "x": round(float(v[0]), 1), "y": round(float(v[1]), 1), "yaw": round(float(b["r"][2]), 3)})
    # Loose tyre stacks inside the tight corners.
    for c_ in corners:
        i = int(round(c_["s_m"] / ds)) % n
        inner = 1.0 if c_["dir"] == "left" else -1.0
        if 1 / max(abs(curv[i]), 1e-6) < 16 and not any(k_ == "concrete" and a <= c_["s_m"] <= b_ for k_, a, b_, *_ in s["kerbs"]):   # driven over: nothing on it
            for k in (-1, 0, 1):
                j = (i + 2 * k) % n
                v = p[j] + left[j] * inner * (width / 2 + 1.25)
                if centre.query(v)[0] > width / 2 + 0.9 and clear(v, 1.0):
                    props.append({"k": "tyre_stack", "x": round(float(v[0]), 1), "y": round(float(v[1]), 1), "yaw": 0.0})
    kart = {"guard": guard, "banners": banners, "bushes": bushes, "trees": trees, "karts": parked_karts, "walls": walls, "white_fence": fence, "gazebos": gazebos, "props": props, "pit_building": [b["r"] for b in pits]}
    write_json(geo / f"{out}_scene.json", {"_note": note, "attribution": OSM_BY, **things, "kart": kart, "rails": rails, "tents": [b["r"][:2] + [round(b["r"][3] / 2, 1)] for b in tents]})
    write_json(ter / f"{out}_ground.json", {
        "schema_version": 1, "_note": note, "attribution": by, "frame": frame, "track": f"track/geometry/{out}.csv", "heights_file": f"{out}_ground.f32",
        "format": "float32 little-endian, row-major [iy][ix]; node (ix, iy) at (x0 + ix*cell, y0 + iy*cell)", "x0_m": float(x0), "y0_m": float(y0), "cell_m": CELL, "nx": nx, "ny": ny,
        "far": {"file": f"{out}_far_ground.f32", "x0_m": float(fx[0]), "y0_m": float(fy[0]), "cell_m": FAR_CELL, "nx": len(fx), "ny": len(fy)},
        "cover": {"file": f"{out}_cover.bin", "cell_m": uk_scenery.COVER, "bands": ["tarmac", "gravel", "wood", "mown"], "zero": 128, "per_m": 127 / 8}}, 1)
    print(f"{name} {length:.0f} m  rmin {rmin:.1f}  height {np.ptp(z):.1f} m  steepest {grade:.1f} %  ground {nx}x{ny}  rails {len(rails)}  " + "  ".join(f"{a} {len(b)}" for a, b in things.items()) + f"  barriers {min(verge['left'] + verge['right'])} to {max(verge['left'] + verge['right'])}, none at {(np.array(verge['left'] + verge['right']) == 0).sum()}")
    print("  " + ", ".join(f"{q['name'][5:]} {q['dir']} {q['s_m']:.0f}" for q in corners))
    print(f"  guard {len(guard)} runs, {len(bushes)} bushes, {len(trees)} trees, {len(banners)} banners, {len(parked_karts)} karts")
    print(f"  pit lane {np.hypot(*np.diff(lane, axis=0).T).sum():.0f} m, {len(walls)} walls, {len(fence)} fence runs, {len(gazebos)} gazebos, pit building {len(pits)}")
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
