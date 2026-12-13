import argparse
import json
import os
import time

import osmium

PATH_HW = {"footway", "path", "pedestrian", "cycleway", "steps"}
ART_OK = {"statue", "sculpture", "bust"}
MEM_OK = {"statue", "bust"}
KEEP_PATH = ("highway", "surface", "width", "footway", "area", "tunnel", "bridge", "access", "indoor", "layer")
KEEP_TREE = ("leaf_type", "genus", "species", "denotation")
KEEP_GARDEN = ("garden:style", "garden:type", "name")


def ll(nodes):
    return [[round(n.lat, 7), round(n.lon, 7)] for n in nodes if n.location.valid()]


class Handler(osmium.SimpleHandler):
    def __init__(self, bbox):
        super().__init__()
        self.bbox = bbox
        self.items = []

    def inside(self, la, lo):
        s, w, n, e = self.bbox
        return s <= la <= n and w <= lo <= e

    def any_inside(self, pts):
        return any(self.inside(p[0], p[1]) for p in pts)

    def node(self, n):
        t = n.tags
        if not len(t) or not n.location.valid():
            return
        la, lo = n.location.lat, n.location.lon
        if not self.inside(la, lo):
            return
        tags = {k.k: k.v for k in t}
        c = [round(la, 7), round(lo, 7)]
        if tags.get("natural") == "tree":
            self.items.append({"k": "tree", "c": c, "tags": {k: tags[k] for k in KEEP_TREE if k in tags}})
        elif tags.get("amenity") == "fountain":
            self.items.append({"k": "fountain", "c": c})
        elif tags.get("tourism") == "artwork" and tags.get("artwork_type", "statue") in ART_OK:
            self.items.append({"k": "statue", "c": c})
        elif tags.get("historic") == "memorial" and tags.get("memorial") in MEM_OK:
            self.items.append({"k": "statue", "c": c})

    def way(self, w):
        t = w.tags
        if not len(t):
            return
        tags = {k.k: k.v for k in t}
        hw = tags.get("highway")
        kind = None
        if tags.get("barrier") == "hedge":
            kind = "hedge"
        elif tags.get("natural") == "tree_row":
            kind = "tree_row"
        elif tags.get("amenity") == "fountain":
            kind = "fountain"
        elif tags.get("landuse") == "flowerbed":
            kind = "flowerbed"
        elif tags.get("landuse") == "grass":
            kind = "grass"
        elif tags.get("leisure") == "garden":
            kind = "garden"
        elif tags.get("tourism") == "artwork" and tags.get("artwork_type", "statue") in ART_OK:
            kind = "statue"
        elif hw in PATH_HW:
            kind = "path"
        if kind is None:
            return
        try:
            pts = ll(w.nodes)
        except osmium.InvalidLocationError:
            return
        if len(pts) < 2 or not self.any_inside(pts):
            return
        closed = len(pts) >= 4 and pts[0] == pts[-1]
        it = {"k": kind, "pts": pts, "closed": closed}
        if kind == "path":
            it["tags"] = {k: tags[k] for k in KEEP_PATH if k in tags}
        elif kind == "tree_row":
            it["tags"] = {k: tags[k] for k in KEEP_TREE if k in tags}
        elif kind == "garden":
            it["tags"] = {k: tags[k] for k in KEEP_GARDEN if k in tags}
        self.items.append(it)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", required=True)
    ap.add_argument("--bbox", required=True, help="south,west,north,east")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    t0 = time.time()
    bbox = [float(v) for v in args.bbox.split(",")]
    h = Handler(bbox)
    h.apply_file(args.pbf, locations=True)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump({"elements": h.items}, f, separators=(",", ":"), ensure_ascii=False)
    counts = {}
    for i in h.items:
        counts[i["k"]] = counts.get(i["k"], 0) + 1
    print("parkdetail", len(h.items), counts, round(time.time() - t0, 1), "s", flush=True)


if __name__ == "__main__":
    main()
