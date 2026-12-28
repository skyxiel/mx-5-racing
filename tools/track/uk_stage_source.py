"""Map data for the UK rally stages and hill climbs: which roads each course uses, and what stands round them.

Usage:  python tools/track/uk_stage_source.py [name ...]      (needs pyarrow and shapely; reads about 60 MB over the network)

Reads the OpenStreetMap-derived layers of one Overture Maps release from the AWS open data registry, walks each course along
the roads between its via points, and writes track/source/osm/uk_stages_osm.json.gz in the layout of uk_scenery.extract_site().
Only needed to add a course or refresh the map: build_uk_stages.py works from the file in the repository.

Overture leaves out roads that OpenStreetMap tags as race tracks, so private hill climbs mapped that way (Prescott, Harewood,
Doune, Loton Park, Gurston Down, Wiscombe Park, Barbon) are not available from this source.
"""
import gzip
import heapq
import json
import math
import os
import sys
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor

import pyarrow.compute as pc
import pyarrow.fs as pafs
import pyarrow.parquet as pq
import shapely

from build_uk_circuits import ROOT, metres
from uk_scenery import ROADS

RELEASE = "2026-12-16.0"
OUT = ROOT / "track/source/osm/uk_stages_osm.json.gz"
BY = "Roads and surroundings © OpenStreetMap contributors (ODbL 1.0), Overture Maps Foundation."
AROUND = 700.0            # [m] of map kept round each course
SEA_VIEW = 3300.0         # [m] of sea kept round the route
FOREST, PUBLIC = ("track", "service", "unclassified"), ("unclassified", "tertiary", "secondary", "primary", "residential", "service")

# name: road classes the course may use, via points (lon, lat) in driving order. The course runs a little past both ends.
ROUTES = {
    "shelsley": (("service", "track"), [(-2.41175, 52.26505), (-2.41420, 52.26215), (-2.41335, 52.25875), (-2.41235, 52.25690)]),
    "craigantlet": (PUBLIC, [(-5.83500, 54.60770), (-5.83060, 54.60730), (-5.82920, 54.60950), (-5.81500, 54.61350)]),
    "cairncastle": (PUBLIC, [(-5.88380, 54.89720), (-5.90500, 54.90000), (-5.93000, 54.89650)]),
    "rest": (("service", "track"), [(-4.83600, 56.21080), (-4.85300, 56.22530), (-4.85650, 56.22560)]),
    "goodwood_hill": (("service", "unclassified", "tertiary"), [(-0.73300, 50.86830), (-0.74000, 50.87050), (-0.73450, 50.87400), (-0.73730, 50.88190)]),
    "great_orme": (PUBLIC, [(-3.82931, 53.32838), (-3.84694, 53.33816), (-3.85989, 53.32823), (-3.84729, 53.32191)]),
    "mull": (PUBLIC, [(-6.09700, 56.60900), (-6.13100, 56.59400), (-6.17900, 56.58900)]),
    "myherin": (FOREST, [(-3.70850, 52.40000), (-3.69700, 52.41950), (-3.71300, 52.42470), (-3.72830, 52.41830), (-3.73050, 52.41960), (-3.75000, 52.41930)]),
    "sweet_lamb": (FOREST, [(-3.73800, 52.44200), (-3.73150, 52.44900), (-3.72450, 52.45050), (-3.71400, 52.45300), (-3.70920, 52.45650), (-3.70920, 52.45970),
                            (-3.71500, 52.46480), (-3.72200, 52.46000), (-3.72980, 52.45650)]),
    "grizedale": (FOREST, [(-3.03100, 54.32620), (-3.02850, 54.33300), (-3.03080, 54.34200), (-3.03060, 54.34780), (-3.03850, 54.34950), (-3.03550, 54.34200),
                           (-3.03650, 54.33490), (-3.04250, 54.33250)]),
    "kielder": (FOREST, [(-2.55350, 55.21600), (-2.54200, 55.21030), (-2.53700, 55.21430), (-2.52750, 55.21270), (-2.53450, 55.22000), (-2.51800, 55.22470),
                         (-2.52080, 55.24150), (-2.51000, 55.24350)]),
}


def reader():
    proxy = os.environ.get("HTTPS_PROXY") or os.environ.get("https_proxy")
    return pafs.S3FileSystem(anonymous=True, region="us-west-2", **({"proxy_options": proxy} if proxy else {}))


