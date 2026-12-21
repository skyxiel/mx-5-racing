"""Vale Proving Ground — road network DESIGN (v0), from OpenStreetMap + EA LIDAR.

Usage:  python -I tools/track/design_vale_pg.py

Inputs
  track/source/osm/vale_pg_osm_bng.json   (tools/track/osm_site_extract.py)
      © OpenStreetMap contributors, ODbL 1.0.
  track/source/terrain/ea_dtm_1m_vale_pg.tif   EA LIDAR Composite DTM 1 m,
      EPSG:27700, origin E498900 N240750 (ModelTransformationTag), north-up.
      Contains Environment Agency information © Environment Agency copyright
      and/or database right 2026. Open Government Licence v3.0.
Output
  track/design/vale_pg_v0.json   roads, junctions, routes, bowl cross-section.

This is a design file for the owner to approve (PROJECT_BRIEF Stage 3 "First,
show me a design"), not the final road data file. It fixes layout, names,
widths, surfaces, junction graph and routes; heights are the smoothed ground
(no cut/fill or grade limit yet).

Frame: x east, y north, z up, metres; origin at the bowl centre (PB Stage 3),
z in metres above Ordnance Datum (origin OD height stored separately).
Bank: + = left edge (in the road's point order) higher, as sim/Road/RoadSurface.cs.

Method
  1. Keep the site's test-road ways and only the service roads needed to join
     them into one network (connectors_only); keep the site's service/track ways (not car-park aisles or driveways);
     drop every dead-end service road and off-road stubs (STUB_M).
  2. Graph: split every kept way at OSM nodes shared with another kept way
     (junctions) -> edges; merge edges of one group that meet only each other
     -> design roads. Each road keeps its OSM way ids.
  3. Plan shape: resample 1 m, Gaussian smooth (PLAN_SIGMA_M) with the two ends
     pinned to their junctions, resample at SPACING_M.
  4. Height: ground pre-smoothed with a GROUND_SIGMA_M Gaussian, sampled on the
     centre line, smoothed along the road (Z_SIGMA_M) with ends pinned to the
     junction height, so roads meet without a step.
  5. Bowl: geometry replaced by a circle about the fitted centre; five lanes
     between the LIDAR inner and outer edges; lane bank from the published
     neutral-steer speeds, tan(theta) = v^2 / (g r), compared with the LIDAR
     cross-slope at each lane.
"""
import json
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
import tifffile
from scipy.ndimage import gaussian_filter, gaussian_filter1d, map_coordinates

ROOT = Path(__file__).resolve().parents[2]
OSM = ROOT / "track/source/osm/vale_pg_osm_bng.json"
DTM = ROOT / "track/source/terrain/ea_dtm_1m_vale_pg.tif"
OUT = ROOT / "track/design/vale_pg_v0.json"
DTM_E0, DTM_N0 = 498900.0, 240750.0

SPACING_M = 5.0          # design sample spacing
PLAN_SIGMA_M = 3.0       # ASSUMED: removes OSM digitising wiggle, keeps 15 m hairpins
GROUND_SIGMA_M = 2.0     # ASSUMED: removes LIDAR kerb/ditch detail before sampling
Z_SIGMA_M = 8.0          # ASSUMED: design road profile smoothing
STUB_M = {"service": 1e9, "offroad": 50.0}   # ASSUMED: dead ends of these groups shorter than this are left out
                                             # (all dead-end service roads: yards and car parks, PB "keep simple")
G = 9.81
MPH = 0.44704

BOWL_WAY = 88566330
# Bowl edges measured from LIDAR by tools/track/check_site_sizes.py (azimuth median).
BOWL_R_INNER_M, BOWL_R_OUTER_M = 498.0, 524.0
BOWL_NEUTRAL_MPH = [40, 50, 60, 75, 100]   # lane 1 (inside) .. 5; automotivetribune.com 2011 (secondary)

