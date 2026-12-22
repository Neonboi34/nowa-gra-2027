import argparse
import base64
import gzip
import io
import json
import math
import random
import struct
import sys
from pathlib import Path

from PIL import Image, ImageDraw
from shapely import constrained_delaunay_triangles
from shapely.geometry import LinearRing, LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import substring, unary_union

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "osm"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np
import shapely
from scipy.ndimage import gaussian_filter
import path_kinds as pk
import rail_zone
import town_life
import water_zone
from build_region import GARDEN_KINDS, GATE_POST, TOWN_FENCE_INSET, remote_bias, sections_flush, yard_items
from street_clearance import EntranceGuard, clear_street_trees, prop_footprint, relocate
from shapely.ops import nearest_points

CHUNK = 256.0
GRID = 6
SIZE = CHUNK * GRID
WORLD = "test"
REGION = "testbed"
OUT_DEFAULT = Path(__file__).resolve().parents[2] / "game" / "data" / "worlds" / WORLD

SIDEWALK = 2.5
WALK_OFF = 1.25
KERB_RADIUS = 2.5
ZEBRA_DEPTH = 2.6

SPAWN = (326.0, 348.0)
TOWN = {"name": "Testowo", "kind": "town", "pos": (400.0, 400.0), "core": 260.0}
SIGNALS = [(320.0, 320.0)]

TOWN_XS = [160.0, 320.0, 480.0, 640.0]
TOWN_ZS = [160.0, 320.0, 480.0, 640.0]
SITES = [[520.0, 850.0, -math.pi / 2, "ptm", 0], [300.0, 664.0, math.pi, "pharmacy", 0], [350.0, 664.0, math.pi, "pharmacy", 1]]
BLOCK_PLAN = {
    (0, 0): "houses", (1, 0): "kamienica", (2, 0): "mixed",
    (0, 1): "blocks", (1, 1): "park", (2, 1): "kamienica",
    (0, 2): "mixed", (1, 2): "houses", (2, 2): "blocks",
}

ROADS = [
    {"id": "ring", "name": "Ring Road", "cls": "tertiary", "w": 7.0, "closed": True, "r": 100.0,
     "pts": [(64, 64), (1472, 64), (1472, 1472), (64, 1472)]},
    {"id": "loop", "name": "Testowo Loop", "cls": "residential", "w": 6.2, "closed": True, "r": 14.0,
     "pts": [(160, 160), (640, 160), (640, 640), (160, 640)]},
    {"id": "main", "name": "Main Street", "cls": "tertiary", "w": 7.0, "pts": [(320, 64), (320, 640)]},
    {"id": "market", "name": "Market Street", "cls": "tertiary", "w": 7.0, "pts": [(64, 320), (640, 320)]},
    {"id": "link", "name": "South Link", "cls": "tertiary", "w": 7.0, "pts": [(480, 160), (480, 1060)]},
    {"id": "cross", "name": "Cross Street", "cls": "residential", "w": 6.2, "pts": [(160, 480), (640, 480)]},
    {"id": "avenue", "name": "Test Avenue", "cls": "tertiary", "w": 7.0, "pts": [(64, 1060), (1472, 1060)]},
    {"id": "speedway", "name": "Speedway", "cls": "primary", "w": 10.0, "pts": [(64, 1300), (1472, 1300)]},
    {"id": "serpentine", "name": "Serpentine", "cls": "secondary", "w": 8.0, "r": 60.0,
     "pts": [(700, 1060), (700, 1235), (880, 1235), (960, 1140), (1070, 1140), (1140, 1235), (1250, 1235), (1250, 1060)]},
    {"id": "hill_lane", "name": "Hill Lane", "cls": "residential", "w": 5.5, "r": 22.0,
     "pts": [(1472, 185), (1300, 185), (1300, 275), (1472, 275)]},
]

ROAD_ZONES = [
    {"profile": "CITY", "rect": [150.0, 150.0, 490.0, 490.0]},
    {"profile": "TOWN", "rect": [140.0, 140.0, 670.0, 670.0]},
    {"profile": "VILLAGE", "rect": [40.0, 1010.0, 690.0, 1110.0]},
    {"profile": "WILD", "rect": [1150.0, 0.0, 1600.0, 1600.0]},
    {"profile": "RURAL", "rect": [0.0, 0.0, 1150.0, 1600.0]},
]
PAD = (120.0, 1070.0, 320.0, 1270.0)
PAD_GRID = 25.0
AIR_RUNWAY = (570.0, 967.5, 1020.0, 1002.5)
AIR_APRON = (605.0, 1008.0, 695.0, 1042.0)
AIR_STRIP = (640.0, 1002.0, 652.0, 1058.0)
AIR_HANGAR = (700.0, 1016.0, 724.0, 1042.0, 8.5)
AIR_FUEL = (686.0, 1034.0)
AIR_SOCKS = [(612.0, 944.0), (1002.0, 1026.0)]
SURFACES = [
    {"rect": list(PAD), "name": "asphalt", "grip": 1.0, "roll": 1.0},
    {"rect": list(AIR_APRON), "name": "asphalt", "grip": 1.0, "roll": 1.0},
    {"rect": list(AIR_STRIP), "name": "asphalt", "grip": 1.0, "roll": 1.0},
    {"rect": list(AIR_RUNWAY), "name": "grass", "grip": 0.78, "roll": 2.2},
]

HILL = (1330.0, 600.0, 38.0, 9.0)
POND = (1230.0, 860.0, 26.0)
SLOPE_HILL = (1348.0, 230.0, 108.0, 12.5)
SLOPE_KNOLL = (1345.0, 435.0, 57.0, 10.0)
SLOPE_HOUSES = [
    (1400.0, 208.0, 1415.0, 219.0, 6.2, 195.0),
    (1345.0, 212.0, 1360.0, 223.0, 6.6, 195.0),
    (1380.0, 296.0, 1395.0, 307.0, 6.0, 285.0),
]
SLOPE_BUILDINGS = [
    (1325.0, 125.0, 1365.0, 139.0, 15.0, "blok"),
    (1256.0, 210.0, 1280.0, 226.0, 16.0, "kamienica"),
    (1252.0, 246.0, 1272.0, 258.0, 7.0, "barn"),
    (1440.0, 238.0, 1444.5, 241.5, 2.8, "barn"),
]
SLOPE_GARAGE = [1372.5, 318.0, 0.0, 50]
SLOPE_LINES = [
    ((1380.0, 196.0), (1380.0, 250.0), 13),
    ((1440.0, 200.0), (1440.0, 232.0), 26),
    ((1295.0, 435.0), (1395.0, 435.0), 12),
    ((1320.0, 470.0), (1370.0, 470.0), 13),
]
SLOPE_PROPS = [
    [1420.0, 179.0, math.pi, 1], [1350.0, 179.0, math.pi, 1], [1450.0, 181.0, 0.0, 24],
    [1362.0, 427.0, 0.4, 0], [1330.0, 447.0, 0.0, 44, 1], [1352.0, 444.0, 0.0, 5], [1345.0, 405.0, 1.0, 24],
    [1335.0, 424.0, 0.0, 2], [1356.0, 447.0, 0.0, 2], [1345.0, 414.0, math.pi, 1],
    [1355.0, 424.0, 0.0, 3], [1322.0, 440.0, 1.2, 3], [1368.0, 441.0, 2.0, 3], [1340.0, 455.0, 0.5, 3],
    [1285.0, 235.0, 0.0, 5],
]
SLOPE_TREES = [
    [1315.0, 420.0, 2.4, 2], [1372.0, 421.0, 2.2, 6], [1371.0, 454.0, 2.6, 8], [1318.0, 454.0, 2.0, 12],
    [1345.0, 478.0, 2.8, 3], [1270.0, 300.0, 2.5, 2], [1285.0, 322.0, 2.2, 6], [1445.0, 145.0, 2.6, 3],
    [1395.0, 150.0, 2.2, 8], [1235.0, 270.0, 2.4, 2],
]
TERRAIN_CELL = 2.0
RELIEF = None
TRACK_RECT = (128.0, 1296.0, 258.0, 154.0)
TERRAIN_ORIGIN = (-64.0, -64.0)
MINIMAP_MPP = 2.0
LAMP_SPACING = 70.0
LAMP_HOME_REACH = 45.0
SPLIT_EDGE = 24.0
ISOLATED = [
    {"x": 822.0, "z": 82.0, "front": -1, "frontage": 76.0, "fence": "full", "garage": True, "car": False},
    {"x": 1195.0, "z": 26.0, "front": 1, "frontage": 57.0, "fence": "full", "garage": False, "car": True},
    {"x": 980.0, "z": 1420.0, "front": 1, "frontage": 1460.0, "fence": "none", "garage": True, "car": True},
]
ISOLATED_SIZE = (10.0, 8.5, 4.6)
RAIL_FENCE_CLEAR = 3.0
TREE_SPACING = 26.0
GATE_OPENING = 2.7


def r2(v):
    return round(float(v), 2)


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def arc_round(pts, radius, closed):
    n = len(pts)
    out = []
    for i in range(n):
        if not closed and (i == 0 or i == n - 1):
            out.append(tuple(map(float, pts[i])))
            continue
        p, v, q = pts[i - 1], pts[i], pts[(i + 1) % n]
        u1 = ((v[0] - p[0]), (v[1] - p[1]))
        l1 = math.hypot(*u1)
        u1 = (u1[0] / l1, u1[1] / l1)
        u2 = ((q[0] - v[0]), (q[1] - v[1]))
        l2 = math.hypot(*u2)
        u2 = (u2[0] / l2, u2[1] / l2)
        cross = u1[0] * u2[1] - u1[1] * u2[0]
        phi = math.acos(max(-1.0, min(1.0, u1[0] * u2[0] + u1[1] * u2[1])))
        if abs(phi) < 1e-6 or radius <= 0:
            out.append(tuple(map(float, v)))
            continue
        t = radius * math.tan(phi / 2.0)
        entry = (v[0] - u1[0] * t, v[1] - u1[1] * t)
        s = 1.0 if cross > 0 else -1.0
        n1 = (-u1[1] * s, u1[0] * s)
        c = (entry[0] + n1[0] * radius, entry[1] + n1[1] * radius)
        a0 = math.atan2(entry[1] - c[1], entry[0] - c[0])
        steps = max(4, int(math.ceil(radius * phi / 4.0)))
        for k in range(steps + 1):
            a = a0 + s * phi * k / steps
            out.append((c[0] + radius * math.cos(a), c[1] + radius * math.sin(a)))
    if closed:
        out.append(out[0])
    return out


