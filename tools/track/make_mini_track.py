"""Generate the mini test track centreline (track/geometry/mini_test_track.*).

A small, flat, made-up circuit for trying controls and cameras. It is NOT the
project's real circuit (MASTER_PROMPT §14) and none of its numbers are data.

Method: closed centripetal Catmull-Rom spline through hand-placed control
points, then resampled at equal arc length (DS metres). Output follows ADR-006:
  - CSV columns  s_m, x_m, y_m, z_m, width_left_m, width_right_m, bank_rad
    in the physics earth frame (ISO 8855: x forward/north, y left, z up).
  - JSON metadata: name, closed flag, length, sample spacing, sector starts.

Run:  python tools/track/make_mini_track.py
It prints length, minimum radius and the closest approach between separate
parts of the track, and refuses to write if the layout overlaps itself.
"""
from __future__ import annotations

import csv
import json
import math
from pathlib import Path

# Control points (x, y) [m], ISO earth frame, driven in this order.
# PLACEHOLDER layout: invented for testing, not a real circuit.
CONTROL_POINTS = [
    (0.0, 0.0), (75.0, 0.0), (150.0, 0.0),           # main straight
    (190.0, 12.0), (200.0, 45.0), (178.0, 68.0),      # T1-T2 left hairpin
    (135.0, 62.0),                                     # short straight back
    (100.0, 80.0), (65.0, 66.0), (30.0, 88.0),        # esses
    (-15.0, 108.0), (-60.0, 98.0),                    # long left sweeper
    (-82.0, 62.0), (-62.0, 30.0),                     # T8 right-left
    (-35.0, 6.0),                                      # final corner onto straight
]
HALF_WIDTH = 5.0       # [m] PLACEHOLDER: 10 m wide road
DS = 1.0               # [m] sample spacing along the centreline
SECTOR_FRACTIONS = (0.0, 1.0 / 3.0, 2.0 / 3.0)   # sector starts, fraction of lap

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "track" / "geometry"
NAME = "mini_test_track"


def catmull_rom(p0, p1, p2, p3, n):
    """Centripetal Catmull-Rom (alpha = 0.5) between p1 and p2, n points."""
    def tj(ti, a, b):
        return ti + math.dist(a, b) ** 0.5
    t0 = 0.0
    t1 = tj(t0, p0, p1)
    t2 = tj(t1, p1, p2)
    t3 = tj(t2, p2, p3)
    out = []
    for k in range(n):
        t = t1 + (t2 - t1) * k / n
        def lerp(a, b, ta, tb):
            return tuple((tb - t) / (tb - ta) * ai + (t - ta) / (tb - ta) * bi for ai, bi in zip(a, b))
        a1 = lerp(p0, p1, t0, t1)
        a2 = lerp(p1, p2, t1, t2)
        a3 = lerp(p2, p3, t2, t3)
        b1 = lerp(a1, a2, t0, t2)
        b2 = lerp(a2, a3, t1, t3)
        out.append(lerp(b1, b2, t1, t2))
    return out


def dense_loop(points, per_segment=400):
    n = len(points)
    dense = []
    for i in range(n):
        dense += catmull_rom(points[i - 1], points[i], points[(i + 1) % n], points[(i + 2) % n], per_segment)
    return dense


def resample(dense, ds):
    """Equal arc-length samples of the closed polyline `dense`."""
    cum = [0.0]
    pts = dense + [dense[0]]
    for a, b in zip(pts, pts[1:]):
        cum.append(cum[-1] + math.dist(a, b))
    length = cum[-1]
    n = int(round(length / ds))
    step = length / n
    out, j = [], 0
    for k in range(n):
        s = k * step
        while cum[j + 1] < s:
            j += 1
        f = (s - cum[j]) / (cum[j + 1] - cum[j])
        a, b = pts[j], pts[j + 1]
        out.append((s, a[0] + f * (b[0] - a[0]), a[1] + f * (b[1] - a[1])))
    return out, length


def min_radius(samples):
    best = math.inf
    n = len(samples)
    for i in range(n):
        a, b, c = samples[i - 1][1:], samples[i][1:], samples[(i + 1) % n][1:]
        ab, bc, ca = math.dist(a, b), math.dist(b, c), math.dist(c, a)
        cross = abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]))
        if cross > 1e-9:
            best = min(best, ab * bc * ca / (2.0 * cross))
    return best


def closest_separate_approach(samples, skip_m):
    """Smallest distance between samples more than skip_m apart along the track."""
    n = len(samples)
    length = n * (samples[1][0] - samples[0][0])
    best = math.inf
    for i in range(0, n, 2):
        for j in range(i + 1, n, 2):
            along = abs(samples[j][0] - samples[i][0])
            if min(along, length - along) > skip_m:
                best = min(best, math.dist(samples[i][1:], samples[j][1:]))
    return best


def main():
    samples, length = resample(dense_loop(CONTROL_POINTS), DS)
    r_min = min_radius(samples)
    gap = closest_separate_approach(samples, skip_m=60.0)
    print(f"length {length:.1f} m, samples {len(samples)}, min radius {r_min:.1f} m, "
          f"closest separate approach {gap:.1f} m")
    if gap < 2.0 * HALF_WIDTH + 10.0:
        raise SystemExit("Layout overlaps itself (or nearly): move control points.")
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    with open(OUT_DIR / f"{NAME}.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["s_m", "x_m", "y_m", "z_m", "width_left_m", "width_right_m", "bank_rad"])
        for s, x, y in samples:
            w.writerow([f"{s:.3f}", f"{x:.3f}", f"{y:.3f}", "0.000", HALF_WIDTH, HALF_WIDTH, "0.0"])
    meta = {
        "schema_version": 1,
        "name": "Mini test track",
        "_note": "PLACEHOLDER layout for control/camera testing, not the project circuit. "
                 "Generated by tools/track/make_mini_track.py; edit control points there, not this file.",
        "frame": "ISO 8855 earth frame: x forward, y left, z up; metres",
        "closed": True,
        "length_m": round(length, 3),
        "sample_spacing_m": round(length / len(samples), 6),
        "sector_start_s_m": [round(fr * length, 3) for fr in SECTOR_FRACTIONS],
        "start_finish_s_m": 0.0,
        "min_radius_m": round(r_min, 2),
    }
    (OUT_DIR / f"{NAME}.json").write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", OUT_DIR / f"{NAME}.csv", "and .json")


if __name__ == "__main__":
    main()
