"""Extract the proving-ground boundary and its roads from an OpenStreetMap file.

Usage:  python -I tools/track/osm_site_extract.py [path/to/file.osm]

Input   track/source/osm/vale_pg_area.osm   (OSM API 0.6 `map` call, bbox
        -0.565,52.015,-0.495,52.06; downloaded 2026-12-18).
        © OpenStreetMap contributors, Open Database Licence (ODbL) 1.0.
Output  track/source/osm/vale_pg_osm_bng.json  - boundary polygon and every
        highway way that touches the site (boundary + MARGIN_M), converted to
        British National Grid (EPSG:27700) metres, with its OSM tags.

This is a derived database under the ODbL: keep the attribution with it.
"""
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import numpy as np
from matplotlib.path import Path as MplPath
from pyproj import Transformer

ROOT = Path(__file__).resolve().parents[2]
OSM = ROOT / "track/source/osm/vale_pg_area.osm"
OUT = ROOT / "track/source/osm/vale_pg_osm_bng.json"
SITE_WAY_ID = "4941210"   # landuse=industrial, alt_name "Millbrook Proving Ground"
MARGIN_M = 60.0           # keep roads that run just outside the fence line
KEEP_TAGS = ("highway", "name", "surface", "lanes", "width", "oneway", "access",
             "service", "tracktype", "junction", "bridge", "tunnel", "layer", "sport", "area")


def main(argv):
    src = Path(argv[1]) if len(argv) > 1 else OSM
    root = ET.parse(src).getroot()
    tf = Transformer.from_crs(4326, 27700, always_xy=True)
    nodes = {}
    for n in root.iter("node"):
        nodes[n.get("id")] = tf.transform(float(n.get("lon")), float(n.get("lat")))

    ways = {}
    for w in root.iter("way"):
        tags = {t.get("k"): t.get("v") for t in w.iter("tag")}
        refs = [nd.get("ref") for nd in w.findall("nd") if nd.get("ref") in nodes]
        ways[w.get("id")] = (tags, refs)

    btags, brefs = ways[SITE_WAY_ID]
    boundary = np.array([nodes[r] for r in brefs])
    poly = MplPath(boundary)

    roads = []
    for wid, (tags, refs) in ways.items():
        if "highway" not in tags or len(refs) < 2:
            continue
        pts = np.array([nodes[r] for r in refs])
        inside = poly.contains_points(pts, radius=MARGIN_M) | poly.contains_points(pts, radius=-MARGIN_M)
        if not inside.any():
            continue
        roads.append({
            "osm_id": int(wid),
            "tags": {k: v for k, v in tags.items() if k in KEEP_TAGS},
            "node_ids": [int(r) for r in refs],
            "en": np.round(pts, 2).tolist(),
            "frac_inside": round(float(inside.mean()), 3),
        })

    out = {
        "attribution": "© OpenStreetMap contributors. Open Database Licence (ODbL) 1.0. https://www.openstreetmap.org/copyright",
        "source_file": src.name,
        "crs": "EPSG:27700 (British National Grid), metres",
        "site_way_id": int(SITE_WAY_ID),
        "site_tags": btags,
        "boundary_en": np.round(boundary, 2).tolist(),
        "roads": roads,
    }
    OUT.write_text(json.dumps(out) + "\n", encoding="utf-8")
    kinds = {}
    for r in roads:
        kinds[r["tags"]["highway"]] = kinds.get(r["tags"]["highway"], 0) + 1
    print(f"boundary {len(boundary)} pts; {len(roads)} highway ways: {kinds}")
    print(f"wrote {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
