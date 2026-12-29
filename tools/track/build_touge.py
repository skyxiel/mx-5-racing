"""Mountain pass roads for touge battles: one real road, driven up and driven down (ADR-130).

Usage:  python tools/track/build_touge.py [--extract] [--tiles CACHE_DIR]

--extract   read the road and its surroundings again from Overture Maps into track/source/osm/touge_osm.json.gz (needs pyarrow and
            the network; see uk_stage_source.py, whose reader and layout it uses). Only needed to add a road or refresh the map.
Then, for every road: track/geometry/tg_<name>_up.csv/.json/_scene.json and track/terrain/tg_<name>_up_ground.* through
build_uk_stages.build(), tg_<name>_down.csv/.json for the same road the other way round (same land, same frame), and the menu list
track/geometry/touge.json. The same input always gives the same bytes.

Sources   Roads, woods, buildings: (c) OpenStreetMap contributors, ODbL 1.0, through Overture Maps. Heights: Terrain Tiles (HEIGHTS_BY).
ASSUMED   Width, no camber, where it starts and ends, and everything that stands beside the road. The height map is coarse (about 30 m)
          against the hairpins, so the slope is smoothed along the road. Not a survey.
"""
import argparse
import csv
import gzip
import json
import math

import numpy as np

import build_uk_stages as stages
from build_uk_circuits import FAR_ZOOM, ROOT, Heights, metres
from build_vale_rally import headings, pace_notes

SOURCE = ROOT / "track/source/osm/touge_osm.json.gz"
GEO = ROOT / "track/geometry"
LEAD = 170.0            # [m] of road before the uphill start line: also where the downhill run slows down
END = 150.0             # [m] the downhill start line lies before the end of the road (build_uk_stages.RUN_OFF)
CUT_M = 1.6             # [m] higher than the road, 7 m behind its edge: the road was cut into the slope there, so a wall holds it

# name: title, area, road classes, via points (lon, lat) uphill, start [m along the mapped route], uphill length [m],
# where the downhill finish is [m after the uphill start], width [m], basis
ROADS = {
    "rokko": ("Omote-Rokko", "Kobe, Japan", ("primary",),
              [(135.2315, 34.7372), (135.2295, 34.7455), (135.2190, 34.7449), (135.2255, 34.7485), (135.2213, 34.7525)], 820, 3900, 140, 7.0,
              "Part of the Omote-Rokko road (Hyogo prefectural road 16); start and finish are our own choice."),
}


