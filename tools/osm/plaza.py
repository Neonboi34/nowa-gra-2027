import hashlib
import json
import math
import os
import random

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import nearest_points, unary_union
from shapely.strtree import STRtree

from geo import to_real
from warp import PLAZAS

BENCH, BIN = 0, 5
FOUNTAIN, STATUE, CAFE, PLANTER, RACK, BOLLARD, LAMP, INFO = 27, 28, 29, 30, 31, 32, 33, 34
MINOR = {"residential", "service", "living_street", "unclassified"}
SKIP_BUILDINGS = {"roof", "carport", "garage", "garages", "shed", "hut", "kiosk", "container", "construction",
                  "ruins", "greenhouse", "cabin", "toilets", "bunker", "transformer_tower", "service"}
SHOP_BUILDINGS = {"retail", "commercial", "supermarket", "kiosk"}
REAL_SCALE = 0.33
FRONT_DIST = 20.0
MIN_AREA = 12.0


def _prep(g):
    shapely.prepare(g)
    return g


def _polys(g):
    if g is None or g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g]
    out = []
    for s in getattr(g, "geoms", []):
        out.extend(_polys(s))
    return out


def _level(tags):
    try:
        return float(str(tags.get("building:levels", "")).replace(",", ".").split(";")[0])
    except ValueError:
        return None


def _height_tag(tags):
    try:
        return float(str(tags.get("height", "")).replace(",", ".").split()[0])
    except (ValueError, IndexError):
        return None


