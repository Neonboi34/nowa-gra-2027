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

import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFilter
from shapely import constrained_delaunay_triangles, prepare
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import polygonize, substring, unary_union
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from geo import to_real
from walk_graph import build_walks, crossing_mark, lines_of, write_walks
from warp import BASE, Warp, centers_from_places

CHUNK = 256.0
SIDEWALK = 2.5

ROAD_SPEC = {
    "motorway": (0, 20.0), "trunk": (1, 14.0), "primary": (2, 10.0), "secondary": (3, 8.0),
    "tertiary": (4, 7.0), "residential": (5, 5.5), "unclassified": (6, 5.5),
    "motorway_link": (8, 6.0), "trunk_link": (8, 6.0), "primary_link": (8, 5.5), "secondary_link": (8, 5.0),
}
WALK_SPEC = {"pedestrian": (9, 4.0), "living_street": (9, 3.2), "footway": (10, 2.2), "path": (10, 1.8),
             "cycleway": (10, 2.0)}
CITY_ONLY = {"residential": 1.0 / 12.0, "motorway_link": 1.0 / 12.0,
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
        cands.append((rank, -line.length, list(line.coords), road_width(hw, tags), hw, tags.get("name", ""),
                      sc <= 1.0 / 20.0, oneway_of(tags, hw)))
    cands.sort(key=lambda c: (c[0], c[1]))
    grid = SegGrid()
    accepted = []
    for rank, negl, pts, w, hw, name, rural, ow in cands:
        fine = split_fine(pts, 3.0)
        walk = hw in WALK_SPEC
        gap = 3.5 if walk else (5.0 if rural else 4.0)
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
            accepted.append({"pts": simp, "w": w, "cls": hw, "name": name, "ow": ow, "walk": walk})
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
            for j in tree.query(end.buffer(12.0)):
                if j == i:
                    continue
                d = lines[j].distance(end)
                lim = (roads[i]["w"] + roads[j]["w"]) * 0.5 + 3.0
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
        edges.append({"a": a, "b": b, "w": r["w"], "cls": r["cls"], "name": r["name"], "pts": cs, "ow": ow})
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
            if dangling and ln < max(18.0, e["w"] * 3.0):
                continue
            keep.append(e)
        edges = keep
    edges = dissolve_deg2(edges)
    used = sorted({e["a"] for e in edges} | {e["b"] for e in edges})
    remap = {old: i for i, old in enumerate(used)}
    nodes_out = [[r2(nodes[i][0]), r2(nodes[i][1])] for i in used]
    edges_out = []
    for e in edges:
        edges_out.append({"a": remap[e["a"]], "b": remap[e["b"]], "w": e["w"], "cls": e["cls"], "name": e["name"],
                          "ow": e["ow"],
                          "pts": [[r2(x), r2(z)] for x, z in e["pts"]]})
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
            if (e1["cls"], e1["w"]) != (e2["cls"], e2["w"]):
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


def collect_land(elements, mapper, play):
    layers = {k: [] for k in ("field", "grass", "forest", "wetland", "urban", "industrial", "commercial", "water")}
    rivers = []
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
    out = {}
    prep_play = play.buffer(60)
    prepare(prep_play)
    for k, polys in layers.items():
        warped = []
        for p in polys:
            c = p.representative_point()
            tol = min(25.0, max(4.0, 0.5 / mapper.warp.local_scale(c.x, c.y)))
            if p.area * BASE * BASE < 2.0 and tol > 4.0:
                continue
            warped.append(mapper.geom(p.simplify(tol), 30.0))
        warped = [g for g in warped if not g.is_empty and prep_play.intersects(g)]
        g = unary_union(warped) if warped else Polygon()
        if not g.is_empty:
            g = g.buffer(1.0, quad_segs=2).buffer(-1.0, quad_segs=2)
        out[k] = g.intersection(play.buffer(4))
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
    data = json.load(open(path, encoding="utf-8"))["elements"]
    bb = play.bounds
    for el in data:
        c = el.get("center")
        if not c:
            continue
        x, z = mapper.pt(*to_real(c["lat"], c["lon"]))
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
        if k == "blok" and 0 < lv <= 3:
            k = "kamienica"
        if k == "house" and lv >= 4:
            k = "blok"
        pts.append((x, z))
        kinds.append(k)
        levels.append(lv)
    return Hints(pts, kinds, levels)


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


def gen_buildings(lots, edges, zone_fn, hints, land, rng):
    lot_list = as_polys(lots)
    lot_tree = STRtree(lot_list)
    for lp in lot_list:
        prepare(lp)
    prepare(lots)
    occ = Occupancy()
    out = []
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
        if kind_zone == "rural":
            return "farm", cf
        return ("house" if cf < 0.25 else "blok"), cf

    def height(kind, cf, x, z):
        lo, hi = TEMPLATES[kind]["h"]
        _, lv = hints.near(x, z, 8.0)
        if lv and kind in ("blok", "kamienica"):
            return max(lo * 0.8, min(lv * 2.9 + 1.0, 45.0))
        if kind == "kamienica":
            return rng.uniform(lo, hi) * (0.85 + cf * 0.3)
        return rng.uniform(lo, hi)

    def place(poly, kind, h):
        if not lots.contains(poly):
            return False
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
                    "h": h, "k": kind, "c": (poly.centroid.x, poly.centroid.y)})
        return True

    order = sorted(range(len(edges)), key=lambda i: -edges[i]["w"])
    for ei in order:
        e = edges[ei]
        g = LineString(e["pts"])
        L = g.length
        if L < 8.0:
            continue
        if not lots.intersects(g.buffer(e["w"] * 0.5 + SIDEWALK + 3.0)):
            continue
        for side in (-1, 1):
            t = rng.uniform(1.0, 4.0)
            while t < L - 2.0:
                p0 = g.interpolate(t)
                p1 = g.interpolate(min(L, t + 1.0))
                ang = math.atan2(p1.y - p0.y, p1.x - p0.x)
                nx, nz = -math.sin(ang) * side, math.cos(ang) * side
                kind, cf = pick_kind(p0.x + nx * (e["w"] * 0.5 + 8.0), p0.y + nz * (e["w"] * 0.5 + 8.0))
                tp = TEMPLATES[kind]
                w = rng.uniform(*tp["front"])
                setback = rng.uniform(*tp["setback"])
                edge0 = e["w"] * 0.5 + SIDEWALK + 0.1
                pm = g.interpolate(min(L, t + w * 0.5))
                ray = LineString([(pm.x + nx * edge0, pm.y + nz * edge0), (pm.x + nx * (edge0 + 45.0), pm.y + nz * (edge0 + 45.0))])
                start = Point(ray.coords[0])
                avail = 0.0
                inside = Polygon()
                for li in lot_tree.query(start.buffer(0.6)):
                    if lot_list[li].distance(start) < 0.6:
                        inside = ray.intersection(lot_list[li])
                        break
                for part in getattr(inside, "geoms", [inside]):
                    if not part.is_empty and part.distance(start) < 0.6:
                        avail = part.length
                        break
                d = min(rng.uniform(*tp["depth"]), avail - setback - 0.6)
                if d < 6.0:
                    t += 3.0
                    continue
                placed = False
                for shrink in (1.0, 0.7, 0.5):
                    ww = w * shrink
                    if ww < 6.0:
                        break
                    pc = g.interpolate(min(L, t + ww * 0.5))
                    off = e["w"] * 0.5 + SIDEWALK + setback + d * 0.5
                    cx, cz = pc.x + nx * off, pc.y + nz * off
                    if place(rect(cx, cz, ww, d, ang), kind, height(kind, cf, cx, cz)):
                        t += ww + rng.uniform(*tp["gap"])
                        placed = True
                        break
                if not placed:
                    t += 3.0
    for lot in as_polys(lots):
        if lot.area < 900:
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
        step_u, step_v = (34.0, 30.0) if kind0 == "blok" else (16.0, 15.0) if kind0 in ("house", "farm") else (30.0, 28.0)
        u = -rad
        while u < rad:
            v = -rad
            while v < rad:
                x = cx0 + c * u - s * v + rng.uniform(-2, 2)
                z = cz0 + s * u + c * v + rng.uniform(-2, 2)
                if lot.contains(Point(x, z)):
                    kind, cf = pick_kind(x, z)
                    if kind == "kamienica" and rng.random() < 0.4:
                        kind = "blok"
                    tp = TEMPLATES[kind]
                    if rng.random() < (0.85 if kind != "farm" else 0.35):
                        w = rng.uniform(*tp["front"])
                        d = rng.uniform(*tp["depth"])
                        place(rect(x, z, w, d, ang), kind, height(kind, cf, x, z))
                v += step_v
            u += step_u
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


