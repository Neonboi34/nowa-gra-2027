import argparse
import json
import math
import os
import sys
import time

import osmium

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from geo import puwg92

CHURCH_B = {"church", "cathedral", "chapel", "synagogue", "mosque", "temple", "monastery"}
KEEP_TAGS = ("name", "amenity", "building", "historic", "tourism", "heritage", "religion", "denomination",
             "railway", "public_transport", "office", "wikidata", "building:levels", "height")
MIN_AREA = 120.0
MAX_AREA_NO_BUILDING = 15000.0


def classify(t):
    b = t.get("building")
    has_b = b is not None
    am = t.get("amenity")
    hi = t.get("historic")
    if am == "place_of_worship" and has_b or b in CHURCH_B or hi in ("church", "monastery"):
        return "church", has_b
    if am == "townhall" or (b in ("government", "civic", "public") and t.get("office") == "government"):
        return "townhall", has_b
    if b == "train_station" or (has_b and (t.get("railway") == "station" or t.get("public_transport") == "station")):
        return "station", has_b
    if am in ("theatre", "arts_centre", "library", "concert_hall") or t.get("tourism") == "museum":
        return "culture", has_b
    if hi in ("castle", "palace", "manor") or b in ("palace", "castle"):
        return "palace", has_b
    if am in ("university", "college") or b == "university":
        return "university", has_b
    if am == "hospital" and has_b:
        return "hospital", has_b
    if has_b and (t.get("heritage") or (hi == "building" and t.get("wikidata"))):
        return "heritage", has_b
    return None, has_b


def ring_area(pts):
    a = 0.0
    for i in range(len(pts)):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % len(pts)]
        a += x0 * y1 - x1 * y0
    return abs(a) * 0.5


class Handler(osmium.SimpleHandler):
    def __init__(self, bbox):
        super().__init__()
        self.bbox = bbox
        self.items = []
        self.seen = 0

    def area(self, a):
        t = a.tags
        if not len(t):
            return
        tags = {k.k: k.v for k in t}
        kind, has_b = classify(tags)
        if kind is None:
            return
        self.seen += 1
        best = None
        best_area = 0.0
        for ring in a.outer_rings():
            ll = [(n.lat, n.lon) for n in ring][:-1]
            if len(ll) < 3:
                continue
            pts = [puwg92(la, lo) for la, lo in ll]
            ar = ring_area(pts)
            if ar > best_area:
                best_area = ar
                best = ll
        if best is None or best_area < MIN_AREA:
            return
        if not has_b and best_area > MAX_AREA_NO_BUILDING:
            return
        if has_b and best_area > 60000.0:
            return
        s, w, n, e = self.bbox
        clat = sum(p[0] for p in best) / len(best)
        clon = sum(p[1] for p in best) / len(best)
        if not (s <= clat <= n and w <= clon <= e):
            return
        name = tags.get("name", "")
        wd = tags.get("wikidata", "")
        her = bool(tags.get("heritage"))
        score = 3 * bool(wd) + 2 * her + (1 if name else 0) + math.log10(best_area)
        oid = ("w" if a.from_way() else "r") + str(a.orig_id())
        self.items.append({
            "osm": oid, "name": name, "kind": kind, "score": round(score, 3), "wikidata": wd,
            "tags": {k: tags[k] for k in KEEP_TAGS if k in tags},
            "ring": [[round(la, 7), round(lo, 7)] for la, lo in best],
            "center": {"lat": round(clat, 7), "lon": round(clon, 7)},
        })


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
    items = sorted(h.items, key=lambda i: -i["score"])
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump({"elements": items}, f, separators=(",", ":"), ensure_ascii=False)
    counts = {}
    for i in items:
        counts[i["kind"]] = counts.get(i["kind"], 0) + 1
    print("candidates", len(items), counts, round(time.time() - t0, 1), "s", flush=True)
    for i in items[:25]:
        print(i["score"], i["kind"], i["osm"], i["name"], flush=True)


if __name__ == "__main__":
    main()
