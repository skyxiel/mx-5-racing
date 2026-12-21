"""Design sheets for the Vale Proving Ground design (v0).

Usage:  python -I tools/track/plot_vale_pg_design.py

Inputs  track/design/vale_pg_v0.json, track/source/terrain/ea_dtm_1m_vale_pg.tif,
        track/geometry/custom_circuit_v1.json (outline only, read only)
Outputs research/track_design/
  vale_pg_v0_map.png         (a) top-down map, every road named, bowl at origin
  vale_pg_v0_heights.png     (b) height map with 5 m contours
  vale_pg_v0_hill_profile.png (c) main hill lap profile and gradients
  vale_pg_v0_hill_grades.json  gradient table per loop
"""
import json
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import tifffile
from matplotlib.patches import Circle, FancyArrow
from scipy.ndimage import gaussian_filter

ROOT = Path(__file__).resolve().parents[2]
DESIGN = ROOT / "track/design/vale_pg_v0.json"
DTM = ROOT / "track/source/terrain/ea_dtm_1m_vale_pg.tif"
CC = ROOT / "track/geometry/custom_circuit_v1.csv"
CCJ = ROOT / "track/geometry/custom_circuit_v1.json"
OUTD = ROOT / "research/track_design"
DTM_E0, DTM_N0, DTM_SIZE = 498900.0, 240750.0, 2650
ATTR = ("Roads: © OpenStreetMap contributors (ODbL 1.0), simplified. Heights: Contains Environment Agency information "
        "© Environment Agency copyright and/or database right 2026 (OGL v3.0).\nVale Proving Ground is a working title; "
        "layout inspired by Millbrook Proving Ground. All road names are our own.")
STYLE = {   # group -> colour, line width scale
    "bowl": ("#1f3b73", 1.0), "mile": ("#c0392b", 1.0), "hill": ("#d35400", 1.0), "kestrel": ("#7d3c98", 1.0),
    "merlin": ("#16a085", 1.0), "harrier": ("#2980b9", 1.0), "town": ("#b7950b", 1.0), "pad": ("#555555", 1.0),
    "hush": ("#922b21", 1.0), "ramps": ("#6e2c00", 1.0), "offroad": ("#8d6e63", 1.0), "roundabout": ("#333333", 1.0),
    "service": ("#9e9e9e", 1.0),
}
GRADE_BASE_M = 20.0
PUBLISHED_HILL = "Published hill route gradients 6.5%–26% (Millbrook test-track page, search snippet; 1980 Commercial Motor: 6.7%–26%)"


def load():
    o = json.loads(DESIGN.read_text(encoding="utf-8"))
    return o, {r["id"]: r for r in o["roads"]}


def route_xyz(o, roads, rid):
    pts, marks = [], []
    for road_id, sense in o["routes"][rid]["roads"]:
        p = np.array(roads[road_id]["xyz"])
        p = p if sense == "+" else p[::-1]
        marks.append(road_id)
        pts.append(p if not pts else p[1:])
    return np.vstack(pts), marks


def scale_bar(ax, x, y, L=500):
    ax.plot([x, x + L], [y, y], "k", lw=3)
    for t in (0, L / 2, L):
        ax.plot([x + t, x + t], [y - 8, y + 8], "k", lw=1)
    ax.text(x + L / 2, y + 18, f"{L} m", ha="center", fontsize=9)


def north_arrow(ax, x, y):
    ax.add_patch(FancyArrow(x, y, 0, 120, width=18, head_width=55, head_length=50, color="k"))
    ax.text(x, y + 190, "N (grid)", ha="center", fontsize=10, weight="bold")


def custom_circuit_xy(o):
    if not CC.exists():
        return None
    m = json.loads(CCJ.read_text(encoding="utf-8"))
    p = np.loadtxt(CC, delimiter=",", skiprows=1, usecols=(1, 2))
    return p + [m["origin_bng_easting_m"] - o["origin_bng_easting_m"], m["origin_bng_northing_m"] - o["origin_bng_northing_m"]]


