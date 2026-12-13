import base64
import glob
import io
import json
import math
import os

import numpy as np
import shapely
from PIL import Image
from shapely.affinity import translate
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
from shapely.strtree import STRtree

from geo import to_real
from warp import Warp, centers_from_places

CHUNK = 256.0
KEEP_RADIUS = 120.0
PAVED_REACH = 10.0
GAP_NOTE = 0.5
PRUNE_REACH = 1.0
ZONE_GROW = 0.3
MIN_PIECE = 0.3
MATCH_R = 25.0
FADE = 25.0
PRUNE_MIN_AREA = 0.3
MINOR = {"residential", "service", "living_street", "unclassified"}


def r2(v):
    return round(float(v), 2)


def _polys(g):
    if g is None or g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g]
    out = []
    for s in getattr(g, "geoms", []):
        out.extend(_polys(s))
    return out


def warp_from_src(path):
    with open(path, encoding="utf-8") as f:
        elements = json.load(f)["elements"]
    places = []
    for el in elements:
        if el["type"] == "node" and "place" in el.get("tags", {}) and el["tags"].get("name"):
            t = el["tags"]
            x, z = to_real(el["lat"], el["lon"])
            try:
                pop = int(float(t.get("population", "0").replace(" ", "")))
            except ValueError:
                pop = 0
            places.append({"name": t["name"], "type": t["place"], "x": x, "z": z, "population": pop})
    return Warp(centers_from_places(places))


def invert(warp, gx, gz):
    x, z = gx * 25.0, gz * 25.0
    for _ in range(80):
        px, pz = warp.point(x, z)
        ex, ez = gx - px, gz - pz
        if math.hypot(ex, ez) < 1e-9:
            break
        h = 0.5
        ax, az = warp.point(x + h, z)
        bx, bz = warp.point(x, z + h)
        a = np.array([[(ax - px) / h, (bx - px) / h], [(az - pz) / h, (bz - pz) / h]])
        d = np.linalg.solve(a, np.array([ex, ez]))
        x += float(d[0])
        z += float(d[1])
    return x, z


def delta_of(pin, warp):
    nx, nz = warp.point(pin["anchor"]["real"][0], pin["anchor"]["real"][1])
    return nx - pin["anchor"]["game"][0], nz - pin["anchor"]["game"][1]


def tri_polys(flat, ox, oz):
    n = len(flat) // 6
    if n == 0:
        return []
    a = np.asarray(flat, dtype=float).reshape(n, 3, 2)
    a[:, :, 0] += ox
    a[:, :, 1] += oz
    polys = shapely.polygons(a)
    return [p for p in polys.tolist() if p is not None and not p.is_empty and p.area > 1e-6]


def hs_of(ring):
    return int(float(ring[0]) * 13.0) * 31 + int(float(ring[1]) * 7.0)


class Pin:
    def __init__(self, data, path):
        self.data = data
        self.path = path
        self.name = data["name"]
        self.poly = Polygon(data["polygon"])
        self.anchor = data["anchor"]
        self.stats = {}
        self.delta = (0.0, 0.0)
        self.active = False
        self.poly_t = self.poly
        self.items_t = {"props": [], "trees": []}

    def paved(self):
        out = []
        for g in self.data.get("paved", []):
            out.append(Polygon(g["x"], g.get("h", [])))
        return unary_union(out) if out else Polygon()


