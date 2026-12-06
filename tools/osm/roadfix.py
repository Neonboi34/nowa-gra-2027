import math
from collections import defaultdict

import numpy as np

from shapely.geometry import LineString, Point, Polygon
from shapely.ops import substring
from shapely.strtree import STRtree

SKIP_CLS = ("motorway", "motorway_link")
NEAR_PAD = 6.0
LINK_PAD = 12.0
ISO_LEN = 250.0
ACUTE = math.radians(40.0)
GOOD = math.radians(65.0)
BOUNDARY_KEEP = 45.0
MIN_ARM = 12.0
RELAX_STEP = 2.0
RELAX_HOLD = 2.0
RELAX_PASSES = 30
OWNER_KEEP = ((14335.0, -1200.0, 120.0),)


def near_owner_spot(pts):
    g = LineString(pts)
    return any(g.distance(Point(kx, kz)) < kr for kx, kz, kr in OWNER_KEEP)


def _r2(v):
    return round(float(v), 2)


def _wrap(a):
    return (a + math.pi) % (2.0 * math.pi) - math.pi


def _sep(a, b):
    return abs(_wrap(a - b))


def _smooth(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3.0 - 2.0 * t)


class Net:
    def __init__(self, nodes, edges, rank, ring_nodes):
        self.nodes = nodes
        self.edges = edges
        self.rank = rank
        self.ring = set(ring_nodes)
        self.inc = defaultdict(set)
        for i, e in enumerate(edges):
            self.inc[e["a"]].add(i)
            self.inc[e["b"]].add(i)

    def line(self, ei):
        return LineString(self.edges[ei]["pts"])

    def live(self):
        return [i for i, e in enumerate(self.edges) if e is not None]

    def deg(self, n):
        return len(self.inc.get(n, ()))

    def add_node(self, x, z):
        self.nodes.append([_r2(x), _r2(z)])
        return len(self.nodes) - 1

    def add_edge(self, e):
        self.edges.append(e)
        i = len(self.edges) - 1
        self.inc[e["a"]].add(i)
        self.inc[e["b"]].add(i)
        return i

    def drop_edge(self, ei):
        e = self.edges[ei]
        self.inc[e["a"]].discard(ei)
        self.inc[e["b"]].discard(ei)
        self.edges[ei] = None

    def rank_of(self, ei):
        return self.rank.get(self.edges[ei]["cls"], 9)

    def split(self, ei, d):
        e = self.edges[ei]
        if e.get("rb"):
            return None
        g = self.line(ei)
        L = g.length
        if d < 0.8:
            return e["a"]
        if L - d < 0.8:
            return e["b"]
        p = g.interpolate(d)
        nid = self.add_node(p.x, p.y)
        p0 = [list(c) for c in substring(g, 0.0, d).coords]
        p1 = [list(c) for c in substring(g, d, L).coords]
        p0[-1] = list(self.nodes[nid])
        p1[0] = list(self.nodes[nid])
        old_b = e["b"]
        self.inc[old_b].discard(ei)
        self.edges[ei] = dict(e, b=nid, pts=p0)
        self.inc[nid].add(ei)
        self.add_edge(dict(e, a=nid, b=old_b, pts=p1))
        return nid

    def arm_heading(self, ei, n, look=6.0):
        e = self.edges[ei]
        pts = e["pts"] if e["a"] == n else list(reversed(e["pts"]))
        g = LineString(pts)
        d = min(look, g.length * 0.8)
        p = g.interpolate(d)
        q = pts[0]
        return math.atan2(p.y - q[1], p.x - q[0])

    def comps(self):
        parent = {}

        def find(x):
            while parent.setdefault(x, x) != x:
                parent[x] = parent[parent[x]]
                x = parent[x]
            return x

        for i in self.live():
            e = self.edges[i]
            parent[find(e["a"])] = find(e["b"])
        out = defaultdict(lambda: {"len": 0.0, "nodes": set(), "edges": [], "rb": False})
        for i in self.live():
            e = self.edges[i]
            c = out[find(e["a"])]
            c["len"] += self.line(i).length
            c["nodes"].add(e["a"])
            c["nodes"].add(e["b"])
            c["edges"].append(i)
            if e.get("rb"):
                c["rb"] = True
        return list(out.values())