def sheet_map(o, roads):
    fig, ax = plt.subplots(figsize=(17, 17))
    b = np.array(o["boundary_xy"])
    ax.fill(b[:, 0], b[:, 1], color="#eef5e6", zorder=0)
    ax.plot(b[:, 0], b[:, 1], "k--", lw=1, label="Site fence (OSM)")
    bw = o["bowl"]
    for r in (bw["inner_radius_m"], bw["outer_radius_m"]):
        ax.add_patch(Circle((0, 0), r, fill=False, color=STYLE["bowl"][0], lw=1.2))
    for ln in bw["lanes"]:
        ax.add_patch(Circle((0, 0), ln["centre_radius_m"], fill=False, color=STYLE["bowl"][0], lw=0.4, ls=":"))
    pad = o["pad"]
    ax.add_patch(Circle(pad["centre_xy"], pad["published_diameter_m"] / 2, color="#d5d8dc", ec="#555", zorder=1))
    ax.text(*pad["centre_xy"], "Round Pad\n137 m concrete", ha="center", va="center", fontsize=9, weight="bold")
    for r in o["roads"]:
        if r["group"] == "bowl":
            continue
        p = np.array(r["xyz"])
        col, _ = STYLE[r["group"]]
        lw = max(0.8, r["width_m"] * 0.28)
        ax.plot(p[:, 0], p[:, 1], color=col, lw=lw, solid_capstyle="round", zorder=3,
                ls=(0, (3, 1.5)) if r["group"] == "offroad" else "-")
    # one label per named group, on its longest road
    done = set()
    LABEL_OFFSET = {"mile": (-60, 60), "hill": (0, 0), "offroad": (0, 0)}
    for r in sorted(o["roads"], key=lambda r: -r["length_m"]):
        g = r["group"]
        p = np.array(r["xyz"])
        m = p[len(p) // 2]
        if g in ("service",):
            if r["length_m"] > 60:
                ax.text(m[0], m[1], r["name"].replace("Link ", "L"), fontsize=6, color="#555", ha="center", zorder=5)
            continue
        if g == "roundabout":
            key = r["name"]
            if key in done:
                continue
            done.add(key)
            ax.text(m[0] + 15, m[1] + 15, key, fontsize=7, color="#222", zorder=6,
                    bbox=dict(fc="white", ec="none", alpha=.7, pad=1))
            continue
        if g in done or g == "bowl":
            continue
        done.add(g)
        dx, dy = LABEL_OFFSET.get(g, (0, 0))
        ax.text(m[0] + dx, m[1] + dy, r["name"], fontsize=11, weight="bold", color=STYLE[g][0], ha="center", zorder=7,
                bbox=dict(fc="white", ec=STYLE[g][0], alpha=.85, pad=2))
    ax.text(0, -bw["outer_radius_m"] - 35, "Vale Bowl — 5 lanes, 3.22 km, banked", ha="center", fontsize=12,
            weight="bold", color=STYLE["bowl"][0], bbox=dict(fc="white", ec=STYLE["bowl"][0], alpha=.9))
    ax.plot(0, 0, "k+", ms=14, mew=2)
    ax.text(10, -25, "origin (0, 0)\nbowl centre", fontsize=8)
    # hill loop labels
    for rid, lab in (("hill_loop1_west", "Loop 1\n(West)"), ("hill_loop2_south", "Loop 2\n(South)"), ("hill_loop3_east", "Loop 3\n(East)")):
        q, _ = route_xyz(o, roads, rid)
        c = q[:, :2].mean(0)
        ax.text(c[0], c[1], lab, fontsize=9, ha="center", va="center", color=STYLE["hill"][0], style="italic")
    cc = custom_circuit_xy(o)
    if cc is not None:
        ax.plot(cc[:, 0], cc[:, 1], color="#e91e63", lw=0.8, ls=":", alpha=.8, zorder=2)
        ax.text(cc[:, 0].min() - 10, cc[:, 1].max() + 20, "custom circuit v1 (separate map, overlaps hill woods)",
                fontsize=7, color="#e91e63")
    scale_bar(ax, 100, -1200)
    north_arrow(ax, 650, 780)
    ax.set_aspect("equal")
    ax.set_xlim(-1550, 750)
    ax.set_ylim(-1250, 1000)
    ax.set_xlabel("x east of bowl centre (m)")
    ax.set_ylabel("y north of bowl centre (m)")
    ax.grid(alpha=.25)
    ax.set_title("Vale Proving Ground (working title) — road network design v0\n"
                 f"origin = bowl centre, BNG E{o['origin_bng_easting_m']:.0f} N{o['origin_bng_northing_m']:.0f}; "
                 f"{len(o['roads'])} road pieces, {len(o['junctions'])} junctions", fontsize=14)
    handles = [plt.Line2D([], [], color=STYLE[g][0], lw=3, ls="--" if g == "offroad" else "-") for g in STYLE]
    names = {"bowl": "Vale Bowl", "mile": "Long Mile", "hill": "Beacon Hill Route", "kestrel": "Kestrel Circuit (concrete)",
             "merlin": "Merlin Loop", "harrier": "Harrier Loop", "town": "Townscape Loop", "pad": "Round Pad",
             "hush": "Hush Straight", "ramps": "Gradient Ramps", "offroad": "Scrubland Trails (dirt/gravel)",
             "roundabout": "Roundabouts", "service": "Links (L1…)"}
    ax.legend(handles, [names[g] for g in STYLE], loc="upper left", fontsize=9, framealpha=.9)
    fig.text(0.06, 0.02, ATTR, fontsize=8)
    fig.savefig(OUTD / "vale_pg_v0_map.png", dpi=90, bbox_inches="tight")
    plt.close(fig)


def sheet_heights(o):
    z = gaussian_filter(tifffile.imread(DTM).astype(np.float64), 3)
    x0 = DTM_E0 - o["origin_bng_easting_m"]
    y1 = DTM_N0 - o["origin_bng_northing_m"]
    ext = (x0, x0 + DTM_SIZE, y1 - DTM_SIZE, y1)
    fig, ax = plt.subplots(figsize=(15, 14))
    gy, gx = np.gradient(z)
    hs = np.clip(0.55 + (-gx + gy) * 0.8, 0, 1)
    im = ax.imshow(z, extent=ext, cmap="terrain", vmin=25, vmax=140)
    ax.imshow(hs, extent=ext, cmap="gray", alpha=.25)
    X = np.linspace(ext[0] + .5, ext[1] - .5, DTM_SIZE)
    Y = np.linspace(ext[3] - .5, ext[2] + .5, DTM_SIZE)
    cs = ax.contour(X, Y, z, levels=np.arange(30, 136, 5), colors="k", linewidths=.35)
    ax.clabel(cs, levels=np.arange(30, 136, 10), fontsize=7, fmt="%d")
    for r in o["roads"]:
        p = np.array(r["xyz"])
        ax.plot(p[:, 0], p[:, 1], color="white" if r["group"] != "offroad" else "#5d4037", lw=1.0, alpha=.9)
    b = np.array(o["boundary_xy"])
    ax.plot(b[:, 0], b[:, 1], "k--", lw=1)
    ax.plot(0, 0, "k+", ms=12, mew=2)
    fig.colorbar(im, ax=ax, shrink=.6, label="ground height (m above Ordnance Datum)")
    scale_bar(ax, 100, -1200)
    north_arrow(ax, 650, 780)
    ax.set_aspect("equal")
    ax.set_xlim(-1550, 750)
    ax.set_ylim(-1250, 1000)
    ax.set_title("Vale Proving Ground — ground heights (EA LIDAR DTM 1 m, smoothed σ 3 m), contours every 5 m\n"
                 "Bowl infield ~54–62 m; hill woods rise to ~130 m in the south-west", fontsize=13)
    ax.set_xlabel("x east of bowl centre (m)")
    ax.set_ylabel("y north (m)")
    fig.text(0.06, 0.03, ATTR, fontsize=8)
    fig.savefig(OUTD / "vale_pg_v0_heights.png", dpi=85, bbox_inches="tight")
    plt.close(fig)


def grades(q):
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(q[:, :2], axis=0).T))])
    ds = np.median(np.diff(s))
    k = max(int(round(GRADE_BASE_M / ds / 2)), 1)
    g = np.full(len(q), np.nan)
    g[k:-k] = (q[2 * k:, 2] - q[:-2 * k, 2]) / (s[2 * k:] - s[:-2 * k])
    g[:k], g[-k:] = g[k], g[-k - 1]
    return s, g * 100


