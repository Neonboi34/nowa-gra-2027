import gzip
import json
import math
from collections import defaultdict

import numpy as np
import shapely
from shapely.geometry import LineString, Point
from shapely.strtree import STRtree

WALK_OFF = 1.25
SIDEWALK, PATH, CROSSING = 0, 1, 2
SKIP = {"motorway", "motorway_link"}
TRUNK = {"trunk", "trunk_link"}
MAIN = {"trunk", "primary", "secondary", "tertiary", "trunk_link", "primary_link", "secondary_link"}
MARKED = {"zebra", "marked", "uncontrolled", "traffic_signals"}
UNMARKED = {"unmarked", "informal", "no"}
LINK_R = 4.5
STUB = 3.0
MIN_COMPONENT = 150.0
JOIN_R = 12.0


def r2(v):
    return round(float(v), 2)


def lines_of(g):
    if g is None or g.is_empty:
        return []
    if g.geom_type == "LineString":
        return [g]
    if g.geom_type == "LinearRing":
        return [LineString(g.coords)]
    out = []
    for s in getattr(g, "geoms", []):
        out.extend(lines_of(s))
    return out


def crossing_mark(tags):
    m = tags.get("crossing:markings")
    if m is not None:
        return m != "no"
    if tags.get("crossing_ref") == "zebra":
        return True
    c = tags.get("crossing")
    if c in MARKED:
        return True
    if c in UNMARKED:
        return False
    return None


def _frame(g, d):
    L = g.length
    p = g.interpolate(d)
    p0 = g.interpolate(max(d - 0.6, 0.0))
    p1 = g.interpolate(min(d + 0.6, L))
    ux, uz = p1.x - p0.x, p1.y - p0.y
    ln = math.hypot(ux, uz) or 1.0
    return p.x, p.y, ux / ln, uz / ln


TWIN_GAP = 14.0


def _drop_twin_arms(plans, jr):
    arms = defaultdict(list)
    for p in plans:
        if p["rn"] >= 0:
            arms[p["ei"]].append(p)
    drop = set()
    for ps in arms.values():
        if len(ps) != 2 or abs(ps[0]["s"] - ps[1]["s"]) >= TWIN_GAP or all(p["painted"] for p in ps):
            continue
        keep = max(ps, key=lambda p: (p["painted"], p["sig"] >= 0, p["zebra"], jr[p["rn"]]))
        drop.update(id(p) for p in ps if p is not keep)
    return [p for p in plans if id(p) not in drop]


