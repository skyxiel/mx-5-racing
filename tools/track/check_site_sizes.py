"""Check the owner's measured sizes (PROJECT_BRIEF Stage 3) against OSM and the EA DTM.

Usage:  python -I tools/track/check_site_sizes.py

Inputs  track/source/osm/vale_pg_osm_bng.json   (tools/track/osm_site_extract.py)
        track/source/terrain/ea_dtm_1m_vale_pg.tif  EA LIDAR Composite DTM 1 m,
        EPSG:27700, origin E498900 N240750 (ModelTransformationTag), north-up.
Output  research/track_design/vale_pg_size_check.md  and printed table.

Method
  Boundary: the OSM site polygon (way 4941210) reduced to five corners: the
    largest-area pentagon with corners on its convex hull. Area is the full OSM polygon's (shoelace).
  Bowl centre and radius: least-squares circle through the OSM bowl centre line
    (way 88566330, tagged lanes=5). Inner/outer edge from the DTM: the azimuth-median
    ground profile's low point (inside drain) and where it stops rising past the
    steepest part of the bank (top).
  Mile straight: longest straight piece of way 88566360 (Ramer-Douglas-Peucker,
    5 m tolerance) and its bearing.
"""
import json
import sys
from pathlib import Path

import numpy as np
import tifffile
from scipy.ndimage import map_coordinates

ROOT = Path(__file__).resolve().parents[2]
OSM = ROOT / "track/source/osm/vale_pg_osm_bng.json"
DTM = ROOT / "track/source/terrain/ea_dtm_1m_vale_pg.tif"
OUT = ROOT / "research/track_design/vale_pg_size_check.md"
DTM_E0, DTM_N0 = 498900.0, 240750.0
BOWL_WAY, MILE_WAY = 88566330, 88566360


def dtm_sampler():
    z = tifffile.imread(DTM).astype(np.float64)
    def h(e, n):
        return map_coordinates(z, [DTM_N0 - np.asarray(n) - 0.5, np.asarray(e) - DTM_E0 - 0.5], order=1, mode="nearest")
    return h


def cross2(a, b):
    """z of the 2-D cross product (NumPy 2 dropped 2-D np.cross)."""
    a, b = np.asarray(a), np.asarray(b)
    return a[..., 0] * b[..., 1] - a[..., 1] * b[..., 0]


def fit_circle(p):
    a = np.column_stack([2 * p[:, 0], 2 * p[:, 1], np.ones(len(p))])
    b = (p ** 2).sum(1)
    cx, cy, c = np.linalg.lstsq(a, b, rcond=None)[0]
    return np.array([cx, cy]), np.sqrt(c + cx ** 2 + cy ** 2)


def visvalingam(poly, keep):
    p = [tuple(v) for v in poly]
    if p[0] == p[-1]:
        p = p[:-1]
    while len(p) > keep:
        areas = []
        for i in range(len(p)):
            a, b, c = np.array(p[i - 1]), np.array(p[i]), np.array(p[(i + 1) % len(p)])
            areas.append(abs(cross2(b - a, c - a)) / 2)
        p.pop(int(np.argmin(areas)))
    return np.array(p)


def max_area_pentagon(poly):
    """Largest-area pentagon with corners on the polygon's convex hull: the fence
    line's five main corners, ignoring notches."""
    from itertools import combinations
    from scipy.spatial import ConvexHull
    hull = poly[ConvexHull(poly).vertices]          # anticlockwise
    best, arg = -1.0, None
    for idx in combinations(range(len(hull)), 5):
        a = shoelace(hull[list(idx)])
        if a > best:
            best, arg = a, idx
    return hull[list(arg)]


def rdp(p, eps):
    if len(p) < 3:
        return p
    a, b = p[0], p[-1]
    d = np.abs(cross2(b - a, p - a)) / max(np.hypot(*(b - a)), 1e-9)
    i = int(np.argmax(d))
    if d[i] > eps:
        return np.vstack([rdp(p[:i + 1], eps)[:-1], rdp(p[i:], eps)])
    return np.array([a, b])


