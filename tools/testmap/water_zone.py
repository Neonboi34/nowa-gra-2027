import math
import random

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

NO_WATER = -1000.0
POND_C = (1230.0, 860.0)
POND_LEVEL = -0.30
STREAM_LEVEL = (-0.30, -0.50)
CANAL_LEVEL = -0.35
CANAL_Z = 720.0
CANAL_X = (150.0, 760.0)
CANAL_HALF = 5.0

STREAM_CTRL = [(1244, 876), (1272, 902), (1308, 921), (1344, 948), (1378, 982), (1400, 1014), (1405, 1050), (1405, 1100),
               (1405, 1160), (1405, 1220), (1404, 1270), (1402, 1310), (1399, 1350), (1384, 1388)]
INLET_CTRL = [(1214, 852), (1192, 836), (1170, 812), (1152, 782), (1142, 760)]

BRIDGES = [
    {"id": "avenue", "a": (1396.0, 1060.0), "b": (1414.0, 1060.0), "w": 8.0, "kind": 0},
    {"id": "foot", "a": (1397.0, 1160.0), "b": (1413.0, 1160.0), "w": 2.2, "kind": 1},
    {"id": "canal", "a": (480.0, 709.0), "b": (480.0, 731.0), "w": 8.0, "kind": 0},
]
CULVERT = {"z": 1300.0, "x": 1402.0, "half": 5.0, "span": 14.0}
CORRIDOR_PAD = 4.2
CHANNEL_D = 1.0
CHANNEL_S = 0.8
CHANNEL_MARGIN = 0.06
CHANNEL_OUTSIDE_COST = 3.0
CHANNEL_EDGE_REACH = 0.9
CUT_REACH = 4.5
FOOT_PATH = ((1362.0, 1160.0), (1452.0, 1160.0), 1.8)


