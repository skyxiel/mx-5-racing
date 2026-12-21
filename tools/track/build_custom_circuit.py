"""Build the road data file for the owner's custom circuit (v1).

Inputs
  track/source/custom_circuit_v1_trace.csv   centre line traced from the owner's
      racetrackdesigner.com map (tools/track/trace_track_image.py), British
      National Grid metres.
  track/source/terrain/ea_dtm_1m_custom_circuit.tif   Environment Agency LIDAR
      Composite DTM 1 m (bare earth), EPSG:27700, north-up, 1 m pixels.
      Contains Environment Agency information © Environment Agency copyright
      and/or database right 2026. Open Government Licence v3.0.

Steps
  1. reverse the trace so the lap runs start -> T1 -> ... -> T50 (owner's numbering);
  2. resample evenly, smooth the plan shape (periodic Gaussian, sigma PLAN_SIGMA_M)
     to remove pixel stair-steps, resample at SPACING_M;
  3. sample ground height on the centre line (bilinear), smooth it along the
     lap (sigma Z_SIGMA_M), then limit the gradient to MAX_GRADE by cut and
     fill (owner's choice 2026-12-18: ease the real 25% slopes to 15%);
  4. write CSV in the track format used by track/geometry/*.csv
     (s, x, y, z, width_left, width_right, bank) and a JSON description.

Frame: ISO 8855 earth frame as for the mini track: x east, y north, z up,
metres, origin on the start/finish line; z = 0 at the start line, and the
Ordnance Datum height of that origin is stored in the JSON.
"""
import json
import sys
from pathlib import Path

import numpy as np
import tifffile
from scipy.ndimage import gaussian_filter1d, map_coordinates

ROOT = Path(__file__).resolve().parents[2]
TRACE = ROOT / "track/source/custom_circuit_v1_trace.csv"
DTM = ROOT / "track/source/terrain/ea_dtm_1m_custom_circuit.tif"
OUT_CSV = ROOT / "track/geometry/custom_circuit_v1.csv"
OUT_JSON = ROOT / "track/geometry/custom_circuit_v1.json"

DTM_ORIGIN_E, DTM_ORIGIN_N, DTM_PX_M = 499100.0, 239400.0, 1.0  # from the GeoTIFF tags

SPACING_M = 2.0          # output sample spacing
PLAN_SIGMA_M = 4.0       # ASSUMED: removes ±1 px (1.2 m) trace noise, keeps 30 m hairpins
Z_SIGMA_M = 15.0         # ASSUMED: road profile smoother than raw ground (cut and fill)
MAX_GRADE = 0.15         # owner's choice: real slopes reach 25%, eased to 15% by cut and fill
VCURVE_SIGMA_M = 10.0    # ASSUMED: rounds the crests/dips the grade limit leaves
WIDTH_M = 10.0           # ASSUMED: not given by the design; typical club/national circuit width
DESIGN_LENGTH_M = 5360.0  # racetrackdesigner.com label "5.36 km"


def resample_closed(p, spacing):
    closed = np.vstack([p, p[:1]])
    seg = np.hypot(*np.diff(closed, axis=0).T)
    s = np.concatenate([[0.0], np.cumsum(seg)])
    n = int(round(s[-1] / spacing))
    t = np.linspace(0.0, s[-1], n, endpoint=False)
    return np.column_stack([np.interp(t, s, closed[:, k]) for k in range(p.shape[1])]), s[-1]


