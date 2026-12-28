"""Pit lanes of the British circuits, in lap coordinates: metres sideways from the centre line at every 2 m of the lap.

Used by build_uk_circuits.py. Shapes: the pit lanes drawn in OpenStreetMap (PIT_WAYS), projected onto the lap; where a piece
cannot be told apart from the lap or is missing, the ramp is made up and said so in `basis`. Because the lane is described
from the centre line, the road's own height carries on across it and the physics needs nothing new.

ASSUMED: lane and working-lane widths (fitted between the road and the garages), speed limit, box spacing, Dunsfold's lane.
"""
import numpy as np
from scipy.ndimage import gaussian_filter1d, median_filter, minimum_filter1d
from scipy.spatial import cKDTree

LIMIT_KPH, WALL_GAP, BOX_STEP = 60, 1.5, 9.0
REAL = "shape from OpenStreetMap, fitted between road and garages"
# name: OSM way, side (+1 left, -1 right), start and end [m from the start line], boxes from/to [m], widest offset [m], how much of it is real
PITS = {
    "silverstone": (227902927, -1, -72, 392, 60, 330, 21.0, "the Wing side from OpenStreetMap; the ramps are shortened (the real lane leaves before Vale and joins after Abbey)"),
    "brands_hatch": (4906930, -1, -300, 188, -190, 16, 16.0, REAL + "; entry shortened"),
    "donington": (90102737, 1, -180, 294, -72, 108, 18.0, REAL),
    "oulton": (721714385, -1, -152, 392, -4, 138, 17.0, REAL),
    "cadwell": (117976650, -1, -436, -174, -350, -250, 14.0, REAL),
    "snetterton": (145755934, -1, -336, 328, -150, 90, 17.0, REAL),
    "thruxton": (168899566, -1, -170, 300, -104, 120, 16.0, REAL),
    "knockhill": (5064300, 1, -188, 202, -64, 60, 12.0, REAL),
    "croft": (108510889, 1, -190, 186, -62, 62, 15.0, REAL),
    "anglesey": (264840723, 1, -244, 316, -34, 96, 17.0, "lane from OpenStreetMap, entry ramp made up (OpenStreetMap joins it from another layout)"),
    "castle_combe": (36853045, 1, -288, 312, -64, 100, 20.0, REAL),
    "goodwood": (344562248, -1, -206, 30, -130, -46, 13.0, REAL),
    "brooklands": (None, 1, -214, 238, -64, 84, 23.0, "MADE UP: the Outer Circuit had no pit lane beside the Railway Straight; it stands inside, on the aerodrome's side"),
    "dunsfold": (None, -1, 40, 220, 90, 170, 13.0, "MADE UP: the test track has no pit lane; a service area beside the straight"),
}