# Our own names (PB: no real signage). Group -> (display name, class, surface, width m, width status)
GROUPS = {
    "bowl":      ("Vale Bowl", "high_speed", "asphalt", 26.0, "ESTIMATED (LIDAR inner/outer edge)"),
    "mile":      ("Long Mile", "straight", "asphalt", 12.2, "PUBLISHED-INCOMPLETE (40 ft, Historic England snippet)"),
    "hill":      ("Beacon Hill Route", "hill", "asphalt", 7.0, "ASSUMED"),
    "kestrel":   ("Kestrel Circuit", "handling", "concrete", 10.0, "ASSUMED"),
    "merlin":    ("Merlin Loop", "handling", "asphalt", 9.0, "ASSUMED"),
    "harrier":   ("Harrier Loop", "handling", "asphalt", 8.0, "ASSUMED"),
    "town":      ("Townscape Loop", "handling", "asphalt", 7.0, "ASSUMED"),
    "pad":       ("Round Pad ring", "pad", "concrete", 8.0, "ASSUMED"),
    "hush":      ("Hush Straight", "straight", "asphalt", 10.0, "ASSUMED"),
    "ramps":     ("Gradient Ramps", "slope", "concrete", 6.0, "ASSUMED"),
    "offroad":   ("Scrubland Trails", "offroad", "dirt", 4.0, "ASSUMED"),
    "roundabout": ("Roundabout", "junction", "asphalt", 8.0, "ASSUMED"),
    "service":   ("Link", "service", "asphalt", 6.0, "ASSUMED"),
}
NAME_TO_GROUP = {
    "High Speed Bowl": "bowl", "Mile Straight": "mile", "Alpine Hill Route": "hill",
    "Handling Circuit": "kestrel", "City Course": "town", "Steering Pad": "pad",
    "Pass-by Noise Facility": "hush", "Truck Slopes": "ramps",
}
WAY_GROUP = {   # unnamed OSM ways placed by hand (see the zoomed plots in the report)
    88566316: "merlin", 88566328: "harrier",
    205121642: "offroad", 205169697: "offroad", 205171328: "offroad",
}
ROUNDABOUT_NAMES = {   # OSM closed way -> our name
    88566304: "Hub Roundabout", 88566359: "Mile Roundabout", 88566365: "Ramps Roundabout",
    88566317: "Ramps Top Roundabout", 88566334: "Bowl Gate Roundabout", 88566344: "Pad Roundabout",
    88631640: "North Roundabout", 205120532: "East Roundabout", 205120546: "Hush Roundabout",
    205121148: "South Gate Roundabout",
}
PAD_WAY = 221317649   # ring round the steering pad; published pad diameter 137 m (Commercial Motor 1980, snippet)


def ground_sampler():
    z = gaussian_filter(tifffile.imread(DTM).astype(np.float64), GROUND_SIGMA_M)
    def h(e, n):
        e, n = np.atleast_1d(e).astype(float), np.atleast_1d(n).astype(float)
        v = map_coordinates(z, [DTM_N0 - n - 0.5, e - DTM_E0 - 0.5], order=1, mode="nearest")
        return v if v.size > 1 else v[0]
    return h, tifffile.imread(DTM).astype(np.float64)


def fit_circle(p):
    a = np.column_stack([2 * p[:, 0], 2 * p[:, 1], np.ones(len(p))])
    cx, cy, c = np.linalg.lstsq(a, (p ** 2).sum(1), rcond=None)[0]
    return np.array([cx, cy]), float(np.sqrt(c + cx ** 2 + cy ** 2))


def length(p):
    return float(np.hypot(*np.diff(p[:, :2], axis=0).T).sum())


def resample(p, spacing):
    seg = np.hypot(*np.diff(p[:, :2], axis=0).T)
    s = np.concatenate([[0.0], np.cumsum(seg)])
    n = max(int(round(s[-1] / spacing)), 1)
    t = np.linspace(0.0, s[-1], n + 1)
    return np.column_stack([np.interp(t, s, p[:, k]) for k in range(p.shape[1])])