def make_roundabouts(nodes, edges, centres):
    islands = []
    ring_nodes = set()
    rank = {k: v[0] for k, v in ROAD_SPEC.items()}
    for cx, cz in centres:
        c = Point(cx, cz)
        if any(math.hypot(cx - ix, cz - iz) < ir + 30.0 for ix, iz, ir, _ in islands):
            continue
        near = [e for e in edges if not e.get("rb") and LineString(e["pts"]).distance(c) < 26.0]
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
        if len(arms) < 3:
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


BAY_CLASSES = {"residential", "unclassified", "tertiary", "secondary"}
BAY_DEPTH = 2.4
SPOT_LEN = 5.6


def parking_bays(edges, jr, roads_union, urban, avoid, rng):
    bays = []
    spots = []
    marks = []
    prepare(roads_union)
    prepare(urban)
    prepare(avoid)
    taken_list = []
    for e in edges:
        if e["cls"] not in BAY_CLASSES or e.get("rb"):
            continue
        g = LineString(e["pts"])
        L = g.length
        t0 = jr[e["a"]] + 7.0
        t1 = L - jr[e["b"]] - 7.0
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
                if ok:
                    taken_list.append(poly.buffer(1.0))
                    bays.append(poly.buffer(0.15))
                    ml = mid.length
                    sdx, sdz = sub.coords[-1][0] - sub.coords[0][0], sub.coords[-1][1] - sub.coords[0][1]
                    mdx, mdz = mid.coords[-1][0] - mid.coords[0][0], mid.coords[-1][1] - mid.coords[0][1]
                    same = sdx * mdx + sdz * mdz > 0
                    for k in range(n):
                        d0 = ml * (k + 0.5) / n
                        p0 = mid.interpolate(d0)
                        p1 = mid.interpolate(min(ml, d0 + 0.5))
                        dx, dz = p1.x - p0.x, p1.y - p0.y
                        dl = math.hypot(dx, dz) or 1.0
                        dx, dz = dx / dl, dz / dl
                        if not same:
                            dx, dz = -dx, -dz
                        if side < 0:
                            dx, dz = -dx, -dz
                        spots.append([r2(p0.x), r2(p0.y), r2(dx), r2(dz)])
                    for k in range(n + 1):
                        q = sub.interpolate(seg_len * k / n)
                        q1 = sub.interpolate(min(seg_len, seg_len * k / n + 0.5))
                        if q1.distance(q) < 0.1:
                            q1 = q
                            q = sub.interpolate(max(0.0, seg_len * k / n - 0.5))
                        dx, dz = q1.x - q.x, q1.y - q.y
                        dl = math.hypot(dx, dz) or 1.0
                        nx, nz = -dz / dl, dx / dl
                        base = q1 if k == n else q
                        a = (base.x + side * nx * (e["w"] * 0.5 + 0.15), base.y + side * nz * (e["w"] * 0.5 + 0.15))
                        b = (base.x + side * nx * (e["w"] * 0.5 + BAY_DEPTH - 0.15), base.y + side * nz * (e["w"] * 0.5 + BAY_DEPTH - 0.15))
                        marks.append(LineString([a, b]).buffer(0.08, cap_style="flat"))
                t += seg_len + rng.uniform(8.0, 22.0)
    return bays, spots, marks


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


