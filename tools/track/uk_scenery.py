"""What stands and lies round the British circuits: woods, buildings, stands, hedges, fences, other tarmac, gravel traps.

Used by build_uk_circuits.py; not run by itself.
extract_site()  raw OSM file -> the pieces used here, in lon/lat (track/source/osm/uk_scenery_osm.json.gz, ODbL)
Scenery         the same pieces in the circuit's own metres: run-off widths, ground-cover map, list of things to build

ASSUMED: widths of roads without a width tag, heights of buildings without a height or levels tag. What OSM leaves out is
missing here too. The cover map holds signed distances, so edges stay sharp although a pixel is 2 m.
"""
import math
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, minimum_filter1d
from scipy.spatial import cKDTree

COVER, SUB, REACH = 2.0, 2, 8.0        # map pixel [m], finer raster inside it, distance the map can tell [m]
ROADS = {"service": 5.0, "track": 3.2, "residential": 6.0, "unclassified": 6.0, "tertiary": 7.0, "secondary": 7.5, "primary": 9.0, "trunk": 10.0,
         "motorway": 14.0, "pedestrian": 5.0, "raceway": 10.0, "living_street": 5.0}
SOFT = ("grass", "dirt", "unpaved", "ground", "earth", "gravel", "fine_gravel", "compacted", "mud", "sand")


def _num(text):
    try:
        return float(str(text).split()[0].replace("m", ""))
    except (ValueError, IndexError):
        return None


def _kind(t, closed):
    """(group, detail) for a way, or None."""
    g = t.get
    if g("building") not in (None, "no") or g("leisure") == "bleachers":
        name = g("name", "")
        k = g("building", "")
        if g("leisure") == "bleachers" or k == "grandstand" or "grandst" in name.lower() or "granstand" in name.lower():
            k = "stand"
        elif "tower" in name.lower() or g("man_made") == "tower" or "race control" in name.lower():
            k = "tower"
        elif "pit" in name.lower().split() or "pits" in name.lower().split() or k in ("Pits", "garages"):
            k = "garages"
        elif k in ("house", "detached", "semidetached_house", "residential", "farm", "terrace", "bungalow", "hut", "church", "school"):
            k = "house"
        elif k in ("commercial", "office", "retail", "hotel") or any(w in name.lower() for w in ("suite", "hospitality", "centre", "center", "wing", "restaurant", "clubhouse", "cafe", "club house")):
            k = "office"
        elif k == "roof":
            k = "roof"
        else:
            k = "shed"
        h = _num(g("height")) or (_num(g("building:levels")) or 0) * 3.4
        return "build", [k, round(h, 1)]
    soft = g("surface") in SOFT
    if closed and (g("natural") in ("shingle", "sand") or g("golf") == "bunker"):
        return "gravel", 0
    if closed and (g("landuse") == "forest" or g("natural") == "wood"):
        return "wood", 0
    if closed and g("natural") == "scrub":
        return "scrub", 0
    if closed and (g("natural") == "water" or g("landuse") in ("reservoir", "basin")) and g("intermittent") != "yes":
        return "water", 0
    if g("natural") == "coastline":
        return "coast", 0
    area = closed and (g("area") == "yes" or g("amenity") == "parking" or g("aeroway") in ("apron", "runway", "taxiway", "helipad") or "area:highway" in t)
    if area and not soft:
        return ("runoff" if g("highway") == "raceway" or g("area:highway") == "raceway" else "paved"), 0
    if closed and g("surface") in ("asphalt", "concrete", "paved") and "highway" not in t and "leisure" not in t:
        return "runoff", 0
    if g("aeroway") in ("runway", "taxiway") and not soft:
        return "road", _num(g("width")) or (40.0 if g("aeroway") == "runway" else 15.0)
    hw = g("highway")
    if g("bridge") not in (None, "no") and hw:
        return "bridge", _num(g("width")) or (ROADS.get(hw, 2.5) if hw != "raceway" else 10.0)
    if hw == "raceway" and "kart" in (g("sport", "") + g("name", "")).lower():
        return "road", _num(g("width")) or 7.0
    if hw in ROADS and g("tunnel") in (None, "no"):
        w = _num(g("width")) or (4.0 if g("service") == "driveway" else ROADS[hw])
        return ("dirt" if soft or (hw == "track" and g("surface") not in ("asphalt", "concrete", "paved")) else "road"), w
    if g("barrier") in ("hedge", "fence", "wall"):
        return g("barrier"), 0
    if g("natural") == "tree_row":
        return "trees", 0
    return None


