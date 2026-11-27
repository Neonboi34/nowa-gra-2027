import argparse
import json
import os
import time


def inside(b, lat, lon):
    return b[0] <= lat <= b[2] and b[1] <= lon <= b[3]


def any_in(b, pts):
    return any(inside(b, p["lat"], p["lon"]) for p in pts)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src-dir", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--bbox", required=True, help="south,west,north,east")
    ap.add_argument("--margin", type=float, default=0.02, help="degrees")
    args = ap.parse_args()
    t0 = time.time()
    s, w, n, e = [float(v) for v in args.bbox.split(",")]
    m = args.margin
    b = (s - m, w - m * 1.6, n + m, e + m * 1.6)
    os.makedirs(args.out, exist_ok=True)

    def load(name):
        with open(os.path.join(args.src_dir, name), encoding="utf-8") as f:
            return json.load(f)["elements"]

    def dump(name, els):
        path = os.path.join(args.out, name)
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"elements": els}, f, separators=(",", ":"), ensure_ascii=False)
        print(name, len(els), round(os.path.getsize(path) / 1e6, 1), "MB", round(time.time() - t0, 1), "s", flush=True)

    out = []
    for el in load("main.json"):
        t = el.get("tags", {})
        if el["type"] == "node":
            if t.get("place") in ("city", "town") or inside(b, el["lat"], el["lon"]):
                out.append(el)
        elif el["type"] == "way":
            if any_in(b, el["geometry"]):
                out.append(el)
        elif el["type"] == "relation":
            if t.get("boundary") == "administrative":
                continue
            if any(any_in(b, mem["geometry"]) for mem in el["members"]):
                out.append(el)
    dump("main.json", out)
    dump("buildings.json", [el for el in load("buildings.json") if inside(b, el["center"]["lat"], el["center"]["lon"])])
    dump("signals.json", [el for el in load("signals.json") if inside(b, el["lat"], el["lon"])])


if __name__ == "__main__":
    main()
