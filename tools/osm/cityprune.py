import heapq
import time
from collections import defaultdict

import numpy as np
import shapely
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from shapely.geometry import LineString, Point, box
from shapely.ops import polygonize, unary_union
from shapely.strtree import STRtree

import roadfix
from warp import BASE

SCOPE_MIN = 1.0 / 13.0
TOWN_PAD = 60.0
DENSITY_SCALE = 1.0 / 12.0
T_LOW = 55.0
T_HIGH = 48.0
MAXW_MUL = 2.2
URBAN_PAD = 10.0
URBAN_KEEP = 0.35
STUB_LEN = 40.0
ONEWAY_MIN_W = 5.0
MIN_ARMS = 3
MINOR = ("residential", "unclassified")
MID = ("tertiary", "secondary")
WEIGHT = {"residential": 1, "unclassified": 1, "tertiary": 3, "secondary": 5}
MID_MAX_LEN = 70.0
MINOR_ALT = (3.5, 200.0)
MID_ALT = (2.5, 100.0)
EMPTY_ALT = (2.5, 150.0)
EMPTY_DENSITY = 1.0
DEAD_DENSITY = 3.0
WATER_CROSS = 2.0
WATER_NEAR = 15.0
FRONT_PAD = 20.0
MIN_BUILDING = 25.0
BIG_AREA = 2.0e5


def target_width(s):
    t = min(1.0, max(0.0, (s - 0.1) / 0.1))
    return T_LOW + (T_HIGH - T_LOW) * t


def make_scale(centers, warp):
    curves = []
    for c in centers:
        if c.kind == "plaza":
            continue
        gx, gz = warp.game_center(c)
        r = np.linspace(0.0, 3.0 * c.rt, 4000)
        gr = c.g(r)
        sr = np.array([c.scale_at(float(v)) for v in r])
        curves.append((gx, gz, gr, sr))

    def scale(x, z):
        x = np.atleast_1d(np.asarray(x, dtype=float))
        z = np.atleast_1d(np.asarray(z, dtype=float))
        out = np.full(x.shape, BASE)
        for gx, gz, gr, sr in curves:
            d = np.hypot(x - gx, z - gz)
            m = d < gr[-1]
            if m.any():
                out[m] = np.maximum(out[m], np.interp(d[m], gr, sr))
        return out

    return scale


def width_of(p):
    return 2.0 * float(shapely.maximum_inscribed_circle(p, 0.5).length)


def faces_of(lines):
    return [p for p in polygonize(unary_union(lines)) if p.area > 1.0]


def graph_stats(nodes, edges):
    idx = {}
    rows = []
    cols = []
    for e in edges:
        a, b = e["a"], e["b"]
        ia = idx.setdefault(a, len(idx))
        ib = idx.setdefault(b, len(idx))
        if e["ow"] >= 0:
            rows.append(ia)
            cols.append(ib)
        if e["ow"] <= 0:
            rows.append(ib)
            cols.append(ia)
    n = len(idx)
    if n == 0:
        return 0, 0, 0
    m = coo_matrix((np.ones(len(rows)), (rows, cols)), shape=(n, n)).tocsr()
    _, lw = connected_components(m, directed=True, connection="weak")
    _, ls = connected_components(m, directed=True, connection="strong")
    big = int(np.bincount(ls).argmax())
    outside = sum(1 for e in edges if ls[idx[e["a"]]] != big or ls[idx[e["b"]]] != big)
    return int(lw.max()) + 1, int(np.bincount(ls).max()), outside


def window_metrics(edges, wins):
    lines = [LineString(e["pts"]) for e in edges]
    tree = STRtree(lines)
    out = []
    for win in wins:
        sel = [lines[i] for i in tree.query(win, predicate="intersects")]
        if not sel:
            out.append(None)
            continue
        half = (win.bounds[2] - win.bounds[0]) / 2.0
        km2 = (2.0 * half) ** 2 / 1e6
        tot = sum(g.intersection(win).length for g in sel)
        ws = [width_of(p) for p in faces_of(sel) if p.within(win.buffer(60.0))]
        q = np.percentile(ws, [25, 50, 75]).round().tolist() if ws else None
        out.append({"km_km2": round(tot / km2 / 1000.0, 1), "blocks": len(ws), "w": q})
    return out


def town_discs(centers, warp, kinds=("city", "town")):
    out = []
    for c in centers:
        if c.kind in kinds:
            gx, gz = warp.game_center(c)
            out.append((gx, gz, float(c.g(np.array([c.rt]))[0]) + TOWN_PAD))
    return out