class PinSet:
    def __init__(self, pins):
        self.pins = pins
        self.report = []
        self.pruned = 0

    @classmethod
    def load(cls, path):
        if not path or not os.path.isdir(path):
            return None
        pins = []
        for f in sorted(glob.glob(os.path.join(path, "*.json"))):
            with open(f, encoding="utf-8") as fh:
                pins.append(Pin(json.load(fh), f))
        if not pins:
            return None
        return cls(pins)

    def prepare(self, warp):
        keep = []
        for p in self.pins:
            p.delta = delta_of(p.data, warp)
            p.poly_t = translate(p.poly, p.delta[0], p.delta[1])
            ax, az = p.anchor["game"]
            keep.append((ax + p.delta[0], az + p.delta[1], KEEP_RADIUS))
            print("pin", p.name, "delta", [round(v, 3) for v in p.delta], "m", round(math.hypot(*p.delta), 3), flush=True)
        return tuple(keep)

    def _slices(self, play):
        out = []
        for p in self.pins:
            sl = p.data.get("slice")
            if sl and play.intersects(p.poly_t):
                if not hasattr(p, "disc"):
                    ax, az = p.anchor["game"]
                    p.disc = Point(ax + p.delta[0], az + p.delta[1]).buffer(sl["radius"], quad_segs=32)
                    shapely.prepare(p.disc)
                    p.ground_t = {}
                out.append((p, sl))
        return out

    def splice_roads(self, play, nodes, edges, islands, ring_nodes):
        for p, sl in self._slices(play):
            dx, dz = p.delta
            disc = p.disc
            ring = disc.exterior
            out_edges = []
            gen_cross = []
            removed = 0
            for e in edges:
                ln = LineString(e["pts"])
                if not ln.intersects(disc):
                    out_edges.append(e)
                    continue
                removed += 1
                for piece in _segments(ln.difference(disc)):
                    if piece.length < MIN_PIECE:
                        continue
                    ne = _piece_edge(e, ln, piece, nodes, ring_nodes)
                    out_edges.append(ne)
                    for key in ("a", "b"):
                        if ne.get("_new_" + key):
                            gen_cross.append((ne, key))
            pin_nodes = {}
            pin_edges = []
            pin_cross = []
            for e in sl["edges"]:
                pts_ = [(q[0] + dx, q[1] + dz) for q in e["pts"]]
                ln = LineString(pts_)
                for piece in _segments(ln.intersection(disc)):
                    if piece.length < MIN_PIECE:
                        continue
                    ne = _piece_edge(e, ln, piece, nodes, ring_nodes, local=sl["nodes"], local_shift=(dx, dz), cache=pin_nodes)
                    pin_edges.append(ne)
                    for key in ("a", "b"):
                        if ne.get("_new_" + key):
                            pin_cross.append((ne, key))
            pairs = []
            for i_, (pe, pk) in enumerate(pin_cross):
                pn = nodes[pe[pk]]
                for j_, (ge, gk) in enumerate(gen_cross):
                    gn = nodes[ge[gk]]
                    d = math.hypot(pn[0] - gn[0], pn[1] - gn[1])
                    if d <= MATCH_R:
                        pairs.append((d, i_, j_))
            pairs.sort()
            used_p, used_g = set(), set()
            merged = 0
            for d, i_, j_ in pairs:
                if i_ in used_p or j_ in used_g:
                    continue
                used_p.add(i_)
                used_g.add(j_)
                pe, pk = pin_cross[i_]
                ge, gk = gen_cross[j_]
                old = ge[gk]
                tgt = nodes[pe[pk]]
                _shift_end(ge, gk, nodes[old], tgt)
                ge[gk] = pe[pk]
                if old in ring_nodes:
                    ring_nodes.add(pe[pk])
                merged += 1
            loose_p = [[round(nodes[pin_cross[i_][0][pin_cross[i_][1]]][0], 1), round(nodes[pin_cross[i_][0][pin_cross[i_][1]]][1], 1)]
                       for i_ in range(len(pin_cross)) if i_ not in used_p]
            loose_g = [[round(nodes[gen_cross[j_][0][gen_cross[j_][1]]][0], 1), round(nodes[gen_cross[j_][0][gen_cross[j_][1]]][1], 1)]
                       for j_ in range(len(gen_cross)) if j_ not in used_g]
            for e in out_edges + pin_edges:
                for k in [k_ for k_ in e if k_.startswith("_new_")]:
                    del e[k]
            edges = out_edges + pin_edges
            islands = [i for i in islands if not disc.contains(Point(i[0], i[1]))]
            islands += [(i[0] + dx, i[1] + dz, i[2], i[3]) for i in sl["islands"]]
            print("pin road splice", p.name, "removed", removed, "generated edges, pinned", len(pin_edges),
                  "pieces,", merged, "boundary nodes joined of", len(pin_cross), "pinned /", len(gen_cross), "generated", flush=True)
            if loose_p or loose_g:
                print("PIN WARNING road splice boundary nodes without a partner within", MATCH_R, "m: pinned", loose_p, "generated", loose_g, flush=True)
            p.splice = {"removed": removed, "pinned_pieces": len(pin_edges), "joined": merged,
                        "pinned_boundary": len(pin_cross), "generated_boundary": len(gen_cross),
                        "loose_pinned": loose_p, "loose_generated": loose_g}
        return nodes, edges, islands

    def _ground(self, p, name):
        if name not in p.ground_t:
            polys = []
            for g in p.data["ground"].get(name, []):
                pg = Polygon(g["x"], g.get("h", []))
                if not pg.is_valid:
                    pg = pg.buffer(0)
                polys.append(translate(pg, p.delta[0], p.delta[1]))
            u = unary_union(polys) if polys else Polygon()
            p.ground_t[name] = u.intersection(p.disc)
        return p.ground_t[name]

    def patch_geom(self, play, name, geom):
        for p, sl in self._slices(play):
            geom = geom.difference(p.disc).union(self._ground(p, name))
        return geom

    def remove_parking_bays(self, play):
        for p, sl in self._slices(play):
            dx, dz = p.delta
            masks = []
            for x, z, fx, fz, *kind in sl["parking"]:
                if kind:
                    continue
                masks.append(Polygon([(x + dx + fx * u - fz * v, z + dz + fz * u + fx * v)
                                      for u, v in ((-3.5, -2), (3.5, -2), (3.5, 2), (-3.5, 2))]))
            if not masks:
                continue
            core = unary_union([LineString([(x + dx, z + dz) for x, z in edge["pts"]])
                                .buffer(edge["w"] * 0.5 + 0.04, cap_style="flat") for edge in sl["edges"]])
            road = self._ground(p, "road")
            fill = road.intersection(unary_union(masks)).difference(core)
            road = road.difference(fill)
            curb = self._ground(p, "curb").difference(fill.buffer(0.35))
            p.ground_t.update({
                "road": road,
                "sidewalk": self._ground(p, "sidewalk").union(fill),
                "curb": curb.union(road.buffer(0.3).intersection(fill)),
                "marks": self._ground(p, "marks").difference(fill.buffer(0.3)),
            })

    def zone(self, play):
        zones = [p.poly_t.buffer(ZONE_GROW, quad_segs=2) for p in self.pins if play.intersects(p.poly_t)]
        return unary_union(zones) if zones else None

    def prune_roads(self, play, edges):
        zones = [p.poly_t for p in self.pins if play.intersects(p.poly_t)]
        if not zones:
            return edges
        zone = unary_union(zones)
        shapely.prepare(zone)
        cands = []
        blocked = []
        for i, ed in enumerate(edges):
            ln = LineString(ed["pts"])
            if ln.length < 1e-6:
                continue
            ov = ln.buffer(ed["w"] * 0.5 + PRUNE_REACH, quad_segs=3).intersection(zone).area
            if ov <= PRUNE_MIN_AREA:
                continue
            if ed["cls"] in MINOR and not ed.get("rb"):
                cands.append((ov, i))
            else:
                blocked.append((ed.get("name") or ed["cls"], round(ov, 1)))
        cands.sort(reverse=True)
        alive = [True] * len(edges)
        base = _components(edges, alive)
        removed = []
        for _, i in cands:
            alive[i] = False
            if _components(edges, alive) > base:
                alive[i] = True
            else:
                removed.append(i)
        kept_over = [(edges[i].get("name") or edges[i]["cls"]) for _, i in cands if alive[i]]
        print("pin roads removed", len(removed), "of", len(cands), "candidates",
              [edges[i].get("name") or edges[i]["cls"] for i in removed[:12]], flush=True)
        if kept_over or blocked:
            print("PIN WARNING roads that still reach into a pinned polygon", kept_over, blocked, flush=True)
        self.pruned = len(removed)
        return [e for e, ok in zip(edges, alive) if ok]

    def apply(self, play, buildings, props, trees, roads_union, sidewalks):
        for p in self.pins:
            if not play.intersects(p.poly_t):
                print("pin", p.name, "outside play area, skipped", flush=True)
                continue
            p.active = True
            buildings, props, trees = self._apply_one(p, buildings, props, trees, roads_union, sidewalks)
        return buildings, props, trees

    def _apply_one(self, p, buildings, props, trees, roads_union, sidewalks):
        dx, dz = p.delta
        poly = p.poly_t
        shapely.prepare(poly)
        st = {}

        def inside_pts(items):
            if not items:
                return []
            xy = np.array([(it[0], it[1]) for it in items], dtype=float)
            return shapely.contains_xy(poly, xy[:, 0], xy[:, 1]).tolist()

        bhit = []
        for b in buildings:
            c = Point(b["c"])
            if poly.contains(c):
                bhit.append(True)
                continue
            g = Polygon(b["ring"])
            bhit.append(g.is_valid and poly.intersection(g).area > 0.5 * g.area)
        kb = [b for b, h in zip(buildings, bhit) if not h]
        st["buildings removed"] = len(buildings) - len(kb)
        ph = inside_pts(props)
        kp = [it for it, h in zip(props, ph) if not h]
        st["props removed"] = len(props) - len(kp)
        th = inside_pts(trees)
        kt = [it for it, h in zip(trees, th) if not h]
        st["trees removed"] = len(trees) - len(kt)

        new_b = []
        for e in p.data["buildings"]:
            ring = [(e["r"][i] + dx, e["r"][i + 1] + dz) for i in range(0, len(e["r"]), 2)]
            tris = [(e["t"][i] + dx, e["t"][i + 1] + dz) for i in range(0, len(e["t"]), 2)]
            c = Polygon(ring).centroid
            b = {"ring": ring, "tris": tris, "h": e["h"], "k": e["k"], "c": (c.x, c.y), "hs": e["hs"], "m": True}
            for k_ in ("rf", "st", "lm", "lk", "rel", "hx"):
                if k_ in e:
                    b[k_] = e[k_]
            if "tw" in e:
                b["tw"] = [e["tw"][0] + dx, e["tw"][1] + dz, e["tw"][2]]
            new_b.append(b)
        new_p, new_t = [], []
        p.items_t = {"props": [], "trees": []}
        for e in p.data["props"]:
            it = list(e["e"])
            it[0] += dx
            it[1] += dz
            new_p.append(it)
            p.items_t["props"].append((it, e["o"]))
        for e in p.data["trees"]:
            it = list(e["e"])
            it[0] += dx
            it[1] += dz
            new_t.append(it)
            p.items_t["trees"].append((it, e["o"]))
        st["buildings pinned"] = len(new_b)
        st["props pinned"] = len(new_p)
        st["trees pinned"] = len(new_t)

        warn = []
        ru = roads_union
        sw = sidewalks
        shapely.prepare(ru)
        shapely.prepare(sw)
        sw_in = sw.buffer(-0.2)
        bad_b = 0
        for b in new_b:
            g = Polygon(b["ring"])
            if g.is_valid and (ru.intersection(g).area > 0.05 or sw.intersection(g).area > 0.05):
                bad_b += 1
        bad_p = 0
        for it in new_p:
            pt = Point(it[0], it[1])
            if ru.contains(pt) or sw_in.contains(pt):
                bad_p += 1
        bad_t = 0
        for it in new_t:
            pt = Point(it[0], it[1])
            if ru.contains(pt):
                bad_t += 1
        outside = [b for b in kb if Point(b["c"]).distance(poly) < 30.0]
        clash = 0
        if outside:
            pins_geo = unary_union([Polygon(b["ring"]) for b in new_b]) if new_b else Polygon()
            for b in outside:
                g = Polygon(b["ring"])
                if g.is_valid and pins_geo.intersection(g).area > 0.3:
                    clash += 1
        st["pinned buildings on road/sidewalk"] = bad_b
        st["pinned props on road/sidewalk"] = bad_p
        st["pinned trees on road"] = bad_t
        st["generated buildings overlapping pinned"] = clash

        pav_old = translate(p.paved(), dx, dz)
        reach = poly.buffer(PAVED_REACH)
        new_pav = unary_union(_polys(unary_union([ru, sw]).intersection(reach)))
        gap = None
        sym = None
        if not pav_old.is_empty and not new_pav.is_empty:
            old_c = pav_old.intersection(reach)
            sym = old_c.symmetric_difference(new_pav).intersection(poly.buffer(PAVED_REACH - 3.0)).area
            bd = new_pav.boundary
            worst = 0.0
            worst_at = None
            near = poly.buffer(PAVED_REACH - 3.0)
            for ln in _lines(old_c.boundary):
                n = max(2, int(ln.length))
                for i in range(n + 1):
                    q = ln.interpolate(i * ln.length / n)
                    if not near.contains(q):
                        continue
                    dq = bd.distance(q)
                    if dq > worst:
                        worst = dq
                        worst_at = [round(q.x, 1), round(q.y, 1)]
            gap = worst
            st["paved worst gap at"] = worst_at
        st["paved max boundary gap m"] = None if gap is None else round(gap, 3)
        st["paved symmetric difference m2"] = None if sym is None else round(sym, 2)
        fail = bad_b + bad_p + bad_t + clash
        if fail:
            warn.append("pinned items overlap new roads/sidewalks/buildings: %d" % fail)
        if gap is not None and gap > GAP_NOTE:
            print("PIN NOTE", p.name, "pinned road/sidewalk geometry differs from the new roads by %.2f m near %s" % (gap, st.get("paved worst gap at")), flush=True)
        p.stats = st
        for w in warn:
            print("PIN WARNING", p.name, w, flush=True)
        print("PIN AUDIT", p.name, json.dumps(st), "OK" if not warn else "FAILED", flush=True)
        st["roads pruned (all pins)"] = self.pruned
        self.report.append({"name": p.name, "delta": [round(dx, 3), round(dz, 3)], "stats": st, "warnings": warn})
        return kb + new_b, kp + new_p, kt + new_t

    def chunk_hook(self, data, full, inner, clip):
        cx, cz = data["cx"], data["cz"]
        ox, oz = data["origin"]
        hk = []
        for p in self.pins:
            if not p.active:
                continue
            for kind in ("props", "trees"):
                for it, old in p.items_t[kind]:
                    if int(math.floor(it[0] / CHUNK)) == cx and int(math.floor(it[1] / CHUNK)) == cz:
                        hk.append([r2(it[0] - ox), r2(it[1] - oz), old[0], old[1]])
            self._patch_splat(p, data, ox, oz)
        if hk:
            data["hk"] = hk

    def _patch_splat(self, p, data, ox, oz):
        sp = p.data.get("splat")
        if not sp or "splat" not in data:
            return
        sx, sz = int(round(p.delta[0])), int(round(p.delta[1]))
        x0, z0 = sp["x0"] + sx, sp["z0"] + sz
        w, h = sp["w"], sp["h"]
        if x0 >= ox + CHUNK or x0 + w <= ox or z0 >= oz + CHUNK or z0 + h <= oz:
            return
        pin_img = Image.open(io.BytesIO(base64.b64decode(sp["png"]))).convert("RGBA")
        base = Image.open(io.BytesIO(base64.b64decode(data["splat"]))).convert("RGB")
        px = pin_img.load()
        bx = base.load()
        for j in range(h):
            gz = z0 + j - int(oz)
            if gz < 0 or gz >= CHUNK:
                continue
            for i in range(w):
                gx = x0 + i - int(ox)
                if gx < 0 or gx >= CHUNK:
                    continue
                r, g, b, a = px[i, j]
                if a == 255:
                    bx[gx, gz] = (r, g, b)
        buf = io.BytesIO()
        base.save(buf, "PNG", optimize=True)
        data["splat"] = base64.b64encode(buf.getvalue()).decode("ascii")

    def region_hook(self, region):
        for r in self.report:
            for p in self.pins:
                if p.name == r["name"] and hasattr(p, "splice"):
                    r["splice"] = p.splice
        region["pins"] = self.report


