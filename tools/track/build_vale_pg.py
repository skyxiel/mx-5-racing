"""Build Vale Proving Ground v1 (PROJECT_BRIEF Stage 3) from the approved design v0.

Inputs (all read only)
  track/design/vale_pg_v0.json                 approved design: 170 roads, 120 junctions, routes, bowl lanes, pad
  track/source/terrain/ea_dtm_1m_vale_pg.tif   EA LIDAR Composite DTM 1 m, EPSG:27700 (OGL v3.0)
  track/geometry/custom_circuit_v1.csv/.json   owner's circuit (its own frame), placed at its real BNG position
  track/source/osm/vale_pg_area.osm            OSM (ODbL) building footprints for the sheds and the garage site

Outputs
  track/geometry/vale_pg_v1_roads.csv   every road: road_id, s, x, y, z, half widths, bank, surface (2 m samples)
  track/geometry/vale_pg_v1.json        world description: roads, junctions, routes, bowl cross-section, pad,
                                        time trial, garage, buildings, signs, spawn, attributions
  track/geometry/vale_tt_custom_v1.csv/.json   the custom circuit in the Vale frame (time-trial course)
  track/terrain/vale_pg_v1_ground.f32/.json    ONE drive-surface heightfield, 1 m grid, whole site:
                                        roads (exact road cross-sections, blended at junctions) + terrain
  track/terrain/vale_pg_v1_surface.u8   surface id per node (0 asphalt, 1 grass, 2 kerb, 3 concrete, 4 dirt)
  research/track_design/vale_pg_v1_*.png   overlap plot, height map

Frame: ISO 8855 earth frame, x east, y north, z up, metres; origin at the bowl centre (design origin, BNG
E500668.96 N239561.95); z relative to origin_height_od_m (bowl-centre ground, 55.28 m OD).

Method (each step is a function below)
  1. Road profiles: centre line respaced to 2 m (cubic spline through the 5 m design points; bowl pieces put
     exactly on the r = 513.42 m circle). Height = DTM on the centre line, smoothed along the road
     (Z_SIGMA_M), then cut/fill to a per-class grade limit (same min/max-envelope method as
     build_custom_circuit.py, open-road version).
  2. Junctions: each junction height = mean of the road ends meeting there; each road end is pulled onto it
     with a linear ramp (no step where roads join).
  3. Custom circuit (time trial) wins: wherever a Vale road runs on or across the circuit's surface, its height
     is pinned to the circuit's height and ramps back to its own profile outside (shared surface, no step).
  4. Drive surface on a 1 m grid. Every road (and the bowl annulus, the round pad, the garage apron) gives,
     near it, its own cross-section height h_i and distance outside its edge d_i. On roads:
        H = sum(w_i h_i) / sum(w_i),  w_i = prio_i * smoothstep((SH - d_i) / (SH + min(hw_i, 4)))
     so a single road gives exactly its own data; junctions blend smoothly. Off the roads the terrain is the
     (lightly smoothed) DTM plus a cut/fill correction taken from the nearest road edge, faded out over
     BLEND_M. The sim interpolates this grid bicubically (C1: no slope steps; sim/Road/HeightfieldGround.cs).
Usage: python -I tools/track/build_vale_pg.py
"""
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import numpy as np
import tifffile
from scipy.interpolate import CubicSpline
from vale_furniture import furniture
from scipy.ndimage import binary_dilation, distance_transform_edt, gaussian_filter, gaussian_filter1d, map_coordinates, label
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[2]
DESIGN = ROOT / "track/design/vale_pg_v0.json"
DTM = ROOT / "track/source/terrain/ea_dtm_1m_vale_pg.tif"
DTM_E0, DTM_N0 = 498900.0, 240750.0          # top-left corner of the GeoTIFF (as design_vale_pg.py)
CUSTOM_CSV = ROOT / "track/geometry/custom_circuit_v1.csv"
OSM = ROOT / "track/source/osm/vale_pg_area.osm"
OUT_GEO = ROOT / "track/geometry"
OUT_TER = ROOT / "track/terrain"
OUT_PLOT = ROOT / "research/track_design"
NAME = "vale_pg_v1"

CELL_M = 1.0          # drive-surface grid
MARGIN_M = 80.0       # grid beyond the site boundary
SPACING_M = 2.0       # road sample spacing
Z_SIGMA_M = 10.0      # ASSUMED: road profile smoother than ground (cut and fill)
DTM_SIGMA_M = 1.0     # ASSUMED: off-road ground smoothing (1 m LIDAR has ditches/kerb noise)
SH_M = 2.0            # road wins out to edge + SH (as build_terrain.py)
BLEND_M = 25.0        # fade of the cut/fill correction into the DTM (as build_terrain.py)
JUNCTION_RAMP_M = 30.0     # min ramp length when a road end is pulled onto its junction height
JUNCTION_RAMP_GRADE = 0.05  # ... longer if the pull divided by this is longer
TT_RAMP_M = 40.0           # min ramp back from the circuit's height
TT_RAMP_GRADE = 0.06
TT_NEAR_M = 10.0          # roads within this of the course surface are pulled part of the way
# ASSUMED grade limits by road class (design report: hill route 6.5-26% published, kept; others kept gentle).
GRADE_LIMIT = {"hill": 0.27, "offroad": 0.30, "slope": 0.35, "high_speed": 0.02}
GRADE_LIMIT_DEFAULT = 0.12
JUNCTION_RELAX_ITERS = 12   # smoothing passes in junction blend zones
PRIO = {"bowl": 50.0, "tt": 20.0, "pad": 10.0, "apron": 10.0, "car_park": 10.0}

SURF = {"asphalt": 0, "grass": 1, "kerb": 2, "concrete": 3, "dirt": 4, "gravel": 5}
KERB_W = 0.9               # PLACEHOLDER (as TrackBuilder)
KERB_CURVATURE = 1.0 / 45  # kerbs where radius < 45 m (cosmetic + surface id)

CUSTOM_ORIGIN_E, CUSTOM_ORIGIN_N, CUSTOM_ORIGIN_OD = 499282.96, 238474.22, 113.01  # custom_circuit_v1.json
# Our own additions (owner, 2026-12-25; not in OSM). Sizes ASSUMED.
WIDEN_M = 0.6              # every road and the time-trial course: 0.3 m wider each side than the design width
# Ride smoothing of the finished drive surface (owner: smoother to drive). Bumps came from blending overlapping roads on
# the 1 m grid, not from the road profiles. The bowl keeps its exact banked section.
RIDE_SIGMA_M = 3.0
RIDE_PASSES = 3
RIDE_SHOULDER_M = 5.0      # fades out over this much ground beside the road
CAR_PARK = {"centre_xy": (26.0, -80.0), "yaw_rad": np.pi / 2, "half_length_m": 36.0, "half_depth_m": 24.0}
CAR_PARK_ROAD = "R073"     # existing road beside it; the entrance is an opening in the car park's west edge
CAR_PARK_GATE_Y, CAR_PARK_GATE_HALF_M = -90.0, 6.0
# Two links (owner, 2026-12-25) that join the cut-off pieces to the network; not in OSM, ASSUMED. Each runs straight from
# an existing road's sample nearest `from_xy` to another road's sample (or the pad edge) and takes both ends' heights.
LINKS = [
    {"id": "L001", "name": "Trail Link", "from": "R098", "from_xy": (-94.7, -645.2), "to": "R086", "to_xy": (-68.1, -650.4),
     "width_m": 4.6, "surface": "dirt", "class": "offroad", "group": "offroad", "level_m": 0.0},   # garage lane and 14 trails
    {"id": "L002", "name": "Round Pad Link", "from": "R035", "from_xy": (-162.4, 417.3), "to": "pad", "to_xy": (-122.3, 348.5),
     "width_m": 7.0, "surface": "asphalt", "class": "service", "group": "service", "level_m": 10.0},  # shortest line under 10 % that misses every building
]
GARAGE_SITE_XY = (302.0, -551.0)   # largest OSM building in the south-east technical area (centroid)


def smoothstep(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3 - 2 * t)


def limit_grade_open(z, ds, g):
    """Highest all-cut and lowest all-fill profiles within slope g; their mean (open road)."""
    n = len(z)
    i = np.arange(n)
    dist = np.abs(i[:, None] - i[None, :]) * ds
    low = np.min(z[None, :] + g * dist, axis=1)
    high = np.max(z[None, :] - g * dist, axis=1)
    return 0.5 * (low + high)


class Dtm:
    def __init__(self):
        a = tifffile.imread(DTM).astype(np.float64)
        if not np.isfinite(a).all() or (a < -1e3).any():
            raise SystemExit("DTM has no-data cells")
        self.raw = a
        self.smooth = gaussian_filter(a, DTM_SIGMA_M)

    def at(self, x, y, e0, n0, smooth=True):
        a = self.smooth if smooth else self.raw
        return map_coordinates(a, [DTM_N0 - (np.asarray(y) + n0) - 0.5, np.asarray(x) + e0 - DTM_E0 - 0.5],
                               order=1, mode="nearest")