def _plan_crossings(nodes, edges, jr, deg, signals, ring_nodes, osm_crossings):
    sig_of = {}
    for si, s in enumerate(signals):
        for n in s["nodes"]:
            sig_of[n] = si
    inc = defaultdict(list)
    for ei, e in enumerate(edges):
        inc[e["a"]].append(ei)
        inc[e["b"]].append(ei)

    def is_j(n):
        return deg.get(n, 0) >= 3 or n in sig_of

    lines = [LineString(e["pts"]) for e in edges]
    plans = []
    mid_done = set()

    def mid_plan(ei):
        if ei in mid_done:
            return
        mid_done.add(ei)
        e = edges[ei]
        L = lines[ei].length
        s = L * 0.5
        if e["cls"] in TRUNK or L < 6.0 or s < jr[e["a"]] + 0.5 or L - s < jr[e["b"]] + 0.5:
            return
        plans.append({"ei": ei, "rn": -1, "s": s, "sig": -1, "zebra": False, "painted": False})

    for n, eis in inc.items():
        if not is_j(n):
            continue
        for ei in eis:
            e = edges[ei]
            if e.get("rb") or e["cls"] in SKIP:
                continue
            other = e["b"] if e["a"] == n else e["a"]
            L = lines[ei].length
            sig = sig_of.get(n, -1)
            if sig >= 0 and sig_of.get(other, -2) == sig:
                continue
            if e["cls"] in TRUNK and sig < 0 and n not in ring_nodes:
                continue
            if is_j(other) and L < 18.0:
                mid_plan(ei)
                continue
            d = jr[n] + (6.0 if n in ring_nodes else 1.9)
            far = (jr[other] + 3.4) if is_j(other) else 1.5
            if L < d + 1.5 + far or (sig >= 0 and L < jr[n] + 8.4):
                if sig < 0:
                    mid_plan(ei)
                continue
            s_a = d if e["a"] == n else L - d
            marked = sig >= 0 or e["cls"] in MAIN or n in ring_nodes
            plans.append({"ei": ei, "rn": n, "s": s_a, "sig": sig, "zebra": marked, "painted": sig >= 0})
    plans = _drop_twin_arms(plans, jr)
    by_edge = defaultdict(list)
    for p in plans:
        by_edge[p["ei"]].append(p)
    drivable = [i for i, e in enumerate(edges) if not e.get("rb") and e["cls"] not in SKIP]
    tree = STRtree([lines[i] for i in drivable])
    extra = []
    for line, mark in osm_crossings:
        if line.is_empty or line.length < 0.5:
            continue
        mid = line.interpolate(0.5, normalized=True)
        best = None
        for j in tree.query(mid.buffer(5.0)):
            ei = drivable[int(j)]
            dd = lines[ei].distance(mid)
            if dd < 5.0 and (best is None or dd < best[0]):
                best = (dd, ei)
        if best is None:
            continue
        ei = best[1]
        e = edges[ei]
        g = lines[ei]
        s = g.project(mid)
        _, _, ux, uz = _frame(g, s)
        cx, cz = line.coords[-1][0] - line.coords[0][0], line.coords[-1][1] - line.coords[0][1]
        cl = math.hypot(cx, cz) or 1.0
        if abs(ux * cx + uz * cz) / cl > 0.72:
            continue
        near = None
        for p in by_edge[ei]:
            if abs(p["s"] - s) < 8.0:
                near = p
                break
        if near is not None:
            if mark is not None and not near["painted"]:
                near["zebra"] = mark
            continue
        if s < jr[e["a"]] + 2.0 or s > g.length - jr[e["b"]] - 2.0:
            continue
        if any(abs(p["s"] - s) < 6.0 for p in extra if p["ei"] == ei):
            continue
        zebra = mark if mark is not None else e["cls"] in MAIN
        extra.append({"ei": ei, "rn": -1, "s": s, "sig": -1, "zebra": zebra, "painted": False})
    return plans + extra, lines


ZEB_HALF = 1.75
ZEB_FILL = 0.95


def _zebra_fit(x, z, ux, uz, hw, roads_union):
    rx, rz = -uz, ux
    half = hw - 0.3
    na, nb = 9, 5
    xs, zs = [], []
    for i in range(na):
        a = -half + 2.0 * half * i / (na - 1)
        for j in range(nb):
            b = -ZEB_HALF + 2.0 * ZEB_HALF * j / (nb - 1)
            xs.append(x + rx * a + ux * b)
            zs.append(z + rz * a + uz * b)
    return float(np.mean(shapely.contains_xy(roads_union, np.array(xs), np.array(zs))))


def _probe(p, g, s, edges, curb_tree, curb_parts):
    x, z, ux, uz = _frame(g, s)
    rx, rz = -uz, ux
    hw = edges[p["ei"]]["w"] * 0.5
    reach = hw + WALK_OFF + 2.7
    probe = LineString([(x - rx * reach, z - rz * reach), (x + rx * reach, z + rz * reach)])
    lo, hi = None, None
    for j in curb_tree.query(probe):
        hit = curb_parts[int(j)].intersection(probe)
        for q in shapely.get_parts(shapely.extract_unique_points(hit)):
            t = (q.x - x) * rx + (q.y - z) * rz
            if abs(t) < hw + WALK_OFF - 0.6:
                continue
            if t > 0 and (hi is None or t < hi):
                hi = t
            if t < 0 and (lo is None or t > lo):
                lo = t
    if lo is None or hi is None:
        return None
    return x, z, ux, uz, hw, lo - 0.05, hi + 0.05