def smooth_pinned(v, sigma_samples):
    """Gaussian smoothing with both ends held: smooth, then remove the end error linearly."""
    if len(v) < 5 or sigma_samples <= 0:
        return v
    sm = gaussian_filter1d(v, sigma_samples, axis=0, mode="nearest")
    w = np.linspace(0.0, 1.0, len(v))
    if v.ndim == 1:
        return sm + (1 - w) * (v[0] - sm[0]) + w * (v[-1] - sm[-1])
    return sm + (1 - w)[:, None] * (v[0] - sm[0]) + w[:, None] * (v[-1] - sm[-1])


def group_of(r):
    t = r["tags"]
    if r["osm_id"] in WAY_GROUP:
        return WAY_GROUP[r["osm_id"]]
    if t.get("name") in NAME_TO_GROUP:
        return NAME_TO_GROUP[t["name"]]
    if r["osm_id"] in ROUNDABOUT_NAMES or t.get("junction") == "roundabout":
        return "roundabout"
    if t["highway"] == "track" or t.get("surface") in ("unpaved", "gravel", "dirt", "ground"):
        return "offroad"
    return "service"


def connectors_only(keep):
    """Keep every test-road way, plus only the service roads needed to join them.

    Greedy: start from the component holding the bowl; repeatedly run Dijkstra
    from it over the service ways and add the cheapest path to any other
    component. Leaves out the infield yard mesh (PB: service roads keep simple).
    """
    import heapq
    main_ways = [r for r in keep if group_of(r) != "service"]
    serv = [r for r in keep if group_of(r) == "service"]
    adj = defaultdict(list)            # node -> (node, length, way id) over service ways
    xy = {}
    for r in keep:
        for nid, p in zip(r["node_ids"], r["en"]):
            xy[nid] = np.array(p)
    for r in serv:
        ids = r["node_ids"]
        for a, b in zip(ids[:-1], ids[1:]):
            L = float(np.hypot(*(xy[a] - xy[b])))
            adj[a].append((b, L, r["osm_id"]))
            adj[b].append((a, L, r["osm_id"]))
    # union-find over main-way nodes
    parent = {}
    def find(a):
        while parent.setdefault(a, a) != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    def union_way(ids):
        for a, b in zip(ids[:-1], ids[1:]):
            parent[find(a)] = find(b)
    for r in main_ways:
        union_way(r["node_ids"])
    chosen = set()
    by_id = {r["osm_id"]: r for r in serv}
    bowl_node = next(r for r in main_ways if r["osm_id"] == BOWL_WAY)["node_ids"][0]
    while True:
        root = find(bowl_node)
        comps = {find(n) for r in main_ways for n in r["node_ids"]}
        if len(comps) == 1:
            break
        src = [n for r in main_ways for n in r["node_ids"] if find(n) == root]
        dist, prev, pq = {n: 0.0 for n in src}, {}, [(0.0, n) for n in src]
        heapq.heapify(pq)
        target = None
        while pq:
            dc, a = heapq.heappop(pq)
            if dc > dist.get(a, 1e18):
                continue
            if a in parent and find(a) != root:
                target = a
                break
            for b, L, wid in adj[a]:
                if dc + L < dist.get(b, 1e18):
                    dist[b], prev[b] = dc + L, (a, wid)
                    heapq.heappush(pq, (dc + L, b))
        if target is None:      # unreachable pieces stay separate
            break
        a = target
        while a in prev:
            pa, wid = prev[a]
            if wid not in chosen:
                chosen.add(wid)
                union_way(by_id[wid]["node_ids"])
            a = pa
    return main_ways + [r for r in serv if r["osm_id"] in chosen]


