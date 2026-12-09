import gzip
import json
import math
import os
import time

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import substring, unary_union
from shapely.strtree import STRtree

from crossing_tidy import tidy
from geo import to_real
from warp import BASE

REAL_W = {"river": 12.0, "canal": 8.0, "stream": 3.0, "ditch": 1.5}
MIN_W = {"river": 5.0, "canal": 3.5, "stream": 2.2, "ditch": 2.2}
LINE_GROUP = {"river": "river", "canal": "canal", "stream": "stream", "ditch": "ditch", "drain": "ditch"}
OPEN_WETLAND = {"marsh", "reedbed", "wet_meadow", "tidalflat", "fen", "saltmarsh", "none"}
TREE_WETLAND = {"swamp", "mangrove"}
BOG_WETLAND = {"bog", "string_bog"}
STILL_KINDS = {"pond", "oxbow", "lake", "basin", "reservoir"}
MIN_POND = 3.0
GROW_POND = 12.0
SURF_GROW = 1.5
STEP_REAL = 25.0
KEEP_STEP = 1.2
SW = 2.5
BANK = 2.5
CULV_END = 0.8
CULV_R = 2.4
BRIDGE_MAX_L = 60.0
MIN_AREA = 25.0
MIN_THICK = 1.5
OPEN_R = 2.4
SHORE_OUT = 1.4
SHORE_IN = 0.6
MERGE_KINDS = STILL_KINDS | {"wastewater"}
LINEAR_AREA = {"river", "canal", "oxbow"}
RIVER_KINDS = ("river", "canal", "stream", "ditch")
CULVERT_PROP = 35
TOWN_MIN_LEN = 90.0
TOWN_STREAM_LEN = 150.0
TOWN_DITCH_LEN = 240.0
OPEN_COVER_MAX = 150.0
POOL_EDGE = 14.0
POOL_APART = 11.0
POOL_GAP = 14.0
WOBBLE_AMP = 0.45
WOBBLE_WIDE = 0.95
STONE_PROP = 3
OPEN_NAMES = {"Biała"}


def parse_width(v):
    if not v:
        return 0.0
    s = str(v).lower().replace("m", "").replace(",", ".").strip()
    try:
        return float(s.split()[0])
    except (ValueError, IndexError):
        return 0.0


def as_polys(g):
    if g is None or g.is_empty:
        return []
    if isinstance(g, Polygon):
        return [g]
    out = []
    for sub in getattr(g, "geoms", []):
        out.extend(as_polys(sub))
    return out


def strip_water(elements):
    out = []
    for el in elements:
        t = el.get("tags")
        if t:
            if el["type"] == "way" and t.get("waterway") in ("river", "canal", "stream"):
                continue
            if el["type"] in ("way", "relation") and (t.get("natural") in ("water", "wetland")
                                                      or t.get("landuse") in ("basin", "reservoir")):
                continue
        out.append(el)
    return out


def is_open_name(l):
    return l["tags"].get("name", "") in OPEN_NAMES and l["tags"].get("waterway") in ("river", "stream", "ditch", "drain")


def is_covered(t):
    return t.get("tunnel", "no") != "no" or t.get("culvert", "no") != "no" or t.get("covered") == "yes"


def chain_lines(lines, town_open=None):
    items = []
    for l in lines:
        t = l["tags"]
        open_name = is_open_name(l)
        if is_covered(t) and not open_name and not (town_open is not None and town_open(l)):
            continue
        g = LINE_GROUP.get(l["kind"])
        if g is None or len(l["pts"]) < 2:
            continue
        if open_name:
            g = "river"
        rw = parse_width(t.get("width")) or REAL_W[g]
        items.append((g, [tuple(p) for p in l["pts"]], rw, t.get("name", "")))
    starts, ends = {}, {}
    for i, it in enumerate(items):
        starts.setdefault(it[1][0], []).append(i)
        ends.setdefault(it[1][-1], []).append(i)
    nxt = {}
    for i, it in enumerate(items):
        e = it[1][-1]
        s = starts.get(e, [])
        if len(s) == 1 and len(ends[e]) == 1 and s[0] != i and items[s[0]][0] == it[0]:
            nxt[i] = s[0]
    has_prev = set(nxt.values())
    seen = set()
    out = []

    def build(seq):
        pts, rws = [], []
        for j in seq:
            p = items[j][1]
            if pts:
                p = p[1:]
            pts += p
            rws += [items[j][2]] * len(p)
        out.append((items[seq[0]][0], pts, rws, items[seq[0]][3]))

    for i in range(len(items)):
        if i in has_prev:
            continue
        seq = [i]
        seen.add(i)
        while seq[-1] in nxt and nxt[seq[-1]] not in seen:
            seq.append(nxt[seq[-1]])
            seen.add(seq[-1])
        build(seq)
    for i in range(len(items)):
        if i not in seen:
            build([i])
    if town_open is not None:
        out = join_open_chains(out, town_open)
    return out


def join_open_chains(chains, town_open):
    chains = list(chains)
    merged = True
    while merged:
        merged = False
        for i, a in enumerate(chains):
            if a[0] == "ditch":
                continue
            best, bd = None, 1e18
            for j, b in enumerate(chains):
                if j == i or b[0] != a[0] or b[3] != a[3]:
                    continue
                d = math.hypot((a[1][-1][0] - b[1][0][0]) * 111000.0, (a[1][-1][1] - b[1][0][1]) * 66000.0)
                if d < bd and d > 0.0:
                    best, bd = j, d
            if best is None or bd > OPEN_COVER_MAX:
                continue
            b = chains[best]
            if not town_open({"tags": {"waterway": "stream"}, "pts": [a[1][-1], b[1][0]]}):
                continue
            chains[i] = (a[0], list(a[1]) + list(b[1]), list(a[2]) + list(b[2]), a[3])
            del chains[best]
            merged = True
            break
    return chains


def warp_chain(group, pts, rws, name, mapper, play_c):
    real = np.array([to_real(la, lo) for la, lo in pts], dtype=float)
    seg = np.hypot(np.diff(real[:, 0]), np.diff(real[:, 1]))
    s = np.concatenate([[0.0], np.cumsum(seg)])
    total = float(s[-1])
    if total < 6.0:
        return []
    keep = np.concatenate([[True], seg > 1e-6])
    s, real, rws = s[keep], real[keep], np.asarray(rws, dtype=float)[keep]
    sn = np.unique(np.concatenate([s, np.arange(STEP_REAL, total, STEP_REAL)]))
    rx = np.interp(sn, s, real[:, 0])
    rz = np.interp(sn, s, real[:, 1])
    rw = np.interp(sn, s, rws)
    warp = mapper.warp
    sc = np.array([warp.local_scale(x, z) for x, z in zip(rx.tolist(), rz.tolist())])
    wg = np.maximum(MIN_W[group], rw * np.clip(sc * 2.5, 0.3, 1.0))
    if len(wg) > 4:
        wg = np.convolve(np.pad(wg, 2, mode="edge"), np.ones(5) / 5.0, mode="valid")
    xy = warp.apply(np.stack([rx, rz], 1))
    idx = [0]
    last = xy[0]
    for i in range(1, len(xy) - 1):
        if math.hypot(xy[i, 0] - last[0], xy[i, 1] - last[1]) >= KEEP_STEP:
            idx.append(i)
            last = xy[i]
    idx.append(len(xy) - 1)
    xy, wg = xy[idx], wg[idx]
    inside = shapely.contains_xy(play_c, xy[:, 0], xy[:, 1])
    out = []
    i = 0
    n = len(xy)
    while i < n:
        if not inside[i]:
            i += 1
            continue
        j = i
        while j + 1 < n and inside[j + 1]:
            j += 1
        a, b = max(i - 1, 0), min(j + 1, n - 1)
        if b - a >= 1:
            out.append({"kind": group, "w": float(wg[a:b + 1].mean()), "pts": xy[a:b + 1], "ws": wg[a:b + 1], "name": name})
        i = j + 1
    return out


def resample_xy(xy, step):
    xy = np.asarray(xy, dtype=float)
    seg = np.hypot(np.diff(xy[:, 0]), np.diff(xy[:, 1]))
    s = np.concatenate([[0.0], np.cumsum(seg)])
    total = float(s[-1])
    if total < 1e-6:
        return xy[:1], s[:1]
    n = max(2, int(round(total / step)) + 1)
    sn = np.linspace(0.0, total, n)
    return np.stack([np.interp(sn, s, xy[:, 0]), np.interp(sn, s, xy[:, 1])], 1), sn


def gauss_xy(xy, sigma, step):
    if len(xy) < 3 or sigma <= 0:
        return xy
    k = min(int(math.ceil(3.0 * sigma / step)), len(xy) - 1)
    if k < 1:
        return xy
    head = 2.0 * xy[0] - xy[1:k + 1][::-1]
    tail = 2.0 * xy[-1] - xy[-k - 1:-1][::-1]
    pad = np.concatenate([head, xy, tail])
    t = np.arange(-k, k + 1) * step
    ker = np.exp(-0.5 * (t / sigma) ** 2)
    ker /= ker.sum()
    return np.stack([np.convolve(pad[:, 0], ker, "valid"), np.convolve(pad[:, 1], ker, "valid")], 1)


