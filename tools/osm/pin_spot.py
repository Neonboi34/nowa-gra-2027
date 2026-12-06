import argparse
import base64
import gzip
import io
import json
import math
import os
import sys

import numpy as np
import shapely
from PIL import Image
from shapely.affinity import translate
from shapely.geometry import Point, Polygon, box
from shapely.ops import unary_union

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from geo import to_real
import pins as pins_mod

CHUNK = 256.0
EXTRA_KEYS = ("rf", "st", "lm", "lk", "rel", "hx")


def load_chunk(region_dir, cx, cz):
    path = os.path.join(region_dir, "chunks", "c_%d_%d.json.gz" % (cx, cz))
    if not os.path.exists(path):
        return None
    with open(path, "rb") as f:
        return json.loads(gzip.decompress(f.read()).decode("utf-8"))


def chunks_around(region_dir, bounds):
    minx, minz, maxx, maxz = bounds
    out = []
    for cx in range(int(math.floor(minx / CHUNK)), int(math.floor(maxx / CHUNK)) + 1):
        for cz in range(int(math.floor(minz / CHUNK)), int(math.floor(maxz / CHUNK)) + 1):
            d = load_chunk(region_dir, cx, cz)
            if d is not None:
                out.append(d)
    return out


def latlon(x, z):
    lat, lon = 53.0, 23.3
    for _ in range(60):
        ex, ez = to_real(lat, lon)
        dx, dz = x - ex, z - ez
        if math.hypot(dx, dz) < 1e-7:
            break
        h = 1e-6
        ax, az = to_real(lat + h, lon)
        bx, bz = to_real(lat, lon + h)
        a = np.array([[(ax - ex) / h, (bx - ex) / h], [(az - ez) / h, (bz - ez) / h]])
        d = np.linalg.solve(a, np.array([dx, dz]))
        lat += float(d[0])
        lon += float(d[1])
    return lat, lon


def ring_of(poly):
    return [[round(x, 3), round(z, 3)] for x, z in list(poly.exterior.coords)[:-1]]


def make_polygon(chunks, seed, max_radius, anchor):
    win = box(seed[0] - 90, seed[1] - 90, seed[0] + 90, seed[1] + 90)
    paved = []
    for d in chunks:
        ox, oz = d["origin"]
        for layer in ("road", "sidewalk"):
            paved.extend(pins_mod.tri_polys(d["layers"].get(layer, []), ox, oz))
    union = unary_union(paved).intersection(win)
    free = win.difference(union)
    pt = Point(seed)
    comp = None
    for g in pins_mod._polys(free):
        if g.contains(pt):
            comp = g
    if comp is None:
        raise SystemExit("seed point is not in free ground between roads and sidewalks")
    comp = Polygon(comp.exterior).buffer(-0.05).simplify(0.05)
    comp = max(pins_mod._polys(comp), key=lambda g: g.area)
    cut = comp.intersection(Point(anchor).buffer(max_radius, quad_segs=32))
    cut = max(pins_mod._polys(cut), key=lambda g: g.area)
    return Polygon(cut.exterior), union


def building_entry(b, ox, oz):
    e = {"r": [round(ox + b["r"][i] if i % 2 == 0 else oz + b["r"][i], 4) for i in range(len(b["r"]))],
         "t": [round(ox + b["t"][i] if i % 2 == 0 else oz + b["t"][i], 4) for i in range(len(b["t"]))],
         "h": b["h"], "k": b["k"], "hs": pins_mod.hs_of(b["r"])}
    for k in EXTRA_KEYS:
        if k in b:
            e[k] = b[k]
    if "tw" in b:
        e["tw"] = [round(ox + b["tw"][0], 4), round(oz + b["tw"][1], 4), b["tw"][2]]
    return e


def splat_patch(chunks, poly):
    minx, minz, maxx, maxz = poly.bounds
    x0, z0 = int(math.floor(minx)), int(math.floor(minz))
    x1, z1 = int(math.ceil(maxx)), int(math.ceil(maxz))
    w, h = x1 - x0, z1 - z0
    imgs = {}
    for d in chunks:
        if "splat" in d:
            imgs[(d["cx"], d["cz"])] = Image.open(io.BytesIO(base64.b64decode(d["splat"]))).convert("RGB").load()
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = out.load()
    xs = np.arange(w) + x0 + 0.5
    zs = np.arange(h) + z0 + 0.5
    gx, gz = np.meshgrid(xs, zs)
    inside = shapely.contains_xy(poly, gx.ravel(), gz.ravel()).reshape(h, w)
    n = 0
    for j in range(h):
        for i in range(w):
            if not inside[j, i]:
                continue
            ax, az = x0 + i, z0 + j
            key = (int(math.floor(ax / CHUNK)), int(math.floor(az / CHUNK)))
            im = imgs.get(key)
            if im is None:
                continue
            r, g, b = im[ax - key[0] * int(CHUNK), az - key[1] * int(CHUNK)]
            px[i, j] = (r, g, b, 255)
            n += 1
    buf = io.BytesIO()
    out.save(buf, "PNG", optimize=True)
    return {"x0": x0, "z0": z0, "w": w, "h": h, "px": n, "png": base64.b64encode(buf.getvalue()).decode("ascii")}


