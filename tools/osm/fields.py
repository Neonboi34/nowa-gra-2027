import math
import random
from collections import Counter

import numpy as np
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from shapely.strtree import STRtree

from warp import BASE

CROP_WEIGHTS = [18, 12, 8, 12, 6, 4, 6, 10, 10, 4, 3]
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
SHOULDER = 1.5
CLOSE = 12.0
MAX_BLOCK_AREA = 15000.0
MAX_PIECE_AREA = 25000.0
SHAPE_MIX = ["strip"] * 12 + ["trapezoid"] * 4 + ["L"] * 3 + ["block"]
SPLIT_LEN = 460.0
SPLIT_MIN = 170.0
SPLIT_MAX = 300.0
TRACK = 3.0
BALK = 0.8
MIN_PIECE_WIDTH = 6.0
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


def is_sliver(piece):
    return piece.area < MIN_STRIP_AREA or piece.buffer(-MIN_PIECE_WIDTH * 0.5).is_empty


def split_at(piece, cut, as_polys):
    seam = cut.buffer(BALK * 0.5, cap_style="flat", join_style="mitre")
    children = as_polys(piece.difference(seam))
    substantial = [child for child in children if not is_sliver(child)]
    discarded = sum(p.area for p in children) - sum(p.area for p in substantial)
    return substantial if len(substantial) >= 2 and discarded <= 0.01 * piece.area else []


def cap_piece_area(piece, as_polys):
    if piece.area <= MAX_PIECE_AREA:
        return [piece]
    axis = axis_angle(piece)[0]
    rotated = affinity.rotate(piece, -axis, origin=(0, 0), use_radians=True)
    x0, y0, x1, y1 = rotated.bounds
    x = (x0 + x1) / 2
    cut = LineString([(x, y0 - 2), (x, y1 + 2)])
    cut = affinity.rotate(cut, axis, origin=(0, 0), use_radians=True)
    children = as_polys(piece.difference(cut.buffer(BALK * 0.5, cap_style="flat")))
    return [q for child in children if child.area < piece.area and not is_sliver(child)
            for q in cap_piece_area(child, as_polys)]


def cut_block(parcel, ang, shape, spacing, rng, as_polys, retry=True):
    rotated = affinity.rotate(parcel, -ang, origin=(0, 0), use_radians=True)
    x0, y0, x1, y1 = rotated.bounds
    width, length = y1 - y0, x1 - x0
    cuts = []
    if shape in ("strip", "trapezoid"):
        span = width + BALK
        least = max(1, math.ceil(span / (18.0 + BALK)))
        most = max(least, math.floor(span / (7.0 + BALK)))
        n = min(most, max(least, round(span / (spacing + BALK))))
        nominal = span / n - BALK
        margin = max(0.0, min(nominal - 7.0, 18.0 - nominal))
        skew = min(3.0, margin * 0.35) if shape == "trapezoid" else 0.0
        variation = min(0.12 * nominal, margin * 0.5 - skew)
        y = y0 - BALK * 0.5
        for i in range(1, n):
            y += nominal + BALK
            offset = rng.uniform(-variation, variation)
            taper = skew * (-1 if i % 2 else 1)
            cuts.append(LineString([(x0 - 2, y + offset - taper), (x1 + 2, y + offset + taper)]))
        if skew == 0:
            shape = "strip"
    elif shape == "L" and length >= 20 and width >= 18:
        x = x0 + length * rng.uniform(0.36, 0.64)
        y = y0 + width * rng.uniform(0.36, 0.64)
        cuts.append(LineString([(x, y0 - 2), (x, y), (x1 + 2, y)]))

    pieces = [parcel]
    trees = []
    for cut in cuts:
        cut = affinity.rotate(cut, ang, origin=(0, 0), use_radians=True)
        next_pieces = []
        for piece in pieces:
            children = split_at(piece, cut, as_polys) if piece.intersects(cut) else []
            next_pieces.extend(children or [piece])
            if children and shape in ("strip", "trapezoid") and rng.random() < BALK_TREE_P:
                for line in line_parts(piece.intersection(cut)):
                    if line.length >= 20 and rng.random() < min(1.0, line.length / TREE_EVERY):
                        point = line.interpolate(rng.uniform(3.0, line.length - 3.0))
                        trees.append([round(point.x, 2), round(point.y, 2), round(rng.uniform(2.0, 2.8), 2), 1])
        pieces = next_pieces

    if len(pieces) == 1 and shape in ("L", "trapezoid"):
        return cut_block(parcel, ang, "strip", spacing, rng, as_polys, retry)
    if len(pieces) == 1 and shape == "strip" and retry and width > 18:
        axis = axis_angle(parcel)[0]
        if abs(math.sin(ang - axis)) > 0.1:
            return cut_block(parcel, axis, shape, spacing, rng, as_polys, False)
    if len(pieces) == 1:
        narrow = shape == "strip" and width <= 18.0 and length >= 2.0 * width
        shape = "strip" if narrow or parcel.area > MAX_BLOCK_AREA else "block"
    parcels = []
    for piece in pieces:
        if is_sliver(piece):
            continue
        label = "strip" if piece.area > MAX_PIECE_AREA else shape
        parcels.extend((label, ang, q) for q in cap_piece_area(piece, as_polys))
    return parcels, trees