# ----------------------------------------------------------------------------- roads --

def respace(xy, spacing, closed=False):
    if closed:
        xy = np.vstack([xy, xy[:1]])
    seg = np.hypot(*np.diff(xy, axis=0).T)
    keep = np.r_[True, seg > 1e-6]
    xy = xy[keep]
    s = np.r_[0.0, np.cumsum(np.hypot(*np.diff(xy, axis=0).T))]
    L = s[-1]
    if closed:
        cs = CubicSpline(s, xy, bc_type="periodic")
        n = max(4, int(round(L / spacing)))
        t = np.linspace(0, L, n, endpoint=False)
    else:
        cs = CubicSpline(s, xy) if len(s) >= 4 else None
        n = max(2, int(round(L / spacing)))
        t = np.linspace(0, L, n + 1)
        if cs is None:
            return np.column_stack([np.interp(t, s, xy[:, 0]), np.interp(t, s, xy[:, 1])])
    p = cs(t)
    # arc-length re-parametrise once more (spline length differs slightly from the chord sum)
    s2 = np.r_[0.0, np.cumsum(np.hypot(*np.diff(np.vstack([p, p[:1]]) if closed else p, axis=0).T))]
    L2 = s2[-1]
    n = max(4 if closed else 2, int(round(L2 / spacing)))
    t2 = np.linspace(0, L2, n, endpoint=False) if closed else np.linspace(0, L2, n + 1)
    pp = np.vstack([p, p[:1]]) if closed else p
    return np.column_stack([np.interp(t2, s2, pp[:, 0]), np.interp(t2, s2, pp[:, 1])])


def arclen(xy, closed=False):
    d = np.hypot(*np.diff(np.vstack([xy, xy[:1]]) if closed else xy, axis=0).T)
    return np.r_[0.0, np.cumsum(d)]


def curvature(xy, s):
    dx, dy = np.gradient(xy[:, 0], s), np.gradient(xy[:, 1], s)
    ddx, ddy = np.gradient(dx, s), np.gradient(dy, s)
    return (dx * ddy - dy * ddx) / np.maximum(np.hypot(dx, dy) ** 3, 1e-9)


def build_roads(D, dtm, e0, n0, z0):
    bowl_r = D["bowl"]["centre_line_radius_m"]
    roads = []
    for r in D["roads"]:
        p = np.array(r["xyz"])[:, :2]
        if r["group"] == "bowl":
            ang = np.unwrap(np.arctan2(p[:, 1], p[:, 0]))
            L = abs(ang[-1] - ang[0]) * bowl_r
            n = max(2, int(round(L / SPACING_M)))
            a = np.linspace(ang[0], ang[-1], n + 1)
            xy = np.c_[bowl_r * np.cos(a), bowl_r * np.sin(a)]
        else:
            xy = respace(p, SPACING_M)
            xy[0], xy[-1] = p[0], p[-1]   # keep the junction points exact
        s = arclen(xy)
        ds = s[-1] / max(1, len(s) - 1)
        ground = dtm.at(xy[:, 0], xy[:, 1], e0, n0) - z0
        zs = gaussian_filter1d(ground, Z_SIGMA_M / max(ds, 0.5), mode="nearest")
        g = GRADE_LIMIT.get(r["class"], GRADE_LIMIT.get(r["group"], GRADE_LIMIT_DEFAULT))
        if r["group"] == "bowl":
            g = GRADE_LIMIT["high_speed"]
        z = limit_grade_open(zs, ds, g) if len(zs) > 2 else zs
        roads.append({
            "meta": r, "id": r["id"], "xy": xy, "s": s, "z": z, "ground": ground, "grade_limit": g,
            "hw": (r["width_m"] + WIDEN_M) / 2, "surface": r["surface"], "prio": 1.0,
            "kind": "bowl" if r["group"] == "bowl" else "road",
        })
    return roads


def ramp_weights(s, s_anchor, length):
    return np.clip(1.0 - np.abs(s - s_anchor) / length, 0.0, 1.0)


def _ends(roads, D):
    by_id = {r["id"]: r for r in roads}
    out = {}
    for j in D["junctions"]:
        lst = []
        for rid in j["roads"]:
            r = by_id.get(rid)
            if r is None:
                continue
            if r["meta"]["start_junction"] == j["id"]:
                lst.append((r, True))
            if r["meta"]["end_junction"] == j["id"]:
                lst.append((r, False))
        out[j["id"]] = lst
    return out


def pull_ends(roads, targets):
    """Pull road ends onto target heights with linear ramps (no step where roads join)."""
    for r in roads:
        t0, t1 = targets.get((r["id"], True)), targets.get((r["id"], False))
        for tz, at_start in ((t0, True), (t1, False)):
            if tz is None:
                continue
            k = 0 if at_start else -1
            dz = tz - r["z"][k]
            L = min(max(JUNCTION_RAMP_M, abs(dz) / JUNCTION_RAMP_GRADE), r["s"][-1])
            r["z"] = r["z"] + dz * ramp_weights(r["s"], r["s"][k], L)
        if t0 is not None and t1 is not None:   # short pieces may be pulled twice: put both ends exactly
            t = r["s"] / r["s"][-1]
            r["z"] = r["z"] + (t0 - r["z"][0]) * (1 - t) + (t1 - r["z"][-1]) * t
        elif t0 is not None:
            r["z"] = r["z"] + (t0 - r["z"][0]) * ramp_weights(r["s"], 0.0, r["s"][-1])
        elif t1 is not None:
            r["z"] = r["z"] + (t1 - r["z"][-1]) * ramp_weights(r["s"], r["s"][-1], r["s"][-1])


def pin_junctions(roads, D, fixed, frozen=frozenset(), only=None):
    """Junction height = mean of the road ends there (or of the frozen ends, if any); fixed ends have given
    targets (bowl edge, garage apron). Frozen ends are not moved. `only`: junction ids to treat (None = all)."""
    targets = dict(fixed)
    jz = {}
    for jid, lst in _ends(roads, D).items():
        if only is not None and jid not in only:
            continue
        lst = [(r, a) for r, a in lst if r["kind"] != "bowl"]
        if not lst:
            continue
        fx = [targets[(r["id"], a)] for r, a in lst if (r["id"], a) in fixed]
        fr = [r["z"][0 if a else -1] for r, a in lst if (r["id"], a) in frozen]
        zs = fx or fr or [r["z"][0 if a else -1] for r, a in lst]
        jz[jid] = float(np.mean(zs))
        for r, a in lst:
            if (r["id"], a) not in fixed and (r["id"], a) not in frozen:
                targets[(r["id"], a)] = jz[jid]
    pull_ends(roads, {k: v for k, v in targets.items() if k not in frozen})
    return jz


def junction_planes(roads, D, radius=25.0):
    """Make each junction locally planar: fit a plane to the incident road ends (within `radius` along each road,
    weighted towards the junction) and pull each end onto it, fading out over `radius`. Without this, two roads
    meeting in a Y with different grades leave a steep cross-slope in the gore between them."""
    bowl_j = {j["id"] for j in D["junctions"] if any(x in ("R036", "R037", "R038") for x in j["roads"])}
    for jid, lst in _ends(roads, D).items():
        lst = [(r, a) for r, a in lst if r["kind"] != "bowl"]
        if jid in bowl_j or len(lst) < 2:
            continue
        P, W = [], []
        for r, a in lst:
            dist = r["s"] if a else r["s"][-1] - r["s"]
            m = dist < radius
            P.append(np.c_[r["xy"][m], r["z"][m]])
            W.append(1.0 - dist[m] / radius)
        P, W = np.vstack(P), np.concatenate(W)
        if len(P) < 3:
            continue
        A = np.c_[np.ones(len(P)), P[:, 0] - P[0, 0], P[:, 1] - P[0, 1]] * W[:, None]
        coef, *_ = np.linalg.lstsq(A, P[:, 2] * W, rcond=None)
        for r, a in lst:
            dist = r["s"] if a else r["s"][-1] - r["s"]
            w = smoothstep(1.0 - dist / radius)
            zp = coef[0] + coef[1] * (r["xy"][:, 0] - P[0, 0]) + coef[2] * (r["xy"][:, 1] - P[0, 1])
            r["z"] = r["z"] + w * (zp - r["z"])