def _crossing_lines(plans, lines, edges, curb_tree, curb_parts, roads_union=None):
    out = []
    if roads_union is not None:
        shapely.prepare(roads_union)
    for p in plans:
        g = lines[p["ei"]]
        L = g.length
        check = roads_union is not None and p["zebra"] and not p["painted"]
        offs = [0.0]
        if check:
            away = 1.0
            if p["rn"] >= 0:
                away = 1.0 if edges[p["ei"]]["a"] == p["rn"] else -1.0
            for k in range(1, 9):
                if p["rn"] >= 0:
                    offs.append(away * k)
                else:
                    offs += [k, -k]
        got = None
        first = None
        for off in offs:
            s = p["s"] + off
            if s < 0.5 or s > L - 0.5:
                continue
            r = _probe(p, g, s, edges, curb_tree, curb_parts)
            if r is None:
                continue
            if first is None:
                first = (s, r)
            if not check or _zebra_fit(r[0], r[1], r[2], r[3], r[4], roads_union) >= ZEB_FILL:
                got = (s, r)
                break
        if got is None:
            if first is None:
                continue
            got = first
            if check:
                p["zebra"] = False
        s, (x, z, ux, uz, hw, lo, hi) = got
        rx, rz = -uz, ux
        p["s"] = s
        p.update(x=x, z=z, ux=ux, uz=uz, hw=hw)
        p["line"] = LineString([(x + rx * lo, z + rz * lo), (x + rx * hi, z + rz * hi)])
        out.append(p)
    if not out:
        return out
    tree = STRtree([p["line"] for p in out])
    kept = set()
    keep = []
    for i, p in enumerate(out):
        if any(int(j) in kept for j in tree.query(p["line"], predicate="intersects") if int(j) != i):
            continue
        kept.add(i)
        keep.append(p)
    return keep


def zebra_marks(crossings):
    marks = []
    for p in crossings:
        if not p["zebra"] or p["painted"]:
            continue
        x, z, ux, uz, hw = p["x"], p["z"], p["ux"], p["uz"], p["hw"]
        rx, rz = -uz, ux
        half = hw - 0.3
        k = -half + 0.25
        while k < half - 0.2:
            a = (x + rx * k - ux * 1.5, z + rz * k - uz * 1.5)
            b = (x + rx * k + ux * 1.5, z + rz * k + uz * 1.5)
            marks.append(LineString([a, b]).buffer(0.25, cap_style="flat"))
            k += 1.0
    return marks


class Mask:
    def __init__(self, geoms):
        self.geoms = [g for g in geoms if g is not None and not g.is_empty]
        for g in self.geoms:
            shapely.prepare(g)

    def hit(self, xs, zs):
        out = np.zeros(len(xs), dtype=bool)
        for g in self.geoms:
            out |= shapely.contains_xy(g, xs, zs)
        return out

    def touches_line(self, line, step=0.25):
        cs = np.asarray(shapely.segmentize(line, step).coords)
        return bool(self.hit(cs[:, 0], cs[:, 1]).any())


def _runs(line, keep, step, bridge=None, bridge_max=40.0, gap_max=0.0, bridged=None, max_pts=240):
    cs = np.asarray(shapely.segmentize(line, step).coords)
    if len(cs) < 2:
        return []
    mid = (cs[:-1] + cs[1:]) * 0.5
    ok = keep(mid[:, 0], mid[:, 1])
    if not ok.any():
        return []
    if not ok.all() and (gap_max > 0.0 or bridge is not None):
        seg = np.hypot(cs[1:, 0] - cs[:-1, 0], cs[1:, 1] - cs[:-1, 1])
        d = np.diff(np.concatenate([[1], ok.astype(np.int8), [1]]))
        br = None
        for a, b in zip(np.nonzero(d == -1)[0].tolist(), np.nonzero(d == 1)[0].tolist()):
            if a == 0 or b == len(ok):
                continue
            gl = float(seg[a:b].sum())
            if gl <= gap_max:
                ok[a:b] = True
            elif bridge is not None and gl <= bridge_max:
                if br is None:
                    br = bridge(mid[:, 0], mid[:, 1])
                if br[a:b].all():
                    ok[a:b] = True
                    if bridged is not None:
                        bridged.append(LineString(cs[a:b + 1]))
    if ok.all():
        spans = [(0, len(cs) - 1)]
    else:
        d = np.diff(np.concatenate([[0], ok.astype(np.int8), [0]]))
        spans = list(zip(np.nonzero(d == 1)[0].tolist(), np.nonzero(d == -1)[0].tolist()))
    out = []
    for a, b in spans:
        piece = shapely.simplify(LineString(cs[a:b + 1]), 0.08)
        pc = list(piece.coords)
        for k in range(0, len(pc) - 1, max_pts):
            out.append(LineString(pc[k:k + max_pts + 1]))
    return out


