"""UK rally stages and hill climbs on real roads: road line, pace notes, land heights, and what lies and stands beside them.

Usage:  python tools/track/build_uk_stages.py [--tiles CACHE_DIR] [name ...]

Reads track/source/osm/uk_stages_osm.json.gz (made by uk_stage_source.py) and writes, for every course,
track/geometry/uks_<name>.csv/.json/_scene.json and track/terrain/uks_<name>_ground.*, _far_ground.f32, _cover.bin in the
layouts of the British circuits, plus the menu list track/geometry/uk_stages.json. The same input always gives the same bytes.

Sources   Roads, woods, walls, buildings: (c) OpenStreetMap contributors, ODbL 1.0, through Overture Maps.
          Heights: Terrain Tiles (see build_uk_circuits.HEIGHTS_BY). Published lengths: the `basis` text of each course.
ASSUMED   Road widths, no camber, verges and what edges them, and where not said otherwise the exact start and finish.
          Not a survey, and not endorsed by any venue or event.
"""
import argparse
import gzip
import json
import math
import sys

import numpy as np
import shapely
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter1d, median_filter, minimum_filter1d
from scipy.spatial import cKDTree

from build_uk_circuits import BLEND, CELL, DS, FAR_CELL, FAR_REACH, FAR_ZOOM, HEIGHTS_BY, MARGIN, ROOT, SINK, Heights
from build_vale_rally import headings, pace_notes
from uk_scenery import REACH, SUB, Scenery

SOURCE = ROOT / "track/source/osm/uk_stages_osm.json.gz"
BY = "Roads and surroundings © OpenStreetMap contributors (ODbL 1.0), Overture Maps Foundation."
LEAD_IN, RUN_OFF, EVERY = 10.0, 150.0, 2        # [m] of road before the start line and after the finish; samples per verge entry
MAX_GRADE = 0.162                                # ASSUMED for all: 1 in 6.24, the steepest of Shelsley Walsh as published
VERGE_MIN = 0.7                                  # [m] from the road edge to what stops the car, where there is no more room

# name: title, kind, area, surface, width [m], timed length [m], where it starts [m along the mapped route] (negative: the finish, counted
# back from the route's end), room beside the road [m], what edges it, height smoothing [m], published length [m] or 0, basis
COURSES = {
    "shelsley": ("Shelsley Walsh", "hill", "Worcestershire, England", "asphalt", 4.2, 914, 12, 2.2, "bank", 14, 914,
                 "Length and the narrowest width (12 ft) as published on Wikipedia; start ASSUMED at the bottom of the hill road."),
    "craigantlet": ("Craigantlet", "hill", "County Down, Northern Ireland", "asphalt", 6.0, 1335, 40, 2.4, "hedge", 24, 1335,
                    "Belmont Road and Ballymiscaw Road as in S.R. 2024 No. 85; start point ASSUMED."),
    "cairncastle": ("Cairncastle", "hill", "County Antrim, Northern Ireland", "asphalt", 5.6, 2655, 30, 2.4, "wall", 24, 2655,
                    "Ballycoose Road and Feystown Road from Drumnagreagh Road, as in the 2026 road order; start point ASSUMED."),
    "rest": ("Rest and Be Thankful", "hill", "Argyll, Scotland", "asphalt", 4.6, 1303, -190, 2.2, "wall", 24, 1303,
             "The disused course on the Old Military Road; finish ASSUMED just past the last hairpin."),
    "goodwood_hill": ("Goodwood Hill", "hill", "West Sussex, England", "asphalt", 6.5, 1867, 20, 4.0, "bales", 14, 1867,
                      "Published as 1.16 miles; start ASSUMED on the drive south-east of the house."),
    "great_orme": ("Great Orme", "rally", "Conwy, Wales", "asphalt", 5.6, 4740, 330, 1.6, "wall", 40, 4740,
                   "Marine Drive; length of the 2015 Wales Rally GB stage, start point ASSUMED."),
    "mull": ("Mishnish Lochs", "rally", "Isle of Mull, Scotland", "asphalt", 4.4, 7700, 120, 2.0, "bank", 30, 0,
             "The B8073 from the lochs over the hill to Dervaig: part of the 10.9 km Mull Rally stage."),
    "myherin": ("Myherin", "rally", "Ceredigion, Wales", "gravel", 5.0, 7350, 120, 2.4, "bank", 18, 0, "Forest roads in the Myherin area; our own route, not a past stage."),
    "sweet_lamb": ("Sweet Lamb", "rally", "Powys, Wales", "gravel", 5.0, 5950, 120, 2.4, "bank", 18, 0, "Tracks round the Sweet Lamb valley; our own route, not a past stage."),
    "grizedale": ("Grizedale", "rally", "Cumbria, England", "gravel", 4.8, 5150, 80, 2.2, "bank", 14, 0, "Forest roads west of Grizedale; our own route, not a past stage."),
    "kielder": ("Kielder", "rally", "Northumberland, England", "gravel", 5.2, 7450, 120, 2.6, "bank", 14, 0, "Forest roads east of Kielder Water; our own route, not a past stage."),
}