def _mapped(line, road, left, ds, side, a, b, cap):
    """Offset of the drawn lane at every sample from a to b, NaN where it has none."""
    s = np.r_[0, np.cumsum(np.hypot(*np.diff(line, axis=0).T))]
    at = np.arange(0, s[-1], 1.0)
    q = np.c_[np.interp(at, s, line[:, 0]), np.interp(at, s, line[:, 1])]
    d, i = cKDTree(road).query(q)
    lat = np.sum((q - road[i]) * left[i], axis=1) * side
    n = len(road)
    rel = np.where(i > n // 2, i - n, i)
    out = np.full(b - a + 1, np.nan)
    for k in range(a, b + 1):
        hit = lat[(np.abs(rel - k) <= 1) & (lat > -1.0) & (lat < cap + 14)]
        if hit.size:
            out[k - a] = min(float(np.median(hit)), cap)
    return out


def lay_out(name, line, road, left, ds, half_road, scene, reach, every=2):
    """(description for the circuit's json, new verge row, polygon of the lane) for one circuit; line = the OSM way in metres or None."""
    _, side, s0, s1, b0, b1, cap, basis = PITS[name]
    n = len(road)
    a, b = int(round(s0 / ds)), int(round(s1 / ds))
    ks = np.arange(a, b + 1)
    P, U = road[ks % n], side * left[ks % n]
    raw = _mapped(line, road, left, ds, side, a, b, cap) if line is not None else np.full(len(ks), np.nan)
    ok = ~np.isnan(raw)
    if not ok.any():
        raw[:] = cap
        ok[:] = True
    mid = np.interp(ks, ks[ok], raw[ok])
    # Room between the road and the nearest building, beside the boxes.
    face = np.full(len(ks), 60.0)
    for j in range(len(ks)):
        for o in np.arange(half_road + 6.0, 46.0, 0.5):
            if scene._at(scene.built, P[j] + U[j] * o):
                face[j] = o
                break
    face = median_filter(face, 15, mode="nearest")               # huts in the way are left out
    box = (ks * ds >= b0) & (ks * ds <= b1)
    near = float(face[box].min())
    inner = half_road + WALL_GAP
    half = float(np.clip((near - 0.8 - inner - 3.4) / 2, 2.6, 4.0)) if near < 40 else 3.8
    need = inner + half
    room = near - 0.8 - 3.0 - half if near < 40 else cap          # leave the working lane between the lane and the doors
    mid = np.where(mid > need * 0.7, np.clip(mid, need, max(need, min(room, cap))), mid)
    mid = gaussian_filter1d(mid, 6.0, mode="nearest")
    # In and out: a smooth ramp from the middle of the road, at most 1 in 5.
    steep = (ks - a) * ds / 5.0, (b - ks) * ds / 5.0
    for r in steep:
        f = np.clip(r / np.maximum(mid, 1.0) / 1.2, 0, 1)
        mid = mid * f * f * (3 - 2 * f)
    outer = mid + half
    work = np.where((ks * ds > b0 - 14) & (ks * ds < b1 + 14), 1.0, 0.0)
    work = gaussian_filter1d(work, 3.0)
    wide = np.where(face < mid + half + 14.0, face - 0.8, mid + half + 6.0)
    wide = minimum_filter1d(wide, 9)                              # a straight front, not a comb
    outer = outer + work * np.maximum(wide - outer, 2.6)
    outer = np.minimum(gaussian_filter1d(outer, 2.5, mode="nearest"), np.maximum(minimum_filter1d(face, 5) - 0.8, mid + half + 0.4))
    # The barrier runs outside the lane; never further in than it did where the lane is still narrow.
    row = list(reach)
    m = len(row)
    for j, k in enumerate(ks):
        if k % every == 0:
            i = (k % n) // every % m
            o = float(outer[j]) - half_road + 0.5
            end = min(j, len(ks) - 1 - j) * ds
            was = reach[(int(a if j < len(ks) / 2 else b) % n) // every % m]
            row[i] = round(max(o, min(was, was - (end - 6) / 3.0), 1.6), 1)
    poly = [tuple(p) for p in P + U * np.maximum(mid - half, 0)[:, None]] + [tuple(p) for p in (P + U * outer[:, None])[::-1]]
    apart = np.flatnonzero(mid - half - half_road >= WALL_GAP - 0.3)
    count = int((b1 - b0) / BOX_STEP)
    boxes = [round(b0 + BOX_STEP * (q + 0.5), 1) for q in range(count)]
    built = [int(face[int(round(q / ds)) - a] - outer[int(round(q / ds)) - a] < 2.5) for q in boxes]
    pit = {"side": side, "from_i": a, "mid_m": [round(float(v), 2) for v in mid], "outer_m": [round(float(v), 2) for v in outer],
           "half_width_m": round(half, 2), "wall_i": [int(apart[0]) + a, int(apart[-1]) + a], "boxes_s_m": boxes, "box_has_building": built,
           "limit_kph": LIMIT_KPH, "status": "ASSUMED widths, limit and boxes", "basis": basis}
    return pit, row, poly