def poly_out(g, tol=0.01):
    out = []
    for q in pins_mod._polys(g.simplify(tol)):
        if q.area < 0.01:
            continue
        out.append({"x": [[round(x, 3), round(z, 3)] for x, z in q.exterior.coords],
                    "h": [[[round(x, 3), round(z, 3)] for x, z in r.coords] for r in q.interiors]})
    return out


def road_slice(a, anchor):
    with open(os.path.join(a.region_dir, "roads.json"), encoding="utf-8") as f:
        rj = json.load(f)
    disc = Point(anchor).buffer(a.slice_radius, quad_segs=32)
    shapely.prepare(disc)
    from shapely.geometry import LineString
    ids = {}
    nodes = []
    edges = []
    for e in rj["edges"]:
        if not LineString(e["pts"]).intersects(disc):
            continue
        ne = dict(e)
        for k in ("a", "b"):
            if e[k] not in ids:
                ids[e[k]] = len(nodes)
                nodes.append(list(rj["nodes"][e[k]]))
            ne[k] = ids[e[k]]
        edges.append(ne)
    islands = [i for i in rj["islands"] if disc.contains(Point(i[0], i[1]))]
    parking = [s_ for s_ in rj["parking"] if disc.contains(Point(s_[0], s_[1]))]
    chunks = chunks_around(a.region_dir, (anchor[0] - a.slice_radius - 5, anchor[1] - a.slice_radius - 5,
                                          anchor[0] + a.slice_radius + 5, anchor[1] + a.slice_radius + 5))
    ground = {}
    for name in ("road", "sidewalk", "curb", "marks"):
        polys = []
        for d in chunks:
            polys.extend(pins_mod.tri_polys(d["layers"].get(name, []), d["origin"][0], d["origin"][1]))
        u = unary_union(polys).intersection(disc) if polys else Polygon()
        ground[name] = poly_out(u)
    print("slice edges", len(edges), "nodes", len(nodes), "islands", len(islands), "parking", len(parking),
          {k: len(v) for k, v in ground.items()})
    return {"radius": a.slice_radius, "nodes": nodes, "edges": edges, "islands": islands, "parking": parking}, ground


