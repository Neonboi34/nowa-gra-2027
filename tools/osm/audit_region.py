import glob
import gzip
import json
import math
import os
import sys

import numpy as np
import shapely
from shapely import STRtree
from shapely.ops import unary_union

GATE, FENCE, WALL, SIGN, HEDGE, FOUNTAIN, PICKET, CROSS, SHRINE = 11, 12, 13, 24, 26, 27, 37, 38, 18
SECTION_LEN = {GATE: 3.4, FENCE: 2.5, WALL: 2.5, HEDGE: 2.0, PICKET: 2.5}
SECTION_KINDS = (GATE, FENCE, WALL, HEDGE, PICKET)
KIND_NAMES = {0: "bench", 1: "lamp", 2: "bench2", 3: "bush", 4: "flowers", 5: "bin", 27: "fountain", 28: "statue",
              29: "cafe", 30: "planter", 31: "rack", 32: "bollard", 33: "plaza_lamp", 34: "info"}
WATER_PROPS = (0, 1, 2, 3, 4, 5, 28, 29, 30, 31, 32, 33, 34)
GARDEN_FP = {40: (2.5, 1.5), 41: (3.0, 1.5), 42: (2.1, 0.6), 43: (1.0, 0.6), 44: (1.3, 1.3), 45: (0.45, 0.45), 46: (0.6, 0.6),
             47: (1.3, 0.85), 48: (0.4, 0.4), 50: (1.45, 2.4), 51: (1.35, 2.25), 52: (2.6, 2.4), 53: (0.5, 0.5)}
GARDEN_NAMES = {40: "veg_bed", 41: "greenhouse", 42: "wash_line", 43: "doghouse", 44: "garden_set", 45: "rain_barrel", 46: "compost",
                47: "swing", 48: "garden_deco", 50: "garage_brick", 51: "garage_tin", 52: "garage_double", 53: "decor_slot"}
ARCHETYPES = ("farmer", "gardener", "family", "handyman", "dog_lover", "griller", "neglected", "rich")


def tris(flat, ox, oz):
    if not flat:
        return []
    a = np.asarray(flat, dtype=float).reshape(-1, 3, 2)
    a[:, :, 0] += ox
    a[:, :, 1] += oz
    return list(shapely.polygons(a))


def load(region_dir):
    layers = {}
    trees, props, builds, garden, plots = [], [], [], [], []
    for fn in sorted(glob.glob(os.path.join(region_dir, "chunks", "c_*.json.gz"))):
        with gzip.open(fn, "rt", encoding="utf-8") as f:
            d = json.load(f)
        ox, oz = d["origin"]
        for name, flat in d["layers"].items():
            layers.setdefault(name, []).extend(tris(flat, ox, oz))
        for t in d["trees"]:
            trees.append((t[0] + ox, t[1] + oz, t[2] if len(t) > 2 else 2.0))
        for p in d["props"]:
            props.append((p[0] + ox, p[1] + oz, p[2], p[3]))
            if p[3] in GARDEN_FP:
                garden.append((p[0] + ox, p[1] + oz, p[2], p[3], p[4] if len(p) > 4 else 0))
        for b in d["buildings"]:
            r = np.asarray(b["r"], dtype=float).reshape(-1, 2)
            r[:, 0] += ox
            r[:, 1] += oz
            if len(r) >= 3:
                builds.append(shapely.Polygon(r).buffer(0))
            if "wt" in b:
                plots.append((b["wt"], b.get("ar", -1), b.get("st", "")))
    return layers, trees, props, builds, garden, plots


def parts_of(polys):
    if not polys:
        return []
    g = unary_union(polys)
    return [p for p in shapely.get_parts(g) if p.geom_type == "Polygon" and not p.is_empty]


class Index:
    def __init__(self, polys):
        self.polys = np.array(polys, dtype=object)
        self.tree = STRtree(self.polys) if len(polys) else None

    def near_points(self, pts, dist):
        if self.tree is None or len(pts) == 0:
            return np.zeros(0, dtype=int)
        hit = self.tree.query(pts, predicate="dwithin", distance=dist)
        return np.unique(hit[0])

    def overlap_lines(self, lines, min_len):
        out = np.zeros(len(lines), dtype=bool)
        if self.tree is None or len(lines) == 0:
            return out
        qi, ti = self.tree.query(lines, predicate="intersects")
        if len(qi) == 0:
            return out
        inter = shapely.intersection(lines[qi], self.polys[ti])
        ln = shapely.length(inter)
        tot = np.zeros(len(lines))
        np.add.at(tot, qi, ln)
        return tot > min_len


def area_overlap(a, b):
    if not a or not b:
        return 0.0
    ga, gb = unary_union(a), unary_union(b)
    try:
        return float(ga.intersection(gb).area)
    except shapely.errors.GEOSException:
        pass
    tot = 0.0
    tree = STRtree(list(b))
    for pa in a:
        for j in tree.query(pa, predicate="intersects"):
            try:
                tot += pa.intersection(b[j]).area
            except shapely.errors.GEOSException:
                pass
    return tot


