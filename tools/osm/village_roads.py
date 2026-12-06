import heapq
import json
import math
import time

import numpy as np
import shapely
from shapely.geometry import LineString, Point
from shapely.strtree import STRtree

from geo import to_real

VILLAGE_KINDS = ("village", "hamlet")
MIN_BUILDINGS = 10
MIN_AREA = 25.0
COUNT_RADIUS = 300.0
SEED_RADIUS = 250.0
MAX_STREET = 2500.0
FRONT_RADIUS = 50.0
TOUCH = 4.0
MAX_CONNECTOR = 3000.0
MIN_SCORE = 5
SEEDS = 4
CHAIN_BREAK = 450.0
DFS_CAP = 3000
STUB = 10.0
TURN_ARC = 30.0
LOOSE = 29.0
TURN_TOTAL = math.radians(70.0)
TURN_START = math.radians(45.0)
STUB_TURN = math.radians(50.0)
HOOK_ANGLE = math.radians(120.0)
HOOK_ARC = 15.0
HOOK_ZONE = 40.0


def kept_ways(elements, mapper, road_spec, city_only):
    out = []
    for el in elements:
        if el["type"] != "way":
            continue
        tags = el.get("tags", {})
        hw = tags.get("highway")
        if hw not in road_spec or tags.get("area") == "yes":
            continue
        geo = [g for g in el.get("geometry", []) if g]
        if len(geo) < 2:
            continue
        pts = [to_real(g["lat"], g["lon"]) for g in geo]
        mid = pts[len(pts) // 2]
        need = city_only.get(hw)
        if need is not None and mapper.warp.local_scale(mid[0], mid[1]) < need:
            continue
        out.append((el.get("id"), pts))
    return out


class MinorGraph:
    def __init__(self, ways):
        self.ways = ways
        self.coord = {}
        self.adj = {}
        self.segs = []
        for wi, w in enumerate(ways):
            ids = w["nodes"]
            pts = w["pts"]
            for k, nid in enumerate(ids):
                self.coord.setdefault(nid, pts[k])
            for k in range(len(ids) - 1):
                a, b = ids[k], ids[k + 1]
                if a == b:
                    continue
                pa, pb = pts[k], pts[k + 1]
                ln = math.hypot(pb[0] - pa[0], pb[1] - pa[1])
                si = len(self.segs)
                self.segs.append((a, b, ln, wi, k))
                self.adj.setdefault(a, []).append(si)
                self.adj.setdefault(b, []).append(si)
        self.lines = [LineString([self.coord[s[0]], self.coord[s[1]]]) for s in self.segs]
        self.tree = STRtree(self.lines) if self.lines else None
        self.owned = np.zeros(len(self.segs))

    def other(self, si, n):
        a, b = self.segs[si][0], self.segs[si][1]
        return b if a == n else a

    def assign_buildings(self, bx, bz):
        if self.tree is None or len(bx) == 0:
            return
        pts = shapely.points(bx, bz)
        qi, _ = self.tree.query_nearest(pts, max_distance=FRONT_RADIUS, return_distance=True, all_matches=False)
        if qi.shape[1]:
            self.owned += np.bincount(qi[1], minlength=len(self.segs))

    def chains(self):
        deg = {n: len(v) for n, v in self.adj.items()}
        seen = set()
        out = []
        stack = [(n0, s0) for n0, lst in self.adj.items() if deg[n0] != 2 for s0 in lst]
        while stack:
            n0, s0 = stack.pop()
            if s0 in seen:
                continue
            first = n0
            segs = []
            n, s = n0, s0
            acc = 0.0
            while True:
                seen.add(s)
                segs.append(s)
                acc += self.segs[s][2]
                n = self.other(s, n)
                if deg[n] != 2:
                    break
                nxt = [x for x in self.adj[n] if x != s]
                if len(nxt) != 1 or nxt[0] in seen:
                    break
                if acc >= CHAIN_BREAK:
                    stack.append((n, nxt[0]))
                    break
                s = nxt[0]
            out.append({"a": first, "b": n, "segs": segs, "len": acc,
                        "score": float(sum(self.owned[x] for x in segs))})
        return out


def best_ext(chains, cadj, node, visited, budget, cap):
    best = (0.0, 0.0, [])
    if cap[0] <= 0:
        return best
    for ci in cadj.get(node, ()):
        c = chains[ci]
        nb = c["b"] if c["a"] == node else c["a"]
        if nb in visited or c["len"] > budget:
            continue
        cap[0] -= 1
        visited.add(nb)
        s, l, p = best_ext(chains, cadj, nb, visited, budget - c["len"], cap)
        visited.discard(nb)
        cand = (s + c["score"], l + c["len"], [(ci, node, nb)] + p)
        if (cand[0], cand[1]) > (best[0], best[1]):
            best = cand
    return best


def pick_street(chains, cadj, seed_chains):
    best = None
    ranked = sorted(seed_chains, key=lambda ci: (-chains[ci]["score"], -chains[ci]["len"]))[:SEEDS]
    for ci in ranked:
        c = chains[ci]
        if c["a"] == c["b"]:
            cand = (c["score"], c["len"], [ci])
        else:
            cap = [DFS_CAP]
            visited = {c["a"], c["b"]}
            budget = MAX_STREET - c["len"]
            sa, la, pa = best_ext(chains, cadj, c["a"], visited, budget, cap)
            for _, _, nb in pa:
                visited.add(nb)
            sb, lb, pb = best_ext(chains, cadj, c["b"], visited, budget - la, cap)
            cand = (c["score"] + sa + sb, c["len"] + la + lb, [ci] + [x[0] for x in pa] + [x[0] for x in pb])
        if best is None or (cand[0], cand[1]) > (best[0], best[1]):
            best = cand
    return best


def order_path(graph, segs):
    inc = {}
    for s in segs:
        a, b = graph.segs[s][0], graph.segs[s][1]
        inc.setdefault(a, []).append(s)
        inc.setdefault(b, []).append(s)
    ends = [n for n, v in inc.items() if len(v) == 1]
    if len(ends) != 2 or any(len(v) > 2 for v in inc.values()):
        return None
    n = ends[0]
    nodes = [n]
    out = []
    used = set()
    while True:
        nxt = [s for s in inc[n] if s not in used]
        if not nxt:
            break
        s = nxt[0]
        used.add(s)
        out.append(s)
        n = graph.other(s, n)
        nodes.append(n)
    if len(out) != len(segs):
        return None
    return out, nodes


def _heading_fn(pts, total):
    line = LineString(pts)

    def heading(d):
        a = min(max(d - 3.0, 0.0), max(total - 6.0, 0.0))
        b = min(a + 6.0, total)
        p, q = line.interpolate(a).coords[0], line.interpolate(b).coords[0]
        return math.atan2(q[1] - p[1], q[0] - p[0])
    return heading


def hook_index(pts):
    if len(pts) < 4:
        return None
    arc = [0.0]
    for i in range(1, len(pts)):
        arc.append(arc[-1] + math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]))
    total = arc[-1]
    heading = _heading_fn(pts, total)

    d = max(0.0, total - HOOK_ZONE)
    while d < total:
        h0 = heading(d)
        e = d + 1.0
        while e <= min(total, d + HOOK_ARC):
            dh = abs((heading(e) - h0 + math.pi) % (2 * math.pi) - math.pi)
            if dh > HOOK_ANGLE:
                return int(np.searchsorted(arc, d))
            e += 1.0
        d += 1.0
    return None


