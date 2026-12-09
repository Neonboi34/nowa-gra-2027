import math

import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import nearest_points, unary_union

GATE, FENCE, WALL, HEDGE, PICKET = 11, 12, 13, 26, 37
BUSH, FLOWERS = 3, 4
SECTION_KINDS = (GATE, FENCE, WALL, HEDGE, PICKET)
HALF = {GATE: 1.7, FENCE: 1.25, WALL: 1.25, HEDGE: 1.0, PICKET: 1.25}
FLOWER_CLEAR = 0.5
LANDMARK_EAVE = 0.7
TREE_AREA = 400.0
SIDE_PROBES = ((-1.0, 1.5), (0.0, 1.5), (1.0, 1.5), (-1.0, -1.5), (0.0, -1.5), (1.0, -1.5))
GATE_SHIFTS = (0.35, -0.35, 0.7, -0.7, 1.2, -1.2)


def yard_frontage(point, yaw, owner, houses, house_tree, plot, road, plot_tree):
    wall = nearest_points(point, houses[owner])[1]
    street = road.interpolate(road.project(point))
    normal = np.array([math.sin(yaw), math.cos(yaw)])
    inward = np.subtract(wall.coords[0], point.coords[0])
    outward = np.subtract(street.coords[0], point.coords[0])
    if np.dot(normal, inward) < 0:
        normal = -normal
    if (np.dot(normal, inward) < 0.55 * np.linalg.norm(inward)
            or np.dot(normal, outward) > -0.55 * np.linalg.norm(outward)):
        return False
    inside = LineString([point, wall])
    outside = LineString([point, street])
    return (plot.buffer(0.2).covers(inside)
            and all(i == owner for i in house_tree.query(inside, predicate="intersects"))
            and not len(house_tree.query(outside, predicate="intersects"))
            and all(other is plot or outside.intersection(other).length < 0.3
                    for i in plot_tree.query(outside, predicate="intersects") for other in [plot_tree.geometries[i]]))


def _polys(g):
    if g is None or g.is_empty:
        return []
    return [p for p in shapely.get_parts(g) if p.geom_type == "Polygon" and not p.is_empty]


def _lines(xs, zs, yaws, halves):
    dx, dz = np.cos(yaws) * halves, -np.sin(yaws) * halves
    return shapely.linestrings(np.stack([np.stack([xs - dx, zs - dz], 1), np.stack([xs + dx, zs + dz], 1)], 1))


def _near(ix, pts, dist):
    out = np.zeros(len(pts), dtype=bool)
    if ix is None or ix.tree is None or len(pts) == 0:
        return out
    out[ix.tree.query(pts, predicate="dwithin", distance=dist)[0]] = True
    return out


class Sections:
    def __init__(self, props):
        self.idx = [i for i, p in enumerate(props) if p[3] in SECTION_KINDS]
        self.x = np.array([props[i][0] for i in self.idx], dtype=float)
        self.z = np.array([props[i][1] for i in self.idx], dtype=float)
        self.yaw = np.array([props[i][2] for i in self.idx], dtype=float)
        self.kind = np.array([props[i][3] for i in self.idx], dtype=int)
        self.alive = np.ones(len(self.idx), dtype=bool)
        self.prot = np.zeros(len(self.idx), dtype=bool)

    def half(self, ids=None):
        h = np.array([HALF[k] for k in self.kind.tolist()], dtype=float)
        return h if ids is None else h[ids]

    def lines(self, ids):
        return _lines(self.x[ids], self.z[ids], self.yaw[ids], self.half(ids))


def footprint(buildings, bfoot):
    extra = []
    for b in buildings:
        if b.get("k") == "landmark":
            extra.append(Polygon(b["ring"]).buffer(LANDMARK_EAVE, quad_segs=2))
        tw = b.get("tw")
        if tw and len(tw) >= 3:
            extra.append(Point(tw[0], tw[1]).buffer((max(float(tw[2]), 2.0) + 0.4) * 0.71, quad_segs=2))
    if not extra:
        return bfoot
    return unary_union([bfoot] + extra)


def clip_flowers(flower, foot):
    return flower.difference(foot.buffer(FLOWER_CLEAR, quad_segs=2))


