import argparse
import json
import math
import os
import sys
import time

import osmium

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from geo import to_real
from warp import PLAZAS

MARGIN = 100.0
EAT = {"restaurant", "cafe", "pub", "bar", "ice_cream", "fast_food", "biergarten"}
ART_OK = {"statue", "sculpture", "bust", "installation", "fountain"}
LINE_KINDS = {"hedge", "tree_row", "flowerbed"}


def ll(nodes):
    return [[round(n.lat, 7), round(n.lon, 7)] for n in nodes if n.location.valid()]


class Handler(osmium.SimpleHandler):
    def __init__(self, zones):
        super().__init__()
        self.zones = zones
        self.items = []

    def near(self, lat, lon):
        x, z = to_real(lat, lon)
        for i, (cx, cz, r) in enumerate(self.zones):
            if math.hypot(x - cx, z - cz) <= r:
                return i
        return None

    def any_near(self, pts):
        for p in pts:
            i = self.near(p[0], p[1])
            if i is not None:
                return i
        return None

    def node(self, n):
        t = n.tags
        if not len(t) or not n.location.valid():
            return
        la, lo = n.location.lat, n.location.lon
        if self.near(la, lo) is None:
            return
        tags = {k.k: k.v for k in t}
        kind = None
        hw = tags.get("highway")
        am = tags.get("amenity")
        if hw == "street_lamp":
            kind = "lamp"
        elif am == "bench" or tags.get("leisure") == "picnic_table":
            kind = "bench"
        elif am == "waste_basket" or am == "waste_disposal":
            kind = "bin"
        elif tags.get("natural") == "tree":
            kind = "tree"
        elif tags.get("man_made") == "planter":
            kind = "planter"
        elif am == "fountain":
            kind = "fountain"
        elif am == "bicycle_parking":
            kind = "bike"
        elif tags.get("tourism") == "artwork" or tags.get("historic") == "memorial" or tags.get("historic") == "monument":
            kind = "art"
        elif tags.get("tourism") == "information":
            kind = "info"
        elif am in EAT:
            kind = "eat"
        elif tags.get("barrier") == "bollard":
            kind = "bollard"
        elif tags.get("entrance"):
            kind = "entrance"
        elif tags.get("leisure") == "outdoor_seating" or tags.get("outdoor_seating") == "yes":
            kind = "seating"
        if kind is None:
            return
        self.items.append({"k": kind, "id": "n%d" % n.id, "c": [round(la, 7), round(lo, 7)], "tags": tags})

    def way(self, w):
        t = w.tags
        if not len(t):
            return
        tags = {k.k: k.v for k in t}
        kind = None
        if tags.get("barrier") == "hedge":
            kind = "hedge"
        elif tags.get("natural") == "tree_row":
            kind = "tree_row"
        elif tags.get("amenity") == "fountain":
            kind = "fountain"
        elif tags.get("landuse") == "flowerbed" or tags.get("leisure") == "flowerbed":
            kind = "flowerbed"
        elif tags.get("man_made") == "planter":
            kind = "planter"
        elif tags.get("tourism") == "artwork" or tags.get("historic") in ("memorial", "monument"):
            kind = "art"
        elif tags.get("amenity") == "bench":
            kind = "bench"
        elif tags.get("amenity") == "bicycle_parking":
            kind = "bike"
        elif tags.get("barrier") == "bollard":
            kind = "bollard"
        elif tags.get("area:highway") in ("pedestrian", "footway"):
            kind = "square"
        elif tags.get("highway") == "street_lamp":
            kind = "lamp"
        if kind is None:
            return
        try:
            pts = ll(w.nodes)
        except osmium.InvalidLocationError:
            return
        if len(pts) < 2 or self.any_near(pts) is None:
            return
        closed = len(pts) >= 4 and pts[0] == pts[-1]
        it = {"k": kind, "id": "w%d" % w.id, "pts": pts, "closed": closed, "tags": tags}
        self.items.append(it)

    def area(self, a):
        t = a.tags
        if not len(t):
            return
        tags = {k.k: k.v for k in t}
        kind = None
        if "building" in tags:
            kind = "building"
        elif tags.get("place") == "square" or tags.get("highway") == "pedestrian":
            kind = "square"
        if kind is None:
            return
        oid = ("w" if a.from_way() else "r") + str(a.orig_id())
        for ring in a.outer_rings():
            outer = ll(ring)
            if len(outer) < 4 or self.any_near(outer) is None:
                continue
            holes = [ll(h) for h in a.inner_rings(ring)]
            self.items.append({"k": kind, "id": oid, "outer": outer, "holes": [h for h in holes if len(h) >= 4],
                               "tags": tags})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    t0 = time.time()
    from warp import Center
    zones = []
    for pl in PLAZAS:
        x, z = to_real(pl["lat"], pl["lon"])
        c = Center(pl["name"], x, z, 0.5, pl["core"], "plaza")
        zones.append((x, z, c.rt + MARGIN))
    h = Handler(zones)
    h.apply_file(args.pbf, locations=True)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump({"elements": h.items}, f, separators=(",", ":"), ensure_ascii=False)
    counts = {}
    for i in h.items:
        counts[i["k"]] = counts.get(i["k"], 0) + 1
    print("plazas", len(h.items), counts, round(time.time() - t0, 1), "s", flush=True)


if __name__ == "__main__":
    main()
