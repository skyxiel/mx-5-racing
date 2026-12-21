"""Ground heightfield around a track, blended to the road (PROJECT_BRIEF: no gaps or steps; road wins).

Input
  track/geometry/<name>.csv/.json               road data file (ISO earth frame, origin on S/F)
  track/source/terrain/ea_dtm_1m_custom_circuit.tif   Environment Agency LIDAR DTM, 1 m, EPSG:27700 (OGL v3.0)
Output
  track/terrain/<name>_ground.f32   float32 little-endian heights, row-major [iy][ix] (ix along +x east, iy along +y north)
  track/terrain/<name>_ground.json  header: grid origin/size/cell, height datum, attribution, build parameters

Heights are in the track frame (z relative to the JSON's origin_height_od_m). Rules, with d = distance outside the road
edge on the nearest road section and h_r = road cross-section height extended sideways (as the sim does, KL-025):
  d <= 0             ground = h_r - SINK            (under the road mesh, never above the road)
  0 < d <= SHOULDER  ground = h_r - SINK*(1 - d/SINK_FADE)+ ... -> reaches h_r at d = SINK_FADE, then h_r (road wins)
  SHOULDER < d       ground = h_r + smoothstep((d - SHOULDER)/B) * (dtm - h_r)
B is BLEND_M, reduced near other track sections to half the gap so two sections' blends never overlap (no ridge/step
where the nearest section changes). The centre line uses the same periodic cubic splines as the sim (sim/Road).

Usage: python tools/track/build_terrain.py [track_name]   (default custom_circuit_v1)
"""
import json
import sys
from pathlib import Path

import numpy as np
import tifffile
from scipy.interpolate import CubicSpline
from scipy.ndimage import map_coordinates
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[2]
DTM = ROOT / "track/source/terrain/ea_dtm_1m_custom_circuit.tif"
DTM_ORIGIN_E, DTM_ORIGIN_N, DTM_PX_M = 499100.0, 239400.0, 1.0  # GeoTIFF tags (same as build_custom_circuit.py)

CELL_M = 2.0        # ground grid spacing (DTM is 1 m; block-averaged to 2 m)
MARGIN_M = 150.0    # ground beyond the track bounding box
SHOULDER_M = 2.0    # road wins out to road edge + this
SINK_M = 0.05       # ground under the road surface sits this far below it (hidden under the road mesh)
SINK_FADE_M = 1.0   # ... and rises to the road height by this distance outside the edge
BLEND_M = 25.0      # blend width from road cross-section to the DTM
DENSE_M = 0.25      # centre-line resampling for the nearest-point search


def periodic(s, v, length):
    return CubicSpline(np.r_[s, length], np.r_[v, v[0]], bc_type="periodic")


