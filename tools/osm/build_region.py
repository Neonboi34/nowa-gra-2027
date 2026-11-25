import argparse
import heapq
import json
import math
import os
import random
import sys

from shapely import constrained_delaunay_triangles, prepare
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import polygonize, unary_union
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from geo import to_game

CHUNK = 256.0

ROAD_CLASSES = {
    "motorway": (0, 18.0),
    "trunk": (1, 14.0),
    "primary": (2, 11.0),
    "secondary": (3, 9.5),
    "tertiary": (4, 8.0),
    "unclassified": (5, 6.5),
}

LAND_LAYERS = ["farmland", "grass", "forest", "wetland", "residential", "industrial", "water"]

LANDUSE_MAP = {
    "farmland": "farmland", "farmyard": "farmland", "orchard": "farmland", "allotments": "farmland",
    "greenhouse_horticulture": "farmland", "plant_nursery": "farmland", "vineyard": "farmland",
    "grass": "grass", "meadow": "grass", "recreation_ground": "grass", "village_green": "grass",
    "cemetery": "grass", "flowerbed": "grass", "greenfield": "grass", "religious": "grass",
    "forest": "forest",
    "residential": "residential", "education": "residential",
    "industrial": "industrial", "commercial": "industrial", "retail": "industrial", "railway": "industrial",
    "garages": "industrial", "construction": "industrial", "quarry": "industrial", "landfill": "industrial",
    "brownfield": "industrial", "military": "industrial",
    "basin": "water", "reservoir": "water",
}
NATURAL_MAP = {"water": "water", "wood": "forest", "wetland": "wetland"}
WATERWAY_WIDTH = {"river": 4.0, "canal": 3.0, "stream": 1.2}

BUILD_LAYERS = {"residential", "industrial"}


def r2(v):
    return round(v, 2)


def geom_points(el):
    return [to_game(g["lat"], g["lon"]) for g in el.get("geometry", []) if g]


def as_polys(g):
    if g.is_empty:
        return []
    if isinstance(g, Polygon):
        return [g]
    if isinstance(g, MultiPolygon):
        return list(g.geoms)
    out = []
    for sub in getattr(g, "geoms", []):
        out.extend(as_polys(sub))
    return out


def triangulate(g, ox, oz):
    flat = []
    for p in as_polys(g):
        if p.area < 0.5:
            continue
        tris = constrained_delaunay_triangles(p)
        for t in getattr(tris, "geoms", []):
            cs = list(t.exterior.coords)[:3]
            for x, z in cs:
                flat.append(r2(x - ox))
                flat.append(r2(z - oz))
    return flat


class SegGrid:
    def __init__(self, cell=24.0):
        self.cell = cell
        self.cells = {}

    def _key(self, x, z):
        return int(math.floor(x / self.cell)), int(math.floor(z / self.cell))

    def add(self, a, b, w):
        dx, dz = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(dx, dz)
        if ln < 1e-6:
            return
        seg = (a, b, w, dx / ln, dz / ln)
        x0, x1 = sorted((a[0], b[0]))
        z0, z1 = sorted((a[1], b[1]))
        k0 = self._key(x0, z0)
        k1 = self._key(x1, z1)
        for i in range(k0[0], k1[0] + 1):
            for j in range(k0[1], k1[1] + 1):
                self.cells.setdefault((i, j), []).append(seg)

    def near(self, x, z, r):
        k = self._key(x, z)
        n = int(math.ceil(r / self.cell))
        seen = set()
        for i in range(k[0] - n, k[0] + n + 1):
            for j in range(k[1] - n, k[1] + n + 1):
                for s in self.cells.get((i, j), ()):
                    if id(s) not in seen:
                        seen.add(id(s))
                        yield s


def seg_dist(px, pz, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dz * dz
    t = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, ((px - a[0]) * dx + (pz - a[1]) * dz) / l2))
    qx, qz = a[0] + t * dx, a[1] + t * dz
    return math.hypot(px - qx, pz - qz)


def seg_side_dist(px, pz, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dz * dz
    if l2 < 1e-9:
        return None
    t = ((px - a[0]) * dx + (pz - a[1]) * dz) / l2
    if t <= 0.02 or t >= 0.98:
        return None
    return math.hypot(px - (a[0] + t * dx), pz - (a[1] + t * dz))


def sample_line(pts, step):
    out = []
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ln = math.hypot(b[0] - a[0], b[1] - a[1])
        if ln < 1e-6:
            continue
        n = max(1, int(ln / step))
        d = ((b[0] - a[0]) / ln, (b[1] - a[1]) / ln)
        for k in range(n):
            t = k / n
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, d))
    return out