def steepest_mean(s, z, L=100.0):
    best = 0.0
    j = 0
    for i in range(len(s)):
        while j < len(s) - 1 and s[j] - s[i] < L:
            j += 1
        if s[j] - s[i] >= L * 0.95:
            best = max(best, abs(z[j] - z[i]) / (s[j] - s[i]))
    return best * 100


def sheet_profile(o, roads):
    q, marks = route_xyz(o, roads, "hill_main")
    s, g = grades(q)
    loops = {"hill_loop1_west": "Loop 1 West", "hill_loop2_south": "Loop 2 South", "hill_loop3_east": "Loop 3 East"}
    table = {}
    for rid, nm in loops.items():
        lq, _ = route_xyz(o, roads, rid)
        ls_, lg = grades(lq)
        table[rid] = {"name": nm, "length_m": round(float(ls_[-1]), 0),
                      "max_grade_pct_20m": round(float(np.nanmax(np.abs(lg))), 1),
                      "steepest_100m_mean_pct": round(steepest_mean(ls_, lq[:, 2]), 1),
                      "height_range_m": round(float(np.ptp(lq[:, 2])), 1),
                      "min_z_od": round(float(lq[:, 2].min()), 1), "max_z_od": round(float(lq[:, 2].max()), 1)}
    table["hill_main"] = {"name": "Main timed lap", "length_m": round(float(s[-1]), 0),
                          "max_grade_pct_20m": round(float(np.nanmax(np.abs(g))), 1),
                          "steepest_100m_mean_pct": round(steepest_mean(s, q[:, 2]), 1),
                          "height_range_m": round(float(np.ptp(q[:, 2])), 1), "total_climb_m": round(float(np.sum(np.clip(np.diff(q[:, 2]), 0, None))), 0)}
    table["_published"] = PUBLISHED_HILL
    table["_method"] = f"grade = height change over a {GRADE_BASE_M:.0f} m baseline on the design profile (LIDAR smoothed σ 2 m, then σ 8 m along the road)"
    (OUTD / "vale_pg_v0_hill_grades.json").write_text(json.dumps(table, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    # where each loop sits along the main lap: by road ids
    loop_roads = {rid: {x[0] for x in o["routes"][rid]["roads"]} for rid in loops}
    seg_s = []
    acc = 0.0
    for road_id, _ in o["routes"]["hill_main"]["roads"]:
        L = roads[road_id]["length_m"]
        seg_s.append((road_id, acc, acc + L))
        acc += L
    fig, (a1, a2) = plt.subplots(2, 1, figsize=(16, 10), sharex=True, gridspec_kw={"height_ratios": [2, 1]})
    a1.plot(s, q[:, 2], "k", lw=1.6)
    a1.fill_between(s, q[:, 2], q[:, 2].min() - 5, color="#c8e6c9")
    cols = {"hill_loop1_west": "#90caf9", "hill_loop2_south": "#ffcc80", "hill_loop3_east": "#ef9a9a"}
    for rid in loops:
        for road_id, s0, s1 in seg_s:
            if road_id in loop_roads[rid]:
                for a in (a1, a2):
                    a.axvspan(s0 * s[-1] / acc, s1 * s[-1] / acc, color=cols[rid], alpha=.45, lw=0)
    for rid, nm in loops.items():
        t = table[rid]
        a1.plot([], [], lw=8, color=cols[rid],
                label=f"{nm}: max {t['max_grade_pct_20m']}% (20 m), steepest 100 m {t['steepest_100m_mean_pct']}%")
    a1.set_ylabel("height (m above OD)")
    a1.set_ylim(q[:, 2].min() - 5, q[:, 2].max() + 8)
    a1.legend(loc="upper left", fontsize=10)
    a1.grid(alpha=.3)
    a1.set_title(f"Beacon Hill Route — main timed lap profile ({s[-1] / 1000:.2f} km, climb {table['hill_main']['total_climb_m']:.0f} m, "
                 f"{q[:, 2].min():.0f}–{q[:, 2].max():.0f} m OD). Start/finish at the Hub Roundabout.", fontsize=13)
    a2.plot(s, g, "C3", lw=1.2)
    a2.axhline(0, color="k", lw=.6)
    for v in (6.5, 26, -6.5, -26):
        a2.axhline(v, color="0.4", ls="--", lw=.7)
    a2.text(s[-1] * 0.995, 26.5, "26% published max", ha="right", fontsize=8)
    a2.text(s[-1] * 0.995, 7.0, "6.5% published min", ha="right", fontsize=8)
    a2.set_ylabel(f"grade over {GRADE_BASE_M:.0f} m (%)")
    a2.set_xlabel("distance along the lap (m)")
    a2.grid(alpha=.3)
    fig.text(0.06, 0.005, PUBLISHED_HILL + ".  Heights: EA LIDAR DTM (OGL v3.0); roads: © OpenStreetMap contributors (ODbL). "
             "Shaded = roads shared with each loop.", fontsize=8)
    fig.savefig(OUTD / "vale_pg_v0_hill_profile.png", dpi=90, bbox_inches="tight")
    plt.close(fig)
    return table


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    o, roads = load()
    sheet_map(o, roads)
    sheet_heights(o)
    t = sheet_profile(o, roads)
    for k, v in t.items():
        print(k, v)
    print("wrote research/track_design/vale_pg_v0_{map,heights,hill_profile}.png and vale_pg_v0_hill_grades.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