def _cemetery_fences(s, polys):
    inner = unary_union([p.buffer(-0.3, join_style=2) for p in polys])
    ids = np.nonzero(s.alive & (s.kind == FENCE))[0]
    parts = _polys(inner)
    if len(ids) == 0 or not parts:
        return 0
    lines = s.lines(ids)
    tree = STRtree(parts)
    qi, ti = tree.query(lines, predicate="intersects")
    n = 0
    seen = set()
    for q, t in zip(qi.tolist(), ti.tolist()):
        if q in seen:
            continue
        if shapely.intersection(lines[q], parts[t]).length > 0.6:
            seen.add(q)
            s.alive[ids[q]] = False
            n += 1
    return n


def _cemetery_gates(s, polys, paths):
    n = 0
    for poly in polys:
        ring = poly.exterior
        win = poly.buffer(4.0).bounds
        local = shapely.clip_by_rect(paths, *win)
        if local.is_empty:
            continue
        band = ring.buffer(1.5)
        inner = local.intersection(poly.buffer(-1.0, join_style=2))
        if inner.is_empty:
            continue
        for c in _polys(local.intersection(band)):
            if c.area < 0.8:
                continue
            if inner.intersection(c.buffer(3.5)).area < 3.0:
                continue
            pt = ring.interpolate(ring.project(c.centroid))
            d = np.hypot(s.x - pt.x, s.z - pt.y)
            if (s.alive & (s.kind == GATE) & (d < 3.4)).any():
                continue
            cand = np.nonzero(s.alive & (s.kind == WALL) & (d < 3.0))[0]
            if cand.size == 0:
                continue
            j = cand[np.argmin(d[cand])]
            s.kind[j] = GATE
            s.prot[j] = True
            n += 1
    return n


def _parallel(s):
    ids = np.nonzero(s.alive & ((s.kind == FENCE) | (s.kind == WALL) | (s.kind == PICKET)))[0]
    if len(ids) < 2:
        return 0
    pts = shapely.points(s.x[ids], s.z[ids])
    a, b = STRtree(pts).query(pts, predicate="dwithin", distance=3.2)
    m = a < b
    a, b = ids[a[m]], ids[b[m]]
    ux, uz = np.cos(s.yaw[a]), -np.sin(s.yaw[a])
    dx, dz = s.x[b] - s.x[a], s.z[b] - s.z[a]
    along = dx * ux + dz * uz
    perp = -dx * uz + dz * ux
    parallel = np.abs(np.cos(s.yaw[a] - s.yaw[b])) > 0.94
    over = s.half(a) + s.half(b) - np.abs(along)
    bad = parallel & (np.abs(perp) < 0.6) & (over > 1.6)
    n = 0
    for i, j in zip(a[bad].tolist(), b[bad].tolist()):
        if not (s.alive[i] and s.alive[j]):
            continue
        if s.kind[i] == s.kind[j]:
            drop = max(i, j)
        else:
            drop = i if s.kind[i] in (FENCE, PICKET) else j
        s.alive[drop] = False
        n += 1
    return n


def _crossings(s):
    ids = np.nonzero(s.alive & (s.kind != HEDGE))[0]
    if len(ids) < 2:
        return 0
    lines = s.lines(ids)
    a, b = STRtree(lines).query(lines, predicate="crosses")
    m = a < b
    a, b = a[m], b[m]
    pts = shapely.intersection(lines[a], lines[b])
    order = np.lexsort((a, b))
    n = 0
    for k in order.tolist():
        p = pts[k]
        if p.geom_type != "Point":
            continue
        la, lb = lines[a[k]], lines[b[k]]
        deep = True
        for ln in (la, lb):
            t = ln.project(p)
            if min(t, ln.length - t) < 0.7:
                deep = False
        if not deep:
            continue
        i, j = int(ids[a[k]]), int(ids[b[k]])
        if not (s.alive[i] and s.alive[j]):
            continue
        pi = {FENCE: 0, PICKET: 0, WALL: 1, GATE: 2}[int(s.kind[i])]
        pj = {FENCE: 0, PICKET: 0, WALL: 1, GATE: 2}[int(s.kind[j])]
        if pi != pj:
            drop = i if pi < pj else j
        else:
            drop = max(i, j)
        s.alive[drop] = False
        n += 1
    return n