def extract():
    import uk_stage_source as src
    out = {}
    for name, (_, _, classes, via, *_) in ROADS.items():
        lon, lat = zip(*via)
        dy = (src.AROUND + 500) / 111320
        dx = dy / math.cos(math.radians(lat[0]))
        box = {name: (min(lon) - dx, min(lat) - dy, max(lon) + dx, max(lat) + dy)}
        fs = src.reader()
        layers = {layer.split("/")[1]: src.fetch(fs, layer, cols, box)[name] for layer, cols in (
            ("transportation/segment", ["names", "class", "subclass", "subtype", "road_surface"]), ("base/land", ["class", "subtype"]),
            ("base/water", ["class", "subtype"]), ("base/infrastructure", ["class", "subtype"]),
            ("buildings/building", ["class", "subtype", "height", "num_floors"]))}
        path = src.walk(layers["segment"], classes, via)
        print(name, len(path), "points", round(sum(metres(a, b) for a, b in zip(path, path[1:]))), "m")
        out[name] = {"route": [list(p) for p in path], "site": src.site_of(layers, path)}
    data = {"attribution": src.BY, "licence": "Open Database Licence 1.0, https://opendatacommons.org/licenses/odbl/1-0/",
            "note": f"Derived from Overture Maps release {src.RELEASE} by tools/track/build_touge.py. lon, lat; route uphill.", "courses": out}
    SOURCE.write_bytes(gzip.compress(json.dumps(data, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode(), 9, mtime=0))


def edges(p, z, s, left, half, verge, land):
    """Per piece of the road's edge: 1 = a wall against the slope above the road, 0 = a guard rail over the drop."""
    out = {}
    i = np.arange(0, len(p), stages.EVERY)[:len(verge["left"])]
    above = {side: np.mean([land(p[i] + sign * left[i] * (half + d)) - z[i] for d in (6.0, 9.0, 12.0)], axis=0) for side, sign in (("left", 1.0), ("right", -1.0))}
    for side, other in (("left", "right"), ("right", "left")):
        high = (above[side] > CUT_M) & (above[side] > above[other])       # the uphill side only
        for a in range(len(high)):                             # nothing shorter than about 24 m
            b = a
            while b < len(high) and high[b] == high[a]:
                b += 1
            if (a == 0 or high[a - 1] != high[a]) and b - a < 6 and a > 0:
                high[a:b] = high[a - 1]
        out["wall_" + side] = [int(v) for v in high]
    return {**out, "night": "dark", "lamp_colour": [1.0, 0.80, 0.52], "touge": True}


def turned(name, title, area, finish_at):
    """The downhill run: the same samples from the other end."""
    up = json.loads((GEO / f"tg_{name}_up.json").read_text(encoding="utf-8"))
    with open(GEO / f"tg_{name}_up.csv", encoding="utf-8") as f:
        head, *rows = list(csv.reader(f))
    zero = up["finish_s_m"]
    rows = [[f"{zero - float(r[0]):.3f}", *r[1:4], r[5], r[4], *r[6:]] for r in reversed(rows)]
    with open(GEO / f"tg_{name}_down.csv", "w", newline="\n", encoding="utf-8") as f:
        f.write("\n".join(",".join(r) for r in [head, *rows]) + "\n")
    s, xyz = [float(r[0]) for r in rows], np.array([[float(v) for v in r[1:4]] for r in rows])
    finish = zero - finish_at
    notes = pace_notes(headings(xyz[:, :2].tolist()), s, 0.0, finish)
    n, every = len(rows), up["barrier_every"]
    down = dict(up)

    def flip(key):                                           # entry k stands at sample k * every, counted from the other end
        v = up[key]
        return [v[min((n - 1 - min(k * every, n - 1)) // every, len(v) - 1)] for k in range(len(v))]

    for a, b in (("left", "right"), ("right", "left")):
        down["verge_%s_m" % a], down["wall_" + a] = flip("verge_%s_m" % b), flip("wall_" + b)
        down["gates_" + a] = sorted({max((n - 1 - k * every) // every - 1, 0) for k in up["gates_" + b]})
    z = xyz[:, 2]
    on = (np.array(s) >= 0) & (np.array(s) <= finish)
    down.update(id=f"tg_{name}_down", name=title, length_m=round(s[-1], 3), finish_s_m=finish, notes=notes,
                sector_start_s_m=[0.0, round(finish / 3, 3), round(2 * finish / 3, 3)], height_range_m=round(float(np.ptp(z[on])), 1),
                climb_m=round(float(np.maximum(np.diff(z[on]), 0).sum()), 1), rise_m=round(float(np.interp(finish, s, z) - np.interp(0, s, z)), 1),
                boards=[{"s_m": round(0.5 * (q["s_m"] + q["end_s_m"]), 1), "dir": q["dir"], "hairpin": q["grade"] == 0} for q in notes if q["grade"] <= 2])
    (GEO / f"tg_{name}_down.json").write_text(json.dumps(down, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    return down


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--extract", action="store_true")
    ap.add_argument("--tiles", default=str(ROOT / "track/source/terrain_tiles"))
    a = ap.parse_args()
    if a.extract:
        extract()
    src = json.loads(gzip.decompress(SOURCE.read_bytes()))["courses"]
    near, far, menu = Heights(a.tiles), Heights(a.tiles, FAR_ZOOM), []
    for name, (title, area, _, _, start, length, down_finish, width, basis) in ROADS.items():
        row = (title + " uphill", "touge", area, "asphalt", width, length, start, 0.9, "rail", 55, 0, basis)
        up = stages.build(f"{name}_up", src[name], near, far, row, "tg_", LEAD, "build_touge.py", edges)
        down = turned(name, title + " downhill", area, float(down_finish))
        for way, d in (("up", None), ("down", down)):
            menu.append({**up, "id": f"{name}_{way}", "key": f"tg_{name}_{way}", "title": f"{title} {way}hill", "road": f"tg_{name}_up",
                         **({} if d is None else {"length_m": d["finish_s_m"], "rise_m": d["rise_m"], "height_range_m": d["height_range_m"], "corners": len(d["notes"])})})
    (GEO / "touge.json").write_text(json.dumps({"_note": "Menu list, generated by tools/track/build_touge.py.", "stages": menu}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