def turn_cut(pts):
    if len(pts) < 4:
        return None
    arc = [0.0]
    for i in range(1, len(pts)):
        arc.append(arc[-1] + math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]))
    total = arc[-1]
    if total < TURN_ARC + 3.0:
        return None
    heading = _heading_fn(pts, total)

    def diff(x, y):
        return abs((x - y + math.pi) % (2 * math.pi) - math.pi)

    h_m = heading(total - TURN_ARC)
    if diff(heading(total), h_m) <= TURN_TOTAL:
        return None
    d = total - TURN_ARC
    while d < total:
        if diff(heading(d), h_m) > TURN_START:
            return int(np.searchsorted(arc, d))
        d += 1.0
    return None


def trim_tail(graph, nodes, segs, owned_flags):
    last = max((i for i, f in enumerate(owned_flags) if f), default=None)
    if last is None:
        return len(segs)
    end = last + 1
    acc = 0.0
    while end < len(segs) and acc < STUB:
        s = segs[end]
        acc += graph.glines[s].length
        end += 1
    ln = last + 1
    e0 = graph.gcoord[nodes[ln]]
    k = ln
    while k > 0 and math.hypot(graph.gcoord[nodes[k]][0] - e0[0], graph.gcoord[nodes[k]][1] - e0[1]) < 6.0:
        k -= 1
    b0 = graph.gcoord[nodes[k]]
    h0 = math.atan2(e0[1] - b0[1], e0[0] - b0[0])
    for j in range(ln + 1, end + 1):
        q = graph.gcoord[nodes[j]]
        if math.hypot(q[0] - e0[0], q[1] - e0[1]) < 3.0:
            continue
        dh = abs((math.atan2(q[1] - e0[1], q[0] - e0[0]) - h0 + math.pi) % (2 * math.pi) - math.pi)
        if dh > STUB_TURN:
            end = j - 1
            break
    pts = [graph.gcoord[n] for n in nodes[:end + 1]]
    hk = hook_index(pts)
    if hk is not None and hk >= 1:
        end = min(end, hk)
    tc = turn_cut([graph.gcoord[n] for n in nodes[:end + 1]])
    if tc is not None and tc >= 1:
        end = min(end, tc)
    return end