def _dedupe_gates(s):
    ids = np.nonzero(s.alive & (s.kind == GATE))[0]
    if len(ids) < 2:
        return 0
    pts = shapely.points(s.x[ids], s.z[ids])
    a, b = STRtree(pts).query(pts, predicate="dwithin", distance=3.0)
    m = a < b
    a, b = ids[a[m]], ids[b[m]]
    n = 0
    for i, j in zip(a.tolist(), b.tolist()):
        if not (s.alive[i] and s.alive[j]):
            continue
        drop = i if (s.prot[j] and not s.prot[i]) else j
        s.alive[drop] = False
        n += 1
    return n


def _gate_ok(x, z, yaw, line_checks, side_ixs):
    lines = _lines(x, z, yaw, 1.7)
    ok = np.ones(len(x), dtype=bool)
    for ix, d in line_checks:
        if ix is None or ix.tree is None:
            continue
        ok[ix.tree.query(lines, predicate="dwithin", distance=d)[0]] = False
    ux, uz = np.cos(yaw), -np.sin(yaw)
    nx, nz = uz, ux
    blocked = np.zeros((len(x), len(SIDE_PROBES)), dtype=bool)
    for k, (lx, lz) in enumerate(SIDE_PROBES):
        px = x + ux * lx + nx * lz
        pz = z + uz * lx + nz * lz
        pts = shapely.points(px, pz)
        for ix, d in side_ixs:
            blocked[:, k] |= _near(ix, pts, d)
    ok &= blocked[:, :3].sum(axis=1) < 2
    ok &= blocked[:, 3:].sum(axis=1) < 2
    return ok


def _gate_neighbours(s, g):
    cand = np.nonzero(s.alive & (s.kind != GATE) & (s.kind != HEDGE))[0]
    has = np.zeros(len(g), dtype=bool)
    if cand.size == 0:
        return has
    tree = STRtree(shapely.points(s.x[cand], s.z[cand]))
    for n, i in enumerate(g.tolist()):
        ux, uz = math.cos(s.yaw[i]), -math.sin(s.yaw[i])
        for sg in (-1.0, 1.0):
            ex, ez = s.x[i] + ux * sg * 2.9, s.z[i] + uz * sg * 2.9
            for j in tree.query(Point(ex, ez), predicate="dwithin", distance=1.6).tolist():
                k = cand[j]
                if (s.x[k] - s.x[i]) * ux * sg + (s.z[k] - s.z[i]) * uz * sg > 1.8:
                    has[n] = True
                    break
            if has[n]:
                break
    return has


def _gate_fit(s, line_checks, side_ixs):
    g = np.nonzero(s.alive & (s.kind == GATE))[0]
    if g.size == 0:
        return 0, 0, 0
    has = _gate_neighbours(s, g)
    ok = _gate_ok(s.x[g], s.z[g], s.yaw[g], line_checks, side_ixs)
    moved = 0
    for sh in GATE_SHIFTS:
        bad = np.nonzero(~ok)[0]
        if bad.size == 0:
            break
        yaw = s.yaw[g[bad]]
        nx, nz = s.x[g[bad]] + np.cos(yaw) * sh, s.z[g[bad]] - np.sin(yaw) * sh
        fixed = _gate_ok(nx, nz, yaw, line_checks, side_ixs)
        s.x[g[bad[fixed]]], s.z[g[bad[fixed]]] = nx[fixed], nz[fixed]
        ok[bad[fixed]] = True
        moved += int(fixed.sum())
    drop = ~ok | (~has & ~s.prot[g])
    s.alive[g[drop]] = False
    return int(drop.sum()), moved, int((~has & ~s.prot[g]).sum())