def min_radius(xy, stride):
    if len(xy) < 2 * stride + 1:
        return 1e9
    p0, p1, p2 = xy[:-2 * stride], xy[stride:-stride], xy[2 * stride:]
    a = np.hypot(*(p1 - p0).T)
    b = np.hypot(*(p2 - p1).T)
    c = np.hypot(*(p2 - p0).T)
    cr = np.abs((p1[:, 0] - p0[:, 0]) * (p2[:, 1] - p0[:, 1]) - (p1[:, 1] - p0[:, 1]) * (p2[:, 0] - p0[:, 0]))
    ok = cr > 1e-9
    if not ok.any():
        return 1e9
    return float((a[ok] * b[ok] * c[ok] / (2.0 * cr[ok])).min())


def smooth_river(pc):
    pts = np.asarray(pc["pts"], dtype=float)
    ws0 = np.asarray(pc["ws"], dtype=float)
    seg0 = np.hypot(np.diff(pts[:, 0]), np.diff(pts[:, 1]))
    s0 = np.concatenate([[0.0], np.cumsum(seg0)])
    r, s = resample_xy(pts, 1.0)
    if len(r) < 4:
        return pc
    w = float(ws0.mean())
    if pc["kind"] == "river":
        ws = np.interp(s, s0, ws0)
        ws = gauss_xy(np.stack([ws, ws], 1), 40.0, 1.0)[:, 0]
    else:
        ws = np.full(len(r), w)
    sigma = float(np.clip(1.5 * w, 2.0, 20.0))
    sm = r
    for _ in range(4):
        sm = gauss_xy(r, sigma, 1.0)
        if min_radius(sm, 3) >= 2.0 * w:
            break
        sigma *= 1.4
    out, sn = resample_xy(sm, 2.0)
    wo = np.interp(sn / max(sn[-1], 1e-9), s / max(s[-1], 1e-9), ws)
    return {"kind": pc["kind"], "w": float(wo.mean()), "pts": out, "ws": wo, "name": pc["name"]}


def river_polys(pc):
    pts, ws = pc["pts"], pc["ws"]
    n = len(pts)
    if n < 2:
        return []
    if float(ws.max() - ws.min()) < 0.4:
        return [LineString(pts).buffer(float(ws.mean()) * 0.5, quad_segs=4)]
    out = []
    for a in range(0, n - 1, 15):
        b = min(n, a + 16)
        if b - a < 2:
            continue
        out.append(LineString(pts[a:b]).buffer(float(ws[a:b].mean()) * 0.5, quad_segs=4))
    return out


def chaikin(a, n):
    for _ in range(n):
        b = np.roll(a, -1, axis=0)
        a = np.stack([0.75 * a + 0.25 * b, 0.25 * a + 0.75 * b], 1).reshape(-1, 2)
    return a


def smooth_ring(coords, passes):
    a = np.asarray(coords[:-1], dtype=float)
    if len(a) < 4:
        return coords
    return chaikin(a, passes).tolist()


def smooth_poly(p, rc, ro, passes=2, min_hole=12.0):
    out = []
    g = p.buffer(rc, quad_segs=4).buffer(-(rc + ro), quad_segs=4).buffer(ro, quad_segs=4)
    for q in as_polys(g):
        if q.area < MIN_AREA * 0.4:
            continue
        q = q.simplify(0.25)
        if q.is_empty or q.geom_type != "Polygon":
            continue
        shell = smooth_ring(list(q.exterior.coords), passes)
        holes = [smooth_ring(list(h.coords), passes) for h in q.interiors if Polygon(h).area >= min_hole]
        try:
            s = Polygon(shell, holes)
        except ValueError:
            continue
        if not s.is_valid:
            s = s.buffer(0)
        out.extend(as_polys(s.simplify(0.08)))
    return out


def in_town(towns, xs, zs):
    out = np.zeros(len(xs), dtype=bool)
    for gx, gz, r in towns:
        out |= np.hypot(xs - gx, zs - gz) < r
    return out


def town_tidy(rivers, gaps, towns):
    if not towns:
        return rivers, gaps, 0
    keep = []
    for pc in rivers:
        pts = np.asarray(pc["pts"], dtype=float)
        ln = float(np.hypot(*np.diff(pts, axis=0).T).sum())
        frac = float(in_town(towns, pts[:, 0], pts[:, 1]).mean())
        if pc["name"] in OPEN_NAMES:
            pc["open"] = True
            keep.append(pc)
            continue
        limit = TOWN_DITCH_LEN if pc["kind"] == "ditch" else TOWN_STREAM_LEN if pc["kind"] == "stream" else TOWN_MIN_LEN
        if frac >= 0.5 and ln < limit:
            continue
        if frac >= 0.5 and pc["kind"] in ("river", "stream"):
            pc["open"] = True
        keep.append(pc)
    dropped = len(rivers) - len(keep)
    if dropped and gaps:
        lines = [LineString(pc["pts"]) for pc in keep]
        tree = STRtree(lines) if lines else None
        kg = []
        for gp in gaps:
            gl = LineString(gp["pts"])
            if tree is not None and len(tree.query(gl.buffer(10.0))):
                kg.append(gp)
        gaps = kg
    return keep, gaps, dropped


def open_river_zone(land, setback=0.5):
    wat = land.get("_wat")
    if not wat:
        return None
    polys = [g for pc in wat["rivers"] if pc.get("open") for g in river_polys(pc)]
    if not polys:
        return None
    return unary_union(polys).buffer(SURF_GROW + setback, quad_segs=2)


def blob_poly(cx, cz, rx, rz, yaw, seed, n=30):
    rng = np.random.default_rng(seed)
    ph = rng.uniform(0.0, 2.0 * math.pi, 5)
    th = np.linspace(0.0, 2.0 * math.pi, n, endpoint=False)
    r = (1.0 + 0.15 * np.sin(2 * th + ph[0]) + 0.11 * np.sin(3 * th + ph[1]) + 0.07 * np.sin(5 * th + ph[2])
         + 0.04 * np.sin(7 * th + ph[3]))
    x = rx * r * np.cos(th)
    z = rz * r * np.sin(th)
    c, s = math.cos(yaw), math.sin(yaw)
    return Polygon(np.stack([cx + x * c - z * s, cz + x * s + z * c], 1))


def terminal_pools(rivers, gaps, lakes, play):
    inner = play.buffer(-POOL_EDGE)
    lines = [LineString(pc["pts"]) for pc in rivers]
    tree = STRtree(lines) if lines else None
    gl = [LineString(g["pts"]) for g in gaps]
    gtree = STRtree(gl) if gl else None
    lpolys = [g for _, g in lakes]
    ltree = STRtree(lpolys) if lpolys else None
    out = []
    for i, pc in enumerate(rivers):
        pts = np.asarray(pc["pts"], dtype=float)
        if len(pts) < 6 or lines[i].length < 12.0 or pc["kind"] == "ditch":
            continue
        for end in (0, 1):
            e = pts[-1] if end else pts[0]
            q = pts[-5] if end else pts[4]
            P = Point(float(e[0]), float(e[1]))
            if not inner.contains(P):
                continue
            if any(j != i and lines[j].distance(P) < POOL_APART for j in tree.query(P.buffer(POOL_APART))):
                continue
            if gtree is not None and len(gtree.query(P.buffer(POOL_GAP), predicate="intersects")):
                continue
            if ltree is not None and len(ltree.query(P.buffer(6.0), predicate="intersects")):
                continue
            d = e - q
            dl = float(np.hypot(d[0], d[1]))
            if dl < 1e-6:
                continue
            d = d / dl
            seed = (int(abs(e[0]) * 7.0) * 73856093) ^ (int(abs(e[1]) * 7.0) * 19349663) ^ (end + 1)
            rng = np.random.default_rng(seed & 0xFFFFFFFF)
            rx = max(3.6, float(pc["w"]) * 0.8 + 2.4) * float(rng.uniform(1.0, 1.4))
            rz = rx * float(rng.uniform(0.62, 0.85))
            cx, cz = float(e[0] + d[0] * rx * 0.35), float(e[1] + d[1] * rx * 0.35)
            poly = blob_poly(cx, cz, rx, rz, math.atan2(d[1], d[0]), seed & 0xFFFFFFFF)
            if poly.is_valid and poly.area >= MIN_AREA:
                out.append(("river" if pc["kind"] in ("river", "canal") else "stream", poly))
    return out


def round_cut(q):
    out = []
    for p in as_polys(q.buffer(-1.0, quad_segs=3)):
        out.extend(smooth_poly(p, 1.6, 2.6, 3))
    return [p for p in out if p.area >= MIN_AREA]