def extract_site(path):
    root = ET.parse(path).getroot()
    nodes = {n.get("id"): (float(n.get("lon")), float(n.get("lat"))) for n in root.iter("node")}
    out = {}

    def add(group, detail, refs):
        pts = [[round(nodes[r][0], 6), round(nodes[r][1], 6)] for r in refs if r in nodes]
        if len(pts) > 1:
            out.setdefault(group, []).append([detail, pts])

    ways = {w.get("id"): [x.get("ref") for x in w.iter("nd")] for w in root.iter("way")}
    for w in root.iter("way"):
        t = {x.get("k"): x.get("v") for x in w.iter("tag")}
        r = ways[w.get("id")]
        k = _kind(t, len(r) > 3 and r[0] == r[-1])
        if k:
            add(k[0], k[1], r)
    for rel in root.iter("relation"):
        t = {x.get("k"): x.get("v") for x in rel.iter("tag")}
        if t.get("type") != "multipolygon":
            continue
        k = _kind(t, True)
        for m in rel.iter("member"):
            r = ways.get(m.get("ref"), [])
            if not k or m.get("type") != "way" or len(r) < 4 or r[0] != r[-1] or any(a not in nodes for a in r):
                continue
            if m.get("role") != "inner":
                add(k[0], k[1], r)
            elif k[0] in ("wood", "scrub"):
                add("clearing", 0, r)
    spots = {"tree": [], "lamp": [], "tower": []}
    for n in root.iter("node"):
        for x in n.iter("tag"):
            kv = (x.get("k"), x.get("v"))
            s = {("natural", "tree"): "tree", ("highway", "street_lamp"): "lamp", ("man_made", "tower"): "tower"}.get(kv)
            if s:
                spots[s].append([round(c, 6) for c in nodes[n.get("id")]])
    out["spots"] = spots
    return out


def _rect(p):
    """Smallest rectangle round a polygon: cx, cy, yaw of the long side, length, width."""
    best = None
    for a, b in zip(p, np.roll(p, -1, axis=0)):
        e = b - a
        if np.hypot(*e) < 0.3:
            continue
        yaw = math.atan2(e[1], e[0])
        u, w = np.array([math.cos(yaw), math.sin(yaw)]), np.array([-math.sin(yaw), math.cos(yaw)])
        pu, pw = p @ u, p @ w
        size = (np.ptp(pu), np.ptp(pw))
        if best is None or size[0] * size[1] < best[0] - 1e-6:
            c = u * (pu.min() + pu.max()) / 2 + w * (pw.min() + pw.max()) / 2
            best = (size[0] * size[1], c, yaw, *size)
    _, c, yaw, ln, wd = best
    if wd > ln:
        yaw, ln, wd = yaw + math.pi / 2, wd, ln
    return [float(c[0]), float(c[1]), math.remainder(yaw, math.pi), float(ln), float(wd)]


def _area(p):
    q = np.roll(p, -1, axis=0)
    return 0.5 * float(np.sum(p[:, 0] * q[:, 1] - q[:, 0] * p[:, 1]))