def in_discs(discs, xs, zs):
    xs = np.atleast_1d(np.asarray(xs, dtype=float))
    zs = np.atleast_1d(np.asarray(zs, dtype=float))
    out = np.zeros(xs.shape, bool)
    for gx, gz, reach in discs:
        out |= np.hypot(xs - gx, zs - gz) < reach
    return out


def prune(nodes, edges, play, centers, warp, ring_nodes, lod1, water, protect=None, urban=None, verbose=True):
    t0 = time.time()
    scale = make_scale(centers, warp)
    E = [dict(e) for e in edges]
    n_e = len(E)
    G = [LineString(e["pts"]) for e in E]
    L = np.array([g.length for g in G])
    mids = [g.interpolate(0.5, normalized=True) for g in G]
    mx = np.array([p.x for p in mids])
    mz = np.array([p.y for p in mids])
    es = scale(mx, mz)
    discs = town_discs(centers, warp)
    in_town = in_discs(discs, mx, mz)
    scope = (es >= SCOPE_MIN) | in_town
    scope &= np.array([not e.get("vs") for e in E], dtype=bool)
    es_d = np.where(in_town, np.maximum(es, DENSITY_SCALE), es)
    ring = set(ring_nodes)
    ow_cleared = 0
    for i in range(n_e):
        if scope[i] and E[i]["cls"] in MINOR and E[i]["ow"] != 0 and E[i]["w"] >= ONEWAY_MIN_W:
            E[i]["ow"] = 0
            ow_cleared += 1

    density = np.full(n_e, 99.0)
    if lod1 is not None:
        sel = np.where(lod1.area >= MIN_BUILDING)[0]
        pts = shapely.points(lod1.gx[sel], lod1.gz[sel])
        pair = STRtree(G).query_nearest(pts, max_distance=FRONT_PAD + 40.0, return_distance=True, all_matches=False)
        cnt = np.zeros(n_e)
        for k in range(len(pair[0][1])):
            ei = int(pair[0][1][k])
            if pair[1][k] <= E[ei]["w"] * 0.5 + FRONT_PAD:
                cnt[ei] += 1.0
        density = cnt / (np.maximum(L, 10.0) / es_d) * 100.0

    near_play = shapely.dwithin(np.array(G, dtype=object), play.exterior, roadfix.BOUNDARY_KEEP) if play is not None else np.zeros(n_e, bool)
    parts = list(shapely.get_parts(water)) if water is not None and not water.is_empty else []
    wtree = STRtree(parts) if parts else None
    prot = None
    if protect is not None and not protect.is_empty:
        prot = protect
        shapely.prepare(prot)

    def crosses_water(i):
        if wtree is None:
            return False
        tot = 0.0
        for k in wtree.query(G[i], predicate="intersects"):
            tot += G[i].intersection(parts[int(k)]).length
        return tot > WATER_CROSS

    def near_water(x, z):
        return wtree is not None and len(wtree.query(Point(x, z), predicate="dwithin", distance=WATER_NEAR)) > 0

    uparts = [p for g in (urban or ()) if g is not None and not g.is_empty for p in shapely.get_parts(g)]
    utree = STRtree(uparts) if uparts else None
    ushare = {}

    def urban_share(i):
        v = ushare.get(i)
        if v is None:
            v = 0.0
            if utree is not None:
                band = G[i].buffer(E[i]["w"] * 0.5 + URBAN_PAD, cap_style="flat")
                hit = sum(band.intersection(uparts[int(k)]).area for k in utree.query(band, predicate="intersects"))
                v = hit / max(band.area, 1e-6)
            ushare[i] = v
        return v

    def housed(i):
        return utree is not None and urban_share(i) >= URBAN_KEEP

    blocked = {}

    def is_blocked(i):
        v = blocked.get(i)
        if v is None:
            e = E[i]
            v = bool(e.get("rb")) or bool(near_play[i]) or crosses_water(i) \
                or (prot is not None and bool(prot.intersects(G[i])))
            blocked[i] = v
        return v

    rpar = {}

    def rfind(x):
        while rpar.setdefault(x, x) != x:
            rpar[x] = rpar[rpar[x]]
            x = rpar[x]
        return x

    for e in E:
        if e.get("rb"):
            rpar[rfind(e["a"])] = rfind(e["b"])
    arms = defaultdict(int)
    for e in E:
        if not e.get("rb"):
            for n in (e["a"], e["b"]):
                if n in ring:
                    arms[rfind(n)] += 1

    def ring_ids(e):
        return {rfind(n) for n in (e["a"], e["b"]) if n in ring}

    adj = defaultdict(list)
    deg = defaultdict(int)
    inc = defaultdict(set)
    for i, e in enumerate(E):
        deg[e["a"]] += 1
        deg[e["b"]] += 1
        inc[e["a"]].add(i)
        inc[e["b"]].add(i)
        if e["ow"] >= 0:
            adj[e["a"]].append((e["b"], L[i], i))
        if e["ow"] <= 0:
            adj[e["b"]].append((e["a"], L[i], i))
    gone = set()

    def reach(src, dst, skip, limit):
        best = {src: 0.0}
        h = [(0.0, src)]
        while h:
            d, n = heapq.heappop(h)
            if n == dst:
                return True
            if d > best.get(n, 1e18):
                continue
            for m, w, j in adj[n]:
                if j == skip or j in gone:
                    continue
                nd = d + w
                if nd <= limit and nd < best.get(m, 1e18):
                    best[m] = nd
                    heapq.heappush(h, (nd, m))
        return False

    def has_alt(i, mul, add):
        e = E[i]
        limit = mul * L[i] + add
        if e["ow"] >= 0 and not reach(e["a"], e["b"], i, limit):
            return False
        if e["ow"] <= 0 and not reach(e["b"], e["a"], i, limit):
            return False
        return True

    def base_ok(i):
        e = E[i]
        if not scope[i] or i in gone or is_blocked(i):
            return False
        rids = ring_ids(e)
        if rids:
            if e["cls"] == "secondary" or (e["cls"] == "tertiary" and L[i] > MID_MAX_LEN):
                return False
            if any(arms[r] <= MIN_ARMS for r in rids):
                return False
            return e["cls"] in MINOR or e["cls"] == "tertiary"
        if e["cls"] in MINOR:
            return True
        if e["cls"] in MID:
            return L[i] <= MID_MAX_LEN and deg[e["a"]] >= 3 and deg[e["b"]] >= 3
        return False

    flines = faces_of(G)
    ftree = STRtree(flines)
    probes = []
    for i in range(n_e):
        g = G[i]
        p0 = g.interpolate(0.45, normalized=True)
        p1 = g.interpolate(0.55, normalized=True)
        dx, dz = p1.x - p0.x, p1.y - p0.y
        d = max(1e-9, (dx * dx + dz * dz) ** 0.5)
        nx, nz = -dz / d, dx / d
        probes.append((mx[i] + nx * 0.25, mz[i] + nz * 0.25))
        probes.append((mx[i] - nx * 0.25, mz[i] - nz * 0.25))
    pp = shapely.points(np.array(probes))
    hit = ftree.query(pp, predicate="within")
    owner = np.full(len(probes), -1, dtype=int)
    owner[hit[0]] = hit[1]

    polys = {k: flines[k] for k in range(len(flines))}
    fedges = defaultdict(set)
    ef = {}
    for i in range(n_e):
        a, b = int(owner[2 * i]), int(owner[2 * i + 1])
        ef[i] = [a, b]
        for f in (a, b):
            if f >= 0:
                fedges[f].add(i)
    next_id = [len(flines)]
    fw = {}
    ft = {}
    ver = {}
    heap = []

    def face_target(f):
        p = polys[f].representative_point()
        s = float(scale(p.x, p.y)[0])
        town = bool(in_discs(discs, p.x, p.y)[0])
        return s, target_width(s), town

    def push(f):
        if polys[f].area > BIG_AREA:
            return
        s, t, town = face_target(f)
        if s < SCOPE_MIN and not town:
            return
        w = width_of(polys[f])
        fw[f] = w
        ft[f] = t
        if w < t:
            heapq.heappush(heap, (w / t, f))

    for f in list(polys):
        if any(scope[i] for i in fedges[f]):
            push(f)

    removed = []

    def commit(i, merged):
        gone.add(i)
        e = E[i]
        deg[e["a"]] -= 1
        deg[e["b"]] -= 1
        removed.append(i)
        for r in ring_ids(e):
            arms[r] -= 1
        f1, f2 = ef.pop(i)
        for f in (f1, f2):
            if f >= 0:
                fedges[f].discard(i)
        if f1 == f2:
            return
        if f1 < 0 or f2 < 0:
            x = f1 if f1 >= 0 else f2
            for j in fedges.pop(x, ()):
                ef[j] = [-1 if f == x else f for f in ef[j]]
            polys.pop(x, None)
            return
        nid = next_id[0]
        next_id[0] += 1
        polys[nid] = merged
        es_ = fedges.pop(f1) | fedges.pop(f2)
        fedges[nid] = es_
        for j in es_:
            ef[j] = [nid if f in (f1, f2) else f for f in ef[j]]
        polys.pop(f1, None)
        polys.pop(f2, None)
        push(nid)

    def attempt(i, mul, add):
        if not base_ok(i):
            return False
        if not has_alt(i, mul, add):
            return False
        f1, f2 = ef[i]
        merged = None
        if f1 != f2 and f1 >= 0 and f2 >= 0:
            merged = unary_union([polys[f1], polys[f2]])
            if merged.geom_type != "Polygon":
                return False
            if width_of(merged) > MAXW_MUL * target_width(es[i]):
                return False
        commit(i, merged)
        return True

    def alt_of(i):
        return MID_ALT if E[i]["cls"] in MID else MINOR_ALT

    while heap:
        r, f = heapq.heappop(heap)
        if f not in polys or fw.get(f) is None or r != fw[f] / ft[f]:
            continue
        if r >= 1.0:
            break
        cands = [i for i in fedges[f] if base_ok(i)]
        cands.sort(key=lambda i: (WEIGHT[E[i]["cls"]], density[i], L[i]))
        for i in cands:
            if f not in polys:
                break
            mul, add = alt_of(i)
            if attempt(i, mul, add):
                break

    empties = [i for i in range(n_e) if i not in gone and scope[i] and E[i]["cls"] in MINOR and density[i] < EMPTY_DENSITY
               and not housed(i)]
    empties.sort(key=lambda i: (density[i], L[i]))
    n_block = len(removed)
    for i in empties:
        attempt(i, EMPTY_ALT[0], EMPTY_ALT[1])
    n_empty = len(removed) - n_block

    def chain_len(i, end):
        tot = 0.0
        seen = set()
        while i is not None and i not in seen and tot < STUB_LEN:
            seen.add(i)
            tot += L[i]
            e = E[i]
            n = e["b"] if e["a"] == end else e["a"]
            nxt = [j for j in inc[n] if j != i and j not in gone]
            i, end = (nxt[0], n) if deg[n] == 2 and len(nxt) == 1 else (None, n)
        return tot

    n_dead = 0
    queue = list(range(n_e))
    while queue:
        i = queue.pop()
        if i in gone or not scope[i] or E[i]["cls"] not in MINOR or density[i] >= DEAD_DENSITY or is_blocked(i):
            continue
        e = E[i]
        if ring_ids(e):
            continue
        da, db = deg[e["a"]], deg[e["b"]]
        if min(da, db) != 1 or max(da, db) < 2:
            continue
        end = e["a"] if da == 1 else e["b"]
        if near_water(*nodes[end]):
            continue
        if housed(i) and chain_len(i, end) >= STUB_LEN:
            continue
        gone.add(i)
        deg[e["a"]] -= 1
        deg[e["b"]] -= 1
        removed.append(i)
        n_dead += 1
        for n in (e["a"], e["b"]):
            inc[n].discard(i)
            queue.extend(inc[n])

    live = [E[i] for i in range(n_e) if i not in gone]
    net = roadfix.Net(nodes, live, {}, ring_nodes)
    ring_play = play.exterior if play is not None else None
    roadfix.dissolve(net)
    roadfix.prune_stubs(net, ring_play)
    out = [e for e in net.edges if e is not None]
    for e in out:
        pts = [[round(float(x), 2), round(float(z), 2)] for x, z in e["pts"]]
        pts[0] = list(nodes[e["a"]])
        pts[-1] = list(nodes[e["b"]])
        e["pts"] = pts

    per = defaultdict(lambda: [0, 0.0])
    for i in removed:
        per[E[i]["cls"]][0] += 1
        per[E[i]["cls"]][1] += L[i] / 1000.0
    stats = {"ow_cleared": ow_cleared, "removed": {k: [v[0], round(v[1], 2)] for k, v in per.items()}, "by_stage": [n_block, n_empty, n_dead]}

    wins = []
    names = []
    for c in centers:
        if c.kind not in ("city", "town"):
            continue
        gx, gz = warp.game_center(c)
        if play is not None and not play.buffer(200.0).contains(Point(gx, gz)):
            continue
        half = max(150.0, c.core_game_radius())
        wins.append(box(gx - half, gz - half, gx + half, gz + half))
        names.append(c.name)
    if wins and verbose:
        before = window_metrics(edges, wins)
        after = window_metrics(out, wins)
        stats["windows"] = {n: [b, a] for n, b, a in zip(names, before, after)}
    stats["graph"] = {"before": list(graph_stats(nodes, edges)), "after": list(graph_stats(nodes, out))}
    stats["edges"] = [len(edges), len(out)]
    stats["seconds"] = round(time.time() - t0, 1)
    print("cityprune", stats, flush=True)
    return nodes, out, stats