def shape_lakes(raw, river_u):
    shaped = []
    for kind, g in raw:
        a = g.area
        if a < MIN_AREA * 0.4:
            continue
        lin = kind in LINEAR_AREA or kind == "stream"
        ro = min(1.6 if lin else 2.0, 0.35 * math.sqrt(a / math.pi))
        rc = min(1.25, ro)
        for q in smooth_poly(g, rc, ro):
            if q.area < MIN_AREA:
                continue
            if kind in LINEAR_AREA and q.area < 60.0 and (river_u is None or q.distance(river_u) > 0.3):
                continue
            shaped.append((kind, q))
    still = [(k, q) for k, q in shaped if k in MERGE_KINDS]
    out = [(k, q) for k, q in shaped if k not in MERGE_KINDS]
    if still:
        u = unary_union([q for _, q in still]).buffer(0.4, quad_segs=3).buffer(-0.4, quad_segs=3)
        comps = as_polys(u)
        tree = STRtree(comps)
        best = {}
        for k, q in still:
            c = q.representative_point()
            hit = tree.query(c, predicate="within")
            if len(hit) == 0:
                continue
            i = int(hit[0])
            if i not in best or q.area > best[i][1]:
                best[i] = (k, q.area)
        for i, c in enumerate(comps):
            if c.area >= MIN_AREA and i in best:
                out.append((best[i][0], c))
    return out


def smooth_wet(g):
    if g.is_empty:
        return g
    g = g.buffer(2.5, quad_segs=3).buffer(-5.0, quad_segs=3).buffer(2.5, quad_segs=3)
    out = []
    for q in as_polys(g):
        if q.area < 40.0:
            continue
        q = q.simplify(0.3)
        if q.is_empty or q.geom_type != "Polygon":
            continue
        shell = smooth_ring(list(q.exterior.coords), 2)
        holes = [smooth_ring(list(h.coords), 2) for h in q.interiors if Polygon(h).area >= 40.0]
        try:
            s = Polygon(shell, holes)
        except ValueError:
            continue
        if not s.is_valid:
            s = s.buffer(0)
        out.extend(as_polys(s.simplify(0.1)))
    return unary_union(out) if out else Polygon()


def edge_arrays(edges, urban_u):
    lines = [LineString(ed["pts"]) for ed in edges]
    w = np.array([float(ed["w"]) for ed in edges])
    if urban_u is not None and not urban_u.is_empty and len(lines):
        mids = np.array([l.interpolate(0.5, normalized=True).coords[0] for l in lines])
        shapely.prepare(urban_u)
        sw = np.where(shapely.contains_xy(urban_u, mids[:, 0], mids[:, 1]), SW, 0.0)
    else:
        sw = np.zeros(len(lines))
    return lines, w, sw


def lat_both(real, m, tan, w, rho_add=6.0):
    rho = w * 0.5 + rho_add
    ang = np.linspace(0.0, 2.0 * math.pi, 28, endpoint=False)
    px = m[0] + rho * np.cos(ang)
    pz = m[1] + rho * np.sin(ang)
    lat = (px - m[0]) * (-tan[1]) + (pz - m[1]) * tan[0]
    inw = shapely.contains_xy(real, px, pz)
    return bool((inw & (lat > w * 0.5 + 1.0)).any() and (inw & (lat < -(w * 0.5 + 1.0))).any())


def span_rect(g, s0, s1, w):
    m = 1.5 + w * 0.5 + 2.0
    a, b = max(0.0, s0 - m), min(g.length, s1 + m)
    sub = substring(g, a, b)
    if sub.geom_type != "LineString" or sub.length < 0.5:
        return None
    return sub.buffer(w * 0.5 + 14.0, cap_style="flat")


def find_crossings(real, edges, dropped=None):
    out = []
    polys = as_polys(real)
    if not polys:
        return out
    parr = np.array(polys, dtype=object)
    tree = STRtree(polys)
    shapely.prepare(real)
    eroded = real.buffer(-CULV_R, quad_segs=2)
    ep = as_polys(eroded)
    etree = STRtree(ep) if ep else None
    for i, ed in enumerate(edges):
        g = LineString(ed["pts"])
        if g.length < 1.0:
            continue
        hit = tree.query(g, predicate="intersects")
        if len(hit) == 0:
            continue
        wg = unary_union(list(parr[hit]))
        inter = g.intersection(wg)
        parts = [inter] if inter.geom_type == "LineString" else [q for q in getattr(inter, "geoms", []) if q.geom_type == "LineString"]
        w = float(ed["w"])
        for seg in parts:
            if seg.length < 0.8:
                continue
            s0 = g.project(Point(seg.coords[0]))
            s1 = g.project(Point(seg.coords[-1]))
            if s0 > s1:
                s0, s1 = s1, s0
            ln = s1 - s0
            if ln > BRIDGE_MAX_L:
                continue
            sm = 0.5 * (s0 + s1)
            pa, pb = g.interpolate(max(0.0, sm - 1.0)), g.interpolate(min(g.length, sm + 1.0))
            tx, tz = pb.x - pa.x, pb.y - pa.y
            tl = math.hypot(tx, tz)
            if tl < 1e-6:
                continue
            tan = (tx / tl, tz / tl)
            m = g.interpolate(sm)
            if not lat_both(real, (m.x, m.y), tan, w):
                continue
            wide = etree is not None and len(etree.query(seg, predicate="intersects")) > 0
            rect = span_rect(g, s0, s1, w)
            if rect is None:
                continue
            if wide:
                deck_length = min(g.length, s1 + 1.5) - max(0.0, s0 - 1.5)
                reason = "roundabout" if ed.get("rb") else "short road" if deck_length < 8.0 else None
                if reason:
                    wide = False
                    if dropped is not None:
                        dropped[reason] += 1
            out.append({"ed": i, "s0": s0, "s1": s1, "mid": (m.x, m.y), "tan": tan, "kind": "bridge" if wide else "culvert",
                        "rect": rect, "flow": None})
    return out


def gap_crossings(gaps, edges):
    out = []
    if not gaps or not edges:
        return out
    lines = [LineString(ed["pts"]) for ed in edges]
    tree = STRtree(lines)
    for gp in gaps:
        gl = LineString(gp["pts"])
        for i in tree.query(gl, predicate="intersects"):
            g = lines[int(i)]
            ip = g.intersection(gl)
            if ip.is_empty:
                continue
            pt = ip if ip.geom_type == "Point" else ip.centroid
            w = float(edges[int(i)]["w"])
            sm = g.project(pt)
            pa, pb = g.interpolate(max(0.0, sm - 1.0)), g.interpolate(min(g.length, sm + 1.0))
            tx, tz = pb.x - pa.x, pb.y - pa.y
            tl = math.hypot(tx, tz)
            if tl < 1e-6:
                continue
            gs = gl.project(pt)
            ga, gb = gl.interpolate(max(0.0, gs - 1.0)), gl.interpolate(min(gl.length, gs + 1.0))
            fx, fz = gb.x - ga.x, gb.y - ga.y
            fl = math.hypot(fx, fz)
            rect = span_rect(g, sm, sm, w)
            if rect is None:
                continue
            out.append({"ed": int(i), "s0": sm, "s1": sm, "mid": (pt.x, pt.y), "tan": (tx / tl, tz / tl), "kind": "culvert",
                        "rect": rect, "flow": (fx / fl, fz / fl) if fl > 1e-6 else None})
    return out


def push_rivers(rivers, edges, urban_u, exempt):
    lines, ew, esw = edge_arrays(edges, urban_u)
    if not lines:
        return 0
    clear = ew * 0.5 + esw + BANK
    tree = STRtree(lines)
    larr = np.array(lines, dtype=object)
    ex = exempt if exempt is not None and not exempt.is_empty else None
    if ex is not None:
        shapely.prepare(ex)
    moved = 0
    for pc in rivers:
        w = float(pc["w"])
        extra = w * 0.5 + SURF_GROW
        pts = np.array(pc["pts"], dtype=float)
        if len(pts) < 3:
            continue
        reach = float(clear.max()) + extra + 1.0
        cand = tree.query(LineString(pts).buffer(reach))
        if len(cand) == 0:
            continue
        ll = larr[cand]
        lc = clear[cand]
        lt = STRtree(list(ll))
        changed = False
        for _ in range(5):
            P = shapely.points(pts[:, 0], pts[:, 1])
            ii, gi = lt.query_nearest(P, max_distance=reach, all_matches=False)
            if len(ii) == 0:
                break
            d = shapely.distance(P[ii], ll[gi])
            need = lc[gi] + extra
            sel = d < need - 0.05
            if ex is not None and sel.any():
                sel &= ~shapely.contains_xy(ex, pts[ii, 0], pts[ii, 1])
            if not sel.any():
                break
            ii, gi, d, need = ii[sel], gi[sel], d[sel], need[sel]
            for k in range(len(ii)):
                ln = ll[gi[k]]
                q = ln.interpolate(ln.project(Point(pts[ii[k]])))
                vx, vz = pts[ii[k], 0] - q.x, pts[ii[k], 1] - q.y
                vl = math.hypot(vx, vz)
                if vl < 1e-3:
                    a = ln.interpolate(max(0.0, ln.project(q) - 1.0))
                    b = ln.interpolate(min(ln.length, ln.project(q) + 1.0))
                    tx, tz = b.x - a.x, b.y - a.y
                    tl = math.hypot(tx, tz) or 1.0
                    vx, vz, vl = -tz / tl, tx / tl, 1.0
                gain = (need[k] - d[k]) * 0.9
                pts[ii[k], 0] += vx / vl * gain
                pts[ii[k], 1] += vz / vl * gain
            pts = gauss_xy(pts, max(2.5, w), 2.0)
            changed = True
        if changed:
            pc["pts"] = pts
            moved += 1
    return moved