def _edge_tree(net):
    ids = net.live()
    lines = [net.line(i) for i in ids]
    return ids, lines, STRtree(lines) if lines else None


def _joinable(net, ei, ej):
    a, b = net.edges[ei], net.edges[ej]
    if a["cls"] in SKIP_CLS or b["cls"] in SKIP_CLS:
        return False
    if b.get("rb"):
        return False
    return True


def connect_dead_ends(net, play_ring, only_nodes=None, pad=NEAR_PAD, other_comp=None, passes=3):
    done = 0
    for _ in range(passes):
        ids, lines, tree = _edge_tree(net)
        if tree is None:
            break
        pos = {ei: k for k, ei in enumerate(ids)}
        touched = set()
        cands = []
        for n in list(net.inc.keys()):
            if net.deg(n) != 1 or n in net.ring:
                continue
            if only_nodes is not None and n not in only_nodes:
                continue
            ei = next(iter(net.inc[n]))
            if net.edges[ei].get("rb") or net.edges[ei]["cls"] in SKIP_CLS:
                continue
            p = Point(net.nodes[n])
            if play_ring is not None and play_ring.distance(p) < 20.0:
                continue
            cands.append((n, ei, p))
        changed = 0
        for n, ei, p in cands:
            if net.deg(n) != 1 or net.edges[ei] is None or ei in touched:
                continue
            e = net.edges[ei]
            best = None
            for k in tree.query(p.buffer(pad + 12.0)):
                ej = ids[int(k)]
                if ej == ei or ej in touched or net.edges[ej] is None:
                    continue
                if not _joinable(net, ei, ej):
                    continue
                if other_comp is not None and ej not in other_comp:
                    continue
                d = lines[int(k)].distance(p)
                lim = max(net.edges[ej]["w"] * 0.5 + pad, (net.edges[ej]["w"] + e["w"]) * 0.5 + 3.0)
                if d <= lim and d > 0.05 and (best is None or d < best[0]):
                    best = (d, ej, int(k))
            if best is None:
                continue
            d, ej, k = best
            g = lines[k]
            s = g.project(p)
            q = g.interpolate(s)
            pts = e["pts"] if e["a"] == n else list(reversed(e["pts"]))
            hx, hz = pts[0][0] - pts[min(len(pts) - 1, 1)][0], pts[0][1] - pts[min(len(pts) - 1, 1)][1]
            hl = math.hypot(hx, hz)
            vx, vz = q.x - p.x, q.y - p.y
            if hl > 1e-6 and d > 1.0:
                cosang = (hx * vx + hz * vz) / (hl * d)
                if cosang < 0.25:
                    continue
            if min(s, g.length - s) < 3.0:
                m = net.edges[ej]["a"] if s < g.length - s else net.edges[ej]["b"]
            else:
                m = net.split(ej, s)
                if m is None:
                    continue
                touched.add(ej)
            if m == n or m in (e["a"], e["b"]):
                continue
            other = e["b"] if e["a"] == n else e["a"]
            if m == other:
                continue
            mp = list(net.nodes[m])
            newpts = [list(c) for c in e["pts"]]
            if e["a"] == n:
                newpts = [mp] + newpts
                net.inc[n].discard(ei)
                net.edges[ei] = dict(e, a=m, pts=newpts)
            else:
                newpts = newpts + [mp]
                net.inc[n].discard(ei)
                net.edges[ei] = dict(e, b=m, pts=newpts)
            net.inc[m].add(ei)
            touched.add(ei)
            changed += 1
        done += changed
        if not changed:
            break
    return done


