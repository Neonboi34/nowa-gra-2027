import argparse
import json
import os
import sys
import time

import osmium

LINE_KINDS = {"river", "stream", "canal", "ditch", "drain"}
KEEP_TAGS = ("name", "waterway", "natural", "water", "wetland", "landuse", "width", "tunnel", "culvert", "intermittent",
             "seasonal", "layer", "boat", "salt", "tidal", "covered", "location")
FOUNTAIN_WATER = {"fountain", "reflecting_pool"}


def parse_width(v):
    if not v:
        return 0.0
    s = str(v).lower().replace("m", "").replace(",", ".").strip()
    try:
        return float(s.split()[0])
    except (ValueError, IndexError):
        return 0.0


def area_kind(t):
    if t.get("amenity") == "fountain" or t.get("water") in FOUNTAIN_WATER:
        return None
    if t.get("natural") == "wetland":
        return "wetland"
    if t.get("natural") == "water" or t.get("waterway") == "riverbank" or t.get("landuse") in ("reservoir", "basin"):
        return "water"
    return None


def keep_tags(t):
    return {k: t[k] for k in KEEP_TAGS if k in t}


class Handler(osmium.SimpleHandler):
    def __init__(self, bbox):
        super().__init__()
        self.bbox = bbox
        self.lines = []
        self.areas = []
        self.counts = {}

    def hit(self, lats, lons):
        s, w, n, e = self.bbox
        return max(lats) >= s and min(lats) <= n and max(lons) >= w and min(lons) <= e

    def way(self, o):
        t = o.tags
        wt = t.get("waterway")
        if wt not in LINE_KINDS:
            return
        if wt in ("ditch", "drain") and not t.get("name") and parse_width(t.get("width")) < 2.0:
            return
        pts = [(n.lat, n.lon) for n in o.nodes if n.location.valid()]
        if len(pts) < 2:
            return
        if not self.hit([p[0] for p in pts], [p[1] for p in pts]):
            return
        tags = {k.k: k.v for k in t}
        self.lines.append({"id": o.id, "kind": wt, "tags": keep_tags(tags),
                           "pts": [[round(la, 7), round(lo, 7)] for la, lo in pts]})
        self.counts["line_" + wt] = self.counts.get("line_" + wt, 0) + 1

    def area(self, a):
        if not len(a.tags):
            return
        tags = {k.k: k.v for k in a.tags}
        kind = area_kind(tags)
        if kind is None:
            return
        oid = ("w" if a.from_way() else "r") + str(a.orig_id())
        for outer in a.outer_rings():
            ring = [(n.lat, n.lon) for n in outer][:-1]
            if len(ring) < 3:
                continue
            if not self.hit([p[0] for p in ring], [p[1] for p in ring]):
                continue
            holes = []
            for inner in a.inner_rings(outer):
                h = [(n.lat, n.lon) for n in inner][:-1]
                if len(h) >= 3:
                    holes.append([[round(la, 7), round(lo, 7)] for la, lo in h])
            sub = tags.get("wetland") if kind == "wetland" else (tags.get("water") or tags.get("landuse") or tags.get("waterway"))
            key = "%s_%s" % (kind, sub or "none")
            self.counts[key] = self.counts.get(key, 0) + 1
            self.areas.append({"id": oid, "cls": kind, "tags": keep_tags(tags),
                               "ring": [[round(la, 7), round(lo, 7)] for la, lo in ring], "holes": holes})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "cache", "pbf", "podlaskie-latest.osm.pbf"))
    ap.add_argument("--bbox", required=True, help="south,west,north,east")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    t0 = time.time()
    bbox = [float(v) for v in args.bbox.split(",")]
    h = Handler(bbox)
    h.apply_file(args.pbf, locations=True)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump({"lines": h.lines, "areas": h.areas}, f, separators=(",", ":"), ensure_ascii=False)
    print("lines", len(h.lines), "areas", len(h.areas), round(time.time() - t0, 1), "s", flush=True)
    for k in sorted(h.counts):
        print(" ", k, h.counts[k], flush=True)


if __name__ == "__main__":
    main()