def _segments(g):
    if g is None or g.is_empty:
        return []
    if g.geom_type == "LineString":
        return [g]
    out = []
    for s_ in getattr(g, "geoms", []):
        out.extend(_segments(s_))
    return out


def _piece_edge(e, ln, piece, nodes, ring_nodes, local=None, local_shift=(0.0, 0.0), cache=None):
    cs = [list(c) for c in piece.coords]
    if ln.project(Point(cs[0])) > ln.project(Point(cs[-1])):
        cs.reverse()
    ends = {}
    for key, c, orig in (("a", cs[0], ln.coords[0]), ("b", cs[-1], ln.coords[-1])):
        if math.hypot(c[0] - orig[0], c[1] - orig[1]) < 0.05:
            if local is None:
                ends[key] = (e[key], False)
            else:
                lid = e[key]
                if lid not in cache:
                    cache[lid] = len(nodes)
                    nodes.append([r2(local[lid][0] + local_shift[0]), r2(local[lid][1] + local_shift[1])])
                ends[key] = (cache[lid], False)
        else:
            nodes.append([r2(c[0]), r2(c[1])])
            ends[key] = (len(nodes) - 1, True)
    ne = {k: v for k, v in e.items() if k not in ("a", "b", "pts")}
    ne["a"], ne["b"] = ends["a"][0], ends["b"][0]
    ne["_new_a"], ne["_new_b"] = ends["a"][1], ends["b"][1]
    cs[0] = list(nodes[ne["a"]])
    cs[-1] = list(nodes[ne["b"]])
    ne["pts"] = cs
    if e.get("rb"):
        ring_nodes.add(ne["a"])
        ring_nodes.add(ne["b"])
    return ne


def _shift_end(e, key, old, tgt):
    sx, sz = tgt[0] - old[0], tgt[1] - old[1]
    pts = e["pts"]
    if key == "a":
        seq = list(range(len(pts)))
    else:
        seq = list(range(len(pts) - 1, -1, -1))
    run = 0.0
    prev = pts[seq[0]]
    for n, k in enumerate(seq):
        if n:
            run += math.hypot(pts[k][0] - prev[0], pts[k][1] - prev[1])
            prev = pts[k]
        w = max(0.0, 1.0 - run / FADE)
        if w <= 0.0:
            break
        pts[k] = [pts[k][0] + sx * w, pts[k][1] + sz * w]


def _components(edges, alive):
    parent = {}

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for e, ok in zip(edges, alive):
        if not ok:
            continue
        parent.setdefault(e["a"], e["a"])
        parent.setdefault(e["b"], e["b"])
        ra, rb = find(e["a"]), find(e["b"])
        if ra != rb:
            parent[ra] = rb
    return len({find(a) for a in parent})


def _lines(g):
    if g is None or g.is_empty:
        return []
    if g.geom_type == "LineString":
        return [g]
    out = []
    for s in getattr(g, "geoms", []):
        out.extend(_lines(s))
    return out