def _node(parts):
    merged = shapely.unary_union(np.array(parts, dtype=object))
    keymap = {}
    nodes = []
    out = []

    def nid(x, z):
        k = (round(x, 2), round(z, 2))
        i = keymap.get(k)
        if i is None:
            i = len(nodes)
            keymap[k] = i
            nodes.append(k)
        return i

    for g in lines_of(merged):
        cs = list(g.coords)
        if len(cs) < 2 or g.length < 1e-3:
            continue
        a = nid(*cs[0])
        b = nid(*cs[-1])
        if a == b and g.length < 1.0:
            continue
        out.append({"a": a, "b": b, "pts": cs, "len": g.length})
    return nodes, out


def _classify(edges, crossings, path_src, path_w):
    if not edges:
        return
    mids = shapely.line_interpolate_point(np.array([LineString(e["pts"]) for e in edges], dtype=object), 0.5, normalized=True)
    for e in edges:
        e["k"] = SIDEWALK
        e["w"] = 2.5
        e["c"] = -1
    if path_src:
        pi, si = STRtree(path_src).query(mids, predicate="dwithin", distance=0.03)
        for i, j in zip(pi.tolist(), si.tolist()):
            edges[i]["k"] = PATH
            edges[i]["w"] = path_w[j]
    if crossings:
        ci, cj = STRtree([c["line"] for c in crossings]).query(mids, predicate="dwithin", distance=0.03)
        for i, j in zip(ci.tolist(), cj.tolist()):
            edges[i]["k"] = CROSSING
            edges[i]["w"] = 3.0
            edges[i]["c"] = j


def _degrees(edges):
    dg = defaultdict(int)
    for e in edges:
        dg[e["a"]] += 1
        dg[e["b"]] += 1
    return dg


def _prune(edges):
    for _ in range(8):
        dg = _degrees(edges)
        keep = []
        for e in edges:
            dangling = dg[e["a"]] == 1 or dg[e["b"]] == 1
            if dangling and (e["k"] == CROSSING or e["len"] < STUB):
                continue
            keep.append(e)
        if len(keep) == len(edges):
            break
        edges = keep
    return edges


def _connectors(nodes, edges, no_cross, reach=LINK_R):
    dg = _degrees(edges)
    lines = [LineString(e["pts"]) for e in edges]
    tree = STRtree(lines)
    out = []
    for i, e in enumerate(edges):
        if e["k"] == CROSSING:
            continue
        for end in ("a", "b"):
            n = e[end]
            if dg[n] != 1:
                continue
            p = Point(nodes[n])
            best = None
            for j in tree.query(p.buffer(reach)).tolist():
                if j == i or edges[j]["k"] == CROSSING:
                    continue
                d = lines[j].distance(p)
                if d < 0.02 or d > reach:
                    continue
                if best is None or d < best[0]:
                    best = (d, j)
            if best is None:
                continue
            q = lines[best[1]].interpolate(lines[best[1]].project(p))
            dx, dz = q.x - p.x, q.y - p.y
            ln = math.hypot(dx, dz) or 1.0
            link = LineString([(p.x, p.y), (q.x + dx / ln * 0.05, q.y + dz / ln * 0.05)])
            if no_cross.touches_line(link):
                continue
            out.append((link, e["w"] if e["k"] == PATH else 2.2))
    return out


def _comp_ids(edges):
    parent = {}

    def find(i):
        while parent.setdefault(i, i) != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for e in edges:
        ra, rb = find(e["a"]), find(e["b"])
        if ra != rb:
            parent[ra] = rb
    return [find(e["a"]) for e in edges]


def _join_components(nodes, edges, no_cross, big=3000.0):
    comp = _comp_ids(edges)
    size = defaultdict(float)
    for e, c in zip(edges, comp):
        size[c] += e["len"]
    lines = [LineString(e["pts"]) for e in edges]
    tree = STRtree(lines)
    node_comp = {}
    for e, c in zip(edges, comp):
        node_comp[e["a"]] = c
        node_comp[e["b"]] = c
    best = {}
    for n, c in node_comp.items():
        if size[c] >= big:
            continue
        p = Point(nodes[n])
        for j in tree.query(p.buffer(JOIN_R)).tolist():
            if comp[j] == c or edges[j]["k"] == CROSSING:
                continue
            d = lines[j].distance(p)
            if d > JOIN_R or d < 0.02 or (c in best and best[c][0] <= d):
                continue
            q = lines[j].interpolate(lines[j].project(p))
            dx, dz = q.x - p.x, q.y - p.y
            ln = math.hypot(dx, dz) or 1.0
            link = LineString([(p.x, p.y), (q.x + dx / ln * 0.05, q.y + dz / ln * 0.05)])
            if no_cross.touches_line(link):
                continue
            best[c] = (d, link)
    return [(v[1], 2.0) for v in best.values()]