def _gate_spans(s):
    g = np.nonzero(s.alive & (s.kind == GATE))[0]
    ids = np.nonzero(s.alive & (s.kind != GATE))[0]
    if g.size == 0 or ids.size == 0:
        return 0
    gl = _lines(s.x[g], s.z[g], s.yaw[g], 1.5)
    zone = shapely.buffer(gl, 0.25, cap_style="flat")
    sl = s.lines(ids)
    tree = STRtree(sl)
    qi, ti = tree.query(zone, predicate="intersects")
    n = 0
    for q, t in zip(qi.tolist(), ti.tolist()):
        if not s.alive[ids[t]]:
            continue
        if shapely.intersection(zone[q], sl[t]).length > 0.5:
            s.alive[ids[t]] = False
            n += 1
    return n


def fix_sections(props, cem, paths, checks, side_ix):
    s = Sections(props)
    if not s.idx:
        return props
    polys = [p for p in _polys(cem) if p.area >= 150.0]
    line_checks = [c for c in checks if c[0] is not side_ix]
    side_ixs = [(c[0], d) for c, d in zip(line_checks[:3], (0.0, 0.3, 0.3))]
    st = {}
    if polys:
        st["cemetery fences clipped"] = _cemetery_fences(s, polys)
        pg = unary_union([p for p in paths if p is not None and not p.is_empty])
        if not pg.is_empty:
            st["cemetery path gates"] = _cemetery_gates(s, polys, pg)
    st["parallel duplicates"] = _parallel(s)
    st["gate duplicates"] = _dedupe_gates(s)
    dropped, moved, floating = _gate_fit(s, line_checks, side_ixs)
    st["gates dropped"], st["gates moved"], st["floating gates"] = dropped, moved, floating
    st["sections under gates"] = _gate_spans(s)
    st["crossings"] = _crossings(s)
    out = list(props)
    drop = set()
    for n, i in enumerate(s.idx):
        if not s.alive[n]:
            drop.add(i)
            continue
        p = props[i]
        out[i] = [round(float(s.x[n]), 2), round(float(s.z[n]), 2), p[2], int(s.kind[n])] + list(p[4:])
    print("fencefix", st, flush=True)
    return [p for i, p in enumerate(out) if i not in drop]


def clear_plants(props, foot):
    ids = [i for i, p in enumerate(props) if p[3] in (BUSH, FLOWERS)]
    if not ids:
        return props
    pts = shapely.points([props[i][0] for i in ids], [props[i][1] for i in ids])
    hit = set(ids[k] for k in np.nonzero(_near(_Tree(foot), pts, FLOWER_CLEAR))[0].tolist())
    print("fencefix plants removed near buildings", len(hit), flush=True)
    return [p for i, p in enumerate(props) if i not in hit]


class _Tree:
    def __init__(self, g):
        parts = _polys(g)
        self.tree = STRtree(parts) if parts else None


def thin_wetland(trees, props, open_g, bog_g, seed):
    zone = unary_union([g for g in (open_g, bog_g) if g is not None and not g.is_empty])
    if zone.is_empty or not trees:
        return trees, props
    parts = _polys(zone)
    rng = np.random.default_rng(seed + 61)
    pts = shapely.points([t[0] for t in trees], [t[1] for t in trees])
    qi, ti = STRtree(parts).query(pts, predicate="intersects")
    by = {}
    for q, t in zip(qi.tolist(), ti.tolist()):
        by.setdefault(t, []).append(q)
    drop = set()
    bushes = []
    for t, members in by.items():
        want = int(parts[t].area / TREE_AREA + 0.5)
        order = rng.permutation(len(members))
        for rank, k in enumerate(order.tolist()):
            q = members[k]
            if rank < want:
                continue
            drop.add(q)
            if rng.random() < 0.5:
                bushes.append([round(trees[q][0], 2), round(trees[q][1], 2), round(float(rng.uniform(-math.pi, math.pi)), 2), BUSH])
    print("fencefix wetland trees removed", len(drop), "bushes added", len(bushes), flush=True)
    return [t for i, t in enumerate(trees) if i not in drop], props + bushes


def finish(props, trees, cem, paths, checks, side_ix, foot, wet, seed):
    props = fix_sections(props, cem, paths, checks, side_ix)
    props = clear_plants(props, foot)
    trees, props = thin_wetland(trees, props, wet[0], wet[1], seed)
    return props, trees