def trim_street(graph, segs, ktree):
    ordered = order_path(graph, segs)
    if ordered is None:
        return segs, False
    path, nodes = ordered
    flags = [graph.owned[s] > 0 for s in path]
    touch0 = len(ktree.query(Point(graph.gcoord[nodes[0]]), predicate="dwithin", distance=TOUCH)) > 0
    touch1 = len(ktree.query(Point(graph.gcoord[nodes[-1]]), predicate="dwithin", distance=TOUCH)) > 0
    loose = False
    if not touch1:
        end = trim_tail(graph, nodes, path, flags)
        path, nodes, flags = path[:end], nodes[:end + 1], flags[:end]
    else:
        tc = turn_cut([graph.gcoord[n] for n in nodes])
        if tc is not None and tc >= 1:
            q = Point(graph.gcoord[nodes[tc]])
            if len(ktree.query(q, predicate="dwithin", distance=LOOSE)) > 0:
                path, nodes, flags = path[:tc], nodes[:tc + 1], flags[:tc]
                loose = True
    if not touch0 and path:
        rp, rn, rf = path[::-1], nodes[::-1], flags[::-1]
        end = trim_tail(graph, rn, rp, rf)
        path = rp[:end][::-1]
    return path, loose


def build(vr_path, villages_path, elements, base_roads, lod1, mapper, play, road_spec, city_only, town_discs=()):
    t0 = time.time()
    stats = {}
    if lod1 is None:
        print("village roads skipped (no lod1)", flush=True)
        return []
    with open(villages_path, encoding="utf-8") as f:
        vill = [v for v in json.load(f)["elements"] if v["type"] in VILLAGE_KINDS]
    if not vill:
        return []
    vreal = np.array([to_real(v["lat"], v["lon"]) for v in vill])
    vg = mapper.warp.apply(vreal.copy())
    inside = shapely.contains_xy(play, vg[:, 0], vg[:, 1])
    in_town = np.zeros(len(vill), dtype=bool)
    for tx, tz, tr in town_discs:
        in_town |= np.hypot(vg[:, 0] - tx, vg[:, 1] - tz) < tr
    stats["in_town_discs"] = int((inside & in_town).sum())
    inside &= ~in_town
    vill = [v for v, k in zip(vill, inside) if k]
    vreal = vreal[inside]
    stats["villages_in_play"] = len(vill)
    if not vill:
        return []
    vpts = shapely.points(vreal[:, 0], vreal[:, 1])
    pair = lod1.rtree.query(vpts, predicate="dwithin", distance=COUNT_RADIUS)
    big = lod1.area[pair[1]] >= MIN_AREA
    counts = np.bincount(pair[0][big], minlength=len(vill))
    cand = np.where(counts >= MIN_BUILDINGS)[0]
    stats["candidates"] = int(len(cand))
    if not len(cand):
        print("village roads", stats, flush=True)
        return []

    kept = kept_ways(elements, mapper, road_spec, city_only)
    kept_ids = {k[0] for k in kept}
    main_ids = {el.get("id") for el in elements if el["type"] == "way"}
    klines = [LineString(r["pts"]) for r in base_roads if not r["walk"]]
    ktree = STRtree(klines)

    with open(vr_path, encoding="utf-8") as f:
        raw = json.load(f)["elements"]
    cpts = vpts[cand]
    ways = []
    for el in raw:
        if el["id"] in kept_ids or (el["id"] in main_ids and el["tags"].get("highway") == "living_street"):
            continue
        geo = el["geometry"]
        if len(geo) < 2 or len(geo) != len(el["nodes"]):
            continue
        ways.append({"id": el["id"], "tags": el["tags"], "nodes": el["nodes"], "geo": geo,
                     "pts": [to_real(g["lat"], g["lon"]) for g in geo]})
    wl = [LineString(w["pts"]) for w in ways]
    wtree = STRtree(wl)
    near = wtree.query(cpts, predicate="dwithin", distance=MAX_STREET + MAX_CONNECTOR * 0.5 + SEED_RADIUS)
    ways = [ways[i] for i in sorted(set(int(x) for x in near[1]))]
    stats["minor_ways"] = len(ways)
    graph = MinorGraph(ways)
    nids = list(graph.coord)
    gxy = mapper.warp.apply(np.array([graph.coord[n] for n in nids], dtype=float))
    graph.gcoord = {n: (float(gxy[i, 0]), float(gxy[i, 1])) for i, n in enumerate(nids)}
    graph.glines = [LineString([graph.gcoord[sg[0]], graph.gcoord[sg[1]]]) for sg in graph.segs]
    sel = np.where(lod1.area >= MIN_AREA)[0]
    graph.assign_buildings(lod1.rx[sel], lod1.rz[sel])
    chains = graph.chains()
    cadj = {}
    seg_chain = {}
    for ci, c in enumerate(chains):
        cadj.setdefault(c["a"], []).append(ci)
        cadj.setdefault(c["b"], []).append(ci)
        for s in c["segs"]:
            seg_chain[s] = ci
    stats["chains"] = len(chains)

    chosen = set()
    skips = {"no_street": 0, "low_score": 0, "no_connector": 0}
    skip_names = {"no_street": [], "low_score": [], "no_connector": []}
    n_ok = n_touch = n_conn = trimmed = 0
    for k in cand:
        vp = vpts[k]
        hits = graph.tree.query(vp, predicate="dwithin", distance=SEED_RADIUS) if graph.tree is not None else []
        seeds = sorted({seg_chain[int(s)] for s in hits if int(s) in seg_chain})
        if not seeds:
            skips["no_street"] += 1
            skip_names["no_street"].append(vill[int(k)]["name"])
            continue
        best = pick_street(chains, cadj, seeds)
        if best is None or best[0] < MIN_SCORE:
            skips["low_score"] += 1
            skip_names["low_score"].append(vill[int(k)]["name"])
            continue
        segs = [s for ci in best[2] for s in chains[ci]["segs"]]
        full = len(segs)
        segs, loose = trim_street(graph, segs, ktree)
        trimmed += full - len(segs)
        if not segs:
            skips["low_score"] += 1
            skip_names["low_score"].append(vill[int(k)]["name"])
            continue
        line = shapely.multilinestrings([graph.glines[s] for s in segs]) if len(segs) > 1 else graph.glines[segs[0]]
        touch = loose or len(ktree.query(line, predicate="dwithin", distance=TOUCH)) > 0
        extra = []
        if touch:
            n_touch += 1
        else:
            extra = connector(graph, segs, ktree)
            if extra is None:
                skips["no_connector"] += 1
                skip_names["no_connector"].append(vill[int(k)]["name"])
                continue
            n_conn += 1
        chosen.update(segs)
        chosen.update(extra)
        n_ok += 1
    out = emit(graph, chosen)
    length = sum(graph.segs[s][2] for s in chosen)
    stats.update({"streets": n_ok, "touching": n_touch, "connected": n_conn, "skipped": skips,
                  "trimmed_segments": trimmed, "segments": len(chosen), "length_m": round(length), "seconds": round(time.time() - t0, 1)})
    print("village roads", stats, flush=True)
    for why, names in skip_names.items():
        if names:
            print("village roads skipped", why, ", ".join(names), flush=True)
    return out


