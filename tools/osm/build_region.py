import argparse
import base64
import gzip
import hashlib
import pickle
import heapq
import io
import json
import math
import os
import random
import sys
import time

import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFilter
from shapely import constrained_delaunay_triangles, prepare
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.affinity import translate
from shapely.geometry.polygon import orient
from shapely.ops import nearest_points, polygonize, substring, unary_union
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from geo import to_real
import roadfix
import roadclean
import pathfix
import fencefix
import power
import sites
import roadside
import parking as parking_plan
import pins as pins_mod
import plots as plots_mod
from street_clearance import clear_street_trees
from walk_graph import build_walks, crossing_mark, lines_of, write_walks
from warp import BASE, Warp, centers_from_places

CHUNK = 256.0
SIDEWALK = 2.5
SIDEWALK_TOWN_MINOR = 1.5
SIDEWALK_CITY_MINOR = 2.0
MINOR_STREETS = ("residential", "unclassified")

ROAD_SPEC = {
    "motorway": (0, 20.0), "trunk": (1, 14.0), "primary": (2, 10.0), "secondary": (3, 8.0),
    "tertiary": (4, 7.0), "residential": (5, 5.5), "unclassified": (6, 5.5), "living_street": (6, 4.8),
    "motorway_link": (8, 6.0), "trunk_link": (8, 6.0), "primary_link": (8, 5.5), "secondary_link": (8, 5.0),
}
WALK_SPEC = {"pedestrian": (9, 4.0), "footway": (10, 2.2), "path": (10, 1.8),
             "cycleway": (10, 2.0)}
CITY_ONLY = {"residential": 1.0 / 12.0, "living_street": 1.0 / 12.0, "motorway_link": 1.0 / 12.0,
             "trunk_link": 1.0 / 12.0, "primary_link": 1.0 / 12.0, "secondary_link": 1.0 / 12.0}

LANDUSE_MAP = {
    "farmland": "field", "farmyard": "field", "orchard": "field", "allotments": "field",
    "greenhouse_horticulture": "field", "plant_nursery": "field", "vineyard": "field",
    "grass": "grass", "meadow": "grass", "recreation_ground": "grass", "village_green": "grass",
    "cemetery": "grass", "flowerbed": "grass", "greenfield": "grass", "religious": "grass",
    "forest": "forest",
    "residential": "urban", "education": "urban",
    "industrial": "industrial", "commercial": "commercial", "retail": "commercial", "railway": "industrial",
    "garages": "industrial", "construction": "industrial", "quarry": "industrial", "landfill": "industrial",
    "brownfield": "industrial", "military": "industrial",
    "basin": "water", "reservoir": "water",
}
NATURAL_MAP = {"water": "water", "wood": "forest", "wetland": "wetland"}
LEISURE_MAP = {"park": "grass", "garden": "grass", "pitch": "grass"}
WATERWAY_WIDTH = {"river": 12.0, "canal": 8.0, "stream": 4.0}


def r2(v):
    return round(float(v), 2)


def as_polys(g):
    if g is None or g.is_empty:
        return []
    if isinstance(g, Polygon):
        return [g]
    if isinstance(g, MultiPolygon):
        return list(g.geoms)
    out = []
    for sub in getattr(g, "geoms", []):
        out.extend(as_polys(sub))
    return out


def robust_difference(g, *others):
    for o in others:
        if o is None or o.is_empty:
            continue
        try:
            g = g.difference(o)
        except shapely.errors.GEOSException:
            g = shapely.set_precision(shapely.make_valid(g), 0.01).difference(
                shapely.set_precision(shapely.make_valid(o), 0.01))
    return g


def triangulate(g, ox, oz):
    flat = []
    for p in (g if isinstance(g, list) else as_polys(g)):
        if p.area < 0.3:
            continue
        tris = constrained_delaunay_triangles(p)
        for t in getattr(tris, "geoms", []):
            for x, z in list(t.exterior.coords)[:3]:
                flat.append(r2(x - ox))
                flat.append(r2(z - oz))
    return flat


class Mapper:
    def __init__(self, warp):
        self.warp = warp
        self._inv = {}

    def geom(self, g, step=25.0):
        if g.is_empty:
            return g
        g = shapely.segmentize(g, step)
        return shapely.transform(g, self.warp.apply)

    def pt(self, x, z):
        return self.warp.point(x, z)

    def inv(self, gx, gz):
        key = (round(gx / 8.0), round(gz / 8.0))
        if key in self._inv:
            return self._inv[key]
        x, z = gx / BASE, gz / BASE
        for _ in range(40):
            px, pz = self.warp.point(x, z)
            sc = self.warp.local_scale(x, z)
            x += (gx - px) / sc * 0.7
            z += (gz - pz) / sc * 0.7
        self._inv[key] = (x, z)
        return x, z

    def game_scale(self, gx, gz):
        return self.warp.local_scale(*self.inv(gx, gz))


def real_points(el):
    return [to_real(g["lat"], g["lon"]) for g in el.get("geometry", []) if g]


class SegGrid:
    def __init__(self, cell=24.0):
        self.cell = cell
        self.cells = {}

    def add(self, a, b, w):
        dx, dz = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(dx, dz)
        if ln < 1e-6:
            return
        seg = (a, b, w, dx / ln, dz / ln)
        i0, i1 = sorted((int(math.floor(a[0] / self.cell)), int(math.floor(b[0] / self.cell))))
        j0, j1 = sorted((int(math.floor(a[1] / self.cell)), int(math.floor(b[1] / self.cell))))
        for i in range(i0, i1 + 1):
            for j in range(j0, j1 + 1):
                self.cells.setdefault((i, j), []).append(seg)

    def near(self, x, z, r):
        ki, kj = int(math.floor(x / self.cell)), int(math.floor(z / self.cell))
        n = int(math.ceil(r / self.cell))
        seen = set()
        for i in range(ki - n, ki + n + 1):
            for j in range(kj - n, kj + n + 1):
                for s in self.cells.get((i, j), ()):
                    if id(s) not in seen:
                        seen.add(id(s))
                        yield s