def _dissolve(edges):
    inc = defaultdict(list)
    for i, e in enumerate(edges):
        inc[e["a"]].append(i)
        inc[e["b"]].append(i)

    def mergeable(n):
        lst = inc[n]
        if len(lst) != 2 or lst[0] == lst[1]:
            return False
        e0, e1 = edges[lst[0]], edges[lst[1]]
        return (e0["k"], e0["c"], e0["w"]) == (e1["k"], e1["c"], e1["w"])

    used = [False] * len(edges)
    out = []
    for i, e in enumerate(edges):
        if used[i]:
            continue
        used[i] = True
        pts = list(e["pts"])
        a, b = e["a"], e["b"]
        cur = b
        while cur != a and mergeable(cur):
            nxt = [j for j in inc[cur] if not used[j]]
            if not nxt:
                break
            j = nxt[0]
            used[j] = True
            ej = edges[j]
            if ej["a"] == cur:
                pts += ej["pts"][1:]
                cur = ej["b"]
            else:
                pts += ej["pts"][::-1][1:]
                cur = ej["a"]
        b = cur
        cur = a
        while cur != b and mergeable(cur):
            nxt = [j for j in inc[cur] if not used[j]]
            if not nxt:
                break
            j = nxt[0]
            used[j] = True
            ej = edges[j]
            if ej["b"] == cur:
                pts = ej["pts"][:-1] + pts
                cur = ej["a"]
            else:
                pts = ej["pts"][::-1][:-1] + pts
                cur = ej["b"]
        a = cur
        out.append(dict(e, a=a, b=b, pts=pts, len=LineString(pts).length))
    return out


def _components(edges):
    parent = {}

    def find(i):
        while parent.setdefault(i, i) != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for e in edges:
        ra, rb = find(e["a"]), find(e["b"])
        if ra != rb:
            parent[ra] = rb
    total = defaultdict(float)
    for e in edges:
        total[find(e["a"])] += e["len"]
    return [e for e in edges if total[find(e["a"])] >= MIN_COMPONENT]