def truncate_at_bowl(roads, D, bowl_z):
    """Roads that join the bowl stop at the bowl edge; their end height = the bowl surface there."""
    bowl_j = {j["id"] for j in D["junctions"] if any(x in ("R036", "R037", "R038") for x in j["roads"])}
    ri, ro = D["bowl"]["inner_radius_m"], D["bowl"]["outer_radius_m"]
    fixed = {}
    for r in roads:
        if r["kind"] == "bowl":
            continue
        for at_start, jid in ((True, r["meta"]["start_junction"]), (False, r["meta"]["end_junction"])):
            if jid not in bowl_j:
                continue
            rad = np.hypot(*r["xy"].T)
            inside = (rad >= ri) & (rad <= ro)
            order = np.arange(len(rad)) if not at_start else np.arange(len(rad))[::-1]
            # walk from the far end towards the bowl end; cut at the first sample inside the annulus
            hit = [i for i in order if inside[i]]
            if hit:
                k = hit[0]
                k = min(len(rad) - 1, k + 1) if not at_start else max(0, k - 1)   # 1 sample into the bowl
                sl = slice(k, None) if at_start else slice(0, k + 1)
                for key in ("xy", "z", "ground"):
                    r[key] = r[key][sl]
                r["s"] = arclen(r["xy"])
            p = r["xy"][0 if at_start else -1]
            fixed[(r["id"], at_start)] = float(bowl_z(p[0], p[1]))
    return fixed


# ------------------------------------------------------------- map clean-up checks --

def drop_blocking_buildings(buildings, roads, rects):
    """Removes sheds whose footprint (plus 1.5 m) overlaps a road or one of our own rectangles."""
    keep = []
    for b in buildings:
        c, u = np.array(b["centre_xy"]), np.array([np.cos(b["yaw_rad"]), np.sin(b["yaw_rad"])])
        hl, hw = b["length_m"] / 2 + 1.5, b["width_m"] / 2 + 1.5

        def hits(q, m):
            e = q - c
            return bool(((np.abs(e @ u) < hl + m) & (np.abs(e @ np.array([-u[1], u[0]])) < hw + m)).any())
        hit = [r["id"] for r in roads if hits(r["xy"], r["hw"])]
        for name, rc, ru, rl, rw in rects:
            gx, gy = np.meshgrid(np.linspace(-rl, rl, 40), np.linspace(-rw, rw, 40))
            if hits(rc + gx.reshape(-1, 1) * ru + gy.reshape(-1, 1) * np.array([-ru[1], ru[0]]), 0.0):
                hit.append(name)
        if hit:
            print(f"building at {b['centre_xy']} ({b['length_m']} x {b['width_m']} m) removed: on {hit}")
        else:
            keep.append(b)
    return keep


def reachability(surf, roads, x0, y0):
    """Drivable islands: groups of roads that no paved, dirt or gravel surface joins to the main network."""
    lab, _ = label(surf != SURF["grass"], np.ones((3, 3)))
    size = np.bincount(lab.ravel())
    size[0] = 0
    out = {}
    for r in roads:
        ix = np.round((r["xy"][:, 0] - x0) / CELL_M).astype(int)
        iy = np.round((r["xy"][:, 1] - y0) / CELL_M).astype(int)
        v = np.bincount(lab[iy, ix])
        out.setdefault(int(v.argmax()), []).append(r["id"])
    main_l = int(size.argmax())
    islands = [v for k, v in out.items() if k != main_l]
    print(f"reachability: {len(out[main_l])} of {len(roads)} roads on the main network; islands: {islands}")
    return islands


def link_roads(by_id, pad_c, pad_r, pad_z):
    """LINKS as roads. Built after every other road has its final height, so none of them moves."""
    def sample(rid, xy):
        q = by_id[rid]
        k = int(np.argmin(np.hypot(*(q["xy"] - np.array(xy)).T)))
        return q["xy"][k], float(q["z"][k])
    out = []
    for m in LINKS:
        a, za = sample(m["from"], m["from_xy"])
        if m["to"] == "pad":
            u = (np.array(m["to_xy"]) - pad_c) / np.hypot(*(np.array(m["to_xy"]) - pad_c))
            b, zb = pad_c + u * (pad_r - 1.0), pad_z
        else:
            b, zb = sample(m["to"], m["to_xy"])
        L = float(np.hypot(*(b - a)))
        t = np.linspace(0.0, 1.0, max(2, int(round(L / SPACING_M))) + 1)
        lead = m["level_m"] / L                       # level first, so a side road does not lift the road it leaves
        z = za + (zb - za) * np.clip((t - lead) / (1.0 - lead), 0.0, 1.0)
        z = gaussian_filter1d(z, 1.5, mode="nearest") if m["level_m"] else z
        print(f"link {m['id']} {m['from']} -> {m['to']}: {L:.1f} m, {100 * abs(zb - za) / L:.1f} %")
        meta = {**{k: m[k] for k in ("id", "name", "group", "class", "surface", "width_m")}, "width_status": "ASSUMED",
                "bank_rad": 0.0, "start_junction": "", "end_junction": "", "oneway": False, "osm_way_ids": []}
        out.append({"meta": meta, "id": m["id"], "xy": a + (b - a) * t[:, None], "s": t * L, "z": z, "grade_limit": abs(zb - za) / (L - m["level_m"]),
                    "hw": (m["width_m"] + WIDEN_M) / 2, "surface": m["surface"], "prio": 1.0, "kind": "road"})
    return out


# ------------------------------------------------------------------ custom circuit --

def load_custom(e0, n0, z0):
    c = np.genfromtxt(CUSTOM_CSV, delimiter=",", names=True)
    meta = json.loads(CUSTOM_CSV.with_suffix(".json").read_text(encoding="utf-8"))
    dx, dy = CUSTOM_ORIGIN_E - e0, CUSTOM_ORIGIN_N - n0
    dz = CUSTOM_ORIGIN_OD - z0
    xy = np.c_[c["x_m"] + dx, c["y_m"] + dy]
    return {"id": "TT", "meta": meta, "xy": xy, "s": c["s_m"].copy(), "z": c["z_m"] + dz,
            "hw": (float(meta["width_m"]) + WIDEN_M) / 2, "surface": "asphalt", "prio": PRIO["tt"], "kind": "tt",
            "closed": True, "length": float(meta["length_m"]), "csv": c, "offset": (dx, dy, dz)}


def tt_kerbs(tt):
    s, xy = tt["s"], tt["xy"]
    k = np.abs(curvature(np.vstack([xy[-3:], xy, xy[:3]]), np.r_[s[-3:] - tt["length"], s, s[:3] + tt["length"]])[3:-3])
    return k > KERB_CURVATURE


GORE_REACH_M = 70.0      # along each road from the junction
GORE_ROAD_GRADE = 0.06   # ASSUMED: cross-slope allowed while two road surfaces overlap
GORE_BANK_GRADE = 0.25   # ASSUMED: grass bank allowed in the gap once the road edges separate
GORE_ITERS = 20
GORE_JUNCTION_GRADE = 0.15  # ASSUMED: next to the junction the pull may change a road's grade by up to 15 %
GORE_RAMP_GRADE = 0.08   # ASSUMED: the pull fades along the road at <= 8 %


def gore_constraint(roads, D):
    """Roads meeting in a narrow Y overlap for tens of metres; if their profiles differ there (e.g. one was
    re-pinned to the circuit) the plane fit near the junction is not enough and the gore between them becomes a
    wall (J032: 90 % cross-slope). For each pair of roads at a junction, limit the height difference between a
    sample and the nearest point of the other road to what the gap can carry (road cross-slope over the overlap,
    a grass bank beyond the edges); move both roads half-way each (samples on the circuit stay put)."""
    bowl_j = {j["id"] for j in D["junctions"] if any(x in ("R036", "R037", "R038") for x in j["roads"])}
    report = {}
    for jid, lst in _ends(roads, D).items():
        lst = [(r, a) for r, a in lst if r["kind"] != "bowl"]
        if jid in bowl_j or len(lst) < 2:
            continue
        base = {id(r): r["z"].copy() for r, _a in lst}
        acc = {id(r): np.zeros_like(r["z"]) for r, _a in lst}
        for _ in range(GORE_ITERS):
            corr = [np.zeros_like(r["z"]) for r, _a in lst]
            for ia, (ra, aa) in enumerate(lst):
                da = ra["s"] if aa else ra["s"][-1] - ra["s"]
                for ib, (rb, ab) in enumerate(lst):
                    if ib == ia or rb is ra:
                        continue
                    db = rb["s"] if ab else rb["s"][-1] - rb["s"]
                    mb = db < GORE_REACH_M
                    if mb.sum() < 2:
                        continue
                    sep, j = cKDTree(rb["xy"][mb]).query(ra["xy"])
                    zb = rb["z"][mb][j]
                    hw = ra["hw"] + rb["hw"]
                    allowed = GORE_ROAD_GRADE * np.minimum(sep, hw) + GORE_BANK_GRADE * np.maximum(sep - hw, 0.0)
                    dz = ra["z"] - zb
                    excess = np.sign(dz) * np.maximum(np.abs(dz) - allowed, 0.0)
                    excess[(da >= GORE_REACH_M) | (da < 0.5)] = 0.0
                    lock_a = ra.get("tt_on")
                    lock_b = rb.get("tt_on")
                    share = np.full(len(excess), 0.5)
                    if lock_b is not None:
                        share[lock_b[mb][j]] = 1.0
                    if lock_a is not None:
                        share[lock_a] = 0.0
                    c = -excess * share
                    better = np.abs(c) > np.abs(corr[ia])
                    corr[ia][better] = c[better]
            moved = 0.0
            for (r, a), c in zip(lst, corr):
                if not c.any():
                    continue
                # Accumulated pull, spread as ramps (<= GORE_RAMP_GRADE), zero at the junction and on the circuit.
                tgt = acc[id(r)] + 0.6 * c
                dist = np.abs(r["s"][:, None] - r["s"][None, :])
                up = np.max(np.maximum(tgt, 0.0)[None, :] - GORE_RAMP_GRADE * dist, axis=1).clip(0.0)
                dn = np.max(np.maximum(-tgt, 0.0)[None, :] - GORE_RAMP_GRADE * dist, axis=1).clip(0.0)
                cap = GORE_JUNCTION_GRADE * dist[:, 0 if a else -1]
                if r.get("tt_on") is not None and r["tt_on"].any():
                    cap = np.minimum(cap, GORE_RAMP_GRADE * np.min(dist[:, r["tt_on"]], axis=1))
                new = np.minimum(up, cap) - np.minimum(dn, cap)
                moved = max(moved, float(np.abs(new - acc[id(r)]).max()))
                acc[id(r)] = new
                r["z"] = base[id(r)] + new
                report[(jid, r["id"])] = float(np.abs(new).max())
            if moved < 0.02:
                break
    return {f"{k[0]}/{k[1]}": round(v, 2) for k, v in sorted(report.items()) if v > 0.05}