def join_touching(net):
    ids, lines, tree = _edge_tree(net)
    if tree is None:
        return 0, 0
    from shapely.ops import nearest_points
    joined = 0
    parallel = 0
    used = set()
    for ki, ei in enumerate(ids):
        e = net.edges[ei]
        if e is None or e.get("rb") or e["cls"] in SKIP_CLS or ei in used:
            continue
        for kj in tree.query(lines[ki].buffer(e["w"] * 0.5 + 12.0)):
            kj = int(kj)
            ej = ids[kj]
            if ej <= ei or net.edges[ej] is None or ej in used or net.edges[ej].get("rb") or net.edges[ej]["cls"] in SKIP_CLS:
                continue
            f = net.edges[ej]
            if {e["a"], e["b"]} & {f["a"], f["b"]}:
                continue
            d = lines[ki].distance(lines[kj])
            if d >= (e["w"] + f["w"]) * 0.5 + 1.0:
                continue
            p, q = nearest_points(lines[ki], lines[kj])
            si, sj = lines[ki].project(p), lines[kj].project(q)
            if min(si, lines[ki].length - si) < 2.0 or min(sj, lines[kj].length - sj) < 2.0:
                continue
            hi = _tangent(lines[ki], si)
            hj = _tangent(lines[kj], sj)
            ang = _sep(hi, hj)
            ang = min(ang, math.pi - ang)
            if ang < math.radians(25.0):
                parallel += 1
                continue
            ni = net.split(ei, si)
            nj = net.split(ej, sj)
            if ni is None or nj is None or ni == nj:
                continue
            used.add(ei)
            used.add(ej)
            if d < 1.5:
                _merge_nodes(net, nj, ni)
            else:
                lo = ei if net.rank_of(ei) >= net.rank_of(ej) else ej
                lw = min(e["w"], f["w"])
                lcls = net.edges[lo]["cls"]
                net.add_edge({"a": ni, "b": nj, "w": lw, "cls": lcls, "name": "", "ow": 0,
                              "pts": [list(net.nodes[ni]), list(net.nodes[nj])]})
            joined += 1
            break
    return joined, parallel


def _tangent(g, s):
    a = g.interpolate(max(0.0, s - 2.0))
    b = g.interpolate(min(g.length, s + 2.0))
    return math.atan2(b.y - a.y, b.x - a.x)


def _merge_nodes(net, drop, keep):
    kp = list(net.nodes[keep])
    for ei in list(net.inc.get(drop, ())):
        e = net.edges[ei]
        net.inc[drop].discard(ei)
        pts = [list(c) for c in e["pts"]]
        if e["a"] == drop:
            pts[0] = list(kp)
            net.edges[ei] = dict(e, a=keep, pts=pts)
        else:
            pts[-1] = list(kp)
            net.edges[ei] = dict(e, b=keep, pts=pts)
        net.inc[keep].add(ei)


def drop_isolated(net, play_ring):
    linked = 0
    dropped = 0
    dropped_len = 0.0
    comps = net.comps()
    small = []
    for c in comps:
        if c["len"] >= ISO_LEN or c["rb"]:
            continue
        if play_ring is not None and any(play_ring.distance(Point(net.nodes[n])) < BOUNDARY_KEEP for n in c["nodes"]):
            continue
        small.append(c)
    if not small:
        return 0, 0, 0.0
    for c in small:
        ends = {n for n in c["nodes"] if net.deg(n) == 1}
        if not ends:
            continue
        mine = set(c["edges"])
        others = {i for i in net.live() if i not in mine}
        linked += connect_dead_ends(net, play_ring, only_nodes=ends, pad=LINK_PAD - 6.0, other_comp=others, passes=1)
    comps = net.comps()
    for c in comps:
        if c["len"] >= ISO_LEN or c["rb"]:
            continue
        if play_ring is not None and any(play_ring.distance(Point(net.nodes[n])) < BOUNDARY_KEEP for n in c["nodes"]):
            continue
        for ei in c["edges"]:
            net.drop_edge(ei)
        dropped += 1
        dropped_len += c["len"]
    return linked, dropped, dropped_len


def _wmax(net, n):
    return max((net.edges[i]["w"] for i in net.inc[n]), default=5.0)


def _arms(net, n, look=6.0):
    out = []
    for ei in net.inc[n]:
        e = net.edges[ei]
        out.append({"ei": ei, "h": net.arm_heading(ei, n, look), "len": net.line(ei).length, "rank": net.rank_of(ei),
                    "w": e["w"], "cls": e["cls"]})
    return out