def park_paths(parks, rng):
    paths = []
    lines = []
    for p in as_polys(parks):
        if p.area < 900.0:
            continue
        inner = p.buffer(-7.0)
        for q in as_polys(inner):
            if q.area > 150.0:
                ring = LineString(q.exterior.coords)
                lines.append(ring)
                paths.append(ring.buffer(1.1, quad_segs=2))
        c = p.representative_point()
        minx, minz, maxx, maxz = p.bounds
        for line in (LineString([(minx, c.y), (maxx, c.y)]), LineString([(c.x, minz), (c.x, maxz)])):
            seg = line.intersection(p.buffer(-1.0))
            if not seg.is_empty and rng.random() < 0.7:
                lines.extend(lines_of(seg))
                paths.append(seg.buffer(1.1, cap_style="flat"))
    return (unary_union(paths).intersection(parks) if paths else Polygon()), lines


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
            if b["k"] in ("industrial", "hall"):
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


def gen_trees(land, blocked, buildings, edges, urban, rng):
    trees = []
    bunion = Clip(unary_union([Polygon(b["ring"]).buffer(1.2) for b in buildings]) if buildings else Polygon())
    blocked = [as_index(z) for z in blocked]
    specs = [("forest", 5.0, 1.0, 0), ("grass", 11.0, 0.35, 1), ("wetland", 9.0, 0.4, 1), ("yards", 13.0, 0.3, 1),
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
            trees.extend([r2(a), r2(b), r2(c), var] for a, b, c in zip(px.tolist(), pz.tolist(), ss.tolist()))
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
                off = e["w"] * 0.5 + SIDEWALK * 0.55
                cand.append((p0.x - math.sin(ang) * side * off, p0.y + math.cos(ang) * side * off, rng.uniform(1.6, 2.4)))
            t += rng.uniform(9.0, 13.0)
    if cand:
        c = np.array(cand, dtype=float)
        ok = Clip(urban).contains_xy(c[:, 0], c[:, 1]) & ~bunion.contains_xy(c[:, 0], c[:, 1])
        trees.extend([r2(x), r2(z), r2(sz), 1] for (x, z, sz), k in zip(cand, ok.tolist()) if k)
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
        for p in as_polys(g):
            dr.polygon([P(x, z) for x, z in p.exterior.coords], fill=col)
            for h in p.interiors:
                dr.polygon([P(x, z) for x, z in h.coords], fill=bg)

    fill(land["field"], (150, 142, 92))
    fill(land["forest"], (46, 74, 40))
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
    ap.add_argument("--boundary", default="", help="name of the boundary relation in --src")
    ap.add_argument("--spawn", required=True, help="lat,lon")
    ap.add_argument("--seed", type=int, default=2027)
    ap.add_argument("--stage-cache", action="store_true")
    ap.add_argument("--bus-only", action="store_true")
    ap.add_argument("--signals", default="")
    ap.add_argument("--walk-stage", action="store_true", help="stop after writing walks.json.gz")
    ap.add_argument("--walk-only", action="store_true", help="rebuild walks.json.gz from the cached walk inputs")
    args = ap.parse_args()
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

    if args.boundary:
        real_box = boundary_poly(elements, args.boundary).buffer(-60.0)
        play = max(as_polys(mapper.geom(real_box.simplify(20.0), 50.0).simplify(2.0)), key=lambda g_: g_.area)
    else:
        s, w, n, e = [float(v) for v in args.bbox.split(",")]
        real_box = Polygon([to_real(s, w), to_real(s, e), to_real(n, e), to_real(n, w)]).buffer(-60.0)
        play = mapper.geom(real_box, 50.0).simplify(1.0)
    print("play bounds", [round(v) for v in play.bounds], "area km2", round(play.area / 1e6, 2), flush=True)

    import inspect
    src_key = "".join(inspect.getsource(f) for f in (select_roads, build_graph, merge_close_nodes, dissolve_deg2, collect_land, road_width, split_fine, oneway_of))
    src_key += open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "warp.py"), encoding="utf-8").read()
    key = hashlib.sha1((args.src + args.bbox + args.boundary + str(os.path.getmtime(args.src)) + src_key + repr(ROAD_SPEC)).encode()).hexdigest()[:12]
    stage_path = os.path.join(os.path.dirname(args.src), "stage_%s_%s.pkl" % (args.region, key))
    if args.stage_cache and os.path.exists(stage_path):
        with open(stage_path, "rb") as f:
            nodes, edges, land, walks = pickle.load(f)
        print("stage cache", stage_path, flush=True)
    else:
        roads = select_roads(elements, mapper, play)
        walks = [r for r in roads if r["walk"]]
        roads = [r for r in roads if not r["walk"]]
        print("roads accepted", len(roads), "walks", len(walks), flush=True)
        nodes, edges = build_graph(roads)
        land = collect_land(elements, mapper, play)
        if args.stage_cache:
            with open(stage_path, "wb") as f:
                pickle.dump((nodes, edges, land, walks), f)
    print("graph", len(nodes), "nodes", len(edges), "edges", flush=True)
    nodes = [list(n) for n in nodes]
    edges = smooth_network(nodes, edges)
    nodes = [[r2(x), r2(z)] for x, z in nodes]
    for ed in edges:
        ed["pts"] = [[r2(x), r2(z)] for x, z in ed["pts"]]
        ed["pts"][0] = list(nodes[ed["a"]])
        ed["pts"][-1] = list(nodes[ed["b"]])
    print("smoothed", flush=True)
    rb_centres = find_roundabouts(elements, mapper, play)
    nodes, edges, islands, ring_nodes = make_roundabouts(nodes, edges, rb_centres)
    nodes = [[r2(x), r2(z)] for x, z in nodes]
    for ed in edges:
        ed["pts"] = [[r2(x), r2(z)] for x, z in ed["pts"]]
    for _ in range(3):
        dg = {}
        for ed in edges:
            dg[ed["a"]] = dg.get(ed["a"], 0) + 1
            dg[ed["b"]] = dg.get(ed["b"], 0) + 1
        edges = [ed for ed in edges if ed.get("rb") or not (min(dg[ed["a"]], dg[ed["b"]]) == 1
                 and LineString(ed["pts"]).length < max(18.0, ed["w"] * 3.0))]
    print("roundabouts", len(islands), "of", len(rb_centres), flush=True)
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
    road_parts = [LineString(ed["pts"]).buffer(ed["w"] * 0.5, quad_segs=4, cap_style="flat") for ed in edges]
    road_parts += [Point(nodes[i]).buffer(wmax[i] * 0.5, quad_segs=6) for i, c in deg.items() if c >= 2]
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

    game_centers = []
    for c in centers:
        gx, gz = warp.game_center(c)
        game_centers.append((gx, gz, c.core_game_radius(), c.kind))

    def zone_fn(x, z):
        best = 0.0
        zone = "rural"
        for gx, gz, rg, kind in game_centers:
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
    bay_avoid = unary_union([water, rail_union.buffer(2.0), islands_g.buffer(3.0)])
    bays, parking, bay_marks = parking_bays(edges, jr, roads_union, urban, bay_avoid, random.Random(args.seed + 1))
    if bays:
        roads_union = unary_union([roads_union] + bays)
        marks_union = marks_union.union(unary_union(bay_marks))
    print("parking bays", len(bays), "spots", len(parking), flush=True)
    walk_union = unary_union([LineString(w_["pts"]).buffer(w_["w"] * 0.5, quad_segs=3) for w_ in walks]) if walks else Polygon()
    roads_w = roads_union.intersection(walk_union.buffer(2.0, quad_segs=2))
    walk_union = walk_union.difference(roads_w.buffer(0.3)).difference(water).intersection(play)
    roads_u = roads_union.intersection(urban.buffer(SIDEWALK + 6.0, quad_segs=2))
    sidewalks = roads_u.buffer(SIDEWALK, quad_segs=3).difference(roads_u).intersection(urban.buffer(SIDEWALK + 1.0)).difference(water).difference(islands_g)
    lots = urban.difference(roads_u.buffer(SIDEWALK + 0.1, quad_segs=3)).difference(rail_union.buffer(2.0)).buffer(-0.1)
    print("urban km2", round(urban.area / 1e6, 3), flush=True)

    hints = load_hints(args.buildings, mapper, play)
    print("building hints", len(hints.pts), flush=True)
    rng = random.Random(args.seed)
    buildings = gen_buildings(lots, edges, zone_fn, hints, land, rng)
    print("buildings", len(buildings), flush=True)

    for k in ("field", "grass", "forest", "wetland"):
        land[k] = land[k].difference(urban).difference(water)
    bfoot = unary_union([Polygon(b["ring"]) for b in buildings]) if buildings else Polygon()
    osm_parks = collect_parks(elements, mapper, play)
    osm_parks = osm_parks.difference(roads_union.intersection(osm_parks.buffer(SIDEWALK + 2.0)).buffer(SIDEWALK)).difference(water)
    all_parks = unary_union([osm_parks, pocket_parks(lots, bfoot, rng)]).difference(bfoot.buffer(1.0))
    ppaths, park_lines = park_paths(all_parks, rng)
    side_band = sidewalks
    walk_union = walk_union.union(ppaths).difference(bfoot.buffer(0.8, quad_segs=2)).difference(islands_g)
    sidewalks = sidewalks.union(walk_union).difference(rail_union)
    walk_in = {"nodes": nodes, "edges": edges, "jr": jr, "deg": deg, "signals": signals, "ring_nodes": ring_nodes,
               "roads_union": roads_union, "roads_u": roads_u, "band": side_band, "walks": walks,
               "park_lines": park_lines, "blockers": [bfoot.buffer(0.8, quad_segs=2), water, islands_g],
               "osm_crossings": collect_crossings(elements, mapper, play), "water": water}
    if args.stage_cache:
        with open(walk_cache, "wb") as f:
            pickle.dump(walk_in, f)
    walk_data, zebras, decks = build_walks(**walk_in)
    del walk_in, side_band
    if decks:
        sidewalks = sidewalks.union(unary_union(decks))
    os.makedirs(out_dir, exist_ok=True)
    n = write_walks(os.path.join(out_dir, "walks.json.gz"), walk_data)
    print("walks.json", round(n / 1e6, 2), "MB raw", "zebras", len(zebras), flush=True)
    del walk_data
    if args.walk_stage:
        return
    if zebras:
        marks_union = marks_union.union(unary_union(zebras))
    del zebras
    roads_s = roads_union.intersection(sidewalks.buffer(1.0, quad_segs=2))
    curbs = roads_s.buffer(0.3, quad_segs=3).difference(roads_s).intersection(sidewalks.buffer(0.05))
    curbs = curbs.union(islands_g.difference(islands_g.buffer(-0.45)))
    land["yards"] = urban.difference(bfoot.buffer(2.0)).difference(all_parks) if buildings else urban
    land["park"] = all_parks.difference(walk_union.buffer(1.0))
    land["grass"] = unary_union([land["grass"], all_parks, islands_g])
    urban = urban.difference(all_parks.buffer(-0.5))
    print("parks km2", round(all_parks.area / 1e6, 3), flush=True)
    blocked = [Zone.roads(edges, nodes, wmax, deg, 1.5, bays), Near(as_index(rail_union), 1.0), as_index(water),
               as_index(sidewalks)]
    trees = gen_trees(land, blocked, buildings, edges, urban, rng)
    del blocked
    for ix, iz, ir, iw in islands:
        if ir - iw * 0.5 > 4.0:
            trees.append([r2(ix), r2(iz), 2.4, 1])
    props = gen_props(edges, jr, sidewalks, all_parks, walk_union, rng)
    no_go = [Zone.roads(edges, nodes, wmax, deg, 1.0, bays), Near(as_index(rail_union), 0.8), as_index(water)]
    trees = clean_items(trees, no_go, "trees")
    props = clean_items(props, Zone.roads(edges, nodes, wmax, deg, 0.25, bays), "props")
    if props and trees:
        ptree = STRtree(shapely.points([(p_[0], p_[1]) for p_ in props]))
        hit = ptree.query(shapely.points([(t_[0], t_[1]) for t_ in trees]), predicate="dwithin", distance=1.3)
        drop = set(hit[0].tolist())
        trees = [t_ for i, t_ in enumerate(trees) if i not in drop]
    decor = gen_decor(edges, jr, sidewalks, land, all_parks, walk_union, bfoot, buildings, props, random.Random(args.seed + 7))
    flat = [d_ for d_ in decor if d_[3] in (LITTER, BIN)]
    soft = [d_ for d_ in decor if d_[3] not in (LITTER, BIN)]
    del decor
    flat = clean_items(flat, [Zone.roads(edges, nodes, wmax, deg, 0.3, bays), as_index(water),
                              Near(as_index(bfoot), 0.3)], "decor")
    soft = clean_items(soft, no_go + [Near(as_index(sidewalks), 0.4), Near(as_index(bfoot), 0.6)], "plants")
    del no_go
    _CLIPS.clear()
    props = props + flat + soft
    del flat, soft
    print("trees", len(trees), "props", len(props), flush=True)

    places, stops, stations = [], [], []
    prepare(play)
    for el in elements:
        if el["type"] != "node":
            continue
        t = el.get("tags", {})
        if not ("place" in t or t.get("highway") == "bus_stop" or t.get("railway") in ("station", "halt")):
            continue
        x, z = mapper.pt(*to_real(el["lat"], el["lon"]))
        if not play.contains(Point(x, z)):
            continue
        if "place" in t and t.get("name"):
            places.append({"name": t["name"], "type": t["place"], "pos": [r2(x), r2(z)]})
        if t.get("highway") == "bus_stop" and roads_union.distance(Point(x, z)) < 8.0:
            stops.append({"name": t.get("name", "Stop"), "pos": [r2(x), r2(z)]})
        if t.get("railway") in ("station", "halt"):
            stations.append({"name": t.get("name", "Station"), "pos": [r2(x), r2(z)], "type": t["railway"]})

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

    minx, minz, maxx, maxz = play.bounds
    bpts = [Point(b["c"]) for b in buildings]
    btree = STRtree(bpts) if bpts else None

    def bucket(items):
        out = {}
        for it in items:
            out.setdefault((int(math.floor(it[0] / CHUNK)), int(math.floor(it[1] / CHUNK))), []).append(it)
        return out

    prop_b = bucket(props)
    tree_b = bucket(trees)
    play_c = Clip(play)
    clips = {k: Clip(g) for k, g in (("field", land["field"]), ("woods", land["forest"].union(land["wetland"])),
                                     ("urban", urban), ("water", water), ("rail", rail_union), ("road", roads_union),
                                     ("sidewalk", sidewalks), ("curb", curbs), ("marks", marks_union))}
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
            for name in ("water", "rail", "road", "sidewalk", "curb", "marks"):
                data["layers"][name] = triangulate(layer(name), ox, oz)
            data["buildings"] = []
            if btree is not None:
                for i in btree.query(full):
                    b = buildings[i]
                    if full.contains(bpts[i]):
                        data["buildings"].append({
                            "r": [v for x, z in b["ring"] for v in (r2(x - ox), r2(z - oz))],
                            "t": [v for x, z in b["tris"] for v in (r2(x - ox), r2(z - oz))],
                            "h": r2(b["h"]), "k": b["k"]})
            data["props"] = [[r2(p_[0] - ox), r2(p_[1] - oz), p_[2], p_[3]] for p_ in prop_b.get((cx, cz), [])]
            data["trees"] = [[r2(t[0] - ox), r2(t[1] - oz)] + t[2:] for t in tree_b.get((cx, cz), [])]
            raw = json.dumps(data, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
            with open(os.path.join(chunk_dir, "c_%d_%d.json.gz" % (cx, cz)), "wb") as f:
                f.write(gzip.compress(raw, 9, mtime=0))
            chunk_list.append([cx, cz])
    print("chunks", len(chunk_list), flush=True)

    mm = minimap_png(os.path.join(out_dir, "minimap.png"), play.bounds, land, urban, roads_union, buildings, water)
    region = {
        "id": args.region,
        "chunk_size": CHUNK,
        "bounds": [r2(v) for v in play.bounds],
        "boundary": [v for x, z in list(play.exterior.coords) for v in (r2(x), r2(z))],
        "chunks": chunk_list,
        "spawn": spawn,
        "places": places,
        "centers": [{"name": c.name, "kind": c.kind, "pos": [r2(gc[0]), r2(gc[1])], "core": r2(c.core_game_radius())}
                    for c, gc in zip(centers, game_centers)],
        "bus_stops": stops,
        "stations": stations,
        "bus_routes": [route] if route else [],
        "minimap": mm,
        "attribution": "Map data (c) OpenStreetMap contributors, ODbL",
    }
    with open(os.path.join(out_dir, "region.json"), "w", encoding="utf-8") as f:
        json.dump(region, f, separators=(",", ":"), ensure_ascii=False)
    with open(os.path.join(out_dir, "roads.json"), "w", encoding="utf-8") as f:
        json.dump({"nodes": nodes, "edges": edges, "jr": jr, "signals": signals, "parking": parking,
                   "islands": [[r2(a), r2(b), r2(c), r2(d)] for a, b, c, d in islands]}, f, separators=(",", ":"), ensure_ascii=False)
    print("done", flush=True)


if __name__ == "__main__":
    main()