def create(a):
    if a.plazas:
        import warp as warp_mod
        names = [n.strip() for n in a.plazas.split(",")]
        warp_mod.PLAZAS[:] = [p_ for p_ in warp_mod.PLAZAS if p_["name"] in names]
    warp = pins_mod.warp_from_src(a.src)
    seed = [float(v) for v in a.seed.split(",")]
    anchor = [float(v) for v in a.anchor.split(",")]
    chunks = chunks_around(a.region_dir, (seed[0] - 130, seed[1] - 130, seed[0] + 130, seed[1] + 130))
    poly, paved_union = make_polygon(chunks, seed, a.max_radius, anchor)
    print("polygon area m2", round(poly.area), "bounds", [round(v, 1) for v in poly.bounds], "vertices", len(poly.exterior.coords) - 1)
    shapely.prepare(poly)
    blds, props, trees = [], [], []
    layer_hits = {}
    for d in chunks:
        ox, oz = d["origin"]
        for b in d["buildings"]:
            ring = Polygon([(ox + b["r"][i], oz + b["r"][i + 1]) for i in range(0, len(b["r"]), 2)])
            if poly.contains(ring.centroid):
                blds.append(building_entry(b, ox, oz))
        for p_ in d["props"]:
            if poly.contains(Point(ox + p_[0], oz + p_[1])):
                props.append({"e": [round(ox + p_[0], 4), round(oz + p_[1], 4)] + p_[2:], "o": [p_[0], p_[1]]})
        for t in d["trees"]:
            if poly.contains(Point(ox + t[0], oz + t[1])):
                trees.append({"e": [round(ox + t[0], 4), round(oz + t[1], 4)] + t[2:], "o": [t[0], t[1]]})
        for name, flat in d["layers"].items():
            if name in ("road", "sidewalk", "curb", "marks"):
                continue
            n = sum(1 for g in pins_mod.tri_polys(flat, ox, oz) if g.intersects(poly) and g.intersection(poly).area > 0.05)
            if n:
                layer_hits[name] = layer_hits.get(name, 0) + n
    print("buildings", len(blds), "props", len(props), "trees", len(trees), "other ground layer triangles in polygon", layer_hits)
    kinds = {}
    for p_ in props:
        kinds[p_["e"][3]] = kinds.get(p_["e"][3], 0) + 1
    print("prop kinds", dict(sorted(kinds.items())))
    reach = poly.buffer(pins_mod.PAVED_REACH)
    paved = paved_union.intersection(reach)
    paved_out = [{"x": [[round(x, 3), round(z, 3)] for x, z in g.exterior.coords],
                  "h": [[[round(x, 3), round(z, 3)] for x, z in r.coords] for r in g.interiors]}
                 for g in pins_mod._polys(paved)]
    real = pins_mod.invert(warp, anchor[0], anchor[1])
    fx, fz = warp.point(*real)
    ll = latlon(*real)
    print("anchor real", [round(v, 3) for v in real], "latlon", [round(v, 7) for v in ll],
          "forward residual m", round(math.hypot(fx - anchor[0], fz - anchor[1]), 9))
    pin = {
        "name": a.name,
        "source": a.region_dir.replace("\\", "/"),
        "note": "game coordinates of the committed region at pin time; anchor.real is the PUWG real position (geo.to_real frame) that maps to anchor.game under the old warp",
        "anchor": {"real": [round(real[0], 6), round(real[1], 6)], "latlon": [round(ll[0], 8), round(ll[1], 8)],
                   "game": anchor},
        "polygon": ring_of(poly),
        "buildings": blds,
        "props": props,
        "trees": trees,
        "splat": splat_patch(chunks, poly),
        "paved": paved_out,
        "ground_layers_in_polygon": layer_hits,
    }
    pin["slice"], pin["ground"] = road_slice(a, anchor)
    os.makedirs(a.out, exist_ok=True)
    path = os.path.join(a.out, a.name + ".json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(pin, f, separators=(",", ":"), ensure_ascii=False)
    print("wrote", path, round(os.path.getsize(path) / 1024, 1), "KB")


def key(it, nd=2):
    return tuple(round(v, nd) if isinstance(v, float) else v for v in it)


def check(a):
    with open(a.pin, encoding="utf-8") as f:
        pin = json.load(f)
    if a.delta:
        dx, dz = [float(v) for v in a.delta.split(",")]
    else:
        warp = pins_mod.warp_from_src(a.src)
        dx, dz = pins_mod.delta_of(pin, warp)
    print("delta", round(dx, 4), round(dz, 4))
    poly = translate(Polygon(pin["polygon"]), dx, dz)
    shapely.prepare(poly)
    chunks = chunks_around(a.region_dir, poly.bounds)
    got_b, got_p, got_t = [], [], []
    for d in chunks:
        ox, oz = d["origin"]
        for b in d["buildings"]:
            ring = Polygon([(ox + b["r"][i], oz + b["r"][i + 1]) for i in range(0, len(b["r"]), 2)])
            if poly.contains(ring.centroid):
                e = building_entry(b, ox, oz)
                got_b.append(e)
        for p_ in d["props"]:
            if poly.contains(Point(ox + p_[0], oz + p_[1])):
                got_p.append([ox + p_[0], oz + p_[1]] + p_[2:])
        for t in d["trees"]:
            if poly.contains(Point(ox + t[0], oz + t[1])):
                got_t.append([ox + t[0], oz + t[1]] + t[2:])
    tol = 0.011

    def match(want, got, label):
        want = [list(w) for w in want]
        used = [False] * len(got)
        missing = []
        for w in want:
            best = None
            for i, g in enumerate(got):
                if used[i] or len(g) != len(w) or g[3] != w[3]:
                    continue
                if abs(g[0] - w[0]) > tol or abs(g[1] - w[1]) > tol:
                    continue
                if all(abs(g[k] - w[k]) <= 1e-6 if isinstance(w[k], float) else g[k] == w[k] for k in range(2, len(w))):
                    best = i
                    break
            if best is None:
                missing.append(w)
            else:
                used[best] = True
        extra = [g for g, u in zip(got, used) if not u]
        print(label, "pinned", len(want), "found", len(got), "missing", len(missing), "extra", len(extra))
        for m in missing[:8]:
            print("  missing", m)
        for m in extra[:8]:
            print("  extra", [round(v, 2) if isinstance(v, float) else v for v in m])
        return len(missing) + len(extra)

    bad = 0
    want_p = [[e["e"][0] + dx, e["e"][1] + dz] + e["e"][2:] for e in pin["props"]]
    want_t = [[e["e"][0] + dx, e["e"][1] + dz] + e["e"][2:] for e in pin["trees"]]
    bad += match(want_p, got_p, "prop")
    bad += match(want_t, got_t, "tree")
    want_b = []
    for e in pin["buildings"]:
        r = [e["r"][i] + (dx if i % 2 == 0 else dz) for i in range(len(e["r"]))]
        want_b.append(r + [e["h"], e["k"]])
    got_bl = [e["r"] + [e["h"], e["k"]] for e in got_b]
    used = [False] * len(got_bl)
    mb = 0
    for w in want_b:
        hit = None
        for i, g in enumerate(got_bl):
            if used[i] or len(g) != len(w) or g[-1] != w[-1] or g[-2] != w[-2]:
                continue
            if all(abs(g[k] - w[k]) <= tol for k in range(len(w) - 2)):
                hit = i
                break
        if hit is None:
            mb += 1
        else:
            used[hit] = True
    eb = used.count(False)
    print("building pinned", len(want_b), "found", len(got_bl), "missing", mb, "extra", eb)
    bad += mb + eb
    sp = pin["splat"]
    base_px = 0
    diff_px = 0
    sx, sz = int(round(dx)), int(round(dz))
    pimg = Image.open(io.BytesIO(base64.b64decode(sp["png"]))).convert("RGBA").load()
    imgs = {(d["cx"], d["cz"]): Image.open(io.BytesIO(base64.b64decode(d["splat"]))).convert("RGB").load() for d in chunks if "splat" in d}
    for j in range(sp["h"]):
        for i in range(sp["w"]):
            r, g, b, al = pimg[i, j]
            if al != 255:
                continue
            ax, az = sp["x0"] + i + sx, sp["z0"] + j + sz
            k = (int(math.floor(ax / CHUNK)), int(math.floor(az / CHUNK)))
            im = imgs.get(k)
            if im is None:
                continue
            base_px += 1
            v = im[ax - k[0] * int(CHUNK), az - k[1] * int(CHUNK)]
            if max(abs(v[0] - r), abs(v[1] - g), abs(v[2] - b)) > a.splat_tol:
                diff_px += 1
    print("splat pixels", base_px, "different (> %d)" % a.splat_tol, diff_px)
    bad += diff_px
    sl = pin.get("slice")
    if sl:
        ax, az = pin["anchor"]["game"]
        disc = Point(ax + dx, az + dz).buffer(sl["radius"], quad_segs=32)
        sc = chunks_around(a.region_dir, disc.bounds)
        for name in ("road", "sidewalk"):
            got = []
            for d in sc:
                got.extend(pins_mod.tri_polys(d["layers"].get(name, []), d["origin"][0], d["origin"][1]))
            got = unary_union(got).intersection(disc) if got else Polygon()
            want = []
            for g in pin["ground"][name]:
                q = Polygon(g["x"], g.get("h", []))
                want.append(translate(q if q.is_valid else q.buffer(0), dx, dz))
            want = unary_union(want).intersection(disc) if want else Polygon()
            sym = got.symmetric_difference(want).area
            print("slice", name, "area", round(want.area, 1), "symmetric difference m2", round(sym, 2))
            if sym > a.slice_tol:
                bad += 1
    print("RESULT", "IDENTICAL" if bad == 0 else "DIFFERENT (%d)" % bad)
    return 0 if bad == 0 else 1


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("create")
    c.add_argument("--name", required=True)
    c.add_argument("--region-dir", default="game/data/worlds/normal/podlasie_south")
    c.add_argument("--src", default="tools/osm/cache/south/main.json")
    c.add_argument("--seed", required=True, help="x,z of a ground point inside the block to pin")
    c.add_argument("--anchor", required=True, help="x,z old game position of the anchor")
    c.add_argument("--max-radius", type=float, default=45.0)
    c.add_argument("--plazas", default="", help="comma separated PLAZAS names that were active when the committed data was built")
    c.add_argument("--slice-radius", type=float, default=70.0)
    c.add_argument("--out", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "pins"))
    k = sub.add_parser("check")
    k.add_argument("pin")
    k.add_argument("region_dir")
    k.add_argument("--src", default="tools/osm/cache/south/main.json")
    k.add_argument("--delta", default="")
    k.add_argument("--slice-tol", type=float, default=5.0)
    k.add_argument("--splat-tol", type=int, default=0)
    a = ap.parse_args()
    if a.cmd == "create":
        create(a)
    else:
        sys.exit(check(a))


if __name__ == "__main__":
    main()