def build_walks(nodes, edges, jr, deg, signals, ring_nodes, roads_union, roads_u, band, walks, park_lines,
                blockers, osm_crossings, water=None, sw_widths=None, log=print, link_surface=None, plain_crossings=None):
    if water is None:
        water = blockers[1]
    shapely.prepare(water)
    rings = roads_u.buffer(WALK_OFF, quad_segs=4).boundary
    shapely.prepare(band)
    in_water = lambda xs, zs: shapely.contains_xy(water, xs, zs)
    curb_bridges = []
    curb_parts = []
    for g in lines_of(rings):
        for q in _runs(g, lambda xs, zs: shapely.contains_xy(band, xs, zs), 1.0, bridge=in_water, gap_max=3.0,
                       bridged=curb_bridges):
            if q.length > 0.5:
                curb_parts.append(q)
    log("walk curb bridges", len(curb_bridges), "m", round(sum(g.length for g in curb_bridges)))
    log("walk curb lines", len(curb_parts), "km", round(sum(g.length for g in curb_parts) / 1000.0, 1))
    plans, road_lines = _plan_crossings(nodes, edges, jr, deg, signals, ring_nodes, osm_crossings)
    crossings = _crossing_lines(plans, road_lines, edges, STRtree(curb_parts), curb_parts, roads_union)
    log("walk crossings", len(crossings), "of", len(plans), "zebra", sum(1 for c in crossings if c["zebra"]),
        "mid-block", sum(1 for c in crossings if c["rn"] < 0))
    src = [(LineString(w["pts"]), w["w"]) for w in walks if len(w["pts"]) >= 2]
    src += [(g, 2.2) for g in park_lines]
    road_gap = roads_u.buffer(WALK_OFF + 0.05, quad_segs=3)
    cut = Mask([roads_union, road_gap] + list(blockers))
    solid = Mask([roads_union, road_gap] + [b for b in blockers if b is not water])
    path_bridge = lambda xs, zs: shapely.contains_xy(water, xs, zs) & ~solid.hit(xs, zs)
    path_src, path_w = [], []
    path_bridges = []
    for g, w in src:
        got = []
        for q in _runs(g, lambda xs, zs: ~cut.hit(xs, zs), 0.5, bridge=path_bridge, bridge_max=30.0, bridged=got):
            if q.length >= 1.0:
                path_src.append(q)
                path_w.append(w)
        path_bridges += [(q, w) for q in got]
    log("walk paths", len(path_src), "km", round(sum(g.length for g in path_src) / 1000.0, 1))
    parts = curb_parts + [c["line"] for c in crossings] + path_src
    wn, we = _node(parts)
    _classify(we, crossings, path_src, path_w)
    we = _prune(we)
    no_cross = Mask([roads_union] + list(blockers))
    links = _connectors(wn, we, no_cross, JOIN_R if link_surface is not None else LINK_R)
    log("walk connectors", len(links))
    if links:
        parts = [LineString(e["pts"]) for e in we] + [g for g, _ in links]
        wn, we = _node(parts)
        _classify(we, crossings, path_src + [g for g, _ in links], path_w + [w for _, w in links])
        we = _prune(we)
    for _ in range(2):
        joins = _join_components(wn, we, no_cross)
        log("walk joins", len(joins))
        if not joins:
            break
        links += joins
        parts = [LineString(e["pts"]) for e in we] + [g for g, _ in joins]
        wn, we = _node(parts)
        _classify(we, crossings, path_src + [g for g, _ in links], path_w + [w for _, w in links])
        we = _prune(we)
    we = _dissolve(we)
    we = _components(we)
    if link_surface is not None and links:
        retained = STRtree([LineString(e["pts"]) for e in we if e["k"] == PATH])
        link_surface.extend(g.buffer(w * 0.5, quad_segs=3) for g, w in links
                            if len(retained.query(g.interpolate(0.5, normalized=True), predicate="dwithin", distance=0.15)))
    sid = [e for e in we if e["k"] == SIDEWALK]
    if sw_widths is not None and sid and road_lines:
        mids = shapely.line_interpolate_point(np.array([LineString(e["pts"]) for e in sid], dtype=object), 0.5, normalized=True)
        near = STRtree(road_lines).query_nearest(mids, all_matches=False)
        for i, j in zip(near[0].tolist(), near[1].tolist()):
            sid[i]["w"] = sw_widths[j]
    used = sorted({e["a"] for e in we} | {e["b"] for e in we})
    remap = {old: i for i, old in enumerate(used)}
    out_nodes = []
    for old in used:
        out_nodes += [r2(wn[old][0]), r2(wn[old][1])]
    out_edges = []
    kinds = defaultdict(float)
    for e in we:
        pts = [v for x, z in shapely.simplify(LineString(e["pts"]), 0.05).coords for v in (r2(x), r2(z))]
        rec = [remap[e["a"]], remap[e["b"]], e["k"], int(round(e["w"] * 10)), pts]
        if e["k"] == CROSSING:
            c = crossings[e["c"]]
            rec += [c["ei"], c["rn"], 1 if c["zebra"] else 0]
        out_edges.append(rec)
        kinds[e["k"]] += e["len"]
    decks = []
    short_paths = []
    for line, width in path_bridges:
        surface = line.buffer(width * 0.5, cap_style="flat")
        axis = surface.minimum_rotated_rectangle
        if line.length >= 8.0 and axis.geom_type == "Polygon" and max(
            math.dist(a, b) for a, b in zip(list(axis.exterior.coords)[:-1], list(axis.exterior.coords)[1:])
        ) >= 8.0:
            decks.append(surface)
        else:
            short_paths.append(surface)
    if plain_crossings is not None:
        curbs, paths = plain_crossings
        curbs.extend(g.buffer(WALK_OFF, cap_style="flat") for g in curb_bridges)
        paths.extend(short_paths)
    log("bridges dropped", {"sidewalk": len(curb_bridges), "short path": len(short_paths)})
    log("walk graph", len(used), "nodes", len(out_edges), "edges",
        {k: round(v / 1000.0, 1) for k, v in sorted(kinds.items())}, "km")
    return {"version": 1, "nodes": out_nodes, "edges": out_edges}, zebra_marks(crossings), decks


def write_walks(path, data):
    raw = json.dumps(data, separators=(",", ":")).encode("utf-8")
    with open(path, "wb") as f:
        f.write(gzip.compress(raw, 9, mtime=0))
    return len(raw)