def smooth_path(ctrl, step=2.0):
    pts = [ctrl[0]] + list(ctrl) + [ctrl[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        n = max(2, int(math.hypot(p2[0] - p1[0], p2[1] - p1[1]) / step))
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    out.append(tuple(map(float, ctrl[-1])))
    return out


def organic_pond():
    pts = []
    for k in range(96):
        a = k / 96.0 * math.tau
        r = 20.0 + 3.4 * math.sin(2 * a + 0.6) + 2.6 * math.sin(3 * a + 2.1) + 1.7 * math.sin(5 * a + 0.4) + 1.1 * math.sin(8 * a + 1.3)
        pts.append((POND_C[0] + math.cos(a) * r * 1.12, POND_C[1] + math.sin(a) * r * 0.9))
    return Polygon(pts)


def variable_buffer(path, widths):
    return unary_union([Point(p).buffer(w, 12) for p, w in zip(path, widths)] +
                       [LineString([path[i], path[i + 1]]).buffer(min(widths[i], widths[i + 1]), cap_style="flat") for i in range(len(path) - 1)])


def smooth_ring(ring, spacing=1.0, sigma=2.2):
    line = LineString(ring.coords)
    n = max(8, int(line.length / spacing))
    pts = np.array([line.interpolate(i * line.length / n).coords[0] for i in range(n)])
    half = int(math.ceil(sigma * 3.0 / (line.length / n)))
    k = np.exp(-0.5 * (np.arange(-half, half + 1) * (line.length / n) / sigma) ** 2)
    k /= k.sum()
    out = np.empty_like(pts)
    for d in range(2):
        padded = np.concatenate([pts[-half:, d], pts[:, d], pts[:half, d]])
        out[:, d] = np.convolve(padded, k, mode="valid")
    return [tuple(q) for q in out]


def smooth_geom(g):
    parts = []
    for poly in getattr(g, "geoms", [g]):
        if poly.is_empty or poly.geom_type != "Polygon":
            continue
        if poly.exterior.length < 12.0:
            parts.append(poly)
            continue
        holes = [smooth_ring(h) for h in poly.interiors if h.length >= 12.0]
        sm = Polygon(smooth_ring(poly.exterior), holes)
        if not sm.is_valid:
            sm = sm.buffer(0)
        parts.append(sm)
    return unary_union(parts)


class Water:
    def __init__(self):
        self.pond = organic_pond()
        ipath = smooth_path(INLET_CTRL)
        self.inlet_path = ipath
        iw = [2.7 - 0.7 * i / (len(ipath) - 1) for i in range(len(ipath))]
        self.inlet = variable_buffer(ipath, iw)
        self.pond_all = self.pond.union(self.inlet)
        spath = smooth_path(STREAM_CTRL)
        self.stream_path = spath
        rng = random.Random(31)
        phase = rng.uniform(0, 6)
        sw = []
        for i, p in enumerate(spath):
            s = i / (len(spath) - 1)
            sw.append(2.5 + 0.4 * math.sin(i * 0.11 + phase) + (0.0 if s < 0.9 else (s - 0.9) * 40.0))
        self.stream = variable_buffer(spath, sw)
        self.stream_line = LineString(spath)
        self.stream_len = self.stream_line.length
        self.canal = LineString([(CANAL_X[0], CANAL_Z), (CANAL_X[1], CANAL_Z)]).buffer(CANAL_HALF, cap_style="round")
        self.features = [
            {"name": "pond", "poly": self.pond, "D": 1.5, "S": 0.14, "BS": 0.1, "channel": False},
            {"name": "inlet", "poly": self.inlet, "D": CHANNEL_D, "S": CHANNEL_S, "BS": 0.22, "channel": True},
            {"name": "stream", "poly": self.stream, "D": CHANNEL_D, "S": CHANNEL_S, "BS": 0.22, "channel": True},
            {"name": "canal", "poly": self.canal, "D": 1.7, "S": 0.55, "BS": 0.5, "channel": False},
        ]
        cx, cz, half, span = CULVERT["x"], CULVERT["z"], CULVERT["half"], CULVERT["span"]
        self.culvert_gap = box(cx - 40.0, cz - half - 1.65, cx + 40.0, cz + half + 1.85)
        for f in self.features:
            f["bnd"] = f["poly"].boundary
            f["near"] = f["poly"].buffer(7.0)
            f["water"] = f["poly"].difference(self.culvert_gap) if f["channel"] else f["poly"]
        self.channels = unary_union([f["water"] for f in self.features if f["channel"]])
        self.analytic = unary_union([f["poly"] for f in self.features])
        self.capsules = []
        for b in BRIDGES:
            hw = b["w"] * 0.5
            self.capsules.append(LineString([b["a"], b["b"]]).buffer(hw + CORRIDOR_PAD))
        self.capsules.append(box(cx - span, cz - half + 0.5, cx + span, cz + half - 0.5))
        self.corridor = unary_union(self.capsules)
        self.deck_zone = unary_union([LineString([b["a"], b["b"]]).buffer(b["w"] * 0.5 + CUT_REACH) for b in BRIDGES])

    def level_at(self, feature, x, z):
        if feature["name"] in ("pond", "inlet"):
            return np.full_like(x, POND_LEVEL, dtype=float)
        if feature["name"] == "canal":
            return np.full_like(x, CANAL_LEVEL, dtype=float)
        loc = shapely.line_locate_point(self.stream_line, shapely.points(x, z)) / self.stream_len
        return STREAM_LEVEL[0] + (STREAM_LEVEL[1] - STREAM_LEVEL[0]) * np.clip(loc, 0.0, 1.0)

    def carve(self, x, z):
        pts = shapely.points(x, z)
        out = np.zeros_like(x, dtype=float)
        for f in self.features:
            near = shapely.contains_xy(f["near"], x, z)
            if not near.any():
                continue
            idx = np.nonzero(near)[0]
            px, pz, pp = x[idx], z[idx], pts[idx]
            inside = shapely.contains_xy(f["poly"], px, pz)
            d = shapely.distance(f["bnd"], pp)
            sd = np.where(inside, d, -d)
            lv = self.level_at(f, px, pz)
            bed = lv - f["D"] * np.tanh(np.maximum(sd - 0.2, 0.0) * f["S"] / f["D"])
            bank = lv + np.minimum(np.maximum(0.2 - sd, 0.0) * f["BS"], -lv)
            h = np.where(sd >= 0.2, bed, bank)
            out[idx] = np.minimum(out[idx], h)
        if self.corridor is not None:
            inside = shapely.contains_xy(self.corridor, x, z)
            out[inside] = 0.0
        return out

    def enforce(self, hgrid, ox, oz, cell, passes=8):
        h = hgrid.copy()
        rows, cols = h.shape
        nx = ox + np.arange(cols) * cell
        nz = oz + np.arange(rows) * cell
        gx, gz = np.meshgrid(nx, nz)
        fixed = shapely.contains_xy(self.corridor, gx.ravel(), gz.ravel()).reshape(rows, cols)
        cost = np.where(shapely.contains_xy(self.channels, gx.ravel(), gz.ravel()).reshape(rows, cols), 1.0, CHANNEL_OUTSIDE_COST)
        samples = []
        for f in self.features:
            if not f["channel"] or f["water"].is_empty:
                continue
            minx, minz, maxx, maxz = f["water"].bounds
            xs = np.arange(math.floor(minx), math.ceil(maxx), 0.5) + 0.25
            zs = np.arange(math.floor(minz), math.ceil(maxz), 0.5) + 0.25
            px, pz = np.meshgrid(xs, zs)
            px, pz = px.ravel(), pz.ravel()
            keep = shapely.contains_xy(f["water"], px, pz) & ~shapely.contains_xy(self.deck_zone, px, pz)
            px, pz = px[keep], pz[keep]
            samples.append((px, pz, self.level_at(f, px, pz) - CHANNEL_MARGIN))
        if not samples:
            return h
        px = np.concatenate([s[0] for s in samples])
        pz = np.concatenate([s[1] for s in samples])
        target = np.concatenate([s[2] for s in samples])
        fx = np.clip((px - ox) / cell, 0.0, cols - 1.0001)
        fz = np.clip((pz - oz) / cell, 0.0, rows - 1.0001)
        ix = fx.astype(int)
        iz = fz.astype(int)
        tx = fx - ix
        tz = fz - iz
        low = tx + tz <= 1.0
        vi = np.stack([np.where(low, ix, ix + 1), np.where(low, ix + 1, ix), np.where(low, ix, ix + 1)], 1)
        vj = np.stack([np.where(low, iz, iz + 1), np.where(low, iz, iz + 1), np.where(low, iz + 1, iz)], 1)
        w = np.stack([np.where(low, 1.0 - tx - tz, tx + tz - 1.0), np.where(low, tx, 1.0 - tz), np.where(low, tz, 1.0 - tx)], 1)
        free = ~fixed[vj, vi]
        wf = np.where(free, w / cost[vj, vi], 0.0)
        norm = (wf * w).sum(1)
        movable = (np.where(free, w, 0.0).sum(1) > 0.55)
        for _ in range(passes):
            cur = (h[vj, vi] * w).sum(1)
            viol = cur - target
            bad = (viol > 1e-4) & movable
            if not bad.any():
                break
            delta = np.zeros_like(h)
            step = np.where(bad, viol / np.maximum(norm, 1e-9), 0.0)[:, None] * wf
            np.minimum.at(delta, (vj[bad], vi[bad]), -step[bad])
            h += delta
        return h

    def level_raster_values(self, x, z):
        best = np.full_like(x, np.inf, dtype=float)
        lvl = np.full_like(x, NO_WATER, dtype=float)
        pts = shapely.points(x, z)
        for f in self.features:
            d = shapely.distance(f["poly"], pts)
            lv = self.level_at(f, x, z)
            take = d < best
            best = np.where(take, d, best)
            lvl = np.where(take, lv, lvl)
        return lvl

    def sample(self, hgrid, ox, oz, cell, x, z):
        h, w = hgrid.shape
        fx = np.clip((x - ox) / cell, 0.0, w - 1.0001)
        fz = np.clip((z - oz) / cell, 0.0, h - 1.0001)
        ix = fx.astype(int)
        iz = fz.astype(int)
        tx = fx - ix
        tz = fz - iz
        h00 = hgrid[iz, ix]
        h10 = hgrid[iz, ix + 1]
        h01 = hgrid[iz + 1, ix]
        h11 = hgrid[iz + 1, ix + 1]
        return np.where(tx + tz <= 1.0, h00 + (h10 - h00) * tx + (h01 - h00) * tz, h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz))

    def make_polygon(self, hgrid, ox, oz, cell):
        minx, minz, maxx, maxz = self.analytic.buffer(8.0).bounds
        step = 1.0
        xs = np.arange(math.floor(minx), math.ceil(maxx), step) + step * 0.5
        zs = np.arange(math.floor(minz), math.ceil(maxz), step) + step * 0.5
        gx, gz = np.meshgrid(xs, zs)
        gx, gz = gx.ravel(), gz.ravel()
        keep = shapely.contains_xy(self.analytic.buffer(7.0), gx, gz)
        gx, gz = gx[keep], gz[keep]
        hv = self.sample(hgrid, ox, oz, cell, gx, gz)
        pts = shapely.points(gx, gz)
        wet = np.zeros(len(gx), dtype=bool)
        wet_c = np.zeros(len(gx), dtype=bool)
        for f in self.features:
            near = shapely.contains_xy(f["near"], gx, gz)
            lv = self.level_at(f, gx, gz)
            hit = near & (hv < lv - 0.03)
            if f["channel"]:
                wet_c |= hit
            else:
                wet |= hit
        wet_c &= shapely.contains_xy(self.channels.buffer(CHANNEL_EDGE_REACH), gx, gz)
        squares = [box(x - 0.5, z - 0.5, x + 0.5, z + 0.5) for x, z in zip(gx[wet], gz[wet])]
        poly = unary_union(squares)
        poly = poly.buffer(0.9, join_style="round").buffer(-1.3, join_style="round").buffer(0.55, join_style="round")
        poly = smooth_geom(poly)
        squares_c = [box(x - 0.5, z - 0.5, x + 0.5, z + 0.5) for x, z in zip(gx[wet_c], gz[wet_c])]
        ext = unary_union([self.channels] + squares_c).buffer(0.9, join_style="round").buffer(-0.9, join_style="round")
        ext = smooth_geom(ext).difference(self.culvert_gap)
        under = self.analytic.intersection(self.deck_zone)
        poly = unary_union([poly, ext, self.channels, under]).simplify(0.06)
        return poly

    def apply_cut(self, grid, poly, fx, fz):
        flat = grid.ravel().copy()
        sel = np.nonzero(shapely.contains_xy(self.deck_zone, fx, fz) & shapely.contains_xy(poly.buffer(0.6), fx, fz))[0]
        if len(sel):
            lv = self.level_raster_values(fx[sel], fz[sel])
            low = flat[sel] > lv + 0.2
            flat[sel[low]] = lv[low] - 0.3
        return flat.reshape(grid.shape)

    def wprops(self, poly, rng):
        out = []
        bnd = self.pond.exterior
        for k in range(26):
            a = rng.uniform(0, 1)
            p = bnd.interpolate(a, normalized=True)
            c = self.pond.centroid
            vx, vz = c.x - p.x, c.y - p.y
            ln = math.hypot(vx, vz)
            ang = math.atan2(vz, vx)
            if 0.2 < (ang % math.tau) / math.tau < 0.45 and rng.random() < 0.6:
                continue
            kind = 0 if k % 3 else 2
            for j in range(rng.randint(2, 4)):
                px = p.x + vx / ln * rng.uniform(-0.2, 1.1) + rng.uniform(-1.4, 1.4)
                pz = p.y + vz / ln * rng.uniform(-0.2, 1.1) + rng.uniform(-1.4, 1.4)
                if poly.buffer(0.3).contains(Point(px, pz)) or poly.distance(Point(px, pz)) < 1.2:
                    out.append([px, pz, 0.0, kind, rng.uniform(0.9, 1.7)])
        for a in (0.0, 0.07, 0.13, 0.8, 0.86):
            p = bnd.interpolate(a, normalized=True)
            out.append([p.x + rng.uniform(-1.5, 1.5), p.y + rng.uniform(-1.5, 1.5), 0.0, 3, rng.uniform(1.0, 2.2)])
        for i in range(0, len(self.inlet_path), 3):
            px, pz = self.inlet_path[i]
            for side in (-1, 1):
                if rng.random() < 0.8:
                    out.append([px + side * rng.uniform(1.6, 2.6), pz + rng.uniform(-1, 1), 0.0, 2 if side > 0 else 0, rng.uniform(1.0, 1.8)])
        c = self.pond.centroid
        for i in range(9):
            a = rng.uniform(0, math.tau)
            r = rng.uniform(6.0, 14.0)
            q = Point(c.x + math.cos(a) * r * 1.1, c.y + math.sin(a) * r * 0.9)
            if self.pond.buffer(-2.5).contains(q):
                out.append([q.x, q.y, 0.0, 1, rng.uniform(1.0, 1.8)])
        sp = self.stream_path
        for i in range(12, len(sp) - 12, 14):
            px, pz = sp[i]
            for side in (-1, 1):
                if rng.random() < 0.55:
                    out.append([px + side * rng.uniform(2.4, 3.6), pz + rng.uniform(-2, 2), 0.0, 0 if rng.random() < 0.7 else 3, rng.uniform(0.8, 1.4)])
        return [p for p in out if not any(b["a"][1] - 12 < p[1] < b["b"][1] + 12 and b["a"][0] - 12 < p[0] < b["b"][0] + 12 for b in BRIDGES)
                and not (abs(p[1] - CULVERT["z"]) < 14 and abs(p[0] - CULVERT["x"]) < 20)]

    def flow(self, x, z):
        pt = Point(x, z)
        d = self.stream_line.distance(pt)
        if d > 14.0:
            return 0.0, 0.0
        s = self.stream_line.project(pt)
        a = self.stream_line.interpolate(max(0.0, s - 1.5))
        b = self.stream_line.interpolate(min(self.stream_len, s + 1.5))
        vx, vz = b.x - a.x, b.y - a.y
        ln = math.hypot(vx, vz)
        if ln < 1e-6:
            return 0.0, 0.0
        k = 0.85 * (1.0 - min(1.0, max(0.0, (d - 5.0) / 9.0)))
        if abs(z - CULVERT["z"]) < 20 and abs(x - CULVERT["x"]) < 40:
            k *= 1.0
        if self.pond.contains(pt):
            k *= 0.3
        return vx / ln * k, vz / ln * k

    def canal_flow(self, x, z):
        return 0.0, 0.0

    def promenade(self):
        n = box(CANAL_X[0] + 4.0, CANAL_Z - CANAL_HALF - 2.6 - 6.5, CANAL_X[1] - 4.0, CANAL_Z - CANAL_HALF - 2.6)
        s = box(CANAL_X[0] + 4.0, CANAL_Z + CANAL_HALF + 2.6, CANAL_X[1] - 4.0, CANAL_Z + CANAL_HALF + 2.6 + 6.5)
        return unary_union([n, s])

    def rail_lines(self):
        zn = CANAL_Z - CANAL_HALF - 2.6
        zs = CANAL_Z + CANAL_HALF + 2.6
        lines = []
        for z in (zn, zs):
            lines.append(((CANAL_X[0] + 6.0, z), (474.0, z)))
            lines.append(((486.0, z), (CANAL_X[1] - 6.0, z)))
        return lines

    def foot_path(self):
        a, b, w = FOOT_PATH
        return LineString([a, b]).buffer(w * 0.5, cap_style="flat")

    def headwalls(self):
        cx, cz, half = CULVERT["x"], CULVERT["z"], CULVERT["half"]
        return [[cx + 1.0, cz - half - 0.8, math.pi, 35, 6.0], [cx + 1.0, cz + half + 1.0, 0.0, 35, 6.0]]

    def bridge_records(self, origin_fn):
        return [[b["a"][0], b["a"][1], b["b"][0], b["b"][1], b["w"], b["kind"], 1] for b in BRIDGES]