def _split_fine(pts, step):
    out = [pts[0]]
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ln = math.hypot(b[0] - a[0], b[1] - a[1])
        n = max(1, int(math.ceil(ln / step)))
        for k in range(1, n + 1):
            t = k / n
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def select_roads(elements, play):
    cands = []
    for el in elements:
        if el["type"] != "way":
            continue
        hw = el.get("tags", {}).get("highway")
        if hw not in ROAD_CLASSES:
            continue
        pts = geom_points(el)
        if len(pts) < 2:
            continue
        line = LineString(pts)
        if not line.intersects(play):
            continue
        rank, w = ROAD_CLASSES[hw]
        cands.append((rank, -line.length, el, pts, w, hw))
    cands.sort(key=lambda c: (c[0], c[1]))
    grid = SegGrid()
    accepted = []
    for rank, negl, el, pts, w, hw in cands:
        fine = _split_fine(pts, 4.0)
        ok = []
        for i in range(len(fine) - 1):
            a, b = fine[i], fine[i + 1]
            ln = math.hypot(b[0] - a[0], b[1] - a[1])
            if ln < 1e-6:
                ok.append(False)
                continue
            ux, uz = (b[0] - a[0]) / ln, (b[1] - a[1]) / ln
            mx, mz = (a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5
            bad = False
            for sa, sb, w2, vx, vz in grid.near(mx, mz, 30.0):
                lim = (w + w2) * 0.5 + 5.0
                if abs(ux * vx + uz * vz) <= 0.75:
                    continue
                sd = seg_side_dist(mx, mz, sa, sb)
                if sd is not None and sd < lim:
                    bad = True
                    break
            ok.append(not bad)
        runs = []
        cur = None
        for i, good in enumerate(ok):
            if good:
                if cur is None:
                    cur = [fine[i]]
                cur.append(fine[i + 1])
            elif cur is not None:
                runs.append(cur)
                cur = None
        if cur is not None:
            runs.append(cur)
        name = el.get("tags", {}).get("name", "")
        for run in runs:
            ls = LineString(run)
            if ls.length < 6.0:
                continue
            simp = list(ls.simplify(0.25).coords)
            for i in range(len(simp) - 1):
                grid.add(simp[i], simp[i + 1], w)
            accepted.append({"pts": simp, "w": w, "cls": hw, "name": name})
    return accepted


def build_graph(roads):
    lines = [LineString(r["pts"]) for r in roads]
    tree = STRtree(lines)
    connectors = []
    for i, ln in enumerate(lines):
        for end in (Point(ln.coords[0]), Point(ln.coords[-1])):
            touching = [j for j in tree.query(end.buffer(0.6)) if j != i and lines[j].distance(end) < 0.6]
            if touching:
                continue
            best = None
            for j in tree.query(end.buffer(14.0)):
                if j == i:
                    continue
                d = lines[j].distance(end)
                lim = (roads[i]["w"] + roads[j]["w"]) * 0.5 + 5.0
                if d < lim and (best is None or d < best[0]):
                    best = (d, j)
            if best:
                q = lines[best[1]].interpolate(lines[best[1]].project(end))
                if q.distance(end) > 0.05:
                    connectors.append((LineString([end, q]), i))
    all_lines = lines + [c[0] for c in connectors]
    owner = list(range(len(lines))) + [c[1] for c in connectors]
    noded = unary_union(all_lines)
    pieces = list(getattr(noded, "geoms", [noded]))
    own_tree = STRtree(all_lines)
    key_of = {}
    nodes_out = []

    def node_id(pt):
        k = (round(pt[0] * 2.0), round(pt[1] * 2.0))
        if k not in key_of:
            key_of[k] = len(nodes_out)
            nodes_out.append([r2(pt[0]), r2(pt[1])])
        return key_of[k]

    edges_out = []
    for pc in pieces:
        if pc.length < 0.3:
            continue
        mid = pc.interpolate(0.5, normalized=True)
        j = int(own_tree.nearest(mid))
        r = roads[owner[j]]
        cs = list(pc.simplify(0.3).coords)
        a = node_id(cs[0])
        b = node_id(cs[-1])
        if a == b:
            continue
        edges_out.append({"a": a, "b": b, "w": r["w"], "cls": r["cls"], "name": r["name"],
                          "pts": [[r2(x), r2(z)] for x, z in cs]})
    return nodes_out, edges_out


def relation_polys(el):
    outers, inners = [], []
    for m in el.get("members", []):
        g = m.get("geometry")
        if not g or len(g) < 2:
            continue
        line = LineString([to_game(p["lat"], p["lon"]) for p in g if p])
        (inners if m.get("role") == "inner" else outers).append(line)
    if not outers:
        return []
    outer = unary_union(list(polygonize(unary_union(outers))))
    if inners:
        inner = unary_union(list(polygonize(unary_union(inners))))
        outer = outer.difference(inner)
    return as_polys(outer)


def collect_land(elements, play):
    layers = {k: [] for k in LAND_LAYERS}
    water_lines = []
    for el in elements:
        tags = el.get("tags", {})
        layer = None
        if "landuse" in tags:
            layer = LANDUSE_MAP.get(tags["landuse"])
        if "natural" in tags and tags["natural"] in NATURAL_MAP:
            layer = NATURAL_MAP[tags["natural"]]
        if el["type"] == "way" and "waterway" in tags and tags["waterway"] in WATERWAY_WIDTH:
            pts = geom_points(el)
            if len(pts) >= 2:
                water_lines.append(LineString(pts).buffer(WATERWAY_WIDTH[tags["waterway"]] * 0.5))
            continue
        if layer is None:
            continue
        if el["type"] == "relation":
            polys = relation_polys(el)
        elif el["type"] == "way":
            pts = geom_points(el)
            if len(pts) < 4 or pts[0] != pts[-1]:
                continue
            p = Polygon(pts)
            if not p.is_valid:
                p = p.buffer(0)
            polys = as_polys(p)
        else:
            continue
        for p in polys:
            if p.intersects(play):
                layers[layer].append(p.simplify(0.4))
    layers["water"].extend(water_lines)
    merged = {}
    for k, v in layers.items():
        g = unary_union(v) if v else Polygon()
        if not g.is_empty:
            if k in ("residential", "industrial"):
                g = g.buffer(9.0, quad_segs=2).buffer(-4.0, quad_segs=2)
            else:
                g = g.buffer(1.2, quad_segs=2).buffer(-1.2, quad_segs=2)
        merged[k] = g.intersection(play)
    return merged


def dash_marks(edges, junctions):
    marks = []
    for e in edges:
        if e["w"] < 9.5:
            continue
        pts = e["pts"]
        acc = 0.0
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            ln = math.hypot(b[0] - a[0], b[1] - a[1])
            if ln < 1e-6:
                continue
            ux, uz = (b[0] - a[0]) / ln, (b[1] - a[1]) / ln
            t = (-acc) % 7.0
            while t + 3.0 <= ln:
                cx, cz = a[0] + ux * (t + 1.5), a[1] + uz * (t + 1.5)
                near = any(math.hypot(cx - jx, cz - jz) < jr for jx, jz, jr in junctions)
                if not near:
                    p0 = (a[0] + ux * t, a[1] + uz * t)
                    p1 = (a[0] + ux * (t + 3.0), a[1] + uz * (t + 3.0))
                    marks.append(LineString([p0, p1]).buffer(0.15, cap_style="flat"))
                t += 7.0
            acc += ln
    return marks


def _orient_ccw(coords):
    area = 0.0
    for i in range(len(coords) - 1):
        area += coords[i][0] * coords[i + 1][1] - coords[i + 1][0] * coords[i][1]
    return coords if area > 0 else list(reversed(coords))


def _lot_angle(poly):
    mrr = poly.minimum_rotated_rectangle
    cs = list(mrr.exterior.coords)
    best = None
    for i in range(len(cs) - 1):
        dx, dz = cs[i + 1][0] - cs[i][0], cs[i + 1][1] - cs[i][1]
        ln = math.hypot(dx, dz)
        if best is None or ln > best[0]:
            best = (ln, math.atan2(dz, dx))
    return best[1] if best else 0.0


def _cells(poly, ang, size):
    c, s = math.cos(-ang), math.sin(-ang)
    cx, cz = poly.centroid.x, poly.centroid.y

    def rot(x, z, cc, ss):
        dx, dz = x - cx, z - cz
        return cx + dx * cc - dz * ss, cz + dx * ss + dz * cc

    local = Polygon([rot(x, z, c, s) for x, z in poly.exterior.coords])
    minx, minz, maxx, maxz = local.bounds
    out = []
    z = minz
    while z < maxz:
        x = minx
        while x < maxx:
            cell = box(x, z, x + size, z + size)
            back = Polygon([rot(px, pz, math.cos(ang), math.sin(ang)) for px, pz in cell.exterior.coords])
            out.append(back)
            x += size
        z += size
    return out


def _add_building(placed, poly, h, kind):
    if poly.is_empty or poly.area < 18.0:
        return
    for p in as_polys(poly):
        if p.area < 18.0:
            continue
        p = p.simplify(0.3)
        if p.is_empty or not isinstance(p, Polygon):
            continue
        ring = _orient_ccw(list(p.exterior.coords))
        tris = []
        for t in getattr(constrained_delaunay_triangles(Polygon(ring)), "geoms", []):
            tris.extend(list(t.exterior.coords)[:3])
        if not tris:
            continue
        placed.append({"ring": ring[:-1], "tris": tris, "h": h, "k": kind,
                       "c": (p.centroid.x, p.centroid.y)})


def gen_buildings(land, roads_union, urban, centers, rng):
    placed = []

    def city_factor(x, z):
        best = 0.0
        for cx, cz, rad, kind in centers:
            d = math.hypot(x - cx, z - cz)
            if d < rad:
                f = (1.0 - d / rad) * {"city": 1.0, "town": 0.55}.get(kind, 0.3)
                best = max(best, f)
        return best

    ind = land["industrial"]
    prepare(ind)
    lots = urban.difference(roads_union.buffer(2.0, quad_segs=2))
    for lot in as_polys(lots):
        lot = lot.buffer(-0.5, quad_segs=1)
        for lot in as_polys(lot):
            if lot.area < 40.0:
                continue
            ctr = lot.representative_point()
            cf = city_factor(ctr.x, ctr.y)
            is_ind = ind.contains(ctr)
            ang = _lot_angle(lot)
            edge = lot.exterior
            if is_ind:
                for cell in _cells(lot, ang, rng.uniform(22, 30)):
                    part = cell.intersection(lot).buffer(-2.5, quad_segs=1)
                    if rng.random() < 0.8:
                        _add_building(placed, part, rng.uniform(6, 11), "industrial")
            elif cf > 0.45:
                size = rng.uniform(15, 19)
                for cell in _cells(lot, ang, size):
                    part = cell.intersection(lot)
                    if part.is_empty:
                        continue
                    pc = part.representative_point()
                    if edge.distance(pc) > 13.0:
                        continue
                    h = rng.uniform(12, 20) * (0.8 + cf * 0.5)
                    _add_building(placed, part.buffer(-0.35, quad_segs=1), h, "city")
            elif cf > 0.12:
                for cell in _cells(lot, ang, rng.uniform(15, 19)):
                    part = cell.intersection(lot).buffer(-2.8, quad_segs=1)
                    if part.is_empty or rng.random() < 0.2:
                        continue
                    if edge.distance(part.representative_point()) > 16.0 and rng.random() < 0.6:
                        continue
                    _add_building(placed, part, rng.uniform(9, 16), "block")
            else:
                for cell in _cells(lot, ang, rng.uniform(12, 15)):
                    part = cell.intersection(lot)
                    if part.is_empty or part.area < 60.0 or rng.random() < 0.3:
                        continue
                    pc = part.representative_point()
                    if edge.distance(pc) > 11.0:
                        continue
                    w, d = rng.uniform(7, 9.5), rng.uniform(7, 9)
                    c, s = math.cos(ang), math.sin(ang)
                    house = Polygon([(pc.x + c * ax - s * az, pc.y + s * ax + c * az)
                                     for ax, az in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2))])
                    if lot.buffer(-1.0).contains(house):
                        _add_building(placed, house, rng.uniform(4, 6.5), "house")
    return placed