def pin_to_tt(roads, tt):
    """Pull every road's height onto the circuit's surface wherever its centre line is on that surface."""
    tree = cKDTree(tt["xy"])
    report = []
    for r in roads:
        if r["kind"] == "bowl":
            continue
        d, j = tree.query(r["xy"])
        reach = tt["hw"] + r["hw"] + SH_M
        on = d <= reach
        near = smoothstep((reach + TT_NEAR_M - d) / TT_NEAR_M)   # soft pull just outside the course's surface
        if not (near > 0).any():
            continue
        # heading difference -> shared (parallel) vs crossing
        tr = np.gradient(r["xy"], axis=0)
        tc = np.gradient(tt["xy"], axis=0)[j]
        cosang = np.abs((tr * tc).sum(1)) / np.maximum(np.hypot(*tr.T) * np.hypot(*tc.T), 1e-9)
        target = tt["z"][j]
        dz = np.where(near > 0, target - r["z"], 0.0)
        # Ramp the correction out from the pinned stretch: for each sample, the strongest decayed influence.
        s = r["s"]
        corr = np.zeros_like(s)
        weight = np.zeros_like(s)
        idx_on = np.flatnonzero(on)
        for i in np.flatnonzero(near > 0):
            L = max(TT_RAMP_M, abs(dz[i]) / TT_RAMP_GRADE)
            w = near[i] * np.clip(1 - np.abs(s - s[i]) / L, 0, 1)
            better = w > weight
            corr[better] = dz[i]
            weight[better] = w[better]
        weight[on] = 1.0
        corr[on] = dz[on]
        # smooth the correction along the road (it is piecewise in the ramps), keep pinned samples exact
        corr_s = gaussian_filter1d(corr * weight, 3.0, mode="nearest")
        corr_s[on] = dz[on]
        old = r["z"].copy()
        r["z"] = r["z"] + corr_s
        r["tt_on"] = on
        if not on.any():
            continue
        # stretches
        runs = np.split(idx_on, np.flatnonzero(np.diff(idx_on) > 1) + 1)
        for run in runs:
            par = float(np.median(cosang[run]))
            report.append({
                "road": r["id"], "name": r["meta"]["name"], "s0_m": round(float(s[run[0]]), 1),
                "s1_m": round(float(s[run[-1]]), 1), "length_m": round(float(s[run[-1]] - s[run[0]]), 1),
                "kind": "shared" if par > 0.85 and s[run[-1]] - s[run[0]] > 2 * tt["hw"] + 5 else "crossing",
                "max_height_change_m": round(float(np.max(np.abs(r["z"][run] - old[run]))), 2),
                "max_ramp_change_m": round(float(np.max(np.abs(r["z"] - old))), 2),
                "mean_offset_from_tt_centre_m": round(float(np.mean(d[run])), 1),
            })
    return report


# ---------------------------------------------------------------- drive surface --

class Grid:
    def __init__(self, x0, y0, nx, ny):
        self.x0, self.y0, self.nx, self.ny = x0, y0, nx, ny
        n = nx * ny
        self.W = np.zeros(n)
        self.WH = np.zeros(n)
        self.dmin = np.full(n, np.inf)
        self.best_in = np.zeros(n)
        self.wmax = np.zeros(n)
        self.surf = np.full(n, SURF["grass"], dtype=np.uint8)

    def window(self, xmin, ymin, xmax, ymax):
        i0 = max(0, int(np.floor((xmin - self.x0) / CELL_M)))
        i1 = min(self.nx - 1, int(np.ceil((xmax - self.x0) / CELL_M)))
        j0 = max(0, int(np.floor((ymin - self.y0) / CELL_M)))
        j1 = min(self.ny - 1, int(np.ceil((ymax - self.y0) / CELL_M)))
        ix, iy = np.meshgrid(np.arange(i0, i1 + 1), np.arange(j0, j1 + 1))
        ix, iy = ix.ravel(), iy.ravel()
        return iy * self.nx + ix, self.x0 + ix * CELL_M, self.y0 + iy * CELL_M

    def add(self, flat, h, d, hw, prio, surf_id, kerb=None):
        m = d < SH_M
        flat, h, d = flat[m], h[m], d[m]
        w = prio * smoothstep((SH_M - d) / (SH_M + min(hw, 4.0)))
        np.add.at(self.W, flat, w)
        np.maximum.at(self.wmax, flat, w)
        np.add.at(self.WH, flat, w * h)
        np.minimum.at(self.dmin, flat, d)
        inside = d <= 0
        if kerb is not None:
            kk = kerb[m] & (d > 0) & (d <= KERB_W)
            sel = kk & (self.surf[flat] == SURF["grass"])
            self.surf[flat[sel]] = SURF["kerb"]
        f, ww = flat[inside], w[inside]
        better = ww > self.best_in[f]
        self.best_in[f[better]] = ww[better]
        self.surf[f[better]] = surf_id


def project_polyline(xy, s, qx, qy, closed):
    """Station, lateral offset (+ left) and distance beyond the ends for query points (dense 0.25 m search)."""
    L = s[-1] + (np.hypot(*(xy[0] - xy[-1])) if closed else 0.0)
    sd = np.arange(0.0, L, 0.25)
    if closed:
        xyc = np.vstack([xy, xy[:1]])
        sc = np.r_[s, L]
    else:
        xyc, sc = xy, s
        sd = np.r_[sd, s[-1]]
    px, py = np.interp(sd, sc, xyc[:, 0]), np.interp(sd, sc, xyc[:, 1])
    tx, ty = np.gradient(px), np.gradient(py)
    tn = np.hypot(tx, ty)
    tx, ty = tx / tn, ty / tn
    _, j = cKDTree(np.c_[px, py]).query(np.c_[qx, qy])
    along = (qx - px[j]) * tx[j] + (qy - py[j]) * ty[j]
    e = -(qx - px[j]) * ty[j] + (qy - py[j]) * tx[j]
    sq = sd[j] + along
    beyond = np.zeros_like(sq)
    if closed:
        sq = np.mod(sq, L)
    else:
        beyond = np.maximum(-sq, 0) + np.maximum(sq - s[-1], 0)
        sq = np.clip(sq, 0, s[-1])
    return sq, e, beyond, L


def raster_road(G, r):
    xy, s = r["xy"], r["s"]
    reach = r["hw"] + SH_M + 1.5
    flat, qx, qy = G.window(xy[:, 0].min() - reach, xy[:, 1].min() - reach, xy[:, 0].max() + reach, xy[:, 1].max() + reach)
    closed = r.get("closed", False)
    # cheap pre-filter on the 2 m samples
    dd, _ = cKDTree(xy).query(np.c_[qx, qy], distance_upper_bound=reach + 2.0)
    m = np.isfinite(dd)
    flat, qx, qy = flat[m], qx[m], qy[m]
    sq, e, beyond, L = project_polyline(xy, s, qx, qy, closed)
    d = np.maximum(np.abs(e) - r["hw"], beyond)
    if closed:
        zc = CubicSpline(np.r_[s, L], np.r_[r["z"], r["z"][0]], bc_type="periodic")(sq)
    else:
        zc = CubicSpline(s, r["z"])(sq) if len(s) >= 4 else np.interp(sq, s, r["z"])
    kerb = None
    if r.get("kerb_mask") is not None:
        km = r["kerb_mask"].astype(float)
        kerb = np.interp(sq, np.r_[s, L], np.r_[km, km[0]]) > 0.5
    G.add(flat, zc, d, r["hw"], r["prio"], SURF.get(r["surface"], 0), kerb)