def _rotate_arm(net, ei, n, dth, s0, plateau):
    e = net.edges[ei]
    pts = [tuple(c) for c in (e["pts"] if e["a"] == n else reversed(e["pts"]))]
    g = LineString(pts)
    L = g.length
    s0 = min(s0, L * 0.75)
    plateau = min(plateau, s0 * 0.5)
    if s0 < 6.0:
        return False
    ox, oz = pts[0]
    ss = []
    s = 2.0
    while s < s0:
        ss.append(s)
        s += 2.0
    new = [(ox, oz)]
    for s in ss:
        p = g.interpolate(s)
        t = 1.0 if s <= plateau else (s - plateau) / (s0 - plateau)
        th = dth * (1.0 - _smooth(t)) if s > plateau else dth
        c, sn = math.cos(th), math.sin(th)
        vx, vz = p.x - ox, p.y - oz
        new.append((ox + c * vx - sn * vz, oz + sn * vx + c * vz))
    p0 = g.interpolate(s0)
    new.append((p0.x, p0.y))
    for c in pts:
        if g.project(Point(c)) > s0 + 0.5:
            new.append(c)
    if new[-1] != pts[-1]:
        new.append(pts[-1])
    cand = LineString(new)
    if cand.length > L * 1.35 + 3.0:
        return False
    return new if _clear(net, ei, cand, e["w"]) else False


def _clear(net, ei, cand, w):
    e = net.edges[ei]
    mine = {e["a"], e["b"]}
    ids, lines, tree = _edge_tree_cached(net)
    for k in tree.query(cand.buffer(w + 12.0)):
        ej = ids[int(k)]
        if ej == ei or net.edges[ej] is None:
            continue
        f = net.edges[ej]
        shared = {f["a"], f["b"]} & mine
        g = LineString(net.edges[ej]["pts"])
        if shared:
            continue
        if cand.intersects(g):
            return False
        if g.distance(cand) < (w + f["w"]) * 0.5 + 1.0:
            return False
    return True


_TREE = {}


def _edge_tree_cached(net):
    key = id(net)
    ent = _TREE.get(key)
    if ent is None or ent[0] != net._gen:
        ids, lines, tree = _edge_tree(net)
        _TREE[key] = (net._gen, ids, lines, tree)
        ent = _TREE[key]
    return ent[1], ent[2], ent[3]


def relax_pts(pts, step=RELAX_STEP, hold=RELAX_HOLD, passes=RELAX_PASSES):
    g = LineString(pts)
    L = g.length
    m = int(round(L / step))
    if m < 6:
        return pts
    P = np.array([g.interpolate(L * k / m).coords[0] for k in range(m + 1)], dtype=float)
    nf = max(1, int(math.ceil(hold / (L / m)))) if hold > 0 else 1
    free = np.arange(nf, m + 1 - nf)
    if len(free) < 2:
        return pts
    for _ in range(passes):
        for k in (0.5, -0.53):
            lap = (P[free - 1] + P[free + 1]) * 0.5 - P[free]
            P[free] += k * lap
    out = LineString(P.tolist()).simplify(0.08)
    return [list(c) for c in out.coords]


def _apply_rotation(net, ei, n, dth, s0, plateau):
    new = _rotate_arm(net, ei, n, dth, s0, plateau)
    if not new:
        return False
    e = net.edges[ei]
    pts = [[_r2(x), _r2(z)] for x, z in new]
    if e["a"] != n:
        pts = list(reversed(pts))
    pts[0] = list(net.nodes[e["a"]])
    pts[-1] = list(net.nodes[e["b"]])
    net.edges[ei] = dict(e, pts=pts)
    net._gen += 1
    net.rotated.add(ei)
    return True