def along(p):
    return np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]


def respace(p, step):
    s = along(p)
    at = np.linspace(0, s[-1], int(round(s[-1] / step)) + 1)
    return np.c_[np.interp(at, s, p[:, 0]), np.interp(at, s, p[:, 1])]


def bend(p, ds):
    d1 = np.gradient(p, ds, axis=0)
    d2 = np.gradient(d1, ds, axis=0)
    return (d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / np.maximum(np.hypot(*d1.T), 1e-9) ** 3


def road_line(xy, half):
    """The mapped road rounded off: 4 m of smoothing, more only round corners that would be tighter than the road is wide."""
    p = respace(xy, 1.0)
    p = np.c_[gaussian_filter1d(p[:, 0], 4, mode="nearest"), gaussian_filter1d(p[:, 1], 4, mode="nearest")]
    for _ in range(400):
        tight = np.abs(bend(p, 1.0)) > 1 / (half + 2.6)
        if not tight.any():
            break
        w = np.clip(gaussian_filter1d(tight.astype(float), 5) * 4, 0, 1)[:, None]
        q = np.c_[gaussian_filter1d(p[:, 0], 3, mode="nearest"), gaussian_filter1d(p[:, 1], 3, mode="nearest")]
        p = respace(p + (q - p) * w, 1.0)
    return p


class StageScenery(Scenery):
    """The same surroundings for a road with two ends."""

    def _from_road(self):
        if not hasattr(self, "_fr"):
            im = Image.new("1", self.size, 1)
            ImageDraw.Draw(im).line(self._pix(self.road), fill=0, width=1)
            self._fr = distance_transform_edt(np.array(im)) * self.px
        return self._fr

    def room(self, sign, want):
        """Metres from the road edge to what stops the car, and whether another road leaves there, every other sample."""
        n, out, gate = len(self.road), [], []
        for i in range(0, n, EVERY):
            p, u, free = self.road[i], sign * self.left[i], 0.0
            for o in np.arange(0.4, want + 1.3, 0.3):
                q = p + u * (self.half + o)
                near = np.array(self.tree.query_ball_point(q, self.half + o + 1.0))
                if near.size and np.hypot(*(self.road[near] - q).T).min() <= self.half + o - 0.25:
                    break                                    # nearer to another part of the course
                if self._at(self.built, q) or self._at(self.wet, q):
                    break
                free = o
            out.append(min(max(free - 0.6, VERGE_MIN), want))
            gate.append(any(self._at(self.ways, p + u * (self.half + o)) for o in (want + 1.0, want + 3.0)))
        o = minimum_filter1d(np.array(out), 3, mode="nearest")
        step = self.ds * EVERY / 6.0                          # at most 1 in 6 outwards
        for k in range(1, len(o)):
            o[k] = min(o[k], o[k - 1] + step)
        for k in range(len(o) - 2, -1, -1):
            o[k] = min(o[k], o[k + 1] + step)
        return [round(float(v), 2) for v in o], gate

    def cover(self, reach_l, reach_r, every=EVERY):
        im = Image.new("1", self.size)
        d, n = ImageDraw.Draw(im), len(self.road)
        for sign, row in ((1, reach_l), (-1, reach_r)):
            for k in range(len(row) - 1):
                i, j = k * every, min((k + 1) * every, n - 1)
                d.polygon(self._pix([self.road[i], self.road[j], self.road[j] + sign * self.left[j] * (self.half + row[k + 1]),
                                     self.road[i] + sign * self.left[i] * (self.half + row[k])]), fill=1)
        self.zone = np.array(im, dtype=bool)
        own = self._from_road() < self.half
        keep = self._from_road() > self.half + 2.0            # the course's own road is on the map too: do not draw it twice
        bands = []
        for m in (self.paved & keep & ~self.zone, self.dirt & keep & ~self.zone, self.wood & ~self.zone, self.zone | own):
            s = (distance_transform_edt(m) - distance_transform_edt(~m)) * self.px if m.any() else np.full(m.shape, -REACH)
            s = s.reshape(self.ny, SUB, self.nx, SUB).mean(axis=(1, 3))
            bands.append(np.clip(np.round(128 + s * 127 / REACH), 0, 255).astype(np.uint8))
        return Image.fromarray(np.dstack(bands), "RGBA")


def keep_under(g, x0, y0, nx, road, z, left, half, verge):
    """Lower the land wherever its drawn triangles would come through the road or the verge."""
    n = len(road)
    k = np.minimum(np.arange(n) // EVERY, len(verge["left"]) - 1)
    for _ in range(12):
        worst = 0.0
        for f in (-1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0):
            reach = half + np.array(verge["left" if f > 0 else "right"])[k] + 0.8
            q = road + left * (f * reach)[:, None]
            u, v = (q[:, 0] - x0) / CELL, (q[:, 1] - y0) / CELL
            i, j = u.astype(int), v.astype(int)
            fu, fv = u - i, v - j
            a, b, c, d = g[j, i], g[j, i + 1], g[j + 1, i], g[j + 1, i + 1]
            land = np.where(fu >= fv, a + fu * (b - a) + fv * (d - b), a + fv * (c - a) + fu * (d - c))
            over = land - (z - 0.12)
            worst = max(worst, float(over.max()))
            for t in np.nonzero(over > 0)[0]:
                for jj, ii in ((j[t], i[t]), (j[t], i[t] + 1), (j[t] + 1, i[t]), (j[t] + 1, i[t] + 1)):
                    g[jj, ii] = min(g[jj, ii], z[t] - 0.15)
        if worst <= 0:
            return
    raise SystemExit(f"the land still comes {worst:.2f} m through the road")


def seabed(land, sea, q, z0):
    """The height map is wrong over water (holes, and hills where there are none): what the map calls sea goes just under it."""
    ok = land > -60
    land = np.where(ok, land, np.median(land[ok]))
    return np.where(shapely.contains_xy(sea, q[:, 0], q[:, 1]), -2.0, np.maximum(land, 0.8)) - z0 if sea is not None else land - z0


def build(name, course, heights, far_heights, row=None, prefix="uks_", lead_in=LEAD_IN, tool="build_uk_stages.py", extra=None):
    """row: as in COURSES, for a road built by another tool. extra(p, z, s, left, half, verge, land): more entries for its json."""
    title, kind, area, surface, width, timed, begin, want, edge, z_sigma, published, basis = row or COURSES[name]
    half = width / 2
    ll = np.array(course["route"])
    lon0, lat0 = ll[0]
    e2, a = 0.00669437999, 6378137.0
    w = 1 - e2 * math.sin(math.radians(lat0)) ** 2
    scale = np.array([math.radians(1) * a / math.sqrt(w) * math.cos(math.radians(lat0)), math.radians(1) * a * (1 - e2) / w ** 1.5])
    line = road_line((ll - ll[0]) * scale, half)
    s = along(line)
    start = begin if begin >= 0 else s[-1] + begin - timed
    if start < lead_in or start + timed + 60 > s[-1]:
        raise SystemExit(f"{name}: {timed} m from {start:.0f} m does not fit on {s[-1]:.0f} m of road")
    keep = (s >= start - lead_in) & (s <= start + timed + RUN_OFF)
    line = line[keep]
    p = respace(line, DS)
    ds = along(p)[-1] / (len(p) - 1)
    s = np.arange(len(p)) * ds - lead_in
    zero = np.array([np.interp(0, s, p[:, 0]), np.interp(0, s, p[:, 1])])      # the start line is the origin
    lon0, lat0 = np.array([lon0, lat0]) + zero / scale
    p = p - zero
    geod = lambda q: (lon0 + q[:, 0] / scale[0], lat0 + q[:, 1] / scale[1])
    z0 = float(heights.at([lon0], [lat0])[0])
    # The height map has holes and, on a cliff road, the cliff: the median along the road drops those before smoothing.
    z = median_filter(heights.at(*geod(p)) - z0, 2 * int(1.5 * z_sigma / ds) + 1, mode="nearest")
    z = gaussian_filter1d(z, z_sigma / ds, mode="nearest")
    for _ in range(3000):                         # a road is never as steep as the bank beside it: spread out what is
        over = np.abs(np.gradient(z, ds)) > MAX_GRADE
        if not over.any():
            break
        w8 = np.clip(gaussian_filter1d(over.astype(float), 10) * 4, 0, 1)
        z += (gaussian_filter1d(z, 8, mode="nearest") - z) * w8
    z -= np.interp(0, s, z)
    curv = bend(p, ds)
    rmin = 1 / np.abs(curv).max()
    if rmin < half + 1.2:
        raise SystemExit(f"{name}: corner radius {rmin:.1f} m is too tight for a {width} m road")
    grade = np.abs(np.gradient(z, ds))
    finish = float(timed)

    d1 = np.gradient(p, ds, axis=0)
    left = np.c_[-d1[:, 1], d1[:, 0]] / np.hypot(*d1.T)[:, None]
    x0, y0 = np.floor((p.min(axis=0) - MARGIN) / CELL) * CELL
    nx, ny = (np.ceil((p.max(axis=0) + MARGIN - [x0, y0]) / CELL).astype(int) + 1).tolist()
    rect = (x0, y0, x0 + (nx - 1) * CELL, y0 + (ny - 1) * CELL)
    to_xy = lambda q: (np.array(q) - [lon0, lat0]) * scale
    scene = StageScenery(course["site"], to_xy, rect, p, half, left, ds, False)
    scene.pit = (1, 0, -1)
    scene.wet = scene._mask(polys=("water",))
    scene.ways = (scene.dirt | scene.paved) & (scene._from_road() > half + 0.5)
    verge, gates = {}, {}
    for side, sign in (("left", 1), ("right", -1)):
        verge[side], gates[side] = scene.room(sign, want)

    geo, ter, ident = ROOT / "track/geometry", ROOT / "track/terrain", prefix + name
    with open(geo / f"{ident}.csv", "w", newline="\n") as f:
        f.write("s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad,surface\n")
        for i in range(len(p)):
            f.write(f"{s[i]:.3f},{p[i, 0]:.3f},{p[i, 1]:.3f},{z[i]:.3f},{half:.2f},{half:.2f},0.0,{surface}\n")

    notes = pace_notes(headings(p.tolist()), s.tolist(), 0.0, finish)
    boards = [{"s_m": round(0.5 * (q["s_m"] + q["end_s_m"]), 1), "dir": q["dir"], "hairpin": q["grade"] == 0} for q in notes if q["grade"] <= 2]
    on = (s >= 0) & (s <= finish)
    rows = {"schema_version": 1, "id": ident, "name": title, "kind": kind, "area": area,
            "_note": f"Generated by tools/track/{tool}; edit that, not this file. Not a survey and not endorsed by the venue.",
            "attribution": f"{BY} {HEIGHTS_BY}", "frame": "ISO 8855 earth frame: x east, y north, z up; metres; origin on the start line",
            "origin_lon": round(float(lon0), 7), "origin_lat": round(float(lat0), 7), "origin_height_m": round(z0, 2), "closed": False,
            "length_m": round(float(s[-1]), 3), "finish_s_m": finish, "published_length_m": published, "basis": basis,
            "sample_spacing_m": round(ds, 6), "sector_start_s_m": [0.0, round(finish / 3, 3), round(2 * finish / 3, 3)], "surface": surface,
            "width_m": width, "width_status": "ASSUMED" if name != "shelsley" else "PUBLISHED-INCOMPLETE (12 ft at the narrowest)", "bank_status": "ASSUMED (flat, 0 rad)",
            "min_radius_m": round(float(rmin), 2), "height_range_m": round(float(np.ptp(z[on])), 1), "climb_m": round(float(np.maximum(np.diff(z[on]), 0).sum()), 1),
            "rise_m": round(float(np.interp(finish, s, z)), 1), "max_grade_pct": round(float(grade.max()) * 100, 1),
            "notes": notes, "boards": boards, "closed_trails": [], "edge": edge, "barrier_every": EVERY,
            "verge_left_m": verge["left"], "verge_right_m": verge["right"], "gates_left": [k for k, v in enumerate(gates["left"]) if v],
            "gates_right": [k for k, v in enumerate(gates["right"]) if v]}
    if extra is not None:
        rows.update(extra(p, z, s, left, half, verge, lambda q: heights.at(*geod(q)) - z0))
    (geo / f"{ident}.json").write_text(json.dumps(rows, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")

    # Ground: as for the circuits, the land is brought to just under the road and its verge; between two stretches the nearer one wins.
    tree = cKDTree(p)
    gx, gy = np.meshgrid(x0 + CELL * np.arange(nx), y0 + CELL * np.arange(ny))
    q = np.c_[gx.ravel(), gy.ravel()]
    ring = lambda group: shapely.union_all([shapely.make_valid(shapely.Polygon(to_xy(r))) for _, r in course["site"].get(group, [])])
    sea = shapely.difference(ring("sea"), ring("island")) if "sea" in course["site"] else None
    land = seabed(heights.at(*geod(q)), sea, q, z0)
    off = float(np.median(land[tree.query(q)[0] < 6])) - float(np.median(z))
    dist, j = tree.query(q, k=12)
    weight = 1 / np.maximum(dist, 0.5) ** 4
    under = (z[j] * weight).sum(axis=1) / weight.sum(axis=1) - SINK
    k2 = np.minimum(j[:, 0] // EVERY, len(verge["left"]) - 1)
    side = np.sum((q - p[j[:, 0]]) * left[j[:, 0]], axis=1) > 0
    flat = np.where(side, np.array(verge["left"])[k2], np.array(verge["right"])[k2])
    e = np.clip((dist[:, 0] - half - flat - 2.0) / BLEND, 0, 1)
    m = e ** 2 * (3 - 2 * e)
    g = (under * (1 - m) + (land - off) * m).reshape(ny, nx)
    keep_under(g, x0, y0, nx, p, z, left, half, verge)
    (ter / f"{ident}_ground.f32").write_bytes(g.astype("<f4").tobytes())
    fx, fy = np.arange(rect[0] - FAR_REACH, rect[2] + FAR_REACH + FAR_CELL, FAR_CELL), np.arange(rect[1] - FAR_REACH, rect[3] + FAR_REACH + FAR_CELL, FAR_CELL)
    hx, hy = np.meshgrid(fx, fy)
    fq = np.c_[hx.ravel(), hy.ravel()]
    far = (seabed(far_heights.at(*geod(fq)), sea, fq, z0) - off).astype("<f4")
    (ter / f"{ident}_far_ground.f32").write_bytes(far.tobytes())
    scene.cover(verge["left"], verge["right"]).save(ter / f"{ident}_cover.bin", format="PNG", optimize=True)
    things = {"_note": f"Generated by tools/track/{tool} (uk_scenery.py). ISO x, y [m] from the start line.", "attribution": BY,
              **scene.things(verge["left"], verge["right"], far=300.0), "parked": []}
    (geo / f"{ident}_scene.json").write_text(json.dumps(things, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    head = {"schema_version": 1, "_note": f"Generated by tools/track/{tool}; edit that, not this file.", "attribution": rows["attribution"], "frame": rows["frame"],
            "track": f"track/geometry/{ident}.csv", "heights_file": f"{ident}_ground.f32",
            "format": "float32 little-endian, row-major [iy][ix]; node (ix, iy) at (x0 + ix*cell, y0 + iy*cell)", "x0_m": float(x0), "y0_m": float(y0), "cell_m": CELL, "nx": nx, "ny": ny,
            "far": {"file": f"{ident}_far_ground.f32", "x0_m": float(fx[0]), "y0_m": float(fy[0]), "cell_m": FAR_CELL, "nx": len(fx), "ny": len(fy)},
            "cover": {"file": f"{ident}_cover.bin", "cell_m": 2.0, "bands": ["tarmac", "gravel", "wood", "mown"], "zero": 128, "per_m": 127 / 8},
            **({"sea_level_m": round(-z0 - off, 2)} if sea is not None else {})}
    (ter / f"{ident}_ground.json").write_text(json.dumps(head, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{name:14s} {timed:5d} m  rmin {rmin:4.1f}  rise {rows['rise_m']:6.1f}  range {rows['height_range_m']:5.1f}  steepest {rows['max_grade_pct']:4.1f} % (start {100 * grade[5]:.0f} %)  "
          f"notes {len(notes)}  ground {nx}x{ny}  verge {min(verge['left'] + verge['right'])}-{want}  gates {len(rows['gates_left']) + len(rows['gates_right'])}  "
          + "  ".join(f"{k} {len(v)}" for k, v in things.items() if isinstance(v, list)))
    return {"id": name, "title": title, "kind": kind, "area": area, "surface": surface, "length_m": timed, "rise_m": rows["rise_m"], "height_range_m": rows["height_range_m"],
            "corners": len(notes), "basis": basis}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--tiles", default=str(ROOT / "track/source/terrain_tiles"))
    ap.add_argument("names", nargs="*")
    a = ap.parse_args()
    src = json.loads(gzip.decompress(SOURCE.read_bytes()))["courses"]
    near, far = Heights(a.tiles), Heights(a.tiles, FAR_ZOOM)
    rows = [build(n, src[n], near, far) for n in (a.names or COURSES)]
    if not a.names:
        (ROOT / "track/geometry/uk_stages.json").write_text(json.dumps({"_note": "Menu list, generated by tools/track/build_uk_stages.py.", "stages": rows}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    sys.exit(main())
