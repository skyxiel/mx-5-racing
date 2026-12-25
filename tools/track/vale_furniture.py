"""Trackside furniture of the Vale map, placed from the road data: braking boards, stop lines and signs, tyre walls, gravel.

All distances and the speed estimate are ASSUMED (our own design); they only choose where things stand, not how the car drives.
"""
import numpy as np
from scipy.ndimage import distance_transform_edt, gaussian_filter1d
from scipy.spatial import cKDTree

A_LAT, A_BRAKE, A_ACC, V_MAX = 9.0, 9.0, 4.0, 60.0   # rough speed estimate [m/s2, m/s]
CORNER_K = 1 / 150.0            # tighter than 150 m radius counts as a corner [1/m]
BOARD_DROP = 7.0                # boards where the estimate slows by at least this [m/s]
BOARD_OFF, SIGN_OFF = 2.2, 1.3  # beyond the road edge [m]
GRAVEL_IN, GRAVEL_W = 3.0, 9.0  # gap from the road edge, full width [m]
WALL_OFF, WALL_GRAVEL_OFF = 7.0, 13.5
GRASS, GRAVEL = 1, 5


class Line:
    def __init__(self, xy, hw, closed, name, tt, oneway):
        s = np.r_[0, np.cumsum(np.hypot(*np.diff(xy, axis=0).T))]
        if closed:
            s = np.r_[s, s[-1] + np.hypot(*(xy[0] - xy[-1]))]
            xy = np.vstack([xy, xy[:1]])
        self.L, self.hw, self.closed, self.name, self.tt, self.oneway = s[-1], hw, closed, name, tt, oneway
        self.s = np.arange(0, self.L, 1.0)
        p = np.c_[np.interp(self.s, s, xy[:, 0]), np.interp(self.s, s, xy[:, 1])]
        mode = "wrap" if closed else "nearest"
        self.p = gaussian_filter1d(p, 2.0, axis=0, mode=mode)
        q = np.vstack([self.p[-1:], self.p, self.p[:1]]) if closed else np.vstack([2 * self.p[0] - self.p[1], self.p, 2 * self.p[-1] - self.p[-2]])
        t = q[2:] - q[:-2]
        self.t = t / np.hypot(*t.T)[:, None]
        self.n = np.c_[-self.t[:, 1], self.t[:, 0]]      # left
        h = np.unwrap(np.arctan2(self.t[:, 1], self.t[:, 0]))
        k = np.gradient(h)
        if closed:
            k[[0, -1]] = k[1], k[-2]
        self.k = gaussian_filter1d(k, 3.0, mode=mode)

    def reverse(self):
        return Line(self.p[::-1], self.hw, self.closed, self.name, self.tt, self.oneway)

    def corners(self):
        """[(start, apex, end, apex speed, fastest speed in the 150 m before, straight before)] in 1 m samples."""
        n = len(self.s)
        v = np.minimum(V_MAX, np.sqrt(A_LAT / np.maximum(np.abs(self.k), 1e-4)))
        for _ in range(2 if self.closed else 1):
            for i in range(0 if self.closed else 1, n):
                v[i] = min(v[i], np.sqrt(v[i - 1] ** 2 + 2 * A_ACC))
            for i in range(n - 1 if self.closed else n - 2, -1, -1):
                v[i] = min(v[i], np.sqrt(v[(i + 1) % n] ** 2 + 2 * A_BRAKE))
        on = np.abs(self.k) > CORNER_K
        out, i, last = [], 0, 0
        while i < n:
            if not on[i]:
                i += 1
                continue
            j = i
            while j + 1 < n and on[j + 1] and np.sign(self.k[j + 1]) == np.sign(self.k[i]):
                j += 1
            if j - i >= 8:
                a = i + int(np.argmax(np.abs(self.k[i:j + 1])))
                turn = i + int(np.argmax(np.abs(self.k[i:a + 1]) > 0.5 * abs(self.k[a])))
                out.append((turn, a, j, float(v[a]), float(v[max(0, turn - 150):turn + 1].max()), turn - last))
                last = j
            i = j + 1
        return out