def fix_angles(net):
    stats = {"acute": 0, "straight": 0}
    net._gen = 0
    net.rotated = set()
    _TREE.pop(id(net), None)
    for n in sorted(net.inc.keys()):
        d = net.deg(n)
        if d not in (3, 4) or n in net.ring:
            continue
        if any(net.edges[i].get("rb") or net.edges[i]["cls"] in SKIP_CLS or net.edges[i]["cls"].endswith("_link") for i in net.inc[n]):
            continue
        if any(net.line(i).length < MIN_ARM for i in net.inc[n]):
            continue
        jr = _wmax(net, n) * 0.5 + 0.8
        s0 = max(20.0, jr + 8.0)
        plateau = jr + 2.5
        for _ in range(2):
            arms = _arms(net, n)
            arms.sort(key=lambda a: a["h"])
            gaps = []
            for k in range(len(arms)):
                a, b = arms[k], arms[(k + 1) % len(arms)]
                gaps.append((_wrap(b["h"] - a["h"]) % (2 * math.pi), a, b))
            gap, a1, a2 = min(gaps, key=lambda t: t[0])
            if gap >= ACUTE:
                break
            minor = max((a1, a2), key=lambda a: (a["rank"], -a["w"], -a["len"]))
            major = a1 if minor is a2 else a2
            others = [a["h"] for a in arms if a is not minor]
            s_sign = 1.0 if _wrap(minor["h"] - major["h"]) >= 0 else -1.0
            best = None
            for sg in (s_sign, -s_sign):
                for ang in (65.0, 70.0, 80.0, 90.0):
                    ht = major["h"] + sg * math.radians(ang)
                    sc = min(min(_sep(ht, o) for o in others), math.radians(70.0))
                    rot = _wrap(ht - minor["h"])
                    if abs(rot) > math.radians(110.0) or sc < math.radians(58.0):
                        continue
                    key = (-round(sc, 2), abs(rot))
                    if best is None or key < best[0]:
                        best = (key, rot)
            if best is None:
                break
            if _apply_rotation(net, minor["ei"], n, best[1], s0, plateau):
                stats["acute"] += 1
            else:
                break
        arms = _arms(net, n)
        if any(_sep(arms[i]["h"], arms[j]["h"]) < math.radians(50.0) for i in range(len(arms)) for j in range(i + 1, len(arms))):
            continue
        arms.sort(key=lambda a: a["h"])
        pairs = []
        if len(arms) == 4:
            pairs = [(arms[0], arms[2]), (arms[1], arms[3])]
        else:
            best = None
            for i in range(3):
                for j in range(i + 1, 3):
                    sp = _sep(arms[i]["h"], arms[j]["h"])
                    if best is None or sp > best[0]:
                        best = (sp, arms[i], arms[j])
            if best[0] >= math.radians(130.0):
                pairs = [(best[1], best[2])]
        for a, b in pairs:
            dev = _wrap(b["h"] - a["h"] - math.pi)
            if abs(dev) < math.radians(7.0) or abs(dev) > math.radians(45.0):
                continue
            for arm, rot in ((a, dev * 0.5), (b, -dev * 0.5)):
                if _apply_rotation(net, arm["ei"], n, rot, s0 * 0.8 + 4.0, plateau):
                    stats["straight"] += 1
    stats["relaxed"] = 0
    for ei in sorted(net.rotated):
        e = net.edges[ei]
        if e is None or near_owner_spot(e["pts"]):
            continue
        pts = relax_pts(e["pts"])
        if pts is not e["pts"]:
            pts[0] = list(e["pts"][0])
            pts[-1] = list(e["pts"][-1])
            net.edges[ei] = dict(e, pts=[[_r2(x), _r2(z)] for x, z in pts])
            stats["relaxed"] += 1
    net._gen += 1
    return stats


def prune_stubs(net, play_ring):
    removed = 0
    for _ in range(3):
        drop = []
        for ei in net.live():
            e = net.edges[ei]
            if e.get("rb") or e.get("vs"):
                continue
            da, db = net.deg(e["a"]), net.deg(e["b"])
            if min(da, db) != 1 or max(da, db) < 3:
                continue
            end = e["a"] if da == 1 else e["b"]
            if end in net.ring or (e["a"] if da != 1 else e["b"]) in net.ring:
                continue
            if net.line(ei).length >= max(30.0, e["w"] * 4.0):
                continue
            if play_ring is not None and play_ring.distance(Point(net.nodes[end])) < BOUNDARY_KEEP:
                continue
            drop.append(ei)
        if not drop:
            break
        for ei in drop:
            net.drop_edge(ei)
        removed += len(drop)
    return removed


