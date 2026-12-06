import argparse
import glob
import gzip
import json
import os
import sys

import numpy as np
import shapely
from shapely.geometry import LineString, Polygon
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from geo import to_real


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("region_dir")
    ap.add_argument("--villages", required=True)
    ap.add_argument("--lod1", default="tools/osm/cache/gugik/lod1_podlasie_south.json.gz")
    ap.add_argument("--min-lod1", type=int, default=10)
    ap.add_argument("--name", default="Trześcianka")
    ap.add_argument("--top", type=int, default=10)
    args = ap.parse_args()
    with open(os.path.join(args.region_dir, "region.json"), encoding="utf-8") as f:
        reg = json.load(f)
    with open(os.path.join(args.region_dir, "roads.json"), encoding="utf-8") as f:
        roads = json.load(f)
    with open(args.villages, encoding="utf-8") as f:
        vfile = [v for v in json.load(f)["elements"] if v["type"] in ("village", "hamlet")]
    reals = {}
    for v in vfile:
        reals.setdefault((v["name"], v["type"]), []).append(to_real(v["lat"], v["lon"]))
    seen = {}
    vil = []
    for p in reg["places"]:
        if p["type"] not in ("village", "hamlet"):
            continue
        k = (p["name"], p["type"])
        i = seen.get(k, 0)
        seen[k] = i + 1
        if k in reals and i < len(reals[k]):
            vil.append((p["name"], p["type"], p["pos"], reals[k][i]))
    with gzip.open(args.lod1, "rt", encoding="utf-8") as f:
        rows = json.load(f)["buildings"]
    arr = np.array([(r[1], r[2], r[3]) for r in rows], dtype=float)
    del rows
    bx, bz, ba = arr[:, 0] - 500000.0, -(arr[:, 1] - 500000.0), arr[:, 2]
    keep = ba >= 25.0
    lt = STRtree(shapely.points(bx[keep], bz[keep]))
    polys = []
    nland = 0
    for fn in glob.glob(os.path.join(args.region_dir, "chunks", "*.json.gz")):
        with open(fn, "rb") as f:
            c = json.loads(gzip.decompress(f.read()))
        ox, oz = c["origin"]
        for b in c["buildings"]:
            if b["k"] == "landmark":
                nland += 1
                continue
            r = b["r"]
            polys.append(Polygon([(r[i] + ox, r[i + 1] + oz) for i in range(0, len(r), 2)]))
    gt = STRtree(polys) if polys else None
    vs_edges = [e for e in roads["edges"] if e.get("vs")]
    vs_lines = [LineString(e["pts"]) for e in vs_edges]
    vs_tree = STRtree(vs_lines) if vs_lines else None
    print("buildings (non-landmark)", len(polys), "landmarks", nland, "village-street edges", len(vs_edges),
          "length m", round(sum(g.length for g in vs_lines)))

    rows_v = []
    for name, typ, pos, real in vil:
        pt = shapely.points(real[0], real[1])
        idx = lt.query(pt, predicate="dwithin", distance=300.0)
        n = len(idx)
        if n < args.min_lod1:
            continue
        gp = shapely.points(pos[0], pos[1])
        n12 = len(gt.query(gp, predicate="dwithin", distance=12.0)) if gt else 0
        n40 = len(gt.query(gp, predicate="dwithin", distance=40.0)) if gt else 0
        dv = float(min(g.distance(gp) for g in vs_lines)) if vs_lines else -1.0
        rows_v.append((name, typ, n, n12, n40, dv))
    tot = len(rows_v)
    c12 = sum(1 for r in rows_v if r[3] >= 1)
    c40 = sum(1 for r in rows_v if r[4] >= 1)
    print("villages with >= %d LoD1 buildings within 300 m: %d" % (args.min_lod1, tot))
    if tot:
        print("  with >= 1 game building within 12 m: %d (%.0f%%)" % (c12, 100.0 * c12 / tot))
        print("  with >= 1 game building within 40 m: %d (%.0f%%)" % (c40, 100.0 * c40 / tot))
    print("name, type, lod1<=300m, game<=12m, game<=40m, dist to village street (m, -1 none)")
    for r in sorted(rows_v, key=lambda r: -r[2])[:args.top]:
        print("  %s, %s, %d, %d, %d, %.0f" % r)
    for r in rows_v:
        if r[0] == args.name:
            print("  >> %s, %s, %d, %d, %d, %.0f" % r)


if __name__ == "__main__":
    main()