def walk_cuts(real, walks, protect=None):
    if not walks or real.is_empty:
        return Polygon()
    lines = [LineString(wk["pts"]) for wk in walks]
    tree = STRtree(lines)
    zone = real.buffer(SURF_GROW + 1.0, quad_segs=2)
    shapely.prepare(real)
    cuts, keeps = [], []
    for i in tree.query(zone, predicate="intersects"):
        ln = lines[int(i)]
        w = float(walks[int(i)]["w"])
        inter = ln.intersection(zone)
        parts = [inter] if inter.geom_type == "LineString" else [q for q in getattr(inter, "geoms", []) if q.geom_type == "LineString"]
        wat = ln.intersection(real)
        wl = wat.length if not wat.is_empty else 0.0
        for seg in parts:
            if seg.length < 0.3:
                continue
            s0 = ln.project(Point(seg.coords[0]))
            s1 = ln.project(Point(seg.coords[-1]))
            if s0 > s1:
                s0, s1 = s1, s0
            sm = 0.5 * (s0 + s1)
            span = seg.length
            pa, pb = ln.interpolate(max(0.0, sm - 1.0)), ln.interpolate(min(ln.length, sm + 1.0))
            tx, tz = pb.x - pa.x, pb.y - pa.y
            tl = math.hypot(tx, tz)
            crossing = False
            if tl > 1e-6 and wl > 0.0 and span <= 28.0 and s0 > 0.5 and s1 < ln.length - 0.5:
                m = ln.interpolate(sm)
                crossing = lat_both(real, (m.x, m.y), (tx / tl, tz / tl), w, 4.0)
            sub = substring(ln, max(0.0, s0 - 3.0), min(ln.length, s1 + 3.0))
            if sub.geom_type != "LineString":
                continue
            if crossing:
                keeps.append(sub.buffer(w * 0.5 + 3.0, quad_segs=2))
            else:
                dike = span > 8.0 and wl > 0.0
                cuts.append(sub.buffer(w * 0.5 + (1.5 if dike else 1.0) + SURF_GROW, quad_segs=3))
    if not cuts:
        return Polygon()
    cut = unary_union(cuts)
    if keeps:
        cut = cut.difference(unary_union(keeps))
    if protect is not None and not protect.is_empty:
        cut = cut.difference(protect)
    return cut


def drop_thin(real, protect):
    keep = []
    for q in as_polys(real):
        if protect is not None and q.intersects(protect):
            if q.area >= 4.0:
                keep.append(q)
            continue
        if q.area < MIN_AREA or 2.0 * q.area / max(q.length, 1e-6) < MIN_THICK:
            continue
        keep.append(q)
    return unary_union(keep) if keep else Polygon()


def classify_water(tags, real_area):
    sub = tags.get("water", "")
    if sub in ("river", "riverbank") or tags.get("waterway") == "riverbank":
        return "river"
    if sub == "canal":
        return "canal"
    if sub in ("stream", "ditch", "drain"):
        return "stream"
    if tags.get("landuse") == "reservoir" or sub == "reservoir":
        return "reservoir"
    if tags.get("landuse") == "basin" or sub in ("basin", "lock"):
        return "basin"
    if sub == "wastewater":
        return "wastewater"
    if sub == "oxbow":
        return "oxbow"
    if sub == "lake":
        return "lake"
    if sub == "pond":
        return "pond"
    return "pond" if real_area < 8000.0 else "lake"


def collect_gaps(lines, mapper, play8, town_open=None):
    out = []
    warp = mapper.warp
    for l in lines:
        t = l["tags"]
        if not is_covered(t) or is_open_name(l) or (town_open is not None and town_open(l)):
            continue
        g = LINE_GROUP.get(l["kind"])
        if g is None or len(l["pts"]) < 2:
            continue
        real = np.array([to_real(la, lo) for la, lo in l["pts"]], dtype=float)
        if float(np.hypot(*np.diff(real, axis=0).T).sum()) * BASE > 90.0:
            continue
        xy = warp.apply(real)
        if not shapely.contains_xy(play8, xy[:, 0], xy[:, 1]).any():
            continue
        sc = warp.local_scale(float(real[0, 0]), float(real[0, 1]))
        rw = parse_width(t.get("width")) or REAL_W[g]
        out.append({"kind": g, "pts": xy, "w": float(max(MIN_W[g], rw * min(1.0, max(0.3, sc * 2.5))))})
    return out


def build_land(land, path, mapper, play, edges=None, walks=None, towns=None):
    t0 = time.time()
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    warp = mapper.warp
    play4 = play.buffer(4)
    play8 = play.buffer(8)
    play60 = play.buffer(60)
    shapely.prepare(play8)
    shapely.prepare(play60)
    rivers = []
    def town_open(l):
        if not towns or l["tags"].get("waterway") not in ("river", "stream") or len(l["pts"]) < 2:
            return False
        real = np.array([to_real(la, lo) for la, lo in l["pts"]], dtype=float)
        if float(np.hypot(*np.diff(real, axis=0).T).sum()) > OPEN_COVER_MAX:
            return False
        xy = warp.apply(real)
        return bool(in_town(towns, xy[:, 0], xy[:, 1]).all())

    for group, pts, rws, name in chain_lines(data["lines"], town_open):
        for pc in warp_chain(group, pts, rws, name, mapper, play8):
            rivers.append(smooth_river(pc))
    gaps = collect_gaps(data["lines"], mapper, play8, town_open)
    rivers, gaps, town_dropped = town_tidy(rivers, gaps, towns or [])
    river_geoms = []
    for pc in rivers:
        river_geoms.extend(river_polys(pc))
    raw_lakes = []
    wet = {"open": [], "tree": [], "bog": []}
    for rec in data["areas"]:
        ring = [to_real(la, lo) for la, lo in rec["ring"]]
        holes = [[to_real(la, lo) for la, lo in h] for h in rec["holes"]]
        try:
            p = Polygon(ring, holes)
        except ValueError:
            continue
        if not p.is_valid:
            p = p.buffer(0)
        if p.is_empty:
            continue
        tags = rec["tags"]
        c = p.representative_point()
        sc = warp.local_scale(c.x, c.y)
        if rec["cls"] == "water":
            kind = classify_water(tags, p.area)
            tol = min(10.0, max(1.0, 0.3 / sc))
            for q in as_polys(p.simplify(tol)):
                g = mapper.geom(q, 30.0)
                if g.is_empty or not play60.intersects(g):
                    continue
                for gp in as_polys(g):
                    for gq in as_polys(gp.intersection(play4)):
                        raw_lakes.append((kind, gq))
        else:
            sub = tags.get("wetland", "none")
            cls = "tree" if sub in TREE_WETLAND else ("bog" if sub in BOG_WETLAND else "open")
            tol = min(25.0, max(4.0, 0.5 / sc))
            if p.area * BASE * BASE < 2.0 and tol > 4.0:
                continue
            g = mapper.geom(p.simplify(tol), 30.0)
            if not g.is_empty and play60.intersects(g):
                wet[cls].append(g)
    river_u = unary_union(river_geoms) if river_geoms else None
    lakes = shape_lakes(raw_lakes, river_u)
    pools = terminal_pools(rivers, gaps, lakes, play)
    lakes = lakes + pools
    pushed = 0
    if edges:
        urban_u = unary_union([land[k] for k in ("urban", "industrial", "commercial") if k in land and not land[k].is_empty])
        real0 = unary_union([g for _, g in lakes] + river_geoms) if (lakes or river_geoms) else Polygon()
        cross0 = find_crossings(real0, edges) + gap_crossings(gaps, edges) if not real0.is_empty else []
        exempt = unary_union([c["rect"] for c in cross0]) if cross0 else Polygon()
        pushed = push_rivers(rivers, edges, urban_u, exempt)
        river_geoms = []
        for pc in rivers:
            river_geoms.extend(river_polys(pc))
        el, ew, esw = edge_arrays(edges, urban_u)
        zone = unary_union([l.buffer(w_ * 0.5 + s_, cap_style="flat") for l, w_, s_ in zip(el, ew, esw)])
        bank_cut = zone.buffer(BANK + SURF_GROW, quad_segs=3).difference(exempt)
        nl = []
        for k, g in lakes:
            cut = g.difference(bank_cut)
            ga = g.area
            for q in as_polys(cut):
                if q.area < MIN_AREA:
                    continue
                if k in STILL_KINDS and q.area < ga * 0.97:
                    nl.extend((k, r) for r in round_cut(q))
                else:
                    nl.append((k, q))
        lakes = nl
    real = unary_union([g for _, g in lakes] + river_geoms) if (lakes or river_geoms) else Polygon()
    if walks and not real.is_empty:
        named = [g for pc in rivers if pc.get("open") for g in river_polys(pc)]
        wc = walk_cuts(real, walks, unary_union(named).buffer(SURF_GROW) if named else None)
        if not wc.is_empty:
            real = real.difference(wc)
            nl = []
            for k, g in lakes:
                for q in as_polys(g.difference(wc)):
                    if q.area >= MIN_AREA:
                        nl.append((k, q))
            lakes = nl
    prot = unary_union(river_geoms) if river_geoms else None
    real = drop_thin(real, prot).intersection(play4)
    shapely.prepare(real)
    kept = []
    for k, g in lakes:
        c = g.representative_point()
        if real.intersects(c):
            kept.append((k, g))
    lakes = kept
    for cls, key in (("open", "marsh"), ("tree", "wetland"), ("bog", "bog")):
        g = unary_union(wet[cls]) if wet[cls] else Polygon()
        land[key] = smooth_wet(g).intersection(play4)
    land["water"] = real
    land["_wat"] = {"rivers": rivers, "lakes": lakes, "gaps": gaps}
    km = {}
    for pc in rivers:
        km[pc["kind"]] = km.get(pc["kind"], 0.0) + LineString(pc["pts"]).length
    print("water: river pieces", len(rivers), {k: round(v / 1000.0, 1) for k, v in km.items()}, "game km",
          "lake polygons", len(lakes), "raw", len(raw_lakes), "pushed rivers", pushed, "town dropped", town_dropped, "pools", len(pools), "gaps", len(gaps), "area m2", round(real.area),
          "marsh m2", round(land["marsh"].area), "swamp m2", round(land["wetland"].area), "bog m2", round(land["bog"].area),
          round(time.time() - t0, 1), "s", flush=True)
    return land