class Scenery:
    def __init__(self, site, to_xy, rect, road, half, left, ds, open_site):
        """rect = x0, y0, x1, y1 of the ground grid; road = centre line; half = half road width."""
        self.site, self.xy, self.rect = {k: v for k, v in site.items() if k != "spots"}, to_xy, rect
        self.spots, self.road, self.half, self.left, self.ds, self.open = site["spots"], road, half, left, ds, open_site
        self.tree = cKDTree(road)
        px = COVER / SUB
        self.nx, self.ny = int(round((rect[2] - rect[0]) / COVER)), int(round((rect[3] - rect[1]) / COVER))
        self.size, self.px = (self.nx * SUB, self.ny * SUB), px
        self.wide = self._mask(polys=("runoff",))
        self.gravel = self._mask(polys=("gravel",))
        near = self._from_road() < half
        self.gravel &= ~near
        roads = self._mask(lines=("road",), polys=("paved",))
        self.built = built = self._mask(polys=("build",))
        self.paved = (roads | self.wide) & ~self.gravel
        self.stop = (roads & ~self.wide & ~self.gravel) | built | self._mask(polys=("water",))
        self.wood = self._mask(polys=("wood", "scrub")) & ~self._mask(polys=("clearing",)) & ~self.paved & ~built & ~self.gravel
        self.dirt = self._mask(lines=("dirt",)) & ~self.paved

    def _pix(self, p):
        return [((x - self.rect[0]) / self.px, (y - self.rect[1]) / self.px) for x, y in p]

    def _mask(self, polys=(), lines=()):
        im = Image.new("1", self.size)
        d = ImageDraw.Draw(im)
        for g in polys:
            for _, ll in self.site.get(g, []):
                if len(ll) > 2:
                    d.polygon(self._pix(self.xy(ll)), fill=1)
        for g in lines:
            for w, ll in self.site.get(g, []):
                q = self._pix(self.xy(ll))
                d.line(q, fill=1, width=max(1, round(w / self.px)), joint="curve")
                if w > 6:
                    for x, y in q:
                        r = w / self.px / 2 - 0.5
                        d.ellipse((x - r, y - r, x + r, y + r), fill=1)
        return np.array(im, dtype=bool)

    def _from_road(self):
        if not hasattr(self, "_fr"):
            im = Image.new("1", self.size, 1)
            q = self._pix(np.vstack([self.road, self.road[:1]]))
            ImageDraw.Draw(im).line(q, fill=0, width=1)
            self._fr = distance_transform_edt(np.array(im)) * self.px
        return self._fr

    def _at(self, mask, q):
        i, j = int((q[0] - self.rect[0]) / self.px), int((q[1] - self.rect[1]) / self.px)
        return bool(mask[j, i]) if 0 <= i < self.size[0] and 0 <= j < self.size[1] else False

    def reach(self, sign, base, every=2):
        """Metres from the road edge to the barrier, every other sample: past the gravel and the tarmac run-off where OSM has
        them, short of other roads, buildings and other parts of the lap. 0 = no room."""
        n, out = len(self.road), []
        soft = self.gravel | self.wide
        for i in range(0, n, every):
            p, u = self.road[i], sign * self.left[i]
            free = 0.0
            for o in np.arange(1.5, 55.1, 0.5):
                q = p + u * (self.half + o)
                near = np.array(self.tree.query_ball_point(q, self.half + o + 1.0))
                far = near[np.minimum(abs(near - i), n - abs(near - i)) > 30 / self.ds] if near.size else near
                if far.size or np.hypot(*(self.road[near] - q).T).min() <= self.half + o - 0.4 or (o > 3.0 and self._at(self.stop, q)):
                    break
                free = o
            want, seen = (30.0 if self.open else base), 0.0
            for o in np.arange(1.0, free, 1.0):
                if self._at(soft, p + u * (self.half + o)):
                    if o - seen > 14.0:
                        break
                    seen = o
            out.append(min(free - (1.0 if free > 4 else 0.0), max(want, seen + 3.0)))
        o = np.array(out)
        o[o < 1.5] = 0.0
        # At most 1 in 3 outwards or back, so the barrier is a line and not a comb.
        step = self.ds * every / 3.0
        span = int(55 / step) + 1
        ext = np.where(o > 0, o, 1e3)
        best = ext.copy()
        for k in range(1, min(span, len(o) // 2)):
            best = np.minimum(best, np.minimum(np.roll(ext, k), np.roll(ext, -k)) + k * step)
        return [round(float(b), 1) if a > 0 else 0.0 for a, b in zip(o, best)]

    def add_pit(self, poly, side, first, count):
        """The pit lane is tarmac, whatever the map has there."""
        self.pit = (side, first, count)
        im = Image.new("1", self.size)
        ImageDraw.Draw(im).polygon(self._pix(poly), fill=1)
        lane = np.array(im, dtype=bool)
        self.lane = lane
        self.lane_poly = np.array(poly, dtype=float)
        self.paved |= lane
        self.gravel &= ~lane
        self.wood &= ~lane

    def cover(self, reach_l, reach_r, every=2):
        """RGBA signed distances: tarmac, gravel, wood, and the mown strip between the barriers. 128 = the edge, 16 a metre."""
        poly = Image.new("1", self.size)
        d = ImageDraw.Draw(poly)
        n = len(self.road)
        for sign, row in ((1, reach_l), (-1, reach_r)):
            for k, o in enumerate(row):
                i, j = k * every, ((k + 1) % len(row)) * every
                a, b = max(o, 1.5), max(row[(k + 1) % len(row)], 1.5)
                q = [self.road[i], self.road[j], self.road[j] + sign * self.left[j] * (self.half + b), self.road[i] + sign * self.left[i] * (self.half + a)]
                d.polygon(self._pix(q), fill=1)
        self.zone = np.array(poly, dtype=bool)
        own = self._from_road() < self.half
        bands = []
        # Where the pit lane leaves and joins, its tarmac runs on under the road: no sliver of grass in between.
        joint = own & (distance_transform_edt(~self.lane) * self.px < 4.0)
        for m in ((self.paved & ~own) | joint, self.gravel, self.wood & ~self.zone, self.zone | own):
            s = (distance_transform_edt(m) - distance_transform_edt(~m)) * self.px
            s = s.reshape(self.ny, SUB, self.nx, SUB).mean(axis=(1, 3))
            bands.append(np.clip(np.round(128 + s * 127 / REACH), 0, 255).astype(np.uint8))
        return Image.fromarray(np.dstack(bands), "RGBA")

    # ------------------------------------------------------------------------------------- things that stand --

    def _off(self, q, reach_l, reach_r, every=2):
        """Metres outside the barrier (negative: inside)."""
        d, i = self.tree.query(q)
        side = np.sum((q - self.road[i]) * self.left[i], axis=-1) > 0
        k = (i // every) % len(reach_l)
        r = np.where(side, np.array(reach_l)[k], np.array(reach_r)[k])
        return d - self.half - r

    def things(self, reach_l, reach_r, far=420.0):
        off = lambda q: self._off(np.atleast_2d(q), reach_l, reach_r)
        R = lambda v: [round(float(a), 1) for a in v]
        builds = []
        for (kind, h), ll in self.site.get("build", []):
            p = self.xy(ll)
            if np.hypot(*(p[0] - p[-1])) < 0.05:
                p = p[:-1]
            if len(p) < 3 or abs(_area(p)) < 6 or not self._in(p):
                continue
            edge = np.vstack([p + (np.roll(p, -1, axis=0) - p) * t for t in (0, 0.25, 0.5, 0.75)])
            o = off(edge)
            r = _rect(p)
            c = np.array(r[:2])
            d, i = self.tree.query(c)
            # Pit buildings stand right at the lane.
            at_pits = (i - self.pit[1]) % len(self.road) <= self.pit[2] and np.sum((c - self.road[i]) * self.left[i]) * self.pit[0] > 0
            if o.min() < (-1.3 if at_pits else 0.6) or o.min() > far:
                continue
            if at_pits:
                r = self._clear_of_lane(r, i)
                c = np.array(r[:2])
            if kind == "shed" and r[3] > 34 and d < 75 and min(i, len(self.road) - i) * self.ds < 260 and r[4] < 26:
                along = abs(math.cos(r[2] - math.atan2(*(self.road[(i + 1) % len(self.road)] - self.road[i])[::-1])))
                if along > 0.95:
                    kind = "garages"                    # long, beside the start straight and in line with it
            row = {"k": kind, "r": R(r[:2]) + [round(r[2], 4)] + R(r[3:]), "to": R(self.road[i]), "d": round(float(o.min()), 1)}
            if h:
                row["h"] = h
            if abs(_area(p)) < 0.88 * r[3] * r[4]:
                q = p if _area(p) > 0 else p[::-1]
                row["p"] = [R(a) for a in q]
            builds.append(row)
        lines = {}
        for g in ("hedge", "fence", "wall"):
            lines[g] = []
            for _, ll in self.site.get(g, []):
                p = self.xy(ll)
                s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
                if s[-1] < 4:
                    continue
                at = np.linspace(0, s[-1], max(2, int(s[-1] / 5.0) + 1))
                q = np.c_[np.interp(at, s, p[:, 0]), np.interp(at, s, p[:, 1])]
                ok = (off(q) > 2.0) & (off(q) < far) & self._in(q, each=True) & ~np.array([self._at(self.paved, a) for a in q])
                run = []
                for a, good in zip(q, ok):
                    if good:
                        run.append(R(a))
                    if (not good or a is q[-1]) and run:
                        if len(run) > 1:
                            lines[g].append(run)
                        run = []
        trees = [self.xy([ll])[0] for ll in self.spots["tree"]]
        for _, ll in self.site.get("trees", []):
            p = self.xy(ll)
            s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
            for a in np.arange(0, s[-1], 7.0):
                trees.append(np.array([np.interp(a, s, p[:, 0]), np.interp(a, s, p[:, 1])]))
        trees = [R(q) for q in trees if self._in(np.atleast_2d(q)) and off(q)[0] > 2.0]
        lamps = [R(q) for q in (self.xy([ll])[0] for ll in self.spots["lamp"]) if self._in(np.atleast_2d(q)) and 1.0 < off(q)[0] < far]
        water = []
        for _, ll in self.site.get("water", []):
            p = self.xy(ll)[:-1]
            if len(p) > 2 and abs(_area(p)) > 60 and self._in(p) and off(p).min() > 0.5:
                water.append([R(a) for a in p])
        return {"buildings": builds, **lines, "trees": trees, "lamps": lamps, "water": water, "bridges": self._bridges()}

    # ------------------------------------------------------------------------------- made up: extra stands, parked cars --

    def _free(self, c, yaw, ln, wd, masks, every=1.5):
        """True if a rectangle touches none of the masks and lies inside the map."""
        u, w = np.array([math.cos(yaw), math.sin(yaw)]), np.array([-math.sin(yaw), math.cos(yaw)])
        a, b = np.meshgrid(np.arange(-ln / 2, ln / 2 + 0.1, every), np.arange(-wd / 2, wd / 2 + 0.1, every))
        q = c + a.ravel()[:, None] * u + b.ravel()[:, None] * w
        if not self._in(q):
            return False
        i, j = ((q[:, 0] - self.rect[0]) / self.px).astype(int), ((q[:, 1] - self.rect[1]) / self.px).astype(int)
        return not any(m[j, i].any() for m in masks)

    def extra_stands(self, reach_l, reach_r, curv, pit_side, taken, most=6, every=2):
        """MADE UP: open stands where the map has room and none near: opposite the pits, then outside the tightest bends."""
        n, out = len(self.road), []
        water = self._mask(polys=("water",))
        masks = (self.built, self.wood, water, self.zone, self.paved)
        have = [np.array(b["r"][:2]) for b in taken if b["k"] == "stand"]
        spots = [(k % n, -pit_side) for k in range(0, int(120 / self.ds), 6)] + [(-k % n, -pit_side) for k in range(6, int(160 / self.ds), 6)]
        order = np.argsort(-np.abs(curv))
        spots += [(int((i + 10) % n), -1 if curv[i] > 0 else 1) for i in order[: n // 3: 7]]
        for i, side in spots:
            row = reach_l if side > 0 else reach_r
            r = row[(i // every) % len(row)]
            if r < 5 or len(out) >= most:
                continue
            f = self.road[(i + 4) % n] - self.road[i - 4]
            yaw = math.atan2(f[1], f[0])
            c = self.road[i] + side * self.left[i] * (self.half + r + 9.0)
            if any(np.hypot(*(c - h)) < (55 if len(out) < 2 else 190) for h in have):
                continue
            ln = next((v for v in (46.0, 34.0, 24.0) if self._free(c, yaw, v + 3, 9.5, masks)), 0)
            if ln:
                have.append(c)
                d, j = self.tree.query(c)
                out.append({"k": "stand", "r": [round(float(c[0]), 1), round(float(c[1]), 1), round(math.remainder(yaw, math.pi), 4), ln, 7.5],
                            "to": [round(float(v), 1) for v in self.road[j]], "d": round(float(d - self.half - r - 4), 1), "made_up": 1})
        return out

    def parked(self, centre, yaw, builds):
        """MADE UP: cars, vans, lorries, campers and tents: rows on the tarmac areas of the map and on open ground behind the pits.
        [x, y, yaw, kind]: 0 car, 1 van, 2 race lorry with awning, 3 camper, 4 tent."""
        area = self._mask(polys=("paved", "runoff"))
        roads = self._mask(lines=("road", "dirt"))
        water = self._mask(polys=("water",))
        full = self.built.copy()
        for b in builds:
            if b.get("made_up"):
                full |= self._box_mask(b["r"])
        rng, out = np.random.default_rng(7), []
        u, w = np.array([math.cos(yaw), math.sin(yaw)]), np.array([-math.sin(yaw), math.cos(yaw)])
        used = np.zeros_like(full)
        count = [0] * 5
        for hard in (True, False):
            cells = [(math.hypot(a * 9, b * 14), a, b) for a in range(-46, 47) for b in range(-30, 31)]
            for far, a, b in sorted(cells):
                c = centre + u * a * 9.0 + w * b * 14.0
                if far > (420 if hard else 190):
                    break
                kind = int(rng.choice([0, 0, 0, 1, 2] if hard else [0, 1, 3, 4, 4]))
                if rng.random() < (0.35 if hard else 0.62) or count[kind] >= (170, 50, 16, 24, 40)[kind]:
                    continue
                size = ((5.0, 5.0), (6.0, 3.0), (8.5, 13.5), (7.5, 3.5), (4.0, 4.0))[kind]
                base = (self.zone, self.wood, water, full, used, roads)
                if not self._free(c, yaw, *size, base) or (hard and not self._free(c, yaw, *size, (~area,))):
                    continue
                for off in ((-1.35, 1.35) if kind == 0 else (0.0,)):
                    p = c + u * off
                    turn = yaw + (math.pi / 2 if kind in (0, 2) else 0) + (math.pi if rng.random() < 0.5 else 0) + rng.normal(0, 0.03)
                    out.append([round(float(p[0]), 1), round(float(p[1]), 1), round(math.remainder(turn, 2 * math.pi), 3), kind])
                    count[kind] += 1
                used |= self._box_mask([*c, yaw, size[0] + 1, size[1] + 1])
        return out

    def _clear_of_lane(self, r, i):
        """A long bent building is stored as one box, which can stick out over the lane: take that much off its front."""
        u, w = np.array([math.cos(r[2]), math.sin(r[2])]), np.array([-math.sin(r[2]), math.cos(r[2])])
        if np.dot(w, self.left[i]) * self.pit[0] < 0:
            w = -w                                          # w points away from the track
        if abs(np.dot(w, self.left[i])) < 0.8:
            return r                                        # end on to the track
        q = self.lane_poly - np.array(r[:2])
        over = q[np.abs(q @ u) < r[3] / 2 + 0.5] @ w + r[4] / 2 + 0.5
        cut = float(over.max()) if len(over) else 0.0
        if cut <= 0 or cut > r[4] - 4.0:
            return r
        c = np.array(r[:2]) + w * cut / 2
        return [float(c[0]), float(c[1]), r[2], r[3], r[4] - cut, *r[5:]]

    def _box_mask(self, r):
        c, s, a, b = math.cos(r[2]), math.sin(r[2]), r[3] / 2, r[4] / 2
        q = [(r[0] + c * x - s * y, r[1] + s * x + c * y) for x, y in ((-a, -b), (a, -b), (a, b), (-a, b))]
        im = Image.new("1", self.size)
        ImageDraw.Draw(im).polygon(self._pix(q), fill=1)
        return np.array(im, dtype=bool)

    def _in(self, p, each=False):
        x0, y0, x1, y1 = self.rect
        ok = (p[:, 0] > x0 + 8) & (p[:, 0] < x1 - 8) & (p[:, 1] > y0 + 8) & (p[:, 1] < y1 - 8)
        return ok if each else bool(ok.all())

    def _bridges(self):
        """Bridges of other ways over the lap: sample index, direction of the deck, width."""
        out, n = [], len(self.road)
        for w, ll in self.site.get("bridge", []):
            p = self.xy(ll)
            for a, b in zip(p, p[1:]):
                e = b - a
                for i in self.tree.query_ball_point((a + b) / 2, np.hypot(*e) / 2 + self.ds):
                    f = self.road[(i + 1) % n] - self.road[i]
                    den = e[0] * f[1] - e[1] * f[0]
                    if abs(den) < 0.35 * np.hypot(*e) * np.hypot(*f):
                        continue
                    r = self.road[i] - a
                    t, u = (r[0] * f[1] - r[1] * f[0]) / den, (r[0] * e[1] - r[1] * e[0]) / den
                    if 0 <= t <= 1 and 0 <= u < 1 and all(min(abs(i - o[0]), n - abs(i - o[0])) * self.ds > 15 for o in out):
                        out.append([i, round(math.atan2(e[1], e[0]), 4), min(float(w), 9.0)])
        return [{"i": int(i), "yaw": y, "w": w} for i, y, w in out]