def side_dist(px, pz, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dz * dz
    if l2 < 1e-9:
        return None
    t = ((px - a[0]) * dx + (pz - a[1]) * dz) / l2
    if t <= 0.02 or t >= 0.98:
        return None
    return math.hypot(px - (a[0] + t * dx), pz - (a[1] + t * dz))


def split_fine(pts, step):
    out = [pts[0]]
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ln = math.hypot(b[0] - a[0], b[1] - a[1])
        n = max(1, int(math.ceil(ln / step)))
        for k in range(1, n + 1):
            t = k / n
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def oneway_of(tags, hw):
    if tags.get("junction") in ("roundabout", "circular"):
        return 1
    if hw in ("motorway", "trunk", "primary", "secondary", "tertiary"):
        return 0
    v = tags.get("oneway", "")
    if v in ("yes", "true", "1"):
        return 1
    if v == "-1":
        return -1
    if v == "no":
        return 0
    if tags.get("junction") in ("roundabout", "circular") or hw in ("motorway", "motorway_link"):
        return 1
    return 0


def road_width(cls, tags):
    if cls in WALK_SPEC:
        return WALK_SPEC[cls][1]
    w = ROAD_SPEC[cls][1]
    lanes = tags.get("lanes")
    if lanes and tags.get("oneway") not in ("yes", "-1"):
        try:
            n = float(lanes.split(";")[0])
            w = min(max(n * 3.1, w * 0.8), w * 1.6)
        except ValueError:
            pass
    return w


def select_roads(elements, mapper, play):
    cands = []
    prep_play = play.buffer(40)
    prepare(prep_play)
    for el in elements:
        if el["type"] != "way":
            continue
        tags = el.get("tags", {})
        hw = tags.get("highway")
        walk = hw in WALK_SPEC
        if (hw not in ROAD_SPEC and not walk) or tags.get("area") == "yes":
            continue
        if walk and (tags.get("footway") in ("sidewalk", "crossing") or tags.get("access") == "private"):
            continue
        rp = real_points(el)
        if len(rp) < 2:
            continue
        mid = rp[len(rp) // 2]
        sc = mapper.warp.local_scale(mid[0], mid[1])
        need = 1.0 / 12.0 if walk else CITY_ONLY.get(hw)
        if need is not None and sc < need:
            continue
        line = mapper.geom(LineString(rp), 20.0)
        if not prep_play.intersects(line):
            continue
        rank = (WALK_SPEC if walk else ROAD_SPEC)[hw][0]
        if tags.get("vs"):
            rank = 7
        cands.append((rank, -line.length, list(line.coords), road_width(hw, tags), hw, tags.get("name", ""),
                      sc <= 1.0 / 20.0, oneway_of(tags, hw), el.get("id"), tags.get("surface", ""), bool(tags.get("vs"))))
    cands.sort(key=lambda c: (c[0], c[1]))
    grid = SegGrid()
    accepted = []
    for rank, negl, pts, w, hw, name, rural, ow, wid, surf, vs in cands:
        fine = split_fine(pts, 3.0)
        walk = hw in WALK_SPEC
        gap = 3.5 if walk else (5.0 if rural else 4.0)
        if vs:
            gap = 1.0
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
                if abs(ux * vx + uz * vz) <= 0.75:
                    continue
                sd = side_dist(mx, mz, sa, sb)
                if sd is not None and sd < (w + w2) * 0.5 + gap:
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
        for run in runs:
            ls = LineString(run)
            if ls.length < (8.0 if walk else 5.0):
                continue
            simp = list(ls.simplify(0.25).coords)
            for i in range(len(simp) - 1):
                grid.add(simp[i], simp[i + 1], w)
            acc = {"pts": simp, "w": w, "cls": hw, "name": name, "ow": ow, "walk": walk, "wid": wid, "surf": surf}
            if vs:
                acc["vs"] = 1
            accepted.append(acc)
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
            for j in tree.query(end.buffer(30.0 if roads[i].get("vs") else 12.0)):
                if j == i:
                    continue
                d = lines[j].distance(end)
                lim = 30.0 if roads[i].get("vs") else (roads[i]["w"] + roads[j]["w"]) * 0.5 + 3.0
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
    nodes = []

    def node_id(pt):
        k = (round(pt[0] * 2.0), round(pt[1] * 2.0))
        if k not in key_of:
            key_of[k] = len(nodes)
            nodes.append([pt[0], pt[1]])
        return key_of[k]

    edges = []
    for pc in pieces:
        if pc.length < 0.3:
            continue
        mid = pc.interpolate(0.5, normalized=True)
        j = int(own_tree.nearest(mid))
        r = roads[owner[j]]
        cs = list(pc.simplify(0.25).coords)
        a = node_id(cs[0])
        b = node_id(cs[-1])
        if a == b:
            continue
        ow = 0
        if j < len(lines) and r.get("ow", 0) != 0:
            d0 = lines[j].project(Point(cs[0]))
            d1 = lines[j].project(Point(cs[-1]))
            ow = r["ow"] if d1 >= d0 else -r["ow"]
        ne = {"a": a, "b": b, "w": r["w"], "cls": r["cls"], "name": r["name"], "pts": cs, "ow": ow}
        if r.get("vs"):
            ne["vs"] = 1
        edges.append(ne)
    edges = merge_close_nodes(nodes, edges, 1.5)
    for _ in range(4):
        deg = {}
        for e in edges:
            deg[e["a"]] = deg.get(e["a"], 0) + 1
            deg[e["b"]] = deg.get(e["b"], 0) + 1
        keep = []
        for e in edges:
            ln = LineString(e["pts"]).length
            dangling = deg[e["a"]] == 1 or deg[e["b"]] == 1
            if dangling and not e.get("vs") and ln < max(18.0, e["w"] * 3.0):
                continue
            keep.append(e)
        edges = keep
    edges = dissolve_deg2(edges)
    used = sorted({e["a"] for e in edges} | {e["b"] for e in edges})
    remap = {old: i for i, old in enumerate(used)}
    nodes_out = [[r2(nodes[i][0]), r2(nodes[i][1])] for i in used]
    edges_out = []
    for e in edges:
        eo = {"a": remap[e["a"]], "b": remap[e["b"]], "w": e["w"], "cls": e["cls"], "name": e["name"],
              "ow": e["ow"],
              "pts": [[r2(x), r2(z)] for x, z in e["pts"]]}
        if e.get("vs"):
            eo["vs"] = 1
        edges_out.append(eo)
    return nodes_out, edges_out


def dissolve_deg2(edges):
    changed = True
    while changed:
        changed = False
        inc = {}
        for i, e in enumerate(edges):
            inc.setdefault(e["a"], []).append(i)
            inc.setdefault(e["b"], []).append(i)
        dead = set()
        for n, lst in inc.items():
            if len(lst) != 2:
                continue
            i, j = lst
            if i == j or i in dead or j in dead:
                continue
            e1, e2 = edges[i], edges[j]
            if n not in (e1["a"], e1["b"]) or n not in (e2["a"], e2["b"]):
                continue
            if (e1["cls"], e1["w"], e1.get("vs")) != (e2["cls"], e2["w"], e2.get("vs")):
                continue
            end1 = e1["b"] == n
            start2 = e2["a"] == n
            p1 = list(e1["pts"]) if end1 else list(reversed(e1["pts"]))
            o1 = e1["ow"] if end1 else -e1["ow"]
            a1 = e1["a"] if end1 else e1["b"]
            p2 = list(e2["pts"]) if start2 else list(reversed(e2["pts"]))
            o2 = e2["ow"] if start2 else -e2["ow"]
            b2 = e2["b"] if start2 else e2["a"]
            if o1 != o2 or a1 == b2:
                continue
            edges[i] = dict(e1, a=a1, b=b2, pts=p1 + p2[1:], ow=o1, name=e1["name"] or e2["name"])
            dead.add(j)
            changed = True
        edges = [e for k, e in enumerate(edges) if k not in dead]
    return edges


def merge_close_nodes(nodes, edges, tol):
    used = sorted({e["a"] for e in edges} | {e["b"] for e in edges})
    parent = {i: i for i in used}

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    tree = STRtree([Point(nodes[i]) for i in used])
    for i in used:
        for j in tree.query(Point(nodes[i]).buffer(tol)):
            o = used[int(j)]
            if o != i and math.hypot(nodes[o][0] - nodes[i][0], nodes[o][1] - nodes[i][1]) < tol:
                ra, rb = find(i), find(o)
                if ra != rb:
                    parent[max(ra, rb)] = min(ra, rb)
    groups = {}
    for i in used:
        groups.setdefault(find(i), []).append(i)
    for root, members in groups.items():
        if len(members) > 1:
            nodes[root] = [sum(nodes[m][0] for m in members) / len(members),
                           sum(nodes[m][1] for m in members) / len(members)]
    rank = {k: v[0] for k, v in ROAD_SPEC.items()}
    best = {}
    for e in edges:
        a, b = find(e["a"]), find(e["b"])
        if a == b:
            continue
        pts = [tuple(nodes[a])] + [tuple(q) for q in e["pts"][1:-1]] + [tuple(nodes[b])]
        if len(pts) < 2:
            continue
        ne = dict(e, a=a, b=b, pts=pts)
        ln = LineString(pts).length
        key = (min(a, b), max(a, b))
        found = None
        for k2, cand in enumerate(best.get(key, [])):
            cl = LineString(cand["pts"]).length
            if abs(cl - ln) < max(3.0, 0.35 * max(cl, ln)):
                found = k2
                break
        if found is None:
            best.setdefault(key, []).append(ne)
        else:
            old = best[key][found]
            if (rank.get(ne["cls"], 9), -ne["w"]) < (rank.get(old["cls"], 9), -old["w"]):
                best[key][found] = ne
    out = []
    for lst in best.values():
        out.extend(lst)
    return out


def relation_polys(el):
    outers, inners = [], []
    for m in el.get("members", []):
        g = m.get("geometry")
        if not g or len(g) < 2:
            continue
        line = LineString([to_real(p["lat"], p["lon"]) for p in g if p])
        (inners if m.get("role") == "inner" else outers).append(line)
    if not outers:
        return []
    outer = unary_union(list(polygonize(unary_union(outers))))
    if inners:
        outer = outer.difference(unary_union(list(polygonize(unary_union(inners)))))
    return as_polys(outer)


def boundary_poly(elements, name):
    for el in elements:
        t = el.get("tags", {})
        if el["type"] == "relation" and t.get("boundary") == "administrative" and t.get("name") == name:
            return max(relation_polys(el), key=lambda g: g.area)
    raise SystemExit("boundary not found: " + name)


BIRCH, OAK, PINE, SPRUCE, LINDEN, MAPLE, WILLOW, POPLAR, FRUIT, DEAD, SAPLING = range(2, 13)
TREE_GENERA = {
    "betula": BIRCH, "quercus": OAK, "pinus": PINE, "picea": SPRUCE, "tilia": LINDEN,
    "acer": MAPLE, "salix": WILLOW, "populus": POPLAR, "malus": FRUIT, "pyrus": FRUIT,
    "prunus": FRUIT,
}
FOREST_MIX = {
    "broadleaved": (OAK, OAK, BIRCH, BIRCH, LINDEN, MAPLE, SAPLING),
    "needleleaved": (PINE, PINE, PINE, SPRUCE, SPRUCE, PINE, DEAD),
    "mixed": (PINE, PINE, SPRUCE, BIRCH, BIRCH, OAK, OAK, SAPLING, DEAD),
}
STREET_MIX = (LINDEN, LINDEN, MAPLE, MAPLE, POPLAR)
OPEN_MIX = (BIRCH, OAK, BIRCH, LINDEN, MAPLE, POPLAR, SAPLING)


def tagged_tree_kind(tags):
    if tags.get("denotation") == "dead":
        return DEAD
    for key in ("genus", "species"):
        genus = tags.get(key, "").strip().lower().split()
        if genus and genus[0] in TREE_GENERA:
            return TREE_GENERA[genus[0]]
    return None


def tree_roll(x, z):
    a, b = round(x * 100), round(z * 100)
    v = ((a * 73856093) ^ (b * 19349663)) & 0xFFFFFFFF
    return (v ^ (v >> 16)) * 0x45D9F3B >> 16


def collect_land(elements, mapper, play):
    layers = {k: [] for k in ("field", "grass", "forest", "wetland", "urban", "industrial", "commercial", "water")}
    rivers = []
    forest_tags = {}
    for el in elements:
        tags = el.get("tags", {})
        if el["type"] == "way" and tags.get("waterway") in WATERWAY_WIDTH:
            rp = real_points(el)
            if len(rp) >= 2:
                rivers.append((LineString(rp), WATERWAY_WIDTH[tags["waterway"]]))
            continue
        layer = None
        if "landuse" in tags:
            layer = LANDUSE_MAP.get(tags["landuse"])
        if "leisure" in tags and tags["leisure"] in LEISURE_MAP:
            layer = LEISURE_MAP[tags["leisure"]]
        if "natural" in tags and tags["natural"] in NATURAL_MAP:
            layer = NATURAL_MAP[tags["natural"]]
        if layer is None:
            continue
        if el["type"] == "relation":
            polys = relation_polys(el)
        elif el["type"] == "way":
            rp = real_points(el)
            if len(rp) < 4 or rp[0] != rp[-1]:
                continue
            p = Polygon(rp)
            if not p.is_valid:
                p = p.buffer(0)
            polys = as_polys(p)
        else:
            continue
        layers[layer].extend(polys)
        if layer == "forest":
            profile = tagged_tree_kind(tags) or tags.get("leaf_type")
            if profile in TREE_GENERA.values() or profile in FOREST_MIX or profile == DEAD:
                forest_tags.update((id(poly), profile) for poly in polys)
    out = {}
    forest_types = {}
    prep_play = play.buffer(60)
    prepare(prep_play)
    for k, polys in layers.items():
        warped = []
        for p in polys:
            c = p.representative_point()
            tol = min(25.0, max(4.0, 0.5 / mapper.warp.local_scale(c.x, c.y)))
            if p.area * BASE * BASE < 2.0 and tol > 4.0:
                continue
            piece = mapper.geom(p.simplify(tol), 30.0)
            if piece.is_empty or not prep_play.intersects(piece):
                continue
            warped.append(piece)
            profile = forest_tags.get(id(p))
            if profile is not None:
                forest_types.setdefault(profile, []).append(piece)
        g = unary_union(warped) if warped else Polygon()
        if not g.is_empty:
            g = g.buffer(1.0, quad_segs=2).buffer(-1.0, quad_segs=2)
        out[k] = g.intersection(play.buffer(4))
    out["forest_types"] = {profile: unary_union(pieces) for profile, pieces in forest_types.items()}
    water_lines = []
    for line, width in rivers:
        g = mapper.geom(line, 20.0)
        if not prep_play.intersects(g):
            continue
        mid = line.interpolate(0.5, normalized=True)
        sc = mapper.warp.local_scale(mid.x, mid.y)
        w = max(1.5 if width < 6 else 3.0, width * sc)
        water_lines.append(g.buffer(w * 0.5, quad_segs=3))
    if water_lines:
        out["water"] = out["water"].union(unary_union(water_lines)).intersection(play.buffer(4))
    return out


def load_signals(path, mapper, play, nodes, deg):
    if not path or not os.path.exists(path):
        return []
    with open(path, encoding="utf-8") as f:
        els = json.load(f)["elements"]
    pts = []
    for el in els:
        if el["type"] == "node":
            x, z = mapper.pt(*to_real(el["lat"], el["lon"]))
            if play.contains(Point(x, z)):
                pts.append(Point(x, z))
    if not pts:
        return []
    tree = STRtree(pts)
    cand = []
    for i, c in deg.items():
        if c < 3:
            continue
        p = Point(nodes[i])
        if any(pts[int(j)].distance(p) < 15.0 for j in tree.query(p.buffer(15.0))):
            cand.append(i)
    if not cand:
        return []
    parent = {i: i for i in cand}

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    ctree = STRtree([Point(nodes[i]) for i in cand])
    for i in cand:
        for j in ctree.query(Point(nodes[i]).buffer(22.0)):
            o = cand[int(j)]
            if o != i and math.hypot(nodes[o][0] - nodes[i][0], nodes[o][1] - nodes[i][1]) < 22.0:
                parent[find(i)] = find(o)
    groups = {}
    for i in cand:
        groups.setdefault(find(i), []).append(i)
    out = []
    for g in groups.values():
        cx = sum(nodes[i][0] for i in g) / len(g)
        cz = sum(nodes[i][1] for i in g) / len(g)
        out.append({"nodes": sorted(g), "pos": [r2(cx), r2(cz)]})
    return out


def signal_marks(signals, nodes, edges, jr):
    marks = []
    inc = {}
    for ei, e in enumerate(edges):
        inc.setdefault(e["a"], []).append(ei)
        inc.setdefault(e["b"], []).append(ei)
    for sg in signals:
        members = set(sg["nodes"])
        for n in sg["nodes"]:
            for ei in inc.get(n, []):
                e = edges[ei]
                other = e["b"] if e["a"] == n else e["a"]
                if other in members:
                    continue
                g = LineString(e["pts"] if e["a"] == n else list(reversed(e["pts"])))
                d0 = jr[n] + 0.4
                if g.length < d0 + 8.0:
                    continue
                p0 = g.interpolate(d0)
                p1 = g.interpolate(d0 + 1.0)
                ux, uz = p1.x - p0.x, p1.y - p0.y
                ln = math.hypot(ux, uz) or 1.0
                ux, uz = ux / ln, uz / ln
                rx, rz = -uz, ux
                half = e["w"] * 0.5 - 0.3
                k = -half + 0.25
                while k < half - 0.2:
                    a = (p0.x + rx * k, p0.y + rz * k)
                    b = (p0.x + rx * k + ux * 3.0, p0.y + rz * k + uz * 3.0)
                    marks.append(LineString([a, b]).buffer(0.25, cap_style="flat"))
                    k += 1.0
                ow = e.get("ow", 0)
                into = (ow == -1) if e["a"] == n else (ow == 1)
                outof = (ow == 1) if e["a"] == n else (ow == -1)
                if outof:
                    continue
                sp = g.interpolate(d0 + 3.6)
                lo, hi = (-half, half) if into else (0.0, half)
                a = (sp.x - rx * lo, sp.y - rz * lo)
                b = (sp.x - rx * hi, sp.y - rz * hi)
                marks.append(LineString([a, b]).buffer(0.22, cap_style="flat"))
    return marks


def dash_marks(edges, junctions):
    marks = []
    jt = STRtree([Point(j[0], j[1]) for j in junctions]) if junctions else None
    for e in edges:
        if e["w"] < 6.5 or e["cls"].endswith("_link") or e.get("rb"):
            continue
        g = LineString(e["pts"])
        L = g.length
        t = 2.0
        while t + 2.5 <= L - 1.0:
            c = g.interpolate(t + 1.25)
            hit = False
            if jt is not None:
                for j in jt.query(c.buffer(30.0)):
                    jx, jz, jr = junctions[int(j)]
                    if math.hypot(c.x - jx, c.y - jz) < jr:
                        hit = True
                        break
            if not hit:
                marks.append(substring(g, t, t + 2.5).buffer(0.12, cap_style="flat"))
            t += 6.0
    return marks


def _resample(pts, step):
    g = LineString(pts)
    L = g.length
    n = max(1, int(round(L / step)))
    return [g.interpolate(L * k / n).coords[0] for k in range(n + 1)]


def _despike(pts, max_turn=2.2):
    pts = list(pts)
    changed = True
    while changed and len(pts) > 2:
        changed = False
        for k in range(1, len(pts) - 1):
            a, b, c = pts[k - 1], pts[k], pts[k + 1]
            h1 = math.atan2(b[1] - a[1], b[0] - a[0])
            h2 = math.atan2(c[1] - b[1], c[0] - b[0])
            t = abs((h2 - h1 + math.pi) % (2 * math.pi) - math.pi)
            if t > max_turn or math.hypot(b[0] - a[0], b[1] - a[1]) < 0.05:
                del pts[k]
                changed = True
                break
    return pts


def smooth_network(nodes, edges, passes=24, lam=0.5, mu=-0.53):
    deg = {}
    for e in edges:
        deg[e["a"]] = deg.get(e["a"], 0) + 1
        deg[e["b"]] = deg.get(e["b"], 0) + 1
    pos = []
    fixed = []
    node_v = {}
    for n in deg:
        node_v[n] = len(pos)
        pos.append(nodes[n])
        fixed.append(deg[n] != 2)
    nb = [[] for _ in pos]
    spans = []
    for e in edges:
        pts = _despike([tuple(p) for p in e["pts"]])
        pts[0] = tuple(nodes[e["a"]])
        pts[-1] = tuple(nodes[e["b"]])
        step = min(5.0, max(2.0, e["w"] * 0.45))
        rs = _resample(pts, step) if LineString(pts).length > step * 1.5 else [pts[0], pts[-1]]
        chain = [node_v[e["a"]]]
        for p in rs[1:-1]:
            chain.append(len(pos))
            pos.append(p)
            fixed.append(False)
            nb.append([])
        chain.append(node_v[e["b"]])
        for i in range(len(chain) - 1):
            nb[chain[i]].append(chain[i + 1])
            nb[chain[i + 1]].append(chain[i])
        spans.append(chain)
    import numpy as np
    P = np.array(pos, dtype=float)
    free = np.array([not f and len(nb[i]) == 2 for i, f in enumerate(fixed)])
    idx = np.nonzero(free)[0]
    n1 = np.array([nb[i][0] for i in idx], dtype=int)
    n2 = np.array([nb[i][1] for i in idx], dtype=int)
    for _ in range(passes):
        for k in (lam, mu):
            lap = (P[n1] + P[n2]) * 0.5 - P[idx]
            P[idx] += k * lap
    for n, v in node_v.items():
        nodes[n] = [float(P[v, 0]), float(P[v, 1])]
    out = []
    for e, chain in zip(edges, spans):
        g = LineString([tuple(P[v]) for v in chain]).simplify(0.12)
        out.append(dict(e, pts=[list(c) for c in g.coords]))
    return out


TEMPLATES = {
    "kamienica": dict(front=(9, 15), depth=(8, 15), setback=(0.25, 0.5), gap=(0, 0.2), h=(11, 17)),
    "blok": dict(front=(24, 50), depth=(10, 13), setback=(2, 6), gap=(6, 14), h=(14, 32)),
    "house": dict(front=(8, 11), depth=(7, 10), setback=(2, 5), gap=(3, 8), h=(5, 7)),
    "shop": dict(front=(12, 26), depth=(9, 22), setback=(1.5, 5), gap=(3, 8), h=(4, 8)),
    "hall": dict(front=(18, 42), depth=(12, 30), setback=(3, 7), gap=(5, 12), h=(7, 11)),
    "farm": dict(front=(8, 10), depth=(7, 10), setback=(3, 6), gap=(10, 30), h=(5, 6.5)),
}
HINT_KIND = {
    "house": "house", "detached": "house", "semidetached_house": "house", "terrace": "kamienica",
    "apartments": "blok", "residential": "blok", "dormitory": "blok",
    "commercial": "shop", "retail": "shop", "supermarket": "shop", "office": "blok", "kiosk": "shop",
    "industrial": "hall", "warehouse": "hall", "manufacture": "hall", "garages": "shop", "service": "shop",
    "farm": "farm", "barn": "farm", "farm_auxiliary": "farm", "shed": "farm", "cowshed": "farm",
    "church": "shop", "school": "blok", "university": "blok", "hospital": "blok", "public": "blok",
}


class Hints:
    def __init__(self, pts, kinds, levels):
        self.pts = pts
        self.kinds = kinds
        self.levels = levels
        self.tree = STRtree([Point(p) for p in pts]) if pts else None

    def near(self, x, z, r):
        if self.tree is None:
            return None, 0
        idx = self.tree.query(Point(x, z).buffer(r))
        if len(idx) == 0:
            return None, 0
        counts = {}
        lv = []
        for i in idx:
            k = self.kinds[i]
            counts[k] = counts.get(k, 0) + 1
            if self.levels[i]:
                lv.append(self.levels[i])
        kind = max(counts.items(), key=lambda kv: kv[1])[0]
        return kind, (sorted(lv)[len(lv) // 2] if lv else 0)


def load_hints(path, mapper, play):
    pts, kinds, levels = [], [], []
    if not path or not os.path.exists(path):
        return Hints(pts, kinds, levels)
    with open(path, encoding="utf-8") as f:
        data = [el for el in json.load(f)["elements"] if el.get("center")]
    coords = np.array([to_real(el["center"]["lat"], el["center"]["lon"]) for el in data]).reshape(-1, 2)
    bb = play.bounds
    for el, (x, z) in zip(data, mapper.warp.apply(coords)):
        if not (bb[0] - 20 <= x <= bb[2] + 20 and bb[1] - 20 <= z <= bb[3] + 20):
            continue
        t = el.get("tags", {})
        try:
            lv = int(float(t.get("building:levels", "0").split(";")[0]))
        except ValueError:
            lv = 0
        bt = t.get("building")
        if bt == "outbuilding":
            continue
        k = HINT_KIND.get(bt)
        if k is None:
            if lv >= 5:
                k = "blok"
            elif lv >= 3:
                k = "kamienica"
            elif lv > 0:
                k = "house"
            else:
                continue
        if k == "blok" and 0 < lv <= 3 and bt != "apartments":
            k = "kamienica"
        if k == "house" and lv >= 4:
            k = "blok"
        pts.append((x, z))
        kinds.append(k)
        levels.append(lv)
    return Hints(pts, kinds, levels)


HEIGHT_CLAMP = {"house": (3.5, 12.0), "farm": (3.5, 12.0), "shop": (3.5, 15.0), "hall": (5.0, 22.0),
                "kamienica": (8.0, 26.0), "blok": (9.0, 60.0)}
LOD1_KINDS = ("house", "kamienica", "blok", "hall")
LM_DEFAULT_H = {"church": 22.0, "townhall": 16.0, "station": 10.0, "culture": 14.0, "palace": 14.0,
                "university": 18.0, "hospital": 18.0, "heritage": 12.0}
LM_FORECOURT = 3.0
LM_KMIN = 0.25
LM_FIT = 1.0
LM_MIN_THICK = 7.0
LM_MIN_AREA = 40.0
LM_TOWER_KINDS = ("church", "townhall", "station", "palace", "culture")
LM_TOWER_RATIO = 1.3
LM_H_CLAMP = (4.0, 60.0)
LM_LEVELS = ((1.0, 30.0, 3.0), (0.5, 30.0, 3.0), (0.0, 30.0, 3.0), (0.0, 60.0, 3.0), (0.0, 60.0, 1.5))


class Lod1:
    def __init__(self, gx, gz, rx, rz, area, h, kind):
        self.area = area
        self.h = h
        self.kind = kind
        self.gx = gx
        self.gz = gz
        self.rx = rx
        self.rz = rz
        self.tree = STRtree(shapely.points(gx, gz))
        self.rtree = STRtree(shapely.points(rx, rz))

    def near(self, x, z, r):
        return self.tree.query(Point(x, z), predicate="dwithin", distance=r)

    def kind_near(self, x, z, r):
        idx = self.near(x, z, r)
        if len(idx) == 0:
            return None
        return LOD1_KINDS[int(np.bincount(self.kind[idx], minlength=len(LOD1_KINDS)).argmax())]

    def height_near(self, x, z, r, big=False):
        idx = self.near(x, z, r)
        if len(idx) == 0:
            return None
        if big:
            sel = idx[self.area[idx] >= 60.0]
            if len(sel):
                idx = sel
        return float(np.median(self.h[idx]))

    def max_in(self, poly):
        idx = self.rtree.query(poly, predicate="contains")
        if len(idx) == 0:
            return None
        return float(self.h[idx].max())

    def median_in(self, poly):
        idx = self.rtree.query(poly, predicate="contains")
        if len(idx) == 0:
            return None
        return float(np.median(self.h[idx]))

    def top_in(self, poly):
        idx = self.rtree.query(poly, predicate="contains")
        if len(idx) == 0:
            return None
        j = int(idx[int(self.h[idx].argmax())])
        return float(self.h[j]), float(self.rx[j]), float(self.rz[j])


def load_lod1(path, mapper, play):
    if not path or not os.path.exists(path):
        return None
    with gzip.open(path, "rt", encoding="utf-8") as f:
        rows = json.load(f)["buildings"]
    arr = np.array([(r[1], r[2], r[3], r[4]) for r in rows], dtype=float)
    del rows
    rx = arr[:, 0] - 500000.0
    rz = -(arr[:, 1] - 500000.0)
    g = mapper.warp.apply(np.stack([rx, rz], 1))
    bb = play.bounds
    keep = ((g[:, 0] >= bb[0] - 30) & (g[:, 0] <= bb[2] + 30) & (g[:, 1] >= bb[1] - 30) & (g[:, 1] <= bb[3] + 30)
            & (arr[:, 3] >= 2.0) & (arr[:, 2] >= 8.0))
    arr, g, rx, rz = arr[keep], g[keep], rx[keep], rz[keep]
    area, h = arr[:, 2], arr[:, 3]
    kind = np.full(len(arr), 0, dtype=int)
    kind[(h >= 9.0) & (area >= 120.0)] = 1
    kind[(h >= 14.0) & (area >= 250.0)] = 2
    kind[(area >= 1200.0) & (h < 14.0)] = 3
    print("lod1 buildings", len(arr), "kinds", np.bincount(kind, minlength=4).tolist(), flush=True)
    return Lod1(g[:, 0], g[:, 1], rx, rz, area, h, kind)


def rect(cx, cz, w, d, ang):
    c, s = math.cos(ang), math.sin(ang)
    return Polygon([(cx + c * ax - s * az, cz + s * ax + c * az)
                    for ax, az in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2))])


class Occupancy:
    def __init__(self, cell=32.0):
        self.cell = cell
        self.cells = {}

    def _keys(self, poly):
        x0, z0, x1, z1 = poly.bounds
        return [(i, j) for i in range(int(math.floor(x0 / self.cell)), int(math.floor(x1 / self.cell)) + 1)
                for j in range(int(math.floor(z0 / self.cell)), int(math.floor(z1 / self.cell)) + 1)]

    def free(self, poly, margin):
        grown = poly.buffer(margin, join_style="mitre") if margin > 0 else poly.buffer(-0.05)
        for k in self._keys(grown):
            for o in self.cells.get(k, ()):
                if o.intersects(grown):
                    return False
        return True

    def add(self, poly):
        for k in self._keys(poly):
            self.cells.setdefault(k, []).append(poly)


def _clean_poly(g):
    if g is None or g.is_empty:
        return None
    if not g.is_valid:
        g = g.buffer(0)
    ps = as_polys(g)
    return max(ps, key=lambda p: p.area) if ps else None


def _tri_list(poly):
    out = []
    for t in getattr(constrained_delaunay_triangles(poly), "geoms", []):
        pts = list(t.exterior.coords)[:3]
        a = (pts[1][0] - pts[0][0]) * (pts[2][1] - pts[0][1]) - (pts[2][0] - pts[0][0]) * (pts[1][1] - pts[0][1])
        if a < 0:
            pts = [pts[0], pts[2], pts[1]]
        out.extend(pts)
    return out


def _mrr_dims(poly):
    cs = list(poly.minimum_rotated_rectangle.exterior.coords)
    e0 = (cs[1][0] - cs[0][0], cs[1][1] - cs[0][1])
    e1 = (cs[2][0] - cs[1][0], cs[2][1] - cs[1][1])
    l0, l1 = math.hypot(*e0), math.hypot(*e1)
    e = e0 if l0 >= l1 else e1
    return max(l0, l1), min(l0, l1), math.degrees(math.atan2(e[1], e[0])) % 180.0


def _thick_fix(ext, gl=1.0):
    t = 2.0 * ext.area / max(ext.length, 1e-6)
    if t >= LM_MIN_THICK or gl <= 0.0:
        return ext
    g = _clean_poly(ext.buffer((LM_MIN_THICK - t) * 0.5 * gl, join_style="mitre").simplify(0.2))
    return Polygon(g.exterior) if g is not None else ext


def _church_rel(el):
    t = el.get("tags", {})
    name = el.get("name", "").lower()
    if "orthodox" in t.get("denomination", "").lower() or any(s in name for s in ("prawosław", "cerkiew", "cerkwi")):
        return "orthodox"
    return "other"


def _tower_spot(poly, p, side):
    for sd in (side, side * 0.75, 3.0):
        inner = poly.buffer(-sd * 0.5, join_style="mitre")
        if not inner.is_empty:
            q = Point(p)
            if not inner.contains(q):
                q = nearest_points(inner, q)[0]
            return q.x, q.y, sd
    return None


def plan_landmarks(path, lots, mapper, play, lod1, blockers=(), avoid=None, skip=()):
    if not path or not os.path.exists(path):
        return [], []
    with open(path, encoding="utf-8") as f:
        cands = sorted(json.load(f)["elements"], key=lambda e: -e["score"])
    prepare(lots)
    prepare(play)
    for b_ in blockers:
        prepare(b_)
    occ = Occupancy()
    ks = [round(0.9 ** i, 4) for i in range(40) if 0.9 ** i >= LM_KMIN - 1e-9]
    plots, meta = [], []
    placed, skipped, outside = {}, {}, 0
    grown_n, towers_n = 0, 0
    lvl_log = []
    for el in cands:
        if el["osm"] in skip:
            continue
        kind = el["kind"]
        rp = [to_real(la, lo) for la, lo in el["ring"]]
        rpoly = _clean_poly(Polygon(rp))
        if rpoly is None or rpoly.area < 50.0:
            continue
        rc = rpoly.centroid
        gx, gz = mapper.pt(rc.x, rc.y)
        if not play.contains(Point(gx, gz)):
            outside += 1
            continue
        w = mapper.warp.apply(np.array(list(rpoly.exterior.coords)[:-1]))
        wpoly = _clean_poly(Polygon(w))
        if wpoly is None or wpoly.area < 1e-6:
            continue
        wc = wpoly.centroid
        f = math.sqrt(rpoly.area / wpoly.area)
        base = np.array([((x - wc.x) * f, (z - wc.y) * f) for x, z in w])
        xs = np.arange(gx - 60.0, gx + 60.01, 4.0)
        zs = np.arange(gz - 60.0, gz + 60.01, 4.0)
        px, pz = np.meshgrid(xs, zs)
        px, pz = px.ravel(), pz.ravel()
        d = np.hypot(px - gx, pz - gz)
        order = np.argsort(d)
        in_lots = shapely.contains_xy(lots, px, pz)
        found = None
        tiny = False
        gl = 1.0
        avoid_k = avoid
        if avoid is not None:
            own = Polygon(base + np.array([wc.x, wc.y])).buffer(3.0, quad_segs=2)
            if own.intersects(avoid):
                avoid_k = avoid.difference(own)
        fore = LM_FORECOURT
        for gl, rad, fore in LM_LEVELS:
            centres = [(gx, gz)] + [(float(px[i]), float(pz[i])) for i in order if in_lots[i] and d[i] <= rad]

            def shaped(k, cx, cz, gl):
                raw = _clean_poly(Polygon(base * k + np.array([cx, cz])))
                if raw is None:
                    return None
                raw = Polygon(raw.exterior)
                if raw.area < LM_MIN_AREA:
                    return False
                return raw, _thick_fix(raw, gl)

            for cx, cz in centres:
                for k in ks:
                    sh = shaped(k, cx, cz, gl)
                    if sh is False:
                        tiny = True
                        break
                    if sh is None:
                        continue
                    poly = sh[1]
                    if (lots.contains(poly.buffer(LM_FIT, join_style="mitre")) and occ.free(poly, fore)
                            and (avoid_k is None or not avoid_k.intersects(poly))):
                        found = (poly, k, cx, cz, sh[0])
                        break
                if found:
                    break
            if not found and blockers:
                open_c = [(gx, gz)] + [(float(px[i]), float(pz[i])) for i in order[1:] if d[i] <= rad]
                for cx, cz in open_c:
                    for k in ks:
                        sh = shaped(k, cx, cz, gl)
                        if sh is False:
                            tiny = True
                            break
                        if sh is None:
                            continue
                        poly = sh[1]
                        g = poly.buffer(LM_FIT + SIDEWALK, join_style="mitre")
                        if (play.contains(g) and not any(b_.intersects(g) for b_ in blockers) and occ.free(poly, fore)
                                and (avoid_k is None or not avoid_k.intersects(poly))):
                            found = (poly, k, cx, cz, sh[0])
                            break
                    if found:
                        break
            if found:
                break
        if not found:
            if tiny:
                why = "tiny"
            else:
                why = "no fit" if (len(centres) > 1 or lots.contains(Point(gx, gz))) else "not in lots"
            skipped.setdefault(kind, []).append("%s (%s)" % (el.get("name") or el["osm"], why))
            continue
        poly = _clean_poly(found[0].simplify(0.3))
        if poly is None or len(poly.exterior.coords) < 5:
            poly = found[0].minimum_rotated_rectangle
        poly = orient(Polygon(poly.exterior), 1.0)
        occ.add(poly)
        grown = found[0].area > found[4].area * 1.02
        grown_n += grown
        glv = gl
        if glv < 1.0 or rad > 30.0 or fore < LM_FORECOURT:
            lvl_log.append("%s (growth %.1f, radius %d, forecourt %.1f)" % (el.get("name") or el["osm"], glv, rad, fore))
        ring = [(r2(x), r2(z)) for x, z in list(poly.exterior.coords)[:-1]]
        garea = poly.area
        hmed = lod1.median_in(rpoly) if lod1 is not None else None
        top = lod1.top_in(rpoly) if lod1 is not None else None
        h = hmed if hmed is not None else LM_DEFAULT_H.get(kind, 12.0)
        h = max(LM_H_CLAMP[0], min(LM_H_CLAMP[1], h))
        h = min(h, max(8.0, 1.7 * math.sqrt(garea)))
        hx, tw = None, None
        if top is not None and kind in LM_TOWER_KINDS and top[0] > LM_TOWER_RATIO * h:
            side = max(3.5, min(8.0, 0.32 * math.sqrt(garea)))
            tp = mapper.warp.apply(np.array([[top[1], top[2]]]))[0]
            tx = (tp[0] - wc.x) * f * found[1] + found[2]
            tz = (tp[1] - wc.y) * f * found[1] + found[3]
            spot = _tower_spot(poly, (tx, tz), side)
            if spot is not None:
                hx = r2(max(LM_H_CLAMP[0], min(LM_H_CLAMP[1], top[0])))
                tw = [r2(spot[0]), r2(spot[1]), r2(spot[2])]
                towers_n += 1
        lid = el["osm"]
        wl, wd, _ = _mrr_dims(rpoly)
        _, _, rot = _mrr_dims(poly)
        pc = poly.centroid
        rel = _church_rel(el) if kind == "church" else None
        plot = {"ring": ring, "tris": _tri_list(poly), "h": r2(h), "k": "landmark", "c": (pc.x, pc.y), "lm": lid,
                "lk": kind, "m": True}
        if rel:
            plot["rel"] = rel
        if hx is not None:
            plot["hx"] = hx
            plot["tw"] = tw
        plots.append(plot)
        m = {"id": lid, "osm": lid, "name": el.get("name", ""), "kind": kind, "wikidata": el.get("wikidata", ""),
             "game_center": [r2(pc.x), r2(pc.y)], "rot_deg": r2(rot), "k": found[1],
             "real_size": [r2(wl), r2(wd)], "game_ring": [[x, z] for x, z in ring], "real_height": r2(h),
             "game_area": r2(garea), "thickness": r2(2.0 * garea / max(poly.length, 1e-6)), "grown": glv}
        if rel:
            m["rel"] = rel
        if hx is not None:
            m["hx"] = hx
            m["tw"] = tw
        meta.append(m)
        placed[kind] = placed.get(kind, 0) + 1
    print("landmarks placed", sum(placed.values()), placed, "outside play", outside, flush=True)
    print("landmarks thickened", grown_n, "towers", towers_n, flush=True)
    print("landmarks with reduced growth", lvl_log, flush=True)
    print("landmarks skipped", sum(len(v) for v in skipped.values()), {k: len(v) for k, v in skipped.items()}, flush=True)
    for kind, names in skipped.items():
        print("  skipped", kind, names[:40], flush=True)
    return plots, meta


def chord_frame(g, L, t, ww):
    pa = g.interpolate(t)
    pb = g.interpolate(min(L, t + ww))
    cl = math.hypot(pb.x - pa.x, pb.y - pa.y)
    if cl < 0.6 * ww:
        p1 = g.interpolate(min(L, t + 1.0))
        ang = math.atan2(p1.y - pa.y, p1.x - pa.x)
        return pa.x, pa.y, pa.x + math.cos(ang) * ww, pa.y + math.sin(ang) * ww, ang, ww
    return pa.x, pa.y, pb.x, pb.y, math.atan2(pb.y - pa.y, pb.x - pa.x), cl


def tangent_frame(g, L, t, ww):
    cl = chord_frame(g, L, t, ww)[5]
    tm = min(L, t + ww * 0.5)
    pm = g.interpolate(tm)
    p0 = g.interpolate(max(0.0, tm - 2.5))
    p1 = g.interpolate(min(L, tm + 2.5))
    if math.hypot(p1.x - p0.x, p1.y - p0.y) < 0.5:
        ang = chord_frame(g, L, t, ww)[4]
    else:
        ang = math.atan2(p1.y - p0.y, p1.x - p0.x)
    return pm.x - math.cos(ang) * cl * 0.5, pm.y - math.sin(ang) * cl * 0.5, ang, cl, tm, pm.x, pm.y


def gen_buildings(lots, edges, zone_fn, hints, land, rng, jr, lod1=None, reserved=(), cityfill=False, game_centers=(), walks=None):
    t_start = time.time()
    lot_list = as_polys(lots)
    lot_tree = STRtree(lot_list)
    for lp in lot_list:
        prepare(lp)
    prepare(lots)
    occ = Occupancy()
    for rp_ in reserved:
        occ.add(Polygon(rp_).buffer(LM_FORECOURT, join_style="mitre"))
    out = []
    meas = [False]
    ind = land["industrial"]
    com = land["commercial"]
    prepare(ind)
    prepare(com)

    def pick_kind(x, z):
        cf, kind_zone = zone_fn(x, z)
        if ind.contains(Point(x, z)):
            return "hall", cf
        hk, lv = hints.near(x, z, 10.0)
        if com.contains(Point(x, z)) and hk not in ("blok", "kamienica"):
            return "shop", cf
        if cf > 0.55:
            return ("kamienica" if hk != "blok" or rng.random() < 0.5 else "blok"), cf
        if hk:
            if hk == "kamienica" and cf < 0.15:
                return "house", cf
            return hk, cf
        lk = lod1.kind_near(x, z, 10.0) if lod1 is not None else None
        if lk:
            return ("farm" if lk == "house" and kind_zone == "rural" else lk), cf
        if kind_zone == "rural":
            return "farm", cf
        return ("house" if cf < 0.25 else "blok"), cf

    def height(kind, cf, x, z):
        meas[0] = False
        if lod1 is not None:
            m = lod1.height_near(x, z, 8.0, kind not in ("house", "farm"))
            if m is not None:
                meas[0] = True
                clo, chi = HEIGHT_CLAMP[kind]
                return max(clo, min(chi, m))
        lo, hi = TEMPLATES[kind]["h"]
        _, lv = hints.near(x, z, 8.0)
        if lv and kind in ("blok", "kamienica"):
            return max(lo * 0.8, min(lv * 2.9 + 1.0, 45.0))
        if kind == "kamienica":
            return rng.uniform(lo, hi) * (0.85 + cf * 0.3)
        return rng.uniform(lo, hi)

    def town_core(x, z):
        for gx, gz, rg, ck in game_centers:
            if ck == "town" and math.hypot(x - gx, z - gz) < 0.6 * rg:
                return True
        return False

    def core_kind(kind, x, z):
        if kind == "blok" and town_core(x, z):
            hk_, _ = hints.near(x, z, 10.0)
            lk_ = lod1.kind_near(x, z, 10.0) if lod1 is not None else None
            if hk_ != "blok" and lk_ != "blok":
                return "house"
        return kind

    def place(poly, kind, h, margin=None, tag=None):
        if not lots.contains(poly):
            return False
        if margin is None:
            margin = 0.0 if kind == "kamienica" else 1.2
        if not occ.free(poly, margin):
            return False
        occ.add(poly)
        ring = list(poly.exterior.coords)[:-1]
        area = 0.0
        for i in range(4):
            j = (i + 1) % 4
            area += ring[i][0] * ring[j][1] - ring[j][0] * ring[i][1]
        if area < 0:
            ring = list(reversed(ring))
        out.append({"ring": ring, "tris": [ring[0], ring[1], ring[2], ring[0], ring[2], ring[3]],
                    "h": h, "k": kind, "c": (poly.centroid.x, poly.centroid.y), "m": meas[0]})
        if tag:
            out[-1].update(tag)
        return True

    def ray_span(ox, oz, nx, nz, hw, polys, ptree):
        ray = LineString([(ox, oz), (ox + nx * (hw + 60.0), oz + nz * (hw + 60.0))])
        best = None
        for li in ptree.query(ray):
            inter = ray.intersection(polys[li])
            if inter.is_empty:
                continue
            for part in getattr(inter, "geoms", [inter]):
                if part.is_empty or part.geom_type != "LineString":
                    continue
                c0, c1 = part.coords[0], part.coords[-1]
                d0 = math.hypot(c0[0] - ox, c0[1] - oz)
                d1 = math.hypot(c1[0] - ox, c1[1] - oz)
                a, b = min(d0, d1), max(d0, d1)
                if a >= hw - 0.05 and (best is None or a < best[0]):
                    best = (a, b)
        return best

    order = sorted(range(len(edges)), key=lambda i: -edges[i]["w"])
    for ei in order:
        e = edges[ei]
        g = LineString(e["pts"])
        L = g.length
        if L < 8.0:
            continue
        hw = e["w"] * 0.5
        if not lots.intersects(g.buffer(hw + SIDEWALK + 3.0)):
            continue
        near_polys = [lot_list[i] for i in lot_tree.query(g.buffer(hw + 62.0))]
        near_tree = STRtree(near_polys)
        t_lo = jr[e["a"]] + 1.0
        t_hi = L - jr[e["b"]] - 1.0
        for side in (-1, 1):
            samples = []
            s_ = t_lo
            while s_ < t_hi:
                q0 = g.interpolate(max(0.0, s_ - 0.5))
                q1 = g.interpolate(min(L, s_ + 0.5))
                qa = math.atan2(q1.y - q0.y, q1.x - q0.x)
                qm = g.interpolate(s_)
                sp = ray_span(qm.x, qm.y, -math.sin(qa) * side, math.cos(qa) * side, hw, near_polys, near_tree)
                if sp is not None and sp[0] <= hw + SIDEWALK + BAY_DEPTH + 6.0:
                    samples.append(sp[0])
                s_ += 4.0
            if not samples:
                continue
            line = float(np.percentile(samples, 80))
            t = t_lo
            while t < t_hi:
                p0 = g.interpolate(t)
                p1 = g.interpolate(min(L, t + 1.0))
                ang0 = math.atan2(p1.y - p0.y, p1.x - p0.x)
                nx0, nz0 = -math.sin(ang0) * side, math.cos(ang0) * side
                kx, kz = p0.x + nx0 * (hw + 8.0), p0.y + nz0 * (hw + 8.0)
                kind, cf = pick_kind(kx, kz)
                row = False
                tp = TEMPLATES[kind]
                if cityfill:
                    kind = core_kind(kind, kx, kz)
                    tp = TEMPLATES[kind]
                    if kind == "house":
                        row = town_core(kx, kz)
                        if row:
                            tp = dict(tp, front=(8, 13), gap=(0.0, 0.3), setback=(0.2, 0.8), depth=(9, 12))
                        elif zone_fn(kx, kz)[1] == "urban":
                            tp = dict(tp, front=(8, 12), gap=(1.0, 3.0))
                w = rng.uniform(*tp["front"])
                setback = rng.uniform(*tp["setback"])
                depth = rng.uniform(*tp["depth"])
                placed = False
                for shrink in (1.0, 0.75, 0.55):
                    ww = w * shrink
                    if ww < 6.0:
                        break
                    ax, az, bx, bz, ang, cl = chord_frame(g, L, t, ww)
                    m0 = g.interpolate(max(0.0, t + ww * 0.5 - 0.5))
                    m1 = g.interpolate(min(L, t + ww * 0.5 + 0.5))
                    tang = math.atan2(m1.y - m0.y, m1.x - m0.x)
                    dev = abs((ang - tang + math.pi) % (2.0 * math.pi) - math.pi)
                    if dev > math.radians(12.0 if kind == "kamienica" else 20.0):
                        continue
                    nx, nz = -math.sin(ang) * side, math.cos(ang) * side
                    front, back, found = 0.0, 1e9, True
                    for f in (0.0, 0.5, 1.0):
                        sp = ray_span(ax + (bx - ax) * f, az + (bz - az) * f, nx, nz, hw, near_polys, near_tree)
                        if sp is None:
                            found = False
                            break
                        front = max(front, sp[0])
                        back = min(back, sp[1])
                    if not found or front > hw + SIDEWALK + BAY_DEPTH + 6.0:
                        continue
                    if front > line + 1.5 and kind == "kamienica":
                        continue
                    front = max(line, front)
                    d = min(depth, back - front - setback - 0.3)
                    if d < 6.0:
                        continue
                    off = front + setback + d * 0.5
                    cx, cz = (ax + bx) * 0.5 + nx * off, (az + bz) * 0.5 + nz * off
                    if place(rect(cx, cz, cl, d, ang), kind, height(kind, cf, cx, cz), 0.0 if row else None, {"row": True} if row else None):
                        t += ww + rng.uniform(*tp["gap"])
                        placed = True
                        break
                if not placed:
                    t += 1.0 if kind == "kamienica" else 2.0
    ed_lines = [(LineString(e["pts"]), e["w"]) for e in edges if not e.get("rb")]
    ed_tree = STRtree([ln_ for ln_, _ in ed_lines]) if ed_lines else None
    for lot in as_polys(lots):
        if lot.area < (350 if cityfill else 900) or ed_tree is None:
            continue
        mrr = lot.minimum_rotated_rectangle
        cs = list(mrr.exterior.coords)
        ang = max(((math.hypot(cs[i + 1][0] - cs[i][0], cs[i + 1][1] - cs[i][1]),
                    math.atan2(cs[i + 1][1] - cs[i][1], cs[i + 1][0] - cs[i][0])) for i in range(4)))[1]
        c, s = math.cos(ang), math.sin(ang)
        cx0, cz0 = lot.centroid.x, lot.centroid.y
        minx, minz, maxx, maxz = lot.bounds
        rad = math.hypot(maxx - minx, maxz - minz) * 0.5
        kind0, _ = pick_kind(cx0, cz0)
        dense = False
        if cityfill:
            kind0 = core_kind(kind0, cx0, cz0)
            dense = kind0 == "house" and zone_fn(cx0, cz0)[1] == "urban"
        step_u, step_v = (34.0, 30.0) if kind0 == "blok" else (16.0, 15.0) if kind0 in ("house", "farm") else (30.0, 28.0)
        if cityfill and kind0 in ("blok", "shop", "hall"):
            step_u, step_v = step_u * 0.75, step_v * 0.75
        if dense:
            step_u, step_v = 10.0, 10.0
        u = -rad
        while u < rad:
            v = -rad
            while v < rad:
                x = cx0 + c * u - s * v + rng.uniform(-2, 2)
                z = cz0 + s * u + c * v + rng.uniform(-2, 2)
                if lot.contains(Point(x, z)):
                    kind, cf = pick_kind(x, z)
                    if kind == "kamienica":
                        kind = "blok"
                    if cityfill:
                        kind = core_kind(kind, x, z)
                    pt = Point(x, z)
                    ln_, wd_ = ed_lines[int(ed_tree.query_nearest(pt)[0])]
                    dist = ln_.distance(pt)
                    tp = TEMPLATES[kind]
                    if dist - wd_ * 0.5 > 30.0:
                        v += step_v
                        continue
                    if rng.random() < (0.85 if kind != "farm" else 0.35) or (dense and kind == "house" and rng.random() < 0.7):
                        tt = ln_.project(pt)
                        q0 = ln_.interpolate(max(0.0, tt - 1.0))
                        q1 = ln_.interpolate(min(ln_.length, tt + 1.0))
                        ang_road = math.atan2(q1.y - q0.y, q1.x - q0.x)
                        w = rng.uniform(*tp["front"])
                        d = rng.uniform(*tp["depth"])
                        place(rect(x, z, w, d, ang_road), kind, height(kind, cf, x, z))
                v += step_v
            u += step_u
    if cityfill and ed_tree is not None:
        fill_gaps(out, lot_list, ed_lines, ed_tree, zone_fn, reserved, walks, rng, place, meas, pick_kind, core_kind, height)
    if cityfill and ed_tree is not None and out:
        add_sheds(out, lot_list, ed_lines, ed_tree, zone_fn, reserved, rng, place, meas)
    print("gen_buildings seconds", round(time.time() - t_start, 1), "buildings", len(out), flush=True)
    return out


def fill_gaps(out, lot_list, ed_lines, ed_tree, zone_fn, reserved, walks, rng, place, meas, pick_kind, core_kind, height):
    ban = [Polygon(r_).buffer(6.0, join_style="mitre") for r_ in reserved]
    if walks is not None and not walks.is_empty:
        ban.append(walks.buffer(1.5, quad_segs=2))
    ban = unary_union(ban) if ban else Polygon()
    prepare(ban)
    ctree = STRtree([Point(b["c"]) for b in out]) if out else None
    for lot in lot_list:
        if lot.area < 150.0 or zone_fn(lot.centroid.x, lot.centroid.y)[1] != "urban":
            continue
        mine = [out[i] for i in ctree.query(lot).tolist() if lot.contains(Point(out[i]["c"]))] if ctree is not None else []
        built = sum(Polygon(b["ring"]).area for b in mine)
        cap = 0.6 * lot.area
        free = lot.buffer(-0.5, join_style="mitre").difference(ban)
        if mine:
            free = free.difference(unary_union([Polygon(b["ring"]).buffer(0.8, join_style="mitre") for b in mine]))
        cand = []
        for fp in as_polys(free.buffer(-2.0, join_style="mitre")):
            if fp.area < 16.0:
                continue
            minx, minz, maxx, maxz = fp.bounds
            gx = minx + 2.0
            while gx < maxx:
                gz = minz + 2.0
                while gz < maxz:
                    x, z = gx + rng.uniform(-0.8, 0.8), gz + rng.uniform(-0.8, 0.8)
                    pt = Point(x, z)
                    if fp.contains(pt):
                        ln_, wd_ = ed_lines[int(ed_tree.query_nearest(pt)[0])]
                        dc = ln_.distance(pt) - wd_ * 0.5
                        if dc <= 25.0:
                            cand.append((dc + rng.uniform(0.0, 1.5), x, z, ln_))
                    gz += 4.5
                gx += 4.5
        cand.sort(key=lambda q: q[0])
        for _, x, z, ln_ in cand:
            if built >= cap:
                break
            kind, cf = pick_kind(x, z)
            if kind == "kamienica":
                kind = "blok"
            kind = core_kind(kind, x, z)
            tp = TEMPLATES[kind]
            tt = ln_.project(Point(x, z))
            q0 = ln_.interpolate(max(0.0, tt - 1.0))
            q1 = ln_.interpolate(min(ln_.length, tt + 1.0))
            ang = math.atan2(q1.y - q0.y, q1.x - q0.x)
            w = rng.uniform(*tp["front"])
            d = rng.uniform(*tp["depth"])
            done = False
            for sc in (1.0, 0.8, 0.65, 0.55):
                if min(w, d) * sc < (10.0 if kind == "hall" else 5.0):
                    break
                for rot in (0.0, math.pi * 0.5):
                    poly = rect(x, z, w * sc, d * sc, ang + rot)
                    if ban.intersects(poly):
                        continue
                    meas[0] = False
                    if place(poly, kind, height(kind, cf, x, z), 0.7, {"fill": True}):
                        built += poly.area
                        done = True
                        break
                if done:
                    break


def add_sheds(out, lot_list, ed_lines, ed_tree, zone_fn, reserved, rng, place, meas):
    res_polys = [Polygon(r_) for r_ in reserved]
    res_tree = STRtree(res_polys) if reserved else None
    ctree = STRtree([Point(b["c"]) for b in out])
    for lot in lot_list:
        if lot.area < 300:
            continue
        mine = [out[i] for i in ctree.query(lot).tolist() if lot.contains(Point(out[i]["c"]))]
        if not any(b["k"] in ("house", "farm") for b in mine):
            continue
        blocked = []
        near = []
        if res_tree is not None:
            for ri in res_tree.query(lot).tolist():
                blocked.append(res_polys[ri].buffer(6.0, join_style="mitre"))
        for b in mine:
            bp = Polygon(b["ring"])
            if b["k"] not in ("house", "farm", "barn"):
                blocked.append(bp.buffer(6.0, join_style="mitre"))
                continue
            blocked.append(bp.buffer(1.5, join_style="mitre"))
            if b["k"] == "barn":
                continue
            near.append(bp.buffer(20.0, quad_segs=3))
            ln_, _ = ed_lines[int(ed_tree.query_nearest(bp.centroid)[0])]
            q = ln_.interpolate(ln_.project(bp.centroid))
            dx, dz = q.x - bp.centroid.x, q.y - bp.centroid.y
            dl = math.hypot(dx, dz)
            if dl < 0.1:
                continue
            front = unary_union([bp, translate(bp, dx, dz)]).convex_hull
            blocked.append(front.buffer(3.0, join_style="mitre"))
        free = lot.buffer(-2.0, join_style="mitre").intersection(unary_union(near)).difference(unary_union(blocked))
        for fp in as_polys(free):
            if fp.area < 50.0 or zone_fn(fp.centroid.x, fp.centroid.y)[1] != "urban":
                continue
            n = int(fp.area / rng.uniform(150.0, 250.0) + 0.5)
            minx, minz, maxx, maxz = fp.bounds
            tries = 0
            while n > 0 and tries < 40:
                tries += 1
                x, z = rng.uniform(minx, maxx), rng.uniform(minz, maxz)
                pt = Point(x, z)
                if not fp.contains(pt):
                    continue
                ln_, _ = ed_lines[int(ed_tree.query_nearest(pt)[0])]
                tt = ln_.project(pt)
                q0 = ln_.interpolate(max(0.0, tt - 1.0))
                q1 = ln_.interpolate(min(ln_.length, tt + 1.0))
                ang = math.atan2(q1.y - q0.y, q1.x - q0.x)
                poly = rect(x, z, rng.uniform(3.5, 6.0), rng.uniform(4.5, 7.0), ang)
                if not fp.contains(poly):
                    continue
                meas[0] = False
                if place(poly, "barn", rng.uniform(3.0, 4.0), None, {"shed": True}):
                    n -= 1


VILLAGE_CLASSES = ("primary", "secondary", "tertiary", "unclassified", "residential")


def building_dict(poly, kind, h, village=False):
    ring = list(poly.exterior.coords)[:-1]
    area = 0.0
    for i in range(4):
        j = (i + 1) % 4
        area += ring[i][0] * ring[j][1] - ring[j][0] * ring[i][1]
    if area < 0:
        ring = list(reversed(ring))
    out = {"ring": ring, "tris": [ring[0], ring[1], ring[2], ring[0], ring[2], ring[3]],
           "h": h, "k": kind, "c": (poly.centroid.x, poly.centroid.y), "m": False}
    if village:
        out["v"] = True
    return out


def gen_villages(lod1, edges, jr, roads_union, urban, water, rail_union, islands_g, play, buildings, city_zones, rng,
                 plot_model=None, pin_zone=None):
    reasons = {}

    def reject(why):
        reasons[why] = reasons.get(why, 0) + 1

    elig = [i for i, e in enumerate(edges) if not e.get("rb") and e["cls"] in VILLAGE_CLASSES]
    if lod1 is None or not elig:
        print("villages skipped", flush=True)
        return [], Polygon(), [], [], [], []
    prepare(play)
    urban12 = urban.buffer(12.0, quad_segs=2)
    prepare(urban12)
    keep = (lod1.area >= 25.0) & shapely.contains_xy(play, lod1.gx, lod1.gz) & ~shapely.contains_xy(urban12, lod1.gx, lod1.gz)
    del urban12
    pts = shapely.points(lod1.gx[keep], lod1.gz[keep])
    lines = np.array([LineString(edges[i]["pts"]) for i in elig], dtype=object)
    ltree = STRtree(lines)
    groups = {}
    if len(pts):
        qi, dist = ltree.query_nearest(pts, max_distance=14.0, return_distance=True, all_matches=False)
        if qi.shape[1]:
            pi, li = qi[0], qi[1]
            seg = lines[li]
            lens = shapely.length(seg)
            tt = shapely.line_locate_point(seg, pts[pi])
            proj = shapely.get_coordinates(shapely.line_interpolate_point(seg, tt)).reshape(-1, 2)
            qa = shapely.get_coordinates(shapely.line_interpolate_point(seg, np.maximum(tt - 0.5, 0.0))).reshape(-1, 2)
            qb = shapely.get_coordinates(shapely.line_interpolate_point(seg, np.minimum(tt + 0.5, lens))).reshape(-1, 2)
            pc = shapely.get_coordinates(pts[pi]).reshape(-1, 2)
            cross = (qb[:, 0] - qa[:, 0]) * (pc[:, 1] - proj[:, 1]) - (qb[:, 1] - qa[:, 1]) * (pc[:, 0] - proj[:, 0])
            sd = np.where(cross >= 0, 1, -1)
            for k_ in np.unique(li):
                for s_ in (-1, 1):
                    sel = (li == k_) & (sd == s_)
                    if sel.sum() >= 6:
                        groups[(int(k_), s_)] = np.sort(tt[sel])
    print("village points", len(pts), "assigned groups", len(groups), flush=True)

    roads_b = roads_union.buffer(0.8, quad_segs=2)
    prepare(roads_b)
    play_in = play.buffer(-4.0)
    prepare(play_in)
    lm_rings = [Polygon(b["ring"]) for b in buildings if b["k"] == "landmark"]
    blockers = [("urban", urban.buffer(6.0, quad_segs=2)), ("water", water),
                ("rail", rail_union.buffer(3.0, quad_segs=2) if not rail_union.is_empty else rail_union),
                ("island", islands_g),
                ("landmark", unary_union(lm_rings).buffer(4.0, join_style="mitre") if lm_rings else Polygon())]
    blockers = [(n_, g_) for n_, g_ in blockers if not g_.is_empty]
    for _, g_ in blockers:
        prepare(g_)
    occ_b = Occupancy()
    for b in buildings:
        occ_b.add(Polygon(b["ring"]))
    occ_v = Occupancy()

    vb, vprops, vtrees, plots, vinfo = [], [], [], [], []
    vyard = []
    nfarm = nhome = 0
    for k, ei in enumerate(elig):
        e = edges[ei]
        g = lines[k]
        L = g.length
        hw = e["w"] * 0.5
        t_end = L - jr[e["b"]] - 6.0
        for side in (-1, 1):
            ts = groups.get((k, side))
            if ts is None:
                continue
            t = jr[e["a"]] + 6.0
            while t < t_end:
                c0 = t + 8.75
                n0 = int(np.searchsorted(ts, c0 + 12.0) - np.searchsorted(ts, c0 - 12.0))
                if n0 < 6:
                    t += 2.0
                    continue
                pm = g.interpolate(min(L, c0))
                in_city = any(math.hypot(pm.x - cx_, pm.y - cz_) < r_ for cx_, cz_, r_ in city_zones)
                home = rng.random() < (0.6 if (in_city or n0 >= 45) else 0.15)
                if home:
                    W, D = rng.uniform(11.0, 14.0), rng.uniform(16.0, 22.0)
                else:
                    W, D = rng.uniform(15.0, 20.0), rng.uniform(24.0, 30.0)
                if t + W > L - jr[e["b"]] - 2.0:
                    break
                cnt = int(np.searchsorted(ts, t + W * 0.5 + 12.0) - np.searchsorted(ts, t + W * 0.5 - 12.0))
                if cnt < 6:
                    t += 2.0
                    continue
                ax, az, ang, cl, tm_, pmx, pmz = tangent_frame(g, L, t, W)
                ux, uz = math.cos(ang), math.sin(ang)
                nx, nz = -uz * side, ux * side

                def P(u, v, f0):
                    return ax + ux * u + nx * (f0 + v), az + uz * u + nz * (f0 + v)

                plot = None
                f0 = hw + 3.2
                for att in range(4):
                    f0 = hw + 3.2 + 2.0 * att
                    cand = Polygon([P(0, 0, f0), P(cl, 0, f0), P(cl, D, f0), P(0, D, f0)])
                    if not roads_b.intersects(cand):
                        plot = cand
                        break
                if plot is None:
                    reject("road")
                    t += 2.0
                    continue
                why = None
                if not play_in.contains(plot):
                    why = "play"
                else:
                    for n_, g_ in blockers:
                        if g_.intersects(plot):
                            why = n_
                            break
                    if why is None and not occ_b.free(plot, 2.0):
                        why = "building"
                    if why is None and not occ_v.free(plot, 1.0):
                        why = "plot"
                if why is not None:
                    reject(why)
                    t += 2.0
                    continue

                inner = plot.buffer(-0.5, join_style="mitre")
                occ_l = Occupancy()
                local = []
                polys = []

                def put(uc, vc, du, dv, kind, h):
                    cx, cz = P(uc, vc, f0)
                    poly = rect(cx, cz, du, dv, ang)
                    if not inner.contains(poly) or not occ_l.free(poly, 1.0):
                        return None
                    occ_l.add(poly)
                    polys.append(poly)
                    local.append((uc - du * 0.5, uc + du * 0.5, vc - dv * 0.5, vc + dv * 0.5))
                    return building_dict(poly, kind, h, True)

                made = []
                drive_u = cl * 0.5
                woodpile = None
                if home:
                    hwd = min(rng.uniform(8.0, 10.5), cl - 2.0)
                    hdp = rng.uniform(8.0, 10.0)
                    huc = min(max(cl * 0.5 + rng.uniform(-1.5, 1.5), 1.0 + hwd * 0.5), cl - 1.0 - hwd * 0.5)
                    hb = put(huc, rng.uniform(4.0, 6.0) + hdp * 0.5, hwd, hdp, "house", rng.uniform(6.5, 9.0))
                    if hb is None:
                        reject("house")
                        t += 2.0
                        continue
                    made.append(hb)
                    if rng.random() < 0.5:
                        sw, sdp = rng.uniform(3.5, 4.5), rng.uniform(4.5, 6.0)
                        su = 1.0 + sw * 0.5 if rng.random() < 0.5 else cl - 1.0 - sw * 0.5
                        sb = put(su, D - 1.0 - sdp * 0.5, sw, sdp, "barn", rng.uniform(3.0, 4.0))
                        if sb is not None:
                            made.append(sb)
                else:
                    m = rng.choice((-1, 1))
                    hwd = min(rng.uniform(6.5, 8.0), cl - 3.0)
                    hdp = rng.uniform(9.0, 11.0)
                    hv0 = rng.uniform(3.0, 5.0)
                    h_u0 = 1.5 if m == 1 else cl - 1.5 - hwd
                    hb = put(h_u0 + hwd * 0.5, hv0 + hdp * 0.5, hwd, hdp, "house", rng.uniform(6.0, 7.5))
                    if hb is None:
                        reject("house")
                        t += 2.0
                        continue
                    made.append(hb)
                    out_box = None
                    if rng.random() < 0.75:
                        ow, od, ov = rng.uniform(5.0, 6.5), rng.uniform(10.0, 14.0), rng.uniform(6.0, 10.0)
                        gap = cl - 3.0 - hwd - 1.0
                        if gap >= 4.0:
                            ow = min(ow, gap)
                            o_u0 = cl - 1.5 - ow if m == 1 else 1.5
                            ob = put(o_u0 + ow * 0.5, ov + od * 0.5, ow, od, "barn", rng.uniform(4.5, 6.0))
                            if ob is not None:
                                made.append(ob)
                                out_box = (o_u0, o_u0 + ow, ov, ov + od)
                                inner_u = o_u0 - 2.4 if m == 1 else o_u0 + ow + 2.4
                                woodpile = (inner_u, ov + od * rng.uniform(0.25, 0.75), "v")
                                drive_u = ((h_u0 + hwd) + o_u0) * 0.5 if m == 1 else ((o_u0 + ow) + h_u0) * 0.5
                    if out_box is None:
                        drive_u = ((h_u0 + hwd) + (cl - 1.5)) * 0.5 if m == 1 else (1.5 + h_u0) * 0.5
                    if rng.random() < 0.85:
                        bd = rng.uniform(7.0, 9.0)
                        bv1 = D - 1.5
                        bv0 = bv1 - bd
                        lo, hi = 1.5, cl - 1.5
                        for bu0, bu1, bw0, bw1 in local:
                            if bw1 > bv0 - 1.0 and bw0 < bv1 + 1.0:
                                if (bu0 + bu1) * 0.5 < cl * 0.5:
                                    lo = max(lo, bu1 + 1.0)
                                else:
                                    hi = min(hi, bu0 - 1.0)
                        if hi - lo >= 6.0:
                            bb = put((lo + hi) * 0.5, bv0 + bd * 0.5, hi - lo, bd, "barn", rng.uniform(6.5, 8.5))
                            if bb is not None:
                                made.append(bb)
                                if woodpile is None:
                                    woodpile = (cl * rng.uniform(0.3, 0.7), bv0 - 2.4, "u")
                    if woodpile is not None and rng.random() >= 0.4:
                        woodpile = None
                if home:
                    nhome += 1
                else:
                    nfarm += 1
                vb.extend(made)
                for b_ in made:
                    occ_v.add(Polygon(b_["ring"]))
                occ_v.add(plot)
                plots.append(plot)
                vinfo.append((k, side, tm_, cl * 0.5, pmx, pmz))
                pcol = (int(round(pmx * 10.0)) * 73856093 ^ int(round(pmz * 10.0)) * 19349663) % 4

                v_start = len(vprops)
                fpts = [P(0.3, D - 0.3, f0), P(0.3, 0.3, f0), P(cl - 0.3, 0.3, f0), P(cl - 0.3, D - 0.3, f0)]
                gate_xy = None
                sec = _sections(LineString(fpts), 2.5)
                if sec is not None:
                    sx, sz, sy = sec
                    su_ = (sx - ax) * ux + (sz - az) * uz
                    sv_ = (sx - ax) * nx + (sz - az) * nz - f0
                    front = np.where(np.abs(sv_ - 0.3) < 0.05)[0]
                    gate = int(front[np.argmin(np.abs(su_[front] - drive_u))]) if len(front) else -1
                    front = set(front.tolist())
                    if gate >= 0:
                        gate_xy = (float(sx[gate]), float(sz[gate]))
                    for i in range(len(sx)):
                        if i == gate:
                            vprops.append([r2(float(sx[i])), r2(float(sz[i])), r2(float(sy[i])), GATE])
                        elif i in front:
                            vprops.append([r2(float(sx[i])), r2(float(sz[i])), r2(float(sy[i])), PICKET, pcol])
                        else:
                            vprops.append([r2(float(sx[i])), r2(float(sz[i])), r2(float(sy[i])), FENCE])
                avoid_v = []
                if woodpile is not None:
                    wx, wz = P(woodpile[0], woodpile[1], f0)
                    wp = Point(wx, wz)
                    if inner.contains(wp.buffer(1.0)) and all(wp.distance(p_) >= 1.2 for p_ in polys):
                        yaw = _yaw_dir(nx, nz) if woodpile[2] == "v" else _yaw_dir(ux, uz)
                        vprops.append([r2(wx), r2(wz), r2(yaw), WOODPILE])
                        avoid_v.append((wx, wz, 1.7))
                t_first = len(vtrees)
                for _ in range(rng.randint(1, 3) if home else rng.randint(2, 5)):
                    for _try in range(12):
                        tx, tz = P(rng.uniform(1.5, cl - 1.5), rng.uniform(1.5, D - 1.5), f0)
                        tp_ = Point(tx, tz)
                        if all(tp_.distance(p_) >= 2.0 for p_ in polys):
                            vtrees.append([r2(tx), r2(tz), r2(rng.uniform(1.8, 2.8)), FRUIT])
                            break
                avoid_v += [(q[0], q[1], q[2] * 0.95 + 0.3) for q in vtrees[t_first:]]
                bias_v, site_v, decor_v = None, None, []
                if plot_model is not None and not (pin_zone is not None and pin_zone.intersects(plot)):
                    tier_v, ar_v = plot_model.assign_local(hb, polys[0], plot.area)
                    prng = plot_model.rng(pmx, pmz, 2)
                    if tier_v == 0:
                        kept_v = []
                        for it_ in vprops[v_start:]:
                            if it_[3] in (FENCE, PICKET):
                                fl_, yj_ = plot_model.fence_flaw(it_[0], it_[1], 0)
                                if fl_:
                                    continue
                                if yj_:
                                    it_ = [it_[0], it_[1], r2(it_[2] + yj_)] + it_[3:]
                            kept_v.append(it_)
                        vprops[v_start:] = kept_v
                    bias_v = plot_model.bias(ar_v, tier_v, True)
                    site_v = plot_model.plan_garage(prng, plot, polys[0], polys[1:], gate_xy, (-nx, -nz), g, None, avoid_v,
                                                    tier_v, ar_v, not home)
                    if site_v is not None:
                        bias_v["block"] = site_v["block"]
                        vyard.append(site_v["item"])
                        vprops.extend([r2(gx_), r2(gz_), r2(gy_), GATE] for gx_, gz_, gy_ in site_v["gates"])
                        plot_model.add_drive(site_v["drive"], site_v.get("rec"))
                n_yard = len(vyard)
                vyard.extend(yard_items(plot, polys[0], polys[1:], gate_xy, avoid_v, (-nx, -nz), None, (pmx, pmz), VILLAGE_YARD_KINDS,
                                        2 if home else 3, bias_v))
                if bias_v is not None:
                    dav = avoid_v + [(q[0], q[1], max(GARDEN_FP[q[3]]) + 0.4) for q in vyard[n_yard:]]
                    vyard.extend(plot_model.plan_decor(prng, plot, polys[0], polys[1:], gate_xy, g, None, dav, tier_v, True,
                                                       site_v["block"] if site_v is not None else None))
                t += W + (rng.uniform(1.5, 4.0) if cnt >= 20 else rng.uniform(4.0, 10.0))
    plots_union = unary_union(plots) if plots else Polygon()
    print("villages plots", len(plots), "farm", nfarm, "home", nhome, "buildings", len(vb), flush=True)
    print("villages rejected", sum(reasons.values()), reasons, flush=True)
    vsites = village_sites(vinfo, edges, elig, lines, jr, buildings)
    return vb, plots_union, vprops, vtrees, vsites, vyard


CROSS_ENTRY_OFFSETS = (8.0, 11.0, 14.0, 18.0)
SHRINE_NODE_RADIUS = 45.0


def _village_clusters(info, gap=60.0):
    n = len(info)
    parent = list(range(n))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    pts = shapely.points([(it[4], it[5]) for it in info])
    a, b = STRtree(pts).query(pts, predicate="dwithin", distance=gap)
    for i, j in zip(a.tolist(), b.tolist()):
        ri, rj = find(i), find(j)
        if ri != rj:
            parent[ri] = rj
    groups = {}
    for i in range(n):
        groups.setdefault(find(i), []).append(i)
    return list(groups.values())


def _edge_frame(g, t):
    p0 = g.interpolate(max(0.0, t - 2.5))
    p1 = g.interpolate(min(g.length, t + 2.5))
    h = math.atan2(p1.y - p0.y, p1.x - p0.x)
    return math.cos(h), math.sin(h)


def village_sites(info, edges, elig, lines, jr, buildings):
    if len(info) < 4:
        return []
    deg = {}
    npos = {}
    for e in edges:
        for key, pt in (("a", e["pts"][0]), ("b", e["pts"][-1])):
            deg[e[key]] = deg.get(e[key], 0) + 1
            npos[e[key]] = pt
    jn = [n for n, d in deg.items() if d >= 3]
    jpts = shapely.points([npos[n] for n in jn]) if jn else None
    jtree = STRtree(jpts) if jn else None
    orth = [b["c"] for b in buildings if b.get("k") == "landmark" and b.get("rel") == "orthodox"]
    orth_tree = STRtree(shapely.points(orth)) if orth else None
    sites = []
    for grp in _village_clusters(info):
        if len(grp) < 4:
            continue
        xy = np.array([(info[i][4], info[i][5]) for i in grp])
        cx_, cz_ = xy.mean(axis=0)
        dm = np.hypot(xy[:, None, 0] - xy[None, :, 0], xy[:, None, 1] - xy[None, :, 1])
        ia, ib = np.unravel_index(int(np.argmax(dm)), dm.shape)
        is_orth = bool(orth_tree is not None and len(orth_tree.query(Point(cx_, cz_), predicate="dwithin", distance=300.0)))
        entries = []
        for me, other in ((ia, ib), (ib, ia)):
            k, side, tm, hl, px, pz = info[grp[me]]
            g = lines[k]
            e = edges[elig[k]]
            hw = e["w"] * 0.5
            ux, uz = _edge_frame(g, tm)
            ahead = (xy[other, 0] - px) * ux + (xy[other, 1] - pz) * uz > 0.0
            sgn = -1.0 if ahead else 1.0
            cands = []
            for off in CROSS_ENTRY_OFFSETS:
                t = tm + sgn * (hl + off)
                if t < 1.0 or t > g.length - 1.0:
                    continue
                if jtree is not None and len(jtree.query(g.interpolate(t), predicate="dwithin", distance=15.0)):
                    continue
                ux2, uz2 = _edge_frame(g, t)
                pt = g.interpolate(t)
                for sd in (-side, side):
                    nx, nz = -uz2 * sd, ux2 * sd
                    qx, qz = pt.x + nx * (hw + 2.0), pt.y + nz * (hw + 2.0)
                    cands.append((r2(qx), r2(qz), r2(_yaw_face(-nx, -nz))))
            entries.append(cands)
        shrine = []
        if jtree is not None:
            cen_pt = Point(cx_, cz_)
            hits = jtree.query(shapely.multipoints(shapely.points(xy)).buffer(SHRINE_NODE_RADIUS))
            near_nodes = sorted(set(int(h_) for h_ in hits.tolist()), key=lambda h_: jpts[h_].distance(cen_pt))
            arms_by = {}
            for e in edges:
                if e.get("rb"):
                    continue
                g_ = LineString(e["pts"])
                for key, tt in (("a", 0.0), ("b", g_.length)):
                    arms_by.setdefault(e[key], []).append((g_, tt, e["w"]))
            for hn in near_nodes[:2]:
                n = jn[hn]
                npt = npos[n]
                arms = []
                wm = 0.0
                for g_, tt, w_ in arms_by.get(n, ()):
                    a2 = g_.interpolate(min(max(tt, 0.0), g_.length) + (6.0 if tt == 0.0 else -6.0))
                    arms.append(math.atan2(a2.y - npt[1], a2.x - npt[0]))
                    wm = max(wm, w_)
                arms.sort()
                for q in range(len(arms)):
                    a0, a1 = arms[q], arms[(q + 1) % len(arms)]
                    gap_ = (a1 - a0) % math.tau
                    if gap_ < 0.9 or gap_ > 3.0 or len(arms) < 3:
                        continue
                    mid = a0 + gap_ * 0.5
                    for r_ in np.arange(wm * 0.5 + 1.5, wm * 0.5 + 9.0, 0.5):
                        qx, qz = npt[0] + math.cos(mid) * r_, npt[1] + math.sin(mid) * r_
                        shrine.append((r2(qx), r2(qz), r2(_yaw_face(-math.cos(mid), -math.sin(mid)))))
        order = np.argsort(np.hypot(xy[:, 0] - cx_, xy[:, 1] - cz_))
        for oi in order[:3].tolist():
            k, side, tm, hl, px, pz = info[grp[oi]]
            g = lines[k]
            hw = edges[elig[k]]["w"] * 0.5
            for dt in (0.0, 6.0, -6.0, 12.0, -12.0):
                t = min(max(tm + dt, 0.0), g.length)
                if jtree is not None and len(jtree.query(g.interpolate(t), predicate="dwithin", distance=10.0)):
                    continue
                ux2, uz2 = _edge_frame(g, t)
                pt = g.interpolate(t)
                for sd in (-side, side):
                    nx, nz = -uz2 * sd, ux2 * sd
                    shrine.append((r2(pt.x + nx * (hw + 2.0)), r2(pt.y + nz * (hw + 2.0)), r2(_yaw_face(-nx, -nz))))
        sites.append({"c": (cx_, cz_), "orth": is_orth, "entries": entries, "shrine": shrine})
    return sites


def pick_village_spots(sites, checks, road_ix, existing_shrines):
    flat = []
    base = []
    for s in sites:
        ent_base = []
        for ent in s["entries"]:
            ent_base.append(len(flat))
            flat += [(c[0], c[1]) for c in ent]
        base.append((ent_base, len(flat)))
        flat += [(c[0], c[1]) for c in s["shrine"]]
    if not flat:
        return []
    fx = np.array([p[0] for p in flat])
    fz = np.array([p[1] for p in flat])
    bad = np.zeros(len(flat), dtype=bool)
    for ix, d in checks:
        bad |= Near(as_index(ix), d).contains_xy(fx, fz)
    good = ~bad & Near(as_index(road_ix), 2.7).contains_xy(fx, fz) & ~Near(as_index(road_ix), 1.5).contains_xy(fx, fz)
    sh_tree = STRtree(shapely.points(existing_shrines)) if existing_shrines else None
    out = []
    for s, (ent_base, sh_base) in zip(sites, base):
        placed = []
        for ent, eb in zip(s["entries"], ent_base):
            for j, c in enumerate(ent):
                if good[eb + j] and all(math.hypot(c[0] - p_[0], c[1] - p_[1]) >= 25.0 for p_ in placed):
                    placed.append(c)
                    out.append([c[0], c[1], c[2], CROSS, 1 if s["orth"] else 0])
                    break
        for j, c in enumerate(s["shrine"]):
            if not good[sh_base + j]:
                continue
            if any(math.hypot(c[0] - p_[0], c[1] - p_[1]) < 8.0 for p_ in placed):
                continue
            if sh_tree is not None and len(sh_tree.query(Point(c[0], c[1]), predicate="dwithin", distance=40.0)):
                continue
            out.append([c[0], c[1], c[2], SHRINE])
            break
    print("village crosses", sum(1 for o in out if o[3] == CROSS), "shrines", sum(1 for o in out if o[3] == SHRINE),
          "of", len(sites), "villages", flush=True)
    return out


def find_roundabouts(elements, mapper, play):
    rings = []
    for el in elements:
        if el["type"] != "way":
            continue
        t = el.get("tags", {})
        if t.get("junction") not in ("roundabout", "circular") or t.get("highway") not in ROAD_SPEC:
            continue
        rp = real_points(el)
        if len(rp) >= 2:
            rings.append(LineString(rp))
    if not rings:
        return []
    out = []
    for g in as_polys(unary_union([r.buffer(12.0) for r in rings])):
        minx, minz, maxx, maxz = g.bounds
        if max(maxx - minx, maxz - minz) > 260.0:
            continue
        c = g.centroid
        gx, gz = mapper.pt(c.x, c.y)
        if play.buffer(-20).contains(Point(gx, gz)):
            out.append((gx, gz))
    return out


def _ring_arc(c, r, a0, a1, step=2.0):
    span = a0 - a1
    while span <= 0:
        span += 2 * math.pi
    n = max(2, int(math.ceil(span * r / step)))
    return [(c[0] + r * math.cos(a0 - span * k / n), c[1] + r * math.sin(a0 - span * k / n)) for k in range(n + 1)]


def baseline_roundabouts(roads, elements, mapper, play):
    nodes, edges = build_graph(roads)
    nodes = [list(n) for n in nodes]
    edges = smooth_network(nodes, edges)
    nodes = [[r2(x), r2(z)] for x, z in nodes]
    for ed in edges:
        ed["pts"] = [[r2(x), r2(z)] for x, z in ed["pts"]]
        ed["pts"][0] = list(nodes[ed["a"]])
        ed["pts"][-1] = list(nodes[ed["b"]])
    nodes = [[r2(x), r2(z)] for x, z in nodes]
    for ed in edges:
        ed["pts"] = [[r2(x), r2(z)] for x, z in ed["pts"]]
    _, _, islands, _ = make_roundabouts(nodes, edges, find_roundabouts(elements, mapper, play))
    return {(ix, iz) for ix, iz, _, _ in islands}


def make_roundabouts(nodes, edges, centres):
    islands = []
    ring_nodes = set()
    rank = {k: v[0] for k, v in ROAD_SPEC.items()}
    for cx, cz in centres:
        c = Point(cx, cz)
        if any(math.hypot(cx - ix, cz - iz) < ir + 30.0 for ix, iz, ir, _ in islands):
            continue
        near = [e for e in edges if not e.get("rb") and not e.get("vs") and LineString(e["pts"]).distance(c) < 26.0]
        if len(near) < 2:
            continue
        wa = max(e["w"] for e in near)
        R = min(15.0, max(9.5, wa * 0.75 + 5.0))
        wr = 8.0 if wa >= 10.0 else 7.0
        disk = c.buffer(R, quad_segs=32)
        keep = []
        arms = []
        for e in edges:
            g = LineString(e["pts"])
            if e.get("rb") or not g.intersects(disk):
                keep.append(e)
                continue
            rest = g.difference(disk)
            parts = [p for p in getattr(rest, "geoms", [rest]) if not p.is_empty and p.length > 1.0]
            for part in parts:
                cs = list(part.coords)
                if g.project(Point(cs[0])) > g.project(Point(cs[-1])):
                    cs.reverse()
                start_on = abs(Point(cs[0]).distance(c) - R) < 0.5
                end_on = abs(Point(cs[-1]).distance(c) - R) < 0.5
                if start_on == end_on:
                    continue
                arms.append((e, cs, start_on))
        if sum(1 for a_ in arms if not a_[0].get("vs")) < 3:
            continue
        att = []
        for e, cs, start_on in arms:
            seq = list(reversed(cs)) if start_on else list(cs)
            far = [p for p in seq if math.hypot(p[0] - cx, p[1] - cz) > R + 7.0]
            if not far:
                far = [seq[0]]
            lx, lz = far[-1]
            ux, uz = lx - cx, lz - cz
            ul = math.hypot(ux, uz) or 1.0
            ux, uz = ux / ul, uz / ul
            seq = far + [(cx + ux * (R + 3.0), cz + uz * (R + 3.0))]
            att.append([math.atan2(uz, ux), e, seq, start_on])
        att.sort(key=lambda a: a[0])
        groups = []
        for a in att:
            if groups and abs(a[0] - groups[-1][-1][0]) * R < 5.0:
                groups[-1].append(a)
            else:
                groups.append([a])
        if len(groups) > 1 and (groups[0][0][0] + 2 * math.pi - groups[-1][-1][0]) * R < 5.0:
            groups[0] = groups.pop() + groups[0]
        if len(groups) < 3:
            continue
        ring = []
        for gr in groups:
            sx = sum(math.cos(a[0]) for a in gr)
            sz = sum(math.sin(a[0]) for a in gr)
            ang = math.atan2(sz, sx)
            nid = len(nodes)
            nodes.append([cx + R * math.cos(ang), cz + R * math.sin(ang)])
            ring_nodes.add(nid)
            ring.append((ang, nid))
            for a in gr:
                e, seq, start_on = a[1], a[2], a[3]
                pts = seq + [tuple(nodes[nid])]
                if start_on:
                    pts.reverse()
                    na, nb = nid, e["b"]
                else:
                    na, nb = e["a"], nid
                keep.append(dict(e, a=na, b=nb, pts=[list(p) for p in pts]))
        cls = min((a[1]["cls"] for a in att), key=lambda k: rank.get(k, 9))
        ring.sort(key=lambda r: -r[0])
        for i in range(len(ring)):
            a0, n0 = ring[i]
            a1, n1 = ring[(i + 1) % len(ring)]
            pts = _ring_arc((cx, cz), R, a0, a1)
            pts[0] = tuple(nodes[n0])
            pts[-1] = tuple(nodes[n1])
            keep.append({"a": n0, "b": n1, "w": wr, "cls": cls, "name": "", "ow": 1, "rb": 1,
                         "pts": [list(p) for p in pts]})
        edges = keep
        islands.append((cx, cz, R, wr))
    return nodes, edges, islands, ring_nodes


def yield_marks(islands, nodes, edges):
    marks = []
    for cx, cz, R, wr in islands:
        for e in edges:
            if e.get("rb"):
                continue
            for end in ("a", "b"):
                n = nodes[e[end]]
                if abs(math.hypot(n[0] - cx, n[1] - cz) - R) > 0.6:
                    continue
                ow = e.get("ow", 0)
                inbound_only = (ow == 1 and end == "b") or (ow == -1 and end == "a")
                outbound_only = (ow == 1 and end == "a") or (ow == -1 and end == "b")
                if outbound_only:
                    continue
                ux, uz = (n[0] - cx) / R, (n[1] - cz) / R
                dx, dz = -ux, -uz
                rx, rz = -dz, dx
                s = (cx + ux * (R + wr * 0.5 + 0.7), cz + uz * (R + wr * 0.5 + 0.7))
                half = e["w"] * 0.5 - 0.3
                k = -half if inbound_only else 0.15
                while k + 0.8 <= half:
                    b0 = (s[0] + rx * k, s[1] + rz * k)
                    b1 = (s[0] + rx * (k + 0.8), s[1] + rz * (k + 0.8))
                    ap = (s[0] + rx * (k + 0.4) + ux * 1.15, s[1] + rz * (k + 0.4) + uz * 1.15)
                    marks.append(Polygon([b0, b1, ap]))
                    k += 1.15
    return marks


PARKING_CLASSES = {"residential", "unclassified", "tertiary", "living_street"}
BAY_DEPTH = 2.4
SPOT_LEN = 5.6


BAY_CLEAR = 15.0


def sidewalk_widths(edges, centers, warp):
    import cityprune as cp_mod
    town = cp_mod.town_discs(centers, warp)
    city = cp_mod.town_discs(centers, warp, ("city",))
    out = [SIDEWALK] * len(edges)
    for i, ed in enumerate(edges):
        if ed["cls"] not in MINOR_STREETS or ed.get("vs") or ed.get("rb"):
            continue
        g = LineString(ed["pts"])
        m = g.interpolate(0.5, normalized=True)
        if any(g.distance(Point(kx, kz)) < kr for kx, kz, kr in roadfix.OWNER_KEEP):
            continue
        if cp_mod.in_discs(city, m.x, m.y)[0]:
            out[i] = SIDEWALK_CITY_MINOR
        elif cp_mod.in_discs(town, m.x, m.y)[0]:
            out[i] = SIDEWALK_TOWN_MINOR
    return out


def sidewalk_bands(roads_u, edges, widths):
    narrow = [i for i, w_ in enumerate(widths) if w_ < SIDEWALK]
    if not narrow:
        return roads_u.buffer(SIDEWALK, quad_segs=3), roads_u.buffer(SIDEWALK + 0.1, quad_segs=3)
    reach = BAY_DEPTH + 0.5
    wide = [LineString(ed["pts"]).buffer(ed["w"] * 0.5 + reach, quad_segs=2) for i, ed in enumerate(edges) if widths[i] >= SIDEWALK]
    wide_zone = unary_union(wide) if wide else Polygon()
    bands, cuts = [], []
    narrow_roads = Polygon()
    for w_ in sorted({widths[i] for i in narrow}):
        zone = unary_union([LineString(edges[i]["pts"]).buffer(edges[i]["w"] * 0.5 + reach, quad_segs=2)
                            for i in narrow if widths[i] == w_])
        r_n = roads_u.intersection(zone).difference(wide_zone)
        narrow_roads = narrow_roads.union(r_n)
        bands.append(r_n.buffer(w_, quad_segs=3))
        cuts.append(r_n.buffer(w_ + 0.1, quad_segs=3))
    r_wide = roads_u.difference(narrow_roads)
    bands.append(r_wide.buffer(SIDEWALK, quad_segs=3))
    cuts.append(r_wide.buffer(SIDEWALK + 0.1, quad_segs=3))
    return unary_union(bands), unary_union(cuts)


def kerb_parking(edges, jr, roads_union, urban, avoid, rng, nodes, deg, ring_nodes, cross_pts):
    strips = []
    spots = []
    spacing = random.Random()
    spacing.setstate(rng.getstate())
    prepare(roads_union)
    prepare(urban)
    prepare(avoid)
    taken_list = []
    hot = []
    if nodes is not None and deg is not None:
        hot = [Point(nodes[i]) for i, c in deg.items() if c >= 3 or i in ring_nodes]
    hot += [Point(c) for c in cross_pts]
    hot_tree = STRtree(hot) if hot else None
    edge_lines = [LineString(q["pts"]) for q in edges]
    edge_tree = STRtree(edge_lines) if edge_lines else None
    for ei, e in enumerate(edges):
        if e["cls"] not in PARKING_CLASSES or e.get("rb") or e.get("vs") or e.get("turnaround"):
            continue
        g = edge_lines[ei]
        L = g.length
        t0 = jr[e["a"]] + 7.0
        t1 = L - jr[e["b"]] - 7.0
        if deg is not None:
            if deg.get(e["a"], 0) >= 3 or e["a"] in ring_nodes:
                t0 = max(t0, BAY_CLEAR - 2.0)
            if deg.get(e["b"], 0) >= 3 or e["b"] in ring_nodes:
                t1 = min(t1, L - BAY_CLEAR + 2.0)
        for side in (-1.0, 1.0):
            t = t0 + rng.uniform(0.0, 12.0)
            while t + SPOT_LEN * 3 < t1:
                n = min(rng.randint(3, 6), int((t1 - t) // SPOT_LEN))
                if n < 3:
                    break
                seg_len = n * SPOT_LEN
                if rng.random() > 0.55:
                    t += seg_len + rng.uniform(8.0, 20.0)
                    continue
                sub = substring(g, t, t + seg_len)
                if not roadfix.curve_ok(g, t - 4.0, t + seg_len + 4.0):
                    t += seg_len + rng.uniform(4.0, 10.0)
                    continue
                off = e["w"] * 0.5 + BAY_DEPTH * 0.5
                mid = sub.offset_curve(side * off, quad_segs=2)
                ok = (not mid.is_empty and mid.geom_type == "LineString" and abs(mid.length - seg_len) < seg_len * 0.25)
                poly = None
                if ok:
                    poly = mid.buffer(BAY_DEPTH * 0.5, cap_style="flat")
                    core = poly.buffer(-0.35)
                    ok = (not core.is_empty and urban.contains(poly) and not roads_union.intersects(core)
                          and not avoid.intersects(poly)
                          and not any(q.intersects(poly) for q in taken_list[-60:]))
                    if ok and hot_tree is not None:
                        ml_ = mid.length
                        ends_ = [mid.interpolate(ml_ * 0.5 / n), mid.interpolate(ml_ * (n - 0.5) / n), mid.interpolate(ml_ * 0.5)]
                        ok = not any(len(hot_tree.query(q_, predicate="dwithin", distance=BAY_CLEAR)) for q_ in ends_)
                    if ok and edge_tree is not None:
                        for k_ in edge_tree.query(poly.buffer(8.0)):
                            k_ = int(k_)
                            if k_ == ei:
                                continue
                            if edge_lines[k_].distance(poly) < edges[k_]["w"] * 0.5 + 1.0:
                                ok = False
                                break
                if ok:
                    taken_list.append(poly.buffer(1.0))
                    strips.append(parking_plan.road_strip(g, e, t, t + seg_len))
                    e.setdefault("kerb_widening", []).append([
                        r2(t), r2(t + seg_len), parking_plan.WIDTH_GAIN, parking_plan.TAPER_LENGTH])
                    for k in range(n):
                        d = t + (k + 0.5) * SPOT_LEN + spacing.uniform(-0.15, 0.15)
                        spots.append((ei, g, d, side, (e["w"] + parking_plan.WIDTH_GAIN) * 0.5))
                t += seg_len + rng.uniform(8.0, 22.0)
    return strips, spots


def parking_features(elements, mapper, play):
    mapped, avoid, access = [], [], []
    bounds = play.buffer(25)
    seen = set()
    for el in elements:
        tags = el.get("tags", {})
        lot = tags.get("amenity") == "parking" and tags.get("parking", "surface") == "surface"
        playground = tags.get("leisure") == "playground"
        driveway = tags.get("highway") == "service"
        gate = tags.get("barrier") in ("gate", "lift_gate", "swing_gate")
        stop = tags.get("highway") == "bus_stop"
        if not (lot or playground or driveway or gate or stop):
            continue
        key = (el["type"], el["id"])
        if key in seen:
            continue
        seen.add(key)
        if el["type"] == "node":
            point = Point(mapper.pt(*to_real(el["lat"], el["lon"])))
            if bounds.covers(point) and (gate or stop or playground):
                avoid.append(point.buffer(7 if stop else 4))
        elif driveway and el["type"] == "way":
            points = real_points(el)
            if len(points) >= 2:
                line = mapper.geom(LineString(points))
                if bounds.intersects(line):
                    access.append(line.buffer(2.2, cap_style="square"))
        elif lot or playground:
            if el["type"] == "relation":
                polys = relation_polys(el)
            else:
                points = real_points(el)
                polys = as_polys(Polygon(points).buffer(0)) if len(points) >= 4 and points[0] == points[-1] else []
            for poly in polys:
                geom = mapper.geom(poly).buffer(0)
                if not bounds.intersects(geom):
                    continue
                if playground:
                    avoid.append(geom.buffer(1))
                if lot and poly.area >= 180 and play.intersects(geom):
                    material = tags.get("surface", "")
                    surface = "parking_concrete" if material in ("paving_stones", "concrete", "concrete:plates") or (
                        not material and el["id"] % 4 == 0) else "parking_asphalt"
                    outline = unary_union([parking_plan.playable_outline(p) for p in as_polys(geom)])
                    mapped.append((f'{el["type"]}/{el["id"]}', outline.intersection(play), surface, poly.area, geom.area))
    return mapped, avoid, access


def collect_parks(elements, mapper, play):
    polys = []
    for el in elements:
        t = el.get("tags", {})
        if el["type"] != "way":
            continue
        if t.get("leisure") not in ("park", "garden") and t.get("landuse") != "village_green":
            continue
        rp = real_points(el)
        if len(rp) < 4 or rp[0] != rp[-1]:
            continue
        p = Polygon(rp)
        if not p.is_valid:
            p = p.buffer(0)
        g = mapper.geom(p.simplify(3.0), 25.0)
        if not g.is_empty and g.intersects(play):
            polys.append(g)
    return unary_union(polys).intersection(play) if polys else Polygon()


def collect_cemeteries(elements, mapper, play):
    polys = []
    for el in elements:
        t = el.get("tags", {})
        if el["type"] != "way":
            continue
        if t.get("landuse") != "cemetery" and t.get("amenity") != "grave_yard":
            continue
        rp = real_points(el)
        if len(rp) < 4 or rp[0] != rp[-1]:
            continue
        p = Polygon(rp)
        if not p.is_valid:
            p = p.buffer(0)
        g = mapper.geom(p.simplify(1.5), 10.0)
        if not g.is_empty and g.intersects(play):
            polys.append(g)
    return unary_union(polys).intersection(play) if polys else Polygon()


def pocket_parks(lots, bfoot, rng):
    out = []
    prepare(bfoot)
    for lp in as_polys(lots):
        if lp.area < 220.0 or bfoot.intersects(lp):
            continue
        if lp.area / max(lp.length, 1.0) < 3.0:
            continue
        if rng.random() < 0.8:
            out.append(lp)
    return unary_union(out) if out else Polygon()


GRAVEL_SURFACES = {"fine_gravel", "gravel", "compacted", "unpaved", "ground", "dirt", "sand", "pebblestone"}
PATH_WIDTH = {"footway": 2.0, "path": 1.6, "pedestrian": 3.5, "cycleway": 2.0}
FORMAL_GARDENS = {"french", "formal"}
HEDGE, FOUNTAIN, STATUE = 26, 27, 28


def _num(v):
    try:
        return float(str(v).replace(",", ".").split()[0])
    except (ValueError, IndexError):
        return None


def load_parkdetail(path, mapper, play):
    if not path or not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as f:
        els = json.load(f)["elements"]
    area = play.buffer(20.0)
    prepare(area)
    out = {"hedges": [], "fountains": [], "statues": [], "trees": [], "flowers": [], "gravel_lines": [],
           "gravel_polys": [], "gardens": []}

    def gpt(c):
        return mapper.pt(*to_real(c[0], c[1]))

    for it in els:
        k = it["k"]
        if "c" in it:
            x, z = gpt(it["c"])
            if not area.contains(Point(x, z)):
                continue
            if k == "tree":
                out["trees"].append((Point(x, z), it.get("tags", {})))
            elif k == "fountain":
                out["fountains"].append((x, z, 1.8))
            elif k == "statue":
                out["statues"].append((x, z))
            continue
        rp = [to_real(la, lo) for la, lo in it["pts"]]
        tags = it.get("tags", {})
        closed = it["closed"]
        if k in ("hedge", "tree_row"):
            line = mapper.geom(LineString(rp), 5.0).simplify(0.2)
            if not line.is_empty and area.intersects(line):
                if k == "hedge":
                    out["hedges"].append(line)
                else:
                    out["trees"].append((line, tags))
            continue
        if k == "path":
            hw = tags.get("highway")
            if hw == "steps" or tags.get("surface") not in GRAVEL_SURFACES:
                continue
            if tags.get("tunnel") or tags.get("bridge") or tags.get("indoor"):
                continue
            if closed and (tags.get("area") == "yes" or hw == "pedestrian"):
                p = Polygon(rp)
                if not p.is_valid:
                    p = p.buffer(0)
                g = mapper.geom(p, 5.0).simplify(0.3)
                if not g.is_empty and area.intersects(g):
                    out["gravel_polys"].extend(as_polys(g))
            else:
                w = _num(tags.get("width")) or PATH_WIDTH.get(hw, 2.0)
                line = mapper.geom(LineString(rp), 5.0).simplify(0.2)
                if not line.is_empty and area.intersects(line):
                    out["gravel_lines"].append((line, max(1.2, min(5.0, w))))
            continue
        if not closed:
            if k == "statue":
                x, z = mapper.pt(*LineString(rp).interpolate(0.5, normalized=True).coords[0])
                if area.contains(Point(x, z)):
                    out["statues"].append((x, z))
            continue
        p = Polygon(rp)
        if not p.is_valid:
            p = p.buffer(0)
        if p.is_empty:
            continue
        if k == "fountain":
            g = mapper.geom(p, 3.0)
            c = g.centroid
            if g.area > 0.5 and area.contains(c):
                out["fountains"].append((c.x, c.y, max(1.2, min(6.0, math.sqrt(g.area / math.pi)))))
        elif k == "statue":
            x, z = mapper.pt(p.centroid.x, p.centroid.y)
            if area.contains(Point(x, z)):
                out["statues"].append((x, z))
        elif k == "garden":
            g = mapper.geom(p.simplify(0.3), 5.0)
            if not g.is_empty and area.intersects(g):
                out["gardens"].extend(as_polys(g))
            if tags.get("garden:style") in FORMAL_GARDENS and not g.is_empty and area.intersects(g):
                out["flowers"].extend(as_polys(g))
        elif k == "flowerbed":
            g = mapper.geom(p.simplify(0.3), 5.0)
            if not g.is_empty and area.intersects(g):
                out["flowers"].extend(as_polys(g))
    return out


def garden_blockers(pd):
    if pd is None:
        return None
    parts = list(pd["gardens"]) + list(pd["flowers"]) + list(pd["gravel_polys"])
    parts += [Point(x, z).buffer(r + 2.0, quad_segs=4) for x, z, r in pd["fountains"]]
    parts += [line.buffer(w * 0.5 + 0.5, quad_segs=2) for line, w in pd["gravel_lines"]]
    if not parts:
        return None
    g = unary_union(parts)
    prepare(g)
    return g


def dedupe_pts(items, min_d):
    cell = min_d
    grid = {}
    keep = []
    for it in items:
        i, j = int(math.floor(it[0] / cell)), int(math.floor(it[1] / cell))
        clash = False
        for a in (i - 1, i, i + 1):
            for b in (j - 1, j, j + 1):
                for o in grid.get((a, b), ()):
                    if math.hypot(o[0] - it[0], o[1] - it[1]) < min_d:
                        clash = True
                        break
                if clash:
                    break
            if clash:
                break
        if not clash:
            grid.setdefault((i, j), []).append(it)
            keep.append(it)
    return keep


def line_samples(line, step):
    ln = line.length
    n = int(ln // step)
    if n < 1:
        return np.zeros((0, 2)), np.zeros(0)
    ts = (np.arange(n) + 0.5) * ln / n
    c = shapely.get_coordinates(shapely.line_interpolate_point(line, ts))
    a = shapely.get_coordinates(shapely.line_interpolate_point(line, np.maximum(0.0, ts - 0.4)))
    b = shapely.get_coordinates(shapely.line_interpolate_point(line, np.minimum(ln, ts + 0.4)))
    yaw = np.arctan2(-(b[:, 1] - a[:, 1]), b[:, 0] - a[:, 0])
    return c, yaw


HEDGE_SHIFTS = (0.6, -0.6, 1.2, -1.2, 1.8, -1.8, 2.4, -2.4, 3.0, -3.0)


def fit_hedges(lines, blockers):
    out = []
    raw = moved = 0.0
    for line in lines:
        for part in (line.geoms if hasattr(line, "geoms") else [line]):
            if part.length < 2.0:
                continue
            raw += part.length
            r = max(HEDGE_SHIFTS) + 1.0
            minx, minz, maxx, maxz = part.bounds
            bx = box(minx - r, minz - r, maxx + r, maxz + r)
            bad = []
            for ix, margin in blockers:
                if ix.tree is None:
                    continue
                idx = ix.tree.query(bx)
                if len(idx):
                    bad.append(unary_union(list(ix.parts[idx])).buffer(margin, quad_segs=2))
            if not bad:
                out.append(part)
                continue
            bad = unary_union(bad)
            prepare(bad)
            n = max(1, int(round(part.length / 14.0)))
            for i in range(n):
                seg = substring(part, part.length * i / n, part.length * (i + 1) / n)
                best, cost = seg, seg.intersection(bad).length
                if cost > 0.1 and not part.is_closed:
                    for d in HEDGE_SHIFTS:
                        cand = seg.offset_curve(d, quad_segs=2)
                        if cand.is_empty:
                            continue
                        c = cand.intersection(bad).length
                        if c < cost - 0.25:
                            best, cost = cand, c
                    if best is not seg:
                        moved += seg.length
                for g in shapely.get_parts(best.difference(bad)):
                    if g.geom_type == "LineString" and g.length >= 2.0:
                        out.append(g)
    kept = sum(g.length for g in out)
    print("hedges m", round(raw), "shifted off paths m", round(moved), "cut m", round(raw - kept), flush=True)
    return out


def parkdetail_props(pd, walks, rng, blockers=()):
    props = []
    seen = []
    for part in fit_hedges(pd["hedges"], blockers):
        c, yaw = line_samples(part, 2.0)
        seen.extend([r2(x), r2(z), r2(y), HEDGE] for (x, z), y in zip(c.tolist(), yaw.tolist()))
    nh = len(seen)
    props.extend(dedupe_pts(seen, 0.9))
    fnt = sorted(pd["fountains"], key=lambda f_: -f_[2])
    kept = []
    for x, z, r in fnt:
        if all(math.hypot(x - kx, z - kz) > max(2.0, kr * 0.6) for kx, kz, kr in kept):
            kept.append((x, z, r))
    props.extend([r2(x), r2(z), 0.0, FOUNTAIN, r2(r)] for x, z, r in kept)
    wl = [LineString(w_["pts"]) for w_ in walks]
    wtree = STRtree(wl) if wl else None
    st = []
    for x, z in dedupe_pts([(x, z) for x, z in pd["statues"]], 3.0):
        yaw = rng.uniform(-math.pi, math.pi)
        if wtree is not None:
            pt = Point(x, z)
            hit = wtree.query_nearest(pt, max_distance=15.0)
            if len(hit):
                q = nearest_points(wl[int(hit[0])], pt)[0]
                if math.hypot(q.x - x, q.y - z) > 0.3:
                    yaw = _yaw_face(q.x - x, q.y - z)
        st.append([r2(x), r2(z), r2(yaw), STATUE])
    props.extend(st)
    print("park detail hedge sections", sum(1 for p_ in props if p_[3] == HEDGE), "(raw %d)" % nh, "fountains", len(kept),
          "statues", len(st), flush=True)
    return props


def unify_fountains(props, bfoot, roads_union, water, parks, plaza_zone):
    fount = sorted((p_ for p_ in props if p_[3] == FOUNTAIN), key=lambda p_: -p_[4])
    if not fount:
        return props
    others = [p_ for p_ in props if p_[3] != FOUNTAIN]
    solid = [g_ for g_ in (bfoot, roads_union) if g_ is not None and not g_.is_empty]
    water_ix = water if water is not None and not water.is_empty else None
    for g_ in solid + ([water_ix] if water_ix is not None else []):
        prepare(g_)
    groups = [(g_, 3 if g_.area > 30000.0 else 2 if g_.area > 10000.0 else 1) for g_ in as_polys(parks)]
    for g_ in as_polys(plaza_zone) if plaza_zone is not None else []:
        groups.append((g_, 4))
    for g_, _ in groups:
        prepare(g_)
    kept = []
    used = {}
    stats = {"merged": 0, "blocked": 0, "capped": 0}
    for p_ in fount:
        x, z, r = p_[0], p_[1], p_[4]
        if any(math.hypot(x - k_[0], z - k_[1]) < max(6.0, 6.0 * k_[4]) for k_ in kept):
            stats["merged"] += 1
            continue
        disc = Point(x, z).buffer(r, quad_segs=4)
        if any(g_.intersects(disc.buffer(1.0, quad_segs=2)) for g_ in solid):
            stats["blocked"] += 1
            continue
        if water_ix is not None and water_ix.intersects(disc) and not water_ix.intersects(Point(x, z)):
            stats["blocked"] += 1
            continue
        if r < 4.5:
            home = next((i_ for i_, (g_, _) in enumerate(groups) if g_.covers(Point(x, z))), None)
            if home is not None:
                if used.get(home, 0) >= groups[home][1]:
                    stats["capped"] += 1
                    continue
                used[home] = used.get(home, 0) + 1
        kept.append(p_)
    print("fountains", len(fount), "->", len(kept), stats, flush=True)
    return others + kept


def osm_trees(pd, rng, water_near, min_d=3.5, step=5.0):
    raw = []
    for geom, tags in pd["trees"]:
        if geom.geom_type == "Point":
            raw.append((geom.x, geom.y, tags, False))
        elif geom.length >= 2.0:
            for part in (geom.geoms if hasattr(geom, "geoms") else [geom]):
                n = max(1, int(part.length // step))
                for s_ in (np.arange(n) + 0.5) * part.length / n:
                    p = part.interpolate(float(s_))
                    raw.append((p.x, p.y, tags, True))
    pts = dedupe_pts(raw, min_d)
    xy = np.array([(x, z) for x, z, _, _ in pts], dtype=float).reshape(-1, 2)
    wet = water_near.contains_xy(xy[:, 0], xy[:, 1])
    garden = Clip(unary_union(pd["gardens"])).contains_xy(xy[:, 0], xy[:, 1])
    trees = []
    for (x, z, tags, row), near_water, in_garden in zip(pts, wet, garden):
        roll = tree_roll(x, z)
        kind = tagged_tree_kind(tags)
        leaf = tags.get("leaf_type")
        if kind is None:
            if leaf == "needleleaved":
                kind = (PINE, SPRUCE)[roll % 2]
            elif near_water:
                kind = WILLOW
            elif in_garden:
                kind = FRUIT
            elif row or tags.get("denotation") == "avenue":
                kind = STREET_MIX[roll % len(STREET_MIX)]
            else:
                mix = FOREST_MIX.get(leaf, OPEN_MIX)
                kind = mix[roll % len(mix)]
        trees.append([r2(x), r2(z), r2(rng.uniform(1.8, 3.2)), kind])
    return trees


def merge_osm_trees(trees, osm, pd_props, parks, bfoot, rng):
    if not osm:
        return trees
    ox = np.array([(t[0], t[1]) for t in osm], dtype=float)
    keep = ~Near(as_index(bfoot), 1.2).contains_xy(ox[:, 0], ox[:, 1])
    osm = [t for t, k in zip(osm, keep.tolist()) if k]
    ox = ox[keep]
    otree = STRtree(shapely.points(ox[:, 0], ox[:, 1]))
    dense = [p for p in as_polys(parks) if p.area >= 200.0 and len(otree.query(p, predicate="intersects")) >= 8]
    dense_ix = as_index(unary_union(dense)) if dense else None
    hedge_pts = [(p_[0], p_[1]) for p_ in pd_props if p_[3] == HEDGE]
    fount = [Point(p_[0], p_[1]).buffer(p_[4] + 1.0, quad_segs=4) for p_ in pd_props if p_[3] == FOUNTAIN]
    out = []
    if trees:
        tx = np.array([(t[0], t[1]) for t in trees], dtype=float)
        pts = shapely.points(tx[:, 0], tx[:, 1])
        drop = np.zeros(len(trees), dtype=bool)
        drop[otree.query(pts, predicate="dwithin", distance=3.5)[0]] = True
        if dense_ix is not None:
            inside = dense_ix.contains_xy(tx[:, 0], tx[:, 1])
            drop |= inside & (np.array([rng.random() for _ in range(len(trees))]) < 0.85)
        if hedge_pts:
            drop[STRtree(shapely.points(hedge_pts)).query(pts, predicate="dwithin", distance=1.2)[0]] = True
        if fount:
            drop[STRtree(fount).query(pts, predicate="intersects")[0]] = True
        out = [t for t, d in zip(trees, drop.tolist()) if not d]
    print("osm trees", len(osm), "dense parks", len(dense), "generated trees dropped", len(trees) - len(out), flush=True)
    return out + osm


def gravel_layer(pd, walks, parks_zone):
    if not pd:
        return Polygon(), Polygon()
    prepare(parks_zone)
    gl = [g for g, _ in pd["gravel_lines"]]
    gtree = STRtree(gl) if gl else None
    ways = {}
    for i, w_ in enumerate(walks):
        ways.setdefault(w_["wid"] if w_.get("wid") is not None else ("i", i), []).append(i)
    strips = []
    for idx in ways.values():
        tag = walks[idx[0]].get("surf", "")
        if tag:
            is_gravel = tag in GRAVEL_SURFACES
        elif gtree is not None:
            near = tot = 0
            for i in idx:
                line = LineString(walks[i]["pts"])
                n = max(3, int(line.length // 2.0))
                samp = shapely.line_interpolate_point(line, np.linspace(0.0, line.length, n))
                near += len(set(gtree.query(samp, predicate="dwithin", distance=1.6)[0].tolist()))
                tot += n
            is_gravel = tot > 0 and near >= 0.5 * tot
        else:
            is_gravel = False
        if not is_gravel:
            continue
        way_lines = [(i, LineString(walks[i]["pts"])) for i in idx]
        if sum(line.length for _, line in way_lines) < 3.0:
            continue
        for i, line in way_lines:
            if line.length >= 0.3:
                strips.append(line.buffer(walks[i]["w"] * 0.5, quad_segs=3))
    polys = [g.intersection(parks_zone) for g in pd["gravel_polys"]]
    gravel = unary_union(polys + strips) if polys or strips else Polygon()
    return gravel, (unary_union(strips) if strips else Polygon())


def tidy(g, close=0.3, open_=0.2, simp=0.15):
    if g.is_empty:
        return g
    g = g.buffer(close, quad_segs=2).buffer(-close, quad_segs=2)
    g = g.buffer(-open_, quad_segs=2).buffer(open_, quad_segs=2)
    return g.simplify(simp)


def local_difference(g, ix):
    if g.is_empty or ix.tree is None:
        return g
    out = []
    for p in Clip(g).parts:
        pieces = ix.get(box(*p.bounds))
        out.extend(as_polys(p.difference(unary_union(pieces))) if pieces else [p])
    return unary_union(out) if out else Polygon()


def _anchor_end(ixs, pt, reach):
    best, bd = None, reach
    for ix in ixs:
        if ix.tree is None:
            continue
        hit = ix.tree.query_nearest(pt, max_distance=reach)
        for h in hit.tolist():
            q = nearest_points(ix.parts[int(h)], pt)[0]
            d = q.distance(pt)
            if d <= bd:
                best, bd = q, d
    return best


def _fit_piece(piece, rings, ixs, reach):
    L = piece.length
    ends = [_anchor_end(ixs, Point(piece.coords[0]), reach), _anchor_end(ixs, Point(piece.coords[-1]), reach)]
    lo, hi = 0.0, L
    if ends[0] is None or ends[1] is None:
        cuts = []
        if rings is not None:
            cuts = sorted(piece.project(c) for c in shapely.get_parts(piece.intersection(rings)) if c.geom_type == "Point")
        if not cuts:
            return None
        if ends[0] is None:
            lo = cuts[0]
        if ends[1] is None:
            hi = cuts[-1]
    if hi - lo < 4.0:
        return None
    coords = list(substring(piece, lo, hi).coords)
    if ends[0] is not None and lo == 0.0:
        coords.insert(0, (ends[0].x, ends[0].y))
    if ends[1] is not None and hi == L:
        coords.append((ends[1].x, ends[1].y))
    return LineString(coords), int(ends[0] is not None) + int(ends[1] is not None)


def _park_spine(p, anchors):
    mrr = p.minimum_rotated_rectangle
    if mrr.geom_type != "Polygon":
        return None
    cs = list(mrr.exterior.coords)
    s0 = math.hypot(cs[1][0] - cs[0][0], cs[1][1] - cs[0][1])
    s1 = math.hypot(cs[2][0] - cs[1][0], cs[2][1] - cs[1][1])
    if s0 >= s1:
        a, b = ((cs[0][0] + cs[3][0]) * 0.5, (cs[0][1] + cs[3][1]) * 0.5), ((cs[1][0] + cs[2][0]) * 0.5, (cs[1][1] + cs[2][1]) * 0.5)
    else:
        a, b = ((cs[0][0] + cs[1][0]) * 0.5, (cs[0][1] + cs[1][1]) * 0.5), ((cs[2][0] + cs[3][0]) * 0.5, (cs[2][1] + cs[3][1]) * 0.5)
    seg = LineString([a, b]).intersection(p.buffer(-1.2))
    parts = [q for q in lines_of(seg) if q.length >= 20.0]
    if not parts:
        return None
    piece = max(parts, key=lambda q: q.length)
    ends = [_anchor_end(anchors, Point(piece.coords[0]), 25.0), _anchor_end(anchors, Point(piece.coords[-1]), 25.0)]
    if ends[0] is None and ends[1] is None:
        return None
    coords = list(piece.coords)
    if ends[0] is not None:
        coords.insert(0, (ends[0].x, ends[0].y))
    if ends[1] is not None:
        coords.append((ends[1].x, ends[1].y))
    return LineString(coords)


def park_paths(parks, rng, skip=None, anchors=()):
    paths = []
    lines = []
    st = {"parks": 0, "skipped": 0, "pieces": 0, "kept": 0, "isolated": 0}
    for p in as_polys(parks):
        if p.area < 250.0:
            continue
        if skip is not None and skip(p):
            st["skipped"] += 1
            continue
        st["parks"] += 1
        if p.area < 900.0:
            sp = _park_spine(p, anchors)
            if sp is not None:
                st["spine"] = st.get("spine", 0) + 1
                lines.append(sp)
                paths.append(sp.buffer(1.1, cap_style="flat"))
            continue
        rings = []
        for q in as_polys(p.buffer(-7.0)):
            if q.area > 150.0:
                rings.append(LineString(q.exterior.coords))
        ring_u = unary_union(rings) if rings else None
        pieces = []
        c = p.representative_point()
        minx, minz, maxx, maxz = p.bounds
        for line in (LineString([(minx, c.y), (maxx, c.y)]), LineString([(c.x, minz), (c.x, maxz)])):
            seg = line.intersection(p.buffer(-1.0))
            if not seg.is_empty and rng.random() < 0.7:
                pieces.extend(lines_of(seg))
        res = [f for f in (_fit_piece(pc, ring_u, anchors, 4.0) for pc in pieces) if f is not None]
        fitted = [f for f, _ in res]
        st["pieces"] += len(pieces)
        st["kept"] += len(fitted)
        if not any(n_ for _, n_ in res):
            sp = _park_spine(p, anchors)
            if sp is not None:
                st["spine"] = st.get("spine", 0) + 1
                lines.append(sp)
                paths.append(sp.buffer(1.1, cap_style="flat"))
            else:
                st["isolated"] += 1
            continue
        for ring in rings:
            lines.append(ring)
            paths.append(ring.buffer(1.1, quad_segs=2))
        for f in fitted:
            lines.append(f)
            paths.append(f.buffer(1.1, cap_style="flat"))
    print("park paths", st, flush=True)
    if not paths:
        return Polygon(), lines
    return tidy(unary_union(paths).intersection(parks)), lines


def collect_crossings(elements, mapper, play):
    out = []
    area = play.buffer(20.0)
    prepare(area)
    for el in elements:
        if el["type"] != "way":
            continue
        t = el.get("tags", {})
        if t.get("highway") not in ("footway", "path", "cycleway"):
            continue
        if "crossing" not in (t.get("footway"), t.get("path"), t.get("cycleway")):
            continue
        rp = real_points(el)
        if len(rp) < 2:
            continue
        line = mapper.geom(LineString(rp), 5.0)
        if area.intersects(line):
            out.append((line, crossing_mark(t)))
    return out


def gen_props(edges, jr, sidewalks, parks, walk_union, rng):
    props = []
    prepare(sidewalks)
    for e in edges:
        if e["w"] < 6.0 or e.get("rb"):
            continue
        g = LineString(e["pts"])
        L = g.length
        t = jr[e["a"]] + 4.0 + rng.uniform(0, 8)
        side = 1.0
        while t < L - jr[e["b"]] - 4.0:
            p0 = g.interpolate(t)
            p1 = g.interpolate(min(L, t + 0.5))
            dx, dz = p1.x - p0.x, p1.y - p0.y
            dl = math.hypot(dx, dz) or 1.0
            rx, rz = -dz / dl * side, dx / dl * side
            for off in (e["w"] * 0.5 + 0.55, e["w"] * 0.5 + BAY_DEPTH + 0.55):
                q = Point(p0.x + rx * off, p0.y + rz * off)
                if sidewalks.contains(q.buffer(0.3)):
                    props.append([r2(q.x), r2(q.y), r2(math.atan2(rx, rz)), 1])
                    break
            side = -side
            t += 26.0
    if not parks.is_empty:
        prepare(parks)
        prepare(walk_union)
        for poly in as_polys(walk_union.intersection(parks.buffer(2.0))):
            ring = LineString(poly.exterior.coords)
            L = ring.length
            t = rng.uniform(0, 10)
            while t < L:
                p0 = ring.interpolate(t)
                p1 = ring.interpolate((t + 0.5) % L)
                dx, dz = p1.x - p0.x, p1.y - p0.y
                dl = math.hypot(dx, dz) or 1.0
                for sgn in (1.0, -1.0):
                    ox, oz = -dz / dl * sgn, dx / dl * sgn
                    q = Point(p0.x + ox * 0.8, p0.y + oz * 0.8)
                    if parks.contains(q) and not walk_union.contains(q):
                        props.append([r2(q.x), r2(q.y), r2(math.atan2(ox, oz)), 0 if rng.random() < 0.6 else 2])
                        break
                t += rng.uniform(16.0, 26.0)
    return props


BUSH, FLOWERS, BIN, LITTER, ROCK, TUFT, WILDFLOWER = 3, 4, 5, 6, 7, 8, 9


def _scatter(geom, per_m2, nrng, avoid=None, index=None):
    if geom is None or geom.is_empty:
        return []
    minx, minz, maxx, maxz = geom.bounds
    n = int((maxx - minx) * (maxz - minz) * per_m2)
    if n <= 0:
        return []
    xs = nrng.uniform(minx, maxx, n)
    zs = nrng.uniform(minz, maxz, n)
    keep = (index or Clip(geom)).contains_xy(xs, zs)
    if avoid is not None and not avoid.is_empty:
        sel = np.nonzero(keep)[0]
        bad = as_index(avoid).contains_xy(xs[sel], zs[sel])
        keep[sel[bad]] = False
    return list(zip(xs[keep].tolist(), zs[keep].tolist()))


def _filter_xy(index, pts):
    if not pts:
        return []
    a = np.array([(p[0], p[1]) for p in pts], dtype=float)
    ok = index.contains_xy(a[:, 0], a[:, 1])
    return [p for p, k in zip(pts, ok.tolist()) if k]


def _ring_walk(ring, step, jitter, rng):
    L = ring.length
    ts = []
    t = rng.uniform(0, step)
    while t < L:
        ts.append(t)
        t += step * rng.uniform(1.0 - jitter, 1.0 + jitter)
    if not ts:
        return []
    return [tuple(c) for c in shapely.get_coordinates(shapely.line_interpolate_point(ring, np.array(ts))).tolist()]


def gen_decor(edges, jr, sidewalks, land, parks, walk_union, bfoot, buildings, props, rng):
    import numpy as np
    nrng = np.random.default_rng(rng.randrange(1 << 30))
    out = []

    def add(x, z, kind):
        out.append([r2(x), r2(z), r2(rng.uniform(-math.pi, math.pi)), kind])

    side_ix = as_index(sidewalks)
    cands = []
    for e in edges:
        if e["w"] < 6.0 or e.get("rb"):
            continue
        g = LineString(e["pts"])
        L = g.length
        t = jr[e["a"]] + 13.0 + rng.uniform(0, 6)
        side = -1.0
        while t < L - jr[e["b"]] - 4.0:
            if rng.random() < 0.55:
                p0 = g.interpolate(t)
                p1 = g.interpolate(min(L, t + 0.5))
                dx, dz = p1.x - p0.x, p1.y - p0.y
                dl = math.hypot(dx, dz) or 1.0
                rx, rz = -dz / dl * side, dx / dl * side
                cands.append([(p0.x + rx * off, p0.y + rz * off, math.atan2(rx, rz))
                              for off in (e["w"] * 0.5 + 0.6, e["w"] * 0.5 + BAY_DEPTH + 0.6)])
            side = -side
            t += 52.0
    if cands:
        ring8 = [(math.cos(k * math.pi / 4) * 0.35, math.sin(k * math.pi / 4) * 0.35) for k in range(8)] + [(0.0, 0.0)]
        flat = [q for c in cands for q in c]
        xs = np.array([q[0] + dx for q in flat for dx, _ in ring8])
        zs = np.array([q[1] + dz for q in flat for _, dz in ring8])
        ok = iter(side_ix.contains_xy(xs, zs).reshape(len(flat), len(ring8)).all(axis=1).tolist())
        for c in cands:
            good = [q for q in c if next(ok)]
            if good:
                q = good[0]
                out.append([r2(q[0]), r2(q[1]), r2(q[2]), BIN])
    for p_ in props:
        if p_[3] == 0 and rng.random() < 0.5:
            a = p_[2]
            out.append([r2(p_[0] + math.cos(a) * 1.25), r2(p_[1] - math.sin(a) * 1.25), r2(a), BIN])

    yards = land.get("yards")
    if yards is not None and not yards.is_empty:
        yard_ix = Clip(yards)
        cands = []
        for b in buildings:
            if b["k"] in ("industrial", "hall", "barn"):
                continue
            ring = Polygon(b["ring"]).buffer(1.5, join_style="mitre").exterior
            chance = 0.5 if b["k"] in ("house", "farm") else 0.3
            for x, z in _ring_walk(ring, 2.6, 0.3, rng):
                if rng.random() < chance:
                    cands.append((x, z, BUSH))
            if b["k"] in ("house", "farm") and rng.random() < 0.45:
                ring2 = Polygon(b["ring"]).buffer(3.2, join_style="mitre").exterior
                for x, z in _ring_walk(ring2, 7.0, 0.4, rng):
                    if rng.random() < 0.35:
                        cands.append((x, z, FLOWERS))
        for x, z, k in _filter_xy(yard_ix, cands):
            add(x, z, k)
        for x, z in _scatter(yards, 1.0 / 260.0, nrng, bfoot.buffer(1.0), yard_ix):
            add(x, z, LITTER)
        for x, z in _scatter(yards, 1.0 / 380.0, nrng, bfoot.buffer(2.5), yard_ix):
            add(x, z, TUFT)
    for x, z in _scatter(sidewalks, 1.0 / 70.0, nrng, index=side_ix):
        add(x, z, LITTER)

    if parks is not None and not parks.is_empty:
        inner = parks.difference(walk_union.buffer(1.0)).difference(bfoot.buffer(1.5))
        inner_ix = Clip(inner)
        cands = []
        for poly in as_polys(parks):
            if poly.area < 300.0:
                continue
            for r_ in as_polys(poly.buffer(-1.4)):
                for x, z in _ring_walk(r_.exterior, 2.1, 0.15, rng):
                    if rng.random() < 0.6:
                        cands.append((x, z))
        for x, z in _filter_xy(inner_ix, cands):
            add(x, z, BUSH)
        for per, kind in ((330.0, FLOWERS), (160.0, BUSH), (60.0, TUFT), (120.0, WILDFLOWER)):
            for x, z in _scatter(inner, 1.0 / per, nrng, index=inner_ix):
                add(x, z, kind)

    grass = land.get("grass")
    wet = land.get("wetland")
    rural = unary_union([g_ for g_ in (grass, wet) if g_ is not None and not g_.is_empty])
    if not rural.is_empty:
        rural = rural.difference(parks.buffer(0.5)) if parks is not None and not parks.is_empty else rural
        rural_ix = Clip(rural)
        for per, kind in ((65.0, TUFT), (140.0, WILDFLOWER), (500.0, BUSH), (1400.0, ROCK)):
            for x, z in _scatter(rural, 1.0 / per, nrng, index=rural_ix):
                add(x, z, kind)
    forest = land.get("forest")
    if forest is not None and not forest.is_empty:
        for poly in as_polys(forest):
            if poly.area < 400.0:
                continue
            for x, z in _ring_walk(LineString(poly.exterior.coords), 4.5, 0.4, rng):
                if rng.random() < 0.55:
                    add(x + rng.uniform(-1.5, 1.5), z + rng.uniform(-1.5, 1.5), BUSH)
        forest_ix = Clip(forest)
        for x, z in _scatter(forest, 1.0 / 220.0, nrng, index=forest_ix):
            add(x, z, BUSH)
        for x, z in _scatter(forest, 1.0 / 90.0, nrng, index=forest_ix):
            add(x, z, TUFT)
    field = land.get("field")
    if field is not None and not field.is_empty:
        for x, z in _scatter(field, 1.0 / 2600.0, nrng):
            add(x, z, ROCK)
        for poly in as_polys(field):
            for x, z in _ring_walk(LineString(poly.exterior.coords), 3.0, 0.4, rng):
                if rng.random() < 0.5:
                    add(x, z, TUFT if rng.random() < 0.7 else WILDFLOWER)
    print("decor", len(out), flush=True)
    return out


GRAVE, GATE, FENCE, WALL, GRASS, TRASH_BAG, CONTAINER, HYDRANT, SHRINE, CARPET_BEATER, PLAYGROUND, HAY_BALE, \
    WOODPILE, POWER_POLE, SIGN, PALLET = range(10, 26)
PICKET, CROSS = 37, 38
VEG_BED, GREENHOUSE, WASH_LINE, DOGHOUSE, GARDEN_SET, RAIN_BARREL, COMPOST, SWING, GARDEN_DECO = range(40, 49)
GARDEN_NAMES = {VEG_BED: "veg_bed", GREENHOUSE: "greenhouse", WASH_LINE: "wash_line", DOGHOUSE: "doghouse", GARDEN_SET: "garden_set",
                RAIN_BARREL: "rain_barrel", COMPOST: "compost", SWING: "swing", GARDEN_DECO: "garden_deco"}
EXTRA_NAMES = {**GARDEN_NAMES, GRAVE: "grave", GATE: "gate", FENCE: "fence", WALL: "wall", GRASS: "grass", TRASH_BAG: "trash_bag",
               CONTAINER: "container", HYDRANT: "hydrant", SHRINE: "shrine", CARPET_BEATER: "carpet_beater",
               PLAYGROUND: "playground", HAY_BALE: "hay_bale", WOODPILE: "woodpile", POWER_POLE: "power_pole",
               SIGN: "sign", PALLET: "pallet", PICKET: "picket", CROSS: "cross", LITTER: "litter", BUSH: "bush"}
EXTRA_NAMES.update(plots_mod.GARAGE_NAMES)
EXTRA_NAMES.setdefault(26, "hedge")
BIN_SLATTED, BIN_HOODED, WHEELIE_120, WHEELIE_240, CONTAINER_1100, BILLBOARD, CITYLIGHT, FENCE_BANNER, \
    POSTER_COLUMN, NOTICE_BOARD, SIGN_DIRECTION, SIGN_B5, SIGN_B2, SIGN_B18, SIGN_B1, RAILING_YELLOW = range(54, 70)
EXTRA_NAMES.update({
    BIN_SLATTED: "bin_slatted", BIN_HOODED: "bin_hooded", WHEELIE_120: "wheelie_120", WHEELIE_240: "wheelie_240",
    CONTAINER_1100: "container_1100", BILLBOARD: "billboard", CITYLIGHT: "citylight", FENCE_BANNER: "fence_banner",
    POSTER_COLUMN: "poster_column", NOTICE_BOARD: "notice_board", SIGN_DIRECTION: "sign_direction", SIGN_B5: "sign_b5",
    SIGN_B2: "sign_b2", SIGN_B18: "sign_b18", SIGN_B1: "sign_b1", RAILING_YELLOW: "railing_yellow",
})
SOFT_EXTRA = (GRASS, TRASH_BAG, LITTER)


def _yaw_dir(dx, dz):
    return math.atan2(-dz, dx)


def _yaw_face(fx, fz):
    return math.atan2(fx, fz)


def _sections(ring, step=2.5):
    c = np.asarray(ring.coords, dtype=float)
    if len(c) < 2:
        return None
    d = c[1:] - c[:-1]
    ln = np.hypot(d[:, 0], d[:, 1])
    sel = ln >= 1.2
    if not sel.any():
        return None
    p, d, ln = c[:-1][sel], d[sel], ln[sel]
    ns = np.maximum(1, np.ceil(ln / step - 0.15).astype(int))
    rep = np.repeat(np.arange(len(ln)), ns)
    k = np.arange(int(ns.sum())) - np.repeat(np.cumsum(ns) - ns, ns)
    u = d[rep] / ln[rep][:, None]
    pos = p[rep] + u * ((k + 0.5) * (ln / ns)[rep])[:, None]
    return pos[:, 0], pos[:, 1], np.arctan2(-u[:, 1], u[:, 0])


GATE_POST = 1.6
DENSE_RADIUS = 30.0
DENSE_NEIGHBOURS = 6
DENSE_PLOT_OFFSET = 14.0
TOWN_FENCE_INSET = 2.7


def sections_flush(line, anchors, step=2.5, tol=0.02):
    c = np.asarray(line.coords, dtype=float)
    if len(c) < 2:
        return None
    fl_a = any(abs(math.hypot(c[0][0] - a[0], c[0][1] - a[1]) - GATE_POST) < tol for a in anchors)
    fl_b = any(abs(math.hypot(c[-1][0] - a[0], c[-1][1] - a[1]) - GATE_POST) < tol for a in anchors)
    xs, zs, ys = [], [], []
    last = len(c) - 2
    for i in range(len(c) - 1):
        d = c[i + 1] - c[i]
        ln = float(math.hypot(d[0], d[1]))
        if ln < 0.3:
            continue
        u = d / ln
        ns = max(1, int(math.ceil(ln / step - 0.15)))
        half = step * 0.5
        a_flush = fl_a and i == 0
        b_flush = fl_b and i == last
        if ns == 1:
            offs = [ln * 0.5 if a_flush == b_flush else (half if a_flush else ln - half)]
        else:
            lo = half if a_flush else ln / ns * 0.5
            hi = ln - half if b_flush else ln - ln / ns * 0.5
            offs = [lo + (hi - lo) * k / (ns - 1) for k in range(ns)]
        for o in offs:
            q = c[i] + u * o
            xs.append(q[0])
            zs.append(q[1])
            ys.append(math.atan2(-u[1], u[0]))
    if not xs:
        return None
    return np.array(xs), np.array(zs), np.array(ys)


def snap_gate_neighbours(fx, fz, fy, fid, isg, plots):
    reach = GATE_POST + 1.25
    for k in np.flatnonzero(isg).tolist():
        gx, gz, gy = float(fx[k]), float(fz[k]), float(fy[k])
        ux, uz = math.cos(gy), -math.sin(gy)
        near = np.flatnonzero((fid == fid[k]) & ~isg & (np.hypot(fx - gx, fz - gz) < reach + 1.2))
        for j in near.tolist():
            dx, dz = float(fx[j]) - gx, float(fz[j]) - gz
            along = dx * ux + dz * uz
            if abs(dx * uz - dz * ux) > 0.05 or abs(math.sin(float(fy[j]) - gy)) > 0.05 or abs(along) > reach + 1.0:
                continue
            sgn = 1.0 if along > 0 else -1.0
            nx, nz = gx + ux * reach * sgn, gz + uz * reach * sgn
            if plots[int(fid[k])].exterior.distance(Point(nx, nz)) < 0.1:
                fx[j], fz[j] = nx, nz


def _nearest_edge(tree, lines, xs, zs):
    pts = shapely.points(xs, zs)
    ii, ti = tree.query_nearest(pts, all_matches=False)
    idx = np.zeros(len(xs), dtype=int)
    idx[ii] = ti
    return idx, shapely.distance(pts, lines[idx])


def _rect_axes(ring):
    p = np.asarray(ring[:4], dtype=float)
    s01 = p[1] - p[0]
    s12 = p[2] - p[1]
    l01 = max(float(np.hypot(s01[0], s01[1])), 0.1)
    l12 = max(float(np.hypot(s12[0], s12[1])), 0.1)
    c = p.mean(axis=0)
    if l01 >= l12:
        return c, s01 / l01, s12 / l12, l01 * 0.5, l12 * 0.5
    return c, s12 / l12, s01 / l01, l12 * 0.5, l01 * 0.5


def _grave_grid(part, nrng):
    mrr = part.minimum_rotated_rectangle
    if mrr.geom_type != "Polygon":
        return None
    c = np.asarray(mrr.exterior.coords, dtype=float)[:4]
    e01, e12 = c[1] - c[0], c[2] - c[1]
    l01, l12 = max(float(np.hypot(*e01)), 0.1), max(float(np.hypot(*e12)), 0.1)
    if l01 >= l12:
        o, u, v, lu, lv = c[0], e01 / l01, e12 / l12, l01, l12
    else:
        o, u, v, lu, lv = c[1], e12 / l12, (c[0] - c[1]) / l01, l12, l01
    ni, nj = int(lu // 1.5), int(lv // 2.6)
    if ni < 1 or nj < 1:
        return None
    gi, gj = np.meshgrid(np.arange(ni), np.arange(nj))
    gi, gj = gi.ravel(), gj.ravel()
    keep = (gi % 9 < 7) & (gj % 7 != 6) & (nrng.random(gi.size) > 0.1)
    gi, gj = gi[keep], gj[keep]
    jit = nrng.uniform(-0.08, 0.08, (gi.size, 2))
    a = (gi + 0.5) * 1.5 + jit[:, 0] + (lu - ni * 1.5) * 0.5
    b = (gj + 0.5) * 2.6 + jit[:, 1] + (lv - nj * 2.6) * 0.5
    pts = o + u * a[:, None] + v * b[:, None]
    yaw = math.atan2(v[0], v[1]) + nrng.uniform(-0.04, 0.04, gi.size)
    return pts[:, 0], pts[:, 1], yaw


def _run_gates(onp, longest=3):
    gate = np.zeros(onp.size, dtype=bool)
    if onp.all() or not onp.any():
        return gate
    s = int(np.argmin(onp))
    r = np.roll(onp, -s)
    i, n = 0, r.size
    while i < n:
        if not r[i]:
            i += 1
            continue
        j = i
        while j < n and r[j]:
            j += 1
        if j - i <= longest:
            gate[(i + j - 1) // 2] = True
        i = j
    return np.roll(gate, s)


def _seg_lines(xs, zs, yaws, half):
    h = np.broadcast_to(np.asarray(half, dtype=float), np.shape(xs))
    dx, dz = np.cos(yaws) * h, -np.sin(yaws) * h
    return shapely.linestrings(np.stack([np.stack([xs - dx, zs - dz], 1), np.stack([xs + dx, zs + dz], 1)], 1))


def _seg_clear(lines, checks):
    ok = np.ones(len(lines), dtype=bool)
    for ix, d in checks:
        if ix is None or ix.tree is None or len(lines) == 0:
            continue
        ok[ix.tree.query(lines, predicate="dwithin", distance=d)[0]] = False
    return ok


SHIFTS = (0.35, -0.35, 0.7, -0.7)


def fit_sections(xs, zs, yaws, half, checks):
    xs, zs, yaws = np.array(xs, dtype=float), np.array(zs, dtype=float), np.asarray(yaws, dtype=float)
    ok = _seg_clear(_seg_lines(xs, zs, yaws, half), checks)
    for s in SHIFTS:
        bad = np.nonzero(~ok)[0]
        if bad.size == 0:
            break
        nx, nz = xs[bad] + np.cos(yaws[bad]) * s, zs[bad] - np.sin(yaws[bad]) * s
        h = half[bad] if np.ndim(half) else half
        fixed = _seg_clear(_seg_lines(nx, nz, yaws[bad], h), checks)
        xs[bad[fixed]], zs[bad[fixed]] = nx[fixed], nz[fixed]
        ok[bad[fixed]] = True
    return ok, xs, zs


def _plot_cells(polys, fenced, skip=(), tile=192.0, margin=26.0, step=2.0):
    px, pz, own = [], [], []
    for i, p in enumerate(polys):
        if p.is_empty or i in skip:
            continue
        ring = p.exterior
        k = max(4, int(math.ceil(ring.length / step)))
        c = shapely.get_coordinates(shapely.line_interpolate_point(ring, np.linspace(0.0, ring.length, k, endpoint=False)))
        px.append(c[:, 0])
        pz.append(c[:, 1])
        own.append(np.full(len(c), i))
    px, pz, own = np.concatenate(px), np.concatenate(pz), np.concatenate(own)
    ptree = STRtree(shapely.points(px, pz))
    tiles = {}
    for i in fenced:
        c = polys[i].centroid
        tiles.setdefault((int(c.x // tile), int(c.y // tile)), []).append(i)
    cells = {}
    for (tx, tz), idx in tiles.items():
        bx = box(tx * tile - margin, tz * tile - margin, (tx + 1) * tile + margin, (tz + 1) * tile + margin)
        sel = np.sort(ptree.query(bx))
        if len(sel) < 4:
            continue
        sites = shapely.points(px[sel], pz[sel])
        vor = shapely.get_parts(shapely.voronoi_polygons(shapely.multipoints(sites), extend_to=bx))
        stree = STRtree(sites)
        ci, pi = stree.query(vor, predicate="contains")
        mine = set(idx)
        groups = {}
        seen = set()
        for c_, p_ in zip(ci.tolist(), pi.tolist()):
            if c_ in seen:
                continue
            seen.add(c_)
            o = int(own[sel[p_]])
            if o in mine:
                groups.setdefault(o, []).append(vor[c_])
        for o, g in groups.items():
            try:
                cells[o] = shapely.union_all(g, grid_size=0.01)
            except shapely.errors.GEOSException:
                cells[o] = unary_union([c.buffer(0.002, quad_segs=1) for c in g]).buffer(-0.002, quad_segs=1)
    return cells


def house_plots(polys, fenced, offsets, forbid, urban_ix, others_ix, skip=()):
    cells = _plot_cells(polys, fenced, skip)
    out = {}

    def one(i):
        cell = cells.get(i)
        if cell is None:
            return None
        poly = polys[i]
        plot = cell.intersection(poly.buffer(offsets[i], join_style="mitre"))
        if plot.is_empty:
            return None
        bx = box(*plot.bounds).buffer(3.0)
        cut = []
        for ix, d in forbid:
            parts = ix.get(bx)
            if parts:
                cut.append(unary_union(parts).buffer(d, quad_segs=2))
        near_b = [polys[j] for j in others_ix.query(bx).tolist() if j != i]
        if near_b:
            cut.append(unary_union(near_b).buffer(0.4, quad_segs=2))
        parts = urban_ix.get(bx)
        if parts:
            plot = plot.intersection(unary_union(parts + [poly.buffer(0.5)]))
        if cut:
            plot = plot.difference(unary_union(cut))
        best, ba = None, 0.0
        for q in as_polys(plot):
            a = q.intersection(poly).area
            if a > ba:
                best, ba = q, a
        if best is None or ba < poly.area * 0.9:
            return None
        best = best.buffer(-0.3, join_style=2).buffer(0.3, join_style=2)
        best = max(as_polys(best), key=lambda q: q.area, default=None)
        if best is None or best.area < poly.area + 20.0:
            return None
        return Polygon(best.exterior).simplify(0.2)

    for i in fenced:
        try:
            res = one(i)
        except shapely.errors.GEOSException:
            res = None
        if res is not None:
            out[i] = res
    return out


SECTION_HALF = {GATE: 1.7, FENCE: 1.25, WALL: 1.25, PICKET: 1.25}


def section_filter(items, checks):
    idx = [i for i, it in enumerate(items) if it[3] in SECTION_HALF]
    if not idx:
        return items
    xs = np.array([items[i][0] for i in idx])
    zs = np.array([items[i][1] for i in idx])
    ys = np.array([items[i][2] for i in idx])
    half = np.array([SECTION_HALF[items[i][3]] for i in idx])
    ok, nx, nz = fit_sections(xs, zs, ys, half, checks)
    out = list(items)
    drop = set()
    for j, i in enumerate(idx):
        if ok[j]:
            out[i] = [r2(float(nx[j])), r2(float(nz[j]))] + list(items[i][2:])
        else:
            drop.add(i)
    print("section filter dropped", len(drop), "of", len(idx), flush=True)
    return [it for i, it in enumerate(out) if i not in drop]


GARDEN_FP = {VEG_BED: (2.5, 1.5), GREENHOUSE: (3.12, 1.62), WASH_LINE: (2.1, 0.6), DOGHOUSE: (1.48, 0.6), GARDEN_SET: (1.3, 1.3),
             RAIN_BARREL: (0.45, 0.49), COMPOST: (0.6, 0.6), SWING: (1.3, 0.85), GARDEN_DECO: (0.43, 0.4)}
GARDEN_MODE = {VEG_BED: "back", GREENHOUSE: "back", WASH_LINE: "back", DOGHOUSE: "gate", GARDEN_SET: "side", RAIN_BARREL: "house",
               COMPOST: "back", SWING: "side", GARDEN_DECO: "any"}
GARDEN_WEIGHT = {VEG_BED: 3.0, GREENHOUSE: 1.0, WASH_LINE: 2.5, DOGHOUSE: 2.0, GARDEN_SET: 2.5, RAIN_BARREL: 2.0, COMPOST: 2.0,
                 SWING: 1.2, GARDEN_DECO: 2.0}
GARDEN_MIN_AREA = {GREENHOUSE: 150.0, SWING: 110.0, VEG_BED: 40.0, GARDEN_SET: 50.0, WASH_LINE: 35.0}
GARDEN_MAX = {VEG_BED: 2, GREENHOUSE: 1, WASH_LINE: 1, DOGHOUSE: 1, GARDEN_SET: 1, RAIN_BARREL: 1, COMPOST: 1, SWING: 1, GARDEN_DECO: 2}
GARDEN_KINDS = tuple(sorted(GARDEN_FP))
VILLAGE_YARD_KINDS = (VEG_BED, WASH_LINE, DOGHOUSE, COMPOST, RAIN_BARREL)
GARDEN_CLEAR = {k_: max(v_) for k_, v_ in GARDEN_FP.items()}
GARDEN_CLEAR[SWING] = 1.6
GARDEN_FP.update(plots_mod.FP)
GARDEN_MODE.update(plots_mod.MODE)
GARDEN_WEIGHT.update(plots_mod.WEIGHT)
GARDEN_MAX.update(plots_mod.MAX)
GARDEN_CLEAR.update({k_: max(v_) for k_, v_ in plots_mod.FP.items()})


REMOTE_RADIUS = 45.0
REMOTE_NEIGHBOURS = 4
REMOTE_BOOST = {VEG_BED: 2.5, WASH_LINE: 1.8, DOGHOUSE: 1.6, COMPOST: 1.6, RAIN_BARREL: 1.5, GARDEN_SET: 1.4}


def remote_bias(bias):
    out = {"w": {}, "max": {}, "n": 1.0, "cap": 5}
    if bias is not None:
        out.update(bias)
        out["w"] = dict(bias["w"])
        out["max"] = dict(bias["max"])
    for k_, m_ in REMOTE_BOOST.items():
        w_ = out["w"].get(k_, 1.0)
        if w_ > 0.0:
            out["w"][k_] = w_ * m_
    out["max"][VEG_BED] = max(out["max"].get(VEG_BED, 0), 3)
    out["n"] *= 1.6
    out["cap"] = max(out["cap"], 6)
    return out


def _item_poly(x, z, yaw, hx, hz):
    c, s = math.cos(yaw), math.sin(yaw)
    return Polygon([(x + c * lx + s * lz, z - s * lx + c * lz) for lx, lz in ((-hx, -hz), (hx, -hz), (hx, hz), (-hx, hz))])


def yard_items(plot, house, others, gate, avoid, front, check, seed_pt, kinds, max_n, bias=None):
    if plot.area < 45.0:
        return []
    c = house.centroid
    r = random.Random(int(abs(seed_pt[0]) * 100) * 100019 + int(abs(seed_pt[1]) * 100) + 41)
    cut = [house.buffer(1.2, join_style=2)] + [o.buffer(1.2, join_style=2) for o in others]
    cut += [Point(x, z).buffer(rr, quad_segs=3) for x, z, rr in avoid]
    if gate is not None:
        cut.append(Point(gate[0], gate[1]).buffer(3.5, quad_segs=3))
        if math.hypot(gate[0] - c.x, gate[1] - c.y) > 1.0:
            cut.append(LineString([gate, (c.x, c.y)]).buffer(1.2, cap_style=2))
    mult, bmax, nmul, cap, messy = {}, {}, 1.0, 5, False
    if bias is not None:
        mult, bmax, nmul, cap, messy = bias["w"], bias["max"], bias["n"], bias["cap"], bool(bias.get("messy"))
        if bias.get("block") is not None:
            cut.append(bias["block"])
        kinds = tuple(k_ for k_ in tuple(kinds) + tuple(bias.get("extra", ())) if mult.get(k_, 1.0) > 0.0)
        if not kinds:
            return []
    inner = plot.buffer(-1.0, join_style=2)
    free = inner.difference(unary_union(cut)) if not inner.is_empty else inner
    area = free.area
    if area < 20.0:
        return []
    n = min(max_n, cap, int(area / 60.0 * r.uniform(0.5, 1.2) * nmul + r.random()))
    if n <= 0:
        return []
    mrr = house.minimum_rotated_rectangle
    if mrr.geom_type != "Polygon":
        return []
    _, ul, us, _, _ = _rect_axes(list(mrr.exterior.coords))
    yaws = (_yaw_dir(ul[0], ul[1]), _yaw_dir(us[0], us[1]))
    if front is None:
        front = (0.0, 1.0)
    back = (-front[0], -front[1])
    lat = (-back[1], back[0])
    pool = [k_ for k_ in kinds]
    used = {}
    out = []
    shapely.prepare(free)
    while len(out) < n and pool:
        weights = [GARDEN_WEIGHT[k_] * mult.get(k_, 1.0) for k_ in pool]
        kind = r.choices(pool, weights)[0]
        if used.get(kind, 0) >= bmax.get(kind, GARDEN_MAX[kind]) or free.area < GARDEN_MIN_AREA.get(kind, 0.0):
            pool.remove(kind)
            continue
        hx, hz = GARDEN_FP[kind]
        var = None
        if kind == GARDEN_SET:
            var = r.randrange(6)
        elif kind == SWING:
            var = 1 if r.random() < 0.4 else 0
            if var:
                hx = hz = 1.6
        elif kind == GARDEN_DECO:
            var = r.randrange(3)
        minx, minz, maxx, maxz = free.bounds
        px = np.array([r.uniform(minx, maxx) for _ in range(160)])
        pz = np.array([r.uniform(minz, maxz) for _ in range(160)])
        good = np.nonzero(shapely.contains_xy(free, px, pz))[0][:40]
        mode = GARDEN_MODE[kind]
        best, best_s = None, -1e9
        for gi in good.tolist():
            x, z = float(px[gi]), float(pz[gi])
            if kind == DOGHOUSE:
                yaw = _yaw_dir(front[0], front[1]) + r.choice((0.0, 0.0, math.pi * 0.5, -math.pi * 0.5))
            elif kind in (GARDEN_SET, GARDEN_DECO, RAIN_BARREL):
                yaw = r.uniform(-math.pi, math.pi)
            else:
                yaw = yaws[r.randrange(2)] + r.choice((0.0, math.pi))
            if messy:
                yaw += r.uniform(-0.35, 0.35)
            poly = _item_poly(x, z, yaw, hx, hz)
            if not shapely.contains(free, poly):
                continue
            if check is not None:
                cx_ = np.array([x] + [p_[0] for p_ in poly.exterior.coords[:4]])
                cz_ = np.array([z] + [p_[1] for p_ in poly.exterior.coords[:4]])
                if not check(cx_, cz_).all():
                    continue
            rx, rz = x - c.x, z - c.y
            dep = rx * back[0] + rz * back[1]
            lt = abs(rx * lat[0] + rz * lat[1])
            if mode == "back":
                s_ = dep + r.uniform(-2.0, 2.0)
            elif mode == "side":
                s_ = 0.6 * lt + 0.25 * dep + r.uniform(-1.5, 1.5)
            elif mode == "gate" and gate is not None:
                s_ = -math.hypot(x - gate[0], z - gate[1]) + r.uniform(-1.0, 1.0)
            elif mode == "house":
                s_ = -math.hypot(rx, rz) + r.uniform(-0.5, 0.5)
            else:
                s_ = r.uniform(0.0, 1.0)
            if s_ > best_s:
                best, best_s = (x, z, yaw, poly), s_
        if best is None:
            pool.remove(kind)
            continue
        x, z, yaw, poly = best
        used[kind] = used.get(kind, 0) + 1
        out.append([r2(x), r2(z), r2(yaw), kind] + ([var] if var is not None else []))
        free = free.difference(poly.buffer(0.5, join_style=2))
        shapely.prepare(free)
        if free.is_empty:
            break
    return out


def yard_greenery(plot, house, gate):
    c = house.centroid
    r = random.Random(int(abs(c.x) * 100) * 100003 + int(abs(c.y) * 100) + 7)
    bushes, trees = [], []
    inner = max(as_polys(plot.buffer(-0.9, join_style=2)), key=lambda q: q.area, default=None)
    if inner is not None:
        ring = inner.exterior
        near_house = house.buffer(1.6)
        t = r.uniform(0.0, 4.0)
        while t < ring.length and len(bushes) < 7:
            p = ring.interpolate(t)
            t += r.uniform(5.0, 9.0)
            if r.random() < 0.45 or near_house.contains(p):
                continue
            if gate is not None and math.hypot(p.x - gate[0], p.y - gate[1]) < 3.5:
                continue
            bushes.append((p.x, p.y, r.uniform(-math.pi, math.pi)))
    free = max(as_polys(plot.difference(house.buffer(3.0))), key=lambda q: q.area, default=None)
    if free is not None and free.area >= 110.0:
        circ = shapely.maximum_inscribed_circle(free, 0.5)
        if circ.length >= 3.2:
            ctr = circ.coords[0]
            trees.append([r2(ctr[0]), r2(ctr[1]), r2(r.uniform(1.9, 2.7)), FRUIT])
    return bushes, trees


def gen_extra(edges, nodes, deg, jr, wmax, land, urban, sidewalks, band, walk_paths, bfoot, buildings, cemeteries,
              roads_union, water, roads_z, seed, plaza_geoms=(), plot_model=None, pin_zone=None):
    rng = random.Random(seed + 11)
    nrng = np.random.default_rng(seed + 11)
    hard, soft = [], []
    counts = {}

    def emit(kind, xs, zs, yaws):
        xs = np.atleast_1d(np.asarray(xs, dtype=float))
        if xs.size == 0:
            return
        zs = np.atleast_1d(np.asarray(zs, dtype=float))
        yaws = np.broadcast_to(np.asarray(yaws, dtype=float), xs.shape)
        dst = soft if kind in SOFT_EXTRA else hard
        dst.extend([r2(x), r2(z), r2(y), kind] for x, z, y in zip(xs.tolist(), zs.tolist(), yaws.tolist()))
        counts[kind] = counts.get(kind, 0) + int(xs.size)

    hz = [roads_z, as_index(water), Near(as_index(bfoot), 0.3)]
    side_ix = as_index(sidewalks)
    road_ix = as_index(roads_union)
    water_ix = as_index(water)
    bf_ix = as_index(bfoot)
    urban_ix_c = as_index(urban)
    plaza_ix = [as_index(g_) for g_ in plaza_geoms if g_ is not None and not g_.is_empty]
    seg_checks = [(road_ix, 0.4), (side_ix, 0.05), (water_ix, 0.5), (bf_ix, 0.3)] + [(ix, 0.05) for ix in plaza_ix]
    nosw_checks = [c_ for c_ in seg_checks if c_[0] is not side_ix]
    yards = land.get("yards")
    yard_ix = as_index(yards) if yards is not None and not yards.is_empty else None
    urban_ix = as_index(urban)
    elines = np.array([LineString(e["pts"]) for e in edges], dtype=object)
    etree = STRtree(elines)

    def ok(xs, zs):
        return ~inside_any(hz, xs, zs)

    def valid(xs, zs):
        m = ok(xs, zs) & ~side_ix.contains_xy(xs, zs)
        if yard_ix is not None:
            m &= yard_ix.contains_xy(xs, zs)
        return m

    cem = cemeteries
    grave_parts = []
    if cem is not None and not cem.is_empty:
        zone = cem.buffer(15.0)
        cem = cem.difference(roads_union.intersection(zone).buffer(1.0, quad_segs=2))
        cem = cem.difference(band.intersection(zone).buffer(0.3, quad_segs=2))
        cem = cem.difference(water.intersection(zone)).difference(bfoot.intersection(zone).buffer(0.8, quad_segs=2))
        on_walk = Near(as_index(walk_paths.intersection(zone)), 0.3)
        paved = sidewalks.intersection(zone).buffer(1.25, quad_segs=2)
        near_b18 = Near(as_index(bfoot), 1.8)
        for poly in as_polys(cem):
            if poly.area < 150.0:
                continue
            sec = _sections(LineString(poly.exterior.coords))
            if sec is not None:
                sx, sz, sy = sec
                onp = on_walk.contains_xy(sx, sz)
                cm, cx2, cz2 = fit_sections(sx, sz, sy, 1.25, seg_checks)
                wm, wx2, wz2 = fit_sections(sx, sz, sy, 1.25, nosw_checks)
                m = np.where(onp, wm, cm)
                sx, sz, sy, onp = np.where(onp, wx2, cx2)[m], np.where(onp, wz2, cz2)[m], sy[m], onp[m]
                if sx.size:
                    isg = _run_gates(onp)
                    if not isg.any():
                        _, dd = _nearest_edge(etree, elines, sx, sz)
                        dd[onp] = np.inf
                        order = np.argsort(dd)
                        gates = []
                        if dd[order[0]] < 60.0:
                            gates.append(int(order[0]))
                            if rng.random() < 0.6:
                                for i in order[1:].tolist():
                                    if dd[i] > dd[gates[0]] + 40.0:
                                        break
                                    if math.hypot(sx[i] - sx[gates[0]], sz[i] - sz[gates[0]]) > 30.0:
                                        gates.append(i)
                                        break
                        isg[gates] = True
                    keep = ~isg & ~onp
                    emit(GATE, sx[isg], sz[isg], sy[isg])
                    emit(WALL, sx[keep], sz[keep], sy[keep])
            for part in as_polys(poly.buffer(-1.8, join_style="mitre")):
                if part.area < 60.0:
                    continue
                got = False
                for sub in as_polys(part.difference(shapely.clip_by_rect(paved, *part.bounds))):
                    if sub.area < 15.0:
                        continue
                    grid = _grave_grid(sub, nrng)
                    if grid is None:
                        continue
                    gx, gz, gy = grid
                    m = Clip(sub).contains_xy(gx, gz) & ok(gx, gz) & ~near_b18.contains_xy(gx, gz)
                    if m.any():
                        emit(GRAVE, gx[m], gz[m], gy[m])
                        got = True
                if got:
                    grave_parts.append(part)
    cem_zone = unary_union(grave_parts) if grave_parts else Polygon()
    print("extra cemeteries", len(grave_parts), flush=True)

    all_polys, fenced, offsets = [], [], {}
    cands = []
    weeds = []
    play_c = []
    for bi, b in enumerate(buildings):
        k = b["k"]
        ring = b["ring"]
        c, ul, us, hl, hs = _rect_axes(ring)
        poly = Polygon(ring)
        all_polys.append(poly if poly.is_valid else max(as_polys(poly.buffer(0)), key=lambda q: q.area, default=Polygon()))
        if k in ("house", "farm"):
            if not b.get("v") and not b.get("row") and rng.random() < 0.7 and poly.area >= 25.0:
                offsets[bi] = rng.uniform(4.0, 6.0)
                fenced.append(bi)
            if rng.random() < 0.3:
                sg = rng.choice((-1.0, 1.0))
                q = c + us * sg * (hs + 2.4) + ul * rng.uniform(-hl * 0.5, hl * 0.5)
                cands.append((q[0], q[1], _yaw_dir(ul[0], ul[1]), WOODPILE))
            wchance = 0.3
        elif k == "blok":
            if rng.random() < 0.6:
                sg = rng.choice((-1.0, 1.0))
                base = c + ul * sg * (hl + rng.uniform(3.5, 6.0)) + us * rng.uniform(-hs * 0.5, hs * 0.5)
                n = rng.choice((2, 3))
                y = _yaw_dir(us[0], us[1])
                for i in range(n):
                    q = base + us * (i - (n - 1) * 0.5) * 1.8
                    cands.append((q[0], q[1], y, CONTAINER))
                if rng.random() < 0.7:
                    q = base + us * ((n - 1) * 0.9 + 1.5) + ul * sg * 0.4
                    cands.append((q[0], q[1], rng.uniform(-math.pi, math.pi), TRASH_BAG))
            if rng.random() < 0.35:
                sg = rng.choice((-1.0, 1.0))
                q = c + us * sg * (hs + rng.uniform(8.0, 12.0)) + ul * rng.uniform(-hl * 0.6, hl * 0.6)
                cands.append((q[0], q[1], _yaw_dir(ul[0], ul[1]), CARPET_BEATER))
            if rng.random() < 0.2:
                sg = rng.choice((-1.0, 1.0))
                q = c + us * sg * (hs + rng.uniform(10.0, 14.0)) + ul * rng.uniform(-hl * 0.6, hl * 0.6)
                play_c.append((q[0], q[1], ul[0], ul[1]))
            wchance = 0.12
        elif k in ("hall", "shop", "industrial"):
            if rng.random() < 0.5:
                sg = rng.choice((-1.0, 1.0))
                q = c + us * sg * (hs + 2.5) + ul * rng.uniform(-hl * 0.7, hl * 0.7)
                cands.append((q[0], q[1], _yaw_dir(ul[0], ul[1]), PALLET))
            if rng.random() < 0.3:
                sg = rng.choice((-1.0, 1.0))
                q = c + ul * sg * (hl + 2.6) + us * rng.uniform(-hs * 0.6, hs * 0.6)
                cands.append((q[0], q[1], _yaw_dir(us[0], us[1]), CONTAINER))
            wchance = 0.15
        else:
            wchance = 0.12
        for x, z in _ring_walk(poly.buffer(0.8, join_style="mitre").exterior, 3.5, 0.4, rng):
            if rng.random() < wchance:
                weeds.append((x, z))
    print("extra buildings", len(buildings), flush=True)

    ytrees = []
    yprops = []
    gardens = Polygon()

    def garden_ok(xs, zs):
        return ok(xs, zs) & ~side_ix.contains_xy(xs, zs)

    if fenced:
        dense_tree = STRtree(np.array(all_polys, dtype=object))
        for bi in fenced:
            near_n = len(dense_tree.query(all_polys[bi].centroid.buffer(DENSE_RADIUS)))
            if near_n - 1 >= DENSE_NEIGHBOURS:
                offsets[bi] = DENSE_PLOT_OFFSET
        forbid = [(road_ix, 0.5), (side_ix, 0.2), (water_ix, 0.6)] + [(ix, 0.2) for ix in plaza_ix]
        shed_ids = {bi for bi, b in enumerate(buildings) if b.get("shed")}
        plots = house_plots(all_polys, fenced, offsets, forbid, urban_ix_c, STRtree(np.array(all_polys, dtype=object)), shed_ids)
        gardens = unary_union(list(plots.values())) if plots else Polygon()
        if plot_model is not None:
            plot_model.assign(buildings, all_polys, plots, pin_zone)
        order = sorted(plots)
        rtree = STRtree([plots[i].exterior for i in order])
        fx_l, fz_l, fy_l, fid_l = [], [], [], []
        for n_, i in enumerate(order):
            ring = plots[i].exterior
            near = [order[j] for j in rtree.query(ring.buffer(0.1)).tolist() if order[j] < i]
            line = ring
            if near:
                try:
                    line = ring.difference(unary_union([plots[j].exterior for j in near]).buffer(0.08, quad_segs=1))
                except shapely.errors.GEOSException:
                    line = ring
            for part in lines_of(line):
                sec = _sections(part)
                if sec is not None:
                    fx_l.append(sec[0])
                    fz_l.append(sec[1])
                    fy_l.append(sec[2])
                    fid_l.append(np.full(len(sec[0]), i))
        if fx_l:
            fx, fz, fy, fid = np.concatenate(fx_l), np.concatenate(fz_l), np.concatenate(fy_l), np.concatenate(fid_l)
            keep, fx, fz = fit_sections(fx, fz, fy, 1.25, seg_checks)
            cx_ = np.array([all_polys[i].centroid.x for i in order])
            cz_ = np.array([all_polys[i].centroid.y for i in order])
            ne, _ = _nearest_edge(etree, elines, cx_, cz_)
            pos = {i: n_ for n_, i in enumerate(order)}
            frontage = elines[ne[[pos[i] for i in fid.tolist()]]]
            dd = shapely.distance(shapely.points(fx, fz), frontage)
            candidates = np.flatnonzero(keep & (dd < 40.0))
            gok, gx_, gz_ = fit_sections(fx[candidates], fz[candidates], fy[candidates], 1.7, seg_checks)
            btree = STRtree(all_polys)
            plot_tree = STRtree(list(plots.values()))
            selected = set()
            isg = np.zeros(fx.size, dtype=bool)
            for j in np.argsort(dd[candidates], kind="stable"):
                k = candidates[j]
                owner = int(fid[k])
                if not gok[j] or owner in selected:
                    continue
                p = Point(gx_[j], gz_[j])
                if fencefix.yard_frontage(p, fy[k], owner, all_polys, btree, plots[owner], frontage[k], plot_tree):
                    selected.add(owner)
                    isg[k] = True
                    fx[k], fz[k] = gx_[j], gz_[j]
            snap_gate_neighbours(fx, fz, fy, fid, isg, plots)
            emit(GATE, fx[isg], fz[isg], fy[isg])
            fm = keep & ~isg
            fm_e = fm.copy()
            fkind = np.full(fx.size, FENCE)
            fyaw = fy.copy()
            if plot_model is not None:
                tier_arr = np.full(len(buildings), -1)
                style_arr = np.full(len(buildings), FENCE)
                for i_ in order:
                    b_ = buildings[i_]
                    if "wt" in b_:
                        c_ = all_polys[i_].centroid
                        tier_arr[i_] = b_["wt"]
                        style_arr[i_] = plot_model.fence_style((c_.x, c_.y), b_["wt"], b_["ar"])
                ft = tier_arr[fid]
                fkind = np.where(ft >= 0, style_arr[fid], FENCE)
                for j_ in np.flatnonzero(fm & (ft == 0)).tolist():
                    fl_, yj_ = plot_model.fence_flaw(fx[j_], fz[j_], 0)
                    if fl_:
                        fm_e[j_] = False
                    elif yj_:
                        fyaw[j_] += yj_
            for kd_ in sorted(set(fkind[fm_e].tolist())):
                sel_ = fm_e & (fkind == kd_)
                emit(kd_, fx[sel_], fz[sel_], fyaw[sel_])
            sel = fm & (nrng.random(fx.size) < 0.25)
            side = nrng.choice((-0.4, 0.4), int(sel.sum()))
            along = nrng.uniform(-1.0, 1.0, int(sel.sum()))
            yy = fy[sel]
            gx = fx[sel] + np.cos(yy) * along + np.sin(yy) * side
            gz = fz[sel] - np.sin(yy) * along + np.cos(yy) * side
            emit(GRASS, gx, gz, nrng.uniform(-math.pi, math.pi, gx.size))
            gates = {int(f): (float(x), float(z)) for f, x, z in zip(fid[isg].tolist(), fx[isg].tolist(), fz[isg].tolist())}
            for i in order:
                yb, yt = yard_greenery(plots[i], all_polys[i], gates.get(i))
                if yb:
                    emit(BUSH, [q[0] for q in yb], [q[1] for q in yb], [q[2] for q in yb])
                ytrees.extend(yt)
                if plots[i].area < 45.0:
                    continue
                cc = all_polys[i].centroid
                gate_i = gates.get(i)
                if gate_i is not None and math.hypot(gate_i[0] - cc.x, gate_i[1] - cc.y) > 0.5:
                    front = (gate_i[0] - cc.x, gate_i[1] - cc.y)
                else:
                    ln = elines[int(etree.query_nearest(cc)[0])]
                    pt = ln.interpolate(ln.project(cc))
                    front = (pt.x - cc.x, pt.y - cc.y)
                fl = math.hypot(front[0], front[1])
                front = (front[0] / fl, front[1] / fl) if fl > 0.1 else None
                others = [all_polys[j] for j in btree.query(plots[i].buffer(3.0)).tolist() if j != i and not all_polys[j].is_empty]
                avoid = [(q[0], q[1], 1.3) for q in yb] + [(q[0], q[1], q[2] * 0.95 + 0.3) for q in yt]
                bias_i, site_i, tier_i = None, None, 0
                if plot_model is not None and "wt" in buildings[i] and not (pin_zone is not None and pin_zone.intersects(plots[i])):
                    tier_i, ar_i = buildings[i]["wt"], buildings[i]["ar"]
                    prng = plot_model.rng(cc.x, cc.y, 2)
                    bias_i = plot_model.bias(ar_i, tier_i, bool(buildings[i].get("v")))
                    probe_block = unary_union([plot_tree.geometries[j] for j in plot_tree.query(plots[i].buffer(2.5)).tolist()
                                               if plot_tree.geometries[j] is not plots[i]] + others)
                    site_i = plot_model.plan_garage(prng, plots[i], all_polys[i], others, gate_i, front, elines[int(etree.query_nearest(cc)[0])],
                                                    garden_ok, avoid, tier_i, ar_i, buildings[i]["k"] == "farm", probe_block)
                    if site_i is not None:
                        bias_i["block"] = site_i["block"]
                        yprops.append(site_i["item"])
                        for gx0, gz0, gy0 in site_i["gates"]:
                            emit(GATE, gx0, gz0, gy0)
                        plot_model.add_drive(site_i["drive"], site_i.get("rec"))
                n_y = len(yprops)
                max_y = 5
                if len(btree.query(cc.buffer(REMOTE_RADIUS))) <= REMOTE_NEIGHBOURS:
                    bias_i = remote_bias(bias_i)
                    max_y = 6
                yprops.extend(yard_items(plots[i], all_polys[i], others, gate_i, avoid, front, garden_ok, (cc.x, cc.y), GARDEN_KINDS, max_y, bias_i))
                if bias_i is not None:
                    dav = avoid + [(q[0], q[1], max(GARDEN_FP[q[3]]) + 0.4) for q in yprops[n_y:]]
                    yprops.extend(plot_model.plan_decor(prng, plots[i], all_polys[i], others, gate_i, elines[int(etree.query_nearest(cc)[0])],
                                                        garden_ok, dav, tier_i, bool(buildings[i].get("v")),
                                                        site_i["block"] if site_i is not None else None))
            for it in yprops:
                counts[it[3]] = counts.get(it[3], 0) + 1
        print("extra plots", len(plots), "of", len(fenced), flush=True)
    elif plot_model is not None:
        plot_model.assign(buildings, all_polys, {}, pin_zone)
    print("extra fences", counts.get(FENCE, 0), flush=True)

    if cands:
        a = np.array([(q[0], q[1]) for q in cands])
        m = valid(a[:, 0], a[:, 1])
        for kind in set(q[3] for q in cands):
            sel = [i for i, q in enumerate(cands) if q[3] == kind and m[i]]
            emit(kind, [cands[i][0] for i in sel], [cands[i][1] for i in sel], [cands[i][2] for i in sel])
    if play_c:
        probes = [(0.0, 0.0), (1.4, 0.0), (-1.4, 0.0), (0.0, 2.6), (0.0, -2.6)]
        a = np.array(play_c)
        ok_all = np.ones(len(a), dtype=bool)
        for px_, pz_ in probes:
            xs = a[:, 0] + a[:, 2] * px_ - a[:, 3] * pz_
            zs = a[:, 1] + a[:, 3] * px_ + a[:, 2] * pz_
            ok_all &= valid(xs, zs)
        emit(PLAYGROUND, a[ok_all, 0], a[ok_all, 1], np.arctan2(-a[ok_all, 3], a[ok_all, 2]))
    if weeds:
        a = np.array(weeds)
        emit(GRASS, a[:, 0], a[:, 1], nrng.uniform(-math.pi, math.pi, len(a)))
    print("extra blocks", flush=True)

    hyd = []
    for e in edges:
        if e["w"] < 6.0 or e.get("rb"):
            continue
        g = LineString(e["pts"])
        L = g.length
        t = jr[e["a"]] + 10.0 + rng.uniform(0, 70)
        while t < L - jr[e["b"]] - 6.0:
            p0 = g.interpolate(t)
            p1 = g.interpolate(min(L, t + 0.5))
            dx, dz = p1.x - p0.x, p1.y - p0.y
            dl = math.hypot(dx, dz) or 1.0
            sd = rng.choice((-1.0, 1.0))
            rx, rz = -dz / dl * sd, dx / dl * sd
            hyd.append([(p0.x + rx * off, p0.y + rz * off) for off in (e["w"] * 0.5 + 0.6, e["w"] * 0.5 + BAY_DEPTH + 0.6)])
            t += rng.uniform(70.0, 110.0)
    if hyd:
        ring8 = [(math.cos(k * math.pi / 4) * 0.3, math.sin(k * math.pi / 4) * 0.3) for k in range(8)] + [(0.0, 0.0)]
        flat = [q for c_ in hyd for q in c_]
        xs = np.array([q[0] + dx for q in flat for dx, _ in ring8])
        zs = np.array([q[1] + dz for q in flat for _, dz in ring8])
        good = side_ix.contains_xy(xs, zs).reshape(len(flat), len(ring8)).all(axis=1).tolist()
        it = iter(good)
        hyx, hyz = [], []
        for c_ in hyd:
            g_ = [q for q in c_ if next(it)]
            if g_:
                hyx.append(g_[0][0])
                hyz.append(g_[0][1])
        emit(HYDRANT, hyx, hyz, nrng.uniform(-math.pi, math.pi, len(hyx)))

    arms = {}
    for ei, e in enumerate(edges):
        if e.get("rb"):
            continue
        arms.setdefault(e["a"], []).append((ei, 0))
        arms.setdefault(e["b"], []).append((ei, 1))

    def arm_pts(ei, end, s):
        g = elines[ei]
        L = g.length
        s = min(s, L)
        if end == 0:
            return g.interpolate(s), g.interpolate(min(L, s + 0.8))
        return g.interpolate(L - s), g.interpolate(max(0.0, L - s - 0.8))

    sg_x, sg_z, sg_y = [], [], []
    sh_x, sh_z, sh_y = [], [], []
    for node, lst in arms.items():
        if deg.get(node, 0) < 3:
            continue
        for ei, end in lst:
            if rng.random() >= 0.35:
                continue
            t = jr[node] + 4.0
            if elines[ei].length < t + 3.0:
                continue
            a, b = arm_pts(ei, end, t)
            dx, dz = b.x - a.x, b.y - a.y
            dl = math.hypot(dx, dz)
            if dl < 0.1:
                continue
            dx, dz = dx / dl, dz / dl
            off = edges[ei]["w"] * 0.5
            sg_x.append([a.x + dz * (off + o_) for o_ in (1.2, 1.9, 2.6)])
            sg_z.append([a.y - dx * (off + o_) for o_ in (1.2, 1.9, 2.6)])
            sg_y.append(_yaw_face(dx, dz))
        if rng.random() < 0.25:
            angs = []
            for ei, end in lst:
                a, b = arm_pts(ei, end, 5.0)
                angs.append(math.atan2(b.y - a.y, b.x - a.x))
            angs.sort()
            best, bg = 0.0, -1.0
            for i, an in enumerate(angs):
                nx_ = angs[(i + 1) % len(angs)] + (math.tau if i == len(angs) - 1 else 0.0)
                if nx_ - an > bg:
                    bg = nx_ - an
                    best = an + (nx_ - an) * 0.5
            r_ = wmax[node] * 0.5 + 3.5
            nx, nz = nodes[node]
            sh_x.append(nx + math.cos(best) * r_)
            sh_z.append(nz + math.sin(best) * r_)
            sh_y.append(_yaw_face(-math.cos(best), -math.sin(best)))
    if sg_x:
        cx_, cz_ = np.array(sg_x), np.array(sg_z)
        good = np.stack([~(Near(road_ix, 1.4).contains_xy(cx_[:, k_], cz_[:, k_]) | Near(bf_ix, 0.5).contains_xy(cx_[:, k_], cz_[:, k_]))
                         for k_ in range(cx_.shape[1])], axis=1)
        pick = good.argmax(axis=1)
        has = good.any(axis=1)
        rows = np.arange(len(pick))
        sg_x, sg_z = cx_[rows, pick][has].tolist(), cz_[rows, pick][has].tolist()
        sg_y = np.array(sg_y)[has].tolist()
    emit(SIGN, sg_x, sg_z, sg_y)
    if sh_x:
        m = ~urban_ix.contains_xy(np.array(sh_x), np.array(sh_z))
        emit(SHRINE, np.array(sh_x)[m], np.array(sh_z)[m], np.array(sh_y)[m])
    print("extra junctions", flush=True)

    pole_c, trash_c = [], []
    for e in edges:
        w = e["w"]
        if e.get("rb") or w >= 9.0:
            continue
        g = LineString(e["pts"])
        L = g.length
        t0, t1 = jr[e["a"]] + 5.0, L - jr[e["b"]] - 5.0
        if t1 - t0 < 8.0:
            continue
        side = rng.choice((-1.0, 1.0))
        ts = np.arange(t0 + rng.uniform(0, 30.0), t1, 30.0)
        if ts.size:
            p0 = shapely.get_coordinates(shapely.line_interpolate_point(g, ts))
            p1 = shapely.get_coordinates(shapely.line_interpolate_point(g, np.minimum(ts + 0.5, L)))
            d = p1 - p0
            dl = np.maximum(np.hypot(d[:, 0], d[:, 1]), 1e-6)
            nx, nz = -d[:, 1] / dl * side, d[:, 0] / dl * side
            off = w * 0.5 + 2.5
            pole_c.append(np.stack([p0[:, 0] + nx * off, p0[:, 1] + nz * off, np.arctan2(-nz, nx)], axis=1))
        for _ in range(int(L / 120.0 + rng.random())):
            t = rng.uniform(t0, t1)
            p0 = g.interpolate(t)
            p1 = g.interpolate(min(L, t + 0.5))
            dx, dz = p1.x - p0.x, p1.y - p0.y
            dl = math.hypot(dx, dz) or 1.0
            sd = rng.choice((-1.0, 1.0))
            off = w * 0.5 + rng.uniform(1.0, 3.0)
            trash_c.append((p0.x - dz / dl * sd * off, p0.y + dx / dl * sd * off, rng.uniform(-math.pi, math.pi),
                            TRASH_BAG if rng.random() < 0.75 else LITTER))
    if pole_c:
        a = np.concatenate(pole_c)
        m = ~urban_ix.contains_xy(a[:, 0], a[:, 1])
        emit(POWER_POLE, a[m, 0], a[m, 1], a[m, 2])
    if trash_c:
        a = np.array([(q[0], q[1]) for q in trash_c])
        m = ~urban_ix.contains_xy(a[:, 0], a[:, 1])
        for kind in (TRASH_BAG, LITTER):
            sel = [i for i, q in enumerate(trash_c) if m[i] and q[3] == kind]
            emit(kind, [trash_c[i][0] for i in sel], [trash_c[i][1] for i in sel], [trash_c[i][2] for i in sel])
    print("extra rural", flush=True)

    field = land.get("field")
    if field is not None and not field.is_empty:
        field_ix = as_index(field)
        hay = []
        gpts = []
        for poly in as_polys(field):
            a_ = poly.area
            if a_ < 6000.0:
                continue
            n = int(a_ / 30000.0 + rng.random())
            if n <= 0:
                continue
            inner = max(as_polys(poly.buffer(-4.0)), key=lambda q: q.area, default=None)
            if inner is None:
                continue
            ring = inner.exterior
            for _ in range(n):
                q = ring.interpolate(rng.uniform(0, ring.length))
                base = rng.uniform(-math.pi, math.pi)
                placed = []
                for _i in range(rng.randint(3, 8)):
                    for _try in range(6):
                        x = q.x + rng.uniform(-3.5, 3.5)
                        z = q.y + rng.uniform(-3.5, 3.5)
                        if all(math.hypot(x - px, z - pz) > 1.9 for px, pz in placed):
                            placed.append((x, z))
                            break
                hay.extend((x, z, base + rng.uniform(-0.3, 0.3)) for x, z in placed)
        if hay:
            a = np.array(hay)
            m = field_ix.contains_xy(a[:, 0], a[:, 1]) & ok(a[:, 0], a[:, 1])
            emit(HAY_BALE, a[m, 0], a[m, 1], a[m, 2])
        for poly in as_polys(field):
            for x, z in _ring_walk(LineString(poly.exterior.coords), 6.0, 0.4, rng):
                if rng.random() < 0.5:
                    gpts.append((x + rng.uniform(-1.0, 1.0), z + rng.uniform(-1.0, 1.0)))
        if gpts:
            a = np.array(gpts)
            emit(GRASS, a[:, 0], a[:, 1], nrng.uniform(-math.pi, math.pi, len(a)))
    forest = land.get("forest")
    if forest is not None and not forest.is_empty:
        gpts = []
        for poly in as_polys(forest):
            if poly.area < 400.0:
                continue
            for x, z in _ring_walk(LineString(poly.exterior.coords), 8.0, 0.4, rng):
                if rng.random() < 0.5:
                    gpts.append((x + rng.uniform(-1.5, 1.5), z + rng.uniform(-1.5, 1.5)))
        if gpts:
            a = np.array(gpts)
            emit(GRASS, a[:, 0], a[:, 1], nrng.uniform(-math.pi, math.pi, len(a)))
    parks = land.get("park")
    for layer, per in (("grass", 150.0), ("wetland", 60.0)):
        g_ = land.get(layer)
        if g_ is None or g_.is_empty:
            continue
        pts = _scatter(g_, 1.0 / per, nrng, avoid=parks, index=as_index(g_))
        if pts:
            a = np.array(pts)
            emit(GRASS, a[:, 0], a[:, 1], nrng.uniform(-math.pi, math.pi, len(a)))
    print("extra", {EXTRA_NAMES[k]: v for k, v in sorted(counts.items())}, flush=True)
    return hard, soft, cem_zone, ytrees, gardens, yprops


class Zone:
    def __init__(self, polys):
        polys = [p for p in polys if p is not None and not p.is_empty]
        self.parts = np.array(polys, dtype=object)
        self.tree = STRtree(polys) if polys else None

    @staticmethod
    def roads(edges, nodes, wmax, deg, extra, more=()):
        lines = [LineString(ed["pts"]) for ed in edges]
        polys = list(shapely.buffer(np.array(lines, dtype=object), np.array([ed["w"] * 0.5 + extra for ed in edges]),
                                    quad_segs=3, cap_style="flat"))
        polys += [Point(nodes[i]).buffer(wmax[i] * 0.5 + extra, quad_segs=4) for i, c in deg.items() if c >= 2]
        polys += [g.buffer(extra, quad_segs=2) for g in more]
        return Zone(polys)

    def contains_xy(self, xs, zs):
        return tree_contains(self.tree, xs, zs)


def tree_contains(tree, xs, zs):
    out = np.zeros(len(xs), dtype=bool)
    if tree is None or len(xs) == 0:
        return out
    for i in range(0, len(xs), 400000):
        pts = shapely.points(xs[i:i + 400000], zs[i:i + 400000])
        hit = tree.query(pts, predicate="intersects")
        out[i + hit[0]] = True
    return out


_CLIPS = {}


class Near:
    def __init__(self, index, dist):
        self.tree = index.tree
        self.dist = dist

    def contains_xy(self, xs, zs):
        out = np.zeros(len(xs), dtype=bool)
        if self.tree is None or len(xs) == 0:
            return out
        for i in range(0, len(xs), 400000):
            pts = shapely.points(xs[i:i + 400000], zs[i:i + 400000])
            hit = self.tree.query(pts, predicate="dwithin", distance=self.dist)
            out[i + hit[0]] = True
        return out


def as_index(z):
    if isinstance(z, (Zone, Clip, Near)):
        return z
    hit = _CLIPS.get(id(z))
    if hit is not None and hit[0] is z:
        return hit[1]
    c = Clip(z)
    _CLIPS[id(z)] = (z, c)
    return c


def inside_any(zones, xs, zs):
    out = np.zeros(len(xs), dtype=bool)
    for z in zones:
        if z is None:
            continue
        out |= as_index(z).contains_xy(xs, zs)
    return out


def clean_items(items, zone, label):
    if not items:
        return items
    zones = zone if isinstance(zone, (list, tuple)) else [zone]
    xy = np.array([(it[0], it[1]) for it in items], dtype=float)
    bad = inside_any(zones, xy[:, 0], xy[:, 1])
    out = [it for it, b in zip(items, bad.tolist()) if not b]
    print("removed %d %s on roads" % (len(items) - len(out), label), flush=True)
    return out


WATER_FREE_PROPS = {6, 7, 8, 9, 11, 12, 13, 14, 15, 26, 27, 37}


def _dwithin_mask(ix, pts, dist):
    out = np.zeros(len(pts), dtype=bool)
    if ix.tree is None or len(pts) == 0:
        return out
    out[ix.tree.query(pts, predicate="dwithin", distance=dist)[0]] = True
    return out


def clearance_filter(trees, props, water, roads_union, junctions, decks):
    water_ix = as_index(water)
    road_ix = as_index(roads_union)
    deck_ix = Clip(unary_union(decks)) if decks else None
    n_t, n_p = len(trees), len(props)
    if trees:
        t = np.array([(a[0], a[1], a[2]) for a in trees], dtype=float)
        pts = shapely.points(t[:, 0], t[:, 1])
        bad = _dwithin_mask(water_ix, pts, np.maximum(1.5, 0.5 * t[:, 2]))
        need = np.full(len(trees), 1.5)
        if junctions:
            jt = STRtree(shapely.points(junctions))
            near = np.unique(jt.query(pts, predicate="dwithin", distance=15.0)[0])
            need[near] = np.maximum(1.5, t[near, 2] + 0.3)
        bad |= _dwithin_mask(road_ix, pts, need)
        trees = [a for a, b in zip(trees, bad.tolist()) if not b]
    if props:
        xy = np.array([(a[0], a[1]) for a in props], dtype=float)
        kind = np.array([a[3] for a in props])
        pts = shapely.points(xy[:, 0], xy[:, 1])
        dist = np.full(len(props), 1.2)
        fount = kind == 27
        if fount.any():
            dist[fount] = [props[i][4] + 0.5 if len(props[i]) > 4 else 2.0 for i in np.nonzero(fount)[0]]
        check = ~np.isin(kind, list(WATER_FREE_PROPS - {27}))
        bad = _dwithin_mask(water_ix, pts, dist) & check
        if fount.any():
            inside = _dwithin_mask(water_ix, pts, 0.0)
            bad &= ~(fount & inside)
        if deck_ix is not None:
            bad &= ~deck_ix.contains_xy(xy[:, 0], xy[:, 1])
        sign = kind == SIGN
        if sign.any():
            bad |= sign & _dwithin_mask(road_ix, pts, 1.2)
        props = [a for a, b in zip(props, bad.tolist()) if not b]
    print("clearance removed trees", n_t - len(trees), "props", n_p - len(props), flush=True)
    return trees, props


def pole_clearance_filter(trees, props, power_chunks, signals, edges, jr):
    poles = [Point(p[:2]) for p in props if p[3] in (1, 2, POWER_POLE, SIGN, 33)]
    for (cx, cz), chunk in power_chunks.items():
        poles.extend(Point(cx * CHUNK + p[0], cz * CHUNK + p[1]) for p in chunk["poles"])
    signal_nodes = {node: set(signal["nodes"]) for signal in signals for node in signal["nodes"]}
    for edge in edges:
        for start, end, reverse in ((edge["a"], edge["b"], False), (edge["b"], edge["a"], True)):
            if end not in signal_nodes or start in signal_nodes[end] or edge.get("ow", 0) == (1 if reverse else -1):
                continue
            line = LineString(edge["pts"] if reverse else edge["pts"][::-1])
            trim = min(jr[end] + 3.2, max(0.0, line.length - 1.0))
            a, b = line.interpolate(trim), line.interpolate(trim + 1.0)
            dx, dz = b.x - a.x, b.y - a.y
            length = math.hypot(dx, dz) or 1.0
            nx, nz = dz / length, -dx / length
            offset = edge["w"] * 0.5 + 0.9
            poles.append(LineString([(a.x + nx * d, a.y + nz * d) for d in (offset, offset + 4.5)]))
    kept = trees
    if poles and trees:
        crowns = np.array([t[2] for t in trees])
        points = shapely.points([t[:2] for t in trees])
        hit = STRtree(poles).query(points, predicate="dwithin", distance=np.maximum(1.8, 0.95 * crowns + 0.6))
        dropped = set(hit[0].tolist())
        kept = [tree for i, tree in enumerate(trees) if i not in dropped]
    print("pole clearance trees moved", 0, "removed", len(trees) - len(kept), flush=True)
    return kept


def gen_trees(land, blocked, buildings, edges, urban, rng, water_near):
    trees = []
    bunion = Clip(unary_union([Polygon(b["ring"]).buffer(1.2) for b in buildings]) if buildings else Polygon())
    blocked = [as_index(z) for z in blocked]
    forest_types = sorted(land.get("forest_types", {}).items(), key=lambda pair: isinstance(pair[0], int))
    forest_types = [(profile, as_index(geom)) for profile, geom in forest_types]
    specs = [("forest", 5.0, 1.0, 0), ("grass", 11.0, 0.35, 1), ("wetland", 9.0, 0.4, 1), ("bog", 9.0, 0.1, 1), ("yards", 13.0, 0.3, 1),
             ("park", 8.0, 0.45, 1)]
    nrng = np.random.default_rng(rng.randrange(1 << 30))
    for layer, step, chance, var in specs:
        area = land.get(layer)
        if area is None or area.is_empty:
            continue
        minx, minz, maxx, maxz = area.bounds
        area = as_index(area)
        xs = np.arange(minx, maxx, step)
        for z0 in np.arange(minz, maxz, step * 256):
            zs = np.arange(z0, min(maxz, z0 + step * 256), step)
            gx, gz = np.meshgrid(xs, zs)
            gx, gz = gx.ravel(), gz.ravel()
            sel = nrng.random(gx.size) < chance
            px = gx[sel] + nrng.uniform(-step * 0.45, step * 0.45, int(sel.sum()))
            pz = gz[sel] + nrng.uniform(-step * 0.45, step * 0.45, int(sel.sum()))
            ok = area.contains_xy(px, pz)
            px, pz = px[ok], pz[ok]
            ok = ~inside_any(blocked, px, pz)
            ok &= ~bunion.contains_xy(px, pz)
            px, pz = px[ok], pz[ok]
            lo, hi = (2.2, 4.0) if var == 0 else (1.8, 3.2)
            ss = nrng.uniform(lo, hi, px.size)
            picks = [tree_roll(x, z) for x, z in zip(px, pz)]
            if layer == "forest":
                mixed = FOREST_MIX["mixed"]
                kinds = [mixed[pick % len(mixed)] for pick in picks]
                for profile, index in forest_types:
                    for i in np.flatnonzero(index.contains_xy(px, pz)):
                        if isinstance(profile, int):
                            kinds[i] = profile
                        else:
                            mix = FOREST_MIX[profile]
                            kinds[i] = mix[picks[i] % len(mix)]
            elif layer in ("wetland", "bog"):
                kinds = [WILLOW if pick % 4 else POPLAR for pick in picks]
            elif layer == "yards":
                kinds = [FRUIT] * len(picks)
            else:
                kinds = [OPEN_MIX[pick % len(OPEN_MIX)] for pick in picks]
            for i in np.flatnonzero(water_near.contains_xy(px, pz)):
                if layer != "forest" or picks[i] % 3 == 0:
                    kinds[i] = WILLOW
            trees.extend([r2(a), r2(b), r2(c), kind] for a, b, c, kind in zip(px.tolist(), pz.tolist(), ss.tolist(), kinds))
        print("trees", layer, len(trees), flush=True)
    cand = []
    for e in edges:
        if e["w"] < 7.0:
            continue
        g = LineString(e["pts"])
        L = g.length
        t = 5.0
        while t < L - 5.0:
            p0 = g.interpolate(t)
            p1 = g.interpolate(t + 1.0)
            ang = math.atan2(p1.y - p0.y, p1.x - p0.x)
            for side in (-1, 1):
                off = e["w"] * 0.5 + max(SIDEWALK * 0.55, 1.7)
                cand.append((p0.x - math.sin(ang) * side * off, p0.y + math.cos(ang) * side * off, rng.uniform(1.6, 2.4)))
            t += rng.uniform(9.0, 13.0)
    if cand:
        c = np.array(cand, dtype=float)
        ok = Clip(urban).contains_xy(c[:, 0], c[:, 1]) & ~bunion.contains_xy(c[:, 0], c[:, 1])
        trees.extend([r2(x), r2(z), r2(sz), STREET_MIX[tree_roll(x, z) % len(STREET_MIX)]]
                     for (x, z, sz), k in zip(cand, ok.tolist()) if k)
    return trees


def dijkstra(edges, start, goal):
    adj = {}
    cls_cost = {"motorway": 1.0, "trunk": 1.0, "primary": 1.0, "secondary": 1.05, "tertiary": 1.3,
                "residential": 2.2, "unclassified": 2.0, "living_street": 4.0}
    for ei, e in enumerate(edges):
        ln = LineString(e["pts"]).length * cls_cost.get(e["cls"], 2.5)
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
    if goal not in prev:
        return None
    path = []
    cur = goal
    while cur != start:
        u, ei, rev = prev[cur]
        pts = edges[ei]["pts"]
        seg = list(reversed(pts)) if rev else list(pts)
        path = seg[:-1] + path if path else seg
        cur = u
    return path


def main_component(edges):
    adj = {}
    for e in edges:
        adj.setdefault(e["a"], set()).add(e["b"])
        adj.setdefault(e["b"], set()).add(e["a"])
    seen, best = set(), set()
    for s0 in adj:
        if s0 in seen:
            continue
        comp, stack = {s0}, [s0]
        seen.add(s0)
        while stack:
            u = stack.pop()
            for v in adj[u]:
                if v not in seen:
                    seen.add(v)
                    comp.add(v)
                    stack.append(v)
        if len(comp) > len(best):
            best = comp
    return best


BUS_CLS = {"motorway": 1.0, "trunk": 1.0, "primary": 1.0, "secondary": 1.0, "tertiary": 1.15,
           "unclassified": 2.5, "residential": 3.5, "motorway_link": 1.2, "trunk_link": 1.2,
           "primary_link": 1.2, "secondary_link": 1.3}
BUS_MIN_W = 6.0
BUS_RADIUS = 11.0


def _heading(pts, at_end):
    if at_end:
        q = pts[-1]
        p = pts[-2]
        for p in reversed(pts[:-1]):
            if math.hypot(q[0] - p[0], q[1] - p[1]) > 4.0:
                break
        return math.atan2(q[1] - p[1], q[0] - p[0])
    p = pts[0]
    q = pts[1]
    for q in pts[1:]:
        if math.hypot(q[0] - p[0], q[1] - p[1]) > 4.0:
            break
    return math.atan2(q[1] - p[1], q[0] - p[0])


def _turn(h0, h1):
    return abs((h1 - h0 + math.pi) % (2 * math.pi) - math.pi)


def bus_path(edges, start, goal, start_heading=None, avoid=frozenset(), end_heading=None):
    adj = {}
    for ei, e in enumerate(edges):
        if e["w"] < BUS_MIN_W or e["cls"] not in BUS_CLS:
            continue
        g = e["pts"]
        real = LineString(g).length
        ln = real * BUS_CLS[e["cls"]] * (4.0 if ei in avoid else 1.0)
        bwd = list(reversed(g))
        short = real < 10.0
        adj.setdefault(e["a"], []).append((e["b"], ln, ei, False, _heading(g, False), None if short else _heading(g, True)))
        adj.setdefault(e["b"], []).append((e["a"], ln, ei, True, _heading(bwd, False), None if short else _heading(bwd, True)))
    if start not in adj:
        return None
    best = {}
    prev = {}
    pq = []
    for v, w, ei, rev, h_in, h_out in adj[start]:
        t = 0.0 if start_heading is None else _turn(start_heading, h_in)
        if t > 1.9:
            continue
        cost = w + 30.0 * (t / 1.57) ** 2
        st = (v, ei)
        if cost < best.get(st, 1e18):
            best[st] = cost
            prev[st] = (None, ei, rev)
            heapq.heappush(pq, (cost, v, ei, h_in if h_out is None else h_out))
    final = None
    while pq:
        d, u, e_in, h = heapq.heappop(pq)
        if d > best.get((u, e_in), 1e18):
            continue
        if u == goal and (end_heading is None or _turn(h, end_heading) < 1.9):
            final = (u, e_in)
            break
        for v, w, ei, rev, h_in, h_out in adj.get(u, []):
            if ei == e_in:
                continue
            t = _turn(h, h_in)
            if t > 1.9:
                continue
            nd = d + w + 30.0 * (t / 1.57) ** 2
            st = (v, ei)
            if nd < best.get(st, 1e18):
                best[st] = nd
                prev[st] = ((u, e_in), ei, rev)
                heapq.heappush(pq, (nd, v, ei, h if h_out is None else h_out))
    if final is None:
        return None
    path, used = [], set()
    st = final
    while st is not None:
        p_st, ei, rev = prev[st]
        g = edges[ei]["pts"]
        seg = list(reversed(g)) if rev else list(g)
        path = seg[:-1] + path if path else seg
        used.add(ei)
        st = p_st
    return path, used


def _dejog(pts, tol=7.0):
    pts = [tuple(p) for p in pts]
    changed = True
    while changed and len(pts) > 3:
        changed = False
        out = [pts[0]]
        for i in range(1, len(pts)):
            p = pts[i]
            q = out[-1]
            if math.hypot(p[0] - q[0], p[1] - q[1]) < tol and i < len(pts) - 1 and len(out) > 1:
                out[-1] = ((p[0] + q[0]) * 0.5, (p[1] + q[1]) * 0.5)
                changed = True
            else:
                out.append(p)
        pts = out
    return [list(p) for p in LineString(pts).simplify(3.0).coords]


def _arc(b, d1, d2, th, radius, l1, l2):
    t = min(radius * math.tan(th / 2.0), 0.48 * l1, 0.48 * l2)
    p0 = (b[0] - d1[0] * t, b[1] - d1[1] * t)
    p1 = (b[0] + d2[0] * t, b[1] + d2[1] * t)
    n = max(2, int(th / 0.15))
    out = []
    for k in range(n + 1):
        u = k / n
        q0 = (p0[0] + (b[0] - p0[0]) * u, p0[1] + (b[1] - p0[1]) * u)
        q1 = (b[0] + (p1[0] - b[0]) * u, b[1] + (p1[1] - b[1]) * u)
        out.append((q0[0] + (q1[0] - q0[0]) * u, q0[1] + (q1[1] - q0[1]) * u))
    return out


def _fillet(pts, radius, area=None):
    if len(pts) < 3:
        return pts
    out = [pts[0]]
    for i in range(1, len(pts) - 1):
        a, b, c = pts[i - 1], pts[i], pts[i + 1]
        l1 = math.hypot(b[0] - a[0], b[1] - a[1])
        l2 = math.hypot(c[0] - b[0], c[1] - b[1])
        if l1 < 1e-6 or l2 < 1e-6:
            continue
        d1 = ((b[0] - a[0]) / l1, (b[1] - a[1]) / l1)
        d2 = ((c[0] - b[0]) / l2, (c[1] - b[1]) / l2)
        th = _turn(math.atan2(d1[1], d1[0]), math.atan2(d2[1], d2[0]))
        if th < 0.12:
            out.append(b)
            continue
        arc = None
        for r in (radius, radius * 0.8, radius * 0.65, radius * 0.5, radius * 0.35, radius * 0.2):
            cand = _arc(b, d1, d2, th, r, l1, l2)
            if area is None or area.contains(LineString(cand)):
                arc = cand
                break
        out.extend(arc if arc is not None else [b])
    out.append(pts[-1])
    return [list(p) for p in out]


def _min_radius(pts, step=1.5, span=4):
    g = LineString(pts)
    n = int(g.length / step)
    q = [g.interpolate(i * step) for i in range(n + 1)]
    hs = [math.atan2(q[i + 1].y - q[i].y, q[i + 1].x - q[i].x) for i in range(n)]
    best = 1e9
    for i in range(span, len(hs) - span):
        d = _turn(hs[i - span], hs[i + span])
        if d > 1e-3:
            best = min(best, step * 2 * span / d)
    return best


def build_bus_route(nodes, edges, stops, spawn):
    if not stops:
        return None
    comp = sorted(main_component(edges))
    ntree = STRtree([Point(nodes[i]) for i in comp])
    bus_edges = [e for e in edges if e["w"] >= BUS_MIN_W and e["cls"] in BUS_CLS]
    bus_union = unary_union([LineString(e["pts"]) for e in bus_edges])
    prepare(bus_union)
    road_area = unary_union([LineString(e["pts"]).buffer(e["w"] * 0.5 - 0.5) for e in edges if e["w"] >= 5.0])
    prepare(road_area)
    road_full = unary_union([LineString(e["pts"]).buffer(e["w"] * 0.5) for e in edges])
    prepare(road_full)
    ok_stops = [s for s in stops if bus_union.distance(Point(s["pos"])) < 9.0]

    def near_node(p):
        return comp[int(ntree.nearest(Point(p)))]

    ok_stops.sort(key=lambda s: math.hypot(s["pos"][0] - spawn[0], s["pos"][1] - spawn[1]))
    results = []
    rejected = {}
    for start in ok_stops[:12]:
        cand = [s for s in ok_stops
                if 400 < math.hypot(s["pos"][0] - start["pos"][0], s["pos"][1] - start["pos"][1]) < 1400]
        a = near_node(start["pos"])
        for target in cand[:40]:
            b = near_node(target["pos"])
            r1 = bus_path(edges, a, b)
            if not r1 or len(r1[0]) < 3:
                continue
            there, used = r1
            r2_ = bus_path(edges, b, a, _heading(there, True), frozenset(used), _heading(there, False))
            if not r2_:
                continue
            straight = math.hypot(target["pos"][0] - start["pos"][0], target["pos"][1] - start["pos"][1])
            loop = _dejog(there + r2_[0][1:])
            if loop[0] == loop[-1]:
                loop = loop[:-1]
            smooth = _fillet([loop[-1]] + loop + [loop[0]], BUS_RADIUS, road_area)[1:-1]
            smooth.append(list(smooth[0]))
            min_r = _min_radius(smooth + smooth[1:20])
            if min_r < 6.2:
                rejected.setdefault("radius", []).append(r2(min_r))
                continue
            line = LineString(smooth)
            if not 2000.0 < line.length < 6000.0:
                continue
            found = []
            for s_ in ok_stops:
                p = Point(s_["pos"])
                if line.distance(p) < 9.0:
                    found.append((line.project(p), s_["name"]))
            found.sort()
            dedup = []
            for d, n in found:
                if not dedup or d - dedup[-1][0] > 150.0:
                    dedup.append((d, n))
            if len(dedup) < 4:
                rejected["stops"] = rejected.get("stops", 0) + 1
                continue
            score = line.length / (2.0 * straight) + math.hypot(start["pos"][0] - spawn[0], start["pos"][1] - spawn[1]) / 400.0
            results.append((score + 8.0 / min_r, line, dedup))
    if not results:
        print("bus route rejected", rejected, flush=True)
        return None
    score, line, dedup = min(results, key=lambda r: r[0])
    n = max(2, int(line.length / 3.0))
    line = LineString([line.interpolate(i * line.length / n).coords[0] for i in range(n)] + [line.coords[0]])
    cs = list(line.coords)
    widths = []
    for i, c in enumerate(cs):
        a = cs[max(i - 1, 0)]
        b = cs[min(i + 1, len(cs) - 1)]
        dl = math.hypot(b[0] - a[0], b[1] - a[1]) or 1.0
        nx, nz = -(b[1] - a[1]) / dl, (b[0] - a[0]) / dl
        t = 0.0
        while t < 8.0 and road_full.contains(Point(c[0] + nx * (t + 0.25), c[1] + nz * (t + 0.25))):
            t += 0.25
        widths.append(r2(t * 2.0))
    print("bus loop", r2(line.length), "m, stops", len(dedup), "score", r2(score), flush=True)
    return {"id": "bus_100", "name": "100", "loop": True,
            "pts": [[r2(x), r2(z)] for x, z in line.coords],
            "w": widths,
            "stops": [{"d": r2(d), "name": n} for d, n in dedup]}


def bus_only(region_dir):
    with open(os.path.join(region_dir, "region.json"), encoding="utf-8") as f:
        region = json.load(f)
    with open(os.path.join(region_dir, "roads.json"), encoding="utf-8") as f:
        roads = json.load(f)
    route = build_bus_route(roads["nodes"], roads["edges"], region["bus_stops"], region["spawn"])
    region["bus_routes"] = [route] if route else []
    with open(os.path.join(region_dir, "region.json"), "w", encoding="utf-8") as f:
        json.dump(region, f, separators=(",", ":"), ensure_ascii=False)
    print("bus route", None if route is None else (len(route["pts"]), len(route["stops"])), flush=True)


class Clip:
    def __init__(self, g, max_pts=3000):
        parts = []
        stack = as_polys(g)
        while stack:
            p = stack.pop()
            if p.is_empty or p.area < 1e-4:
                continue
            if shapely.get_num_coordinates(p) <= max_pts:
                parts.append(p)
                continue
            minx, minz, maxx, maxz = p.bounds
            if maxx - minx >= maxz - minz:
                m = (minx + maxx) * 0.5
                if maxx - minx > CHUNK * 2:
                    m = round(m / CHUNK) * CHUNK
                halves = (box(minx - 1, minz - 1, m, maxz + 1), box(m, minz - 1, maxx + 1, maxz + 1))
            else:
                m = (minz + maxz) * 0.5
                if maxz - minz > CHUNK * 2:
                    m = round(m / CHUNK) * CHUNK
                halves = (box(minx - 1, minz - 1, maxx + 1, m), box(minx - 1, m, maxx + 1, maxz + 1))
            if min(maxx - minx, maxz - minz) < 0.5 and max(maxx - minx, maxz - minz) < 0.5:
                parts.append(p)
                continue
            for h in halves:
                stack.extend(as_polys(p.intersection(h)))
        self.parts = np.array(parts, dtype=object)
        self.tree = STRtree(parts) if parts else None

    def get(self, bx):
        if self.tree is None:
            return []
        idx = self.tree.query(bx)
        if len(idx) == 0:
            return []
        out = []
        for g in shapely.intersection(self.parts[idx], bx):
            out.extend(as_polys(g))
        return out

    def contains_xy(self, xs, zs):
        return tree_contains(self.tree, xs, zs)


def splat_class(g, r, min_area, min_hole):
    if g.is_empty:
        return g
    g = g.buffer(r, quad_segs=2).buffer(-2.0 * r, quad_segs=2).buffer(r, quad_segs=2)
    out = []
    for p in as_polys(g):
        if p.area >= min_area:
            out.append(Polygon(p.exterior, [h for h in p.interiors if Polygon(h).area >= min_hole]))
    return unary_union(out) if out else Polygon()


def splat_png(area_box, ox, oz, classes):
    size = int(CHUNK)
    chans = []
    for g in classes:
        img = Image.new("L", (size, size), 0)
        dr = ImageDraw.Draw(img)
        for p in (g.get(area_box) if isinstance(g, Clip) else as_polys(g.intersection(area_box))):
            dr.polygon([(x - ox, z - oz) for x, z in p.exterior.coords], fill=255)
            for h in p.interiors:
                dr.polygon([(x - ox, z - oz) for x, z in h.coords], fill=0)
        chans.append(img.filter(ImageFilter.GaussianBlur(1.2)))
    buf = io.BytesIO()
    Image.merge("RGB", chans[:3]).save(buf, "PNG", optimize=True)
    return base64.b64encode(buf.getvalue()).decode("ascii")


def minimap_png(path, bounds, land, urban, roads_union, buildings, water, mpp=2.0):
    minx, minz, maxx, maxz = bounds
    mpp = max(mpp, float(math.ceil(max(maxx - minx, maxz - minz) / 4096.0)))
    W, H = int((maxx - minx) / mpp) + 1, int((maxz - minz) / mpp) + 1
    bg = (88, 112, 66)
    img = Image.new("RGB", (W, H), bg)
    dr = ImageDraw.Draw(img)

    def P(x, z):
        return (x - minx) / mpp, (z - minz) / mpp

    def fill(g, col):
        mask = Image.new("L", (W, H), 0)
        md = ImageDraw.Draw(mask)
        for p in sorted(as_polys(g), key=lambda q: -q.area):
            md.polygon([P(x, z) for x, z in p.exterior.coords], fill=255)
            for h in p.interiors:
                md.polygon([P(x, z) for x, z in h.coords], fill=0)
        img.paste(col, (0, 0, W, H), mask)

    fill(land["field"], (150, 142, 92))
    for col_, g_ in land.get("crop_fill", ()):
        fill(g_, col_)
    fill(land["forest"], (46, 74, 40))
    fill(land.get("marsh", Polygon()), (84, 108, 80))
    fill(urban, (120, 122, 112))
    fill(water, (52, 86, 120))
    for b in buildings:
        dr.polygon([P(x, z) for x, z in b["ring"]], fill=(170, 164, 148))
    fill(roads_union, (232, 228, 216))
    img.save(path)
    return {"origin": [r2(minx), r2(minz)], "mpp": mpp, "size": [W, H]}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--buildings", default="")
    ap.add_argument("--out", required=True)
    ap.add_argument("--region", required=True)
    ap.add_argument("--bbox", default="", help="south,west,north,east")
    ap.add_argument("--own-bbox", default="", help="owned south,west,north,east inside --bbox")
    ap.add_argument("--boundary", default="", help="name of the boundary relation in --src")
    ap.add_argument("--spawn", required=True, help="lat,lon")
    ap.add_argument("--seed", type=int, default=2027)
    ap.add_argument("--stage-cache", action="store_true")
    ap.add_argument("--bus-only", action="store_true")
    ap.add_argument("--signals", default="")
    ap.add_argument("--lod1", default="")
    ap.add_argument("--landmarks", default="")
    ap.add_argument("--villages", default="")
    ap.add_argument("--village-roads", default="")
    ap.add_argument("--parkdetail", default="")
    ap.add_argument("--plazas", default="")
    ap.add_argument("--pins", default=None, help="directory of pinned spots, default tools/osm/pins when it exists, empty = off")
    ap.add_argument("--fields", action="store_true")
    ap.add_argument("--cityfill", action=argparse.BooleanOptionalAction, default=True)
    ap.add_argument("--sites", action=argparse.BooleanOptionalAction, default=True)
    ap.add_argument("--roadclean", action=argparse.BooleanOptionalAction, default=True)
    ap.add_argument("--site-source", default="", help="local extract_sites.py output")
    ap.add_argument("--parking-source", default="", help="additional OSM geometry for parking and access")
    ap.add_argument("--cityprune", action=argparse.BooleanOptionalAction, default=True)
    ap.add_argument("--water", default="")
    ap.add_argument("--walk-stage", action="store_true", help="stop after writing walks.json.gz")
    ap.add_argument("--walk-only", action="store_true", help="rebuild walks.json.gz from the cached walk inputs")
    args = ap.parse_args()
    extra_layers = {}
    chunk_hooks = []
    region_hooks = []
    if args.bus_only:
        bus_only(os.path.join(args.out, args.region))
        return
    out_dir = os.path.join(args.out, args.region)
    walk_cache = os.path.join(os.path.dirname(args.src), "walkin_%s.pkl" % args.region)
    if args.walk_only:
        with open(walk_cache, "rb") as f:
            walk_in = pickle.load(f)
        walk_data, _, _ = build_walks(**walk_in)
        n = write_walks(os.path.join(out_dir, "walks.json.gz"), walk_data)
        print("walks.json", round(n / 1e6, 2), "MB raw", flush=True)
        return

    with open(args.src, encoding="utf-8") as f:
        elements = json.load(f)["elements"]

    places_real = []
    for el in elements:
        if el["type"] == "node" and "place" in el.get("tags", {}) and el["tags"].get("name"):
            t = el["tags"]
            x, z = to_real(el["lat"], el["lon"])
            try:
                pop = int(float(t.get("population", "0").replace(" ", "")))
            except ValueError:
                pop = 0
            places_real.append({"name": t["name"], "type": t["place"], "x": x, "z": z, "population": pop})
    centers = centers_from_places(places_real)
    warp = Warp(centers)
    mapper = Mapper(warp)
    print("warp centers", [(c.name, c.kind, round(c.rc)) for c in centers], flush=True)
    pins_dir = args.pins if args.pins is not None else os.path.join(os.path.dirname(os.path.abspath(__file__)), "pins")
    pin_set = pins_mod.PinSet.load(pins_dir)
    if pin_set is not None:
        roadfix.OWNER_KEEP = pin_set.prepare(warp)

    own = None
    if args.own_bbox:
        try:
            south, west, north, east = map(float, args.own_bbox.split(","))
            bs, bw, bn, be = map(float, args.bbox.split(","))
        except ValueError:
            ap.error("--own-bbox and --bbox must be south,west,north,east")
        if args.boundary or not (bs <= south < north <= bn and bw <= west < east <= be):
            ap.error("--own-bbox must be inside --bbox")
        outline = Polygon([to_real(south, west), to_real(south, east),
                           to_real(north, east), to_real(north, west)])
        own = [r2(v) for v in mapper.geom(outline, 50.0).bounds]
    if args.boundary:
        real_box = boundary_poly(elements, args.boundary).buffer(-60.0)
        play = max(as_polys(mapper.geom(real_box.simplify(20.0), 50.0).simplify(2.0)), key=lambda g_: g_.area)
    else:
        s, w, n, e = [float(v) for v in args.bbox.split(",")]
        real_box = Polygon([to_real(s, w), to_real(s, e), to_real(n, e), to_real(n, w)]).buffer(-60.0)
        play = mapper.geom(real_box, 50.0).simplify(1.0)
    print("play bounds", [round(v) for v in play.bounds], "area km2", round(play.area / 1e6, 2), flush=True)
    plz = None
    if args.plazas:
        import plaza as plaza_mod
        plz = plaza_mod.load(args.plazas, mapper, play, sys.modules[__name__])
        if plz is not None:
            chunk_hooks.append(plz.chunk_hook)
            region_hooks.append(plz.region_hook)

    lod1 = None
    import inspect
    src_key = "".join(inspect.getsource(f) for f in (select_roads, build_graph, merge_close_nodes, dissolve_deg2, collect_land, road_width, split_fine, oneway_of))
    src_key += open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "warp.py"), encoding="utf-8").read()
    if args.water:
        import water as water_mod
        src_key += inspect.getsource(water_mod) + str(os.path.getmtime(args.water))
    if args.village_roads:
        import village_roads as vr_mod
        with open(args.village_roads, "rb") as f_:
            src_key += inspect.getsource(vr_mod) + hashlib.sha1(f_.read()).hexdigest()
        src_key += inspect.getsource(baseline_roundabouts) + inspect.getsource(make_roundabouts)
        if args.villages:
            with open(args.villages, "rb") as f_:
                src_key += hashlib.sha1(f_.read()).hexdigest()
            if args.lod1 and os.path.isfile(args.lod1):
                lod1_stat = os.stat(args.lod1)
                src_key += repr((os.path.abspath(args.lod1), lod1_stat.st_size, lod1_stat.st_mtime_ns))
    key = hashlib.sha1((args.src + args.bbox + args.boundary + str(os.path.getmtime(args.src)) + src_key + repr(ROAD_SPEC)).encode()).hexdigest()[:12]
    stage_path = os.path.join(os.path.dirname(args.src), "stage_%s_%s.pkl" % (args.region, key))
    if args.stage_cache and os.path.exists(stage_path):
        with open(stage_path, "rb") as f:
            stage = pickle.load(f)
        nodes, edges, land, walks = stage[:4]
        rb_allow = stage[4] if len(stage) > 4 else None
        print("stage cache", stage_path, flush=True)
    else:
        vs_ways = []
        rb_allow = None
        if args.village_roads and args.villages:
            lod1 = load_lod1(args.lod1, mapper, play)
            import cityprune as cp_mod
            base_roads = select_roads(elements, mapper, play)
            vs_ways = vr_mod.build(args.village_roads, args.villages, elements, base_roads, lod1,
                                   mapper, play, ROAD_SPEC, CITY_ONLY, cp_mod.town_discs(centers, warp))
            rb_allow = baseline_roundabouts([r_ for r_ in base_roads if not r_["walk"]], elements, mapper, play)
        roads = select_roads(elements + vs_ways if vs_ways else elements, mapper, play)
        walks = [r for r in roads if r["walk"]]
        roads = [r for r in roads if not r["walk"]]
        print("roads accepted", len(roads), "walks", len(walks), flush=True)
        nodes, edges = build_graph(roads)
        land = collect_land(water_mod.strip_water(elements) if args.water else elements, mapper, play)
        if args.water:
            import cityprune as cp_water
            land = water_mod.build_land(land, args.water, mapper, play, edges, walks, cp_water.town_discs(centers, warp))
        if args.stage_cache:
            with open(stage_path, "wb") as f:
                pickle.dump((nodes, edges, land, walks) if rb_allow is None else (nodes, edges, land, walks, rb_allow), f)
    print("graph", len(nodes), "nodes", len(edges), "edges", sum(1 for e_ in edges if e_.get("vs")), "village-street edges", flush=True)
    nodes = [list(n) for n in nodes]
    edges = smooth_network(nodes, edges)
    nodes = [[r2(x), r2(z)] for x, z in nodes]
    for ed in edges:
        ed["pts"] = [[r2(x), r2(z)] for x, z in ed["pts"]]
        ed["pts"][0] = list(nodes[ed["a"]])
        ed["pts"][-1] = list(nodes[ed["b"]])
    print("smoothed", flush=True)
    rb_centres = find_roundabouts(elements, mapper, play)
    if rb_allow is not None:
        rb_centres = [c_ for c_ in rb_centres if tuple(c_) in rb_allow]
    if lod1 is None:
        lod1 = load_lod1(args.lod1, mapper, play)
    if args.roadclean:
        road_context = roadclean.Context(play, {k: v[0] for k, v in ROAD_SPEC.items()}, land,
                                        plz.zone if plz is not None else None, args.landmarks, lod1,
                                        elements, mapper, to_real, pin_set.zone(play) if pin_set is not None else None)
        nodes, edges, islands, ring_nodes = roadclean.roundabouts(nodes, edges, rb_centres, road_context, make_roundabouts)
    else:
        nodes, edges, islands, ring_nodes = make_roundabouts(nodes, edges, rb_centres)
    nodes = [[r2(x), r2(z)] for x, z in nodes]
    for ed in edges:
        ed["pts"] = [[r2(x), r2(z)] for x, z in ed["pts"]]
    for _ in range(3):
        dg = {}
        for ed in edges:
            dg[ed["a"]] = dg.get(ed["a"], 0) + 1
            dg[ed["b"]] = dg.get(ed["b"], 0) + 1
        edges = [ed for ed in edges if ed.get("rb") or ed.get("vs") or not (min(dg[ed["a"]], dg[ed["b"]]) == 1
                 and LineString(ed["pts"]).length < max(18.0, ed["w"] * 3.0))]
    print("roundabouts", len(islands), "of", len(rb_centres), flush=True)
    if plz is not None:
        edges = plz.prune_roads(edges)
    nodes, edges = roadfix.fix_network(nodes, edges, play, {k_: v_[0] for k_, v_ in ROAD_SPEC.items()}, ring_nodes)
    if args.cityprune:
        import cityprune
        if lod1 is None:
            lod1 = load_lod1(args.lod1, mapper, play)
        nodes, edges, _ = cityprune.prune(nodes, edges, play, centers, warp, ring_nodes, lod1, land["water"],
                                          plz.zone if plz is not None else None,
                                          [land["urban"], land["industrial"], land["commercial"]])
    if args.roadclean:
        nodes, edges = roadclean.clean(nodes, edges, ring_nodes, road_context, walks)
    if pin_set is not None:
        edges = pin_set.prune_roads(play, edges)
        nodes, edges, islands = pin_set.splice_roads(play, nodes, edges, islands, ring_nodes)
    islands_g = unary_union([Point(ix, iz).buffer(ir - iw * 0.5, quad_segs=16) for ix, iz, ir, iw in islands]) if islands else Polygon()

    deg = {}
    wmax = {}
    for ed in edges:
        for k in ("a", "b"):
            deg[ed[k]] = deg.get(ed[k], 0) + 1
            wmax[ed[k]] = max(wmax.get(ed[k], 0), ed["w"])
    junctions = [(nodes[i][0], nodes[i][1], wmax[i] * 0.8) for i, c in deg.items() if c >= 3]
    jr = [0.0] * len(nodes)
    for i, c in deg.items():
        if c >= 3:
            jr[i] = r2(wmax[i] * 0.5 + 0.8)
    if args.roadclean:
        road_parts = roadclean.taper_surfaces(nodes, edges, road_context)
    else:
        road_parts = [LineString(ed["pts"]).buffer(ed["w"] * 0.5, quad_segs=4, cap_style="flat") for ed in edges]
    wmin = {}
    for ed in edges:
        for k in ("a", "b"):
            wmin[ed[k]] = min(wmin.get(ed[k], 99.0), ed["w"])
    road_parts += [Point(nodes[i]).buffer((wmin[i] if args.roadclean and c == 2 else wmax[i]) * 0.5, quad_segs=6)
                   for i, c in deg.items() if c >= 2]
    roads_union = unary_union(road_parts)
    roads_union = roads_union.buffer(1.2, quad_segs=3).buffer(-1.2, quad_segs=3)
    roads_union = roads_union.buffer(-0.9, quad_segs=3).buffer(0.9, quad_segs=3).intersection(play)
    roads_union = roads_union.difference(islands_g)
    signals = load_signals(args.signals, mapper, play, nodes, {k: v for k, v in deg.items() if k not in ring_nodes})
    print("signal junctions", len(signals), flush=True)
    sig_marks = signal_marks(signals, nodes, edges, jr)
    marks_union = unary_union(dash_marks(edges, junctions) + sig_marks + yield_marks(islands, nodes, edges)) if edges else Polygon()
    marks_union = marks_union.intersection(roads_union.buffer(-0.3))
    print("roads meshed", flush=True)

    water = land["water"].difference(roads_union).difference(islands_g.buffer(0.5))

    rails = []
    for el in elements:
        if el["type"] == "way" and el.get("tags", {}).get("railway") in ("rail", "light_rail", "narrow_gauge"):
            if el["tags"].get("service") in ("yard", "siding", "spur", "crossover"):
                continue
            rp = real_points(el)
            if len(rp) >= 2:
                rails.append(mapper.geom(LineString(rp), 20.0).simplify(0.3))
    rail_union = unary_union([r.buffer(1.7, cap_style="flat") for r in rails]).intersection(play) if rails else Polygon()
    if args.roadclean:
        rail_union = roadclean.clip_roundabout_rails(rail_union, edges, islands_g)

    game_centers = []
    for c in centers:
        gx, gz = warp.game_center(c)
        game_centers.append((gx, gz, c.core_game_radius(), c.kind))

    def zone_fn(x, z):
        best = 0.0
        zone = "rural"
        for gx, gz, rg, kind in game_centers:
            if kind == "plaza":
                continue
            d = math.hypot(x - gx, z - gz)
            mult = {"city": 1.0, "town": 0.5, "village": 0.25}[kind]
            if d < rg * 1.4:
                zone = "urban" if kind != "village" else "village"
            if d < rg:
                best = max(best, (1.0 - d / rg) * mult)
        return best, zone

    urban = unary_union([land["urban"], land["industrial"], land["commercial"]])
    urban = urban.buffer(4.0, quad_segs=2).buffer(-2.0, quad_segs=2)
    for gx, gz, rg, kind in game_centers:
        if kind == "city":
            urban = urban.union(Point(gx, gz).buffer(rg * 0.55, quad_segs=16))
    near_urban = urban.buffer(3.0, quad_segs=2)
    parks = unary_union([land["grass"].intersection(near_urban), land["forest"].intersection(near_urban)]).buffer(-1.0)
    urban = urban.difference(water).difference(parks).difference(islands_g.buffer(0.5)).intersection(play)
    if plz is not None:
        urban = urban.difference(plz.zone)
    parking_elements = elements
    if args.parking_source:
        with open(args.parking_source, encoding="utf-8") as f:
            parking_elements = elements + json.load(f)["elements"]
    mapped_lots, parking_avoid, parking_access = parking_features(parking_elements, mapper, play)
    del parking_elements
    town_ground = unary_union([Point(x, z).buffer(r * 1.4) for x, z, r, k in game_centers if k in ("town", "city")])
    town_ground = town_ground.intersection(play)
    mapped_paving = unary_union([g for _, g, _, _, _ in mapped_lots])
    pinned = pin_set.zone(play) if pin_set is not None else None
    bay_avoid = unary_union([water, rail_union.buffer(2.0), islands_g.buffer(3.0), *parking_avoid,
                             *parking_access, *([pinned] if pinned is not None else [])])
    if not land["water"].is_empty:
        bay_avoid = bay_avoid.union(land["water"])
    osm_cross = collect_crossings(elements, mapper, play)
    cross_pts = roadfix.crossing_points(nodes, edges, jr, deg, signals, ring_nodes, osm_cross)
    widened, kerb_candidates = kerb_parking(edges, jr, roads_union, urban, bay_avoid, random.Random(args.seed + 1),
                                            nodes, deg, ring_nodes, cross_pts)
    if widened:
        roads_union = unary_union([roads_union, *widened]).intersection(play).difference(islands_g)
    if pin_set is not None:
        pin_set.remove_parking_bays(play)
        roads_union = pin_set.patch_geom(play, "road", roads_union)
        marks_union = pin_set.patch_geom(play, "marks", marks_union)
    print("parking bay polygons", 0, "kerb candidates", len(kerb_candidates), flush=True)
    walk_union = unary_union([LineString(w_["pts"]).buffer(w_["w"] * 0.5, quad_segs=3) for w_ in walks]) if walks else Polygon()
    roads_w = roads_union.intersection(walk_union.buffer(2.0, quad_segs=2))
    walk_union = walk_union.difference(roads_w.buffer(0.3)).difference(water).intersection(play)
    sidewalk_zone = urban.buffer(SIDEWALK + 1.0, quad_segs=2)
    sidewalk_zone = sidewalk_zone.union(sidewalk_zone.buffer(8.0, quad_segs=4).buffer(-8.0, quad_segs=4))
    roads_u = roads_union.intersection(sidewalk_zone.buffer(5.0, quad_segs=2))
    sw_widths = sidewalk_widths(edges, centers, warp)
    sw_band, sw_cut = sidewalk_bands(roads_u, edges, sw_widths)
    print("narrow sidewalk edges", sum(1 for w_ in sw_widths if w_ < SIDEWALK), "of", len(edges), flush=True)
    sidewalks = sw_band.difference(roads_union).intersection(sidewalk_zone).difference(water).difference(islands_g)
    vs_edges = [ed for ed in edges if ed.get("vs")]
    if vs_edges:
        oth = [ed for ed in edges if not ed.get("vs")]
        oth_lines = [LineString(ed["pts"]) for ed in oth]
        oth_tree = STRtree(oth_lines)
        vs_zone = []
        for ed in vs_edges:
            g_ = LineString(ed["pts"])
            z_ = g_.buffer(ed["w"] * 0.5 + SIDEWALK + 0.5, cap_style="flat")
            near_ = [oth_lines[int(k_)].buffer(oth[int(k_)]["w"] * 0.5 + 1.0, cap_style="flat") for k_ in oth_tree.query(z_)]
            vs_zone.append(z_.difference(unary_union(near_)) if near_ else z_)
        sidewalks = sidewalks.difference(unary_union(vs_zone))
    if pin_set is not None:
        sidewalks = pin_set.patch_geom(play, "sidewalk", sidewalks)
    lots = urban.difference(sw_cut).difference(rail_union.buffer(2.0)).buffer(-0.1)
    vp_disc, vp_props = roadfix.viewpoints(nodes, edges, deg, water, roads_union, ring_nodes, play)
    if not vp_disc.is_empty:
        sidewalks = sidewalks.union(vp_disc)
        lots = lots.difference(vp_disc.buffer(1.5, quad_segs=2))
    print("viewpoints", len(vp_props), "props", flush=True)
    print("urban km2", round(urban.area / 1e6, 3), flush=True)

    hints = load_hints(args.buildings, mapper, play)
    print("building hints", len(hints.pts), flush=True)
    rng = random.Random(args.seed)
    if lod1 is None:
        lod1 = load_lod1(args.lod1, mapper, play)
    pdet = load_parkdetail(args.parkdetail, mapper, play)
    lm_avoid = garden_blockers(pdet)
    if plz is not None:
        lm_avoid = plz.add_avoid(lm_avoid)
    pin_zone = pin_set.zone(play) if pin_set is not None else None
    if pin_zone is not None:
        lm_avoid = unary_union([lm_avoid, pin_zone]) if lm_avoid is not None else pin_zone
        lots = lots.difference(pin_zone)
    lm_zone = lots
    if args.landmarks:
        lm_extra = land["grass"].intersection(near_urban).buffer(-1.0)
        lm_extra = lm_extra.difference(sw_cut).difference(water)
        lm_extra = lm_extra.difference(rail_union.buffer(2.0)).difference(islands_g).intersection(play)
        lm_zone = unary_union([lots, lm_extra]).buffer(-0.1)
    plz_lm, plz_b = [], []
    if plz is not None:
        plz_lm, plz_meta = plz.landmarks(args.landmarks, lod1)
        plz_b, lots = plz.real_buildings(lots, roads_union, sidewalks, lod1)
    lm_plots, lm_meta = plan_landmarks(args.landmarks, lm_zone, mapper, play, lod1, [roads_union, water, rail_union, islands_g], lm_avoid,
                                       plz.lm_ids if plz is not None else ())
    if plz is not None:
        lm_plots, lm_meta = plz_lm + lm_plots, plz_meta + lm_meta
    if not mapped_paving.is_empty:
        lots = lots.difference(mapped_paving)
    buildings = lm_plots + plz_b + gen_buildings(lots, edges, zone_fn, hints, land, rng, jr, lod1,
                                               [b["ring"] for b in lm_plots + plz_b],
                                               args.cityfill, game_centers, walk_union)
    vprops, vtrees, plots_union, vsites, vyard = [], [], Polygon(), [], []
    import cityprune as cp_plots
    plot_model = plots_mod.PlotModel(args.seed, args.region, towns=cp_plots.town_discs(centers, warp),
                                     cities=cp_plots.town_discs(centers, warp, ("city",)))
    if lod1 is not None:
        city_zones = [(gx_, gz_, float(c_.g(np.array([1.25 * c_.rt]))[0]))
                      for c_, (gx_, gz_, _, kind_) in zip(centers, game_centers) if kind_ == "city"]
        vb, plots_union, vprops, vtrees, vsites, vyard = gen_villages(lod1, edges, jr, roads_union, urban, water, rail_union, islands_g,
                                                       play, buildings, city_zones, random.Random(args.seed + 13), plot_model, pin_zone)
        buildings = buildings + vb
    else:
        print("villages skipped (no lod1)", flush=True)
    if args.water:
        river_zone = water_mod.open_river_zone(land)
        if river_zone is not None:
            shapely.prepare(river_zone)
            kept_b = [b for b in buildings if b["k"] == "landmark" or not river_zone.intersects(Polygon(b["ring"]))]
            print("buildings removed from open river", len(buildings) - len(kept_b), flush=True)
            buildings = kept_b
    nfill = len(buildings) - len(lm_plots)
    nmeas = sum(1 for b in buildings if b["k"] != "landmark" and b.get("m"))
    print("buildings", len(buildings), "landmarks", len(lm_plots), "measured height", nmeas, "of", nfill,
          "(%.1f%%)" % (100.0 * nmeas / max(1, nfill)), flush=True)

    for k in ("field", "grass", "forest", "wetland"):
        land[k] = land[k].difference(urban).difference(water)
    if not plots_union.is_empty:
        for k in ("field", "forest", "wetland"):
            land[k] = land[k].difference(plots_union)
    bfoot = unary_union([Polygon(b["ring"]) for b in buildings]) if buildings else Polygon()
    path_obstacles = None
    flower_beds = Polygon()
    if args.roadclean:
        flower_beds = unary_union(pdet["flowers"]) if pdet is not None else Polygon()
        path_obstacles = STRtree([g for geom in (bfoot, roads_union, water, rail_union, islands_g, flower_beds)
                                  for g in as_polys(geom)])
        closed_band = sidewalks.buffer(1.6, quad_segs=3).buffer(-1.6, quad_segs=3)
        sidewalks = sidewalks.union(robust_difference(closed_band, roads_union, bfoot.buffer(0.8), water, rail_union,
                                                      islands_g, flower_beds)).intersection(play)
    osm_parks = collect_parks(elements, mapper, play)
    osm_parks = osm_parks.difference(roads_union.intersection(osm_parks.buffer(SIDEWALK + 2.0)).buffer(SIDEWALK)).difference(water)
    cemeteries = collect_cemeteries(elements, mapper, play)
    pf_feats = [(f_[0], f_[1]) for f_ in pdet["fountains"]] + list(pdet["statues"]) if pdet is not None else []
    pf_ctx = pathfix.Ctx([(LineString(ed_["pts"]), ed_["w"]) for ed_ in edges], list(as_index(water).parts),
                         [Polygon(b_["ring"]) for b_ in buildings], pf_feats,
                         list(as_index(plz.zone).parts) if plz is not None else [], play, list(as_index(sidewalks).parts),
                         list(as_index(unary_union([osm_parks, cemeteries])).parts))
    pf_ctx.urban = land["urban"]
    walks, wb_props = pathfix.prune(walks, pf_ctx, blockers=path_obstacles)
    walks = pathfix.entrance_paths(walks, buildings, list(as_index(sidewalks).parts), list(as_index(water).parts))
    del pf_ctx
    if walks:
        walk_union = unary_union([LineString(w_["pts"]).buffer(w_["w"] * 0.5, quad_segs=3) for w_ in walks])
        roads_w = roads_union.intersection(walk_union.buffer(2.0, quad_segs=2))
        walk_union = walk_union.difference(roads_w.buffer(0.3)).difference(water).intersection(play)
    else:
        walk_union = Polygon()
    sidewalks, sw_st = pathfix.filter_sidewalks(sidewalks.difference(vp_disc), [b_["c"] for b_ in buildings], zone_fn)
    sidewalks = sidewalks.union(vp_disc)
    print("sidewalk filter", sw_st, flush=True)
    all_parks = unary_union([osm_parks, pocket_parks(lots, bfoot, rng)]).difference(bfoot.buffer(1.0))
    if plz is not None:
        all_parks = all_parks.difference(plz.zone)
        extra_layers["plaza"] = plz.furnish(bfoot, roads_union, water, walks, args.seed)
    gravel, flower, gravel_cut = Polygon(), Polygon(), Polygon()
    pd_props = []
    wl_ = [LineString(w_["pts"]) for w_ in walks]
    wtree_ = STRtree(wl_) if wl_ else None

    def skip_gen(p):
        if wtree_ is None:
            return False
        have = sum(wl_[i].intersection(p).length for i in wtree_.query(p, predicate="intersects"))
        return have >= 20.0 and have >= p.area / 100.0

    if pdet is not None:
        gzone = all_parks.buffer(2.5, quad_segs=2)
        gravel, gravel_cut = gravel_layer(pdet, walks, gzone)
        gravel = tidy(gravel)
        gravel = gravel.difference(bfoot.buffer(0.8, quad_segs=2)).difference(roads_union).difference(water)
        gravel = gravel.difference(islands_g).intersection(play)
        if plz is not None:
            gravel = gravel.difference(plz.zone)
        flower = unary_union(pdet["flowers"]).intersection(play) if pdet["flowers"] else Polygon()
        flower = fencefix.clip_flowers(flower, fencefix.footprint(buildings, bfoot)).difference(roads_union).difference(water)
        flower = flower.difference(islands_g)
    side_band = sidewalks
    ppaths, park_lines = park_paths(all_parks, rng, skip_gen, [as_index(side_band), as_index(walk_union)])
    fe_bench = []
    if pdet is not None:
        fe_new, fe_bench = pathfix.feature_paths(
            [tuple(f_) for f_ in pdet["fountains"]] + [(s_[0], s_[1], 0.8) for s_ in pdet["statues"]], all_parks,
            [LineString(w_["pts"]) for w_ in walks] + list(park_lines), list(as_index(side_band).parts),
            [Polygon(b_["ring"]) for b_ in buildings], list(as_index(water).parts))
        if fe_new:
            ppaths = ppaths.union(unary_union([l_.buffer(1.1, cap_style="flat") for l_ in fe_new]))
            park_lines = list(park_lines) + fe_new
    walk_union = walk_union.union(ppaths).difference(bfoot.buffer(0.8, quad_segs=2)).difference(islands_g)
    if args.water and not water.is_empty:
        water_margin = water.buffer(water_mod.SURF_GROW, quad_segs=3)
        walk_union = walk_union.difference(water_margin)
        gravel = gravel.difference(water_margin)
    walk_union = walk_union.difference(roads_union)
    if args.roadclean:
        walk_union = walk_union.difference(flower_beds)
        gravel = gravel.difference(flower_beds)
    sidewalks = sidewalks.union(walk_union.difference(gravel_cut.buffer(0.05, quad_segs=2))).difference(rail_union)
    if plz is not None:
        sidewalks = sidewalks.difference(plz.zone)
    walk_in = {"nodes": nodes, "edges": edges, "jr": jr, "deg": deg, "signals": signals, "ring_nodes": ring_nodes,
               "roads_union": roads_union, "roads_u": roads_u, "band": side_band, "walks": walks,
               "park_lines": park_lines, "blockers": [bfoot.buffer(0.8, quad_segs=2), water, islands_g],
               "osm_crossings": osm_cross, "water": water,
               "sw_widths": sw_widths}
    if args.roadclean:
        walk_in["blockers"].extend([rail_union, flower_beds])
    if args.stage_cache:
        with open(walk_cache, "wb") as f:
            pickle.dump(walk_in, f)
    link_surface = [] if args.roadclean else None
    plain_curbs, plain_paths = [], []
    walk_data, zebras, decks = build_walks(**walk_in, link_surface=link_surface,
                                         plain_crossings=(plain_curbs, plain_paths))
    del walk_in
    if link_surface:
        connectors = unary_union(link_surface).difference(roads_union).difference(bfoot.buffer(0.8))
        connectors = connectors.difference(water_margin if args.water and not water.is_empty else water).difference(islands_g)
        connectors = connectors.difference(rail_union).difference(flower_beds).intersection(play)
        if plz is not None:
            connectors = connectors.difference(plz.zone)
        walk_union = walk_union.union(connectors)
        sidewalks = sidewalks.union(connectors)
    if decks or plain_curbs or plain_paths:
        sidewalks = sidewalks.union(unary_union(decks + plain_curbs + plain_paths))
    if plain_paths:
        plain_path_surface = unary_union(plain_paths)
        walk_union = walk_union.union(plain_path_surface)
        margin = water_mod.SURF_GROW + 0.3 if args.water else 0.3
        path_cut = plain_path_surface.buffer(margin, quad_segs=2)
        water = water.difference(path_cut)
        land["water"] = land["water"].difference(path_cut)
    if args.roadclean:
        sidewalks = sidewalks.difference(roads_union.buffer(0.02, quad_segs=2))
        cap_access = walk_union.union(gravel)
        if plz is not None:
            cap_access = cap_access.union(plz.zone)
        sidewalk_caps = pathfix.sidewalk_ends(walk_data, sidewalks, cap_access, play)
        if not sidewalk_caps.is_empty:
            extra_layers["sidewalk_end"] = sidewalk_caps
    if not gravel.is_empty:
        gravel = local_difference(gravel, as_index(sidewalks))
        gravel = unary_union([p_ for p_ in as_polys(gravel) if p_.area >= 0.5]) if not gravel.is_empty else gravel
        flower = local_difference(flower, as_index(sidewalks)).difference(gravel)
        print("park detail gravel m2", round(gravel.area), "flower m2", round(flower.area), "osm trees", len(pd_trees), flush=True)
    elif args.roadclean and not flower.is_empty:
        flower = local_difference(flower, as_index(sidewalks))
    os.makedirs(out_dir, exist_ok=True)
    n = write_walks(os.path.join(out_dir, "walks.json.gz"), walk_data)
    print("walks.json", round(n / 1e6, 2), "MB raw", "zebras", len(zebras), flush=True)
    del walk_data
    if args.walk_stage:
        return
    if zebras:
        marks_union = marks_union.union(unary_union(zebras))
    if args.roadclean:
        marks_union = marks_union.intersection(roads_union.buffer(-0.15))
    del zebras
    marsh_open = Polygon()
    water_vis = water
    if args.water:
        water_vis = water.buffer(water_mod.SURF_GROW, quad_segs=2).difference(roads_union)
        if decks:
            water_vis = water_vis.difference(unary_union(decks))
        water_vis = water_vis.difference(islands_g)
    if args.water:
        marsh_open = water_mod.finish(sys.modules[__name__], land, roads_union, sidewalks, bfoot, urban, edges, decks,
                                      islands_g, play, game_centers, out_dir, args.seed, extra_layers, chunk_hooks, rails)
    roads_s =roads_union.intersection(sidewalks.buffer(1.0, quad_segs=2))
    curbs = roads_s.buffer(0.3, quad_segs=3).difference(roads_s).intersection(sidewalks.buffer(0.05))
    curbs = curbs.union(islands_g.difference(islands_g.buffer(-0.45)))
    if "sidewalk_end" in extra_layers:
        extra_layers["sidewalk_end"] = extra_layers["sidewalk_end"].difference(curbs)
    if pin_set is not None:
        curbs = pin_set.patch_geom(play, "curb", curbs)
    land["yards"] = urban.difference(bfoot.buffer(2.0)).difference(all_parks) if buildings else urban
    if not plots_union.is_empty:
        land["yards"] = unary_union([land["yards"], plots_union.difference(bfoot.buffer(2.0))])
    land["park"] = all_parks.difference(walk_union.buffer(1.0))
    land["grass"] = unary_union([land["grass"], all_parks, islands_g])
    urban = urban.difference(all_parks.buffer(-0.5))
    print("parks km2", round(all_parks.area / 1e6, 3), flush=True)
    blocked = [Zone.roads(edges, nodes, wmax, deg, 1.5, widened), Near(as_index(rail_union), 1.0), as_index(water_vis),
               as_index(sidewalks), as_index(mapped_paving)]
    pd_block = [as_index(g_) for g_ in (gravel, flower, marsh_open) if not g_.is_empty]
    water_near = Near(as_index(water_vis), 8.0)
    trees = gen_trees(land, blocked + pd_block, buildings, edges, urban, rng, water_near)
    trees += vtrees
    del blocked
    if pdet is not None:
        pd_props = parkdetail_props(pdet, walks, random.Random(args.seed + 17),
                                    [(as_index(sidewalks), 0.5), (as_index(gravel), 0.5), (as_index(water_vis), 0.3),
                                     (as_index(bfoot), 0.4), (as_index(rail_union), 0.8),
                                     (Zone.roads(edges, nodes, wmax, deg, 0.6, widened), 0.0)])
        pd_trees = osm_trees(pdet, random.Random(args.seed + 19), water_near)
        trees = merge_osm_trees(trees, pd_trees, pd_props, all_parks, bfoot, random.Random(args.seed + 23))
    for ix, iz, ir, iw in islands:
        if ir - iw * 0.5 > 4.0:
            trees.append([r2(ix), r2(iz), 2.4, LINDEN])
    if args.fields:
        import fields as fields_mod
        f_strips, f_trees = fields_mod.build(
            elements, mapper, play, land["field"], edges,
            [roads_union.buffer(1.5, quad_segs=2), rail_union.buffer(2.0, quad_segs=2), bfoot.buffer(2.0, quad_segs=2),
             land["forest"], land["wetland"], marsh_open, water_vis, sidewalks, islands_g],
            args.seed + 41, (real_points, relation_polys, as_polys),
            unary_union([land["grass"], urban, plots_union]))
        trees += f_trees
        chunk_hooks.append(fields_mod.make_hook(f_strips, triangulate, as_polys))
        land["crop_fill"] = fields_mod.crop_fills(f_strips)
        land["field"] = unary_union([q_ for _, _, q_ in f_strips]) if f_strips else Polygon()
    props = gen_props(edges, jr, sidewalks, all_parks, walk_union, rng)
    fz_ix = [as_index(g_) for g_ in (walk_union, sidewalks, bfoot, roads_union, water_vis, gravel, flower) if not g_.is_empty]

    def fz_block(x_, z_, r_):
        pt_ = Point(x_, z_)
        return any(len(ix_.tree.query(pt_, predicate="dwithin", distance=r_)) > 0 for ix_ in fz_ix if ix_.tree is not None)

    fz_lines = [LineString(w_["pts"]) for w_ in walks] + list(park_lines)
    props += pathfix.furnish(fz_lines, all_parks, fz_block, props, random.Random(args.seed + 29))
    props += wb_props
    props += [b_ for b_ in fe_bench if not any(p_[3] == 0 and math.hypot(p_[0] - b_[0], p_[1] - b_[1]) < 8.0 for p_ in props)]
    no_go = [Zone.roads(edges, nodes, wmax, deg, 1.0, widened), Near(as_index(rail_union), 0.8), as_index(water_vis)]
    trees = clean_items(trees, no_go, "trees")
    if pd_block:
        trees = clean_items(trees, pd_block, "trees on gravel and flowerbeds")
    props = clean_items(props, Zone.roads(edges, nodes, wmax, deg, 0.25, widened), "props")
    if props and trees:
        ptree = STRtree(shapely.points([(p_[0], p_[1]) for p_ in props]))
        hit = ptree.query(shapely.points([(t_[0], t_[1]) for t_ in trees]), predicate="dwithin", distance=1.3)
        drop = set(hit[0].tolist())
        trees = [t_ for i, t_ in enumerate(trees) if i not in drop]
    decor = gen_decor(edges, jr, sidewalks, land, all_parks, walk_union, bfoot, buildings, props, random.Random(args.seed + 7))
    flat = [d_ for d_ in decor if d_[3] in (LITTER, BIN)]
    soft = [d_ for d_ in decor if d_[3] not in (LITTER, BIN)]
    del decor
    roads03 = Zone.roads(edges, nodes, wmax, deg, 0.3, widened)
    plaza_geoms = [plz.zone, extra_layers.get("plaza")] if plz is not None else []
    xhard, xsoft, cem_zone, ytrees, gardens, yprops = gen_extra(edges, nodes, deg, jr, wmax, land, urban, sidewalks, side_band, walk_union, bfoot,
                                               buildings, cemeteries, roads_union, water_vis, roads03, args.seed, plaza_geoms, plot_model, pin_zone)
    plot_model.report()
    del side_band
    vcheck = [(as_index(roads_union), 0.4), (as_index(sidewalks), 0.05), (as_index(water_vis), 0.5), (as_index(bfoot), 0.3)]
    vcheck += [(as_index(g_), 0.05) for g_ in plaza_geoms if g_ is not None and not g_.is_empty]
    vspots = []
    if vsites:
        vspot_checks = [(water_vis, 1.5), (bfoot, 1.2), (sidewalks, 0.5), (plots_union, 1.0)]
        vspot_checks += [(g_, 0.5) for g_ in plaza_geoms if g_ is not None and not g_.is_empty]
        vspots = pick_village_spots(vsites, vspot_checks, roads_union, [(h_[0], h_[1]) for h_ in xhard if h_[3] == SHRINE])
    xhard = list(xhard) + section_filter(vprops, vcheck) + vp_props + vspots
    cem_block = [as_index(cem_zone)] if not cem_zone.is_empty else []
    flat = clean_items(flat, [roads03, as_index(water_vis), Near(as_index(bfoot), 0.3)] + cem_block, "decor")
    soft = clean_items(soft, no_go + [Near(as_index(sidewalks), 0.4), Near(as_index(bfoot), 0.6)] + cem_block, "plants")
    xhard = clean_items(xhard, [roads03, as_index(water_vis), Near(as_index(bfoot), 0.3)], "extra objects")
    pd_props = clean_items(pd_props, [roads03, as_index(water_vis), Near(as_index(bfoot), 0.3)], "park details")
    xsoft = clean_items(xsoft, no_go + [Near(as_index(sidewalks), 0.4), Near(as_index(bfoot), 0.6)], "extra plants")
    xyard = clean_items(list(yprops) + list(vyard), [roads03, as_index(water_vis), Near(as_index(bfoot), 0.3)], "garden items")
    trees = trees + clean_items(ytrees, no_go + [Near(as_index(sidewalks), 0.8), Near(as_index(bfoot), 1.5)], "yard trees")
    del no_go, roads03
    if xhard and trees:
        for sel_, dist_ in (([h_ for h_ in xhard if h_[3] == GRAVE], 1.9), (xhard, 1.2)):
            if sel_:
                htree = STRtree(shapely.points([(h_[0], h_[1]) for h_ in sel_]))
                hit = htree.query(shapely.points([(t_[0], t_[1]) for t_ in trees]), predicate="dwithin", distance=dist_)
                drop = set(hit[0].tolist())
                trees = [t_ for i, t_ in enumerate(trees) if i not in drop]
    if xyard and trees:
        ttree = STRtree(shapely.points([(t_[0], t_[1]) for t_ in trees]))
        gp = shapely.points([(g_[0], g_[1]) for g_ in xyard])
        gd = np.array([GARDEN_CLEAR[g_[3]] + 1.0 for g_ in xyard])
        hit = ttree.query(gp, predicate="dwithin", distance=gd)
        drop = set(hit[0].tolist())
        print("garden items dropped near trees", len(drop), flush=True)
        xyard = [g_ for i, g_ in enumerate(xyard) if i not in drop]
    _CLIPS.clear()
    props = props + flat + soft + xhard + xsoft + pd_props + xyard
    del flat, soft, xhard, xsoft, xyard
    if plz is not None:
        trees, props = plz.finish(trees, props)
    props = unify_fountains(props, bfoot, roads_union, water_vis, all_parks, plz.zone if plz is not None else None)
    trees, props = clearance_filter(trees, props, water_vis, roads_union, [tuple(nodes[i]) for i, c in deg.items() if c >= 3],
                                    decks)
    props, trees = fencefix.finish(props, trees, cemeteries, [walk_union, gravel], vcheck, vcheck[1][0],
                                   fencefix.footprint(buildings, bfoot), (marsh_open, land.get("bog")), args.seed)
    if pin_set is not None:
        buildings, props, trees = pin_set.apply(play, buildings, props, trees, roads_union, sidewalks)
    print("trees", len(trees), "props", len(props), flush=True)
    if pdet is not None:
        print("park detail kept", {k_: sum(1 for p_ in pd_props if p_[3] == k_) for k_ in (HEDGE, FOUNTAIN, STATUE)}, flush=True)

    places, stops, stations = [], [], []
    site_places = []
    site_place_bounds = play.buffer(35) if args.sites else None
    prepare(play)
    for el in elements:
        if el["type"] != "node":
            continue
        t = el.get("tags", {})
        if not ("place" in t or t.get("highway") == "bus_stop" or t.get("railway") in ("station", "halt")):
            continue
        x, z = mapper.pt(*to_real(el["lat"], el["lon"]))
        if site_place_bounds is not None and t.get("place") in {"village", "hamlet"}:
            if site_place_bounds.covers(Point(x, z)):
                site_places.append({"type": t["place"], "pos": (x, z)})
        if not play.contains(Point(x, z)):
            continue
        if "place" in t and t.get("name"):
            places.append({"name": t["name"], "type": t["place"], "pos": [r2(x), r2(z)]})
        if t.get("highway") == "bus_stop" and roads_union.distance(Point(x, z)) < 8.0:
            stops.append({"name": t.get("name", "Stop"), "pos": [r2(x), r2(z)]})
        if t.get("railway") in ("station", "halt"):
            stations.append({"name": t.get("name", "Station"), "pos": [r2(x), r2(z)], "type": t["railway"]})

    if args.villages and os.path.exists(args.villages):
        with open(args.villages, encoding="utf-8") as f:
            for v_ in json.load(f)["elements"]:
                vx, vz = mapper.pt(*to_real(v_["lat"], v_["lon"]))
                if site_place_bounds is not None and v_["type"] in {"village", "hamlet"}:
                    if site_place_bounds.covers(Point(vx, vz)):
                        site_places.append({"type": v_["type"], "pos": (vx, vz)})
                if play.contains(Point(vx, vz)):
                    places.append({"name": v_["name"], "type": v_["type"], "pos": [r2(vx), r2(vz)]})

    sx, sz = mapper.pt(*to_real(*[float(v) for v in args.spawn.split(",")]))
    spawn_pt = Point(sx, sz)
    best = min(edges, key=lambda ed: LineString(ed["pts"]).distance(spawn_pt))
    g = LineString(best["pts"])
    p = g.interpolate(g.project(spawn_pt))
    spawn = [r2(p.x), r2(p.y)]
    route = build_bus_route(nodes, edges, stops, spawn)
    print("bus route", None if route is None else (len(route["pts"]), len(route["stops"])), flush=True)

    chunk_dir = os.path.join(out_dir, "chunks")
    os.makedirs(chunk_dir, exist_ok=True)
    for fn in os.listdir(chunk_dir):
        if fn.endswith(".json") or fn.endswith(".json.gz"):
            os.remove(os.path.join(chunk_dir, fn))

    site_reserved = []
    if args.sites:
        chunk_hooks.append(sites.build(
            elements, args.site_source, mapper, to_real, play, edges, buildings, props, trees,
            site_places, game_centers, vsites, islands, roads_union, sidewalks, (pin_zone, mapped_paving, *plaza_geoms),
            (water, water_vis, rail_union, walk_union, gravel, flower, plots_union, *extra_layers.values()),
            CHUNK, args.seed, triangulate, site_reserved))
    minx, minz, maxx, maxz = play.bounds
    bpts = [Point(b["c"]) for b in buildings]
    btree = STRtree(bpts) if bpts else None

    def bucket(items):
        out = {}
        for it in items:
            out.setdefault((int(math.floor(it[0] / CHUNK)), int(math.floor(it[1] / CHUNK))), []).append(it)
        return out

    side_hook = roadside.make_hook(edges)
    chunk_hooks.append(side_hook)
    if pin_set is not None:
        chunk_hooks.append(pin_set.chunk_hook)
        region_hooks.append(pin_set.region_hook)
    prop_b = bucket(props)
    power_b = power.build(elements, mapper, to_real, play, edges, buildings, places,
                          (roads_union, sidewalks, gravel, water_vis, rail_union),
                          fencefix.footprint(buildings, bfoot), props, CHUNK, args.seed)
    trees = pole_clearance_filter(trees, props, power_b, signals, edges, jr)
    trees = clear_street_trees(trees, (p for p in props if p[3] not in (GATE, FENCE)), stops)
    tree_b = bucket(trees)
    occupied = [Polygon(b["ring"]).buffer(0.65 if b["k"] != "landmark" else 4.0) for b in buildings]
    tree_geoms = [Point(t[:2]).buffer(max(0.8, 0.45 * t[2])) for t in trees]
    occupied.extend(Point(cx * CHUNK + p[0], cz * CHUNK + p[1]).buffer(1.0)
                    for (cx, cz), chunk in power_b.items() for p in chunk["poles"])
    occupied.extend(site_reserved)
    occupied.extend(parking_avoid)
    occupied.extend(g for g in (pin_zone, *plaza_geoms) if g is not None and not g.is_empty)
    prop_radii = {GATE: 2.5, FENCE: 1.6, WALL: 1.6, PLAYGROUND: 4.5}
    kerb_objects = [Point(p[:2]).buffer(prop_radii.get(p[3], 0.65)) for p in props]
    parking = parking_plan.kerb_spots(kerb_candidates, roads_union, sidewalks, sw_widths,
                                     STRtree([*occupied, *tree_geoms, *kerb_objects, *parking_access]))
    yards = urban.intersection(town_ground)
    apartments = [Polygon(b["ring"]) for b in buildings if b["k"] == "blok" and yards.covers(Point(b["c"]))]
    occupied.extend(Point(p[:2]).buffer(
        math.hypot(*GARDEN_FP[p[3]]) if p[3] in GARDEN_FP else
        prop_radii.get(p[3], 0.65))
        for p in props if p[3] not in (*SOFT_EXTRA, TUFT, FLOWERS, WILDFLOWER))
    lot_block = (*occupied, water_vis, rail_union, walk_union, gravel, flower, plots_union, cem_zone, all_parks)
    lot_sidewalks = sidewalks.union(curbs).union(extra_layers.get("sidewalk_end", Polygon()))
    lot_layers, lot_spots, lot_marks, lot_entries, lot_report = parking_plan.lots(
        mapped_lots, apartments, yards, play, roads_union, lot_sidewalks, lot_block, (gardens,), parking_access, as_polys)
    parking += lot_spots
    lot_zone = unary_union([*lot_layers.values(), lot_entries]).buffer(0.4)
    if not lot_zone.is_empty:
        prepare(lot_zone)
        trees = [t for t, g in zip(trees, tree_geoms) if not lot_zone.intersects(g)]
        tree_b = bucket(trees)
    curbs = curbs.difference(lot_entries)
    marks_union = unary_union([marks_union, *lot_marks])
    extra_layers.update({k: g for k, g in lot_layers.items() if not g.is_empty})
    plot_model.merge_layers(extra_layers, roads_union, pin_zone, CHUNK)
    chunk_hooks.append(plot_model.chunk_hook)
    print("parking kerb spots", len(parking) - len(lot_spots), "half on sidewalk",
          sum(s[5] for s in parking if s[4] == "kerb"), "lots", sum(row[5] > 0 for row in lot_report),
          "lot spots", len(lot_spots), "apartment candidates", len(apartments), flush=True)
    for kind, key, real_area, warped_area, area, count, start in lot_report:
        print("parking lot", kind, key, "real", round(real_area, 1), "warped", round(warped_area, 1),
              "area", round(area, 1), "stalls", count, "offset", start, flush=True)
    play_c = Clip(play)
    splat_urban = splat_class(urban, 1.5, 150.0, 350.0)
    if args.cityfill and not gardens.is_empty:
        splat_urban = splat_urban.difference(gardens.difference(bfoot.buffer(1.0, quad_segs=2)).difference(sidewalks))
    clips = {k: Clip(g) for k, g in (("field", land["field"]), ("woods", land["forest"].union(land["wetland"])),
                                     ("urban", splat_urban), ("water", water), ("rail", rail_union), ("road", roads_union),
                                     ("sidewalk", sidewalks), ("curb", curbs), ("marks", marks_union),
                                     ("gravel", gravel), ("flower", flower))}
    for name_, g_ in extra_layers.items():
        clips[name_] = Clip(g_)
    if pin_set is not None:
        for name_, g_ in (("sidewalk", sidewalks), ("curb", curbs), ("marks", marks_union), ("road", roads_union)):
            clips[name_] = Clip(pin_set.patch_geom(play, name_, g_))
    print("clips ready", flush=True)
    prepare(play)
    chunk_list = []
    for cx in range(int(math.floor(minx / CHUNK)), int(math.floor(maxx / CHUNK)) + 1):
        for cz in range(int(math.floor(minz / CHUNK)), int(math.floor(maxz / CHUNK)) + 1):
            ox, oz = cx * CHUNK, cz * CHUNK
            full = box(ox, oz, ox + CHUNK, oz + CHUNK)
            if not play.intersects(full):
                continue
            inner = play.contains(full)
            cb = full if inner else unary_union(play_c.get(full))

            def layer(name):
                pieces = clips[name].get(full)
                if inner or not pieces:
                    return pieces
                return as_polys(unary_union(pieces).intersection(cb))

            data = {"cx": cx, "cz": cz, "origin": [ox, oz], "size": CHUNK, "layers": {}}
            data["splat"] = splat_png(full.buffer(3), ox, oz, [clips["field"], clips["woods"], clips["urban"]])
            for name in ("water", "rail", "road", "sidewalk", "curb", "marks", "gravel", "flower") + tuple(extra_layers):
                data["layers"][name] = triangulate(layer(name), ox, oz)
            data["buildings"] = []
            if btree is not None:
                for i in btree.query(full):
                    b = buildings[i]
                    if full.contains(bpts[i]):
                        entry = {
                            "r": [v for x, z in b["ring"] for v in (r2(x - ox), r2(z - oz))],
                            "t": [v for x, z in b["tris"] for v in (r2(x - ox), r2(z - oz))],
                            "h": r2(b["h"]), "k": b["k"]}
                        for k_ in ("rf", "st", "hs", "wt", "ar"):
                            if k_ in b:
                                entry[k_] = b[k_]
                        if b.get("v"):
                            entry["st"] = "vil"
                        if "lm" in b:
                            entry["lm"] = b["lm"]
                            entry["lk"] = b["lk"]
                            if "rel" in b:
                                entry["rel"] = b["rel"]
                            if "hx" in b:
                                entry["hx"] = b["hx"]
                                entry["tw"] = [r2(b["tw"][0] - ox), r2(b["tw"][1] - oz), b["tw"][2]]
                        data["buildings"].append(entry)
            data["props"] = [[r2(p_[0] - ox), r2(p_[1] - oz), p_[2], p_[3]] + list(p_[4:]) for p_ in prop_b.get((cx, cz), [])]
            data["trees"] = [[r2(t[0] - ox), r2(t[1] - oz)] + t[2:] for t in tree_b.get((cx, cz), [])]
            if (cx, cz) in power_b:
                data["power"] = power_b[cx, cz]
            for hook in chunk_hooks:
                hook(data, full, inner, cb)
            raw = json.dumps(data, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
            with open(os.path.join(chunk_dir, "c_%d_%d.json.gz" % (cx, cz)), "wb") as f:
                f.write(gzip.compress(raw, 9, mtime=0))
            chunk_list.append([cx, cz])
    print("chunks", len(chunk_list), "roadside", side_hook.stat, flush=True)

    mm = minimap_png(os.path.join(out_dir, "minimap.png"), play.bounds, land, urban, roads_union, buildings, water)
    region = {
        "id": args.region,
        "chunk_size": CHUNK,
        "bounds": [r2(v) for v in play.bounds],
        "own": own if own is not None else [r2(v) for v in play.bounds],
        "boundary": [v for x, z in list(play.exterior.coords) for v in (r2(x), r2(z))],
        "chunks": chunk_list,
        "spawn": spawn,
        "places": places,
        "centers": [{"name": c.name, "kind": c.kind, "pos": [r2(gc[0]), r2(gc[1])], "core": r2(c.core_game_radius())}
                    for c, gc in zip(centers, game_centers) if c.kind != "plaza"],
        "bus_stops": stops,
        "stations": stations,
        "bus_routes": [route] if route else [],
        "minimap": mm,
        "landmarks": lm_meta,
        "attribution": "Map data (c) OpenStreetMap contributors, ODbL",
    }
    for hook in region_hooks:
        hook(region)
    with open(os.path.join(out_dir, "region.json"), "w", encoding="utf-8") as f:
        json.dump(region, f, separators=(",", ":"), ensure_ascii=False)
    with open(os.path.join(out_dir, "roads.json"), "w", encoding="utf-8") as f:
        json.dump({"nodes": nodes, "edges": edges, "jr": jr, "signals": signals, "parking": parking,
                   "islands": [[r2(a), r2(b), r2(c), r2(d)] for a, b, c, d in islands]}, f, separators=(",", ":"), ensure_ascii=False)
    print("done", flush=True)


if __name__ == "__main__":
    main()
