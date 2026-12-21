"""Routes for the Vale Proving Ground design (used by design_vale_pg.py).

A route is a list of [road_id, dir] with dir "+" (road's point order) or "-".
Laps are closed: the last road ends where the first starts. Closing pieces are
the shortest path through the junction graph (Dijkstra on road length).
"""
import heapq
from collections import defaultdict

HILL_WAY = 88566278      # OSM "Alpine Hill Route" main way (3.19 km)
MILE_WAY = 88566360
LAPS = {   # route id -> (our name, OSM way, kind)
    "kestrel_lap": ("Kestrel Circuit lap", 88702702, "lap"),
    "merlin_lap": ("Merlin Loop lap", 88566316, "lap"),
    "town_lap": ("Townscape Loop lap", 205120538, "lap"),
    "pad_ring": ("Round Pad ring", 221317649, "lap"),
}


def _index(o):
    roads = {r["id"]: r for r in o["roads"]}
    adj = defaultdict(list)
    for r in o["roads"]:
        adj[r["start_junction"]].append((r["end_junction"], r["id"], "+"))
        adj[r["end_junction"]].append((r["start_junction"], r["id"], "-"))
    return roads, adj


def ends(roads, step):
    r = roads[step[0]]
    return (r["start_junction"], r["end_junction"]) if step[1] == "+" else (r["end_junction"], r["start_junction"])


def way_chain(o, way_id):
    """Roads cut from one OSM way, in the way's order (all '+')."""
    roads, _ = _index(o)
    rs = [r for r in o["roads"] if way_id in r["osm_way_ids"]]
    if not rs:
        return []
    starts = {r["start_junction"]: r for r in rs}
    ends_ = {r["end_junction"] for r in rs}
    first = next((r for r in rs if r["start_junction"] not in ends_), rs[0])
    chain, cur = [], first
    while cur is not None and len(chain) < len(rs):
        chain.append([cur["id"], "+"])
        cur = starts.get(cur["end_junction"])
    return chain


def shortest(o, a, b, avoid_groups=("bowl",)):
    roads, adj = _index(o)
    dist, prev, pq = {a: 0.0}, {}, [(0.0, a)]
    while pq:
        dcur, j = heapq.heappop(pq)
        if j == b:
            break
        if dcur > dist.get(j, 1e18):
            continue
        for k, rid, sense in adj[j]:
            if roads[rid]["group"] in avoid_groups:
                continue
            nd = dcur + roads[rid]["length_m"]
            if nd < dist.get(k, 1e18):
                dist[k], prev[k] = nd, (j, rid, sense)
                heapq.heappush(pq, (nd, k))
    if b not in prev and a != b:
        return None
    path, j = [], b
    while j != a:
        pj, rid, sense = prev[j]
        path.append([rid, sense])
        j = pj
    return path[::-1]


def route(o, name, kind, steps, note=""):
    roads, _ = _index(o)
    L = sum(roads[s[0]]["length_m"] for s in steps)
    return {"name": name, "kind": kind, "roads": steps, "length_m": round(L, 1), "note": note}


def close(o, steps):
    roads, _ = _index(o)
    a = ends(roads, steps[0])[0]
    b = ends(roads, steps[-1])[1]
    if a == b:
        return steps
    used = {s[0] for s in steps}
    p = shortest(o, b, a)
    if p is None:
        raise RuntimeError(f"cannot close loop {b} -> {a}")
    return steps + [s for s in p]


# Hill route, defined by hand from the junction graph (road ids are those this
# generator version produces; check_chain asserts they still join up).
# Loops numbered by increasing steepness (PB: "three loops, each steeper than the last").
HILL = {
    "hill_loop1_west": ("Beacon Hill — Loop 1 (West)",
                        [("R006", "+"), ("R123", "-"), ("R021", "-")], "OSM ways 88566278/205257881/88566294"),
    "hill_loop2_south": ("Beacon Hill — Loop 2 (South)",
                         [("R004", "+"), ("R020", "+")], "OSM ways 88566278/88566286"),
    "hill_loop3_east": ("Beacon Hill — Loop 3 (East)",
                        [("R024", "-"), ("R012", "+"), ("R013", "+"), ("R014", "+"), ("R015", "+"), ("R016", "+"),
                         ("R017", "+"), ("R018", "+"), ("R001", "-")], "OSM ways 88566281/88566297/88566278"),
    # Main timed lap: from the Hub Roundabout, Loop 1 -> Loop 2 -> Loop 3 (increasing steepness), no road twice.
    "hill_main": ("Beacon Hill Route — main timed lap",
                  [("R030", "+"), ("R010", "-"), ("R009", "-"), ("R008", "-"), ("R007", "-"), ("R006", "-"),
                   ("R005", "-"), ("R004", "-"), ("R003", "-"), ("R002", "-"), ("R018", "-"), ("R017", "-"),
                   ("R016", "-"), ("R015", "-"), ("R014", "-"), ("R013", "-"), ("R012", "-"), ("R024", "+"),
                   ("R000", "-")],
                  "Start/finish at the Hub Roundabout exit; west lobe, south lobe, then east loop"),
}


def check_chain(o, steps, closed):
    roads, _ = _index(o)
    for a, b in zip(steps[:-1], steps[1:]):
        assert ends(roads, a)[1] == ends(roads, b)[0], f"route break {a} -> {b}"
    if closed:
        assert ends(roads, steps[-1])[1] == ends(roads, steps[0])[0], "route not closed"


def add_routes(o):
    R = o["routes"]
    bowl = [r for r in o["roads"] if r["group"] == "bowl"]
    R["bowl_lap"] = route(o, "Vale Bowl lap", "lap", way_chain(o, 88566330),
                          f"{o['bowl']['direction']}; any of 5 lanes (lane offset from centre line)")
    R["long_mile"] = route(o, "Long Mile (standing mile + turning loop)", "sprint", way_chain(o, MILE_WAY),
                           "OSM way order; standing mile timed on the straight piece")
    for rid, (name, steps, note) in HILL.items():
        check_chain(o, steps, closed=True)
        R[rid] = route(o, name, "lap", [list(x) for x in steps], note)
    for rid, (name, way, kind) in LAPS.items():
        ch = way_chain(o, way)
        if ch:
            R[rid] = route(o, name, kind, close(o, ch))
    R["offroad_network"] = route(o, "Scrubland Trails (network, not a lap)", "network",
                                 [[r["id"], "+"] for r in o["roads"] if r["group"] == "offroad"])
    for k, v in R.items():
        print(f"route {k:16s} {len(v['roads']):3d} roads {v['length_m'] / 1000:6.2f} km")