def local_layer(host, base, subs, full, inner, cb):
    pieces = base.get(full)
    if not pieces:
        return []
    g = unary_union(pieces)
    for s in subs:
        sp = s.get(full)
        if sp:
            g = g.difference(unary_union(sp))
    if not inner:
        g = g.intersection(cb)
    return host.as_polys(g)


def deck_axis(poly):
    r = shapely.minimum_rotated_rectangle(poly)
    if r.geom_type != "Polygon":
        return None
    c = list(r.exterior.coords)[:4]
    s01 = math.dist(c[0], c[1])
    s12 = math.dist(c[1], c[2])
    if s01 >= s12:
        a = ((c[1][0] + c[2][0]) * 0.5, (c[1][1] + c[2][1]) * 0.5)
        b = ((c[3][0] + c[0][0]) * 0.5, (c[3][1] + c[0][1]) * 0.5)
        w = s12
    else:
        a = ((c[0][0] + c[1][0]) * 0.5, (c[0][1] + c[1][1]) * 0.5)
        b = ((c[2][0] + c[3][0]) * 0.5, (c[2][1] + c[3][1]) * 0.5)
        w = s01
    return a, b, w


def extend_axis(a, b, d):
    dx, dz = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(dx, dz)
    if ln < 1e-6:
        return a, b
    ux, uz = dx / ln, dz / ln
    return (a[0] - ux * d, a[1] - uz * d), (b[0] + ux * d, b[1] + uz * d)


def clip_axis(a, b, w, rpolys, rtree):
    g = LineString([a, b])
    if rtree is None or g.length < 0.5:
        return [(a, b)]
    for i in rtree.query(g.buffer(w), predicate="intersects"):
        g = g.difference(rpolys[i].buffer(max(w * 0.5 - 0.1, 0.1)))
    parts = getattr(g, "geoms", [g])
    return [(q.coords[0], q.coords[-1]) for q in parts if q.geom_type == "LineString" and q.length >= 1.0]


def railings(g, s0, s1, w, rtree):
    sub = substring(g, max(0.0, s0 - 1.5), min(g.length, s1 + 1.5))
    if sub.geom_type != "LineString" or sub.length < 1.0:
        return []
    co = list(sub.simplify(0.15).coords)
    hw = w * 0.5
    out = []
    for a, b in zip(co[:-1], co[1:]):
        ln = math.dist(a, b)
        if ln < 0.5:
            continue
        n = max(1, int(math.ceil(ln / 4.0)))
        dx, dz = (b[0] - a[0]) / ln, (b[1] - a[1]) / ln
        nx, nz = -dz, dx
        good = []
        for k in range(n):
            p0 = (a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n)
            p1 = (a[0] + (b[0] - a[0]) * (k + 1) / n, a[1] + (b[1] - a[1]) * (k + 1) / n)
            bad = False
            for sg in (1.0, -1.0):
                l2 = LineString([(p0[0] + nx * hw * sg, p0[1] + nz * hw * sg), (p1[0] + nx * hw * sg, p1[1] + nz * hw * sg)])
                if rtree is not None and len(rtree.query(l2, predicate="intersects")):
                    bad = True
                    break
            good.append(not bad)
        k = 0
        while k < n:
            if not good[k]:
                k += 1
                continue
            j = k
            while j + 1 < n and good[j + 1]:
                j += 1
            q0 = (a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n)
            q1 = (a[0] + (b[0] - a[0]) * (j + 1) / n, a[1] + (b[1] - a[1]) * (j + 1) / n)
            out.append([q0[0], q0[1], q1[0], q1[1], float(w), 0])
            k = j + 1
    return out


def rail_water_decks(real, rails, dropped):
    out = []
    if real.is_empty or not rails:
        return out
    wat = real.buffer(0.5, quad_segs=2)
    shapely.prepare(wat)
    for g in rails:
        for ln in getattr(g, "geoms", [g]):
            if ln.geom_type != "LineString" or ln.length < 3.0 or not wat.intersects(ln):
                continue
            inter = ln.intersection(wat)
            for seg in getattr(inter, "geoms", [inter]):
                if seg.geom_type != "LineString" or seg.length < 1.5 or seg.length > 70.0:
                    continue
                s0 = ln.project(Point(seg.coords[0]))
                s1 = ln.project(Point(seg.coords[-1]))
                if s0 > s1:
                    s0, s1 = s1, s0
                sub = substring(ln, max(0.0, s0 - 3.0), min(ln.length, s1 + 3.0))
                if sub.geom_type == "LineString" and sub.length > 2.0:
                    deck = sub.buffer(2.1, cap_style="flat")
                    axis = deck_axis(deck)
                    if sub.length >= 8.0 and axis is not None and math.dist(axis[0], axis[1]) >= 8.0:
                        out.append(deck)
                    else:
                        dropped["short rail"] += 1
    return out


def culvert_lines(x, z, yaw, w):
    c, s = math.cos(yaw), math.sin(yaw)
    h = w * 0.5
    out = [LineString([(x - h * c, z + h * s), (x + h * c, z - h * s)])]
    for k in (0.15 - h, h - 0.15):
        out.append(LineString([(x + k * c, z - k * s), (x + k * c + 1.1 * s, z - k * s + 1.1 * c)]))
    return out


def clip_culvert(p, rpolys, rtree):
    x, z, yaw, kind, w0 = p[:5]
    w = min(max(w0, 1.2), 12.0)

    def over(x, z, w):
        m = 0.0
        for q in culvert_lines(x, z, yaw, w):
            for i in rtree.query(q, predicate="intersects"):
                m = max(m, q.intersection(rpolys[i]).length)
        return m

    if rtree is None or over(x, z, w) <= 0.2:
        return p
    c, s = math.cos(yaw), math.sin(yaw)
    best = None
    for out in (0.0, 0.25, 0.5, 0.75):
        for a in range(int((w - 1.5) / 0.3) + 1):
            for b in range(int((w - 1.5) / 0.3) + 1 - a):
                nw = w - 0.3 * (a + b)
                score = nw - out
                if best is not None and score <= best[0]:
                    break
                k = 0.15 * (a - b)
                nx, nz = x + k * c + out * s, z - k * s + out * c
                if over(nx, nz, nw) <= 0.05:
                    best = (score, nx, nz, nw)
                    break
    if best is None:
        return None
    return [best[1], best[2], yaw, kind, round(best[3], 2)] + list(p[5:])