def bowl_section(D):
    """Cross-section offset P(r) relative to the centre line, from the lane table (published neutral speeds)."""
    b = D["bowl"]
    rc = np.array([l["centre_radius_m"] for l in b["lanes"]])
    tb = np.tan(np.radians([l["bank_deg_from_formula"] for l in b["lanes"]]))
    r0 = b["centre_line_radius_m"]
    rr = np.arange(b["inner_radius_m"] - 10, b["outer_radius_m"] + 10.001, 0.05)
    tan_r = np.interp(rr, rc, tb)               # constant beyond lanes 1 and 5
    P = np.r_[0.0, np.cumsum(0.5 * (tan_r[1:] + tan_r[:-1]) * 0.05)]
    P -= np.interp(r0, rr, P)
    return rr, P, tan_r


def bowl_profile(D, dtm, e0, n0, z0):
    """Centre-line height round the bowl (smoothed LIDAR, near level), periodic in angle."""
    r0 = D["bowl"]["centre_line_radius_m"]
    a = np.linspace(-np.pi, np.pi, 1440, endpoint=False)
    zc = dtm.at(r0 * np.cos(a), r0 * np.sin(a), e0, n0) - z0
    ds = 2 * np.pi * r0 / len(a)
    zc = gaussian_filter1d(zc, 60.0 / ds, mode="wrap")
    return a, zc


def raster_bowl(G, D, a_tab, zc_tab, rr, P):
    b = D["bowl"]
    ri, ro = b["inner_radius_m"], b["outer_radius_m"]
    R = ro + SH_M + 1
    flat, qx, qy = G.window(-R, -R, R, R)
    r = np.hypot(qx, qy)
    m = (r > ri - SH_M - 1) & (r < R)
    flat, qx, qy, r = flat[m], qx[m], qy[m], r[m]
    a = np.arctan2(qy, qx)
    zc = np.interp(a, np.r_[a_tab, a_tab[0] + 2 * np.pi], np.r_[zc_tab, zc_tab[0]], period=2 * np.pi)
    h = zc + np.interp(r, rr, P)
    d = np.maximum(ri - r, r - ro)
    G.add(flat, h, d, (ro - ri) / 2, PRIO["bowl"], SURF["asphalt"])


def disc_footprint(G, cx, cy, radius, z, prio, surf):
    R = radius + SH_M + 1
    flat, qx, qy = G.window(cx - R, cy - R, cx + R, cy + R)
    d = np.hypot(qx - cx, qy - cy) - radius
    G.add(flat, np.full(d.shape, z), d, radius, prio, surf)


def rect_footprint(G, c, u, half_len, half_wid, z, prio, surf):
    """Oriented rectangle (u = unit long axis) at constant height z."""
    R = np.hypot(half_len, half_wid) + SH_M + 1
    flat, qx, qy = G.window(c[0] - R, c[1] - R, c[0] + R, c[1] + R)
    lx = (qx - c[0]) * u[0] + (qy - c[1]) * u[1]
    ly = -(qx - c[0]) * u[1] + (qy - c[1]) * u[0]
    d = np.maximum(np.abs(lx) - half_len, np.abs(ly) - half_wid)
    G.add(flat, np.full(d.shape, z), d, min(half_len, half_wid), prio, surf)


# -------------------------------------------------------------------- buildings --

def load_buildings(D, e0, n0):
    from matplotlib.path import Path as MplPath
    from pyproj import Transformer
    poly = MplPath(np.array(D["boundary_xy"]))
    root = ET.parse(OSM).getroot()
    tf = Transformer.from_crs(4326, 27700, always_xy=True)
    nodes = {n.get("id"): (float(n.get("lon")), float(n.get("lat"))) for n in root.iter("node")}
    out = []
    for w in root.iter("way"):
        tags = {t.get("k"): t.get("v") for t in w.iter("tag")}
        if "building" not in tags:
            continue
        ll = np.array([nodes[nd.get("ref")] for nd in w.findall("nd") if nd.get("ref") in nodes])
        if len(ll) < 4:
            continue
        e, n = tf.transform(ll[:, 0], ll[:, 1])
        xy = np.c_[e - e0, n - n0]
        c = xy[:-1].mean(0)
        if not poly.contains_point(c):
            continue
        # minimum-area oriented rectangle (edge directions of the footprint)
        best = None
        for k in range(len(xy) - 1):
            v = xy[k + 1] - xy[k]
            if np.hypot(*v) < 0.5:
                continue
            u = v / np.hypot(*v)
            lx = (xy - c) @ u
            ly = (xy - c) @ np.array([-u[1], u[0]])
            area = np.ptp(lx) * np.ptp(ly)
            if best is None or area < best[0]:
                cc = c + u * (lx.max() + lx.min()) / 2 + np.array([-u[1], u[0]]) * (ly.max() + ly.min()) / 2
                best = (area, cc, u, np.ptp(lx), np.ptp(ly))
        area, cc, u, a, b = best
        if a < b:
            u, a, b = np.array([-u[1], u[0]]), b, a
        out.append({"centre_xy": [round(float(cc[0]), 2), round(float(cc[1]), 2)],
                    "yaw_rad": round(float(np.arctan2(u[1], u[0])), 4),
                    "length_m": round(float(a), 1), "width_m": round(float(b), 1), "area_m2": round(float(area))})
    return out


def workshop_path(D, e0, n0, g):
    """Shortest OSM yard-road path from the garage site to the nearest node of the design network (ODbL)."""
    import heapq
    from matplotlib.path import Path as MplPath
    o = json.loads((ROOT / "track/source/osm/vale_pg_osm_bng.json").read_text(encoding="utf-8"))
    poly = MplPath(np.array(D["boundary_xy"]))
    dw = {w for r in D["roads"] for w in r["osm_way_ids"]}
    pos, adj, net = {}, {}, set()
    for w in o["roads"]:
        ids, xy = w["node_ids"], np.array(w["en"]) - [e0, n0]
        for i, p in zip(ids, xy):
            pos[i] = p
            if w["osm_id"] in dw:
                net.add(i)
        for a, b, pa in zip(ids[:-1], ids[1:], xy[:-1]):
            if not poly.contains_point(pa, radius=30) and not poly.contains_point(pa, radius=-30):
                continue
            d = float(np.hypot(*(pos[a] - pos[b])))
            adj.setdefault(a, []).append((b, d))
            adj.setdefault(b, []).append((a, d))
    src = min(adj, key=lambda i: np.hypot(*(pos[i] - g)))
    dist, prev, pq = {src: 0.0}, {}, [(0.0, src)]
    u = None
    while pq:
        d, u = heapq.heappop(pq)
        if u in net:
            break
        if d > dist[u]:
            continue
        for v, w in adj.get(u, []):
            if d + w < dist.get(v, 1e18):
                dist[v], prev[v] = d + w, u
                heapq.heappush(pq, (d + w, v))
    path = [u]
    while path[-1] != src:
        path.append(prev[path[-1]])
    xy = np.array([pos[i] for i in path])
    jd = [(np.hypot(*(np.array(j["xyz"][:2]) - xy[0])), j["id"]) for j in D["junctions"]]
    dj, jid = min(jd)
    if dj > 5.0:
        raise SystemExit(f"workshop path ends {dj:.1f} m from the nearest junction")
    xy[0] = next(np.array(j["xyz"][:2]) for j in D["junctions"] if j["id"] == jid)
    return xy, jid


# ------------------------------------------------------------------------- main --