def main():
    region_dir = sys.argv[1]
    layers, trees, props, builds, garden, plots = load(region_dir)
    water = Index(parts_of(layers.get("water", [])))
    road = Index(layers.get("road", []))
    side = Index(parts_of(layers.get("sidewalk", [])))
    plaza = Index(parts_of(layers.get("plaza", [])))
    bld = Index(builds)
    print("region", region_dir)
    print("chunk polygons", {k: len(v) for k, v in layers.items() if v}, "trees", len(trees), "props", len(props),
          "buildings", len(builds))

    tp = shapely.points([(t[0], t[1]) for t in trees]) if trees else np.zeros(0, dtype=object)
    tw_in = water.near_points(tp, 0.0)
    tw_15 = water.near_points(tp, 1.5)
    tw_crown = 0
    if len(trees):
        for i in tw_15:
            if water.near_points(tp[i:i + 1], max(1.5, 0.5 * trees[i][2])).size:
                tw_crown += 1
    print("trees in water", len(tw_in), "| within 1.5 m of water", len(tw_15), "| within max(1.5, 0.5*crown)", tw_crown)

    pr = [p for p in props if p[3] in WATER_PROPS]
    pp = shapely.points([(p[0], p[1]) for p in pr]) if pr else np.zeros(0, dtype=object)
    pw_in = water.near_points(pp, 0.0)
    pw_10 = water.near_points(pp, 1.0)
    pw_12 = water.near_points(pp, 1.2)
    print("props (bench/lamp/bin/bush/statue/plaza kinds) in water", len(pw_in), "| within 1.0 m", len(pw_10),
          "| within 1.2 m", len(pw_12))
    by_kind = {}
    for i in pw_12:
        k = KIND_NAMES.get(pr[i][3], str(pr[i][3]))
        by_kind[k] = by_kind.get(k, 0) + 1
    print("  within 1.2 m by kind", by_kind)
    fo = [p for p in props if p[3] == FOUNTAIN]
    print("fountains", len(fo))

    for label, kk in (("crosses", CROSS), ("shrines", SHRINE)):
        vs = [p for p in props if p[3] == kk]
        vp = shapely.points([(p[0], p[1]) for p in vs]) if vs else np.zeros(0, dtype=object)
        print(label, len(vs), "| within 1.2 m of road", len(road.near_points(vp, 1.2)), "| near sidewalk 0.5", len(side.near_points(vp, 0.5)),
              "| near water 1.2", len(water.near_points(vp, 1.2)), "| near building 1.0", len(bld.near_points(vp, 1.0)))

    sec = [p for p in props if p[3] in SECTION_KINDS]
    lines = []
    for x, z, yaw, k in sec:
        h = SECTION_LEN[k] * 0.5
        dx, dz = math.cos(yaw) * h, -math.sin(yaw) * h
        lines.append(shapely.LineString([(x - dx, z - dz), (x + dx, z + dz)]))
    lines = np.array(lines, dtype=object)
    kinds = np.array([p[3] for p in sec])
    print("fence-like sections", {n: int((kinds == k).sum()) for k, n in ((GATE, "gate"), (FENCE, "fence"), (WALL, "wall"), (HEDGE, "hedge"), (PICKET, "picket"))})
    for name, ix in (("road", road), ("sidewalk", side), ("plaza", plaza), ("building", bld), ("water", water)):
        m = ix.overlap_lines(lines, 0.2)
        det = {n: int((m & (kinds == k)).sum()) for k, n in ((GATE, "gate"), (FENCE, "fence"), (WALL, "wall"), (HEDGE, "hedge"), (PICKET, "picket"))}
        print("sections overlapping %s (>0.2 m):" % name, int(m.sum()), det)

    fl = np.array([l for l, k in zip(lines, kinds) if k in (GATE, FENCE, WALL, PICKET)], dtype=object)
    if len(fl) > 1:
        tr = STRtree(fl)
        a, b = tr.query(fl, predicate="crosses")
        cr = int((a < b).sum())
        sel = a < b
        pts_ = shapely.intersection(fl[a[sel]], fl[b[sel]])
        deep = 0
        for p_, la, lb in zip(pts_, fl[a[sel]], fl[b[sel]]):
            if p_.geom_type != "Point":
                continue
            ok_ = True
            for ln_ in (la, lb):
                s_ = ln_.project(p_)
                if min(s_, ln_.length - s_) < 0.7:
                    ok_ = False
            deep += ok_
        print("fence/wall/gate crossings away from section ends (>0.7 m):", deep)
        a2, b2 = tr.query(fl, predicate="intersects")
        sel = a2 < b2
        ln = shapely.length(shapely.intersection(fl[a2[sel]], fl[b2[sel]]))
        ov = int((ln > 0.3).sum())
        print("fence/wall/gate section pairs crossing:", cr, "| collinear overlapping > 0.3 m:", ov)
    hl = np.array([l for l, k in zip(lines, kinds) if k == HEDGE], dtype=object)
    if len(hl) > 1:
        tr = STRtree(hl)
        a, b = tr.query(hl, predicate="crosses")
        print("hedge section pairs crossing:", int((a < b).sum()))

    print("gravel/sidewalk overlap m2: %.1f" % area_overlap(layers.get("gravel", []), layers.get("sidewalk", [])),
          "| gravel/plaza %.1f" % area_overlap(layers.get("gravel", []), layers.get("plaza", [])),
          "| gravel area %.0f" % (unary_union(layers["gravel"]).area if layers.get("gravel") else 0.0),
          "| flower/gravel %.1f" % area_overlap(layers.get("flower", []), layers.get("gravel", [])),
          "| sidewalk/road %.1f" % area_overlap(layers.get("sidewalk", []), layers.get("road", [])))

    sg = [p for p in props if p[3] == SIGN]
    sp = shapely.points([(p[0], p[1]) for p in sg]) if sg else np.zeros(0, dtype=object)
    print("signs", len(sg), "| within 1.0 m of road", len(road.near_points(sp, 1.0)), "| within 2.0 m",
          len(road.near_points(sp, 2.0)))
    print("trees within 1.0 m of road", len(road.near_points(tp, 1.0)), "| within 2.0 m", len(road.near_points(tp, 2.0)),
          "| within 1.5 m", len(road.near_points(tp, 1.5)))
    garden_audit(garden, road, side, plaza, water, bld, tp, lines)
    plot_audit(plots, garden, layers)