def bowl_lanes(h, centre):
    """Lane table: radius, published neutral speed, bank from tan θ = v²/(g r), LIDAR cross-slope."""
    w = (BOWL_R_OUTER_M - BOWL_R_INNER_M) / 5
    az = np.radians(np.arange(0, 360, 1.0))
    def prof(r):
        return np.median(h(centre[0] + r * np.cos(az), centre[1] + r * np.sin(az)))
    lanes = []
    for i, mph in enumerate(BOWL_NEUTRAL_MPH):
        r = BOWL_R_INNER_M + (i + 0.5) * w
        v = mph * MPH
        theta = np.degrees(np.arctan(v * v / (G * r)))
        slope = (prof(r + w / 2) - prof(r - w / 2)) / w
        lidar = np.degrees(np.arctan(slope))
        v_lidar = np.sqrt(max(slope, 0) * G * r) / MPH
        lanes.append({
            "lane": i + 1, "centre_radius_m": round(r, 2), "width_m": round(w, 2),
            "neutral_speed_mph": mph, "neutral_speed_status": "PUBLISHED-INCOMPLETE (secondary: automotivetribune.com 2011)",
            "bank_deg_from_formula": round(float(theta), 2),
            "bank_deg_lidar_cross_slope": round(float(lidar), 2),
            "neutral_speed_mph_from_lidar": round(float(v_lidar), 1),
            "height_od_m_lidar": round(float(prof(r)), 2),
        })
    return lanes


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    d = json.loads(OSM.read_text(encoding="utf-8"))
    h, _ = ground_sampler()
    ways = {r["osm_id"]: r for r in d["roads"]}
    centre, r_cl = fit_circle(np.array(ways[BOWL_WAY]["en"]))
    z0 = float(h(*centre))

    keep = []
    for r in d["roads"]:
        t = r["tags"]
        if t["highway"] not in ("service", "track", "unclassified") or r["frac_inside"] < 0.5:
            continue
        if t.get("service") in ("parking_aisle", "driveway") or t.get("area") == "yes":
            continue
        if length(np.array(r["en"])) < 25:
            continue
        keep.append(r)

    # Prune dead-end service stubs (yards, car parks): PB says keep these simple.
    while True:
        use = defaultdict(int)
        for r in keep:
            for nid in set(r["node_ids"]):
                use[nid] += 1
        drop = [r for r in keep if STUB_M.get(group_of(r), 0) > length(np.array(r["en"]))
                and r["node_ids"][0] != r["node_ids"][-1]
                and (use[r["node_ids"][0]] < 2 or use[r["node_ids"][-1]] < 2)]
        if not drop:
            break
        keep = [r for r in keep if r not in drop]
    keep = connectors_only(keep)
    use = defaultdict(int)
    for r in keep:
        for nid in set(r["node_ids"]):
            use[nid] += 1
    node_xy = {}
    for r in keep:
        for nid, p in zip(r["node_ids"], r["en"]):
            node_xy[nid] = p

    # Edges: split each way at nodes shared with another kept way.
    edges = []   # [group, [osm ids], node a, node b, pts]
    for r in keep:
        ids, pts = r["node_ids"], np.array(r["en"])
        cut = [0] + [i for i in range(1, len(ids) - 1) if use[ids[i]] >= 2] + [len(ids) - 1]
        for a, b in zip(cut[:-1], cut[1:]):
            edges.append([group_of(r), [r["osm_id"]], ids[a], ids[b], pts[a:b + 1], r])
    # Merge through nodes where exactly two edges of the same group meet (no real junction).
    while True:
        inc = defaultdict(list)
        for k, e in enumerate(edges):
            inc[e[2]].append(k)
            inc[e[3]].append(k)
        hit = None
        for nid, ks in inc.items():
            if len(ks) == 2 and ks[0] != ks[1]:
                e1, e2 = edges[ks[0]], edges[ks[1]]
                if e1[0] == e2[0] and e1[0] not in ("roundabout", "bowl"):
                    hit = (nid, ks[0], ks[1])
                    break
        if hit is None:
            break
        nid, k1, k2 = hit
        e1, e2 = edges[k1], edges[k2]
        p1 = e1[4] if e1[3] == nid else e1[4][::-1]
        a = e1[2] if e1[3] == nid else e1[3]
        p2 = e2[4] if e2[2] == nid else e2[4][::-1]
        b = e2[3] if e2[2] == nid else e2[2]
        merged = [e1[0], e1[1] + [i for i in e2[1] if i not in e1[1]], a, b, np.vstack([p1, p2[1:]]), e1[5]]
        edges = [e for k, e in enumerate(edges) if k not in (k1, k2)] + [merged]
    raw_edges = [(e[5], e[2], e[3], e[4], e[1]) for e in edges]

    jnodes = sorted({e[1] for e in raw_edges} | {e[2] for e in raw_edges})
    jid = {nid: f"J{i:03d}" for i, nid in enumerate(jnodes)}

    # Bowl travel direction (OSM oneway order) and bank sign.
    bp = np.array(ways[BOWL_WAY]["en"]) - centre
    ang = np.unwrap(np.arctan2(bp[:, 1], bp[:, 0]))
    bowl_ccw = ang[-1] > ang[0]
    lanes = bowl_lanes(h, centre)
    for ln in lanes:   # left edge higher if clockwise (centre on the right)
        ln["bank_rad_road_frame"] = round(float(np.radians(ln["bank_deg_from_formula"]) * (-1 if bowl_ccw else 1)), 5)

    def jpos(nid):
        p = np.array(node_xy[nid], dtype=float)
        if any(e[0]["osm_id"] == BOWL_WAY and nid in (e[1], e[2]) for e in raw_edges):
            v = p - centre
            p = centre + v / np.hypot(*v) * r_cl
        return p

    jz = {nid: float(h(*jpos(nid))) for nid in jnodes}

    roads, counters = [], defaultdict(int)
    for r, na, nb, pts, osm_ids in raw_edges:
        g = group_of(r)
        if r["osm_id"] == BOWL_WAY:
            a0 = np.arctan2(*(pts[0] - centre)[::-1])
            a1 = np.arctan2(*(pts[-1] - centre)[::-1])
            if bowl_ccw and a1 <= a0:
                a1 += 2 * np.pi
            if not bowl_ccw and a1 >= a0:
                a1 -= 2 * np.pi
            n = max(int(abs(a1 - a0) * r_cl / 1.0), 2)
            a = np.linspace(a0, a1, n + 1)
            p1 = centre + r_cl * np.column_stack([np.cos(a), np.sin(a)])
        else:
            p1 = resample(pts, 1.0)
            p1[0], p1[-1] = jpos(na), jpos(nb)
            p1 = smooth_pinned(p1, PLAN_SIGMA_M)
        p = resample(p1, SPACING_M)
        z = h(p[:, 0], p[:, 1])
        if len(z) > 3:
            z = smooth_pinned(z, Z_SIGMA_M / SPACING_M)
        z[0], z[-1] = jz[na], jz[nb]
        L = length(p)
        grade = np.gradient(z, np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])) if len(z) > 2 else np.array([0.0])
        gname, cls, surf, width, wstat = GROUPS[g]
        if g == "roundabout":
            name = ROUNDABOUT_NAMES.get(r["osm_id"], "Roundabout")
        elif g == "service":
            counters[g] += 1
            name = f"Link {counters[g]}"
        else:
            name = gname
        osm_surface = r["tags"].get("surface")
        if g in ("offroad",) and osm_surface == "gravel":
            surf = "gravel"
        roads.append({
            "id": f"R{len(roads):03d}", "name": name, "group": g, "class": cls, "surface": surf,
            "width_m": width, "width_status": wstat,
            "bank_rad": (lanes[2]["bank_rad_road_frame"] if g == "bowl" else 0.0),
            "bank_note": ("bowl: single value = lane 3; full cross-section in bowl.lanes" if g == "bowl" else "flat (design)"),
            "osm_way_id": r["osm_id"], "osm_way_ids": osm_ids, "start_junction": jid[na], "end_junction": jid[nb],
            "oneway": r["tags"].get("oneway") == "yes" or g == "bowl",
            "length_m": round(L, 1), "max_grade_pct": round(float(np.max(np.abs(grade)) * 100), 1),
            "xyz": np.round(np.column_stack([p - centre, z]), 2).tolist(),
        })

    jroads = defaultdict(list)
    for rd in roads:
        jroads[rd["start_junction"]].append(rd["id"])
        jroads[rd["end_junction"]].append(rd["id"])
    junctions = []
    for nid in jnodes:
        p = jpos(nid) - centre
        deg = len(jroads[jid[nid]])
        kind = "end" if deg == 1 else ("join" if deg == 2 else "junction")
        junctions.append({"id": jid[nid], "osm_node_id": nid, "xyz": [round(float(p[0]), 2), round(float(p[1]), 2), round(jz[nid], 2)],
                          "kind": kind, "roads": jroads[jid[nid]]})

    out = {
        "schema": "vale_pg_design/0",
        "name": "Vale Proving Ground (working title) — design v0",
        "_note": "Inspired by Millbrook Proving Ground; our own names. Generated by tools/track/design_vale_pg.py — edit that, not this file. "
                 "Design stage: heights are smoothed ground, not yet graded; widths mostly ASSUMED.",
        "attribution": ["© OpenStreetMap contributors. Open Database Licence (ODbL) 1.0.",
                        "Contains Environment Agency information © Environment Agency copyright and/or database right 2026. Open Government Licence v3.0."],
        "frame": "x east, y north, z up (m above Ordnance Datum); origin at the bowl centre; bank + = left edge higher",
        "origin_bng_easting_m": round(float(centre[0]), 2), "origin_bng_northing_m": round(float(centre[1]), 2),
        "origin_ground_od_m": round(z0, 2),
        "boundary_xy": np.round(np.array(d["boundary_en"]) - centre, 1).tolist(),
        "bowl": {"centre_line_radius_m": round(r_cl, 2), "inner_radius_m": BOWL_R_INNER_M, "outer_radius_m": BOWL_R_OUTER_M,
                 "direction": "anticlockwise" if bowl_ccw else "clockwise", "lanes": lanes,
                 "formula": "tan(theta) = v^2 / (g r), g = 9.81"},
        "pad": None, "roads": roads, "junctions": junctions, "routes": {},
    }
    pad = np.array(ways[PAD_WAY]["en"])
    pc, pr = fit_circle(pad)
    out["pad"] = {"name": "Round Pad", "centre_xy": np.round(pc - centre, 1).tolist(), "ring_radius_m": round(pr, 1),
                  "published_diameter_m": 137.0, "surface": "concrete",
                  "status": "diameter PUBLISHED-INCOMPLETE (Commercial Motor 1980, search snippet); ring from OSM"}

    OUT.parent.mkdir(parents=True, exist_ok=True)
    return out


def summary(out):
    by = defaultdict(lambda: [0, 0.0])
    for r in out["roads"]:
        by[r["group"]][0] += 1
        by[r["group"]][1] += r["length_m"]
    for g, (n, L) in sorted(by.items()):
        print(f"{g:10s} {n:3d} roads {L / 1000:6.2f} km")
    print(f"{len(out['roads'])} roads, {len(out['junctions'])} junctions; bowl {out['bowl']['direction']}")
    for ln in out["bowl"]["lanes"]:
        print(ln)


if __name__ == "__main__":
    o = main()
    summary(o)
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from design_vale_pg_routes import add_routes
    add_routes(o)
    OUT.write_text(json.dumps(o, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"wrote {OUT.relative_to(ROOT)} ({OUT.stat().st_size / 1e6:.2f} MB)")
