import argparse
import json
import math
import os
import sys
import time

import osmium

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from geo import to_real
from warp import centers_from_places

RURAL_ROADS = {"motorway", "trunk", "primary", "secondary", "tertiary",
               "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link"}
URBAN_ROADS = RURAL_ROADS | {"residential", "unclassified", "living_street", "pedestrian", "footway", "path",
                             "cycleway", "service", "track", "steps"}
RURAL_LANDUSE = {"forest", "farmland", "meadow", "basin", "reservoir"}
RURAL_NATURAL = {"water", "wood", "wetland"}
URBAN_LEISURE = {"park", "garden", "pitch", "playground"}
RAIL = {"rail", "light_rail", "narrow_gauge"}
CENTER_PLACES = {"city", "town"}
LABEL_PLACES = {"suburb", "quarter", "neighbourhood"}
POWER = {"line", "minor_line", "cable", "tower", "pole", "substation", "transformer", "portal"}


def parse_pop(t):
    try:
        return int(float(str(t.get("population", "0")).replace(" ", "")))
    except ValueError:
        return 0


class Zones:
    def __init__(self, centers, margin):
        self.c = [(c.x, c.z, c.rt + margin) for c in centers]
        self.cell = 4000.0
        self.grid = {}
        for i, (x, z, r) in enumerate(self.c):
            for gx in range(int(math.floor((x - r) / self.cell)), int(math.floor((x + r) / self.cell)) + 1):
                for gz in range(int(math.floor((z - r) / self.cell)), int(math.floor((z + r) / self.cell)) + 1):
                    self.grid.setdefault((gx, gz), []).append(i)

    def inside(self, x, z, pad=0.0):
        for i in self.grid.get((int(math.floor(x / self.cell)), int(math.floor(z / self.cell))), ()):
            cx, cz, r = self.c[i]
            if math.hypot(x - cx, z - cz) <= r + pad:
                return True
        return False

    def touches(self, minx, minz, maxx, maxz):
        for cx, cz, r in self.c:
            dx = max(minx - cx, 0.0, cx - maxx)
            dz = max(minz - cz, 0.0, cz - maxz)
            if dx * dx + dz * dz <= r * r:
                return True
        return False


def geom_of(w):
    out = []
    for n in w.nodes:
        if n.location.valid():
            out.append({"lat": round(n.location.lat, 7), "lon": round(n.location.lon, 7)})
    return out


