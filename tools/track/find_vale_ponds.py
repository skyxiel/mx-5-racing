"""Finds natural hollows in Vale's ground where a pond can stand, and writes track/geometry/vale_ponds.json.

A hollow is ground that would hold rain (priority flood on the drive surface, every 3rd node). The pond is filled to at
most MAX_DEPTH_M and stays below the lip, so the water lies level and never runs over. Ponds keep SHORE_M away from
every road and building. Display only: the sim never reads this file. Same input, same output.

    python tools/track/find_vale_ponds.py
"""
import heapq
import json
import math
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
WORLD = ROOT / "track/geometry/vale_pg_v1.json"
OUT = ROOT / "track/geometry/vale_ponds.json"
STEP = 3                 # nodes between samples
MAX_DEPTH_M = 0.7        # shallow: the car can drive in, and the sim does not know about water (KL-083)
BELOW_LIP_M = 0.06
AREA_M2 = (220.0, 9000.0)
SHORE_M = 9.0            # clear ground between water and any road or building
SEEN_FROM_M = 140.0      # a road within this distance, or nobody sees the pond
APART_M = 110.0
COUNT = 14
GRASS = 1


def flood(a: np.ndarray) -> np.ndarray:
    """Water level everywhere if it rained for ever and the edge of the map drained."""
    n, m = a.shape
    level, seen, queue = a.copy(), np.zeros(a.shape, bool), []
    for i in range(n):
        for j in (0, m - 1) if 0 < i < n - 1 else range(m):
            seen[i, j] = True
            queue.append((a[i, j], i, j))
    heapq.heapify(queue)
    while queue:
        z, i, j = heapq.heappop(queue)
        for u, v in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
            if 0 <= u < n and 0 <= v < m and not seen[u, v]:
                seen[u, v] = True
                level[u, v] = max(z, a[u, v])
                heapq.heappush(queue, (level[u, v], u, v))
    return level


def basin(a: np.ndarray, start: tuple[int, int], level: float) -> np.ndarray:
    """Samples under water when the hollow round `start` is filled to `level`."""
    todo, seen = [start], {start}
    while todo:
        i, j = todo.pop()
        for q in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
            if q not in seen and 0 <= q[0] < a.shape[0] and 0 <= q[1] < a.shape[1] and a[q] < level:
                seen.add(q)
                todo.append(q)
    return np.array(sorted(seen))


def main() -> None:
    world = json.loads(WORLD.read_text(encoding="utf-8"))
    ground_path = ROOT / world["ground"]
    g = json.loads(ground_path.read_text(encoding="utf-8"))
    shape = (g["ny"], g["nx"])
    step_m = STEP * g["cell_m"]
    heights = np.fromfile(ground_path.parent / g["heights_file"], "<f4").reshape(shape)[::STEP, ::STEP].astype(float)
    surface = np.fromfile(ground_path.parent / g["surface_file"], "u1").reshape(shape)
    hard = np.argwhere(surface != GRASS)[::3] * g["cell_m"]
    lip = flood(heights)
    depth = lip - heights
    ponds, done = [], np.zeros(heights.shape, bool)
    for flat in np.argsort(-depth, axis=None, kind="stable"):
        start = tuple(int(k) for k in np.unravel_index(flat, depth.shape))
        if depth[start] < 0.3:
            break
        if done[start]:
            continue
        whole = basin(heights, start, lip[start])
        done[whole[:, 0], whole[:, 1]] = True
        # The lowest point of the hollow, and the highest level that keeps the pond shallow and small.
        low = tuple(int(k) for k in whole[np.argmin(heights[whole[:, 0], whole[:, 1]])])
        level = min(lip[start] - BELOW_LIP_M, heights[low] + MAX_DEPTH_M)
        wet = basin(heights, low, level)
        while len(wet) * step_m**2 > AREA_M2[1]:
            level -= 0.05
            wet = basin(heights, low, level)
        area = len(wet) * step_m**2
        if area < AREA_M2[0]:
            continue
        shore = wet[:: max(1, len(wet) // 400)] * step_m
        near = min(float(np.min(np.hypot(*(hard - q).T))) for q in shore)
        if not SHORE_M + step_m <= near <= SEEN_FROM_M:
            continue
        xy = np.array([g["x0_m"], g["y0_m"]]) + wet[:, ::-1] * step_m
        if any(np.min(np.hypot(*(xy - b["centre_xy"]).T)) < SHORE_M + 0.5 * math.hypot(b["length_m"], b["width_m"]) for b in world["buildings"]):
            continue
        if np.min(np.hypot(*(xy - world["garage"]["centre_xy"]).T)) < 80.0:
            continue
        ponds.append({"xy": [g["x0_m"] + low[1] * step_m, g["y0_m"] + low[0] * step_m], "level_m": round(float(level), 2),
                      "area_m2": round(area), "depth_m": round(float(level - heights[low]), 2), "road_m": round(near)})
    ponds.sort(key=lambda p: (-p["area_m2"], p["xy"]))
    chosen = []
    for p in ponds:
        if len(chosen) < COUNT and all(math.dist(p["xy"], q["xy"]) > APART_M for q in chosen):
            chosen.append(p)
    OUT.write_text(json.dumps({
        "_note": "Made by tools/track/find_vale_ponds.py: ponds in natural hollows of the Vale ground. Display only. xy = lowest point (ISO metres), level_m = water height in the ground file's z. Where water stands is ASSUMED, not surveyed.",
        "ground": world["ground"], "ponds": chosen}, indent=1) + "\n", encoding="utf-8", newline="\n")
    for p in chosen:
        print(p)


if __name__ == "__main__":
    main()
