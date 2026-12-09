import argparse
import json
import os
import time

from shapely.geometry import LineString, box

POWER_LINES = {"line", "minor_line", "cable"}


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
    window = box(b[1], b[0], b[3], b[2])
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
    elements = load("main.json")
    support_ids = set()
    support_coords = set()

    def crosses(pts):
        return len(pts) >= 2 and window.intersects(LineString([(p["lon"], p["lat"]) for p in pts]))

    for el in elements:
        t = el.get("tags", {})
        if el["type"] == "node":
            if t.get("place") in ("city", "town") or inside(b, el["lat"], el["lon"]):
                out.append(el)
        elif el["type"] == "way":
            geometry = el["geometry"]
            is_power_line = t.get("power") in POWER_LINES
            if any_in(b, geometry) or (is_power_line and crosses(geometry)):
                out.append(el)
                if is_power_line:
                    if "nodes" in el:
                        support_ids.update(el["nodes"])
                    else:
                        support_coords.update((p["lat"], p["lon"]) for p in geometry)
        elif el["type"] == "relation":
            if t.get("boundary") == "administrative":
                continue
            if any(any_in(b, mem["geometry"]) or
                   (t.get("power") == "substation" and crosses(mem["geometry"])) for mem in el["members"]):
                out.append(el)
    retained_nodes = {el["id"] for el in out if el["type"] == "node"}
    out.extend(el for el in elements if el["type"] == "node" and el["id"] not in retained_nodes
               and el.get("tags", {}).get("power") in {"pole", "tower", "portal", "transformer"}
               and (el["id"] in support_ids or (el["lat"], el["lon"]) in support_coords))
    del elements
    dump("main.json", out)
    dump("buildings.json", [el for el in load("buildings.json") if inside(b, el["center"]["lat"], el["center"]["lon"])])
    dump("signals.json", [el for el in load("signals.json") if inside(b, el["lat"], el["lon"])])


if __name__ == "__main__":
    main()