def dissolve(net):
    changed = True
    n_done = 0
    while changed:
        changed = False
        for n in list(net.inc.keys()):
            if n in net.ring or net.deg(n) != 2:
                continue
            i, j = sorted(net.inc[n])
            e1, e2 = net.edges[i], net.edges[j]
            if e1.get("rb") or e2.get("rb"):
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
            net.drop_edge(j)
            net.inc[e1["a"]].discard(i)
            net.inc[e1["b"]].discard(i)
            net.edges[i] = dict(e1, a=a1, b=b2, pts=p1 + p2[1:], ow=o1, name=e1["name"] or e2["name"])
            net.inc[a1].add(i)
            net.inc[b2].add(i)
            changed = True
            n_done += 1
    return n_done


def fix_network(nodes, edges, play, rank, ring_nodes):
    ring = play.exterior if play is not None else None
    net = Net(nodes, [dict(e) for e in edges], rank, ring_nodes)
    net._gen = 0
    st = {}
    st["near_miss"] = connect_dead_ends(net, ring)
    st["touch_join"], st["touch_parallel"] = join_touching(net)
    linked, dropped, dlen = drop_isolated(net, ring)
    st["iso_linked"], st["iso_dropped"], st["iso_len"] = linked, dropped, round(dlen)
    net._gen += 1
    st.update(fix_angles(net))
    st["stubs"] = prune_stubs(net, ring)
    st["dissolved"] = dissolve(net)
    out = [e for e in net.edges if e is not None]
    for e in out:
        pts = [[_r2(x), _r2(z)] for x, z in e["pts"]]
        pts[0] = list(nodes[e["a"]])
        pts[-1] = list(nodes[e["b"]])
        e["pts"] = pts
    print("roadfix", st, flush=True)
    return nodes, out


def curve_ok(g, s0, s1, max_turn=25.0, window=20.0):
    s0 = max(0.0, s0)
    s1 = min(g.length, s1)
    if s1 - s0 < 4.0:
        return True
    n = max(2, int((s1 - s0) / 2.0))
    ss = [s0 + (s1 - s0) * k / n for k in range(n + 1)]
    hs = []
    for k in range(len(ss) - 1):
        a, b = g.interpolate(ss[k]), g.interpolate(ss[k + 1])
        hs.append(math.atan2(b.y - a.y, b.x - a.x))
    lim = math.radians(max_turn)
    for i in range(len(hs)):
        for j in range(i + 1, len(hs)):
            if (j - i) * (s1 - s0) / n > window:
                break
            if _sep(hs[i], hs[j]) > lim:
                return False
    return True


def crossing_points(nodes, edges, jr, deg, signals, ring_nodes, osm_crossings):
    import walk_graph
    plans, lines = walk_graph._plan_crossings(nodes, edges, jr, deg, signals, ring_nodes, osm_crossings)
    out = []
    for p in plans:
        if p["rn"] == -1:
            q = lines[p["ei"]].interpolate(p["s"])
            out.append((q.x, q.y))
    return out


BENCH, PARK_LAMP, RAILING = 0, 2, 36


def _polys(g):
    if g is None or g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g]
    return [q for p in getattr(g, "geoms", []) for q in _polys(p)]