def gen_trees(land, roads_union, buildings, rng):
    trees = []
    bunion = unary_union([Polygon(b["ring"]).buffer(1.5) for b in buildings]) if buildings else Polygon()
    prepare(bunion)
    blocked = roads_union.buffer(2.0)
    prepare(blocked)
    specs = [("forest", 4.2, 1.0), ("grass", 14.0, 0.25), ("residential", 16.0, 0.35), ("wetland", 9.0, 0.4)]
    for layer, step, chance in specs:
        area = land[layer]
        if area.is_empty:
            continue
        minx, minz, maxx, maxz = area.bounds
        z = minz
        while z < maxz:
            x = minx
            while x < maxx:
                if rng.random() < chance:
                    px = x + rng.uniform(-step * 0.45, step * 0.45)
                    pz = z + rng.uniform(-step * 0.45, step * 0.45)
                    p = Point(px, pz)
                    if area.contains(p) and not blocked.contains(p):
                        if not bunion.contains(p):
                            s = rng.uniform(2.2, 4.0) if layer == "forest" else rng.uniform(1.8, 3.4)
                            trees.append([r2(px), r2(pz), r2(s), 0 if layer == "forest" else 1])
                x += step
            z += step
    return trees


def dijkstra(nodes, edges, start, goal):
    adj = {}
    cls_cost = {"motorway": 1.0, "trunk": 1.0, "primary": 1.0, "secondary": 1.1, "tertiary": 1.6, "unclassified": 2.5}
    for ei, e in enumerate(edges):
        ln = LineString(e["pts"]).length * cls_cost.get(e["cls"], 2.0)
        adj.setdefault(e["a"], []).append((e["b"], ln, ei, False))
        adj.setdefault(e["b"], []).append((e["a"], ln, ei, True))
    dist = {start: 0.0}
    prev = {}
    pq = [(0.0, start)]
    while pq:
        d, u = heapq.heappop(pq)
        if u == goal:
            break
        if d > dist.get(u, 1e18):
            continue
        for v, w, ei, rev in adj.get(u, []):
            nd = d + w
            if nd < dist.get(v, 1e18):
                dist[v] = nd
                prev[v] = (u, ei, rev)
                heapq.heappush(pq, (nd, v))
    if goal not in prev and goal != start:
        return None
    path = []
    cur = goal
    while cur != start:
        u, ei, rev = prev[cur]
        pts = edges[ei]["pts"]
        path = (list(reversed(pts)) if rev else list(pts))[:-1] + path if path else (list(reversed(pts)) if rev else list(pts))
        cur = u
    return path