def main(name="custom_circuit_v1"):
    csv = ROOT / f"track/geometry/{name}.csv"
    meta = json.loads(csv.with_suffix(".json").read_text())
    d = np.genfromtxt(csv, delimiter=",", names=True)
    L = meta["length_m"]
    s = d["s_m"]
    X, Y, Z = periodic(s, d["x_m"], L), periodic(s, d["y_m"], L), periodic(s, d["z_m"], L)
    TB = periodic(s, np.tan(d["bank_rad"]), L)
    wl, wr = d["width_left_m"], d["width_right_m"]

    # Dense centre line.
    sd = np.arange(0.0, L, DENSE_M)
    px, py = X(sd), Y(sd)
    tx, ty = X(sd, 1), Y(sd, 1)
    tn = np.hypot(tx, ty)
    tx, ty = tx / tn, ty / tn
    wld = np.interp(sd, np.r_[s, L], np.r_[wl, wl[0]])
    wrd = np.interp(sd, np.r_[s, L], np.r_[wr, wr[0]])

    # Gap to the nearest OTHER section (|ds| > 40 m) at each dense point -> local blend width.
    tree = cKDTree(np.c_[px, py])
    sep = np.full(sd.size, np.inf)
    coarse = slice(None, None, 8)  # every 2 m is enough for the gap
    for i in np.arange(sd.size)[coarse]:
        jj = np.asarray(tree.query_ball_point([px[i], py[i]], 2 * (BLEND_M + SHOULDER_M + 6.0)))
        ds = np.abs(sd[i] - sd[jj])
        jj = jj[np.minimum(ds, L - ds) > 40.0]
        if jj.size:
            sep[i] = np.hypot(px[i] - px[jj], py[i] - py[jj]).min()
    idx = np.arange(sd.size)
    have = idx[coarse]
    sep = np.interp(idx, have, np.minimum(sep[coarse], 1e6), period=sd.size)
    half_w = np.maximum(wld, wrd)
    blend = np.clip(0.5 * sep - half_w - SHOULDER_M - 0.5, 1.0, BLEND_M)

    # Grid.
    x0 = np.floor((px.min() - MARGIN_M) / CELL_M) * CELL_M
    y0 = np.floor((py.min() - MARGIN_M) / CELL_M) * CELL_M
    nx = int(np.ceil((px.max() + MARGIN_M - x0) / CELL_M)) + 1
    ny = int(np.ceil((py.max() + MARGIN_M - y0) / CELL_M)) + 1
    gx, gy = np.meshgrid(x0 + CELL_M * np.arange(nx), y0 + CELL_M * np.arange(ny))
    qx, qy = gx.ravel(), gy.ravel()

    # DTM (block mean to 2 m, then bilinear), in the track frame.
    dtm = tifffile.imread(DTM).astype(np.float64)
    dtm[~np.isfinite(dtm) | (dtm < -1e3)] = np.nan
    if np.isnan(dtm).any():
        raise SystemExit("DTM has no-data cells; fill them before building the ground")
    k = int(round(CELL_M / DTM_PX_M))
    hh, ww = (dtm.shape[0] // k) * k, (dtm.shape[1] // k) * k
    dtm2 = dtm[:hh, :ww].reshape(hh // k, k, ww // k, k).mean(axis=(1, 3))
    e_abs = qx + meta["origin_bng_easting_m"]
    n_abs = qy + meta["origin_bng_northing_m"]
    col = (e_abs - DTM_ORIGIN_E) / (DTM_PX_M * k) - 0.5
    row = (DTM_ORIGIN_N - n_abs) / (DTM_PX_M * k) - 0.5
    hd = map_coordinates(dtm2, [row, col], order=1, mode="nearest") - meta["origin_height_od_m"]

    # Nearest road section: refine the station on the dense segment, then the exact cross-section height.
    _, j = tree.query(np.c_[qx, qy])
    sq = sd[j] + (qx - px[j]) * tx[j] + (qy - py[j]) * ty[j]
    sq = np.mod(sq, L)
    cx, cy = X(sq), Y(sq)
    ux, uy = X(sq, 1), Y(sq, 1)
    un = np.hypot(ux, uy)
    e = (qx - cx) * (-uy / un) + (qy - cy) * (ux / un)
    hr = Z(sq) + e * TB(sq)
    edge = np.where(e >= 0, np.interp(sq, sd, wld), np.interp(sq, sd, wrd))
    dout = np.abs(e) - edge
    b = blend[j]

    t = np.clip((dout - SHOULDER_M) / b, 0.0, 1.0)
    t = t * t * (3 - 2 * t)
    ground = hr + t * (hd - hr)
    sink = SINK_M * np.clip(1.0 - dout / SINK_FADE_M, 0.0, 1.0)
    ground = np.where(dout <= SHOULDER_M, hr - sink, ground)
    ground = ground.reshape(ny, nx)

    out = ROOT / "track/terrain"
    out.mkdir(exist_ok=True)
    ground.astype("<f4").tofile(out / f"{name}_ground.f32")
    road_mask = (dout <= 0).reshape(ny, nx)
    header = {
        "schema_version": 1,
        "_note": f"Generated by tools/track/build_terrain.py from {csv.name} and the EA DTM; edit the tool, not this file.",
        "attribution": meta.get("attribution", ""),
        "frame": meta["frame"],
        "track": f"track/geometry/{name}.csv",
        "heights_file": f"{name}_ground.f32",
        "format": "float32 little-endian, row-major [iy][ix]; node (ix, iy) at (x0 + ix*cell, y0 + iy*cell); z relative to origin_height_od_m",
        "origin_height_od_m": meta["origin_height_od_m"],
        "x0_m": float(x0), "y0_m": float(y0), "cell_m": CELL_M, "nx": nx, "ny": ny,
        "params": {"shoulder_m": SHOULDER_M, "sink_m": SINK_M, "sink_fade_m": SINK_FADE_M, "blend_m": BLEND_M,
                   "blend_reduced_near_other_sections": True, "dtm_block_mean": k},
        "stats": {
            "height_min_m": round(float(ground.min()), 3), "height_max_m": round(float(ground.max()), 3),
            "max_ground_above_road_within_shoulder_m": round(float(np.max((ground.ravel() - hr)[dout <= SHOULDER_M])), 6),
            "road_nodes": int(road_mask.sum()),
            "max_abs_dtm_minus_road_on_road_m": round(float(np.max(np.abs((hd - hr)[dout <= 0]))), 2),
            "min_blend_width_m": round(float(blend.min()), 2),
        },
    }
    (out / f"{name}_ground.json").write_text(json.dumps(header, indent=2) + "\n")
    print(f"{nx} x {ny} nodes at {CELL_M} m -> {out / (name + '_ground.f32')}")
    print(json.dumps(header["stats"]))


if __name__ == "__main__":
    main(*sys.argv[1:])