def main():
    D = json.loads(DESIGN.read_text(encoding="utf-8"))
    e0, n0, z0 = D["origin_bng_easting_m"], D["origin_bng_northing_m"], D["origin_ground_od_m"]
    dtm = Dtm()
    print("DTM loaded")

    # Garage site: our own placeholder building on the largest south-east footprint (OSM gives only where).
    buildings = load_buildings(D, e0, n0)
    gi = int(np.argmin([np.hypot(b["centre_xy"][0] - GARAGE_SITE_XY[0], b["centre_xy"][1] - GARAGE_SITE_XY[1]) for b in buildings]))
    gb = buildings.pop(gi)
    gc = np.array(gb["centre_xy"])
    gu = np.array([np.cos(gb["yaw_rad"]), np.sin(gb["yaw_rad"])])
    gv = np.array([-gu[1], gu[0]])
    path_xy, join_id = workshop_path(D, e0, n0, gc)        # OSM yard roads, network junction -> garage
    door_side = gv if (path_xy[-1] - gc) @ gv > 0 else -gv  # long side facing the yard road
    G_LEN, G_DEP, G_H = min(gb["length_m"], 60.0), min(gb["width_m"], 40.0), 9.0  # our own box, placeholder
    door = gc + door_side * G_DEP / 2
    apron_c = door + door_side * 15.0
    apron_z = float(dtm.at([apron_c[0]], [apron_c[1]], e0, n0)[0] - z0)
    apron_edge = door + door_side * 30.0
    far = np.hypot(*(path_xy - gc).T) > max(G_LEN, G_DEP) / 2 + 35.0
    cut = int(np.flatnonzero(~far)[0]) if (~far).any() else len(path_xy)
    lane = np.vstack([path_xy[:cut], apron_edge[None, :]])
    lane_design = {"id": "G001", "name": "Workshop Lane", "group": "service", "class": "service", "surface": "asphalt",
                   "width_m": 7.0, "width_status": "ASSUMED", "bank_rad": 0.0, "start_junction": join_id, "end_junction": "",
                   "oneway": False, "osm_way_ids": [], "xyz": np.c_[lane, np.zeros(len(lane))].tolist()}
    D = dict(D)
    D["roads"] = D["roads"] + [lane_design]
    D["junctions"] = [dict(j, roads=j["roads"] + ["G001"]) if j["id"] == join_id else j for j in D["junctions"]]

    roads = build_roads(D, dtm, e0, n0, z0)
    by_id = {r["id"]: r for r in roads}

    # Bowl: centre-line profile and lane cross-section (the annulus footprint carries the surface).
    rr, P, tan_r = bowl_section(D)
    a_tab, zc_tab = bowl_profile(D, dtm, e0, n0, z0)

    def bowl_z(x, y):
        a = np.arctan2(y, x)
        zc = np.interp(a, np.r_[a_tab, a_tab[0] + 2 * np.pi], np.r_[zc_tab, zc_tab[0]], period=2 * np.pi)
        return zc + np.interp(np.hypot(x, y), rr, P)

    for r in roads:
        if r["kind"] == "bowl":
            r["z"] = bowl_z(r["xy"][:, 0], r["xy"][:, 1])
            r["prio"] = 0.0
    fixed = truncate_at_bowl(roads, D, bowl_z)
    fixed[("G001", False)] = apron_z
    jz = pin_junctions(roads, D, fixed)
    tt = load_custom(e0, n0, z0)
    tt["kerb_mask"] = tt_kerbs(tt)
    overlap = pin_to_tt(roads, tt)
    # Junctions where the course pinned an end: the pinned end sets the height, the others follow.
    frozen = set()
    for r in roads:
        on = r.get("tt_on")
        if on is not None:
            if on[0]:
                frozen.add((r["id"], True))
            if on[-1]:
                frozen.add((r["id"], False))
    touched = {jid for jid, lst in _ends(roads, D).items() if any((r["id"], a) in frozen for r, a in lst)}
    jz.update(pin_junctions(roads, D, fixed, frozenset(frozen), only=touched))
    junction_planes(roads, D)
    gore = gore_constraint(roads, D)
    print("gore constraint (max pull per junction/road, m):", gore)
    for jid, lst in _ends(roads, D).items():
        zs = [r["z"][0 if a else -1] for r, a in lst if r["kind"] != "bowl"]
        if zs:
            jz[jid] = float(np.mean(zs))
    print(f"{len(roads)} roads; {len(overlap)} stretches on the custom circuit; {len(touched)} junctions re-pinned")
    spur = by_id["G001"]

    garage = {
        "name": "Vale Workshop (placeholder)",
        "centre_xy": [round(float(gc[0]), 2), round(float(gc[1]), 2)],
        "yaw_rad": gb["yaw_rad"], "length_m": G_LEN, "depth_m": G_DEP, "height_m": G_H,
        "floor_z_m": round(apron_z, 3),
        "door_side_xy": [round(float(door_side[0]), 4), round(float(door_side[1]), 4)],
        "door_centre_xy": [round(float(door[0]), 2), round(float(door[1]), 2)],
        "apron": {"centre_xy": [round(float(apron_c[0]), 2), round(float(apron_c[1]), 2)], "half_length_m": 20.0,
                  "half_depth_m": 15.0, "z_m": round(apron_z, 3), "surface": "concrete"},
        "bay": {"centre_xy": [round(float((door + door_side * 6.0)[0]), 2), round(float((door + door_side * 6.0)[1]), 2)],
                "half_width_m": 2.5, "half_depth_m": 5.0, "note": "drive-in bay marked on the apron in front of the door; trigger = car centre inside"},
        "site_from": "OSM building footprint (ODbL) centroid/orientation only; building is our own plain box",
        "access_road": "G001 (Workshop Lane, OSM yard roads, joins the network at %s)" % join_id,
    }
    spawn_xy = door + door_side * 26.0
    spawn = {"xy": [round(float(spawn_xy[0]), 2), round(float(spawn_xy[1]), 2)],
             "yaw_rad": round(float(np.arctan2(-door_side[1], -door_side[0]) + np.pi), 4),
             "note": "on the garage apron, facing away from the door (towards Workshop Lane)"}

    # Central car park (after every road has its final height, so none of them moves): level with the road at its entrance.
    cp_c = np.array(CAR_PARK["centre_xy"])
    cp_u = np.array([np.cos(CAR_PARK["yaw_rad"]), np.sin(CAR_PARK["yaw_rad"])])
    cp_l, cp_w = CAR_PARK["half_length_m"], CAR_PARK["half_depth_m"]
    cp_r = by_id[CAR_PARK_ROAD]
    gk = int(np.argmin(np.hypot(cp_r["xy"][:, 0] - (cp_c[0] - cp_w), cp_r["xy"][:, 1] - CAR_PARK_GATE_Y)))
    cp_z = float(cp_r["z"][gk])
    gate_x0, gate_x1 = float(cp_r["xy"][gk, 0] + cp_r["hw"] - 0.5), float(cp_c[0] - cp_w + 1.0)
    gate = {"centre_xy": [round((gate_x0 + gate_x1) / 2, 2), CAR_PARK_GATE_Y], "half_length_m": round((gate_x1 - gate_x0) / 2, 2),
            "half_width_m": CAR_PARK_GATE_HALF_M}
    buildings = drop_blocking_buildings(buildings, roads, [
        ("car park", cp_c, cp_u, cp_l + 6.0, cp_w + 6.0), ("garage apron", apron_c, gu, 20.0, 15.0)])
    car_park = {
        "name": "Vale Car Park", "centre_xy": [float(v) for v in cp_c], "yaw_rad": round(CAR_PARK["yaw_rad"], 6),
        "half_length_m": cp_l, "half_depth_m": cp_w, "z_m": round(cp_z, 3), "surface": "asphalt", "status": "ASSUMED (our own design)",
        "spawn": {"xy": [16.0, CAR_PARK_GATE_Y], "yaw_rad": round(float(np.pi), 6), "note": "in the entrance aisle, facing the exit onto the existing road"},
        "gate": gate, "road": CAR_PARK_ROAD,
    }

    # --------------------------------------------------------- drive surface
    bxy = np.array(D["boundary_xy"])
    x0 = np.floor(bxy[:, 0].min() - MARGIN_M)
    y0 = np.floor(bxy[:, 1].min() - MARGIN_M)
    nx = int(np.ceil(bxy[:, 0].max() + MARGIN_M - x0)) + 1
    ny = int(np.ceil(bxy[:, 1].max() + MARGIN_M - y0)) + 1
    G = Grid(x0, y0, nx, ny)
    pad = D["pad"]
    pc = np.array(pad["centre_xy"])
    pad_r = pad["published_diameter_m"] / 2
    flat, qx, qy = G.window(pc[0] - pad_r, pc[1] - pad_r, pc[0] + pad_r, pc[1] + pad_r)
    inside = np.hypot(qx - pc[0], qy - pc[1]) <= pad_r
    pad_z = float(np.mean(dtm.at(qx[inside], qy[inside], e0, n0)) - z0)
    links = link_roads(by_id, pc, pad_r, pad_z)
    roads += links
    assert len(drop_blocking_buildings(buildings, links, [])) == len(buildings), "a link runs into a building"
    for r in roads:
        if r["prio"] > 0:
            raster_road(G, r)
    raster_road(G, tt)
    raster_bowl(G, D, a_tab, zc_tab, rr, P)
    disc_footprint(G, pc[0], pc[1], pad_r, pad_z, PRIO["pad"], SURF["concrete"])
    rect_footprint(G, apron_c, gu, 20.0, 15.0, apron_z, PRIO["apron"], SURF["concrete"])
    rect_footprint(G, cp_c, cp_u, cp_l, cp_w, cp_z, PRIO["car_park"], SURF["asphalt"])
    rect_footprint(G, np.array(gate["centre_xy"]), np.array([1.0, 0.0]), gate["half_length_m"], gate["half_width_m"], cp_z, 1.0, SURF["asphalt"])
    print("roads rasterised")

    gx = x0 + CELL_M * np.arange(nx)
    gy = y0 + CELL_M * np.arange(ny)
    GX, GY = np.meshgrid(gx, gy)
    dtm_g = (dtm.at(GX.ravel(), GY.ravel(), e0, n0) - z0)
    mask = G.W > 0
    H = np.where(mask, G.WH / np.where(mask, G.W, 1), 0.0)
    c = np.where(mask, H - dtm_g, 0.0).reshape(ny, nx)
    dist, (ii, jj) = distance_transform_edt(~mask.reshape(ny, nx), return_indices=True)
    c_near = c[ii, jj]
    c_blur = gaussian_filter(c_near, 3.0)
    c_ext = c_near + (c_blur - c_near) * smoothstep(dist / 2.0)
    off = dtm_g.reshape(ny, nx) + c_ext * (1 - smoothstep(dist / BLEND_M))
    field = np.where(mask.reshape(ny, nx), H.reshape(ny, nx), off)
    # Junction blend zones (other roads give > 5% of the weight): relax towards a smooth surface (masked
    # Gaussian iterations; nodes outside the zones stay fixed, so single-road surfaces keep their exact data).
    zone = (mask & (G.W - G.wmax > 0.05 * G.W)).reshape(ny, nx)
    zone = binary_dilation(zone, iterations=2) & mask.reshape(ny, nx)
    for _ in range(JUNCTION_RELAX_ITERS):
        field = np.where(zone, gaussian_filter(field, 1.5), field)
    surf = G.surf.reshape(ny, nx)
    ride = 1.0 - smoothstep(distance_transform_edt(surf == SURF["grass"]) / RIDE_SHOULDER_M)
    rad = np.hypot(GX, GY)
    b_in, b_out = D["bowl"]["inner_radius_m"], D["bowl"]["outer_radius_m"]
    ride *= smoothstep((np.maximum(b_in - rad, rad - b_out) - 3.0) / 8.0)
    for _ in range(RIDE_PASSES):
        field = field + ride * (gaussian_filter(field, RIDE_SIGMA_M / CELL_M) - field)
    islands = reachability(surf, roads, x0, y0)          # before the gravel, which must not count as a way through
    props = furniture(roads, D["junctions"], tt, surf, x0, y0, buildings)

    OUT_TER.mkdir(exist_ok=True)
    field.astype("<f4").tofile(OUT_TER / f"{NAME}_ground.f32")
    surf.astype(np.uint8).tofile(OUT_TER / f"{NAME}_surface.u8")
    # Same ids as an 8-bit PGM + legend, in the format of sim/Surface GridSurfaceProvider.Load (north-up image).
    with open(OUT_TER / f"{NAME}_surface_map.pgm", "wb") as f:
        f.write(f"P5\n{nx} {ny}\n255\n".encode("ascii"))
        f.write(surf[::-1].astype(np.uint8).tobytes())
    (OUT_TER / f"{NAME}_surface_map.json").write_text(json.dumps({
        "_note": "Generated by tools/track/build_vale_pg.py. Surface per 1 m node of the Vale drive surface; for GridSurfaceProvider.",
        "image": f"{NAME}_surface_map.pgm", "origin_x_m": float(x0) - CELL_M / 2, "origin_y_m": float(y0) - CELL_M / 2,
        "cell_m": CELL_M, "legend": {"0": "asphalt", "1": "grass", "2": "asphalt", "3": "concrete", "4": "dirt", "5": "gravel"},
        "legend_note": "id 2 = painted kerb (no kerb entry in the surface table yet, so asphalt)", "outside": "grass"}, indent=1) + "\n")

    # ------------------------------------------------------------- checks
    def field_at(x, y):
        return map_coordinates(field, [(np.asarray(y) - y0) / CELL_M, (np.asarray(x) - x0) / CELL_M], order=1)
    road_dev = []
    for r in roads + [tt]:
        if r["prio"] <= 0:
            continue
        dv = np.abs(field_at(r["xy"][:, 0], r["xy"][:, 1]) - r["z"])
        road_dev.append((float(np.percentile(dv, 99)), float(dv.max()), r["id"]))
    tt_dev = np.abs(field_at(tt["xy"][:, 0], tt["xy"][:, 1]) - tt["z"])
    gxx, gyy = np.gradient(field, CELL_M)
    slope = np.hypot(gxx, gyy)
    onroad = surf != SURF["grass"]
    stats = {
        "nodes": [nx, ny],
        "height_min_m": round(float(field.min()), 2), "height_max_m": round(float(field.max()), 2),
        "road_nodes": int(onroad.sum()),
        "max_slope_on_road_pct": round(float(slope[onroad].max() * 100), 1),
        "p99_slope_on_road_pct": round(float(np.percentile(slope[onroad], 99) * 100), 1),
        "max_slope_off_road_pct": round(float(slope[~onroad].max() * 100), 1),
        "tt_centre_line_max_abs_field_minus_data_m": round(float(tt_dev.max()), 3),
        "worst_roads_p99_abs_field_minus_data_m": sorted(road_dev, reverse=True)[:6],
        "max_cut_fill_on_road_m": round(float(np.max(np.abs((field - dtm_g.reshape(ny, nx))[onroad]))), 2),
    }

    # --------------------------------------------------------- road file
    rows = ["road_id,s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad,surface"]
    roads_meta = []
    sec_bank = float(np.interp(D["bowl"]["centre_line_radius_m"], rr, tan_r))
    for r in roads:
        m = r["meta"]
        bank = -np.arctan(sec_bank) if r["kind"] == "bowl" else 0.0  # anticlockwise: right edge higher
        z_built = field_at(r["xy"][:, 0], r["xy"][:, 1])   # as built (junction blends, ride smoothing), not the design profile
        for i in range(len(r["s"])):
            rows.append(f"{r['id']},{r['s'][i]:.3f},{r['xy'][i, 0]:.3f},{r['xy'][i, 1]:.3f},{z_built[i]:.3f},"
                        f"{r['hw']:.2f},{r['hw']:.2f},{bank:.5f},{r['surface']}")
        grade = np.abs(np.gradient(r["z"], r["s"])) if len(r["s"]) > 2 else np.array([0.0])
        roads_meta.append({
            "id": r["id"], "name": m["name"], "group": m["group"], "class": m["class"], "surface": r["surface"],
            "width_m": round(2 * r["hw"], 2) if r["kind"] != "bowl" else m["width_m"], "width_status": m["width_status"],
            "start_junction": m["start_junction"], "end_junction": m["end_junction"], "oneway": m["oneway"],
            "length_m": round(float(r["s"][-1]), 2), "samples": len(r["s"]),
            "max_grade_pct": round(float(grade.max() * 100), 1),
            "grade_limit_pct": round(r["grade_limit"] * 100, 1),
            "max_cut_fill_m": round(float(np.max(np.abs(r["z"] - r.get("ground", r["z"])))), 2),
            "on_time_trial_course": bool(r.get("tt_on", np.zeros(1, bool)).any()),
            "osm_way_ids": m.get("osm_way_ids", []),
        })
    (OUT_GEO / f"{NAME}_roads.csv").write_text("\n".join(rows) + "\n", encoding="utf-8")

    # --------------------------------------------------------- time-trial course file (Vale frame)
    c = tt["csv"]
    tt_rows = ["s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad,kerb"]
    tt_built = field_at(tt["xy"][:, 0], tt["xy"][:, 1])
    for i in range(len(c)):
        tt_rows.append(f"{c['s_m'][i]:.3f},{tt['xy'][i, 0]:.3f},{tt['xy'][i, 1]:.3f},{tt_built[i]:.3f},"
                       f"{c['width_left_m'][i] + WIDEN_M / 2:.2f},{c['width_right_m'][i] + WIDEN_M / 2:.2f},{c['bank_rad'][i]:.4f},{int(tt['kerb_mask'][i])}")
    (OUT_GEO / "vale_tt_custom_v1.csv").write_text("\n".join(tt_rows) + "\n", encoding="utf-8")
    cm = tt["meta"]
    tt_meta = dict(cm)
    tt_meta.update({
        "name": "Vale time trial (custom circuit v1)",
        "_note": ("custom_circuit_v1 moved into the Vale Proving Ground frame (same shape, same heights relative to "
                  "Ordnance Datum). Generated by tools/track/build_vale_pg.py; edit that, not this file."),
        "frame": "ISO 8855 earth frame: x east, y north, z up; metres; origin at the Vale bowl centre",
        "origin_bng_easting_m": e0, "origin_bng_northing_m": n0, "origin_height_od_m": z0,
        "source": "track/geometry/custom_circuit_v1.csv",
        "offset_from_custom_frame_m": [round(v, 3) for v in tt["offset"]],
        "kerb_column": "1 = kerbs both sides at this sample (radius < 45 m), cosmetic + surface id 2",
    })
    (OUT_GEO / "vale_tt_custom_v1.json").write_text(json.dumps(tt_meta, indent=2) + "\n", encoding="utf-8")

    # --------------------------------------------------------- signs: one per named road (not links)
    signs = []
    seen = set()
    for r in roads:
        nm = r["meta"]["name"]
        if nm in seen or nm.startswith("Link") or r["kind"] == "bowl":
            continue
        seen.add(nm)
        k = min(len(r["s"]) - 1, max(1, int(15 / SPACING_M)))
        t = r["xy"][min(k + 1, len(r["xy"]) - 1)] - r["xy"][k - 1]
        nrm = np.array([t[1], -t[0]]) / max(np.hypot(*t), 1e-9)  # right side
        p = r["xy"][k] + nrm * (r["hw"] + 3.0)
        signs.append({"text": nm, "xy": [round(float(p[0]), 2), round(float(p[1]), 2)]})
    signs.append({"text": "Vale Bowl", "xy": [round(D["bowl"]["inner_radius_m"] - 12.0, 1), 0.0]})

    # --------------------------------------------------------- world file
    L = tt["length"]
    sf = tt["xy"][0]
    k_arm0, k_arm1 = L - 70.0, L - 40.0
    world = {
        "schema": "vale_pg_world/1",
        "name": "Vale Proving Ground (working title)",
        "_note": ("Built by tools/track/build_vale_pg.py from track/design/vale_pg_v0.json (approved design); edit the tool, "
                  "not this file. Inspired by Millbrook Proving Ground; every name is our own."),
        "attribution": [
            "Road layout: © OpenStreetMap contributors, Open Database Licence (ODbL) 1.0.",
            "Heights: Contains Environment Agency information © Environment Agency copyright and/or database right 2026. Open Government Licence v3.0.",
        ],
        "frame": "ISO 8855 earth frame: x east, y north, z up; metres; origin at the bowl centre",
        "origin_bng_easting_m": e0, "origin_bng_northing_m": n0, "origin_height_od_m": z0,
        "ground": f"track/terrain/{NAME}_ground.json",
        "roads_csv": f"track/geometry/{NAME}_roads.csv",
        "surface_ids": {"0": "asphalt", "1": "grass", "2": "kerb", "3": "concrete", "4": "dirt", "5": "gravel"},
        "roads": roads_meta,
        "junctions": [{"id": j["id"], "kind": j["kind"], "xy": j["xyz"][:2], "z_m": round(jz[j["id"]], 3) if j["id"] in jz else None,
                       "roads": j["roads"]} for j in D["junctions"]],
        "routes": D["routes"],
        "bowl": {
            **{k: D["bowl"][k] for k in ("centre_line_radius_m", "inner_radius_m", "outer_radius_m", "direction", "formula")},
            "lanes": D["bowl"]["lanes"],
            "cross_section": ("height = z_centre(theta) + P(r); dP/dr = tan(bank), bank interpolated linearly in tan between the "
                              "lane centres (Option A: published neutral speeds 40/50/60/75/100 mph), constant beyond lanes 1 and 5"),
            "lane_line_radii_m": [503.2, 508.4, 513.6, 518.8],
            "rise_inner_to_outer_m": round(float(np.interp(D["bowl"]["outer_radius_m"], rr, P) - np.interp(D["bowl"]["inner_radius_m"], rr, P)), 2),
        },
        "pad": {**pad, "z_m": round(pad_z, 3), "radius_m": pad_r},
        "time_trial": {
            "name": "Custom circuit v1 time trial",
            "csv": "track/geometry/vale_tt_custom_v1.csv", "json": "track/geometry/vale_tt_custom_v1.json",
            "length_m": L, "start_finish_s_m": 0.0, "sector_start_s_m": cm["sector_start_s_m"],
            "start_box_s_m": [k_arm0, k_arm1],
            "start_xy": [round(float(sf[0]), 2), round(float(sf[1]), 2)],
            "best_lap_file": "user://time_trial_best.json",
            "overlap_with_vale_roads": overlap,
        },
        "garage": garage,
        "spawn": spawn,
        "car_park": car_park,
        "furniture": props,
        "unreachable_road_groups": islands,
        "buildings": buildings,
        "signs": signs,
        "build_params": {"cell_m": CELL_M, "spacing_m": SPACING_M, "z_sigma_m": Z_SIGMA_M, "dtm_sigma_m": DTM_SIGMA_M,
                         "shoulder_m": SH_M, "blend_m": BLEND_M, "grade_limits": GRADE_LIMIT,
                         "grade_limit_default": GRADE_LIMIT_DEFAULT, "priorities": PRIO,
                         "junction_ramp": [JUNCTION_RAMP_M, JUNCTION_RAMP_GRADE], "tt_ramp": [TT_RAMP_M, TT_RAMP_GRADE]},
    }
    (OUT_GEO / f"{NAME}.json").write_text(json.dumps(world, indent=1, allow_nan=False) + "\n", encoding="utf-8")
    header = {
        "schema_version": 1,
        "_note": "Generated by tools/track/build_vale_pg.py; drive surface (roads + terrain), read by the sim (bicubic) and the renderer.",
        "attribution": " ".join(world["attribution"]),
        "frame": world["frame"],
        "heights_file": f"{NAME}_ground.f32",
        "surface_file": f"{NAME}_surface.u8",
        "format": "float32 little-endian, row-major [iy][ix]; node (ix, iy) at (x0 + ix*cell, y0 + iy*cell); z relative to origin_height_od_m. Surface: uint8 same layout.",
        "origin_height_od_m": z0,
        "x0_m": float(x0), "y0_m": float(y0), "cell_m": CELL_M, "nx": nx, "ny": ny,
        "surface_ids": world["surface_ids"],
        "stats": stats,
    }
    (OUT_TER / f"{NAME}_ground.json").write_text(json.dumps(header, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(stats, indent=1))
    print(f"garage at {garage['centre_xy']}, spawn {spawn['xy']}, access road {garage['access_road']}")
    print(f"overlap: {len(overlap)} stretches (see world json time_trial.overlap_with_vale_roads)")

    plots(D, roads, tt, overlap, field, surf, x0, y0, garage)
    return 0


def plots(D, roads, tt, overlap, field, surf, x0, y0, garage):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    ny, nx = field.shape
    # Overlap plot
    fig, ax = plt.subplots(figsize=(11, 10))
    for r in roads:
        ax.plot(r["xy"][:, 0], r["xy"][:, 1], color="0.6", lw=1.0)
    ax.plot(np.r_[tt["xy"][:, 0], tt["xy"][0, 0]], np.r_[tt["xy"][:, 1], tt["xy"][0, 1]], color="tab:red", lw=2.0, label="time-trial course (custom circuit v1)")
    by = {r["id"]: r for r in roads}
    first = {"shared": True, "crossing": True}
    for o in overlap:
        r = by[o["road"]]
        m = (r["s"] >= o["s0_m"] - 0.01) & (r["s"] <= o["s1_m"] + 0.01)
        if o["kind"] == "shared":
            ax.plot(r["xy"][m, 0], r["xy"][m, 1], color="tab:orange", lw=5, alpha=0.6,
                    label="shared surface (Vale road pinned to course height)" if first["shared"] else None)
            first["shared"] = False
        else:
            p = r["xy"][m].mean(0)
            ax.plot(*p, "o", color="tab:blue", ms=7, label="crossing / touch (pinned, ramps out)" if first["crossing"] else None)
            first["crossing"] = False
        p = r["xy"][m].mean(0)
        ax.annotate(f"{o['road']} {o['max_height_change_m']:+.1f}m".replace("+", "Δ"), p, fontsize=6, color="k")
    ax.plot(*tt["xy"][0], "k*", ms=14, label="start/finish")
    ax.set_xlim(tt["xy"][:, 0].min() - 120, tt["xy"][:, 0].max() + 120)
    ax.set_ylim(tt["xy"][:, 1].min() - 120, tt["xy"][:, 1].max() + 120)
    ax.set_aspect("equal")
    ax.legend(loc="upper right", fontsize=8)
    ax.set_title("Vale PG v1: time-trial course over the hill-route roads (labels: road, max height change)")
    ax.set_xlabel("x east from bowl centre [m]")
    ax.set_ylabel("y north [m]")
    fig.text(0.01, 0.005, "Roads © OpenStreetMap contributors (ODbL). Heights: Environment Agency LIDAR DTM, OGL v3.", fontsize=7)
    fig.savefig(OUT_PLOT / "vale_pg_v1_tt_overlap.png", dpi=130, bbox_inches="tight")
    plt.close(fig)
    # Height map with surfaces
    fig, ax = plt.subplots(figsize=(11, 10))
    ext = [x0, x0 + nx, y0, y0 + ny]
    im = ax.imshow(field[::2, ::2], origin="lower", extent=ext, cmap="terrain")
    rs = np.ma.masked_where(surf[::2, ::2] == SURF["grass"], surf[::2, ::2])
    ax.imshow(rs, origin="lower", extent=ext, cmap="gray", alpha=0.7, vmin=-2, vmax=6)
    ax.plot(*garage["centre_xy"], "rs", ms=8, label="garage")
    ax.legend(loc="upper right")
    fig.colorbar(im, ax=ax, shrink=0.7, label="height above bowl-centre ground [m]")
    ax.set_title("Vale PG v1 drive surface (1 m grid; roads shaded)")
    fig.text(0.01, 0.005, "Roads © OpenStreetMap contributors (ODbL). Heights: Environment Agency LIDAR DTM, OGL v3.", fontsize=7)
    fig.savefig(OUT_PLOT / "vale_pg_v1_surface.png", dpi=110, bbox_inches="tight")
    plt.close(fig)


if __name__ == "__main__":
    sys.exit(main())
