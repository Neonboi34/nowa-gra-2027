import math
import random
from collections import Counter, defaultdict

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import nearest_points, unary_union
from shapely.strtree import STRtree
from roadclean import bent_line

BENCH, LAMP_PARK, BIN, FLOWERS = 0, 2, 5, 4
MIN_COMP = 60.0
ANCHOR_ROAD = 8.0
ANCHOR_WATER = 2.5
ANCHOR_FEATURE = 3.0
DUP_DIST = 2.8
DUP_FRAC = 0.85
SEARCH_ENTRANCE = 25.0
RURAL_NEAR = 18.0
LOOP_MUL = 6.0
LOOP_MIN = 250.0


def _r2(v):
    return round(float(v), 2)


def _polys(g):
    if g is None or g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g]
    return [q for p in getattr(g, "geoms", []) for q in _polys(p)]


def _wrap(a):
    return (a + math.pi) % (2.0 * math.pi) - math.pi


class Near:
    def __init__(self, geoms):
        self.geoms = [g for g in geoms if g is not None and not g.is_empty]
        self.tree = STRtree(self.geoms) if self.geoms else None

    def within(self, pt, d):
        if self.tree is None:
            return False
        return len(self.tree.query(pt, predicate="dwithin", distance=d)) > 0

    def nearest(self, pt, d):
        if self.tree is None:
            return None
        best = None
        for k in self.tree.query(pt.buffer(d)):
            g = self.geoms[int(k)]
            dd = g.distance(pt)
            if dd <= d and (best is None or dd < best[0]):
                best = (dd, g)
        return best