def viewpoints(nodes, edges, deg, water, roads_union, ring_nodes, play, reach=15.0, radius=6.0):
    wparts = [p for p in _polys(water) if p.area > 60.0]
    if not wparts:
        return Polygon(), []
    wtree = STRtree(wparts)
    pb = play.exterior
    inc = defaultdict(list)
    for e in edges:
        inc[e["a"]].append(e)
        inc[e["b"]].append(e)
    discs, props, centres = [], [], []
    for n, c in sorted(deg.items()):
        if c != 1 or n in ring_nodes:
            continue
        e = inc[n][0]
        if e.get("rb") or e["cls"] in SKIP_CLS or e["cls"] in ("trunk", "trunk_link"):
            continue
        p = Point(nodes[n])
        if pb.distance(p) < 30.0:
            continue
        best = None
        for k in wtree.query(p.buffer(reach + 1.0)):
            d = wparts[int(k)].distance(p)
            if d <= reach and (best is None or d < best[0]):
                best = (d, int(k))
        if best is None:
            continue
        g, k = best
        pts = e["pts"] if e["a"] == n else list(reversed(e["pts"]))
        pl = LineString(pts)
        back = pl.interpolate(min(6.0, pl.length * 0.8))
        hx, hz = pts[0][0] - back.x, pts[0][1] - back.y
        hl = math.hypot(hx, hz)
        if hl < 1e-6:
            continue
        hx, hz = hx / hl, hz / hl
        q = nearest_points_pair(wparts[k], p)
        vx, vz = q[0] - p.x, q[1] - p.y
        vl = math.hypot(vx, vz)
        if vl > 1.5:
            fx, fz = vx / vl, vz / vl
            if fx * hx + fz * hz < 0.0:
                continue
        else:
            fx, fz = hx, hz
        if any(math.hypot(p.x - cx, p.y - cz) < 25.0 for cx, cz in centres):
            continue
        off = min(6.0, max(2.5, g - (radius + 3.4)))
        cx, cz = p.x + fx * off, p.y + fz * off
        disc = Point(cx, cz).buffer(radius, quad_segs=12).difference(water.buffer(1.6, quad_segs=2)).difference(roads_union)
        disc = max(_polys(disc), key=lambda q_: q_.area, default=None)
        if disc is None or disc.area < 45.0 or not play.buffer(-5.0).contains(disc):
            continue
        inner = disc.buffer(-1.25, quad_segs=2)
        if inner.is_empty:
            continue
        wd = water.buffer(1.5, quad_segs=2)
        ok_pts = []
        px, pz = -fz, fx
        for sgn in (1.0, -1.0):
            a = math.radians(50.0) * sgn
            bx = cx + 3.8 * (math.cos(a) * fx + math.sin(a) * px)
            bz = cz + 3.8 * (math.cos(a) * fz + math.sin(a) * pz)
            bp = Point(bx, bz)
            if inner.contains(bp) and wd.distance(bp) > 1.3 and roads_union.distance(bp) > 0.8:
                ok_pts.append((bx, bz))
        if not ok_pts:
            continue
        rail = []
        ring = max(_polys(inner), key=lambda q_: q_.area).exterior
        L = ring.length
        m = max(2, int(L / 2.5))
        for i in range(m):
            p0 = ring.interpolate(L * i / m)
            p1 = ring.interpolate(L * (i + 1) / m)
            mx, mz = (p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5
            rx, rz = mx - cx, mz - cz
            rl = math.hypot(rx, rz) or 1.0
            if (rx * fx + rz * fz) / rl < math.cos(math.radians(85.0)):
                continue
            mp = Point(mx, mz)
            if roads_union.distance(mp) < 1.6 or wd.distance(mp) < 1.3:
                continue
            dx, dz = p1.x - p0.x, p1.y - p0.y
            rail.append([_r2(mx), _r2(mz), _r2(math.atan2(-dz, dx)), RAILING])
        if len(rail) < 2:
            continue
        for bx, bz in ok_pts:
            props.append([_r2(bx), _r2(bz), _r2(math.atan2(-fx, -fz)), BENCH])
        lamp = None
        for sgn in (1.0, -1.0):
            a = math.radians(115.0) * sgn
            lx = cx + 4.2 * (math.cos(a) * fx + math.sin(a) * px)
            lz = cz + 4.2 * (math.cos(a) * fz + math.sin(a) * pz)
            lp = Point(lx, lz)
            if inner.contains(lp) and roads_union.distance(lp) > 0.8:
                lamp = (lx, lz)
                break
        if lamp is not None:
            props.append([_r2(lamp[0]), _r2(lamp[1]), 0.0, PARK_LAMP])
        props.extend(rail)
        discs.append(disc)
        centres.append((cx, cz))
    return (unary_union_list(discs) if discs else Polygon()), props


def nearest_points_pair(poly, pt):
    from shapely.ops import nearest_points
    a, _ = nearest_points(poly, pt)
    return a.x, a.y


def unary_union_list(gs):
    from shapely.ops import unary_union
    return unary_union(gs)