def road_path(rd):
    return arc_round(rd["pts"], rd.get("r", 0.0), rd.get("closed", False))


def min_radius(pts):
    best = 1e9
    for i in range(1, len(pts) - 1):
        a, b, c = pts[i - 1], pts[i], pts[i + 1]
        area2 = abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]))
        if area2 < 1e-9:
            continue
        best = min(best, dist(a, b) * dist(b, c) * dist(a, c) / (2.0 * area2))
    return best


def cut_path(pts, d0, d1):
    out = []
    acc = 0.0
    out_started = False
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        seg = dist(a, b)
        if seg < 1e-9:
            continue
        s0, s1 = acc, acc + seg
        if s1 > d0 and s0 < d1:
            lo = max(d0, s0)
            hi = min(d1, s1)
            pa = (a[0] + (b[0] - a[0]) * (lo - s0) / seg, a[1] + (b[1] - a[1]) * (lo - s0) / seg)
            pb = (a[0] + (b[0] - a[0]) * (hi - s0) / seg, a[1] + (b[1] - a[1]) * (hi - s0) / seg)
            if not out_started:
                out.append(pa)
                out_started = True
            out.append(pb)
        acc = s1
    clean = [out[0]]
    for p in out[1:]:
        if dist(p, clean[-1]) > 1e-6:
            clean.append(p)
    return clean


def build_graph():
    paths = {rd["id"]: road_path(rd) for rd in ROADS}
    lines = {k: LineString(v) for k, v in paths.items()}
    junctions = {}

    def add_j(p):
        key = (round(p[0], 2), round(p[1], 2))
        junctions[key] = True

    ids = [rd["id"] for rd in ROADS]
    for i, a in enumerate(ids):
        for b in ids[i + 1:]:
            inter = lines[a].intersection(lines[b])
            if inter.is_empty:
                continue
            geoms = list(getattr(inter, "geoms", [inter]))
            for g in geoms:
                if g.geom_type != "Point":
                    raise SystemExit("roads %s and %s overlap" % (a, b))
                add_j((g.x, g.y))
    for rd in ROADS:
        if rd.get("closed"):
            continue
        for p in (paths[rd["id"]][0], paths[rd["id"]][-1]):
            if not any(dist(p, j) < 0.05 for j in junctions):
                raise SystemExit("dead end on road %s at %s" % (rd["id"], p))
    node_keys = sorted(junctions)
    node_id = {k: i for i, k in enumerate(node_keys)}
    edges = []
    for rd in ROADS:
        pts = paths[rd["id"]]
        line = lines[rd["id"]]
        total = line.length
        cuts = []
        for k in node_keys:
            if line.distance(Point(k)) < 0.02:
                cuts.append((line.project(Point(k)), k))
        cuts.sort()
        if rd.get("closed"):
            seq = [(d, k) for d, k in cuts]
            seq.append((seq[0][0] + total, seq[0][1]))
            src = pts + pts[1:]
        else:
            seq = cuts
            src = pts
        for (d0, k0), (d1, k1) in zip(seq[:-1], seq[1:]):
            if d1 - d0 < 1.0:
                continue
            seg = cut_path(src, d0, d1)
            seg[0] = k0
            seg[-1] = k1
            edges.append({"a": node_id[k0], "b": node_id[k1], "w": rd["w"], "cls": rd["cls"], "name": rd["name"],
                          "ow": 0, "pts": [[r2(x), r2(z)] for x, z in seg], "road": rd["id"]})
    nodes = [list(k) for k in node_keys]
    widest = [0.0] * len(nodes)
    degree = [0] * len(nodes)
    for e in edges:
        for n in (e["a"], e["b"]):
            widest[n] = max(widest[n], e["w"])
            degree[n] += 1
    jr = [r2(widest[i] + 0.8) if degree[i] >= 3 else 0.0 for i in range(len(nodes))]
    signals = []
    for sx, sz in SIGNALS:
        nid = node_id[(round(sx, 2), round(sz, 2))]
        signals.append({"nodes": [nid], "pos": [sx, sz]})
    return nodes, edges, jr, signals


def arm_dir(edge, at_a):
    pts = edge["pts"] if at_a else edge["pts"][::-1]
    p0 = pts[0]
    for q in pts[1:]:
        if dist(p0, q) >= 4.0:
            d = dist(p0, q)
            return ((q[0] - p0[0]) / d, (q[1] - p0[1]) / d)
    q = pts[-1]
    d = dist(p0, q)
    return ((q[0] - p0[0]) / d, (q[1] - p0[1]) / d)


def has_sidewalk(edge):
    return all(TOWN_XS[0] <= x <= TOWN_XS[-1] and TOWN_ZS[0] <= z <= TOWN_ZS[-1]
               for x, z in edge["pts"])


def build_walks(nodes, edges, jr):
    arms = {i: [] for i in range(len(nodes))}
    for ei, e in enumerate(edges):
        arms[e["a"]].append((ei, True))
        arms[e["b"]].append((ei, False))
    wnodes = []
    wkeys = {}

    def wnode(key, p):
        if key not in wkeys:
            wkeys[key] = len(wnodes)
            wnodes.append([r2(p[0]), r2(p[1])])
        return wkeys[key]

    corner = {}
    arm_info = {}
    crossings = []
    for n in range(len(nodes)):
        if not any(has_sidewalk(edges[ei]) for ei, _ in arms[n]):
            continue
        lst = []
        for ei, at_a in arms[n]:
            u = arm_dir(edges[ei], at_a)
            lst.append((math.atan2(u[1], u[0]), ei, at_a, u))
        lst.sort()
        cnt = len(lst)
        if cnt < 2:
            continue
        j = nodes[n]
        for k in range(cnt):
            a = lst[k]
            b = lst[(k + 1) % cnt]
            da = edges[a[1]]["w"] * 0.5 + WALK_OFF
            db = edges[b[1]]["w"] * 0.5 + WALK_OFF
            ua, ub = a[3], b[3]
            na = (-ua[1], ua[0])
            nb = (-ub[1], ub[0])
            det = ua[0] * (-ub[1]) - (-ub[0]) * ua[1]
            rhs = (-(na[0] * da + nb[0] * db), -(na[1] * da + nb[1] * db))
            if abs(det) < 1e-6:
                sa = 0.0
            else:
                sa = (rhs[0] * (-ub[1]) - (-ub[0]) * rhs[1]) / det
            pt = (j[0] + ua[0] * sa + na[0] * da, j[1] + ua[1] * sa + na[1] * da)
            corner[(n, k)] = (wnode((n, k), pt), pt)
        for k, (_, ei, at_a, u) in enumerate(lst):
            left = corner[(n, k)]
            right = corner[(n, (k - 1) % cnt)]
            arm_info[(ei, at_a)] = (left, right)
            if cnt >= 3 and has_sidewalk(edges[ei]):
                setback = jr[n] + 1.5
                mid = (j[0] + u[0] * setback, j[1] + u[1] * setback)
                d = edges[ei]["w"] * 0.5 + WALK_OFF
                endpoints = [(mid[0] + side * u[1] * d, mid[1] - side * u[0] * d) for side in (-1, 1)]
                crossing = [(wnode((n, ei, side), p), p) for side, p in enumerate(endpoints)]
                crossings.append((n, ei, *crossing, u))
    by_arm = {(n, ei): (left, right) for n, ei, left, right, _ in crossings}
    wedges = []
    for ei, e in enumerate(edges):
        if not has_sidewalk(e):
            continue
        line = LineString(e["pts"])
        d = e["w"] * 0.5 + WALK_OFF
        la, ra = arm_info[(ei, True)][0], arm_info[(ei, True)][1]
        lb, rb = arm_info[(ei, False)][1], arm_info[(ei, False)][0]
        at_a = by_arm.get((e["a"], ei))
        at_b = by_arm.get((e["b"], ei))
        for side, (sign, start, end) in enumerate(((1.0, la, lb), (-1.0, ra, rb))):
            off = line.offset_curve(sign * d)
            if off.geom_type != "LineString":
                raise SystemExit("offset curve split on edge %d" % ei)
            s0 = off.project(Point(start[1]))
            s1 = off.project(Point(end[1]))
            if s1 - s0 < 1.0:
                raise SystemExit("edge %d too short for sidewalks" % ei)
            stops = [start] + ([at_a[side]] if at_a else []) + ([at_b[1 - side]] if at_b else []) + [end]
            for a, b in zip(stops, stops[1:]):
                mid = list(substring(off, off.project(Point(a[1])), off.project(Point(b[1]))).coords)
                coords = [a[1], *mid[1:-1], b[1]]
                flat = [r2(v) for p in LineString(coords).simplify(0.05).coords for v in p]
                wedges.append([a[0], b[0], 0, 25, flat])
    for n, ei, left, right, _ in crossings:
        flat = [r2(v) for p in (left[1], right[1]) for v in p]
        wedges.append([left[0], right[0], 2, 30, flat, ei, n, 1])
    flat_nodes = []
    for p in wnodes:
        flat_nodes += p
    return {"version": 1, "nodes": flat_nodes, "edges": wedges}, crossings


def check_connected(count, edge_pairs, label):
    parent = list(range(count))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for a, b in edge_pairs:
        parent[find(a)] = find(b)
    roots = {find(i) for i in range(count)}
    if len(roots) != 1:
        raise SystemExit("%s not connected: %d components" % (label, len(roots)))


def to_polys(g):
    if g.is_empty:
        return []
    if isinstance(g, Polygon):
        return [g]
    if isinstance(g, MultiPolygon):
        return list(g.geoms)
    return [p for sub in getattr(g, "geoms", []) for p in to_polys(sub)]