def tags_of(o):
    return {t.k: t.v for t in o.tags}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", required=True)
    ap.add_argument("--boundary", default="województwo podlaskie")
    ap.add_argument("--out", required=True)
    ap.add_argument("--margin", type=float, default=400.0)
    args = ap.parse_args()
    t0 = time.time()

    places, labels, rels = [], [], {}
    boundary_ways = {}
    rel_members = {}
    for o in osmium.FileProcessor(args.pbf, osmium.osm.NODE | osmium.osm.RELATION):
        if o.is_node():
            t = o.tags
            pl = t.get("place")
            if pl in CENTER_PLACES and t.get("name"):
                places.append({"id": o.id, "lat": o.location.lat, "lon": o.location.lon, "tags": tags_of(o)})
            elif pl in LABEL_PLACES and t.get("name"):
                labels.append({"id": o.id, "lat": o.location.lat, "lon": o.location.lon, "tags": tags_of(o)})
            continue
        t = tags_of(o)
        if t.get("boundary") == "administrative" and t.get("admin_level") == "4" and t.get("name") == args.boundary:
            for m in o.members:
                if m.type == "w":
                    boundary_ways[m.ref] = m.role
            rels[o.id] = {"type": "relation", "id": o.id, "tags": t, "boundary": True}
            continue
        if t.get("type") != "multipolygon":
            continue
        if (t.get("power") in POWER or t.get("natural") in RURAL_NATURAL
                or t.get("landuse") or t.get("leisure") in URBAN_LEISURE or t.get("amenity") == "parking"):
            mem = [(m.ref, m.role) for m in o.members if m.type == "w"]
            rels[o.id] = {"type": "relation", "id": o.id, "tags": t, "mem": mem}
            for ref, _ in mem:
                rel_members.setdefault(ref, []).append(o.id)
    print("pass1 places", len(places), "labels", len(labels), "relations", len(rels), "boundary ways",
          len(boundary_ways), round(time.time() - t0, 1), "s", flush=True)

    real = []
    for p in places:
        x, z = to_real(p["lat"], p["lon"])
        real.append({"name": p["tags"]["name"], "type": p["tags"]["place"], "x": x, "z": z,
                     "population": parse_pop(p["tags"])})
    centers = centers_from_places(real)
    zones = Zones(centers, args.margin)
    print("centers", len(centers), flush=True)

    way_geo = {}
    power = {}
    main_ways, bld, sig, counts = [], [], [], {}
    proc = osmium.FileProcessor(args.pbf, osmium.osm.NODE | osmium.osm.WAY).with_locations()
    for o in proc:
        if o.is_node():
            t = o.tags
            if not len(t):
                continue
            if t.get("power") in POWER:
                power["node", o.id] = {"type": "node", "id": o.id, "lat": o.location.lat,
                                      "lon": o.location.lon, "tags": tags_of(o)}
            hw = t.get("highway")
            rw = t.get("railway")
            if (rw in ("station", "halt") or hw in ("bus_stop", "traffic_signals") or t.get("crossing") == "traffic_signals"
                    or t.get("barrier") in ("gate", "lift_gate", "swing_gate")):
                x, z = to_real(o.location.lat, o.location.lon)
                if rw in ("station", "halt") or zones.inside(x, z):
                    rec = {"type": "node", "id": o.id, "lat": o.location.lat, "lon": o.location.lon, "tags": tags_of(o)}
                    if hw == "traffic_signals" or t.get("crossing") == "traffic_signals":
                        sig.append(rec)
                    else:
                        main_ways.append(rec)
            continue
        wid = o.id
        if wid in boundary_ways or wid in rel_members:
            way_geo[wid] = geom_of(o)
        t = o.tags
        if not len(t):
            continue
        if t.get("power") in POWER:
            g = way_geo[wid] if wid in way_geo else geom_of(o)
            if len(g) >= 2:
                power["way", wid] = {"type": "way", "id": wid, "tags": tags_of(o), "geometry": g,
                                    "nodes": [n.ref for n in o.nodes if n.location.valid()]}
        hw = t.get("highway")
        keep = None
        if "building" in t:
            g = geom_of(o)
            if len(g) >= 3:
                lat = sum(p["lat"] for p in g) / len(g)
                lon = sum(p["lon"] for p in g) / len(g)
                x, z = to_real(lat, lon)
                if zones.inside(x, z):
                    bt = {k: v for k, v in ((k, t.get(k)) for k in ("building", "building:levels")) if v}
                    bld.append({"type": "way", "id": wid, "center": {"lat": round(lat, 7), "lon": round(lon, 7)}, "tags": bt})
            continue
        if hw is not None:
            if hw in RURAL_ROADS:
                keep = "road"
            elif hw in URBAN_ROADS:
                keep = "uroad"
        elif t.get("railway") in RAIL:
            keep = "rail"
        elif t.get("waterway") in ("river", "canal"):
            keep = "river"
        elif t.get("waterway") == "stream":
            keep = "ustream"
        elif t.get("natural") in RURAL_NATURAL or t.get("landuse") in RURAL_LANDUSE:
            keep = "land"
        elif "landuse" in t or t.get("leisure") in URBAN_LEISURE or t.get("amenity") == "parking":
            keep = "uland"
        if keep is None:
            continue
        g = geom_of(o)
        if len(g) < 2:
            continue
        if keep[0] == "u":
            pts = [to_real(p["lat"], p["lon"]) for p in (g[0], g[len(g) // 2], g[-1])]
            xs = [p[0] for p in pts]
            zs = [p[1] for p in pts]
            if keep == "uland":
                if not zones.touches(min(xs), min(zs), max(xs), max(zs)):
                    continue
            elif not any(zones.inside(x, z) for x, z in pts):
                continue
        counts[keep] = counts.get(keep, 0) + 1
        main_ways.append({"type": "way", "id": wid, "tags": tags_of(o), "geometry": g})
    print("pass2", counts, "buildings", len(bld), "signals", len(sig),
          round(time.time() - t0, 1), "s", flush=True)

    out_rels = []
    boundary = None
    for rid, r in rels.items():
        if r.get("boundary"):
            members = [{"type": "way", "ref": ref, "role": role, "geometry": way_geo.get(ref, [])}
                       for ref, role in boundary_ways.items()]
            boundary = {"type": "relation", "id": rid, "tags": r["tags"], "members": members}
            continue
        mem = [{"type": "way", "ref": ref, "role": role, "geometry": way_geo.get(ref, [])} for ref, role in r["mem"]]
        if not any(m["geometry"] for m in mem):
            continue
        t = r["tags"]
        rural = t.get("natural") in RURAL_NATURAL or t.get("landuse") in RURAL_LANDUSE
        if not rural and t.get("power") not in POWER:
            lats = [p["lat"] for m in mem for p in m["geometry"]]
            lons = [p["lon"] for m in mem for p in m["geometry"]]
            a = to_real(min(lats), min(lons))
            b = to_real(max(lats), max(lons))
            if not zones.touches(min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1])):
                continue
        out_rels.append({"type": "relation", "id": rid, "tags": t, "members": mem})
    if boundary is None:
        sys.exit("boundary relation not found: " + args.boundary)

    place_nodes = [{"type": "node", "id": p["id"], "lat": p["lat"], "lon": p["lon"], "tags": p["tags"]} for p in places]
    for p in labels:
        x, z = to_real(p["lat"], p["lon"])
        if zones.inside(x, z):
            place_nodes.append({"type": "node", "id": p["id"], "lat": p["lat"], "lon": p["lon"], "tags": p["tags"]})
    os.makedirs(args.out, exist_ok=True)

    def dump(name, els):
        path = os.path.join(args.out, name)
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"elements": els}, f, separators=(",", ":"), ensure_ascii=False)
        print(name, len(els), round(os.path.getsize(path) / 1e6, 1), "MB", flush=True)

    main = place_nodes + main_ways
    for i, el in enumerate(main):
        main[i] = power.pop((el["type"], el["id"]), el)
    dump("main.json", main + list(power.values()) + out_rels + [boundary])
    dump("buildings.json", bld)
    dump("signals.json", sig)
    print("done", round(time.time() - t0, 1), "s", flush=True)


if __name__ == "__main__":
    main()
