#!/usr/bin/env python3
"""Vale rally stages: each joins existing roads or trails of the Vale map into one timed course (ADR-051, ADR-063).

No new road is made: every centreline point comes from track/geometry/vale_pg_v1_roads.csv; only the corners where one
trail meets the next are rounded. Writes the course (same CSV columns as the time-trial course) and a JSON with the
splits, the finish, the pace notes, the arrow boards and the side trails to tape off.

Usage: python3 tools/track/build_vale_rally.py
"""
import csv
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WORLD = ROOT / "track/geometry/vale_pg_v1.json"

# Trails in driving order; "-" = against the direction of the road file. skip = [m] of the first trail left out before the start.
FIRST = "R113- R118+ R110+ R111+ R124+ R125+ R126+ R115+ R117+ R129+ R130+ R102- R103+ R105+ R098- L001+ R086+ R087+ R088+ R089+ R097- R096- R092+ R093+"
STAGES = {
    "vale_rally_v1": {"name": "Vale rally stage", "surface": "dirt", "route": FIRST, "skip": 135.0},   # skipped: a 30 % climb, too steep for a standing start
    "vale_rally_back_v1": {"name": "Vale rally stage, other way round", "surface": "dirt", "skip": 0.0,
                           "route": " ".join(r[:-1] + ("-" if r[-1] == "+" else "+") for r in reversed(FIRST.split()))},
    "vale_rally_sprint_v1": {"name": "Woodland sprint", "surface": "dirt", "skip": 0.0,
                             "route": "R118+ R119+ R120+ R127- R115+ R116+ R130+ R131+ R104+ R105+ R099+ R100+ R107+ R108+"},
    "vale_rally_hill_v1": {"name": "Beacon Hill tarmac stage", "surface": "asphalt", "skip": 0.0,
                           "route": "R010- R009- R008- R007- R006- R005- R004-"},
}

SPACING = 2.0          # [m] between samples, as the other courses
START_S = 8.0          # [m] room behind the start line
RUN_OFF = 70.0         # [m] after the finish, to stop in
SMOOTH_SIGMA = 3.0     # [m] rounds the joins between trails
NOTE_SIGMA = 5.0       # [m] heading smoothing for the pace notes only
BRANCH_AT = 9.0        # [m] along a side trail, where its tape stands
# Pace-note grades by tightest radius [m] (our own scale, ASSUMED): 1 = very tight ... 6 = nearly straight.
GRADES = [(11.0, 1), (18.0, 2), (28.0, 3), (42.0, 4), (62.0, 5), (95.0, 6)]
HAIRPIN_DEG = 125.0
MIN_TURN_DEG = 14.0


def load_roads():
    pts = {}
    with open(ROOT / "track/geometry/vale_pg_v1_roads.csv", newline="") as f:
        for r in csv.DictReader(f):
            pts.setdefault(r["road_id"], []).append(tuple(float(r[k]) for k in ("x_m", "y_m", "z_m", "width_left_m")))
    return pts


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def respace(p, step):
    s = [0.0]
    for a, b in zip(p, p[1:]):
        s.append(s[-1] + dist(a, b))
    n = round(s[-1] / step)
    out, j = [], 0
    for k in range(n + 1):
        t = s[-1] * k / n
        while j < len(s) - 2 and s[j + 1] < t:
            j += 1
        f = (t - s[j]) / max(s[j + 1] - s[j], 1e-9)
        out.append([u + (v - u) * f for u, v in zip(p[j], p[j + 1])])
    return out


def smooth(vals, sigma):
    n, r = len(vals), int(3 * sigma / SPACING)
    w = [math.exp(-0.5 * (k * SPACING / sigma) ** 2) for k in range(-r, r + 1)]
    out = []
    for i in range(n):
        m = min(i, n - 1 - i, r)      # symmetric window: the ends stay where they are
        ww = w[r - m:r + m + 1]
        out.append(sum(a * b for a, b in zip(ww, vals[i - m:i + m + 1])) / sum(ww))
    return out


def headings(p):
    h = []
    for i in range(len(p)):
        a, b = p[max(i - 1, 0)], p[min(i + 1, len(p) - 1)]
        t = math.atan2(b[1] - a[1], b[0] - a[0])
        h.append(t if not h else h[-1] + (t - h[-1] + math.pi) % (2 * math.pi) - math.pi)
    return h


def pace_notes(h, s, s_from, s_to):
    hs = smooth(h, NOTE_SIGMA)
    kap = [0.0] + [(hs[i + 1] - hs[i - 1]) / (2 * SPACING) for i in range(1, len(hs) - 1)] + [0.0]
    notes, i = [], 0
    while i < len(kap):
        if abs(kap[i]) < 1 / 110:
            i += 1
            continue
        j, sign = i, math.copysign(1, kap[i])
        while j < len(kap) and kap[j] * sign >= 1 / 110:
            j += 1
        turn = math.degrees(abs(hs[j - 1] - hs[i]))
        radius = 1 / max(abs(k) for k in kap[i:j])
        if turn >= MIN_TURN_DEG and s_from < s[i] < s_to:
            grade = next((g for r, g in GRADES if radius < r), 6)
            notes.append({"s_m": round(s[i], 1), "end_s_m": round(s[j - 1], 1), "dir": "left" if sign > 0 else "right",
                          "grade": 0 if turn > HAIRPIN_DEG and radius < 18 else grade, "turn_deg": round(turn),
                          "radius_m": round(radius, 1), "long": s[j - 1] - s[i] > 45})
        i = max(j, i + 1)
    return notes