def furniture(roads, junctions, tt, surf, x0, y0, buildings):
    """Returns the world-file entry; writes the gravel into `surf`."""
    free = distance_transform_edt(surf == GRASS)          # metres to the nearest road, pad or car park
    ny, nx = surf.shape

    def clear(p, m):
        ix, iy = int(round(p[0] - x0)), int(round(p[1] - y0))
        if not (0 <= ix < nx and 0 <= iy < ny) or free[iy, ix] < m:
            return False
        for b in buildings:
            d, u = p - np.array(b["centre_xy"]), np.array([np.cos(b["yaw_rad"]), np.sin(b["yaw_rad"])])
            if abs(d @ u) < b["length_m"] / 2 + 2 and abs(d[0] * -u[1] + d[1] * u[0]) < b["width_m"] / 2 + 2:
                return False
        return True

    def r2(p):
        return [round(float(p[0]), 2), round(float(p[1]), 2)]
    out = {"_note": "Placed by tools/track/vale_furniture.py; all distances ASSUMED.", "boards": [], "stops": [], "slow": [], "tyre_walls": [], "gravel": []}
    course = Line(tt["xy"], tt["hw"], True, "course", True, True)
    tt_tree = cKDTree(course.p)
    lines = [course]
    for r in roads:
        if r["kind"] == "bowl" or r["surface"] != "asphalt" or r["meta"]["group"] not in ("harrier", "hill", "merlin", "mile", "hush", "service") or r["s"][-1] < 150:
            continue
        lines.append(Line(r["xy"], r["hw"], False, r["id"], False, r["meta"]["oneway"]))

    # 1. Braking boards (both directions on two-way roads; the course only its own way), and SLOW on the road
    for ln in lines:
        for q in ([ln] if ln.oneway else [ln, ln.reverse()]):
            for turn, a, j, va, vin, straight in q.corners():
                if vin - va < BOARD_DROP or straight < 60:
                    continue
                if not q.tt and tt_tree.query(q.p[turn])[0] < q.hw + 6:
                    continue                               # the course has its own boards here
                side = -np.sign(q.k[a])                   # outside of the corner
                for dist in (100, 50):
                    if straight < dist + 10 or (turn < dist and not q.closed):
                        continue
                    i = turn - dist
                    for sd in (side, -side):
                        p = q.p[i] + q.n[i] * sd * (q.hw + BOARD_OFF)
                        if clear(p, 1.5) and all(np.hypot(*(p - np.array(b["xy"]))) > 12 for b in out["boards"]):
                            out["boards"].append({"text": str(dist), "xy": r2(p), "dir": r2(q.t[i] * 100), "for": q.name})
                            break
                    if dist == 100 and not q.tt:
                        off = 0.0 if q.oneway else q.hw / 2
                        out["slow"].append({"xy": r2(q.p[i] + q.n[i] * off), "dir": r2(q.t[i] * 100)})

    # 2. Stop lines and signs: roundabout entries, and the clearly narrower road at a side junction
    by_id = {r["id"]: r for r in roads}
    for jn in junctions:
        rs = [by_id[i] for i in jn["roads"] if i in by_id]
        rb = [r for r in rs if "Roundabout" in r["meta"]["name"]]
        if any(r["kind"] == "bowl" for r in rs):
            continue
        for r in rs:
            if r in rb or r["surface"] != "asphalt" or r["s"][-1] < 20:
                continue
            others = rb or [o for o in rs if o is not r]
            if not rb and (len(others) < 2 or r["hw"] > min(o["hw"] for o in others) - 0.45):
                continue
            for at_start, key in ((True, "start_junction"), (False, "end_junction")):
                if r["meta"][key] != jn["id"] or (r["meta"]["oneway"] and at_start):
                    continue
                q = Line(r["xy"][::-1] if at_start else r["xy"], r["hw"], False, r["id"], False, r["meta"]["oneway"])
                net = [o for o in roads if "Roundabout" in o["meta"]["name"]] if rb else others
                d = np.min([cKDTree(o["xy"]).query(q.p)[0] - o["hw"] for o in net], axis=0)
                ok = np.flatnonzero(d > 1.2)
                if not len(ok) or ok[-1] < 10 or len(d) - ok[-1] > 40 or tt_tree.query(q.p[ok[-1]])[0] < tt["hw"] + 1:
                    continue                               # no stop line across the time-trial course
                i = int(ok[-1])
                lo, hi = (-q.hw + 0.3, q.hw - 0.3) if q.oneway else (0.15, q.hw - 0.3)   # drive on the left
                sign = next((q.p[m] + q.n[m] * (q.hw + SIGN_OFF) for m in range(i, max(0, i - 15), -1)
                             if clear(q.p[m] + q.n[m] * (q.hw + SIGN_OFF), 0.9)), None)
                out["stops"].append({"a": r2(q.p[i] + q.n[i] * lo), "b": r2(q.p[i] + q.n[i] * hi), "dir": r2(q.t[i] * 100),
                                     "sign": None if sign is None else r2(sign), "roundabout": bool(rb), "road": r["id"]})

    # 3./4. Gravel outside the fastest corners, tyre walls outside the hardest-braking ones (behind the gravel where both)
    cand = [(q, c) for q in lines for c in q.corners() if q.tt or tt_tree.query(q.p[c[1]])[0] > q.hw + 25]

    def strip(q, c, off, before, after):
        i = np.arange(c[0] - before, c[2] + after)
        i = i % len(q.p) if q.closed else i[(i >= 0) & (i < len(q.p))]
        return i, q.p[i] - q.n[i] * np.sign(q.k[c[1]]) * off
    placed = []
    trapped = set()
    for q, c in sorted(cand, key=lambda x: -x[1][3] - 0.3 * x[1][4]):
        if len(out["gravel"]) >= 10 or c[3] < 17 or c[2] - c[0] < 15 or abs(q.k[c[1]]) < 1 / 130:
            continue
        i, p = strip(q, c, q.hw + GRAVEL_IN + GRAVEL_W / 2, 5, 25)
        w = GRAVEL_W * np.clip(np.minimum(np.arange(len(i)) + 1, len(i) - np.arange(len(i))) / 12.0, 0.1, 1.0)
        ok = np.array([clear(m, w0 / 2 + 1.5) for m, w0 in zip(p, w)])
        if ok.sum() < 25 or any(np.hypot(*(p[len(p) // 2] - m)) < 120 for m in placed):
            continue
        e = np.flatnonzero(np.diff(np.r_[0, ok.astype(int), 0]))
        a, b = max(zip(e[::2], e[1::2]), key=lambda z: z[1] - z[0])
        if b - a < 25:
            continue
        p = p[a:b]
        w = GRAVEL_W * np.clip(np.minimum(np.arange(b - a) + 1, b - a - np.arange(b - a)) / 12.0, 0.1, 1.0)
        placed.append(p[len(p) // 2])
        trapped.add((q.name, c[1]))
        gx, gy = np.meshgrid(np.arange(np.floor(p[:, 0].min()) - 6, p[:, 0].max() + 7), np.arange(np.floor(p[:, 1].min()) - 6, p[:, 1].max() + 7))
        d, k = cKDTree(p).query(np.c_[gx.ravel(), gy.ravel()])
        m = d <= w[k] / 2
        ix, iy = (gx.ravel()[m] - x0).astype(int), (gy.ravel()[m] - y0).astype(int)
        g = surf[iy, ix] == GRASS
        surf[iy[g], ix[g]] = GRAVEL
        out["gravel"].append({"pts": [r2(z) for z in p[::2]], "half_width": [round(float(z) / 2, 2) for z in w[::2]], "for": q.name})
    walls = []
    for q, c in sorted(cand, key=lambda x: -(x[1][4] - x[1][3]) - (4 if x[0].tt else 0)):
        if len(out["tyre_walls"]) >= 9 or c[4] - c[3] < 6:
            continue
        i, p = strip(q, c, q.hw + (WALL_GRAVEL_OFF if (q.name, c[1]) in trapped else WALL_OFF), 0, 12)
        if len(p) < 12 or any(np.hypot(*(p[len(p) // 2] - m)) < 90 for m in walls):
            continue
        s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
        u = np.arange(0, s[-1], 0.72)
        z = np.c_[np.interp(u, s, p[:, 0]), np.interp(u, s, p[:, 1])]
        z = [m for m in z if clear(m, 3.0) and surf[int(round(m[1] - y0)), int(round(m[0] - x0))] == GRASS][:70]
        if len(z) >= 20:
            walls.append(p[len(p) // 2])
            out["tyre_walls"].append({"stacks": [r2(m) for m in z], "for": q.name})
    print("furniture:", {k: len(v) for k, v in out.items() if k != "_note"}, "roundabout stops", sum(x["roundabout"] for x in out["stops"]))
    return out