def unify(walks):
    by = defaultdict(list)
    for i, w in enumerate(walks):
        if w.get("wid") is not None:
            by[w["wid"]].append(i)
    for idx in by.values():
        ws = sorted(walks[i]["w"] for i in idx)
        med = ws[len(ws) // 2]
        tags = Counter(walks[i].get("surf", "") for i in idx if walks[i].get("surf", ""))
        surf = tags.most_common(1)[0][0] if tags else ""
        for i in idx:
            walks[i]["w"] = med
            walks[i]["surf"] = surf


def _tangent_at(line, s, span=1.5):
    a = line.interpolate(max(0.0, s - span))
    b = line.interpolate(min(line.length, s + span))
    return math.atan2(b.y - a.y, b.x - a.x)


class Ctx:
    def __init__(self, road_lines, water_parts, bpolys, feats, plaza_parts, play, band_parts=(), keep_parts=()):
        self.road_lines = road_lines
        self.road_tree = STRtree([g for g, _ in road_lines]) if road_lines else None
        self.water = Near(list(water_parts))
        self.bpolys = list(bpolys)
        self.btree = STRtree(self.bpolys) if self.bpolys else None
        self.feats = STRtree([Point(f) for f in feats]) if feats else None
        self.plaza = Near(list(plaza_parts))
        self.band = Near(list(band_parts))
        self.keep = Near(list(keep_parts))
        self.ring = play.exterior if play is not None else None
        self.urban = None

    def built_up(self, p):
        if self.urban is not None and self.urban.distance(p) <= 10.0:
            return True
        return self.btree is not None and len(self.btree.query(p, predicate="dwithin", distance=15.0)) > 0

    def near_road(self, p, extra=ANCHOR_ROAD):
        if self.road_tree is None:
            return False
        for k in self.road_tree.query(p.buffer(extra + 12.0)):
            g, w = self.road_lines[int(k)]
            if g.distance(p) < w * 0.5 + extra:
                return True
        return False

    def wall(self, p, d):
        if self.btree is None:
            return None
        best = None
        for k in self.btree.query(p.buffer(d)):
            b = self.bpolys[int(k)]
            dd = b.exterior.distance(p)
            if b.contains(p):
                dd = 0.0
            if dd <= d and (best is None or dd < best[0]):
                best = (dd, b)
        return best

    def perpendicular(self, p, heading, d=1.8):
        w = self.wall(p, d)
        if w is None:
            return False
        ring = w[1].exterior
        s = ring.project(p)
        th = _tangent_at(ring, s)
        return abs(math.cos(heading - th)) < 0.45


def _end_heading(line, at_start):
    pts = list(line.coords)
    if at_start:
        pts = pts[::-1]
    g = LineString(pts[::-1])
    q = g.interpolate(min(3.0, g.length * 0.8))
    p0 = g.coords[0]
    return math.atan2(p0[1] - q.y, p0[0] - q.x)


def _thin_loops(edges, rural):
    import heapq
    adj = defaultdict(list)
    for i, e in enumerate(edges):
        adj[e["a"]].append((i, e["b"]))
        adj[e["b"]].append((i, e["a"]))
    alive = set(range(len(edges)))
    length = [e["line"].length for e in edges]
    removed = set()

    def alt(src, dst, skip, limit):
        best = {src: 0.0}
        heap = [(0.0, src)]
        while heap:
            d, n = heapq.heappop(heap)
            if n == dst:
                return d
            if d > best.get(n, 1e18) or d > limit:
                continue
            for j, m in adj[n]:
                if j == skip or j not in alive:
                    continue
                nd = d + length[j]
                if nd < best.get(m, 1e18) and nd <= limit:
                    best[m] = nd
                    heapq.heappush(heap, (nd, m))
        return None

    for i in sorted(range(len(edges)), key=lambda k: length[k]):
        if not rural[i]:
            continue
        e = edges[i]
        got = alt(e["a"], e["b"], i, max(LOOP_MIN, LOOP_MUL * length[i]))
        if got is not None:
            alive.discard(i)
            removed.add(i)
    return removed


def repair_walks(lines, ctx, blockers):
    noded = unary_union(lines)
    parts = [g for g in getattr(noded, "geoms", [noded]) if g.geom_type == "LineString"]
    degree = Counter(tuple(p) for g in parts for p in (g.coords[0], g.coords[-1]))
    parents = {p: p for p in degree}

    def component(p):
        while parents[p] != p:
            parents[p] = parents[parents[p]]
            p = parents[p]
        return p

    for g in parts:
        parents[component(g.coords[0])] = component(g.coords[-1])
    groups = [component(g.coords[0]) for g in parts]
    paths = STRtree(parts)
    paved = STRtree(ctx.band.geoms + ctx.plaza.geoms)
    links = []
    seen = set()
    for i, line in enumerate(parts):
        if line.length < 3.0:
            continue
        for at_start in (True, False):
            tip = Point(line.coords[0 if at_start else -1])
            if degree[tip.coords[0]] != 1 or len(paved.query(tip, predicate="intersects")):
                continue
            inside = line.interpolate(min(3, line.length / 2) if at_start else max(line.length - 3, line.length / 2))
            heading = np.subtract(tip.coords[0], inside.coords[0])
            targets = [paved.geometries[j] for j in paved.query(tip, predicate="dwithin", distance=12)]
            targets += [parts[j] for j in paths.query(tip, predicate="dwithin", distance=10)
                        if groups[j] != groups[i] and parts[j].length >= 3.0]
            surfaces = []
            if ctx.road_tree is not None and not ctx.near_road(tip, 0.6):
                for j in ctx.road_tree.query(tip.buffer(12 + 12)):
                    road, width = ctx.road_lines[int(j)]
                    reach = width * 0.5 + (12 if ctx.built_up(tip) else 5)
                    if width >= 3.0 and road.length > 0.5 and road.distance(tip) <= reach:
                        surface = road.buffer(width * 0.5, quad_segs=2, cap_style="flat")
                        if not surface.is_empty:
                            surfaces.append(surface)
            choices = []
            for target in targets + surfaces:
                end = nearest_points(tip, target)[1]
                delta = np.subtract(end.coords[0], tip.coords[0])
                distance = end.distance(tip)
                if distance < 0.75 or np.dot(heading, delta) < 0.35 * np.linalg.norm(heading) * distance:
                    continue
                link = LineString([tip, end])
                probe = link
                if any(target is surface for surface in surfaces):
                    if distance < 2.7:
                        continue
                    probe = LineString([tip, Point(np.add(tip.coords[0], delta * ((distance - 1.2) / distance)))])
                if link.crosses(line) or len(blockers.query(probe, predicate="dwithin", distance=0.15)):
                    continue
                choices.append((distance, link, any(target is surface for surface in surfaces)))
            if choices:
                _, link, onto_road = min(choices, key=lambda item: item[0])
                key = tuple(sorted(link.coords))
                if key not in seen:
                    links.append((link, onto_road))
                    seen.add(key)
    return links


def sidewalk_ends(data, sidewalks, access, play):
    degree = Counter(n for edge in data["edges"] for n in edge[:2])
    paving = STRtree(list(_polys(sidewalks)))
    connections = Near(list(_polys(access)))
    boundary = play.boundary
    masks = []
    for a, b, kind, width, pts, *_ in data["edges"]:
        if kind != 0:
            continue
        line = LineString(list(zip(pts[::2], pts[1::2])))
        half = max(1.0, width / 20 + 0.35)
        for node, start in ((a, True), (b, False)):
            if degree[node] != 1 or line.length < 3:
                continue
            tip = line.interpolate(0 if start else line.length)
            inner = line.interpolate(2 if start else line.length - 2)
            x, z = tip.coords[0]
            dx, dz = x - inner.x, z - inner.y
            span = math.hypot(dx, dz)
            if span < 1.6 or boundary.distance(tip) < 4:
                continue
            u, v = dx / span, dz / span
            ray = LineString([inner, (x + 3 * u, z + 3 * v)])
            local = unary_union([paving.geometries[i] for i in
                                 paving.query(ray, predicate="dwithin", distance=half + 0.35)])
            covered = ray.intersection(local)
            for run in getattr(covered, "geoms", [covered]):
                if run.is_empty or run.geom_type != "LineString" or run.distance(inner) > 0.05:
                    continue
                end = max((Point(p) for p in (run.coords[0], run.coords[-1])), key=ray.project)
                if ray.length - ray.project(end) < 0.3 or connections.within(end, 0.9):
                    continue
                cross = LineString([(end.x - v * half, end.y + u * half),
                                    (end.x + v * half, end.y - u * half)])
                mask = cross.buffer(0.35, cap_style="flat").intersection(local)
                if mask.area >= 0.15:
                    masks.append(mask)
    print("sidewalk end caps", len(masks), flush=True)
    return unary_union(masks)


def prune(walks, ctx, play=None, log=print, blockers=None):
    unify(walks)
    srcs = [(LineString(w["pts"]), w) for w in walks if len(w["pts"]) >= 2]
    if not srcs:
        return walks, []
    lines = [g for g, _ in srcs]
    if blockers is not None:
        links = repair_walks(lines, ctx, blockers)
        origin = STRtree(lines)
        for link, onto_road in links:
            src = {"w": 1.8, "wid": None, "surf": ""}
            if onto_road:
                parent = srcs[int(origin.nearest(Point(link.coords[0])))][1]
                src = {"w": parent["w"], "wid": parent.get("wid"), "surf": parent.get("surf", ""), "road_link": True}
            srcs.append((link, src))
        lines += [link for link, _ in links]
        log("walk links before pruning", len(links))
    noded = unary_union(lines)
    pieces = [pc for pc in getattr(noded, "geoms", [noded]) if pc.geom_type == "LineString" and pc.length >= 0.3]
    stree = STRtree(lines)
    key_of = {}
    nodes = []

    def nid(c):
        k = (round(c[0] * 2.0), round(c[1] * 2.0))
        if k not in key_of:
            key_of[k] = len(nodes)
            nodes.append((c[0], c[1]))
        return key_of[k]

    edges = []
    for pc in pieces:
        mid = pc.interpolate(0.5, normalized=True)
        src = srcs[int(stree.nearest(mid))][1]
        a, b = nid(pc.coords[0]), nid(pc.coords[-1])
        if a == b:
            continue
        edges.append({"a": a, "b": b, "line": pc, "src": src})
    st = {"edges": len(edges), "building_cut": 0, "building_trim": 0, "dead": 0, "dups": 0, "iso": 0, "iso_len": 0.0}
    anchored = set()

    if ctx.btree is not None:
        bu = unary_union(ctx.bpolys).buffer(0.3, quad_segs=2)
        shapely.prepare(bu)
        deg = Counter()
        for e in edges:
            deg[e["a"]] += 1
            deg[e["b"]] += 1
        for e in edges:
            ln = e["line"]
            if ln is None or not bu.intersects(ln):
                continue
            rest = ln.difference(bu)
            parts = [q for q in getattr(rest, "geoms", [rest]) if q.geom_type == "LineString" and q.length > 0.5]
            ok = False
            if len(parts) == 1:
                q = parts[0]
                c0, c1 = Point(q.coords[0]), Point(q.coords[-1])
                keep_a = c0.distance(Point(nodes[e["a"]])) < 0.1
                keep_b = c1.distance(Point(nodes[e["b"]])) < 0.1
                if keep_a != keep_b:
                    cut_end = e["b"] if keep_a else e["a"]
                    new_end = q.coords[-1] if keep_a else q.coords[0]
                    if deg[cut_end] == 1:
                        hd = math.atan2(new_end[1] - (q.coords[-2] if keep_a else q.coords[1])[1],
                                        new_end[0] - (q.coords[-2] if keep_a else q.coords[1])[0])
                        if ctx.perpendicular(Point(new_end), hd, 1.2):
                            nn = nid(new_end)
                            if keep_a:
                                e["b"] = nn
                            else:
                                e["a"] = nn
                            e["line"] = q
                            anchored.add(nn)
                            ok = True
                            st["building_trim"] += 1
            if not ok:
                e["line"] = None
                st["building_cut"] += 1
        edges = [e for e in edges if e["line"] is not None]

    if blockers is not None:
        for e in edges:
            line = e["line"]
            if len(line.coords) < 3 or len(blockers.query(line, predicate="intersects")):
                continue
            smooth = bent_line(line, 1.5, 0.6)
            if (smooth is not None and smooth.is_simple and smooth.hausdorff_distance(line) <= 1.0
                    and not len(blockers.query(smooth, predicate="dwithin", distance=0.25))):
                e["line"] = smooth

    def degrees():
        d = Counter()
        for e in edges:
            d[e["a"]] += 1
            d[e["b"]] += 1
        return d

    bench_pts = []
    anchor_cache = {}
    lt_all = STRtree([e["line"] for e in edges]) if edges else None
    lines_all = [e["line"] for e in edges]
    road_reach = ANCHOR_ROAD if blockers is None else 0.6
    sidewalk_reach = 2.5 if blockers is None else 1.0

    def near_other(n, e, p):
        for k in lt_all.query(p.buffer(3.0)):
            g = lines_all[int(k)]
            if g is e["line"]:
                continue
            if g.distance(p) < 3.0:
                a0, b0 = Point(g.coords[0]), Point(g.coords[-1])
                if g.distance(p) < 0.05:
                    continue
                return True
        return False

    def is_anchored(n, e):
        if n in anchored:
            return True
        if n in anchor_cache:
            return anchor_cache[n]
        p = Point(nodes[n])
        res = False
        if ctx.near_road(p, road_reach):
            res = True
        elif ctx.ring is not None and ctx.ring.distance(p) < 25.0:
            res = True
        elif ctx.plaza.within(p, 1.5):
            res = True
        elif ctx.band.within(p, sidewalk_reach):
            res = True
        elif blockers is None and near_other(n, e, p):
            res = True
        elif ctx.feats is not None and len(ctx.feats.query(p, predicate="dwithin", distance=ANCHOR_FEATURE)) > 0:
            res = True
        elif ctx.water.within(p, ANCHOR_WATER):
            res = True
            ln = e["line"]
            at_start = e["a"] == n
            bench_pts.append((nodes[n], _end_heading(ln, at_start), ctx.water.nearest(p, ANCHOR_WATER + 1.0)))
        else:
            w = ctx.wall(p, 1.5)
            if w is not None:
                ln = e["line"]
                res = ctx.perpendicular(p, _end_heading(ln, e["a"] == n))
        anchor_cache[n] = res
        return res

    def dead_passes():
        nonlocal edges
        for _ in range(60):
            deg = degrees()
            drop = []
            for i, e in enumerate(edges):
                for n in (e["a"], e["b"]):
                    if deg[n] == 1 and not is_anchored(n, e):
                        drop.append(i)
                        break
            if not drop:
                break
            st["dead"] += len(drop)
            dset = set(drop)
            edges = [e for i, e in enumerate(edges) if i not in dset]

    dead_passes()
    st["loops"] = 0
    if edges:
        rural = []
        for e in edges:
            mid = e["line"].interpolate(0.5, normalized=True)
            rural.append(not ctx.near_road(mid, RURAL_NEAR) and not ctx.band.within(mid, RURAL_NEAR)
                         and not ctx.plaza.within(mid, 3.0) and not ctx.keep.within(mid, 0.0))
        removed_loops = _thin_loops(edges, rural)
        if removed_loops:
            st["loops"] = len(removed_loops)
            edges = [e for i, e in enumerate(edges) if i not in removed_loops]
            lt_all = STRtree([e["line"] for e in edges]) if edges else None
            lines_all = [e["line"] for e in edges]
            anchor_cache.clear()
            dead_passes()

    edges.sort(key=lambda e: e["line"].length)
    if edges:
        etree = STRtree([e["line"] for e in edges])
        removed = set()
        link_nodes = {n for e in edges if e["src"].get("road_link") for n in (e["a"], e["b"])}
        for i, e in enumerate(edges):
            ln = e["line"]
            if ln.length > 40.0:
                break
            if e["src"].get("road_link") or e["a"] in link_nodes or e["b"] in link_nodes:
                continue
            others = []
            for k in etree.query(ln.buffer(DUP_DIST)):
                k = int(k)
                if k == i or k in removed:
                    continue
                if edges[k]["line"].length <= ln.length and k < i:
                    continue
                if edges[k]["line"].length < ln.length:
                    continue
                others.append(edges[k]["line"])
            if not others:
                continue
            cover = unary_union(others).buffer(DUP_DIST, quad_segs=2)
            if cover.intersection(ln).length >= DUP_FRAC * ln.length:
                removed.add(i)
        st["dups"] = len(removed)
        edges = [e for i, e in enumerate(edges) if i not in removed]

    parent = {}

    def find(x):
        while parent.setdefault(x, x) != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    for e in edges:
        parent[find(e["a"])] = find(e["b"])
    tot = defaultdict(float)
    near_b = {}
    for e in edges:
        c = find(e["a"])
        tot[c] += e["line"].length
        if c not in near_b:
            near_b[c] = False
        if ctx.ring is not None and ctx.ring.distance(Point(nodes[e["a"]])) < 25.0:
            near_b[c] = True
        if blockers is not None and any(ctx.band.within(Point(nodes[n]), 0.15) for n in (e["a"], e["b"])):
            near_b[c] = True
    keep = []
    for e in edges:
        c = find(e["a"])
        if tot[c] < MIN_COMP and not near_b[c]:
            st["iso_len"] += e["line"].length
            continue
        keep.append(e)
    st["iso"] = len([c for c in tot if tot[c] < MIN_COMP and not near_b[c]])
    out = []
    for e in keep:
        w = dict(e["src"])
        w.pop("road_link", None)
        w["pts"] = [[_r2(x), _r2(z)] for x, z in e["line"].coords]
        out.append(w)
    st["kept"] = len(out)
    st["iso_len"] = round(st["iso_len"])
    log("walkway prune", st)
    benches = []
    for (px, pz), hd, near in bench_pts:
        if near is None:
            continue
        q = nearest_points(near[1], Point(px, pz))[0]
        fx, fz = q.x - px, q.y - pz
        fl = math.hypot(fx, fz)
        if fl < 1e-6:
            fx, fz = math.cos(hd), math.sin(hd)
        else:
            fx, fz = fx / fl, fz / fl
        bx, bz = px - fx * 1.2 + fz * 1.3, pz - fz * 1.2 - fx * 1.3
        benches.append([_r2(bx), _r2(bz), _r2(math.atan2(-fx, -fz)), BENCH])
    return out, benches


def entrance_paths(walks, buildings, band_parts, water_parts, log=print):
    bl = [b for b in buildings if b["k"] == "blok" and not b.get("v")]
    if not bl:
        return walks
    allb = [Polygon(b["ring"]) for b in buildings]
    btree = STRtree(allb)
    bidx = {id(b): i for i, b in enumerate(buildings)}
    wl = [LineString(w["pts"]) for w in walks if len(w["pts"]) >= 2]
    targets = list(wl) + list(band_parts)
    ttree = STRtree(targets) if targets else None
    wparts = list(water_parts)
    wtree = STRtree(wparts) if wparts else None
    added = 0
    new = []
    for b in bl:
        poly = Polygon(b["ring"])
        if not poly.is_valid or poly.area < 80.0:
            continue
        if ttree is None:
            break
        if any(g.distance(poly) < 2.5 for g in (targets[int(k)] for k in ttree.query(poly.buffer(2.5))) if g.geom_type == "LineString"):
            continue
        mrr = poly.minimum_rotated_rectangle
        if mrr.geom_type != "Polygon":
            continue
        cs = list(mrr.exterior.coords)
        sides = sorted(((math.hypot(cs[i + 1][0] - cs[i][0], cs[i + 1][1] - cs[i][1]), i) for i in range(4)), reverse=True)[:2]
        cen = poly.centroid
        best = None
        for _, i in sides:
            mx, mz = (cs[i][0] + cs[i + 1][0]) * 0.5, (cs[i][1] + cs[i + 1][1]) * 0.5
            nx, nz = mx - cen.x, mz - cen.y
            nl = math.hypot(nx, nz) or 1.0
            nx, nz = nx / nl, nz / nl
            start = Point(mx + nx * 0.3, mz + nz * 0.3)
            hit = None
            for k in ttree.query(start.buffer(SEARCH_ENTRANCE)):
                g = targets[int(k)]
                d = g.distance(start)
                if d <= SEARCH_ENTRANCE and (hit is None or d < hit[0]):
                    hit = (d, g)
            if hit is None or hit[0] < 1.5:
                continue
            q = nearest_points(hit[1], start)[0]
            path = LineString([(start.x, start.y), (q.x, q.y)])
            bad = False
            for k in btree.query(path.buffer(0.4)):
                if allb[int(k)].distance(path) < 0.6 and not allb[int(k)].equals(poly):
                    bad = True
                    break
            if not bad and wtree is not None and len(wtree.query(path, predicate="intersects")) > 0:
                bad = True
            if bad:
                continue
            if best is None or hit[0] < best[0]:
                best = (hit[0], path)
        if best is None:
            continue
        pts = [[_r2(x), _r2(z)] for x, z in best[1].coords]
        new.append({"pts": pts, "w": 2.0, "cls": "footway", "name": "", "ow": 0, "walk": True, "wid": None, "surf": ""})
        added += 1
    log("estate entrance paths", added, "of", len(bl), "bloks")
    return walks + new


def filter_sidewalks(sidewalks, bcentres, zone_fn, min_piece=15.0, rural_len=60.0, row_n=4, row_r=25.0):
    parts = _polys(sidewalks)
    if not parts:
        return sidewalks, {"dropped": 0}
    btree = STRtree([Point(c) for c in bcentres]) if bcentres else None
    keep = []
    dropped = Counter()
    for p in parts:
        ln = p.length * 0.5
        if ln < min_piece or p.area < 20.0:
            dropped["short"] += 1
            continue
        c = p.representative_point()
        zone = zone_fn(c.x, c.y)[1]
        if zone != "urban":
            n = 0
            if btree is not None:
                n = len(btree.query(p.buffer(row_r), predicate="intersects"))
            if ln < rural_len or n < row_n:
                dropped["rural"] += 1
                continue
        keep.append(p)
    return (unary_union(keep) if keep else Polygon()), dict(dropped)


def furnish(lines_in_parks, parks, blockers, props_existing, rng, log=print):
    exist = [(p[0], p[1], p[3]) for p in props_existing if p[3] in (BENCH, 1, LAMP_PARK, BIN)]
    etree = STRtree([Point(x, z) for x, z, _ in exist]) if exist else None

    def free(x, z, kind, d):
        pt = Point(x, z)
        if etree is not None:
            for k in etree.query(pt.buffer(d)):
                if exist[int(k)][2] == kind or (kind in (BENCH, LAMP_PARK) and exist[int(k)][2] in (BENCH, 1, LAMP_PARK)):
                    return False
        return True

    out = []
    pp = _polys(parks)
    ptree = STRtree(pp) if pp else None
    stats = Counter()
    for line in lines_in_parks:
        if line.length < 18.0:
            continue
        mid = line.interpolate(0.5, normalized=True)
        if ptree is None:
            break
        inside = [pp[int(k)] for k in ptree.query(mid) if pp[int(k)].contains(mid)]
        if not inside:
            continue
        park = inside[0]
        L = line.length
        s = rng.uniform(8.0, 14.0)
        side = 1.0 if rng.random() < 0.5 else -1.0
        lamp_s = rng.uniform(12.0, 22.0)
        while s < L - 6.0:
            x0, z0 = line.interpolate(s).coords[0]
            x1, z1 = line.interpolate(min(L, s + 0.6)).coords[0]
            dx, dz = x1 - x0, z1 - z0
            dl = math.hypot(dx, dz) or 1.0
            nx, nz = -dz / dl * side, dx / dl * side
            bx, bz = x0 + nx * 2.3, z0 + nz * 2.3
            if park.contains(Point(bx, bz)) and not blockers(bx, bz, 0.5) and free(bx, bz, BENCH, 14.0):
                out.append([_r2(bx), _r2(bz), _r2(math.atan2(-nx, -nz)), BENCH])
                stats["bench"] += 1
                ux, uz = dx / dl, dz / dl
                kx, kz = bx + ux * 1.6, bz + uz * 1.6
                if park.contains(Point(kx, kz)) and not blockers(kx, kz, 0.4) and free(kx, kz, BIN, 25.0):
                    out.append([_r2(kx), _r2(kz), _r2(rng.uniform(-3.1, 3.1)), BIN])
                    stats["bin"] += 1
                side = -side
            s += rng.uniform(22.0, 28.0)
        t = lamp_s
        while t < L - 6.0:
            x0, z0 = line.interpolate(t).coords[0]
            x1, z1 = line.interpolate(min(L, t + 0.6)).coords[0]
            dx, dz = x1 - x0, z1 - z0
            dl = math.hypot(dx, dz) or 1.0
            sg = 1.0 if rng.random() < 0.5 else -1.0
            lx, lz = x0 - dz / dl * sg * 2.1, z0 + dx / dl * sg * 2.1
            if park.contains(Point(lx, lz)) and not blockers(lx, lz, 0.4) and free(lx, lz, LAMP_PARK, 18.0):
                out.append([_r2(lx), _r2(lz), 0.0, LAMP_PARK])
                stats["lamp"] += 1
            t += rng.uniform(28.0, 34.0)
    cross = []
    if len(lines_in_parks) > 1:
        ltree = STRtree(lines_in_parks)
        for i, ln in enumerate(lines_in_parks):
            for k in ltree.query(ln):
                k = int(k)
                if k <= i:
                    continue
                ip = ln.intersection(lines_in_parks[k])
                for q in shapely.get_parts(ip):
                    if q.geom_type == "Point" and ptree is not None:
                        hit = [pp[int(m)] for m in ptree.query(q) if pp[int(m)].contains(q)]
                        if hit:
                            cross.append((q.x, q.y, hit[0]))
    for nx_, nz_, p_ in cross:
        for sgn in (1.0, -1.0):
            fx, fz = nx_ + 2.6 * sgn, nz_ + 2.6 * sgn
            if p_.contains(Point(fx, fz)) and not blockers(fx, fz, 1.0) and rng.random() < 0.5:
                out.append([_r2(fx), _r2(fz), _r2(rng.uniform(-3.1, 3.1)), FLOWERS])
                stats["flower"] += 1
                break
    log("park furnishing", dict(stats))
    return out


def feature_paths(feats, parks, lines, band_parts, bpolys, water_parts, reach=40.0, log=print):
    pp = _polys(parks)
    ptree = STRtree(pp) if pp else None
    targets = list(lines) + list(band_parts)
    ttree = STRtree(targets) if targets else None
    btree = STRtree(list(bpolys)) if bpolys else None
    bpl = list(bpolys)
    wparts = list(water_parts)
    wtree = STRtree(wparts) if wparts else None
    new, benches = [], []

    def clear(ln):
        if btree is not None:
            for k in btree.query(ln.buffer(0.8)):
                if bpl[int(k)].distance(ln) < 0.8:
                    return False
        if wtree is not None and len(wtree.query(ln, predicate="intersects")) > 0:
            return False
        return True

    for f in feats:
        x, z = f[0], f[1]
        r = f[2] if len(f) > 2 else 0.5
        pt = Point(x, z)
        if ptree is None or not any(pp[int(k)].contains(pt) for k in ptree.query(pt)):
            continue
        if ttree is None:
            continue
        near_any = False
        best = None
        for k in ttree.query(pt.buffer(reach)):
            g = targets[int(k)]
            d = g.distance(pt)
            if g.geom_type == "LineString" and d < 3.0 + r:
                near_any = True
                break
            if best is None or d < best[0]:
                best = (d, g)
        if near_any or best is None:
            continue
        for ln2 in new:
            if ln2.distance(pt) < 3.0 + r:
                near_any = True
        if near_any:
            continue
        q = nearest_points(best[1], pt)[0]
        d = math.hypot(q.x - x, q.y - z)
        if d < 1.0:
            continue
        ux, uz = (q.x - x) / d, (q.y - z) / d
        sx, sz = x + ux * (r + 0.4), z + uz * (r + 0.4)
        cands = [[(sx, sz), (q.x, q.y)], [(sx, sz), (sx, q.y), (q.x, q.y)], [(sx, sz), (q.x, sz), (q.x, q.y)]]
        for c in cands:
            ln = LineString(c)
            if ln.length >= 2.0 and clear(ln):
                new.append(ln)
                nx, nz = -uz, ux
                benches.append([_r2(x + nx * (r + 1.8)), _r2(z + nz * (r + 1.8)), _r2(math.atan2(-(-nx), -(-nz))), BENCH])
                break
    log("feature paths", len(new), "of", len(feats), "features")
    return new, benches