def fetch(fs, layer, cols, boxes):
    """{name: rows} of one Overture layer inside each lon/lat box; only the row groups that touch a box are read."""
    base = f"overturemaps-us-west-2/release/{RELEASE}/theme={layer.replace('/', '/type=')}"
    files = sorted(f.path for f in fs.get_file_info(pafs.FileSelector(base)))
    corners = ("xmin", "ymin", "xmax", "ymax")

    def groups(path):
        m = pq.ParquetFile(fs.open_input_file(path)).metadata
        at = {m.schema.column(i).path: i for i in range(m.num_columns)}
        out = []
        for g in range(m.num_row_groups):
            st = [m.row_group(g).column(at["bbox." + c]).statistics for c in corners]
            lo_hi = (st[0].min, st[1].min, st[2].max, st[3].max)
            names = [n for n, b in boxes.items() if lo_hi[0] <= b[2] and lo_hi[2] >= b[0] and lo_hi[1] <= b[3] and lo_hi[3] >= b[1]]
            if names:
                out.append((path, g, names))
        return out

    def rows(job):
        path, g, names = job
        t = pq.ParquetFile(fs.open_input_file(path)).read_row_group(g, columns=["id", *cols, "geometry", "bbox"])
        box = {c: pc.struct_field(t["bbox"].combine_chunks(), c) for c in corners}
        out = []
        for n in names:
            b = boxes[n]
            inside = pc.and_(pc.and_(pc.less_equal(box["xmin"], b[2]), pc.greater_equal(box["xmax"], b[0])),
                             pc.and_(pc.less_equal(box["ymin"], b[3]), pc.greater_equal(box["ymax"], b[1])))
            out.append((n, t.filter(inside).to_pylist()))
        return out

    found = {n: [] for n in boxes}
    with ThreadPoolExecutor(32) as ex:
        jobs = sorted(j for part in ex.map(groups, files) for j in part)
    with ThreadPoolExecutor(6) as ex:
        for part in ex.map(rows, jobs):
            for n, r in part:
                found[n] += r
    return {n: sorted(r, key=lambda q: q["id"]) for n, r in found.items()}


def name_of(row):
    return (row.get("names") or {}).get("primary") or ""


def split(a, b, step=15.0):
    """Points from a up to b: a long straight has none of its own, and a course may start on it."""
    n = max(1, int(metres(a, b) / step))
    return [(round(a[0] + (b[0] - a[0]) * k / n, 7), round(a[1] + (b[1] - a[1]) * k / n, 7)) if k else a for k in range(n)]


def walk(rows, classes, via):
    """Shortest way along the allowed roads from via point to via point."""
    near = defaultdict(list)
    for r in rows:
        if r["class"] not in classes:
            continue
        c = [(round(x, 7), round(y, 7)) for x, y in shapely.from_wkb(r["geometry"]).coords]
        c = [p for a, b in zip(c, c[1:]) for p in split(a, b)] + c[-1:]
        for a, b in zip(c, c[1:]):
            near[a].append((b, metres(a, b), name_of(r)))
            near[b].append((a, metres(a, b), name_of(r)))
    stops = [min(near, key=lambda q: metres(q, v)) for v in via]
    for v, s in zip(via, stops):
        if metres(v, s) > 60:
            raise SystemExit(f"via point {v} is {metres(v, s):.0f} m from any road")
    path = [stops[0]]
    for goal in stops[1:]:
        start, best, back, queue = path[-1], {path[-1]: 0.0}, {}, [(0.0, path[-1])]
        while queue:
            d, at = heapq.heappop(queue)
            if at == goal:
                break
            if d > best[at]:
                continue
            for to, ln, _ in near[at]:
                if d + ln < best.get(to, 1e12):
                    best[to] = d + ln
                    back[to] = at
                    heapq.heappush(queue, (d + ln, to))
        if goal not in back:
            raise SystemExit(f"no way from {start} to {goal}")
        leg = [goal]
        while leg[-1] != start:
            leg.append(back[leg[-1]])
        leg.reverse()
        path += leg[1:]
    # A via point a little way up a side road leaves a there-and-back: take it out.
    out = []
    for p in path:
        if len(out) > 1 and out[-2] == p:
            out.pop()
        else:
            out.append(p)
    if len(set(out)) != len(out):
        raise SystemExit("the course uses a stretch of road twice")
    return out


SOFT = ("unpaved", "gravel", "dirt", "sand")
HOUSE = ("house", "detached", "semidetached_house", "residential", "terrace", "bungalow", "hut", "cabin", "farm", "church", "school", "static_caravan", "apartments")


