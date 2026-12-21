"""Trace a circuit's centre line from a racetrackdesigner.com map image.

The owner designed the circuit on racetrackdesigner.com, which has no export,
so the centre line is recovered from the map picture:
  1. mask the orange track band, close small gaps (labels, start line);
  2. thin it to a 1-pixel skeleton and prune spurs, leaving the loop;
  3. walk the loop in order from the start/finish line;
  4. pixels -> WGS84 from the map's own lat/lon tick marks (linear over ~1.5 km);
  5. WGS84 -> British National Grid (EPSG:27700), metres.

Accuracy: about 1.22 m per pixel and a ~6 px orange core, so expect ±2-3 m
on position. Shape is smoothed later (build_custom_circuit.py).

Usage: python -I tools/track/trace_track_image.py IMAGE OUT_CSV
"""
import sys

import numpy as np
from PIL import Image
from pyproj import Transformer
from scipy import ndimage
from skimage.draw import line
from skimage.morphology import skeletonize, disk, closing

# Tick marks measured on custom_circuit_v1.webp (pixel -> degrees).
# Longitude ticks at x = 244.5 (-0°33'30"), 1412 (-0°32'15"): 5 intervals of 15".
LON_PX = (244.5, 1412.0)
LON_DEG = (-(33 * 60 + 30) / 3600.0, -(32 * 60 + 15) / 3600.0)
# Latitude ticks at y = 279.5 (52°02'30"), 659.5 (52°02'15").
LAT_PX = (279.5, 659.5)
LAT_DEG = (52 + (2 * 60 + 30) / 3600.0, 52 + (2 * 60 + 15) / 3600.0)
# Start/finish line drawn across the track near this pixel (black bar).
START_PX = (484.0, 815.0)
# Map frame (inside the border), to ignore legend and labels outside it.
FRAME = (92, 92, 1605, 948)  # x0, y0, x1, y1


def px_to_lonlat(x, y):
    lon = LON_DEG[0] + (x - LON_PX[0]) * (LON_DEG[1] - LON_DEG[0]) / (LON_PX[1] - LON_PX[0])
    lat = LAT_DEG[0] + (y - LAT_PX[0]) * (LAT_DEG[1] - LAT_DEG[0]) / (LAT_PX[1] - LAT_PX[0])
    return lon, lat


def orange_mask(rgb):
    r, g, b = rgb[..., 0].astype(int), rgb[..., 1].astype(int), rgb[..., 2].astype(int)
    m = (r > 195) & (g > 140) & (g < 215) & (b < 130) & (r - b > 90)
    x0, y0, x1, y1 = FRAME
    keep = np.zeros_like(m)
    keep[y0:y1, x0:x1] = True
    return m & keep


def neighbours(p, skel):
    y, x = p
    out = []
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if (dy or dx) and skel[y + dy, x + dx]:
                out.append((y + dy, x + dx))
    return out


def bridge_gaps(skel, max_gap_px=25):
    """Join skeleton end points that are close together.

    Corner labels drawn over the track (e.g. "T50") cut the orange band;
    each cut leaves two end points a few pixels apart.
    """
    skel = skel.copy()
    n = ndimage.convolve(skel.astype(int), np.ones((3, 3), int), mode="constant") - skel
    ends = [tuple(p) for p in np.argwhere(skel & (n == 1))]
    used = set()
    for i, a in enumerate(ends):
        if a in used:
            continue
        best = min((e for e in ends[i + 1:] if e not in used),
                   key=lambda e: np.hypot(e[0] - a[0], e[1] - a[1]), default=None)
        if best is not None and np.hypot(best[0] - a[0], best[1] - a[1]) <= max_gap_px:
            rr, cc = line(a[0], a[1], best[0], best[1])
            skel[rr, cc] = True
            used.update((a, best))
            print(f"bridged gap {a[::-1]} -> {best[::-1]} (x, y px)")
    return skel


def prune_spurs(skel):
    skel = skel.copy()
    kernel = np.ones((3, 3), int)
    while True:
        n = ndimage.convolve(skel.astype(int), kernel, mode="constant") - skel
        ends = skel & (n <= 1)
        if not ends.any():
            return skel
        skel[ends] = False


def walk_loop(skel, start_yx):
    pts = np.argwhere(skel)
    d = np.hypot(pts[:, 0] - start_yx[0], pts[:, 1] - start_yx[1])
    cur = tuple(pts[np.argmin(d)])
    path, seen = [cur], {cur}
    prev_dir = None
    while True:
        cand = [q for q in neighbours(cur, skel) if q not in seen]
        if not cand:
            break
        if prev_dir is not None and len(cand) > 1:
            cand.sort(key=lambda q: -((q[0] - cur[0]) * prev_dir[0] + (q[1] - cur[1]) * prev_dir[1]))
        else:  # prefer 4-connected steps first, to avoid skipping corners
            cand.sort(key=lambda q: abs(q[0] - cur[0]) + abs(q[1] - cur[1]))
        nxt = cand[0]
        prev_dir = (nxt[0] - cur[0], nxt[1] - cur[1])
        path.append(nxt)
        seen.add(nxt)
        cur = nxt
    return np.array(path, float), len(pts)


def main(image_path, out_csv):
    rgb = np.array(Image.open(image_path).convert("RGB"))
    m = closing(orange_mask(rgb), disk(6))
    lab, n = ndimage.label(m)
    sizes = ndimage.sum(m, lab, range(1, n + 1))
    m = lab == (1 + int(np.argmax(sizes)))
    skel = prune_spurs(skeletonize(bridge_gaps(skeletonize(m))))
    path, n_skel = walk_loop(skel, (START_PX[1], START_PX[0]))
    closure_px = np.hypot(*(path[-1] - path[0]))
    print(f"components={n}, skeleton px={n_skel}, walked={len(path)}, loop gap={closure_px:.1f} px")
    if len(path) < 0.9 * n_skel or closure_px > 3:
        print("WARNING: walk did not cover the whole loop cleanly")

    to_bng = Transformer.from_crs("EPSG:4326", "EPSG:27700", always_xy=True)
    rows = []
    for y, x in path:
        lon, lat = px_to_lonlat(x, y)
        e, nn = to_bng.transform(lon, lat)
        rows.append((x, y, lon, lat, e, nn))
    arr = np.array(rows)
    seg = np.hypot(np.diff(arr[:, 4]), np.diff(arr[:, 5]))
    length = seg.sum() + np.hypot(arr[-1, 4] - arr[0, 4], arr[-1, 5] - arr[0, 5])
    print(f"traced length (raw, pixel-stepped) = {length:.0f} m")
    np.savetxt(out_csv, arr, delimiter=",", fmt="%.6f",
               header="px_x,px_y,lon_deg,lat_deg,easting_m,northing_m", comments="")
    print(f"wrote {out_csv}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
