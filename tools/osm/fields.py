import math
import random

import numpy as np
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from shapely.strtree import STRtree

from warp import BASE

CROP_WEIGHTS = [18, 12, 8, 12, 6, 4, 6, 10, 10, 4, 3, 7]
CROP_NAMES = ["wheat", "rye", "barley", "maize", "potatoes", "rapeseed", "ploughed", "stubble", "clover", "buckwheat",
              "beet", "fallow"]
CROP_FILL = [(196, 164, 78), (178, 160, 112), (190, 172, 98), (66, 100, 46), (92, 110, 56), (150, 150, 86), (112, 84, 58),
             (200, 186, 136), (96, 134, 62), (206, 196, 200), (58, 90, 50), (126, 142, 78)]
OTHER_FIELD = ("farmyard", "orchard", "allotments", "greenhouse_horticulture", "plant_nursery", "vineyard")
MAX_SCALE = 0.08
ROAD_NEAR = 40.0
MIN_STRIP_AREA = 30.0
MIN_BLOCK_AREA = 150.0
MIN_THICK = 3.0
TREE_EVERY = 150.0
BALK_TREE_P = 0.3
CLOSE = 12.0
SHOULDER = 1.5
SPLIT_LEN = 460.0
SPLIT_MIN = 170.0
SPLIT_MAX = 300.0
TRACK = 3.0
BALK = 0.8
WIDTH_MIN = 6.0
WIDTH_MAX = 14.0
HOLE_MAX = 6000.0


def polys_of(el, real_points, relation_polys, as_polys):
    if el["type"] == "relation":
        return relation_polys(el)
    if el["type"] == "way":
        rp = real_points(el)
        if len(rp) < 4 or rp[0] != rp[-1]:
            return []
        p = Polygon(rp)
        if not p.is_valid:
            p = p.buffer(0)
        return as_polys(p)
    return []


def warp_polys(polys, mapper, prep_play):
    out = []
    for p in polys:
        c = p.representative_point()
        tol = min(25.0, max(4.0, 0.5 / mapper.warp.local_scale(c.x, c.y)))
        if p.area * BASE * BASE < 20.0:
            continue
        g = mapper.geom(p.simplify(tol), 30.0)
        if g.is_empty or not prep_play.intersects(g):
            continue
        if not g.is_valid:
            g = g.buffer(0)
        out.append(g)
    return out


def collect(elements, mapper, play, real_points, relation_polys, as_polys):
    farm, other = [], []
    for el in elements:
        lu = el.get("tags", {}).get("landuse")
        if lu == "farmland":
            farm.extend(polys_of(el, real_points, relation_polys, as_polys))
        elif lu in OTHER_FIELD:
            other.extend(polys_of(el, real_points, relation_polys, as_polys))
    prep = play.buffer(60)
    return warp_polys(farm, mapper, prep), warp_polys(other, mapper, prep)


def town_mask(mapper):
    discs = []
    for ct in mapper.warp.centers:
        if ct.kind == "plaza" or ct.s <= MAX_SCALE:
            continue
        rs = np.linspace(ct.rc, ct.rt, 400)
        ok = [r for r in rs if ct.scale_at(float(r)) <= MAX_SCALE]
        rthr = float(ok[0]) if ok else float(ct.rt)
        gr = float(ct.g(np.array([rthr]))[0])
        gx, gz = mapper.warp.game_center(ct)
        discs.append(Point(gx, gz).buffer(gr, quad_segs=16))
    return unary_union(discs) if discs else Polygon()


def axis_angle(c):
    rect = c.minimum_rotated_rectangle
    pts = list(rect.exterior.coords) if rect.geom_type == "Polygon" else list(c.convex_hull.exterior.coords)
    best, ang = -1.0, 0.0
    for k in range(len(pts) - 1):
        dx, dz = pts[k + 1][0] - pts[k][0], pts[k + 1][1] - pts[k][1]
        ln_ = math.hypot(dx, dz)
        if ln_ > best:
            best, ang = ln_, math.atan2(dz, dx)
    return ang % math.pi, best


def line_parts(g):
    if g.is_empty:
        return []
    if g.geom_type == "LineString":
        return [g]
    return [p for sub in getattr(g, "geoms", []) for p in line_parts(sub)]