def culvert_props(cross, vis, zone_road, rv_tree, rv_lines, rv_dir, rv_w, rivers=(), piped=None):
    props = []
    seen = []
    if vis.is_empty:
        return props
    shapely.prepare(vis)
    for c in cross:
        if c["kind"] != "culvert":
            continue
        mx, mz = c["mid"]
        tx, tz = c["tan"]
        fl = c["flow"]
        if fl is None and rv_tree is not None:
            hit = rv_tree.query_nearest(Point(mx, mz), max_distance=8.0, all_matches=False)
            if hit.size:
                d = rv_dir[int(hit[0])]
                nn = math.hypot(d[0], d[1])
                if nn > 1e-6:
                    fl = (d[0] / nn, d[1] / nn)
        if fl is None:
            fl = (-tz, tx)
        if abs(fl[0] * tx + fl[1] * tz) > 0.9:
            fl = (-tz, tx)
        for sgn in (1.0, -1.0):
            ux, uz = fl[0] * sgn, fl[1] * sgn
            t_prev, t_hit = 0.0, None
            t = 0.4
            while t <= 40.0:
                if vis.contains(Point(mx + ux * t, mz + uz * t)):
                    t_hit = t
                    break
                t_prev = t
                t += 0.4
            if t_hit is None:
                continue
            lo, hi = t_prev, t_hit
            for _ in range(5):
                mid = 0.5 * (lo + hi)
                if vis.contains(Point(mx + ux * mid, mz + uz * mid)):
                    hi = mid
                else:
                    lo = mid
            ex, ez = mx + ux * hi, mz + uz * hi
            if zone_road.distance(Point(ex, ez)) > 6.0:
                continue
            if any(math.hypot(ex - sx, ez - sz) < 2.5 for sx, sz in seen):
                continue
            cx, cz = ex + ux * 0.7, ez + uz * 0.7
            nx, nz = -uz, ux
            seg = LineString([(cx - nx * 10.0, cz - nz * 10.0), (cx + nx * 10.0, cz + nz * 10.0)])
            inter = seg.intersection(vis)
            parts = [inter] if inter.geom_type == "LineString" else [q for q in getattr(inter, "geoms", []) if q.geom_type == "LineString"]
            if not parts:
                continue
            best = min(parts, key=lambda q: q.distance(Point(cx, cz)))
            if best.distance(Point(cx, cz)) > 0.6:
                continue
            width = min(14.0, max(1.5, best.length + 1.0))
            xx, xz = tx, tz
            zx, zz = -xz, xx
            if zx * ux + zz * uz < 0:
                xx, xz = -xx, -xz
            yaw = math.atan2(-xz, xx)
            seen.append((ex, ez))
            props.append([ex, ez, yaw, CULVERT_PROP, width])
    for pc in rivers:
        pts = np.asarray(pc["pts"], dtype=float)
        if len(pts) < 4:
            continue
        r, _ = resample_xy(pts, 1.0)
        ins = shapely.contains_xy(vis, r[:, 0], r[:, 1])
        n = len(r)
        for i in range(n - 1):
            if not (ins[i] and not ins[i + 1]):
                continue
            j = i + 1
            while j < n and not ins[j]:
                j += 1
            if j - (i + 1) < 3 and j >= n:
                continue
            a = r[i]
            b = r[i + 1]
            lo, hi = 0.0, 1.0
            for _ in range(5):
                m = 0.5 * (lo + hi)
                if vis.contains(Point(a[0] + (b[0] - a[0]) * m, a[1] + (b[1] - a[1]) * m)):
                    lo = m
                else:
                    hi = m
            ex, ez = a[0] + (b[0] - a[0]) * lo, a[1] + (b[1] - a[1]) * lo
            ux, uz = b[0] - a[0], b[1] - a[1]
            ul = math.hypot(ux, uz)
            if ul < 1e-6 or any(math.hypot(ex - sx, ez - sz) < 2.5 for sx, sz in seen):
                continue
            ep = Point(ex, ez)
            if zone_road.distance(ep) > 6.0 and (piped is None or piped.distance(ep) > POOL_GAP):
                continue
            ux, uz = ux / ul, uz / ul
            cx, cz = ex - ux * 0.7, ez - uz * 0.7
            seg = LineString([(cx + uz * 10.0, cz - ux * 10.0), (cx - uz * 10.0, cz + ux * 10.0)])
            inter = seg.intersection(vis)
            parts = [inter] if inter.geom_type == "LineString" else [q for q in getattr(inter, "geoms", []) if q.geom_type == "LineString"]
            if not parts:
                continue
            best = min(parts, key=lambda q: q.distance(Point(cx, cz)))
            if best.distance(Point(cx, cz)) > 0.6:
                continue
            seen.append((ex, ez))
            props.append([ex, ez, math.atan2(-ux, -uz), CULVERT_PROP, min(14.0, max(1.5, best.length + 1.0))])
        for i in range(1, n):
            if not (ins[i] and not ins[i - 1]):
                continue
            j = i - 1
            while j >= 0 and not ins[j]:
                j -= 1
            if (i - 1) - j < 3 and j < 0:
                continue
            a = r[i]
            b = r[i - 1]
            lo, hi = 0.0, 1.0
            for _ in range(5):
                m = 0.5 * (lo + hi)
                if vis.contains(Point(a[0] + (b[0] - a[0]) * m, a[1] + (b[1] - a[1]) * m)):
                    lo = m
                else:
                    hi = m
            ex, ez = a[0] + (b[0] - a[0]) * lo, a[1] + (b[1] - a[1]) * lo
            ux, uz = b[0] - a[0], b[1] - a[1]
            ul = math.hypot(ux, uz)
            if ul < 1e-6 or any(math.hypot(ex - sx, ez - sz) < 2.5 for sx, sz in seen):
                continue
            ep = Point(ex, ez)
            if zone_road.distance(ep) > 6.0 and (piped is None or piped.distance(ep) > POOL_GAP):
                continue
            ux, uz = ux / ul, uz / ul
            cx, cz = ex - ux * 0.7, ez - uz * 0.7
            seg = LineString([(cx + uz * 10.0, cz - ux * 10.0), (cx - uz * 10.0, cz + ux * 10.0)])
            inter = seg.intersection(vis)
            parts = [inter] if inter.geom_type == "LineString" else [q for q in getattr(inter, "geoms", []) if q.geom_type == "LineString"]
            if not parts:
                continue
            best = min(parts, key=lambda q: q.distance(Point(cx, cz)))
            if best.distance(Point(cx, cz)) > 0.6:
                continue
            seen.append((ex, ez))
            props.append([ex, ez, math.atan2(-ux, -uz), CULVERT_PROP, min(14.0, max(1.5, best.length + 1.0))])
    return props
def coast_noise(x, z, ph):
    return (0.5 * np.sin(x * 0.43 + z * 0.31 + ph[0]) + 0.32 * np.sin(-x * 0.27 + z * 0.71 + ph[1])
            + 0.26 * np.sin(x * 1.31 - z * 0.89 + ph[2]) + 0.18 * np.sin(x * 0.67 + z * 2.1 + ph[3])) / 1.26


def wobble_geom(g, protect, seed, a_narrow, a_wide, out_scale=1.0):
    if g.is_empty:
        return g
    rng = np.random.default_rng(seed)
    ph = rng.uniform(0.0, 2.0 * math.pi, 4)
    wide = g.buffer(-2.2, quad_segs=2).buffer(3.0, quad_segs=2)
    shapely.prepare(wide)
    guard = protect.buffer(1.8, quad_segs=2) if protect is not None and not protect.is_empty else None
    if guard is not None:
        shapely.prepare(guard)
    out = []
    for p in as_polys(g):
        p = orient(p, 1.0)
        rings = []
        for ring in [p.exterior] + list(p.interiors):
            a = np.array(shapely.segmentize(LineString(ring.coords), 1.3).coords)[:-1]
            if len(a) < 4:
                rings.append(a)
                continue
            t = np.roll(a, -1, axis=0) - np.roll(a, 1, axis=0)
            tl = np.maximum(np.hypot(t[:, 0], t[:, 1]), 1e-9)
            nrm = np.stack([t[:, 1], -t[:, 0]], 1) / tl[:, None]
            amp = np.where(shapely.contains_xy(wide, a[:, 0], a[:, 1]), a_wide, a_narrow)
            d = amp * coast_noise(a[:, 0], a[:, 1], ph)
            d = np.where(d > 0.0, d * out_scale, d)
            if guard is not None:
                d = np.where(shapely.contains_xy(guard, a[:, 0], a[:, 1]), 0.0, d)
            rings.append(a + nrm * d[:, None])
        try:
            q = Polygon(rings[0], rings[1:])
        except ValueError:
            out.append(p)
            continue
        if not q.is_valid:
            q = q.buffer(0)
        out.extend(as_polys(q))
    return unary_union(out) if out else Polygon()


def shore_points(host, geom, rng, cov_at, step_lo, step_hi):
    xs, zs, nx, nz = [], [], [], []
    for p in host.as_polys(geom):
        p = orient(p, 1.0)
        for ring in [p.exterior] + list(p.interiors):
            L = ring.length
            if L < 6.0:
                continue
            ss = []
            s = float(rng.uniform(0, 30))
            run_end = 0.0
            on = False
            while s < L:
                if s >= run_end:
                    pt = ring.interpolate(s)
                    on = rng.random() < cov_at(pt.x, pt.y)
                    run_end = s + float(rng.uniform(15, 50))
                if on:
                    ss.append(s)
                    s += float(rng.uniform(step_lo, step_hi))
                else:
                    s = run_end
            if not ss:
                continue
            ss = np.array(ss)
            a = shapely.get_coordinates(shapely.line_interpolate_point(ring, ss))
            b = shapely.get_coordinates(shapely.line_interpolate_point(ring, np.minimum(ss + 0.6, L)))
            d = b - a
            ln = np.maximum(np.hypot(d[:, 0], d[:, 1]), 1e-6)
            xs.append(a[:, 0])
            zs.append(a[:, 1])
            nx.append(d[:, 1] / ln)
            nz.append(-d[:, 0] / ln)
    if not xs:
        return np.zeros(0), np.zeros(0), np.zeros(0), np.zeros(0)
    return np.concatenate(xs), np.concatenate(zs), np.concatenate(nx), np.concatenate(nz)