def connector(graph, segs, ktree):
    src = set()
    for s in segs:
        src.add(graph.segs[s][0])
        src.add(graph.segs[s][1])
    dist = {n: 0.0 for n in src}
    prev = {}
    heap = [(0.0, n) for n in src]
    heapq.heapify(heap)
    done = set()
    while heap:
        d, n = heapq.heappop(heap)
        if n in done:
            continue
        done.add(n)
        if d > MAX_CONNECTOR:
            return None
        if n not in src and len(ktree.query(Point(graph.gcoord[n]), predicate="dwithin", distance=TOUCH)) > 0:
            out = []
            while n in prev:
                s = prev[n]
                out.append(s)
                n = graph.other(s, n)
            return out
        for s in graph.adj.get(n, ()):
            m = graph.other(s, n)
            nd = d + graph.segs[s][2]
            if m not in dist or nd < dist[m]:
                dist[m] = nd
                prev[m] = s
                heapq.heappush(heap, (nd, m))
    return None


def emit(graph, chosen):
    by_way = {}
    for s in chosen:
        wi, k = graph.segs[s][3], graph.segs[s][4]
        by_way.setdefault(wi, []).append(k)
    out = []
    for wi in sorted(by_way):
        w = graph.ways[wi]
        ks = sorted(by_way[wi])
        runs = []
        for k in ks:
            if runs and runs[-1][-1] == k - 1:
                runs[-1].append(k)
            else:
                runs.append([k])
        for ri, run in enumerate(runs):
            geo = [w["geo"][run[0]]] + [w["geo"][k + 1] for k in run]
            tags = {"highway": "unclassified", "vs": "1", "orig": w["tags"].get("highway", "")}
            if w["tags"].get("name"):
                tags["name"] = w["tags"]["name"]
            out.append({"type": "way", "id": w["id"] * 100 + ri, "tags": tags, "geometry": geo})
    return out