def road_angle(c, etree, lines, widths, reach):
    if etree is None:
        return None
    buf = c.buffer(reach)
    best, ang = 0.0, None
    for i in etree.query(buf):
        for ln in line_parts(lines[int(i)].intersection(buf)):
            if ln.length < 12.0:
                continue
            score = ln.length * widths[int(i)]
            if score > best:
                a, b = ln.interpolate(0.0), ln.interpolate(ln.length)
                best, ang = score, (math.atan2(b.y - a.y, b.x - a.x) + math.pi * 0.5) % math.pi
    return ang


def pick_crop(rng, prev):
    k = rng.choices(range(len(CROP_WEIGHTS)), CROP_WEIGHTS)[0]
    while k == prev:
        k = rng.choices(range(len(CROP_WEIGHTS)), CROP_WEIGHTS)[0]
    return k


def clean_poly(p, thick):
    if p.is_empty:
        return p
    return p.buffer(-thick, quad_segs=2).buffer(thick, quad_segs=2)


def split_block(c, rng, as_polys, out, depth=0):
    ang, longest = axis_angle(c)
    if longest <= SPLIT_LEN:
        out.append(c)
        return
    rc = affinity.rotate(c, -ang, origin=(0, 0), use_radians=True)
    minu, minv, maxu, maxv = rc.bounds
    cuts = []
    u = minu + rng.uniform(SPLIT_MIN, SPLIT_MAX)
    while maxu - u > SPLIT_MIN * 0.8:
        cuts.append(u)
        u += rng.uniform(SPLIT_MIN, SPLIT_MAX)
    bounds = [minu - 1.0]
    for x in cuts:
        bounds.extend([x - TRACK * 0.5, x + TRACK * 0.5])
    bounds.append(maxu + 1.0)
    for k in range(0, len(bounds), 2):
        cell = rc.intersection(box(bounds[k], minv - 1.0, bounds[k + 1], maxv + 1.0))
        for q in as_polys(cell):
            g = affinity.rotate(q, ang, origin=(0, 0), use_radians=True)
            if depth < 1 and (maxv - minv) > SPLIT_LEN:
                split_block(g, rng, as_polys, out, depth + 1)
            else:
                out.append(g)


def cut_block(c, ang, rng, as_polys, stats):
    strips, trees = [], []
    rc = affinity.rotate(c, -ang, origin=(0, 0), use_radians=True)
    minu, minv, maxu, maxv = rc.bounds
    ca, sa = math.cos(ang), math.sin(ang)
    span = maxv - minv
    wb = rng.uniform(WIDTH_MIN + 1.0, WIDTH_MAX - 2.0)
    n = max(1, int(round((span + BALK) / (wb + BALK))))
    raw = [rng.uniform(0.85, 1.15) for _ in range(n)]
    k = (span - BALK * (n - 1)) / sum(raw)
    widths = [r * k for r in raw]
    v = minv
    prev = -1
    for i, w in enumerate(widths):
        v0 = v
        v += w + BALK
        part = rc.intersection(box(minu - 1.0, v0, maxu + 1.0, v0 + w))
        if part.is_empty:
            continue
        crop = pick_crop(rng, prev)
        used = False
        for p in as_polys(part):
            if p.area < MIN_STRIP_AREA or p.buffer(-MIN_THICK * 0.5, join_style=2).is_empty:
                continue
            ps = p.simplify(0.35)
            if ps.is_empty or not ps.is_valid:
                continue
            g = affinity.rotate(ps, ang, origin=(0, 0), use_radians=True)
            for q in as_polys(g):
                if q.area < MIN_STRIP_AREA:
                    continue
                strips.append((crop, ang, q))
                stats["w"].append(w)
                used = True
        if not used:
            continue
        prev = crop
        if i < len(widths) - 1 and rng.random() < BALK_TREE_P:
            yb = v0 + w + BALK * 0.5
            for ln in line_parts(rc.intersection(LineString([(minu - 1.0, yb), (maxu + 1.0, yb)]))):
                if ln.length < 20.0:
                    continue
                m = int(ln.length / TREE_EVERY) + (1 if rng.random() < (ln.length % TREE_EVERY) / TREE_EVERY else 0)
                for _ in range(m):
                    t = rng.uniform(3.0, ln.length - 3.0)
                    pt = ln.interpolate(t)
                    x, z = pt.x * ca - pt.y * sa, pt.x * sa + pt.y * ca
                    trees.append([round(x, 2), round(z, 2), round(rng.uniform(2.0, 2.8), 2), 1])
    return strips, trees