def build(ID, stage):
    ROUTE, OUT = stage["route"].split(), ROOT / "track/geometry" / ID
    world = json.loads(WORLD.read_text())
    meta = {r["id"]: r for r in world["roads"]}
    roads = load_roads()
    used = [r[:-1] for r in ROUTE]
    assert len(set(used)) == len(used) and all(meta[r]["surface"] == stage["surface"] for r in used)

    line, joins = [], []
    for r in ROUTE:
        p = roads[r[:-1]] if r[-1] == "+" else roads[r[:-1]][::-1]
        if line:
            gap = dist(line[-1], p[0])
            assert gap < 9.0, f"{r} does not join the trail before it ({gap:.1f} m)"
            joins.append(p[0][:2])
            p = p[1:]
        line += p
    line = respace(line, SPACING)
    cols = [smooth([q[k] for q in line], SMOOTH_SIGMA) for k in range(3)] + [[q[3] for q in line]]
    line = respace(list(zip(*cols)), SPACING)
    line = line[round(stage["skip"] / SPACING):]
    s = [0.0]
    for a, b in zip(line, line[1:]):
        s.append(s[-1] + dist(a, b))
    s = [v - START_S for v in s]
    finish = s[-1] - RUN_OFF
    h = headings(line)

    def nearest(q):
        return min(range(len(line)), key=lambda i: dist(line[i], q))

    # Side trails: every other road end that touches the stage gets tape; the stage's own direction gets an arrow board.
    closed, forks = [], []
    for rid, p in roads.items():
        if rid in used:
            continue
        for q in (p, p[::-1]):
            i = nearest(q[0])
            if dist(line[i], q[0]) > 6.0 or not 0 < s[i] < finish:
                continue
            forks.append(i)
            k = next((k for k in range(len(q)) if dist(q[0], q[k]) >= BRANCH_AT and
                      min(dist(q[k], c) for c in line) > 5.0), None)
            if k is not None:
                a, b = q[k - 1], q[min(k + 1, len(q) - 1)]
                closed.append({"road": rid, "xy": [round(q[k][0], 2), round(q[k][1], 2)],
                               "yaw_rad": round(math.atan2(b[1] - a[1], b[0] - a[0]), 4), "half_width_m": q[k][3]})
    notes = pace_notes(h, s, 0.0, finish)
    boards = []
    for i in sorted(set(forks)):
        near = [(max(n["s_m"] - s[i], s[i] - n["end_s_m"], 0.0), k) for k, n in enumerate(notes)]
        gap, k = min(near)
        n = notes[k]
        if gap > 20 or (boards and s[i] - boards[-1]["s_m"] < 30):
            continue
        boards.append({"s_m": round(s[i], 1), "dir": n["dir"], "hairpin": n["grade"] == 0})
    for n in notes:      # a board at every tight corner too
        mid = 0.5 * (n["s_m"] + n["end_s_m"])
        if n["grade"] <= 2 and all(abs(b["s_m"] - mid) > 30 for b in boards):
            boards.append({"s_m": round(mid, 1), "dir": n["dir"], "hairpin": n["grade"] == 0})
    boards.sort(key=lambda b: b["s_m"])

    with open(OUT.with_suffix(".csv"), "w", newline="") as f:
        f.write("s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad,kerb\n")
        for q, v in zip(line, s):
            f.write(f"{v:.3f},{q[0]:.3f},{q[1]:.3f},{q[2]:.3f},{q[3]:.2f},{q[3]:.2f},0.0000,0\n")
    z = [q[2] for q, v in zip(line, s) if 0 <= v <= finish]
    out = {
        "schema_version": 1, "id": ID, "name": stage["name"],
        "_note": "Generated by tools/track/build_vale_rally.py from existing trails of the Vale map; edit that, not this file.",
        "attribution": world["attribution"], "frame": world["frame"], "closed": False,
        "length_m": round(s[-1], 3), "finish_s_m": round(finish, 3),
        "sector_start_s_m": [0.0, round(finish / 3, 3), round(2 * finish / 3, 3)],
        "sample_spacing_m": SPACING, "trails": ROUTE, "surface": stage["surface"],
        "height_range_m": round(max(z) - min(z), 1), "climb_m": round(sum(max(b - a, 0) for a, b in zip(z, z[1:])), 1),
        "max_grade_pct": round(max(abs(z[i + 5] - z[i]) for i in range(len(z) - 5)) * 10, 1),
        "notes": notes, "boards": boards, "closed_trails": closed,
    }
    OUT.with_suffix(".json").write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n")
    print(f"{ID}: {finish:.0f} m timed, {len(notes)} notes, {len(boards)} boards, {len(closed)} trails taped off, "
          f"height range {out['height_range_m']} m, climb {out['climb_m']} m")


if __name__ == "__main__":
    for key, row in STAGES.items():
        build(key, row)
