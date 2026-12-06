import argparse
import json
import math
import os
import sys
import time

import osmium

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from geo import to_real

CLASSES = {"residential", "unclassified", "living_street"}
KEEP_TAGS = ("highway", "name", "oneway", "junction", "surface", "lanes", "access", "area")
CELL = 0.05


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", required=True)
    ap.add_argument("--villages", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--radius", type=float, default=3000.0, help="real metres around a village node")
    ap.add_argument("--bbox", default="", help="south,west,north,east (optional)")
    ap.add_argument("--margin", type=float, default=0.02, help="degrees")
    args = ap.parse_args()
    t0 = time.time()
    with open(args.villages, encoding="utf-8") as f:
        vill = json.load(f)["elements"]
    box = None
    if args.bbox:
        s, w, n, e = [float(v) for v in args.bbox.split(",")]
        m = args.margin
        box = (s - m, w - m * 1.6, n + m, e + m * 1.6)
        vill = [v for v in vill if box[0] <= v["lat"] <= box[2] and box[1] <= v["lon"] <= box[3]]
    vreal = [to_real(v["lat"], v["lon"]) for v in vill]
    grid = {}
    for i, v in enumerate(vill):
        grid.setdefault((int(math.floor(v["lat"] / CELL)), int(math.floor(v["lon"] / CELL))), []).append(i)
    r2 = args.radius * args.radius

    def near_village(lat, lon, x, z):
        ci, cj = int(math.floor(lat / CELL)), int(math.floor(lon / CELL))
        for di in (-1, 0, 1):
            for dj in (-1, 0, 1):
                for i in grid.get((ci + di, cj + dj), ()):
                    vx, vz = vreal[i]
                    if (vx - x) ** 2 + (vz - z) ** 2 <= r2:
                        return True
        return False

    out = []
    seen = 0
    for o in osmium.FileProcessor(args.pbf, osmium.osm.NODE | osmium.osm.WAY).with_locations():
        if o.is_node():
            continue
        t = o.tags
        if t.get("highway") not in CLASSES or t.get("area") == "yes":
            continue
        seen += 1
        geom, ids = [], []
        for nd in o.nodes:
            if nd.location.valid():
                geom.append({"lat": round(nd.location.lat, 7), "lon": round(nd.location.lon, 7)})
                ids.append(nd.ref)
        if len(geom) < 2:
            continue
        if box is not None and not any(box[0] <= g["lat"] <= box[2] and box[1] <= g["lon"] <= box[3] for g in geom):
            continue
        hit = False
        for g in geom:
            x, z = to_real(g["lat"], g["lon"])
            if near_village(g["lat"], g["lon"], x, z):
                hit = True
                break
        if not hit:
            continue
        out.append({"type": "way", "id": o.id, "tags": {k: t.get(k) for k in KEEP_TAGS if t.get(k)},
                    "nodes": ids, "geometry": geom})
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump({"elements": out}, f, separators=(",", ":"), ensure_ascii=False)
    print("village roads", len(out), "of", seen, "minor ways, villages", len(vill), round(time.time() - t0, 1), "s", flush=True)


if __name__ == "__main__":
    main()