def paint_crops(parcels, rng):
    area = sum(q.area for _, _, q in parcels)
    preferred, other = [], []
    for i, (shape, _, q) in enumerate(parcels):
        if q.area <= MAX_BLOCK_AREA:
            (preferred if shape == "strip" else other).append(i)
    rng.shuffle(preferred)
    rng.shuffle(other)
    fallow = set()
    fallow_area = 0.0
    for i in preferred + other:
        next_area = fallow_area + parcels[i][2].area
        if next_area <= 0.12 * area:
            fallow.add(i)
            fallow_area = next_area
            if fallow_area >= 0.08 * area:
                break
    crops = []
    previous = -1
    for i, (_, ang, piece) in enumerate(parcels):
        crop = len(CROP_NAMES) - 1 if i in fallow else pick_crop(rng, previous)
        crops.append((crop, ang, piece))
        previous = crop
    return crops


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
    modes = []
    layout_rng = random.Random(seed)
    parcels, trees = [], []
    used_modes = Counter()
    has_trapezoids = False
    target = 0.0
    if farm and ftree is not None:
        fu = unary_union(farm).buffer(CLOSE, quad_segs=4).buffer(-CLOSE, quad_segs=4)
        fu, nfill = fill_holes(fu.simplify(0.65), hole_avoid, as_polys)
        print("fields: small holes filled", nfill, flush=True)
        comps = as_polys(fu)
        print("fields: farmland components", len(comps), flush=True)
        for g in comps:
            near = [fpolys[int(i)] for i in ftree.query(g)]
            if not near or not any(g.intersects(p) for p in near):
                continue
            c = g.intersection(play)
            if btree is not None:
                hit = [bpolys[int(i)] for i in btree.query(c)]
                if hit:
                    c = c.difference(unary_union(hit))
            if c.is_empty:
                continue
            c = clean_poly(c, MIN_THICK * 0.5).intersection(c)
            for blk in as_polys(c):
                if blk.area < MIN_BLOCK_AREA:
                    continue
                target += blk.area
                parent = road_angle(blk, etree, lines, widths, ROAD_NEAR)
                if parent is None:
                    parent = axis_angle(blk)[0]
                pieces = []
                split_block(blk, rng, as_polys, pieces)
                spacing = rng.triangular(7.5, 17.0, 7.5)
                for q in pieces:
                    if q.area < MIN_BLOCK_AREA:
                        continue
                    ang = road_angle(q, etree, lines, widths, 12.0)
                    if ang is None:
                        ang = parent
                    if rng.random() < 0.35:
                        ang = axis_angle(q)[0]
                    ang = (ang + rng.uniform(-0.15, 0.15)) % math.pi
                    if not modes:
                        modes = SHAPE_MIX.copy()
                        rng.shuffle(modes)
                    shape = modes.pop()
                    if shape == "block" and q.area > MAX_BLOCK_AREA:
                        shape = "strip"
                    if shape == "strip" and not has_trapezoids and sum(used_modes.values()) >= 4:
                        shape = "trapezoid"
                    fields, t = cut_block(q, ang, shape, spacing, rng, as_polys)
                    if fields:
                        layout = fields[0][0]
                        used_modes[layout] += 1
                        has_trapezoids |= layout == "trapezoid"
                    parcels.extend(fields)
                    trees.extend(t)
    strips = paint_crops(parcels, rng)
    area = Counter()
    shapes = Counter()
    shape_area = Counter()
    for (crop, _, q), (shape, _, _) in zip(strips, parcels):
        area[CROP_NAMES[crop]] += q.area
        shapes[shape] += 1
        shape_area[shape] += q.area
    tot = sum(area.values())
    print("fields: parcel layouts", dict(used_modes), "shapes", dict(sorted(shapes.items())),
          "shape area m2", {k: round(v, 1) for k, v in sorted(shape_area.items())},
          "balk trees", len(trees), "eligible coverage %.1f%%" % (100.0 * tot / max(target, 1.0)), flush=True)
    print("fields: area share", {n: "%.1f%%" % (100.0 * area[n] / max(tot, 1.0)) for n in CROP_NAMES}, flush=True)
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