def finish(host, land, roads_union, sidewalks, bfoot, urban, edges, decks, islands_g, play, centers, out_dir, seed,
           extra_layers, chunk_hooks, rails=None):
    t0 = time.time()
    CHUNK = host.CHUNK
    r2 = host.r2
    wat = land["_wat"]
    real = land["water"]
    rng = np.random.default_rng(seed + 31)
    deck_polys = [q for d in decks for q in as_polys(d)]
    dropped = {"short road": 0, "roundabout": 0, "short rail": 0}
    rail_decks = rail_water_decks(real, rails, dropped)
    deck_polys += [q for d in rail_decks for q in as_polys(d)]
    deck_u = unary_union(deck_polys) if deck_polys else Polygon()
    print("water finish: decks", len(deck_polys), "rail decks", len(rail_decks), flush=True)

    marsh_all = unary_union([land["marsh"], land["bog"]])
    marsh_all = marsh_all.difference(real).difference(urban).intersection(play)
    marsh_open = land["marsh"].difference(real).difference(urban).intersection(play)
    land["bog"] = land["bog"].difference(real).difference(urban)
    if not marsh_all.is_empty:
        for k in ("field", "grass", "forest", "wetland"):
            if land[k].intersects(marsh_all):
                land[k] = land[k].difference(marsh_all)
    print("marsh m2", round(marsh_all.area), "open", round(marsh_open.area), "bog", round(land["bog"].area), flush=True)

    cross = find_crossings(real, edges, dropped) + gap_crossings(wat.get("gaps", []), edges)
    print("bridges dropped", dropped, flush=True)
    road_side = sidewalks.intersection(roads_union.buffer(SW + 0.3, quad_segs=2)).difference(deck_u.buffer(0.5, quad_segs=2))
    zone_road = unary_union([roads_union, road_side])
    open_g = unary_union([c["rect"] for c in cross]) if cross else Polygon()
    cuts = [roads_union, zone_road.buffer(BANK, quad_segs=3).difference(open_g), road_side.buffer(0.3, quad_segs=2), deck_u,
            islands_g.buffer(0.3, quad_segs=2)]
    for c in cross:
        if c["kind"] == "culvert":
            cuts.append(zone_road.intersection(c["rect"]).buffer(CULV_END, quad_segs=4))
    vis = real.buffer(SURF_GROW, quad_segs=3).difference(unary_union(cuts))
    vis = vis.buffer(-OPEN_R, quad_segs=4).buffer(OPEN_R, quad_segs=4).intersection(play)
    vis = drop_thin(vis, None)
    cuts_u = unary_union(cuts)
    vis = wobble_geom(vis, cuts_u, seed + 5, WOBBLE_AMP, WOBBLE_WIDE, 0.35).difference(cuts_u).intersection(play)
    vis = drop_thin(vis, None)
    shore_out = wobble_geom(vis.buffer(1.05, quad_segs=3), cuts_u, seed + 7, 0.7, 0.7)
    shore_raw = shore_out.union(vis.buffer(0.3, quad_segs=2)).difference(vis.buffer(-SHORE_IN, quad_segs=3)).intersection(play)
    ov_road = roads_union.intersection(real.buffer(SURF_GROW, quad_segs=2)).difference(open_g.buffer(2.0, quad_segs=2) if not open_g.is_empty else Polygon())
    ov_parts = [q for q in as_polys(ov_road) if q.area > 2.0]
    print("water finish: road over water without crossing", len(ov_parts), "m2", round(sum(q.area for q in ov_parts)),
          [(round(q.centroid.x), round(q.centroid.y)) for q in ov_parts[:10]], flush=True)
    print("water finish: crossings bridge", sum(1 for c in cross if c["kind"] == "bridge"), "culvert",
          sum(1 for c in cross if c["kind"] == "culvert"), "visible m2", round(vis.area), flush=True)
    roads_c = host.as_index(roads_union)
    side_c = host.as_index(sidewalks)
    bf_c = host.as_index(bfoot)
    deck_c = host.Clip(deck_u) if not deck_u.is_empty else host.Clip(Polygon())
    isl_c = host.Clip(islands_g) if not islands_g.is_empty else host.Clip(Polygon())
    surf_c = host.Clip(vis)
    shore_c = host.Clip(shore_raw)

    def mud_cov(x, z):
        for gx, gz, rg, kind in centers:
            if math.hypot(x - gx, z - gz) < rg * 1.1:
                return 0.08
        return 0.35

    mud_rng = np.random.default_rng(seed + 41)
    mxs, mzs, mnx, mnz = shore_points(host, vis, mud_rng, mud_cov, 8.0, 20.0)
    blobs = []
    for x, z, ax, az in zip(mxs.tolist(), mzs.tolist(), mnx.tolist(), mnz.tolist()):
        off = float(mud_rng.uniform(0.2, 1.1))
        rx = float(mud_rng.uniform(1.3, 3.0))
        blobs.append(blob_poly(x + ax * off, z + az * off, rx, rx * float(mud_rng.uniform(0.5, 0.85)),
                               float(mud_rng.uniform(0.0, math.pi)), int(mud_rng.integers(1, 2 ** 31 - 1))))
    mud = unary_union(blobs) if blobs else Polygon()
    if not mud.is_empty:
        mud = mud.difference(vis.buffer(0.2, quad_segs=2)).difference(roads_union.buffer(0.6, quad_segs=2))
        mud = mud.difference(road_side.buffer(0.4, quad_segs=2)).difference(deck_u.buffer(0.6, quad_segs=2))
        mud = mud.difference(urban).intersection(play)
        if not mud.is_empty:
            marsh_all = unary_union([marsh_all, mud])
    print("water finish: mud patches", len(blobs), "m2", round(mud.area), flush=True)
    marsh_c = host.Clip(marsh_all)

    rshr = roads_union.buffer(-0.2, quad_segs=2)
    rpolys = as_polys(rshr)
    rtree = STRtree(rpolys) if rpolys else None
    bridges = []
    for c in cross:
        if c["kind"] == "bridge":
            bridges.extend(railings(LineString(edges[c["ed"]]["pts"]), c["s0"], c["s1"], float(edges[c["ed"]]["w"]), rtree))
    deck_out = []
    for q in deck_polys:
        if q.area < 1.0:
            continue
        ax = deck_axis(q)
        if ax is None or ax[2] < 0.3:
            continue
        a, b, w = ax
        deck_out.append([a[0], a[1], b[0], b[1], w])
        ea, eb = extend_axis(a, b, 2.0)
        for qa, qb in clip_axis(ea, eb, w, rpolys, rtree):
            bridges.append([qa[0], qa[1], qb[0], qb[1], w, 1])

    rv_lines, rv_dir, rv_speed, rv_w, rv_kind = [], [], [], [], []
    for pc in wat["rivers"]:
        pts, ws = pc["pts"], pc["ws"]
        for i in range(len(pts) - 1):
            d = pts[i + 1] - pts[i]
            ln = float(np.hypot(d[0], d[1]))
            if ln < 1e-6:
                continue
            w = float(ws[i:i + 2].mean())
            k = pc["kind"]
            if k == "river":
                v = min(1.2, max(0.6, 0.6 + (w - 5.0) * 0.08))
            elif k == "stream":
                v = min(0.8, max(0.4, 0.4 + (w - 1.6) * 0.25))
            else:
                v = 0.2
            rv_lines.append(LineString([pts[i], pts[i + 1]]))
            rv_dir.append((d[0] / ln * v, d[1] / ln * v))
            rv_speed.append(v)
            rv_w.append(w)
            rv_kind.append(k)
    rv_tree = STRtree(rv_lines) if rv_lines else None
    rv_dir = np.array(rv_dir) if rv_dir else np.zeros((0, 2))
    rv_w = np.array(rv_w)
    rv_reach = np.array([max(w * 0.5 + 3.0, 12.0) if k in ("river", "canal") else w * 0.5 + 3.0 for w, k in zip(rv_w, rv_kind)])
    narrow = np.array([k in ("stream", "ditch") for k in rv_kind], dtype=bool)
    gap_geoms = [LineString(g["pts"]) for g in wat.get("gaps", [])]
    piped = unary_union(gap_geoms) if gap_geoms else None
    culv = culvert_props(cross, vis, zone_road, rv_tree, rv_lines, rv_dir, rv_w, wat["rivers"], piped)
    culv = [q for q in (clip_culvert(p, rpolys, rtree) for p in culv) if q is not None]
    bridges, culv = tidy(bridges, culv)
    culv_b = {}
    for p in culv:
        culv_b.setdefault((int(math.floor(p[0] / CHUNK)), int(math.floor(p[1] / CHUNK))), []).append(p)
    print("culverts", len(culv), "bridges road", len(bridges), flush=True)
    def cov_at(x, z):
        for gx, gz, rg, kind in centers:
            if math.hypot(x - gx, z - gz) < rg * 1.1:
                return 0.12
        return 0.4

    props = []
    blk = [host.Near(roads_c, 2.0), host.Near(side_c, 1.2), host.Near(host.as_index(bfoot), 1.0)]
    if not deck_u.is_empty:
        blk.append(host.Near(deck_c, 2.0))

    def blocked(xs, zs):
        bad = np.zeros(len(xs), dtype=bool)
        for b in blk:
            bad |= b.contains_xy(xs, zs)
        return bad

    xs, zs, nx, nz = shore_points(host, real, rng, cov_at, 3.0, 8.0)
    if len(xs):
        off = rng.uniform(-0.2, 1.0, len(xs))
        px, pz = xs + nx * off, zs + nz * off
        ok = ~blocked(px, pz)
        if rv_tree is not None:
            hit = rv_tree.query_nearest(shapely.points(px, pz), max_distance=4.0, all_matches=False)
            if hit.shape[1]:
                nar = np.zeros(len(px), dtype=bool)
                nar[hit[0]] = narrow[hit[1]]
                ok &= ~(nar & (rng.random(len(px)) < 0.75))
        cat = rng.random(len(px)) < 0.25
        for x, z, c_, s in zip(px[ok].tolist(), pz[ok].tolist(), cat[ok].tolist(), rng.uniform(0.8, 1.5, int(ok.sum())).tolist()):
            props.append([x, z, float(rng.uniform(-math.pi, math.pi)), 2 if c_ else 0, s])
    n_shore = len(props)

    if not marsh_all.is_empty:
        mx, mz, mnx, mnz = shore_points(host, marsh_all, rng, lambda x, z: 0.6, 4.0, 9.0)
        if len(mx):
            off = rng.uniform(-0.5, 0.8, len(mx))
            px, pz = mx + mnx * off, mz + mnz * off
            ok = ~blocked(px, pz) & ~host.as_index(real).contains_xy(px, pz)
            cat = rng.random(len(px)) < 0.4
            for x, z, c_, s in zip(px[ok].tolist(), pz[ok].tolist(), cat[ok].tolist(), rng.uniform(0.9, 1.7, int(ok.sum())).tolist()):
                props.append([x, z, float(rng.uniform(-math.pi, math.pi)), 2 if c_ else 0, s])
        minx, minz, maxx, maxz = marsh_all.bounds
        area = marsh_all.area
        n = int(min(6000, area / 90.0))
        if n > 0:
            cx = rng.uniform(minx, maxx, n * 4)
            cz = rng.uniform(minz, maxz, n * 4)
            inside = marsh_c.contains_xy(cx, cz)
            cx, cz = cx[inside][:n], cz[inside][:n]
            ok = ~blocked(cx, cz)
            cx, cz = cx[ok], cz[ok]
            cat = rng.random(len(cx)) < 0.55
            for x, z, c_, s in zip(cx.tolist(), cz.tolist(), cat.tolist(), rng.uniform(0.8, 1.6, len(cx)).tolist()):
                props.append([x, z, float(rng.uniform(-math.pi, math.pi)), 2 if c_ else 0, s])
    n_marsh = len(props) - n_shore

    n_stone = 0
    sxs, szs, snx, snz = shore_points(host, vis, np.random.default_rng(seed + 43), lambda x, z: 0.3, 4.0, 14.0)
    if len(sxs):
        srng = np.random.default_rng(seed + 47)
        soff = srng.uniform(-0.3, 1.3, len(sxs))
        spx, spz = sxs + snx * soff, szs + snz * soff
        sok = ~blocked(spx, spz)
        for x, z in zip(spx[sok].tolist(), spz[sok].tolist()):
            for _ in range(int(srng.integers(1, 4))):
                props.append([x + float(srng.uniform(-0.6, 0.6)), z + float(srng.uniform(-0.6, 0.6)),
                              float(srng.uniform(-math.pi, math.pi)), STONE_PROP, float(srng.uniform(0.5, 1.3))])
                n_stone += 1

    n_lily = 0
    for kind, poly in wat["lakes"]:
        if kind not in STILL_KINDS or poly.area < GROW_POND:
            continue
        if rng.random() > 0.65:
            continue
        inner = poly.buffer(-1.2, quad_segs=2)
        if inner.is_empty:
            continue
        minx, minz, maxx, maxz = inner.bounds
        shapely.prepare(inner)
        clusters = int(min(10, 1 + poly.area / 80.0))
        for _ in range(clusters):
            cx = rng.uniform(minx, maxx, 8)
            cz = rng.uniform(minz, maxz, 8)
            sel = shapely.contains_xy(inner, cx, cz)
            if not sel.any():
                continue
            c0x, c0z = float(cx[sel][0]), float(cz[sel][0])
            for _k in range(int(rng.integers(3, 7))):
                x = c0x + float(rng.uniform(-1.4, 1.4))
                z = c0z + float(rng.uniform(-1.4, 1.4))
                if shapely.contains_xy(inner, x, z):
                    props.append([x, z, float(rng.uniform(-math.pi, math.pi)), 1, float(rng.uniform(0.5, 0.9))])
                    n_lily += 1
    print("wprops reed/cattail shore", n_shore, "marsh", n_marsh, "stones", n_stone, "lily", n_lily, flush=True)

    def bucket(items, xi, zi):
        out = {}
        for it in items:
            out.setdefault((int(math.floor(it[xi] / CHUNK)), int(math.floor(it[zi] / CHUNK))), []).append(it)
        return out

    prop_b = bucket(props, 0, 1)
    br_b = {}
    for b in bridges:
        mx_, mz_ = (b[0] + b[2]) * 0.5, (b[1] + b[3]) * 0.5
        br_b.setdefault((int(math.floor(mx_ / CHUNK)), int(math.floor(mz_ / CHUNK))), []).append(b)

    state = {"plaza": None}

    def hook(data, full, inner, cb):
        cx, cz = data["cx"], data["cz"]
        ox, oz = data["origin"]
        if state["plaza"] is None:
            pz_ = extra_layers.get("plaza")
            state["plaza"] = host.Clip(pz_) if pz_ is not None and not pz_.is_empty else False
        wsub = [roads_c, deck_c, isl_c]
        data["layers"]["water"] = host.triangulate(local_layer(host, surf_c, wsub, full, inner, cb), ox, oz)
        ssub = [roads_c, side_c, bf_c] + ([state["plaza"]] if state["plaza"] else [])
        data["layers"]["shore"] = host.triangulate(local_layer(host, shore_c, ssub, full, inner, cb), ox, oz)
        data["layers"]["marsh"] = host.triangulate(local_layer(host, marsh_c, ssub, full, inner, cb), ox, oz)
        flat = data["layers"]["water"]
        wflow = [0] * len(flat)
        if flat and rv_tree is not None:
            arr = np.array(flat, dtype=float).reshape(-1, 2)
            pts = shapely.points(arr[:, 0] + ox, arr[:, 1] + oz)
            hit = rv_tree.query_nearest(pts, max_distance=float(rv_reach.max()), all_matches=False, return_distance=True)
            idx, dist = hit[0], hit[1]
            if idx.shape[1]:
                pi, si = idx[0], idx[1]
                ok = dist <= rv_reach[si]
                pi, si = pi[ok], si[ok]
                for p_, s_ in zip(pi.tolist(), si.tolist()):
                    fx, fz = rv_dir[s_]
                    wflow[2 * p_] = round(float(fx), 2)
                    wflow[2 * p_ + 1] = round(float(fz), 2)
        data["wflow"] = wflow
        data["bridges"] = [[r2(b[0] - ox), r2(b[1] - oz), r2(b[2] - ox), r2(b[3] - oz), r2(b[4]), b[5]]
                           for b in br_b.get((cx, cz), [])]
        data["props"] = data.get("props", []) + [[r2(p[0] - ox), r2(p[1] - oz), r2(p[2]), p[3], r2(p[4])] for p in culv_b.get((cx, cz), [])]
        data["wprops"] = [[r2(p[0] - ox), r2(p[1] - oz), r2(p[2]), p[3], r2(p[4])] for p in prop_b.get((cx, cz), [])]

    chunk_hooks.append(hook)

    rivers_out = []
    for pc in wat["rivers"]:
        rivers_out.append({"kind": pc["kind"], "w": r2(pc["w"]), "pts": [[r2(x), r2(z)] for x, z in pc["pts"]],
                           "ws": [r2(v) for v in pc["ws"]], "name": pc["name"]})
    lakes_out = []
    for kind, poly in wat["lakes"]:
        lakes_out.append({"kind": kind, "ring": [[r2(x), r2(z)] for x, z in poly.exterior.coords],
                          "holes": [[[r2(x), r2(z)] for x, z in h.coords] for h in poly.interiors]})
    raw = json.dumps({"rivers": rivers_out, "lakes": lakes_out,
                      "decks": [[r2(v) for v in d] for d in deck_out]}, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    with open(os.path.join(out_dir, "water.json.gz"), "wb") as f:
        f.write(gzip.compress(raw, 9, mtime=0))
    print("water.json.gz", round(len(raw) / 1e6, 2), "MB raw", round(time.time() - t0, 1), "s", flush=True)
    return marsh_open