def fill_holes(g, hole_avoid, as_polys, max_area=HOLE_MAX):
    filled = []
    for p in as_polys(g):
        holes = [r for r in p.interiors if Polygon(r).area <= max_area]
        if holes:
            filled.extend(Polygon(r) for r in holes)
    if not filled:
        return g, 0
    gap = unary_union(filled).difference(g)
    if hole_avoid is not None and not hole_avoid.is_empty:
        gap = gap.difference(hole_avoid)
    return unary_union([g, gap]), len(filled)


def build(elements, mapper, play, field, edges, avoid, seed, helpers, hole_avoid=None):
    real_points, relation_polys, as_polys = helpers
    rng = random.Random(seed)
    farm, other = collect(elements, mapper, play, real_points, relation_polys, as_polys)
    print("fields: farmland polygons", len(farm), "other agri", len(other), flush=True)
    kept = [e for e in edges if len(e["pts"]) >= 2]
    lines = [LineString(e["pts"]) for e in kept]
    widths = [float(e.get("w", 6.0)) for e in kept]
    etree = STRtree(lines) if lines else None
    fpolys = as_polys(field)
    ftree = STRtree(fpolys) if fpolys else None
    block = unary_union(other + list(avoid) + [town_mask(mapper)]).buffer(SHOULDER, quad_segs=2)
    bpolys = as_polys(block)
    btree = STRtree(bpolys) if bpolys else None
    stats = {"w": []}
    strips, trees = [], []
    nblocks = 0
    target = 0.0
    if farm and ftree is not None:
        fu = unary_union(farm).buffer(CLOSE, quad_segs=2).buffer(-CLOSE, quad_segs=2)
        fu, nfill = fill_holes(fu, hole_avoid, as_polys)
        print("fields: small holes filled", nfill, flush=True)
        comps = as_polys(fu)
        print("fields: farmland components", len(comps), flush=True)
        for g in comps:
            near = [fpolys[int(i)] for i in ftree.query(g)]
            if not near:
                continue
            c = g.intersection(play)
            if btree is not None:
                hit = [bpolys[int(i)] for i in btree.query(c)]
                if hit:
                    c = c.difference(unary_union(hit))
            if c.is_empty:
                continue
            c = clean_poly(c, MIN_THICK * 0.5)
            for blk in as_polys(c):
                if blk.area < MIN_BLOCK_AREA:
                    continue
                target += blk.area
                parent = road_angle(blk, etree, lines, widths, ROAD_NEAR)
                if parent is None:
                    parent = axis_angle(blk)[0]
                pieces = []
                split_block(blk, rng, as_polys, pieces)
                for pc in pieces:
                    for q in as_polys(clean_poly(pc, MIN_THICK * 0.5)):
                        if q.area < MIN_BLOCK_AREA:
                            continue
                        ang = road_angle(q, etree, lines, widths, 12.0)
                        if ang is None:
                            ang = parent
                        s, t = cut_block(q, ang, rng, as_polys, stats)
                        strips.extend(s)
                        trees.extend(t)
                        nblocks += 1
    area = [0.0] * len(CROP_NAMES)
    for crop, _, q in strips:
        area[crop] += q.area
    tot = sum(area) or 1.0
    mw = sum(stats["w"]) / max(1, len(stats["w"]))
    print("fields: blocks", nblocks, "strips", len(strips), "mean strip width %.1f m" % mw, "balk trees", len(trees),
          "coverage %.1f%%" % (100.0 * tot / max(target, 1.0)), flush=True)
    print("fields: area share", {n: "%.1f%%" % (100.0 * a / tot) for n, a in zip(CROP_NAMES, area)}, flush=True)
    return strips, trees


def crop_fills(strips):
    by = {}
    for crop, _, q in strips:
        by.setdefault(crop, []).append(q)
    return [(CROP_FILL[k], unary_union(v).buffer(0.3, quad_segs=1)) for k, v in sorted(by.items())]


def make_hook(strips, triangulate, as_polys):
    polys = [q for _, _, q in strips]
    tree = STRtree(polys) if polys else None

    def hook(data, full, inner, clip_geom):
        if tree is None:
            return
        ox, oz = data["origin"]
        out = []
        for i in sorted(int(j) for j in tree.query(full)):
            crop, ang, q = strips[i]
            piece = q.intersection(full)
            if not inner and not piece.is_empty:
                piece = piece.intersection(clip_geom)
            flat = triangulate(piece, ox, oz)
            if flat:
                out.append([crop, round(ang, 3)] + flat)
        if out:
            data["crops"] = out

    return hook