def split_triangle(tri, max_edge):
    edges = [math.hypot(tri[(i + 1) % 3][0] - tri[i][0], tri[(i + 1) % 3][1] - tri[i][1]) for i in range(3)]
    k = max(range(3), key=lambda i: edges[i])
    if edges[k] <= max_edge:
        return [tri]
    a, b, c = tri[k], tri[(k + 1) % 3], tri[(k + 2) % 3]
    m = ((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5)
    return split_triangle((a, m, c), max_edge) + split_triangle((m, b, c), max_edge)


def triangulate(g, ox, oz, precision=2, max_edge=None):
    flat = []
    for p in to_polys(g):
        if p.area < 0.3:
            continue
        tris = constrained_delaunay_triangles(p)
        for t in getattr(tris, "geoms", []):
            tri = tuple(list(t.exterior.coords)[:3])
            for part in ([tri] if max_edge is None else split_triangle(tri, max_edge)):
                for x, z in part:
                    flat.append(round(x - ox, precision))
                    flat.append(round(z - oz, precision))
    return flat


def rect_building(x0, z0, x1, z1, h, kind, hs):
    ring = [x0, z0, x1, z0, x1, z1, x0, z1]
    tris = [x0, z0, x1, z0, x1, z1, x0, z0, x1, z1, x0, z1]
    return {"r": ring, "t": tris, "h": h, "k": kind, "hs": hs, "box": (x0, z0, x1, z1)}


def make_town(road_zone, rng):
    buildings = []
    props = []
    trees = []
    clear = 9.0
    for (bi, bj), plan in sorted(BLOCK_PLAN.items()):
        x0, x1 = TOWN_XS[bi] + clear, TOWN_XS[bi + 1] - clear
        z0, z1 = TOWN_ZS[bj] + clear, TOWN_ZS[bj + 1] - clear
        local = []

        def hs():
            return rng.randrange(1, 1 << 20)

        def row_x(zt, depth, kind, hmin, hmax, xa, xb, wmin, wmax, gap):
            x = xa
            while x + wmin <= xb:
                w = min(rng.uniform(wmin, wmax), xb - x)
                if xb - (x + w) < wmin:
                    w = xb - x
                local.append(rect_building(r2(x), r2(zt), r2(x + w), r2(zt + depth), r2(rng.uniform(hmin, hmax)), kind, hs()))
                x += w + (gap if kind != "kamienica" or rng.random() < 0.72 else 5.0)

        def row_z(xt, depth, kind, hmin, hmax, za, zb, wmin, wmax, gap):
            z = za
            while z + wmin <= zb:
                w = min(rng.uniform(wmin, wmax), zb - z)
                if zb - (z + w) < wmin:
                    w = zb - z
                local.append(rect_building(r2(xt), r2(z), r2(xt + depth), r2(z + w), r2(rng.uniform(hmin, hmax)), kind, hs()))
                z += w + (gap if kind != "kamienica" or rng.random() < 0.72 else 5.0)

        if plan == "kamienica":
            d = 16.0
            row_x(z0, d, "kamienica", 11, 19, x0, x1, 13, 24, 0.06)
            row_x(z1 - d, d, "kamienica", 11, 19, x0, x1, 13, 24, 0.06)
            row_z(x0, d, "kamienica", 11, 19, z0 + d + 4.5, z1 - d - 4.5, 13, 24, 0.06)
            row_z(x1 - d, d, "kamienica", 11, 19, z0 + d + 4.5, z1 - d - 4.5, 13, 24, 0.06)
            cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
            local.append(rect_building(r2(cx - 20), r2(cz - 9), r2(cx + 20), r2(cz + 9), 4.5, "shop", hs()))
        elif plan == "houses":
            row_x(z0 + 8, 11, "house", 5.5, 7.5, x0 + 8, x1 - 8, 12, 15, 13)
            row_x(z1 - 19, 11, "house", 5.5, 7.5, x0 + 8, x1 - 8, 12, 15, 13)
        elif plan == "blocks":
            zz = z0 + 4
            while zz + 14 <= z1 - 20:
                w = rng.uniform(70, 100)
                xx = x0 + rng.uniform(0, (x1 - x0) - w)
                local.append(rect_building(r2(xx), r2(zz), r2(xx + w), r2(zz + 15), r2(rng.uniform(24, 32)), "blok", hs()))
                zz += 42.0
            local.append(rect_building(r2(x0 + 4), r2(z1 - 16), r2(x0 + 30), r2(z1 - 4), 4.0, "shop", hs()))
        elif plan == "mixed":
            local.append(rect_building(r2(x0 + 4), r2(z0 + 6), r2(x0 + 58), r2(z0 + 38), 8.0, "hall", hs()))
            row_x(z1 - 20, 12, "house", 5.5, 7.0, x0 + 8, x1 - 8, 12, 15, 13)
            row_z(x1 - 20, 16, "shop", 4.0, 5.5, z0 + 6, z0 + 70, 14, 20, 2.0)
        else:
            cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
            for _ in range(46):
                tx = rng.uniform(x0 + 4, x1 - 4)
                tz = rng.uniform(z0 + 4, z1 - 4)
                if abs(tx - cx) < 14 and abs(tz - cz) < 14:
                    continue
                trees.append([r2(tx), r2(tz), r2(rng.uniform(2.3, 3.9)), 0])
            for k in range(8):
                a = k * math.pi / 4
                props.append([r2(cx + 9 * math.cos(a)), r2(cz + 9 * math.sin(a)), r2(a + math.pi / 2), 0])
            for k in range(4):
                a = k * math.pi / 2 + math.pi / 4
                props.append([r2(cx + 13 * math.cos(a)), r2(cz + 13 * math.sin(a)), 0.0, 5])
                props.append([r2(cx + 20 * math.cos(a)), r2(cz + 20 * math.sin(a)), r2(a), 2])
            for k in range(10):
                props.append([r2(rng.uniform(x0 + 6, x1 - 6)), r2(rng.uniform(z0 + 6, z1 - 6)), r2(rng.uniform(-3, 3)), rng.choice([3, 3, 4, 7])])
        for b in local:
            poly = box(*b["box"])
            if poly.distance(road_zone) < 1.0:
                continue
            if any(poly.distance(box(*o["box"])) < (0.03 if b["k"] == o["k"] == "kamienica" else 1.5) for o in buildings):
                continue
            if b["k"] == "house":
                b["front"] = -1 if b["box"][1] == z0 + 8 else 1
                b["frontage"] = z0 - TOWN_FENCE_INSET if b["front"] == -1 else z1 + TOWN_FENCE_INSET
            buildings.append(b)
    return buildings, props, trees


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def drive_points(dx, frontage, inward, length, apron, hidden, bend):
    start = None
    far = frontage - inward * apron
    steps = int(apron / 0.1)
    for i in range(steps + 1):
        z = far + inward * i * 0.1
        if not hidden.contains(Point(dx, z)):
            start = z
            break
    if start is None:
        return None
    pts = [(dx, start), (dx, frontage)]
    n = max(2, int(length / 1.6))
    for i in range(1, n + 1):
        u = i / n
        pts.append((dx + bend * smoothstep(0.3, 1.0, u), frontage + inward * length * u))
    return pts


def tenement_paving(road_zone, sidewalk_zone, building_geoms):
    rng = random.Random(4471)
    streets, yards = [], []
    for (bi, bj), plan in sorted(BLOCK_PLAN.items()):
        if plan != "kamienica":
            continue
        x0, x1 = TOWN_XS[bi] + 9.0, TOWN_XS[bi + 1] - 9.0
        z0, z1 = TOWN_ZS[bj] + 9.0, TOWN_ZS[bj + 1] - 9.0
        inner = box(x0 + 16.0, z0 + 16.0, x1 - 16.0, z1 - 16.0)
        streets.append(box(x0 - 9.0, z0 - 9.0, x1 + 9.0, z1 + 9.0).difference(inner))
        yard = inner
        for _ in range(24):
            cx, cz = rng.uniform(x0 + 22, x1 - 22), rng.uniform(z0 + 22, z1 - 22)
            pts = [(cx + math.cos(k * math.tau / 12) * rng.uniform(5.0, 10.5), cz + math.sin(k * math.tau / 12) * rng.uniform(4.5, 9.0)) for k in range(12)]
            yard = yard.difference(Polygon(pts).buffer(0))
        yards.append(yard.simplify(0.3))
    solid = building_geoms.buffer(-0.05)
    paved = unary_union(streets).difference(unary_union([road_zone, sidewalk_zone, solid]))
    return paved, unary_union(yards).difference(solid)


def pick_enterable(buildings, road_zone):
    pool = [b for b in buildings if b["k"] == "kamienica" and "door" not in b]
    pool.sort(key=lambda b: math.hypot((b["box"][0] + b["box"][2]) / 2 - SPAWN[0], (b["box"][1] + b["box"][3]) / 2 - SPAWN[1]))
    for b in pool:
        x0, z0, x1, z1 = b["box"]
        if x1 - x0 < 18 or z1 - z0 < 14:
            continue
        mx, mz = r2((x0 + x1) * 0.5), r2((z0 + z1) * 0.5)
        sides = [((mx, z0), (0, -1)), ((mx, z1), (0, 1)), ((x0, mz), (-1, 0)), ((x1, mz), (1, 0))]
        best = None
        for pos, out in sides:
            probe = Point(pos[0] + out[0] * 2.0, pos[1] + out[1] * 2.0)
            if any(o is not b and box(*o["box"]).distance(probe) < 1.0 for o in buildings):
                continue
            d = probe.distance(road_zone)
            if best is None or d < best[0]:
                best = (d, pos)
        if best is not None:
            b["enter"] = True
            b["door"] = best[1]
            return b
    raise SystemExit("no enterable building")


def pick_plot(plot, house, rail_clip):
    if rail_clip is None or not plot.intersects(rail_clip):
        return plot
    rest = plot.difference(rail_clip)
    parts = list(rest.geoms) if hasattr(rest, "geoms") else [rest]
    parts = [g for g in parts if g.geom_type == "Polygon" and g.contains(house.centroid)]
    assert parts, "rail clip removes the house"
    return max(parts, key=lambda g: g.area)


def plan_town_plots(buildings):
    rng = random.Random(5127)
    shape = {}
    rows = {}
    for b in buildings:
        if b["k"] == "house" and not b.get("isolated"):
            rows.setdefault((b["box"][1], b["front"]), []).append(b)
    for key in sorted(rows):
        row = sorted(rows[key], key=lambda b: b["box"][0])
        for b in row:
            shape[id(b)] = {"west": rng.uniform(3.0, 5.5), "east": rng.uniform(4.5, 5.8), "depth": rng.uniform(8.0, 13.0),
                            "notch": None, "wshared": False, "eshared": False}
        for a, c in zip(row, row[1:]):
            gap = c["box"][0] - a["box"][2]
            if gap > 16.0:
                continue
            if rng.random() < 0.55:
                shape[id(a)]["east"] = rng.uniform(7.6, 8.4)
                shape[id(c)]["west"] = gap - shape[id(a)]["east"]
                shape[id(a)]["eshared"] = True
                shape[id(c)]["wshared"] = True
        for b in row:
            sh = shape[id(b)]
            if rng.random() < 0.4:
                sides = [side for side, flag in (("w", sh["wshared"]), ("e", sh["eshared"])) if not flag]
                if "w" in sides and "e" in sides:
                    sides = [rng.choice(("w", "e"))]
                if sides:
                    sh["notch"] = (sides[0], rng.uniform(2.5, 4.5), rng.uniform(2.0, 4.5))
    return shape


def house_plots(buildings, road_zone, hidden, rail_clip=None):
    shapes = plan_town_plots(buildings)
    yards, drives, plots, entrances, recs, walks_poly, parking = [], [], [], [], [], [], []
    prng = random.Random(8641)
    drive_cycle = list(pk.DRIVE_KINDS)
    garden_cycle = list(pk.GARDEN_KINDS)
    prng.shuffle(drive_cycle)
    prng.shuffle(garden_cycle)
    house_i = 0
    for b in buildings:
        if b["k"] != "house":
            continue
        x0, z0, x1, z1 = b["box"]
        front = b["front"]
        isolated = b.get("isolated", False)
        sh = shapes.get(id(b))
        depth = 22 if isolated else sh["depth"]
        west, east = (x0 - 14, x1 + 13) if isolated else (x0 - sh["west"], x1 + sh["east"])
        frontage = b["frontage"]
        rear = z1 + depth if front == -1 else z0 - depth
        house = box(*b["box"])
        plot = pick_plot(box(west, min(frontage, rear), east, max(frontage, rear)), house, rail_clip if isolated else None)
        if sh is not None and sh["notch"] is not None:
            side, nw, nd = sh["notch"]
            nx0, nx1 = (west, west + nw) if side == "w" else (east - nw, east)
            nz0, nz1 = (rear - nd, rear) if front == -1 else (rear, rear + nd)
            cut = plot.difference(box(nx0, nz0, nx1, nz1))
            if cut.geom_type == "Polygon" and cut.contains(house):
                plot = cut
        assert not any(plot.intersection(other).area > 0.01 for other in plots)
        plots.append(plot)
        door = (r2((x0 + x1) * 0.5), z0 if front == -1 else z1)
        gate = (door[0], frontage)
        assert plot.buffer(0.05).contains(Point(gate)), "gate outside the plot"
        fence_mode = b.get("fence", "full")
        dx = x1 + 2.65 if isolated else east - GATE_POST - (2.5 if sh["eshared"] else 0.0)
        tier = prng.randrange(0, 5)
        drive_kind = drive_cycle[house_i % len(drive_cycle)]
        garden_kind = garden_cycle[house_i % len(garden_cycle)]
        house_i += 1
        gw = 0.95 + 0.4 * prng.random()
        dw = min(pk.drive_width(drive_kind, prng.random()), GATE_OPENING - 0.15)
        inward = -front
        length = abs((door[1] - front * 1.8) - frontage)
        pts = None
        for bend in (prng.choice((-1.0, 1.0)) * 1.3, 0.0, -1.3, 1.3, 0.0):
            if not isolated and bend != 0.0 and abs(bend) > 0.0:
                continue
            cand = drive_points(dx, frontage, inward, length, 10 if isolated else 6, hidden, bend)
            if cand is None:
                continue
            ribbon = LineString(cand).buffer(dw * 0.5 + 0.3)
            if not ribbon.intersects(house.buffer(0.3)):
                pts = cand
                break
        assert pts is not None, "no driveway fits"
        drive_poly = LineString(pts).buffer(dw * 0.5 + 0.4).difference(road_zone)
        walk_poly = LineString([door, gate]).buffer(0.75 + gw * 0.5)
        boundary = LinearRing(plot.exterior.coords)
        gaps = [Point(gate).buffer(GATE_POST), Point(dx, frontage).buffer(GATE_POST)]
        for other in plots[:-1]:
            common = boundary.intersection(other.boundary)
            parts = list(common.geoms) if hasattr(common, "geoms") else [common]
            gaps.extend(g.buffer(0.05) for g in parts if g.geom_type == "LineString" and g.length > 0.1)
        entrances.extend([door, gate, (dx, frontage)])
        rail_edge = rail_clip.boundary if rail_clip is not None else None
        garage = None
        if b.get("garage"):
            gkind = 50 if int(x0) % 2 == 0 else 51
            gw_, gd_ = (2.9, 4.8) if gkind == 50 else (2.7, 4.5)
            gx = max(pts[-1][0], x1 + 1.0 + gw_ * 0.5)
            gz = pts[-1][1] + inward * (gd_ * 0.5 + 0.3)
            garage = [r2(gx), r2(gz), 0.0 if front == 1 else math.pi, gkind]
            garage_poly = box(gx - gw_ * 0.5 - 0.4, gz - gd_ * 0.5 - 0.4, gx + gw_ * 0.5 + 0.4, gz + gd_ * 0.5 + 0.4)
            assert plot.buffer(0.01).contains(garage_poly), "garage outside the plot"
            assert not garage_poly.intersects(house.buffer(0.3)), "garage on the house"
        if fence_mode != "none":
            left = boundary.difference(unary_union(gaps))
            for section in (list(left.geoms) if hasattr(left, "geoms") else [left]):
                samples = sections_flush(section, [gate, (dx, frontage)])
                if samples is None:
                    continue
                for x, z, yaw in zip(*samples):
                    on_front = abs(z - frontage) < 0.05
                    on_rail = rail_edge is not None and Point(x, z).distance(rail_edge) < 0.3
                    if fence_mode == "full" or on_front or on_rail:
                        yards.append([r2(x), r2(z), r2(yaw), 12])
            yards.extend([[*gate, 0, 11], [dx, frontage, 0, 11]])
        if b.get("car"):
            at = pts[min(len(pts) - 1, max(2, int(len(pts) * 0.45)))]
            parking.append([r2(at[0]), r2(at[1]), 0.0, float(inward), "drive"])
        edge = nearest_points(Point(gate), hidden)[1]
        eu = (edge.x - gate[0], edge.y - gate[1])
        el = math.hypot(*eu)
        reach = (r2(edge.x + eu[0] / el * 0.35), r2(edge.y + eu[1] / el * 0.35)) if el > 0.01 else (r2(edge.x), r2(edge.y))
        blocks = [walk_poly, drive_poly] + ([garage_poly] if garage else [])
        yard_bias = {"w": {}, "max": {}, "n": 1.25, "cap": 5, "block": unary_union(blocks).buffer(0.1)}
        if isolated:
            yard_bias = remote_bias(yard_bias)
        items = yard_items(plot, house, [], gate, [], (0, front), None,
                           (house.centroid.x, house.centroid.y), GARDEN_KINDS, 6 if isolated else 5, yard_bias)
        assert items
        yards.extend(it for it in items if it[3] != 42 or house_i % 3 == 0)
        hseed = prng.randrange(1, 65535)
        recs.append(pk.record(drive_kind, hseed, dw, pts, w0=min(pk.flare_width(drive_kind, dw), GATE_OPENING), tier=tier))
        apron = gw + (1.2 if garden_kind in (pk.G_PAVER, pk.G_BRICK, pk.G_STEP) else 1.7)
        start = (door[0], door[1] + front * 0.25)
        route = [start, reach] if fence_mode == "none" else [start, gate, reach]
        recs.append(pk.record(garden_kind, prng.randrange(1, 65535), gw, route, w1=apron, tier=tier))
        walk_poly = LineString([door, gate, reach]).buffer(0.75 + gw * 0.5)
        if garage:
            yards.append(garage)
        drives.append(drive_poly)
        walks_poly.append(walk_poly)
        b["door"] = door
    return yards, unary_union(walks_poly), unary_union(drives), plots, entrances, recs, parking


def path_showcase():
    recs = []
    rng = random.Random(3105)
    x = 1012.0
    z = 342.0
    for i, kind in enumerate(pk.DRIVE_KINDS):
        w = pk.drive_width(kind, 0.4)
        recs.append(pk.record(kind, 100 + i * 37, w, [(x + i * 27.0, z - 3.0), (x + i * 27.0, z + 3.0), (x + i * 27.0 + 1.0, z + 10.0), (x + i * 27.0 + 1.0, z + 22.0)],
                              w0=pk.flare_width(kind, w), tier=1 + (i % 3)))
    z2 = 506.0
    for i, kind in enumerate(pk.GARDEN_KINDS):
        recs.append(pk.record(kind, 300 + i * 41, 1.1, [(x + 2 + i * 14.0, z2 - 14.0), (x + 2 + i * 14.0, z2)], tier=2))
    for i, kind in enumerate(pk.PARK_KINDS):
        px = 1090.0 + i * 20.0
        recs.append(pk.record(kind, 500 + i * 29, 2.2, [(px, 522.0), (px + 4.0, 535.0), (px - 2.0, 548.0), (px + 2.0, 562.0), (px, 578.0)], tier=2))
    for i, kind in enumerate(pk.FOREST_KINDS):
        fx = 1090.0 + i * 13.0
        pts = []
        for k in range(0, 17):
            zz = 196.0 + k * 8.0
            pts.append((fx + 2.2 * math.sin(k * 0.8 + i) + 1.0 * math.sin(k * 1.9), zz))
        recs.append(pk.record(kind, 700 + i * 53, 1.5 + 0.4 * (i % 2), pts, tier=1))
    for i, kind in enumerate(pk.PARK_KINDS):
        px = 1156.0 + i * 15.0
        pts = []
        for k in range(0, 17):
            pts.append((px + 3.0 * math.sin(k * 0.55 + i * 2.0), 196.0 + k * 8.0))
        recs.append(pk.record(kind, 900 + i * 31, 2.0, pts, tier=2))
    for i, kind in enumerate((pk.F_TWOTRACK, pk.D_DIRT, pk.D_GRAVEL)):
        px = 1032.0 + i * 13.0
        pts = [(px + 2.0 * math.sin(k * 0.6 + i), 196.0 + k * 8.0) for k in range(0, 17)]
        recs.append(pk.record(kind, 1100 + i * 17, 3.0, pts, tier=0))
    return recs


SHOWCASE = [
    [176, 314.6, 0, 54],
    [185, 314.6, 0, 55],
    [198, 313.2, 0, 56, 0],
    [199, 313.2, 0, 56, 1],
    [200, 313.2, 0, 57, 2],
    [201, 313.2, 0, 57, 3],
    [207, 313.2, 0, 58, 0],
    [238, 314.5, 0, 60, 3],
    [270, 313.2, 0, 62, 5],
    [280, 313.2, 0, 63, 1],
    [297, 314.5, 0, 64, 1],
    [303, 325.5, math.pi, 64, 2],
    [344, 325.5, math.pi, 65],
    [354, 325.5, math.pi, 66],
    [364, 325.5, math.pi, 67, 1],
    [374, 325.5, math.pi, 68],
    *[[x, 323.9, math.pi, 69] for x in (389, 391.5, 394, 396.5)],
]
BILLBOARD_SPOT = [112.0, 330.0, math.pi, 59, 2]
BANNER_ROW_X = 247.0
TELECOM_MASTS = [(900.0, 500.0, 0.0, 70, 1), (700.0, 560.0, 0.0, 70, 0)]


def street_props_showcase(signals, guard, taken, yard_props, frontages):
    for signal in signals:
        if signal["pos"] == [320.0, 320.0]:
            signal["direction_plate"] = [0, -1, 0]
    placed = []
    footprints = list(taken)
    for item in [*SHOWCASE, BILLBOARD_SPOT]:
        spot = relocate(item, guard, footprints, (1.0, 0.0))
        if spot is None:
            raise SystemExit("no clear spot for street prop %s" % item)
        placed.append(spot)
        footprints.append(prop_footprint(spot))
    sections = [p for p in yard_props
                if p[3] == 12 and abs(math.sin(p[2])) < 0.01 and any(abs(p[1] - f) < 0.02 for f in frontages)
                and 176.0 <= p[0] <= 396.0 and not guard.blocked([p[0], p[1], p[2], 61], ignore_lots=True)]
    if len(sections) < 2:
        raise SystemExit("no fence run for banners")
    first = min(sections, key=lambda p: abs(p[0] - BANNER_ROW_X))
    rest = [p for p in sections if abs(p[1] - first[1]) < 0.02 and abs(p[0] - first[0]) >= 2.5]
    second = min(rest, key=lambda p: abs(abs(p[0] - first[0]) - 2.5))
    for k, host in enumerate((first, second)):
        placed.append([host[0], host[1], host[2], 61, k])
    return placed


def along(pts, spacing, start):
    line = LineString(pts)
    d = start
    while d < line.length - 1.0:
        p = line.interpolate(d)
        q = line.interpolate(min(d + 1.0, line.length))
        yield (p.x, p.y), (q.x - p.x, q.y - p.y)
        d += spacing


def street_furniture(nodes, edges, jr, road_zone, building_geoms, rng, homes):
    props = []
    trees = []
    clear = [(Point(n).buffer(jr[i] + 10.0)) for i, n in enumerate(nodes) if jr[i] > 0]
    clear_zone = unary_union(clear)
    flip = 0
    rural = []
    for e in edges:
        if e["road"] not in ("ring", "loop", "main", "market", "link", "cross"):
            continue
        town_street = has_sidewalk(e)
        for (p, t), idx in zip(along(e["pts"], LAMP_SPACING if not town_street else 40.0, 20.0), range(10 ** 6)):
            ln = math.hypot(*t)
            if ln < 1e-9:
                continue
            tx, tz = t[0] / ln, t[1] / ln
            side = 1.0 if (idx + flip) % 2 == 0 else -1.0
            nx, nz = -tz * side, tx * side
            off = e["w"] * 0.5 + SIDEWALK - 0.35
            pos = (p[0] + nx * off, p[1] + nz * off)
            if clear_zone.contains(Point(pos)):
                continue
            yaw = math.atan2(nx, nz)
            lamp = [r2(pos[0]), r2(pos[1]), r2(yaw), 1]
            if town_street:
                props.append(lamp)
            elif building_geoms.distance(Point(pos)) < LAMP_HOME_REACH:
                rural.append(lamp)
        flip += 1
        if not town_street:
            continue
        for k, (p, t) in enumerate(along(e["pts"], TREE_SPACING, 33.0)):
            ln = math.hypot(*t)
            if ln < 1e-9:
                continue
            tx, tz = t[0] / ln, t[1] / ln
            for side in (1.0, -1.0):
                off = e["w"] * 0.5 + SIDEWALK + 1.6
                pos = (p[0] - tz * side * off, p[1] + tx * side * off)
                pt = Point(pos)
                if clear_zone.contains(pt) or pt.distance(road_zone) < 3.8 or pt.distance(building_geoms) < 2.5:
                    continue
                trees.append([r2(pos[0]), r2(pos[1]), r2(rng.uniform(2.3, 3.6)), 0])
        for k, (p, t) in enumerate(along(e["pts"], 90.0, 62.0)):
            ln = math.hypot(*t)
            if ln < 1e-9:
                continue
            tx, tz = t[0] / ln, t[1] / ln
            side = 1.0 if k % 2 == 0 else -1.0
            off = e["w"] * 0.5 + SIDEWALK + 0.9
            pos = (p[0] - tz * side * off + tx * 6.0, p[1] + tx * side * off + tz * 6.0)
            if clear_zone.contains(Point(pos)) or Point(pos).distance(building_geoms) < 1.5:
                continue
            props.append([r2(pos[0]), r2(pos[1]), r2(math.atan2(-tz * side, tx * side)), 0 if k % 3 else 5])
    for home in homes:
        near = [l for l in rural if Point(l[:2]).distance(home) < LAMP_HOME_REACH]
        if near:
            best = min(near, key=lambda l: Point(l[:2]).distance(home))
            if best not in props:
                props.append(best)
    return props, trees


def zebra_marks(crossings, edges):
    bars = []
    for _, ei, left, right, u in crossings:
        p, q = left[1], right[1]
        mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
        count = int((edges[ei]["w"] - 0.6) / 0.85)
        for k in range(count):
            offset = (k - (count - 1) * 0.5) * 0.85
            c = (mid[0] - u[1] * offset, mid[1] + u[0] * offset)
            a = (c[0] - u[0] * ZEBRA_DEPTH * 0.5, c[1] - u[1] * ZEBRA_DEPTH * 0.5)
            b = (c[0] + u[0] * ZEBRA_DEPTH * 0.5, c[1] + u[1] * ZEBRA_DEPTH * 0.5)
            bars.append(LineString([a, b]).buffer(0.26, cap_style="flat"))
    return bars


def stop_marks(crossings, edges, signals):
    signalled = {n for s in signals for n in s["nodes"]}
    marks = []
    for n, ei, left, right, u in crossings:
        if n not in signalled:
            continue
        p, q = left[1], right[1]
        x = (p[0] + q[0]) * 0.5 + u[0] * (ZEBRA_DEPTH * 0.5 + 0.8)
        z = (p[1] + q[1]) * 0.5 + u[1] * (ZEBRA_DEPTH * 0.5 + 0.8)
        width = edges[ei]["w"] * 0.5 - 0.2
        marks.append(LineString([(x + u[1] * 0.15, z - u[0] * 0.15),
                                 (x + u[1] * width, z - u[0] * width)]).buffer(0.15, cap_style="flat"))
    return marks


def dash_marks(edges, nodes, jr):
    marks = []
    junction_discs = [Point(nodes[i]).buffer(jr[i] + 4.0) for i in range(len(nodes)) if jr[i] > 0]
    zone = unary_union(junction_discs)
    for e in edges:
        if e["w"] < 6.5:
            continue
        g = LineString(e["pts"])
        t = 2.0
        while t + 2.5 <= g.length - 1.0:
            seg = substring(g, t, t + 2.5)
            if not zone.intersects(seg):
                marks.append(seg.buffer(0.12, cap_style="flat"))
            t += 6.0
    return marks


def pad_lines():
    x0, z0, x1, z1 = PAD
    lines = []
    k = PAD_GRID
    while x0 + k < x1 - 1:
        lines.append(box(x0 + k - 0.12, z0 + 6, x0 + k + 0.12, z1 - 6))
        k += PAD_GRID
    k = PAD_GRID
    while z0 + k < z1 - 1:
        lines.append(box(x0 + 6, z0 + k - 0.12, x1 - 6, z0 + k + 0.12))
        k += PAD_GRID
    return lines


def airstrip_zone():
    return unary_union([box(*AIR_RUNWAY).buffer(24.0), box(*AIR_APRON).buffer(3.0), box(*AIR_STRIP).buffer(6.0)])


def airstrip_marks():
    x0, z0, x1, z1 = AIR_RUNWAY
    zc = (z0 + z1) * 0.5
    parts = []
    for edge, sign in ((x0, 1.0), (x1, -1.0)):
        for k in range(-3, 4):
            a = edge + sign * 3.0
            b = edge + sign * 15.0
            parts.append(box(min(a, b), zc + k * 4.4 - 0.7, max(a, b), zc + k * 4.4 + 0.7))
    x = x0 + 15.0
    while x < x1 - 10.0:
        parts.append(box(x, z0 + 0.8, x + 2.0, z0 + 2.8))
        parts.append(box(x, z1 - 2.8, x + 2.0, z1 - 0.8))
        x += 30.0
    x = x0 + 28.0
    while x < x1 - 30.0:
        parts.append(box(x, zc - 0.35, x + 12.0, zc + 0.35))
        x += 26.0
    return unary_union(parts)


def airstrip_region():
    x0, z0, x1, z1 = AIR_RUNWAY
    return [{"id": "testowo_strip", "threshold": [x0 + 18.0, (z0 + z1) * 0.5], "dir": [1.0, 0.0], "length": x1 - x0,
             "width": z1 - z0, "apron": list(AIR_APRON), "fuel": list(AIR_FUEL), "windsocks": [list(p) for p in AIR_SOCKS],
             "hangar": list(AIR_HANGAR[:4])}]


def hill_height(x, z):
    cx, cz, sigma, peak = HILL
    return peak * math.exp(-((x - cx) ** 2 + (z - cz) ** 2) / (2.0 * sigma * sigma))


def bump(x, z, spec):
    cx, cz, radius, peak = spec
    u = math.hypot(x - cx, z - cz) / radius
    if u >= 1.0:
        return 0.0
    return peak * (1.0 - u * u) ** 2


def relief_field(x, z):
    a = 5.4 * np.sin(x / 57.0 + 1.3 * np.sin(z / 96.0)) * np.sin(z / 63.0 + 0.8 + 0.9 * np.sin(x / 118.0))
    b = 2.2 * np.sin((x * 0.8 + z * 0.6) / 27.0 + 2.1) * np.sin((z * 0.8 - x * 0.6) / 33.0)
    c = 4.6 * np.sin((x + z) / 150.0 + 0.6)
    return a + b + c


def relief_flat_zones():
    tx, tz, tw, td = TRACK_RECT
    zones = [(box(*PAD), 10.0, 120.0), (box(560, 950, 1040, 1062), 8.0, 130.0), (box(tx, tz, tx + tw, tz + td), 10.0, 110.0),
             (Point(*POND[:2]).buffer(46.0), 24.0, 80.0), (LineString([(140, 720), (770, 720)]), 24.0, 80.0),
             (LineString([(1232, 864), (1308, 921), (1400, 1014), (1409, 1105), (1405, 1180), (1415, 1310), (1420, 1480)]), 34.0, 70.0),
             (LineString([(1222, 857), (1170, 812), (1142, 760)]), 26.0, 70.0),
             (LineString(rail_zone.PTS), 40.0, 90.0), (Point(*SPAWN).buffer(10.0), 8.0, 90.0),
             (box(1010, 181, 1206, 480), 8.0, 60.0), (Point(*SLOPE_HILL[:2]).buffer(SLOPE_HILL[2]), 4.0, 60.0),
             (Point(*SLOPE_KNOLL[:2]).buffer(SLOPE_KNOLL[2]), 4.0, 60.0)]
    zones += [(Point(s[0], s[1]).buffer(30.0), 6.0, 80.0) for s in SITES]
    return zones


def build_relief():
    global RELIEF
    n = int((SIZE + 200.0) / TERRAIN_CELL) + 1
    xs = -100.0 + np.arange(n) * TERRAIN_CELL
    gx, gz = np.meshgrid(xs, xs)
    fx, fz = gx.ravel(), gz.ravel()
    pts = shapely.points(fx, fz)
    mask = np.ones(fx.shape)
    for geom, inner, fade in relief_flat_zones():
        u = np.clip((shapely.distance(pts, geom) - inner) / fade, 0.0, 1.0)
        mask = np.minimum(mask, u * u * (3.0 - 2.0 * u))
    edge = np.minimum(np.minimum(fx, fz), np.minimum(SIZE - fx, SIZE - fz))
    u = np.clip((edge - 8.0) / 70.0, 0.0, 1.0)
    mask = np.minimum(mask, u * u * (3.0 - 2.0 * u))
    town = shapely.distance(pts, box(150, 150, 650, 650))
    u = np.clip(town / 90.0, 0.0, 1.0)
    town_k = 0.42 + 0.58 * u * u * (3.0 - 2.0 * u)
    raw = (relief_field(fx, fz) + 4.5) * mask * town_k
    RELIEF = (xs[0], gaussian_filter(raw.reshape(n, n), 22.0 / TERRAIN_CELL))
    best = np.full(fx.shape, 1e9)
    road_h = np.zeros(fx.shape)
    near = np.full(fx.shape, 1e9)
    for rd in ROADS:
        path = LineString(road_path(rd))
        d = shapely.distance(pts, path)
        half = rd["w"] * 0.5 + 3.5
        sel = np.nonzero((d < half + 22.0) & (d < best))[0]
        q = shapely.get_coordinates(shapely.line_interpolate_point(path, shapely.line_locate_point(path, pts[sel])))
        road_h[sel] = sample_relief(q[:, 0], q[:, 1])
        best[sel] = d[sel]
        near[sel] = np.minimum(near[sel], np.maximum(d[sel] - half, 0.0))
    u = np.clip(near / 22.0, 0.0, 1.0)
    blend = u * u * (3.0 - 2.0 * u)
    out = np.where(best < 1e8, road_h * (1.0 - blend) + raw * blend, raw)
    u = np.clip(mask / 0.5, 0.0, 1.0)
    out = gaussian_filter((out * u * u * (3.0 - 2.0 * u)).reshape(n, n), 1.0)
    out[mask.reshape(n, n) <= 0.0] = 0.0
    RELIEF = (xs[0], out)


def sample_relief(x, z):
    x0, grid = RELIEF
    n = grid.shape[0]
    u = np.clip((np.asarray(x, dtype=np.float64) - x0) / TERRAIN_CELL, 0.0, n - 1.001)
    v = np.clip((np.asarray(z, dtype=np.float64) - x0) / TERRAIN_CELL, 0.0, n - 1.001)
    i, j = u.astype(int), v.astype(int)
    a, b = u - i, v - j
    return (grid[j, i] * (1 - a) + grid[j, i + 1] * a) * (1 - b) + (grid[j + 1, i] * (1 - a) + grid[j + 1, i + 1] * a) * b


def terrain_height(x, z):
    base = hill_height(x, z) + bump(x, z, SLOPE_HILL) + bump(x, z, SLOPE_KNOLL)
    return base + (float(sample_relief(x, z)) if RELIEF is not None else 0.0)


def line_props(p0, p1, kind):
    step = 2.5 if kind in (12, 13, 36) else 2.0
    length = dist(p0, p1)
    n = int(length // step)
    ux, uz = (p1[0] - p0[0]) / length, (p1[1] - p0[1]) / length
    yaw = math.atan2(-uz, ux)
    return [[r2(p0[0] + ux * step * (k + 0.5)), r2(p0[1] + uz * step * (k + 0.5)), r2(yaw), kind] for k in range(n)]


def make_slope_zone():
    rng = random.Random(4242)
    buildings = []
    for x0, z0, x1, z1, h, frontage in SLOPE_HOUSES:
        b = rect_building(x0, z0, x1, z1, h, "house", rng.randrange(1, 1 << 20))
        b.update(front=-1, frontage=frontage, isolated=True)
        buildings.append(b)
    for x0, z0, x1, z1, h, kind in SLOPE_BUILDINGS:
        buildings.append(rect_building(x0, z0, x1, z1, h, kind, rng.randrange(1, 1 << 20)))
    props = [list(p) for p in SLOPE_PROPS] + [list(SLOPE_GARAGE)]
    for p0, p1, kind in SLOPE_LINES:
        props += line_props(p0, p1, kind)
    return buildings, props, [list(t) for t in SLOPE_TREES]


def check_flat_elsewhere(road_zone, lane_zone):
    outside = road_zone.difference(lane_zone.buffer(30.0))
    worst = 0.0
    for poly in to_polys(outside):
        for x, z in poly.exterior.coords:
            worst = max(worst, abs(terrain_height(x, z) - hill_height(x, z) - float(sample_relief(x, z))))
    zones = [box(64, 64, 660, 1060), box(*PAD), box(820, 176, 940, 640), box(1010, 181, 1206, 480),
             box(832, 704, 1080, 908), Point(*POND[:2]).buffer(60.0), box(800, 70, 870, 150), box(1175, 0, 1230, 60),
             box(560, 957, 1040, 1060)]
    for zone in zones:
        x0, z0, x1, z1 = zone.bounds
        for ix in range(21):
            for iz in range(21):
                x, z = x0 + (x1 - x0) * ix / 20.0, z0 + (z1 - z0) * iz / 20.0
                if zone.contains(Point(x, z)):
                    worst = max(worst, abs(terrain_height(x, z) - hill_height(x, z) - float(sample_relief(x, z))))
    if worst > 1e-6:
        raise SystemExit("slope hills leak into existing zones: %.3f" % worst)


def make_meadow(rng, wz, water_poly):
    cx, cz, _, _ = HILL
    pc = wz.pond.centroid
    trees = []
    bushes = []
    for i in range(14):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(8, 62)
        kind = rng.choice([2, 2, 3, 12, 6])
        trees.append([cx + math.cos(a) * d, cz + math.sin(a) * d, rng.uniform(1.8, 2.8), kind])
    for i in range(9):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(5, 55)
        bushes.append([cx + math.cos(a) * d, cz + math.sin(a) * d, rng.uniform(0, math.tau), 3])
    keep = water_poly.buffer(3.2)
    placed = 0
    while placed < 7:
        a = rng.uniform(math.pi * 0.15, math.pi * 1.6)
        d = rng.uniform(24, 40)
        x, z = pc.x + math.cos(a) * d * 1.1, pc.y + math.sin(a) * d * 0.9
        if keep.contains(Point(x, z)):
            continue
        trees.append([x, z, rng.uniform(2.2, 3.0), 8 if placed % 2 == 0 else 2])
        placed += 1
    placed = 0
    while placed < 10:
        a = rng.uniform(0, math.tau)
        d = rng.uniform(22, 36)
        x, z = pc.x + math.cos(a) * d * 1.1, pc.y + math.sin(a) * d * 0.9
        if keep.contains(Point(x, z)):
            continue
        bushes.append([x, z, rng.uniform(0, math.tau), 3])
        placed += 1
    marsh = Point(1142.0, 757.0).buffer(9.0, 8).union(Point(1156.0, 768.0).buffer(6.0, 8)).difference(water_poly.buffer(0.4))
    return trees, bushes, {"marsh": marsh}


def make_terrain(wz):
    tw = int(math.ceil((SIZE - TERRAIN_ORIGIN[0] + 72.0) / TERRAIN_CELL)) + 1
    th = tw
    xs = TERRAIN_ORIGIN[0] + np.arange(tw) * TERRAIN_CELL
    zs = TERRAIN_ORIGIN[1] + np.arange(th) * TERRAIN_CELL
    grid = np.array([[terrain_height(x, z) for x in xs] for z in zs], dtype=np.float64)
    gx, gz = np.meshgrid(xs, zs)
    fx, fz = gx.ravel(), gz.ravel()
    zone = unary_union([wz.analytic.buffer(14.0), wz.corridor])
    sel = np.nonzero(water_zone.shapely.contains_xy(zone, fx, fz))[0]
    carve = wz.carve(fx[sel], fz[sel])
    flat = grid.ravel()
    flat[sel] += carve
    grid = flat.reshape(th, tw)
    poly = wz.make_polygon(grid, TERRAIN_ORIGIN[0], TERRAIN_ORIGIN[1], TERRAIN_CELL)
    for _ in range(2):
        render = wz.apply_cut(grid, poly, fx, fz)
        poly = wz.make_polygon(render, TERRAIN_ORIGIN[0], TERRAIN_ORIGIN[1], TERRAIN_CELL)
    bad, total, parts = wz.verify(grid, TERRAIN_ORIGIN[0], TERRAIN_ORIGIN[1], TERRAIN_CELL, poly)
    print("water polygon parts", parts, "dry samples inside", bad, "of", total)
    if bad:
        raise SystemExit("walkable terrain above the water level inside the water polygon")
    valid = np.nonzero(water_zone.shapely.contains_xy(poly.buffer(4.6), fx, fz))[0]
    levels = np.full(tw * th, water_zone.NO_WATER, dtype=np.float64)
    levels[valid] = wz.level_raster_values(fx[valid], fz[valid])
    return grid, levels.reshape(th, tw), poly


def make_arboretum():
    trees = [[820 + column * 28, 176 + kind * 38, size, kind]
             for kind in range(13) for column, size in enumerate((1.85, 2.45, 3.05, 2.65, 2.15))]
    paving = {
        "parking_concrete": box(1010, 370, 1206, 432),
        "plaza": box(1010, 447, 1102, 480),
        "gravel": box(1114, 447, 1206, 480),
    }
    splat_patches = [
        ((1022, 181, 1085, 335), (127, 0, 0)),
        ((1085, 181, 1146, 335), (0, 127, 0)),
        ((1146, 181, 1206, 335), (0, 0, 127)),
    ]
    return trees, paving, splat_patches


def add_farmland(data, chunk_box, splat_patches):
    if not chunk_box.intersects(box(832, 704, 1080, 908)):
        return
    ox, oz = data["origin"]
    crops = []
    field_patches = []
    for x, crop_ids, angle in [(832, (0, 3, 4), 0.0), (960, (5, 6, 7), math.pi / 2)]:
        for row, crop_id in enumerate(crop_ids):
            z = 704 + row * 72
            piece = box(x, z, x + 120, z + 60).intersection(chunk_box)
            flat = triangulate(piece, ox, oz)
            if flat:
                crops.append([crop_id, round(angle, 3)] + flat)
                field_patches.append((piece.bounds, (255, 0, 0)))
    if crops:
        data["crops"] = crops
        data["splat"] = splat_b64([*splat_patches, *field_patches], ox, oz)
    track = box(952, 704, 960, 908).intersection(chunk_box)
    data["layers"]["gravel"] += triangulate(track, ox, oz)


def splat_b64(patches=(), ox=0, oz=0):
    buf = io.BytesIO()
    img = Image.new("RGB", (int(CHUNK), int(CHUNK)), (0, 0, 0))
    draw = ImageDraw.Draw(img)
    for (x0, z0, x1, z1), color in patches:
        draw.rectangle((int(x0 - ox), int(z0 - oz), int(x1 - ox - 1), int(z1 - oz - 1)), fill=color)
    img.save(buf, "PNG")
    return base64.b64encode(buf.getvalue()).decode("ascii")


def write_gz(path, obj):
    raw = json.dumps(obj, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    with open(path, "wb") as f:
        f.write(gzip.compress(raw, 9, mtime=0))


def minimap(path, road_zone, sidewalk_zone, buildings, pad, runway=None, water=None):
    mpp = MINIMAP_MPP
    w = int(SIZE / mpp) + 1
    img = Image.new("RGB", (w, w), (88, 112, 66))
    dr = ImageDraw.Draw(img)

    def fill(g, col):
        mask = Image.new("L", (w, w), 0)
        md = ImageDraw.Draw(mask)
        for p in sorted(to_polys(g), key=lambda q: -q.area):
            md.polygon([(x / mpp, z / mpp) for x, z in p.exterior.coords], fill=255)
            for h in p.interiors:
                md.polygon([(x / mpp, z / mpp) for x, z in h.coords], fill=0)
        img.paste(col, (0, 0, w, w), mask)

    if runway is not None:
        fill(runway, (122, 150, 92))
    if water is not None:
        fill(water, (86, 128, 156))
    fill(pad, (120, 122, 112))
    fill(sidewalk_zone, (150, 148, 138))
    for b in buildings:
        x0, z0, x1, z1 = b["box"]
        dr.rectangle([x0 / mpp, z0 / mpp, x1 / mpp, z1 / mpp], fill=(170, 164, 148))
    fill(road_zone, (232, 228, 216))
    img.save(path, "PNG")
    return {"origin": [0.0, 0.0], "mpp": mpp, "size": [w, w]}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, default=OUT_DEFAULT)
    args = ap.parse_args()
    out = args.out
    region_dir = out / REGION
    (region_dir / "chunks").mkdir(parents=True, exist_ok=True)
    rng = random.Random(2027)
    build_relief()

    nodes, edges, jr, signals = build_graph()
    for rd in ROADS:
        if rd["id"] == "serpentine":
            print("serpentine min radius", round(min_radius(road_path(rd)), 1))
    walks, crossings = build_walks(nodes, edges, jr)
    check_connected(len(nodes), [(e["a"], e["b"]) for e in edges], "road graph")
    check_connected(len(walks["nodes"]) // 2, [(e[0], e[1]) for e in walks["edges"]], "walk graph")

    degree = {}
    for e in edges:
        for n in (e["a"], e["b"]):
            degree[n] = degree.get(n, 0) + 1
    road_parts = []
    for e in edges:
        road_parts.append(LineString(e["pts"]).buffer(e["w"] * 0.5, cap_style="flat"))
        for n, p in ((e["a"], e["pts"][0]), (e["b"], e["pts"][-1])):
            if degree[n] < 3:
                road_parts.append(Point(p).buffer(e["w"] * 0.5))
    road_base = unary_union(road_parts)
    junctions = unary_union([Point(p).buffer(jr[i] + 2.0) for i, p in enumerate(nodes) if jr[i] > 0])
    fillets = road_base.buffer(KERB_RADIUS).buffer(-KERB_RADIUS).intersection(junctions)
    road_zone = road_base.union(fillets)
    town_edges = [e for e in edges if has_sidewalk(e)]
    town_nodes = sorted({n for e in town_edges for n in (e["a"], e["b"])})
    wide_zone = unary_union([LineString(e["pts"]).buffer(e["w"] * 0.5 + SIDEWALK + KERB_RADIUS, cap_style="flat")
                             for e in town_edges]
                            + [Point(nodes[i]).buffer(jr[i]) for i in town_nodes if jr[i] > 0])
    sidewalk_zone = road_zone.buffer(SIDEWALK).intersection(wide_zone).difference(road_zone)
    curb_zone = road_zone.buffer(0.3).difference(road_zone).intersection(sidewalk_zone)
    air_zone = airstrip_zone()
    pad_poly = unary_union([box(*PAD), box(*AIR_APRON), box(*AIR_STRIP)])
    rail_data, rail_area = rail_zone.build([(rd, road_path(rd)) for rd in ROADS], terrain_height)
    rail_keep = rail_area.buffer(1.5)
    avoid = unary_union([road_zone.buffer(SIDEWALK + 1.0), pad_poly.buffer(2.0), air_zone, rail_area])

    buildings, town_props, town_trees = make_town(avoid, rng)
    for spec in ISOLATED:
        hw, hd, hh = ISOLATED_SIZE
        b = rect_building(spec["x"], spec["z"], spec["x"] + hw, spec["z"] + hd, hh, "house", rng.randrange(1, 1 << 20))
        b.update(front=spec["front"], frontage=spec["frontage"], isolated=True, fence=spec["fence"],
                 garage=spec["garage"], car=spec["car"], st="vil")
        buildings.append(b)
    hx0, hz0, hx1, hz1, hh = AIR_HANGAR
    buildings.append(rect_building(hx0, hz0, hx1, hz1, hh, "hall", random.Random(515).randrange(1, 1 << 20)))
    slope_buildings, slope_props, slope_trees = make_slope_zone()
    lane_zone = unary_union([LineString(e["pts"]).buffer(e["w"] * 0.5) for e in edges if e["road"] == "hill_lane"])
    check_flat_elsewhere(road_zone, lane_zone)
    buildings += slope_buildings
    pick_enterable(buildings, road_zone)
    yard_props, paths, drives, plots, entrances, path_recs, parking_spots = house_plots(
        buildings, road_zone, unary_union([road_zone, sidewalk_zone]), rail_area.buffer(RAIL_FENCE_CLEAR))
    path_recs += path_showcase()
    for plot in plots[-len(SLOPE_HOUSES):]:
        if plot.distance(road_zone) < 0.5:
            raise SystemExit("slope plot touches a road")
    for b in slope_buildings:
        if box(*b["box"]).distance(road_zone) < 1.0:
            raise SystemExit("slope building touches a road")
    for item in slope_props + slope_trees:
        pt = Point(item[:2])
        if pt.distance(road_zone) < 0.8 or any(pt.distance(box(*b["box"])) < 0.8 for b in slope_buildings):
            raise SystemExit("slope prop in the way %s" % item)
    for b in buildings:
        if box(*b["box"]).intersects(pad_poly):
            raise SystemExit("building on pad")
    runway_poly = box(*AIR_RUNWAY)
    building_geoms = unary_union([box(*b["box"]) for b in buildings])
    street_props, street_trees = street_furniture(nodes, edges, jr, road_zone, building_geoms, rng, [box(*b["box"]) for b in buildings if b.get("isolated")])
    plot_zone = unary_union(plots)
    gates = [p[:2] for p in yard_props if p[3] == 11]
    corridors = [LineString([g, nearest_points(Point(g), road_zone)[1].coords[0]]).buffer(1.7, cap_style="flat") for g in gates]
    guard = EntranceGuard(entrances, corridors, [paths.buffer(0.5), drives.buffer(1.0)],
                          [box(*b["box"]) for b in buildings if b["k"] == "house"], plots)
    street_props = [p for p in street_props if not plot_zone.covers(Point(p[:2])) and not guard.blocked(p)]
    frontages = sorted({b["frontage"] for b in buildings if b["k"] == "house" and b["front"] == 1})
    taken = [prop_footprint(p) for p in town_props + street_props]
    showcase = street_props_showcase(signals, guard, taken, yard_props, frontages)
    props = town_props + street_props + showcase + [list(m) for m in TELECOM_MASTS]
    arboretum_trees, arboretum_paving, arboretum_splat = make_arboretum()
    props += yard_props
    wz = water_zone.Water()
    terrain_grid, level_grid, water_poly = make_terrain(wz)
    promenade = wz.promenade().difference(road_zone)
    wet_zone = unary_union([water_poly.buffer(3.0), wz.promenade(), wz.foot_path().buffer(1.0)])
    for b in buildings:
        if box(*b["box"]).intersects(wet_zone.buffer(8.0)):
            raise SystemExit("building near the water")
    meadow_trees, meadow_bushes, meadow_layers = make_meadow(random.Random(77), wz, water_poly)
    foot_trees, foot_bushes = wz.crossing_plants(water_poly, random.Random(55))
    meadow_trees += foot_trees
    props += meadow_bushes + foot_bushes
    props = [p for p in props if not wet_zone.contains(Point(p[:2])) and not rail_keep.contains(Point(p[:2]))]
    for p0, p1 in wz.rail_lines():
        props += line_props(p0, p1, 36)
    props += wz.headwalls()
    props += [[240.0, 709.0, math.pi, 0], [360.0, 709.0, math.pi, 0], [620.0, 731.0, 0.0, 0], [400.0, 731.0, 0.0, 0]]
    wprops = wz.wprops(water_poly, random.Random(909))
    props += slope_props
    trees = clear_street_trees([t for t in town_trees + street_trees if not plot_zone.covers(Point(t[:2]))]
                               + arboretum_trees, props, blockers=[paths, drives]) + meadow_trees + slope_trees
    trees = [t for t in trees if not wet_zone.contains(Point(t[:2])) and not rail_keep.contains(Point(t[:2]))]
    crop_zone = box(828, 700, 1084, 912)
    tx, tz, tw, td = TRACK_RECT
    blocked = unary_union([road_zone.buffer(2.2), sidewalk_zone.buffer(0.3), building_geoms.buffer(1.2), plot_zone.buffer(0.4), paths.buffer(0.8),
                           drives.buffer(1.0), wet_zone.buffer(1.0), rail_keep.buffer(2.0), air_zone.buffer(6.0), pad_poly.buffer(4.0), crop_zone,
                           box(tx, tz, tx + tw, tz + td), box(1006, 178, 1210, 484), box(806, 160, 950, 650), *corridors]
                          + [Point(m[0], m[1]).buffer(9.0) for m in TELECOM_MASTS] + [Point(s[0], s[1]).buffer(26.0) for s in SITES]
                          + [Point(b["door"]).buffer(5.0) for b in buildings if "door" in b])
    blocks = [(plan, (TOWN_XS[i] + 9.0, TOWN_ZS[j] + 9.0, TOWN_XS[i + 1] - 9.0, TOWN_ZS[j + 1] - 9.0)) for (i, j), plan in sorted(BLOCK_PLAN.items())]
    street_paving, yard_paving = tenement_paving(road_zone, sidewalk_zone, building_geoms)
    verge = [(LineString(road_path(rd)), rd["w"], rd["cls"]) for rd in ROADS if rd["id"] not in ("loop", "market", "cross", "hill_lane")]
    life_props, life_trees, yard_cars = town_life.dress(props, trees, blocked, blocks, verge, SIZE, sample_relief)
    props += life_props
    trees += clear_street_trees(life_trees, props)
    for p in props:
        if not (0 < p[0] < SIZE and 0 < p[1] < SIZE):
            raise SystemExit("prop out of bounds %s" % p)

    props = [p for p in props if not air_zone.contains(Point(p[:2]))]
    trees = [t for t in trees if not air_zone.contains(Point(t[:2]))]
    if any(runway_poly.buffer(24.0).intersects(box(*b["box"])) for b in buildings if b["k"] != "hall"):
        raise SystemExit("building near the airstrip")
    zebras = zebra_marks(crossings, edges) + wz.promenade_zebras()
    stops = stop_marks(crossings, edges, signals)
    parking_spots += yard_cars
    parking_spots += town_life.kerb_parking(edges, nodes, props + [[t[0], t[1]] for t in trees], blocks,
                                            unary_union([m.buffer(4.0) for m in zebras + stops] + corridors + [rail_area.buffer(9.0)]))
    print("parking", len(parking_spots))
    assert abs(unary_union(zebras + stops).area - sum(mark.area for mark in zebras + stops)) < 1e-6
    assert all(road_zone.covers(mark) for mark in zebras + stops)
    marks = unary_union(dash_marks(edges, nodes, jr) + zebras + stops).intersection(road_zone.buffer(-0.15))
    marks = marks.union(unary_union(pad_lines())).union(airstrip_marks())
    geoms = {
        "road": road_zone, "sidewalk": sidewalk_zone, "curb": curb_zone, "marks": marks, "parking_asphalt": pad_poly.difference(road_zone),
        "plaza": unary_union([promenade, street_paving]), "gravel": yard_paving, "water": water_poly,
    }
    geoms.update(meadow_layers)
    layer_names = ["water", "rail", "road", "sidewalk", "curb", "marks", "gravel", "flower", "plaza", "marsh",
                   "parking_asphalt", "parking_concrete"]
    bridge_all = wz.bridge_records(None)
    foot_gravel = wz.foot_path().difference(road_zone)
    splat = splat_b64()

    chunk_paths = {}
    for rec in path_recs:
        for key, pieces in pk.split_chunks(rec, CHUNK).items():
            chunk_paths.setdefault(key, []).extend(pieces)
    chunks = []
    for cx in range(GRID):
        for cz in range(GRID):
            ox, oz = cx * CHUNK, cz * CHUNK
            cb = box(ox, oz, ox + CHUNK, oz + CHUNK)
            layers = {}
            for name in layer_names:
                g = geoms.get(name)
                precision = 4 if name in ("road", "curb", "sidewalk") else 2
                edge = None if name in ("road", "curb", "sidewalk", "marks", "water") else SPLIT_EDGE
                layers[name] = triangulate(g.intersection(cb), ox, oz, precision, edge) if g is not None else []
            for name, patch in arboretum_paving.items():
                if cb.intersects(patch):
                    layers[name] = layers.get(name, []) + triangulate(patch.intersection(cb), ox, oz)
            if cb.intersects(foot_gravel):
                layers["gravel"] = layers.get("gravel", []) + triangulate(foot_gravel.intersection(cb), ox, oz)
            patches = [(rect, color) for rect, color in arboretum_splat if cb.intersects(box(*rect))]
            chunk_splat = splat_b64(patches, ox, oz) if patches else splat
            blds = []
            for b in buildings:
                x0, z0, x1, z1 = b["box"]
                if (cx, cz) == (int(((x0 + x1) / 2) // CHUNK), int(((z0 + z1) / 2) // CHUNK)):
                    blds.append({
                        "r": [r2(b["r"][i] - (ox if i % 2 == 0 else oz)) for i in range(8)],
                        "t": [r2(b["t"][i] - (ox if i % 2 == 0 else oz)) for i in range(12)],
                        "h": b["h"], "k": b["k"], "hs": b["hs"]})
                    if b.get("st"):
                        blds[-1]["st"] = b["st"]
                    if "door" in b:
                        blds[-1]["door"] = [r2(b["door"][0] - ox), r2(b["door"][1] - oz)]
                    if b.get("enter"):
                        blds[-1]["enter"] = 1
            data = {"cx": cx, "cz": cz, "origin": [ox, oz], "size": CHUNK, "layers": layers, "splat": chunk_splat,
                    "buildings": blds,
                    "props": [[r2(p[0] - ox), r2(p[1] - oz)] + p[2:] for p in props
                              if int(p[0] // CHUNK) == cx and int(p[1] // CHUNK) == cz],
                    "trees": [[r2(t[0] - ox), r2(t[1] - oz)] + t[2:] for t in trees
                              if int(t[0] // CHUNK) == cx and int(t[1] // CHUNK) == cz]}
            chunk_sites = [[r2(s[0] - ox), r2(s[1] - oz)] + s[2:] for s in SITES
                           if int(s[0] // CHUNK) == cx and int(s[1] // CHUNK) == cz]
            if chunk_sites:
                data["sites"] = chunk_sites
            wflat = layers["water"]
            if wflat:
                wflow = []
                for i in range(0, len(wflat), 2):
                    fx, fz = wz.flow(wflat[i] + ox, wflat[i + 1] + oz)
                    wflow += [r2(fx), r2(fz)]
                data["wflow"] = wflow
            chunk_bridges = [[r2(b[0] - ox), r2(b[1] - oz), r2(b[2] - ox), r2(b[3] - oz), b[4], b[5], b[6], b[7]] for b in bridge_all
                             if int(((b[0] + b[2]) / 2) // CHUNK) == cx and int(((b[1] + b[3]) / 2) // CHUNK) == cz]
            if chunk_bridges:
                data["bridges"] = chunk_bridges
            chunk_wprops = [[r2(w[0] - ox), r2(w[1] - oz), w[2], w[3], r2(w[4])] for w in wprops
                            if int(w[0] // CHUNK) == cx and int(w[1] // CHUNK) == cz]
            if chunk_wprops:
                data["wprops"] = chunk_wprops
            if (cx, cz) in chunk_paths:
                data["paths"] = chunk_paths[(cx, cz)]
            add_farmland(data, cb, patches)
            write_gz(region_dir / "chunks" / ("c_%d_%d.json.gz" % (cx, cz)), data)
            chunks.append([cx, cz])

    th, tw = terrain_grid.shape
    heights = terrain_grid.ravel().tolist()
    (region_dir / "height.bin").write_bytes(struct.pack("<%df" % (tw * th), *heights))
    (region_dir / "water_level.bin").write_bytes(struct.pack("<%df" % (tw * th), *level_grid.ravel().tolist()))
    mm = minimap(region_dir / "minimap.png", road_zone, sidewalk_zone, buildings, pad_poly, runway_poly, water_poly)

    write_gz(region_dir / "walks.json.gz", walks)
    roads_out = {
        "nodes": nodes,
        "edges": [{k: v for k, v in e.items() if k != "road"} | {"sidewalk": has_sidewalk(e)} for e in edges],
        "jr": jr, "signals": signals, "parking": parking_spots, "islands": [],
    }
    (region_dir / "roads.json").write_text(json.dumps(roads_out, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")

    region = {
        "id": REGION, "chunk_size": CHUNK, "bounds": [0.0, 0.0, SIZE, SIZE], "own": [0.0, 0.0, SIZE, SIZE],
        "boundary": [0.0, 0.0, SIZE, 0.0, SIZE, SIZE, 0.0, SIZE, 0.0, 0.0],
        "chunks": chunks, "spawn": list(SPAWN),
        "places": [{"name": TOWN["name"], "type": TOWN["kind"], "pos": list(TOWN["pos"])}],
        "centers": [{"name": TOWN["name"], "kind": TOWN["kind"], "pos": list(TOWN["pos"]), "core": TOWN["core"]}],
        "rail": rail_data,
        "bus_stops": [], "stations": [], "bus_routes": [], "landmarks": [], "plazas": [], "pins": [], "road_zones": ROAD_ZONES,
        "minimap": mm, "attribution": "", "sandbox": True, "surfaces": SURFACES, "airstrips": airstrip_region(),
        "terrain": {"file": "height.bin", "origin": list(TERRAIN_ORIGIN), "cell": TERRAIN_CELL, "w": tw, "h": th,
                    "min": round(min(heights), 3), "max": round(max(heights), 3), "source": "flat test terrain with hills, a slope zone and carved water",
                    "water": {"file": "water_level.bin"}},
    }
    (region_dir / "region.json").write_text(json.dumps(region, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")
    manifest = {"pieces": [{"region": REGION, "own": [0.0, 0.0, SIZE, SIZE]}], "spawn_region": REGION}
    (out / "world.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n")
    print("nodes", len(nodes), "edges", len(edges), "walk nodes", len(walks["nodes"]) // 2, "walk edges", len(walks["edges"]),
          "buildings", len(buildings), "props", len(props), "trees", len(trees))


if __name__ == "__main__":
    main()