class Plazas:
    def __init__(self, br, mapper, play, els):
        self.br = br
        self.mapper = mapper
        self.play = play
        self.warp = mapper.warp
        self.entries = []
        self.nodes = {}
        self.shapes = {}
        self.blds = []
        self.props = []
        self.trees = []
        self.lm_ids = set()
        self.lm_plots = []
        self.paving = Polygon()
        self.counts = {}
        parts = []
        for pl in PLAZAS:
            cx, cz = to_real(pl["lat"], pl["lon"])
            sq = None
            for it in els:
                if it["k"] != "square" or "outer" not in it:
                    continue
                if "osm" in pl:
                    ok = it["id"] == pl["osm"]
                else:
                    ok = it["tags"].get("place") == "square" and it["tags"].get("name") == pl["name"]
                if ok and (sq is None or len(it["outer"]) > len(sq["outer"])):
                    sq = it
            if sq is None:
                continue
            rp = Polygon([to_real(la, lo) for la, lo in sq["outer"]])
            if not rp.is_valid:
                rp = rp.buffer(0)
            gp = mapper.geom(rp, 5.0)
            gp = max(_polys(gp.buffer(0)), key=lambda p: p.area)
            poly = Polygon(gp.exterior).buffer(0)
            mrr = list(poly.minimum_rotated_rectangle.exterior.coords)
            e0 = (mrr[1][0] - mrr[0][0], mrr[1][1] - mrr[0][1])
            e1 = (mrr[2][0] - mrr[1][0], mrr[2][1] - mrr[1][1])
            e = e0 if math.hypot(*e0) >= math.hypot(*e1) else e1
            axis = math.atan2(e[1], e[0])
            if axis > math.pi / 2:
                axis -= math.pi
            elif axis <= -math.pi / 2:
                axis += math.pi
            from warp import Center
            c = Center(pl["name"], cx, cz, 0.5, pl["core"], "plaza")
            lo, hi = c.rc, c.rt
            for _ in range(40):
                mid = (lo + hi) * 0.5
                if self.warp.local_scale(cx + mid, cz) >= REAL_SCALE:
                    lo = mid
                else:
                    hi = mid
            r33 = lo
            disc = Point(cx, cz).buffer(r33, quad_segs=24)
            zone_g = mapper.geom(disc, 15.0)
            cen = gp.centroid
            self.entries.append({"name": pl["name"], "center_real": (cx, cz), "poly": poly, "axis": axis,
                                 "pos": (cen.x, cen.y), "r33": r33})
            parts.append((poly, zone_g, rp))
            print("plaza", pl["name"], "game area", round(poly.area), "axis deg", round(math.degrees(axis), 1),
                  "real zone radius m", round(r33), flush=True)
        if not self.entries:
            self.zone = Polygon()
            self.real_zone = Polygon()
            return
        self.zone = _prep(unary_union([p[0] for p in parts]))
        self.real_zone = _prep(unary_union([p[1] for p in parts]))
        self.sq_real = unary_union([p[2] for p in parts])
        for it in els:
            if "c" in it:
                x, z = mapper.pt(*to_real(it["c"][0], it["c"][1]))
                self.nodes.setdefault(it["k"], []).append((x, z, it["tags"], it["id"]))
            elif it["k"] == "building":
                self.blds.append(it)
            elif "pts" in it:
                rp = [to_real(la, lo) for la, lo in it["pts"]]
                if it["closed"] and it["k"] in ("fountain", "planter", "flowerbed", "art", "bike", "bench"):
                    p = Polygon(rp)
                    if not p.is_valid:
                        p = p.buffer(0)
                    if p.is_empty:
                        continue
                    g = mapper.geom(p, 3.0)
                else:
                    g = mapper.geom(LineString(rp), 5.0)
                if not g.is_empty:
                    self.shapes.setdefault(it["k"], []).append((g, it["tags"], it["id"]))

    def add_avoid(self, avoid):
        parts = [self.real_zone, self.zone]
        if avoid is not None:
            parts.append(avoid)
        return _prep(unary_union(parts))

    def prune_roads(self, edges):
        cands = []
        for i, ed in enumerate(edges):
            if ed["cls"] not in MINOR:
                continue
            ln = LineString(ed["pts"])
            if ln.length < 1e-6:
                continue
            inside = ln.intersection(self.zone).length
            if inside >= 0.5 * ln.length:
                cands.append((inside, i))
        cands.sort(reverse=True)
        alive = [True] * len(edges)

        def comps():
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

        base = comps()
        removed = []
        for _, i in cands:
            alive[i] = False
            if comps() > base:
                alive[i] = True
            else:
                removed.append(i)
        out = [e for e, ok in zip(edges, alive) if ok]
        print("plaza roads removed", len(removed), "of", len(cands), "candidates",
              [edges[i]["name"] or edges[i]["cls"] for i in removed[:12]], flush=True)
        self.counts["roads removed"] = len(removed)
        return out

    def landmarks(self, path, lod1):
        br = self.br
        plots, meta = [], []
        if not path or not os.path.exists(path):
            return plots, meta
        with open(path, encoding="utf-8") as f:
            cands = sorted(json.load(f)["elements"], key=lambda e: -e["score"])
        for el in cands:
            rp = [to_real(la, lo) for la, lo in el["ring"]]
            rpoly = br._clean_poly(Polygon(rp))
            if rpoly is None or rpoly.area < 50.0:
                continue
            rc = rpoly.centroid
            gx, gz = self.mapper.pt(rc.x, rc.y)
            if not self.real_zone.contains(Point(gx, gz)) or not self.play.contains(Point(gx, gz)):
                continue
            wp = br._clean_poly(self.mapper.geom(Polygon(rp), 8.0))
            if wp is None:
                continue
            ext = Polygon(wp.exterior)
            if ext.area < 20.0:
                continue
            poly = br._thick_fix(ext, 1.0)
            poly = br._clean_poly(poly.simplify(0.25))
            if poly is None or len(poly.exterior.coords) < 5:
                poly = ext.minimum_rotated_rectangle
            poly = orient(Polygon(poly.exterior), 1.0)
            ring = [(br.r2(x), br.r2(z)) for x, z in list(poly.exterior.coords)[:-1]]
            garea = poly.area
            kind = el["kind"]
            hmed = lod1.median_in(rpoly) if lod1 is not None else None
            top = lod1.top_in(rpoly) if lod1 is not None else None
            h = hmed if hmed is not None else br.LM_DEFAULT_H.get(kind, 12.0)
            h = max(br.LM_H_CLAMP[0], min(br.LM_H_CLAMP[1], h))
            h = min(h, max(8.0, 1.7 * math.sqrt(garea)))
            hx, tw = None, None
            if top is not None and kind in br.LM_TOWER_KINDS and top[0] > br.LM_TOWER_RATIO * h:
                side = max(3.5, min(8.0, 0.32 * math.sqrt(garea)))
                tp = self.warp.apply(np.array([[top[1], top[2]]]))[0]
                spot = br._tower_spot(poly, (tp[0], tp[1]), side)
                if spot is not None:
                    hx = br.r2(max(br.LM_H_CLAMP[0], min(br.LM_H_CLAMP[1], top[0])))
                    tw = [br.r2(spot[0]), br.r2(spot[1]), br.r2(spot[2])]
            lid = el["osm"]
            wl, wd, _ = br._mrr_dims(rpoly)
            _, _, rot = br._mrr_dims(poly)
            pc = poly.centroid
            rel = br._church_rel(el) if kind == "church" else None
            plot = {"ring": ring, "tris": br._tri_list(poly), "h": br.r2(h), "k": "landmark", "c": (pc.x, pc.y),
                    "lm": lid, "lk": kind, "m": True}
            if rel:
                plot["rel"] = rel
            if hx is not None:
                plot["hx"] = hx
                plot["tw"] = tw
            plots.append(plot)
            m = {"id": lid, "osm": lid, "name": el.get("name", ""), "kind": kind, "wikidata": el.get("wikidata", ""),
                 "game_center": [br.r2(pc.x), br.r2(pc.y)], "rot_deg": br.r2(rot), "k": 1.0,
                 "real_size": [br.r2(wl), br.r2(wd)], "game_ring": [[x, z] for x, z in ring], "real_height": br.r2(h),
                 "game_area": br.r2(garea), "thickness": br.r2(2.0 * garea / max(poly.length, 1e-6)), "grown": 1.0}
            if rel:
                m["rel"] = rel
            if hx is not None:
                m["hx"] = hx
                m["tw"] = tw
            meta.append(m)
            self.lm_ids.add(lid)
            dims = br._mrr_dims(poly)
            print("plaza landmark", lid, el.get("name", ""), kind, "game %.1f x %.1f" % (dims[0], dims[1]),
                  "h", round(h, 1), flush=True)
        self.lm_plots = plots
        self.counts["landmarks"] = len(plots)
        return plots, meta

    def real_buildings(self, lots, roads_union, sidewalks, lod1):
        br = self.br
        local = self.real_zone.buffer(30.0)
        _prep(local)
        lm_geo = [Polygon(p["ring"]).buffer(0.3, join_style="mitre") for p in self.lm_plots]
        cut_parts = _polys(roads_union.intersection(local).buffer(0.2, quad_segs=2))
        cut_parts += _polys(sidewalks.intersection(local))
        cut_parts += [self.zone] + lm_geo
        ctree = STRtree(cut_parts)
        out = []
        dropped = {}
        for it in self.blds:
            if it["id"] in self.lm_ids:
                continue
            tags = it["tags"]
            b = tags.get("building")
            if b in SKIP_BUILDINGS:
                dropped["type"] = dropped.get("type", 0) + 1
                continue
            rp = Polygon([to_real(la, lo) for la, lo in it["outer"]])
            if not rp.is_valid:
                rp = rp.buffer(0)
            if rp.is_empty or rp.area < 15.0:
                continue
            gp = self.mapper.geom(Polygon(rp.exterior) if rp.geom_type == "Polygon" else rp, 12.0)
            if gp.is_empty or not self.real_zone.contains(gp.centroid) or not self.play.contains(gp.centroid):
                continue
            idx = ctree.query(gp)
            g = gp
            if len(idx):
                g = gp.difference(unary_union([cut_parts[i] for i in idx]))
            if g.is_empty:
                dropped["cut"] = dropped.get("cut", 0) + 1
                continue
            g = g.buffer(-0.25, join_style="mitre").buffer(0.25, join_style="mitre")
            med = lod1.median_in(rp) if lod1 is not None else None
            lv = _level(tags)
            htag = _height_tag(tags)
            measured = med is not None
            if med is not None:
                h0 = med
            elif htag is not None:
                h0 = htag
            elif lv is not None:
                h0 = lv * 3.2 + 1.0
            elif b in SHOP_BUILDINGS:
                h0 = 5.0
            elif b == "apartments":
                h0 = 16.0
            else:
                h0 = 9.5
            for piece in _polys(g):
                piece = Polygon(piece.exterior).simplify(0.3)
                if piece.is_empty or piece.area < MIN_AREA or len(piece.exterior.coords) < 4:
                    dropped["small"] = dropped.get("small", 0) + 1
                    continue
                piece = orient(piece, 1.0)
                ga = piece.area
                h = h0
                if ga < 150.0:
                    h = min(h, max(8.0, 1.7 * math.sqrt(ga)))
                lvl = lv if lv is not None else h0 / 3.2
                if h > 18.0 or (lv is not None and lv >= 6):
                    kind = "blok"
                elif (b in SHOP_BUILDINGS or tags.get("shop")) and h <= 8.0:
                    kind = "hall" if ga > 1000.0 else "shop"
                elif h < 7.5 and lvl < 2.6:
                    kind = "house" if ga <= 160.0 else ("hall" if ga > 400.0 else "shop")
                else:
                    kind = "kamienica"
                clo, chi = br.HEIGHT_CLAMP[kind]
                h = max(clo, min(chi, h))
                ring = list(piece.exterior.coords)[:-1]
                ent = {"ring": ring, "tris": br._tri_list(piece), "h": br.r2(h), "k": kind,
                       "c": (piece.centroid.x, piece.centroid.y), "m": measured}
                near = self.zone.distance(piece) <= FRONT_DIST
                if near and kind in ("kamienica", "house", "shop"):
                    ent["st"] = "rynek"
                    ent["rf"] = 1
                elif kind == "kamienica":
                    ent["rf"] = 1
                out.append(ent)
        kinds = {}
        for e in out:
            kinds[e["k"]] = kinds.get(e["k"], 0) + 1
        print("real buildings", len(out), kinds, "rynek style", sum(1 for e in out if e.get("st")),
              "dropped", dropped, flush=True)
        self.counts["real buildings"] = len(out)
        kept = []
        prepared = self.real_zone
        for lp in _polys(lots):
            if lp.intersection(prepared).area >= 0.5 * lp.area:
                continue
            kept.append(lp)
        removed = len(_polys(lots)) - len(kept)
        print("lots removed for real footprints", removed, "of", len(_polys(lots)), flush=True)
        self.counts["lots removed"] = removed
        lots_f = unary_union(kept) if kept else Polygon()
        return out, lots_f

    def furnish(self, bfoot, roads_union, water, walks, seed):
        br = self.br
        rng = random.Random(seed + 41)
        near_z = self.real_zone.buffer(5.0)
        local = self.real_zone.buffer(30.0)
        _prep(local)
        rloc = roads_union.intersection(local)
        _prep(rloc)
        bad = unary_union([bfoot.intersection(local).buffer(0.3, quad_segs=2), rloc.buffer(0.3, quad_segs=2),
                           water.intersection(local)])
        _prep(bad)
        pave = Polygon()
        for e in self.entries:
            pave = pave.union(e["poly"])
        pave = pave.difference(roads_union).difference(bfoot)
        pave = unary_union([p_ for p_ in _polys(pave) if p_.area > 2.0])
        self.paving = pave
        _prep(pave)
        plaza_b = self.zone.buffer(15.0)
        _prep(plaza_b)
        lamp_b = self.zone.buffer(10.0)
        _prep(lamp_b)
        wl = []
        for w_ in walks:
            ln = LineString(w_["pts"])
            if ln.intersects(local):
                wl.append(ln)
        wtree = STRtree(wl) if wl else None
        clines = []
        for e_ in self.entries:
            cen = e_["pos"]
            ax_ = e_["axis"]
            clines.append(LineString([(cen[0] - math.cos(ax_) * 150.0, cen[1] - math.sin(ax_) * 150.0),
                                      (cen[0] + math.cos(ax_) * 150.0, cen[1] + math.sin(ax_) * 150.0)]))

        def near_entry(x, z):
            return min(range(len(self.entries)), key=lambda i: math.hypot(self.entries[i]["pos"][0] - x, self.entries[i]["pos"][1] - z))

        def axis_at(x, z):
            return self.entries[near_entry(x, z)]["axis"]

        def face_walk(x, z):
            pt = Point(x, z)
            if wtree is not None:
                hit = wtree.query_nearest(pt, max_distance=12.0)
                if len(hit):
                    q = nearest_points(wl[int(hit[0])], pt)[0]
                    if math.hypot(q.x - x, q.y - z) > 0.3:
                        return br._yaw_face(q.x - x, q.y - z)
            q = nearest_points(clines[near_entry(x, z)], pt)[0]
            if math.hypot(q.x - x, q.y - z) > 0.3:
                return br._yaw_face(q.x - x, q.y - z)
            return 0.0

        def okpt(x, z):
            return self.play.contains(Point(x, z)) and not bad.contains(Point(x, z))

        def collect(kind, zone, shape_kinds=True):
            pts = []
            for x, z, tags, _ in self.nodes.get(kind, []):
                if zone.contains(Point(x, z)):
                    pts.append((x, z, tags))
            for g, tags, _ in self.shapes.get(kind, []):
                c = g.centroid if g.geom_type in ("Polygon", "MultiPolygon") else g.interpolate(0.5, normalized=True)
                if zone.contains(c):
                    pts.append((c.x, c.y, tags, g))
            return pts

        def dpl(x, z):
            return self.zone.distance(Point(x, z))

        props = []
        counts = {}

        def put(kind, items):
            counts[kind] = counts.get(kind, 0) + len(items)
            props.extend(items)

        bench = [[x, z] for x, z, *_ in collect("bench", plaza_b) if okpt(x, z)]
        bench.sort(key=lambda p_: dpl(p_[0], p_[1]))
        bench = br.dedupe_pts(bench, 2.2)
        put(BENCH, [[br.r2(x), br.r2(z), br.r2(face_walk(x, z)), BENCH] for x, z in bench])

        bins = [[x, z] for x, z, *_ in collect("bin", plaza_b) if okpt(x, z)]
        bins.sort(key=lambda p_: dpl(p_[0], p_[1]))
        bins = br.dedupe_pts(bins, 2.0)
        put(BIN, [[br.r2(x), br.r2(z), br.r2(rng.uniform(-math.pi, math.pi)), BIN] for x, z in bins])

        lamps = [[x, z] for x, z, *_ in collect("lamp", lamp_b) if okpt(x, z)]
        lamps.sort(key=lambda p_: dpl(p_[0], p_[1]))
        lamps = br.dedupe_pts(lamps, 8.0)
        put(LAMP, [[br.r2(x), br.r2(z), 0.0, LAMP] for x, z in lamps])
        self.lamp_pts = lamps

        plant = []
        for it in collect("planter", plaza_b):
            x, z = it[0], it[1]
            if not okpt(x, z):
                continue
            size = 1.5
            if len(it) > 3 and it[3].geom_type in ("Polygon", "MultiPolygon"):
                size = max(1.0, min(2.5, math.sqrt(it[3].area)))
            plant.append([x, z, size])
        plant = br.dedupe_pts(plant, 3.0)
        put(PLANTER, [[br.r2(x), br.r2(z), 0.0, PLANTER, br.r2(s_)] for x, z, s_ in plant])

        racks = [[x, z] for x, z, *_ in collect("bike", plaza_b) if okpt(x, z)]
        racks = br.dedupe_pts(racks, 2.0)
        put(RACK, [[br.r2(x), br.r2(z), br.r2(axis_at(x, z)), RACK] for x, z in racks])

        infos = [[x, z] for x, z, *_ in collect("info", plaza_b) if okpt(x, z)]
        infos = br.dedupe_pts(infos, 5.0)
        put(INFO, [[br.r2(x), br.r2(z), br.r2(face_walk(x, z)), INFO] for x, z in infos])

        arts = []
        for it in collect("art", plaza_b):
            tags = it[2]
            if tags.get("tourism") == "artwork" and tags.get("artwork_type") not in (None, "statue", "sculpture", "bust", "installation"):
                continue
            if okpt(it[0], it[1]):
                arts.append([it[0], it[1]])
        arts = br.dedupe_pts(arts, 3.0)
        put(STATUE, [[br.r2(x), br.r2(z), br.r2(face_walk(x, z)), STATUE] for x, z in arts])

        fnt = []
        for g, tags, _ in self.shapes.get("fountain", []):
            if g.geom_type not in ("Polygon", "MultiPolygon") or g.area < 2.0:
                continue
            c = g.centroid
            if not near_z.contains(c) or not self.play.contains(c):
                continue
            fnt.append((c.x, c.y, max(1.2, min(6.0, math.sqrt(g.area / math.pi)))))
        for x, z, tags, _ in [(a, b, c_, d) for a, b, c_, d in self.nodes.get("fountain", [])]:
            if near_z.contains(Point(x, z)):
                fnt.append((x, z, 1.8))
        fnt.sort(key=lambda f_: -f_[2])
        kept = []
        for x, z, r in fnt:
            if all(math.hypot(x - kx, z - kz) > max(2.0, kr * 0.8) for kx, kz, kr in kept):
                kept.append((x, z, r))
        put(FOUNTAIN, [[br.r2(x), br.r2(z), 0.0, FOUNTAIN, br.r2(r)] for x, z, r in kept])
        self.fountains = kept

        bol = [[x, z] for x, z, *_ in collect("bollard", plaza_b) if okpt(x, z)]
        edge = pave.boundary.intersection(rloc.buffer(0.5, quad_segs=2))
        wlines = shapely.union_all(wl) if wl else None
        osm_n = len(bol)
        for ln in [g for g in getattr(edge, "geoms", [edge]) if g.geom_type == "LineString" and g.length > 2.0]:
            n = int(ln.length // 2.0)
            for i in range(n):
                p = ln.interpolate((i + 0.5) * ln.length / n)
                if wlines is not None and wlines.distance(p) < 3.5:
                    continue
                q = nearest_points(rloc, p)[0]
                d = math.hypot(p.x - q.x, p.y - q.y)
                if d < 1e-6:
                    continue
                ux, uz = (p.x - q.x) / d, (p.y - q.y) / d
                bx, bz = p.x + ux * 0.6, p.y + uz * 0.6
                if pave.contains(Point(bx, bz)) and okpt(bx, bz):
                    bol.append([bx, bz])
        bol = br.dedupe_pts(bol, 1.5)
        put(BOLLARD, [[br.r2(x), br.r2(z), 0.0, BOLLARD] for x, z in bol])
        counts["bollard osm"] = osm_n

        tr = []
        for x, z, *_ in collect("tree", self.real_zone):
            if okpt(x, z):
                tr.append([x, z])
        for g, tags, _ in self.shapes.get("tree_row", []):
            if g.length < 2.0 or not g.intersects(self.real_zone):
                continue
            n = max(1, int(g.length // 5.0))
            for s_ in (np.arange(n) + 0.5) * g.length / n:
                p = g.interpolate(float(s_))
                if okpt(p.x, p.y) and self.real_zone.contains(p):
                    tr.append([p.x, p.y])
        tr.sort(key=lambda p_: dpl(p_[0], p_[1]))
        tr = br.dedupe_pts(tr, 4.0)
        self.trees = [[br.r2(x), br.r2(z), br.r2(rng.uniform(1.8, 3.2)), 1] for x, z in tr]
        counts["trees"] = len(self.trees)

        cafes = self.cafe_sets(pave, bfoot, wl, kept, rng)
        put(CAFE, cafes)
        self.props = props
        self.counts.update({("prop %d" % k if isinstance(k, int) else k): v for k, v in counts.items()})
        print("plaza furniture", {k: v for k, v in counts.items()}, "paving m2", round(pave.area), flush=True)
        return pave

    def cafe_sets(self, pave, bfoot, wl, fnt, rng):
        br = self.br
        inner = pave.buffer(-1.0)
        if inner.is_empty:
            return []
        _prep(inner)
        lmg = unary_union([Polygon(p["ring"]) for p in self.lm_plots]) if self.lm_plots else Polygon()
        lm_ix = lmg.buffer(0.8) if not lmg.is_empty else None
        lm_clear = lmg.buffer(5.0) if not lmg.is_empty else None
        bl = bfoot.intersection(self.real_zone.buffer(30.0))
        _prep(bl)
        wtree = STRtree(wl) if wl else None
        eats = [(x, z) for x, z, *_ in self.nodes.get("eat", []) if self.real_zone.contains(Point(x, z))]
        for g, tags, _ in self.shapes.get("eat", []):
            c = g.centroid
            eats.append((c.x, c.y))
        cand = []
        for poly in _polys(pave):
            poly = orient(poly, 1.0)
            for ring in [poly.exterior] + list(poly.interiors):
                ln = LineString(ring.coords)
                n = int(ln.length // 3.25)
                if n < 1:
                    continue
                for i in range(n):
                    t = (i + 0.5) * ln.length / n
                    p = ln.interpolate(t)
                    a = ln.interpolate(max(0.0, t - 0.6))
                    b = ln.interpolate(min(ln.length, t + 0.6))
                    dx, dz = b.x - a.x, b.y - a.y
                    dl = math.hypot(dx, dz)
                    if dl < 1e-6:
                        continue
                    tx, tz = dx / dl, dz / dl
                    nx, nz = -tz, tx
                    if bl.distance(p) > 0.7:
                        continue
                    if lm_ix is not None and lm_ix.contains(p):
                        continue
                    near_eat = any(math.hypot(p.x - ex, p.y - ez) <= 8.0 for ex, ez in eats)
                    north = nz > 0.45
                    if not (north or near_eat):
                        continue
                    cand.append((p.x, p.y, nx, nz, tx, tz, near_eat))
        out = []
        for x, z, nx, nz, tx, tz, eat in cand:
            rows = (4.4, 6.9) if eat else (4.4,)
            for d in rows:
                sx, sz = x + nx * d, z + nz * d
                pt = Point(sx, sz)
                if not inner.contains(pt):
                    continue
                if lm_clear is not None and lm_clear.contains(pt):
                    continue
                if any(math.hypot(sx - fx, sz - fz) < fr + 2.0 for fx, fz, fr in fnt):
                    continue
                if wtree is not None:
                    blocked = False
                    for li in wtree.query(pt.buffer(2.0)):
                        seg = wl[int(li)]
                        if seg.distance(pt) > 2.0:
                            continue
                        q0 = seg.interpolate(max(0.0, seg.project(pt) - 1.0))
                        q1 = seg.interpolate(min(seg.length, seg.project(pt) + 1.0))
                        ax, az = q1.x - q0.x, q1.y - q0.y
                        al = math.hypot(ax, az)
                        if al < 1e-6:
                            continue
                        if abs((ax * tx + az * tz) / al) < 0.82:
                            blocked = True
                            break
                    if blocked:
                        continue
                h = int(hashlib.md5(("%d_%d" % (sx // 9.0, sz // 9.0)).encode()).hexdigest(), 16) % 4
                out.append([sx, sz, br._yaw_face(nx, nz), CAFE, h])
        out = br.dedupe_pts(out, 2.8)
        return [[br.r2(x), br.r2(z), br.r2(y), k, e] for x, z, y, k, e in out]

    def finish(self, trees, props):
        br = self.br
        zone = self.zone

        def strip(items):
            if not items:
                return items
            xy = np.array([(it[0], it[1]) for it in items], dtype=float)
            bad = shapely.contains_xy(zone, xy[:, 0], xy[:, 1])
            return [it for it, b in zip(items, bad.tolist()) if not b]

        n0 = len(trees) + len(props)
        trees = strip(trees)
        props = strip(props)
        if self.trees and trees:
            ot = STRtree(shapely.points([(t[0], t[1]) for t in self.trees]))
            tx = shapely.points([(t[0], t[1]) for t in trees])
            drop = set(ot.query(tx, predicate="dwithin", distance=4.0)[0].tolist())
            trees = [t for i, t in enumerate(trees) if i not in drop]
        if props:
            mine = [(p[0], p[1], p[3]) for p in self.props if p[3] in (FOUNTAIN, STATUE, LAMP)]
            if mine:
                keep = []
                for p in props:
                    bad = False
                    for x, z, k in mine:
                        d = math.hypot(p[0] - x, p[1] - z)
                        if (k in (FOUNTAIN, STATUE) and p[3] in (FOUNTAIN, STATUE) and d < 4.0) or \
                                (k == LAMP and p[3] == 1 and d < 6.0):
                            bad = True
                            break
                    if not bad:
                        keep.append(p)
                props = keep
        print("plaza stripped generic items", n0 - len(trees) - len(props), flush=True)
        return trees + self.trees, props + self.props

    def chunk_hook(self, data, full, inner, clip):
        lay = data["layers"].get("plaza")
        if not lay:
            return
        cx, cz = data["origin"][0] + data["size"] * 0.5, data["origin"][1] + data["size"] * 0.5
        best = min(self.entries, key=lambda e: math.hypot(e["pos"][0] - cx, e["pos"][1] - cz))
        data["plaza_axis"] = round(best["axis"], 4)

    def region_hook(self, region):
        br = self.br
        region["plazas"] = [{"name": e["name"], "pos": [br.r2(e["pos"][0]), br.r2(e["pos"][1])],
                             "axis": round(e["axis"], 4),
                             "ring": [br.r2(v) for x, z in list(e["poly"].exterior.coords) for v in (x, z)]}
                            for e in self.entries]


def load(path, mapper, play, br):
    if not path or not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as f:
        els = json.load(f)["elements"]
    ctx = Plazas(br, mapper, play, els)
    if not ctx.entries:
        return None
    return ctx