def curvature(xy, ds):
    d1 = (np.roll(xy, -1, 0) - np.roll(xy, 1, 0)) / (2 * ds)
    d2 = (np.roll(xy, -1, 0) - 2 * xy + np.roll(xy, 1, 0)) / ds ** 2
    return (d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / np.hypot(d1[:, 0], d1[:, 1]) ** 3


def limit_grade(z, ds, max_grade):
    """Road profile within the gradient limit that stays as close to the ground as it can.

    For a slope limit L, the highest profile that never rises above z is
    low(s) = min_t [z(t) + L*|s - t|] (all cut) and the lowest that never dips
    below z is high(s) = max_t [z(t) - L*|s - t|] (all fill). Both have slopes
    within L, and so does their average, which splits each change into half
    cut and half fill. |s - t| is measured round the closed lap.
    """
    n = len(z)
    i = np.arange(n)
    gap = np.abs(i[:, None] - i[None, :])
    dist = np.minimum(gap, n - gap) * ds
    low = np.min(z[None, :] + max_grade * dist, axis=1)
    high = np.max(z[None, :] - max_grade * dist, axis=1)
    return 0.5 * (low + high)


def main():
    tr = np.loadtxt(TRACE, delimiter=",", skiprows=1)
    en = tr[:, 4:6]
    en = np.vstack([en[:1], en[1:][::-1]])  # same start point, reversed direction

    # 1 m resample, smooth plan shape, then final spacing.
    p1, _ = resample_closed(en, 1.0)
    p1 = gaussian_filter1d(p1, PLAN_SIGMA_M / 1.0, axis=0, mode="wrap")
    p, length = resample_closed(p1, SPACING_M)
    ds = length / len(p)

    dtm = tifffile.imread(DTM).astype(np.float64)
    col = (p[:, 0] - DTM_ORIGIN_E) / DTM_PX_M - 0.5
    row = (DTM_ORIGIN_N - p[:, 1]) / DTM_PX_M - 0.5
    ground = map_coordinates(dtm, [row, col], order=1, mode="nearest")
    z_smooth = gaussian_filter1d(ground, Z_SIGMA_M / ds, mode="wrap")
    # A Gaussian is an average of shifted copies, so it keeps the slope limit.
    z_od = gaussian_filter1d(limit_grade(z_smooth, ds, MAX_GRADE), VCURVE_SIGMA_M / ds, mode="wrap")

    e0, n0, z0 = p[0, 0], p[0, 1], z_od[0]
    x, y, z = p[:, 0] - e0, p[:, 1] - n0, z_od - z0
    s = np.arange(len(p)) * ds

    k = curvature(np.column_stack([x, y]), ds)
    r_min = 1.0 / np.max(np.abs(k))
    grade = np.gradient(z_od, ds)
    cut_fill = z_od - ground

    with open(OUT_CSV, "w", newline="") as f:
        f.write("s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad\n")
        for i in range(len(p)):
            f.write(f"{s[i]:.3f},{x[i]:.3f},{y[i]:.3f},{z[i]:.3f},{WIDTH_M / 2:.1f},{WIDTH_M / 2:.1f},0.0\n")

    # Sector splits at equal thirds until the owner picks sector points.
    meta = {
        "schema_version": 1,
        "name": "Custom circuit v1",
        "_note": ("Owner's design (racetrackdesigner.com, 5.36 km, 50 turns), traced from the map image and "
                  "draped on Environment Agency 1 m LIDAR DTM. Generated by tools/track/build_custom_circuit.py; "
                  "edit that, not this file. Width and bank are ASSUMED (not in the design). Gradient eased to 15% max by cut and fill (owner's choice)."),
        "attribution": ("Contains Environment Agency information © Environment Agency copyright and/or "
                        "database right 2026. Open Government Licence v3.0."),
        "frame": "ISO 8855 earth frame: x east, y north, z up; metres; origin on the start/finish line",
        "origin_bng_easting_m": round(float(e0), 2),
        "origin_bng_northing_m": round(float(n0), 2),
        "origin_height_od_m": round(float(z0), 2),
        "closed": True,
        "length_m": round(float(length), 3),
        "design_length_m": DESIGN_LENGTH_M,
        "sample_spacing_m": round(float(ds), 6),
        "sector_start_s_m": [0.0, round(float(length / 3), 3), round(float(2 * length / 3), 3)],
        "start_finish_s_m": 0.0,
        "min_radius_m": round(float(r_min), 2),
        "width_m": WIDTH_M,
        "width_status": "ASSUMED",
        "bank_status": "ASSUMED (flat, 0 rad)",
        "height_range_m": round(float(z_od.max() - z_od.min()), 2),
        "max_grade_pct": round(float(np.max(np.abs(grade)) * 100), 2),
        "max_grade_limit_pct": MAX_GRADE * 100,
        "raw_ground_max_grade_pct": round(float(np.max(np.abs(np.gradient(z_smooth, ds))) * 100), 2),
        "max_cut_fill_m": round(float(np.max(np.abs(cut_fill))), 2),
    }
    OUT_JSON.write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")

    print(f"length {length:.0f} m (design {DESIGN_LENGTH_M:.0f} m, {100 * (length / DESIGN_LENGTH_M - 1):+.1f}%)")
    print(f"samples {len(p)} at {ds:.3f} m; min radius {r_min:.1f} m")
    print(f"height {z_od.min():.1f}-{z_od.max():.1f} m OD (range {meta['height_range_m']} m); "
          f"max grade {meta['max_grade_pct']}% (ground {meta['raw_ground_max_grade_pct']}%); "
          f"max cut/fill {meta['max_cut_fill_m']} m")
    print(f"start at E {e0:.1f} N {n0:.1f}, {z0:.1f} m OD")
    print(f"wrote {OUT_CSV.relative_to(ROOT)} and {OUT_JSON.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