def build_bus_route(nodes, edges, stops, spawn):
    best_start = min(stops, key=lambda s: math.hypot(s["pos"][0] - spawn[0], s["pos"][1] - spawn[1]))
    cand = [s for s in stops if 260 < math.hypot(s["pos"][0] - best_start["pos"][0], s["pos"][1] - best_start["pos"][1]) < 420]
    if not cand:
        return None
    adj = {}
    for e in edges:
        adj.setdefault(e["a"], set()).add(e["b"])
        adj.setdefault(e["b"], set()).add(e["a"])
    seen = set()
    best_comp = set()
    for s0 in adj:
        if s0 in seen:
            continue
        comp = {s0}
        stack = [s0]
        seen.add(s0)
        while stack:
            u = stack.pop()
            for v in adj[u]:
                if v not in seen:
                    seen.add(v)
                    comp.add(v)
                    stack.append(v)
        if len(comp) > len(best_comp):
            best_comp = comp
    main_ids = sorted(best_comp)
    node_pts = [Point(nodes[i]) for i in main_ids]
    ntree = STRtree(node_pts)

    def near_node(p):
        return main_ids[int(ntree.nearest(Point(p)))]

    a = near_node(best_start["pos"])
    for target in sorted(cand, key=lambda s: s["pos"][0]):
        b = near_node(target["pos"])
        there = dijkstra(nodes, edges, a, b)
        if not there or len(there) < 3:
            continue
        back = dijkstra(nodes, edges, b, a)
        if not back:
            continue
        path = there + back[1:]
        line = LineString(path)
        route_stops = []
        for s in stops:
            p = Point(s["pos"])
            if line.distance(p) < 9.0:
                route_stops.append((line.project(p), s["name"]))
        route_stops.sort()
        dedup = []
        for d, n in route_stops:
            if not dedup or d - dedup[-1][0] > 150.0:
                dedup.append((d, n))
        return {"id": "bus_100", "name": "100", "loop": True,
                "pts": [[r2(x), r2(z)] for x, z in line.simplify(0.3).coords],
                "stops": [{"d": r2(d), "name": n} for d, n in dedup]}
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--region", required=True)
    ap.add_argument("--bbox", required=True, help="south,west,north,east")
    ap.add_argument("--spawn", required=True, help="lat,lon")
    ap.add_argument("--seed", type=int, default=2027)
    args = ap.parse_args()

    s, w, n, e = [float(v) for v in args.bbox.split(",")]
    corners = [to_game(s, w), to_game(s, e), to_game(n, w), to_game(n, e)]
    minx = max(corners[0][0], corners[2][0]) + 2.0
    maxx = min(corners[1][0], corners[3][0]) - 2.0
    minz = max(corners[2][1], corners[3][1]) + 2.0
    maxz = min(corners[0][1], corners[1][1]) - 2.0
    play = box(minx, minz, maxx, maxz)
    print("play rect", round(minx, 1), round(minz, 1), round(maxx, 1), round(maxz, 1), flush=True)

    with open(args.src, encoding="utf-8") as f:
        elements = json.load(f)["elements"]

    roads = select_roads(elements, play.buffer(40))
    print("roads accepted", len(roads), flush=True)
    nodes, edges = build_graph(roads)
    print("graph", len(nodes), "nodes", len(edges), "edges", flush=True)

    deg = {}
    for ed in edges:
        deg[ed["a"]] = deg.get(ed["a"], 0) + 1
        deg[ed["b"]] = deg.get(ed["b"], 0) + 1
    junctions = []
    for i, c in deg.items():
        if c >= 3:
            wmax = max(ed["w"] for ed in edges if ed["a"] == i or ed["b"] == i)
            junctions.append((nodes[i][0], nodes[i][1], wmax * 0.7))

    road_buf = [LineString(ed["pts"]).buffer(ed["w"] * 0.5, quad_segs=3) for ed in edges]
    roads_union = unary_union(road_buf)
    marks_union = unary_union(dash_marks(edges, junctions)) if edges else Polygon()

    land = collect_land(elements, play)
    land["industrial"] = land["industrial"].difference(land["water"])
    land["residential"] = land["residential"].difference(land["water"]).difference(land["industrial"])
    urban = land["residential"].union(land["industrial"])
    for k in ("farmland", "grass", "forest", "wetland"):
        land[k] = land[k].difference(land["water"]).difference(urban)
    print("land layers", {k: round(v.area) for k, v in land.items()}, flush=True)

    rails = []
    for el in elements:
        if el["type"] == "way" and el.get("tags", {}).get("railway") in ("rail", "light_rail", "narrow_gauge"):
            if el["tags"].get("service") in ("yard", "siding", "spur", "crossover"):
                continue
            pts = geom_points(el)
            if len(pts) >= 2:
                rails.append(LineString(pts).simplify(0.3))
    rail_union = unary_union([r.buffer(1.8, cap_style="flat") for r in rails]).intersection(play) if rails else Polygon()

    places = []
    centers = []
    stops = []
    stations = []
    for el in elements:
        if el["type"] != "node":
            continue
        t = el.get("tags", {})
        x, z = to_game(el["lat"], el["lon"])
        if not play.contains(Point(x, z)):
            continue
        if "place" in t and t.get("name"):
            places.append({"name": t["name"], "type": t["place"], "pos": [r2(x), r2(z)]})
            rad = {"city": 260.0, "town": 90.0, "suburb": 70.0, "village": 35.0}.get(t["place"])
            if rad:
                centers.append((x, z, rad, t["place"]))
        if t.get("highway") == "bus_stop":
            p = Point(x, z)
            if roads_union.distance(p) < 6.0:
                stops.append({"name": t.get("name", "Stop"), "pos": [r2(x), r2(z)]})
        if t.get("railway") in ("station", "halt"):
            stations.append({"name": t.get("name", "Station"), "pos": [r2(x), r2(z)], "type": t["railway"]})

    rng = random.Random(args.seed)
    urban = land["residential"].union(land["industrial"])
    for cx_, cz_, rad, kind in centers:
        if kind == "city":
            urban = urban.union(Point(cx_, cz_).buffer(rad * 0.85))
    urban = urban.difference(land["water"]).difference(rail_union.buffer(1.0)).intersection(play)
    land["residential"] = urban.difference(land["industrial"])
    for k in ("farmland", "grass", "forest", "wetland"):
        land[k] = land[k].difference(urban)
    buildings = gen_buildings(land, roads_union, urban, centers, rng)
    print("buildings", len(buildings), flush=True)
    trees = gen_trees(land, roads_union.union(rail_union), buildings, rng)
    print("trees", len(trees), flush=True)

    sx, sz = to_game(*[float(v) for v in args.spawn.split(",")])
    spawn_pt = Point(sx, sz)
    best = None
    for ed in edges:
        g = LineString(ed["pts"])
        d = g.distance(spawn_pt)
        if best is None or d < best[0]:
            best = (d, g, ed)
    g = best[1]
    p = g.interpolate(g.project(spawn_pt))
    spawn = [r2(p.x), r2(p.y)]

    route = build_bus_route(nodes, edges, stops, spawn)
    print("bus route", None if route is None else (len(route["pts"]), len(route["stops"])), flush=True)

    out_dir = os.path.join(args.out, args.region)
    chunk_dir = os.path.join(out_dir, "chunks")
    os.makedirs(chunk_dir, exist_ok=True)
    for fn in os.listdir(chunk_dir):
        if fn.endswith(".json"):
            os.remove(os.path.join(chunk_dir, fn))

    cx0, cx1 = int(math.floor(minx / CHUNK)), int(math.floor(maxx / CHUNK))
    cz0, cz1 = int(math.floor(minz / CHUNK)), int(math.floor(maxz / CHUNK))
    btree_pts = [Point(b["c"]) for b in buildings]
    ttree_pts = [Point(t[0], t[1]) for t in trees]
    btree = STRtree(btree_pts)
    ttree = STRtree(ttree_pts)
    chunk_list = []
    for cx in range(cx0, cx1 + 1):
        for cz in range(cz0, cz1 + 1):
            ox, oz = cx * CHUNK, cz * CHUNK
            cb = box(ox, oz, ox + CHUNK, oz + CHUNK).intersection(play)
            if cb.is_empty:
                continue
            data = {"cx": cx, "cz": cz, "origin": [ox, oz], "size": CHUNK,
                    "bounds": [r2(v - o) for v, o in zip(cb.bounds, (ox, oz, ox, oz))], "layers": {}}
            for k in LAND_LAYERS:
                data["layers"][k] = triangulate(land[k].intersection(cb), ox, oz)
            data["rail"] = triangulate(rail_union.intersection(cb), ox, oz)
            data["road"] = triangulate(roads_union.intersection(cb), ox, oz)
            data["marks"] = triangulate(marks_union.intersection(cb), ox, oz)
            data["buildings"] = []
            for i in btree.query(cb):
                b = buildings[i]
                if cb.contains(btree_pts[i]):
                    ring = [v for x, z in b["ring"] for v in (r2(x - ox), r2(z - oz))]
                    tris = [v for x, z in b["tris"] for v in (r2(x - ox), r2(z - oz))]
                    data["buildings"].append({"r": ring, "t": tris, "h": r2(b["h"]), "k": b["k"]})
            data["trees"] = []
            for i in ttree.query(cb):
                t = trees[i]
                if cb.contains(ttree_pts[i]):
                    data["trees"].append([r2(t[0] - ox), r2(t[1] - oz)] + t[2:])
            name = "c_%d_%d.json" % (cx, cz)
            with open(os.path.join(chunk_dir, name), "w", encoding="utf-8") as f:
                json.dump(data, f, separators=(",", ":"), ensure_ascii=False)
            chunk_list.append([cx, cz])

    region = {
        "id": args.region,
        "chunk_size": CHUNK,
        "scale": 25,
        "bounds": [r2(minx), r2(minz), r2(maxx), r2(maxz)],
        "chunks": chunk_list,
        "spawn": spawn,
        "places": places,
        "bus_stops": stops,
        "stations": stations,
        "bus_routes": [route] if route else [],
        "attribution": "Map data (c) OpenStreetMap contributors, ODbL",
    }
    with open(os.path.join(out_dir, "region.json"), "w", encoding="utf-8") as f:
        json.dump(region, f, separators=(",", ":"), ensure_ascii=False)
    with open(os.path.join(out_dir, "roads.json"), "w", encoding="utf-8") as f:
        json.dump({"nodes": nodes, "edges": edges}, f, separators=(",", ":"), ensure_ascii=False)
    print("chunks", len(chunk_list), flush=True)


if __name__ == "__main__":
    main()
