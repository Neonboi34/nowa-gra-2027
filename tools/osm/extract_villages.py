import argparse
import json
import os
import time

import osmium

KINDS = {"village", "hamlet"}


def parse_pop(v):
    try:
        return int(float(str(v or "0").replace(" ", "")))
    except ValueError:
        return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", required=True)
    ap.add_argument("--bbox", required=True, help="south,west,north,east")
    ap.add_argument("--margin", type=float, default=0.02, help="degrees")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    t0 = time.time()
    s, w, n, e = [float(v) for v in args.bbox.split(",")]
    m = args.margin
    out = []
    for o in osmium.FileProcessor(args.pbf, osmium.osm.NODE):
        t = o.tags
        kind = t.get("place")
        if kind not in KINDS or not t.get("name"):
            continue
        lat, lon = o.location.lat, o.location.lon
        if not (s - m <= lat <= n + m and w - m * 1.6 <= lon <= e + m * 1.6):
            continue
        out.append({"name": t.get("name"), "type": kind, "lat": round(lat, 7), "lon": round(lon, 7),
                    "population": parse_pop(t.get("population"))})
    out.sort(key=lambda p: (p["type"], p["name"]))
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump({"elements": out}, f, separators=(",", ":"), ensure_ascii=False)
    counts = {}
    for p in out:
        counts[p["type"]] = counts.get(p["type"], 0) + 1
    print("places", len(out), counts, round(time.time() - t0, 1), "s", flush=True)


if __name__ == "__main__":
    main()