def shoelace(p):
    x, y = p[:, 0], p[:, 1]
    return 0.5 * abs(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1)))


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    d = json.loads(OSM.read_text(encoding="utf-8"))
    roads = {r["osm_id"]: np.array(r["en"]) for r in d["roads"]}
    h = dtm_sampler()
    rows = []

    bnd = np.array(d["boundary_en"])
    area = shoelace(bnd[:-1] if (bnd[0] == bnd[-1]).all() else bnd)
    five = max_area_pentagon(bnd)
    # Clockwise from the south-west corner (smallest E+N).
    if cross2(five[1] - five[0], five[2] - five[1]) > 0:   # anticlockwise -> reverse
        five = five[::-1]
    k = int(np.argmin(five[:, 0] + five[:, 1]))
    five = np.roll(five, -k, axis=0)
    sides = np.hypot(*(np.roll(five, -1, 0) - five).T) / 1000
    owner_sides = [0.67, 2.12, 1.21, 1.24, 1.87]
    w, ht = np.ptp(bnd[:, 0]) / 1000, np.ptp(bnd[:, 1]) / 1000
    rows.append(("Site area", "3.1 km²", f"{area / 1e6:.2f} km² (OSM polygon)", "", f"{(area / 1e6 / 3.1 - 1) * 100:+.0f}%"))
    rows.append(("Bounding box", "2.2 × 2.3 km", f"{w:.2f} × {ht:.2f} km", "", ""))
    for i, (o, m) in enumerate(zip(owner_sides, sides)):
        rows.append((f"Side {i + 1} (clockwise from SW)", f"{o:.2f} km", f"{m:.2f} km", "", f"{(m - o) * 1000:+.0f} m"))
    rows.append(("Perimeter (5 sides)", "7.12 km", f"{sides.sum():.2f} km", "", f"{(sides.sum() - 7.12) * 1000:+.0f} m"))

    bowl = roads[BOWL_WAY]
    c, r_cl = fit_circle(bowl)
    rr = np.hypot(*(bowl - c).T)
    bowl_len = np.hypot(*np.diff(bowl, axis=0).T).sum()
    # Azimuth-averaged DTM profile from r = 440 to 580 m.
    rs = np.arange(470, 561, 1.0)
    az = np.radians(np.arange(0, 360, 1.0))
    prof = np.array([np.median(h(c[0] + r * np.cos(az), c[1] + r * np.sin(az))) for r in rs])
    dz = np.gradient(prof)
    near = (rs > r_cl - 25) & (rs < r_cl + 25)
    i_toe = int(np.argmin(np.where(near, prof, np.inf)))           # lowest point: inside edge / drain
    i_steep = int(np.argmax(np.where(near, dz, -np.inf)))          # steepest part of the bank
    i_top = i_steep + int(np.argmax(dz[i_steep:] < 0.10))          # bank stops rising
    r_toe, r_top = rs[i_toe], rs[i_top]
    rows.append(("Bowl centre (origin)", "—", f"E {c[0]:.1f}  N {c[1]:.1f}", "BNG", ""))
    rows.append(("Bowl centre line radius (OSM)", "—", f"{r_cl:.1f} m (min {rr.min():.0f}, max {rr.max():.0f})", "", ""))
    rows.append(("Bowl centre line length (OSM)", "2 miles published (3219 m)", f"{bowl_len:.0f} m", "", f"{bowl_len - 3218.7:+.0f} m"))
    rows.append(("Bowl outer edge radius (DTM top of bank)", "520 m", f"{r_top:.0f} m (inside edge {r_toe:.0f} m)", "", f"{r_top - 520:+.0f} m"))
    rows.append(("Bowl ground height toe → top (DTM)", "—", f"{prof[i_toe]:.1f} → {prof[i_top]:.1f} m OD over {r_top - r_toe:.0f} m", "", ""))

    mile = roads[MILE_WAY]
    seg = rdp(mile, 5.0)
    L = np.hypot(*np.diff(seg, axis=0).T)
    i = int(np.argmax(L))
    a, b = seg[i], seg[i + 1]
    if b[1] < a[1]:
        a, b = b, a
    bearing = np.degrees(np.arctan2(b[0] - a[0], b[1] - a[1])) % 360
    side = cross2(b - a, c - a)  # >0: bowl centre left of SW->NE line, i.e. straight on bowl's NW side
    rows.append(("Mile straight, longest straight piece", "1.6 km (published 1 mile = 1609 m)", f"{L[i]:.0f} m", "", f"{L[i] - 1600:+.0f} m"))
    rows.append(("Mile straight bearing", "SW → NE", f"{bearing:.0f}° (from grid north)", "", "SW→NE" if 0 < bearing < 90 else "check"))
    rows.append(("Mile straight on bowl's NW side", "yes", "yes" if side < 0 else "no", "", ""))
    rows.append(("Mile straight way incl. both ends (OSM)", "—", f"{np.hypot(*np.diff(mile, axis=0).T).sum():.0f} m", "", ""))

    sw = five[0]
    west = c + np.array([-r_top, 0.0])
    dist = np.hypot(*(west - sw))
    rows.append(("SW corner → bowl west edge", "1.44 km", f"{dist / 1000:.2f} km", "", f"{dist - 1440:+.0f} m"))

    lines = ["# Vale Proving Ground — owner's sizes vs OSM + EA DTM", "",
             "Generated by `tools/track/check_site_sizes.py`. Owner's figures: PROJECT_BRIEF Stage 3 (good to ~20 m).", "",
             "| Item | Owner | Measured (OSM / DTM) | | Difference |", "|---|---|---|---|---|"]
    lines += ["| " + " | ".join(r) + " |" for r in rows]
    lines += ["", "Five corners (BNG, clockwise from SW): " + "; ".join(f"E{p[0]:.0f} N{p[1]:.0f}" for p in five),
              "", "Data: © OpenStreetMap contributors (ODbL 1.0). Contains Environment Agency information © Environment "
              "Agency copyright and/or database right 2026. Open Government Licence v3.0."]
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    sys.exit(main())