def site_of(layers, path):
    """Overture rows near the course -> the groups uk_scenery.Scenery reads."""
    out, spots = {}, {"tree": [], "lamp": [], "tower": []}
    squash = math.cos(math.radians(path[0][1]))
    near = shapely.LineString([(x * squash, y) for x, y in path]).simplify(1e-5).buffer(AROUND / 111320)
    shapely.prepare(near)

    def add(group, detail, pts):
        q = [[round(x, 6), round(y, 6)] for x, y, *_ in pts]
        if len(q) > 1:
            out.setdefault(group, []).append([detail, q])

    def shapes(row):
        g = shapely.from_wkb(row["geometry"])
        if not near.intersects(shapely.transform(g, lambda q: q * [squash, 1.0])):
            return []
        return list(getattr(g, "geoms", [g]))

    for r in layers["segment"]:
        kind = r["class"]
        if r["subtype"] != "road" or kind not in ROADS:
            continue
        soft = any(s["value"] in SOFT for s in r["road_surface"] or []) or (kind == "track" and not r["road_surface"])
        w = 4.0 if r["subclass"] == "driveway" else ROADS[kind]
        for g in shapes(r):
            add("dirt" if soft else "road", w, g.coords)
    for r in layers["land"]:
        for g in shapes(r):
            if r["subtype"] == "tree" and g.geom_type == "Point":
                spots["tree"].append([round(g.x, 6), round(g.y, 6)])
            elif r["class"] == "tree_row" and g.geom_type == "LineString":
                add("trees", 0, g.coords)
            elif g.geom_type == "Polygon" and (r["subtype"] == "forest" or r["class"] == "scrub"):
                add("wood" if r["subtype"] == "forest" else "scrub", 0, g.exterior.coords)
                for hole in g.interiors:
                    add("clearing", 0, hole.coords)
    lon, lat = zip(*path)
    view = shapely.box(min(lon) - SEA_VIEW / 111320 / squash, min(lat) - SEA_VIEW / 111320, max(lon) + SEA_VIEW / 111320 / squash, max(lat) + SEA_VIEW / 111320)
    for r in layers["water"]:
        if r["subtype"] == "ocean":                      # as far as the eye can see, coarsely
            sea = shapely.from_wkb(r["geometry"]).intersection(view).simplify(1e-4)
            for g in getattr(sea, "geoms", [sea]):
                if g.geom_type == "Polygon" and not g.is_empty:
                    add("sea", 0, g.exterior.coords)
                    for hole in g.interiors:
                        add("island", 0, hole.coords)
            continue
        for g in shapes(r):
            if g.geom_type == "Polygon" and r["subtype"] in ("water", "pond", "lake", "reservoir", "river"):
                add("water", 0, g.exterior.coords)
    for r in layers["infrastructure"]:
        for g in shapes(r):
            if r["class"] == "street_lamp" and g.geom_type == "Point":
                spots["lamp"].append([round(g.x, 6), round(g.y, 6)])
            elif r["subtype"] == "barrier" and r["class"] in ("hedge", "fence", "wall", "retaining_wall") and g.geom_type in ("LineString", "Polygon"):
                add("wall" if "wall" in r["class"] else r["class"], 0, g.coords if g.geom_type == "LineString" else g.exterior.coords)
    for r in layers["building"]:
        k = r["class"] or ""
        kind = "stand" if k == "grandstand" else "house" if k in HOUSE else "office" if r["subtype"] == "commercial" else "roof" if k == "roof" else "shed"
        h = r["height"] or (r["num_floors"] or 0) * 3.4
        for g in shapes(r):
            if g.geom_type == "Polygon":
                add("build", [kind, round(float(h), 1)], g.exterior.coords)
    out["spots"] = spots
    return out


def main():
    names = sys.argv[1:] or list(ROUTES)
    boxes = {}
    for n in names:
        lon, lat = zip(*ROUTES[n][1])
        dy = (AROUND + 500) / 111320
        dx = dy / math.cos(math.radians(lat[0]))
        boxes[n] = (min(lon) - dx, min(lat) - dy, max(lon) + dx, max(lat) + dy)
    fs, layers = reader(), {}
    for layer, cols in (("transportation/segment", ["names", "class", "subclass", "subtype", "road_surface"]), ("base/land", ["class", "subtype"]),
                        ("base/water", ["class", "subtype"]), ("base/infrastructure", ["class", "subtype"]),
                        ("buildings/building", ["class", "subtype", "height", "num_floors"])):
        layers[layer.split("/")[1]] = fetch(fs, layer, cols, boxes)
        print("read", layer)
    data = json.loads(gzip.decompress(OUT.read_bytes())) if OUT.exists() else {"courses": {}}
    data.update(attribution=BY, licence="Open Database Licence 1.0, https://opendatacommons.org/licenses/odbl/1-0/",
                note=f"Derived from Overture Maps release {RELEASE} by tools/track/uk_stage_source.py. lon, lat; route in driving order.")
    for n in names:
        classes, via = ROUTES[n]
        path = walk(layers["segment"][n], classes, via)
        length = sum(metres(a, b) for a, b in zip(path, path[1:]))
        data["courses"][n] = {"route": [list(p) for p in path], "site": site_of({k: v[n] for k, v in layers.items()}, path)}
        print(f"{n}: {len(path)} points, {length:.0f} m")
    data["courses"] = {n: data["courses"][n] for n in ROUTES if n in data["courses"]}
    OUT.write_bytes(gzip.compress(json.dumps(data, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode(), 9, mtime=0))


if __name__ == "__main__":
    sys.exit(main())
