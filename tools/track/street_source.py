"""Map data for the street circuits: what stands and lies round each of them.

Usage:  python tools/track/street_source.py [name ...]      (needs pyarrow and shapely; reads about 100 MB over the network)

Reads the OpenStreetMap-derived layers of one Overture Maps release (uk_stage_source.fetch) and writes track/source/osm/street_osm.json.gz.
Only needed to add a circuit or refresh the map: build_street_circuits.py works from the file in the repository.
Groups, all lon/lat: build [height or 0, class, outline], water, park [outline], road [width, line], tree [point], lane (Tokyo: the two
carriageways of the expressway, in driving order). Names of shops, firms and buildings are left out on purpose.
"""
import gzip
import json
import math
import sys

import shapely

from build_uk_circuits import ROOT, metres
from uk_scenery import ROADS
from uk_stage_source import BY, RELEASE, fetch, reader

OUT = ROOT / "track/source/osm/street_osm.json.gz"
BOXES = {"london": (-0.1390, 51.4965, -0.1070, 51.5165), "monaco": (7.4110, 43.7270, 7.4350, 43.7450), "tokyo": (139.7420, 35.5980, 139.8180, 35.6560)}
HOUSE = ("house", "detached", "semidetached_house", "residential", "terrace", "apartments")
LAYERS = (("transportation/segment", ["names", "class", "subclass", "subtype", "road_surface"]), ("base/land", ["class", "subtype"]),
          ("base/land_use", ["class", "subtype"]), ("base/water", ["class", "subtype"]), ("buildings/building", ["class", "subtype", "height", "num_floors"]))


def polygons(row):
    g = shapely.from_wkb(row["geometry"])
    return [q for q in getattr(g, "geoms", [g]) if q.geom_type == "Polygon"]


def ring(q, tidy=0.0):
    c = (q.simplify(tidy) if tidy else q).exterior.coords
    return [[round(x, 6), round(y, 6)] for x, y, *_ in c][:-1]


def site(rows, name):
    box = shapely.box(*BOXES[name])
    out = {"build": [], "water": [], "park": [], "road": [], "tree": []}
    for r in rows["building"]:
        h = r["height"] or (r["num_floors"] or 0) * 3.4
        kind = "house" if (r["class"] or "") in HOUSE else "roof" if r["class"] == "roof" else "work" if r["class"] in ("industrial", "warehouse") else ""
        for q in polygons(r):
            if box.contains(q.centroid):
                out["build"].append([round(float(h), 1), kind, ring(q, 5e-6)])
    for r in rows["water"]:
        if r["subtype"] in ("stream", "human_made", "physical", "spring"):
            continue
        for q in polygons(r):
            for part in polygons({"geometry": shapely.to_wkb(q.intersection(box.buffer(0.03)))}):
                out["water"].append([ring(part, 3e-6), [[[round(x, 6), round(y, 6)] for x, y, *_ in i.simplify(3e-6).coords][:-1] for i in part.interiors]])
    for r in rows["land_use"] + rows["land"]:
        if r["subtype"] in ("park", "forest", "grass") or r["class"] in ("grass", "park", "garden", "wood"):
            out["park"] += [ring(q, 5e-6) for q in polygons(r) if q.intersects(box)]
        elif r["subtype"] == "tree":
            g = shapely.from_wkb(r["geometry"])
            if g.geom_type == "Point" and box.contains(g):
                out["tree"].append([round(g.x, 6), round(g.y, 6)])
    for r in rows["segment"]:
        g = shapely.from_wkb(r["geometry"])
        if r["subtype"] == "road" and r["class"] in ROADS and g.intersects(box):
            out["road"].append([ROADS[r["class"]], [[round(x, 6), round(y, 6)] for x, y, *_ in g.coords]])
    if name == "tokyo":
        out["lane"] = carriageways([r for r in rows["segment"] if r["class"] == "motorway"])
    return out


def carriageways(rows):
    """The bayside expressway between Shinonome and Oi: its two carriageways, each in its driving direction (Overture lines run that way)."""
    import heapq
    near = {}
    for r in rows:
        if r["subclass"] == "link":
            continue
        c = [(round(x, 7), round(y, 7)) for x, y, *_ in shapely.from_wkb(r["geometry"]).coords]
        for a, b in zip(c, c[1:]):
            near.setdefault(a, []).append((b, metres(a, b)))
            near.setdefault(b, [])
    ends = {"west": ((139.80285, 35.64130), (139.75620, 35.61200)), "east": ((139.75620, 35.61200), (139.80285, 35.64130))}
    out = {}
    for name, (a, b) in ends.items():
        found = None
        for s in sorted(near, key=lambda q: metres(q, a))[:12]:
            best, back, queue = {s: 0.0}, {}, [(0.0, s)]
            while queue:
                d, at = heapq.heappop(queue)
                if d > best[at]:
                    continue
                for to, ln in near[at]:
                    if d + ln < best.get(to, 1e12):
                        best[to], back[to] = d + ln, at
                        heapq.heappush(queue, (d + ln, to))
            goal = min(best, key=lambda q: metres(q, b))
            if metres(goal, b) < 90 and (found is None or best[goal] < found[0]):
                leg = [goal]
                while leg[-1] != s:
                    leg.append(back[leg[-1]])
                found = (best[goal], leg[::-1])
        if found is None:
            raise SystemExit(f"no way along the {name}bound carriageway")
        out[name] = [list(p) for p in found[1]]
        print(f"{name}bound {found[0]:.0f} m, {len(found[1])} points")
    return out


def main():
    names = sys.argv[1:] or list(BOXES)
    fs, layers = reader(), {}
    for layer, cols in LAYERS:
        layers[layer.split("/")[1]] = fetch(fs, layer, cols, {n: BOXES[n] for n in names})
    data = json.loads(gzip.decompress(OUT.read_bytes())) if OUT.exists() else {"sites": {}}
    data.update(attribution=BY, licence="Open Database Licence 1.0, https://opendatacommons.org/licenses/odbl/1-0/",
                note=f"Derived from Overture Maps release {RELEASE} by tools/track/street_source.py. lon, lat.")
    for n in names:
        data["sites"][n] = site({k: v[n] for k, v in layers.items()}, n)
        print(n, {k: len(v) for k, v in data["sites"][n].items()})
    OUT.write_bytes(gzip.compress(json.dumps(data, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode(), 9, mtime=0))
    print(OUT.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    sys.exit(main())