def plot_audit(plots, garden, layers):
    tiers = [0] * 5
    arch = {}
    for wt, ar, st in plots:
        tiers[wt] += 1
        name = ARCHETYPES[ar] if 0 <= ar < len(ARCHETYPES) else "none"
        arch[name] = arch.get(name, 0) + 1
    tot = max(1, len(plots))
    print("plots: residential with tier", len(plots), "tiers", tiers, ["%.0f%%" % (100.0 * t / tot) for t in tiers])
    print("plots: archetypes", arch)
    by_tier = {}
    for wt, ar, st in plots:
        by_tier.setdefault(st or "city", [0] * 5)[wt] += 1
    print("plots: tiers by setting", by_tier)
    kinds = {GARDEN_NAMES[k]: sum(1 for g in garden if g[3] == k) for k in (50, 51, 52, 53)}
    print("plots: garages and decor slots", kinds, "| driveway triangles", len(layers.get("parking_concrete", [])))


def garden_audit(garden, road, side, plaza, water, bld, tp, fence_lines):
    cnt = {}
    for g in garden:
        cnt[GARDEN_NAMES[g[3]]] = cnt.get(GARDEN_NAMES[g[3]], 0) + 1
    print("garden items", len(garden), cnt)
    if not garden:
        return
    fps = []
    for x, z, yaw, k, var in garden:
        hx, hz = GARDEN_FP[k]
        if k == 47 and var == 1:
            hx = hz = 1.6
        c, s = math.cos(yaw), math.sin(yaw)
        fps.append(shapely.Polygon([(x + c * lx + s * lz, z - s * lx + c * lz) for lx, lz in ((-hx, -hz), (hx, -hz), (hx, hz), (-hx, hz))]))
    fps = np.array(fps, dtype=object)
    res = {}
    for name, ix in (("road", road), ("sidewalk", side), ("plaza", plaza), ("water", water), ("building", bld)):
        if ix.tree is None:
            res[name] = 0
            continue
        qi, ti = ix.tree.query(fps, predicate="intersects")
        if len(qi) == 0:
            res[name] = 0
            continue
        inter = shapely.area(shapely.intersection(fps[qi], ix.polys[ti]))
        tot = np.zeros(len(fps))
        np.add.at(tot, qi, inter)
        res[name] = int((tot > 0.05).sum())
    qi = bld.tree.query(fps, predicate="dwithin", distance=1.0)[0] if bld.tree is not None else np.zeros(0, dtype=int)
    res["building<1.0m"] = int(len(np.unique(qi)))
    print("garden footprints overlapping (>0.05 m2):", res)
    tr = STRtree(fps)
    a, b = tr.query(fps, predicate="intersects")
    sel = a < b
    print("garden footprint pairs overlapping:", int(sel.sum()))
    if len(tp):
        qi, ti = STRtree(fps).query(tp, predicate="dwithin", distance=0.0)
        print("trees inside garden footprints:", int(len(np.unique(qi))))
    if len(fence_lines):
        qi, ti = tr.query(fence_lines, predicate="dwithin", distance=0.3)
        print("fence/gate sections within 0.3 m of a garden footprint:", int(len(np.unique(qi))))


if __name__ == "__main__":
    main()
