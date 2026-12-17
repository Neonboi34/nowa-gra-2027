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

STREAM_CTRL = [(1232, 864), (1244, 876), (1272, 902), (1308, 921), (1344, 948), (1378, 982), (1400, 1014), (1405, 1050), (1409, 1105),
               (1405, 1160), (1399, 1195), (1410, 1232), (1404, 1272), (1402, 1310), (1399, 1350), (1384, 1388)]
INLET_CTRL = [(1222, 857), (1214, 852), (1192, 836), (1170, 812), (1152, 782), (1142, 760)]

BRIDGES = [
    {"id": "avenue", "a": (1396.0, 1060.0), "b": (1414.0, 1060.0), "w": 8.0, "kind": 0},
    {"id": "foot", "a": (1398.0, 1166.0), "b": (1412.0, 1152.0), "w": 2.0, "kind": 1},
    {"id": "canal", "a": (480.0, 709.0), "b": (480.0, 731.0), "w": 8.0, "kind": 0},
]
CULVERT = {"z": 1300.0, "x": 1402.0, "half": 5.0, "span": 14.0}
CORRIDOR_PAD = 0.4
CHANNEL_D = 1.1
CHANNEL_S = 0.5
CUT_REACH = 0.3
FOOT_CUT = 0.6
WET_STEP = 0.5
WET_MARGIN = 0.03
FOOT_WEST = [(1362.0, 1062.0), (1356.0, 1084.0), (1367.0, 1103.0), (1360.0, 1124.0), (1373.0, 1140.0), (1385.0, 1155.0), (1392.0, 1162.0), (1398.0, 1166.0)]
FOOT_EAST = [(1412.0, 1152.0), (1421.0, 1157.0), (1432.0, 1165.0), (1445.0, 1161.0), (1459.0, 1170.0), (1473.0, 1162.0)]
FOOT_LAND = 3.0
CULVERT_NECK = 2.7
CROSS_Z = (707.8, 732.2)
CROSS_X = 480.0
CROSS_W = 7.0
CROSS_DEPTH = 2.6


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


def foot_extend(a, b, extra):
    dx, dz = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(dx, dz)
    ux, uz = dx / ln, dz / ln
    return LineString([(a[0] - ux * extra, a[1] - uz * extra), (b[0] + ux * extra, b[1] + uz * extra)])


def variable_buffer(path, widths):
    return unary_union([Point(p).buffer(w, 12) for p, w in zip(path, widths)] +
                       [LineString([path[i], path[i + 1]]).buffer(min(widths[i], widths[i + 1]), cap_style="flat") for i in range(len(path) - 1)])


def bank_noise(rng, scale):
    waves = [(rng.uniform(8.0, 11.0), 0.20), (rng.uniform(15.0, 21.0), 0.34), (rng.uniform(28.0, 41.0), 0.52), (rng.uniform(3.4, 5.0), 0.09)]
    phases = [rng.uniform(0.0, math.tau) for _ in waves]

    def fn(s):
        return scale * sum(a * math.sin(math.tau * s / lam + ph) for (lam, a), ph in zip(waves, phases))
    return fn


def noisy_ribbon(path, widths, seed, scale=1.0, floor=1.3, gain=None):
    rng = random.Random(seed)
    left_n = bank_noise(rng, scale)
    right_n = bank_noise(rng, scale)
    pts = np.array(path, dtype=float)
    seg = np.hypot(*np.diff(pts, axis=0).T)
    arc = np.concatenate([[0.0], np.cumsum(seg)])
    tan = np.gradient(pts, axis=0)
    tan /= np.maximum(np.hypot(tan[:, 0], tan[:, 1]), 1e-9)[:, None]
    nor = np.stack([-tan[:, 1], tan[:, 0]], 1)
    left = []
    right = []
    for i in range(len(pts)):
        w = widths[i]
        g = 1.0 if gain is None else gain[i]
        wl = max(floor, w + left_n(arc[i]) * g)
        wr = max(floor, w + right_n(arc[i]) * g)
        left.append(tuple(pts[i] + nor[i] * wl))
        right.append(tuple(pts[i] - nor[i] * wr))
    body = Polygon(left + right[::-1]).buffer(0)
    caps = unary_union([Point(path[0]).buffer(max(floor, widths[0] - 0.3), 12), Point(path[-1]).buffer(max(floor, widths[-1] - 0.3), 12)])
    return smooth_geom(unary_union([body, caps]), spacing=0.6, sigma=1.1)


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


def smooth_geom(g, spacing=1.0, sigma=2.2):
    parts = []
    for poly in getattr(g, "geoms", [g]):
        if poly.is_empty or poly.geom_type != "Polygon":
            continue
        if poly.exterior.length < 12.0:
            parts.append(poly)
            continue
        holes = [smooth_ring(h, spacing, sigma) for h in poly.interiors if h.length >= 12.0]
        sm = Polygon(smooth_ring(poly.exterior, spacing, sigma), holes)
        if not sm.is_valid:
            sm = sm.buffer(0)
        parts.append(sm)
    return unary_union(parts)


class Water:
    def __init__(self):
        self.pond = organic_pond()
        ipath = smooth_path(INLET_CTRL)
        self.inlet_path = ipath
        iw = [2.9 - 0.5 * i / (len(ipath) - 1) for i in range(len(ipath))]
        self.inlet_half = iw
        self.inlet = noisy_ribbon(ipath, iw, 17, 0.8)
        self.pond_all = self.pond.union(self.inlet)
        spath = smooth_path(STREAM_CTRL)
        self.stream_path = spath
        rng = random.Random(31)
        phase = rng.uniform(0, 6)
        sw = []
        for i, p in enumerate(spath):
            s = i / (len(spath) - 1)
            sw.append(3.1 + 0.45 * math.sin(i * 0.07 + phase) + 0.25 * math.sin(i * 0.19 + 2.0 * phase) + (0.0 if s < 0.9 else (s - 0.9) * 35.0))
        gain = []
        for i, p in enumerate(spath):
            f = min(1.0, max(0.0, (abs(p[1] - CULVERT["z"]) - 9.0) / 14.0))
            f = f * f * (3.0 - 2.0 * f)
            sw[i] = CULVERT_NECK + (sw[i] - CULVERT_NECK) * f
            gain.append(f)
        self.stream_half = sw
        self.stream = noisy_ribbon(spath, sw, 29, 1.5, gain=gain)
        self.stream_line = LineString(spath)
        self.stream_len = self.stream_line.length
        self.canal = LineString([(CANAL_X[0], CANAL_Z), (CANAL_X[1], CANAL_Z)]).buffer(CANAL_HALF, cap_style="round")
        self.features = [
            {"name": "pond", "poly": self.pond, "D": 1.5, "S": 0.12, "BS": 0.12, "channel": False},
            {"name": "inlet", "poly": self.inlet, "D": CHANNEL_D, "S": CHANNEL_S, "BS": CHANNEL_S, "channel": True},
            {"name": "stream", "poly": self.stream, "D": CHANNEL_D, "S": CHANNEL_S, "BS": CHANNEL_S, "channel": True},
            {"name": "canal", "poly": self.canal, "D": 1.7, "S": 0.5, "BS": 0.5, "channel": False},
        ]
        cx, cz, half, span = CULVERT["x"], CULVERT["z"], CULVERT["half"], CULVERT["span"]
        self.culvert_gap = box(cx - 40.0, cz - half - 1.1, cx + 40.0, cz + half + 1.3)
        for f in self.features:
            f["bnd"] = f["poly"].boundary
            f["near"] = f["poly"].buffer(7.0)
            f["reach"] = f["poly"].buffer(3.0)
        self.near_all = unary_union([f["reach"] for f in self.features])
        self.analytic = unary_union([f["poly"] for f in self.features])
        self.capsules = []
        for b in BRIDGES:
            hw = b["w"] * 0.5
            line = LineString([b["a"], b["b"]])
            if b["kind"] == 1:
                line = foot_extend(b["a"], b["b"], FOOT_LAND)
            pad = 0.46 if b["kind"] == 1 else CORRIDOR_PAD
            self.capsules.append(line.buffer(hw + pad, cap_style="flat"))
        self.capsules.append(box(cx - span, cz - half - 1.05, cx + span, cz + half + 1.25))
        self.corridor = unary_union(self.capsules)
        self.deck_zone = unary_union([LineString([b["a"], b["b"]]).buffer(b["w"] * 0.5 + (FOOT_CUT if b["kind"] == 1 else CUT_REACH), cap_style="flat") for b in BRIDGES])
        self.deck_under = unary_union([LineString([b["a"], b["b"]]).buffer(b["w"] * 0.5 + 0.3, cap_style="flat") for b in BRIDGES])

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
        minx, minz, maxx, maxz = self.analytic.buffer(5.0).bounds
        xs = np.arange(math.floor(minx), math.ceil(maxx), WET_STEP) + WET_STEP * 0.5
        zs = np.arange(math.floor(minz), math.ceil(maxz), WET_STEP) + WET_STEP * 0.5
        gx, gz = np.meshgrid(xs, zs)
        gx, gz = gx.ravel(), gz.ravel()
        keep = shapely.contains_xy(self.near_all, gx, gz)
        gx, gz = gx[keep], gz[keep]
        hv = self.sample(hgrid, ox, oz, cell, gx, gz)
        wet = np.zeros(len(gx), dtype=bool)
        for f in self.features:
            near = shapely.contains_xy(f["reach"], gx, gz)
            wet |= near & (hv < self.level_at(f, gx, gz) - WET_MARGIN)
        h = WET_STEP * 0.5
        squares = shapely.box(gx[wet] - h, gz[wet] - h, gx[wet] + h, gz[wet] + h)
        raw = unary_union(squares).buffer(0.1, join_style="round")
        poly = smooth_geom(raw, spacing=0.5, sigma=1.3)
        poly = poly.difference(self.culvert_gap)
        poly = unary_union([poly, self.analytic.intersection(self.deck_under)]).simplify(0.05)
        return poly

    def verify(self, hgrid, ox, oz, cell, poly):
        minx, minz, maxx, maxz = poly.bounds
        xs = np.arange(math.floor(minx), math.ceil(maxx), 0.5) + 0.25
        zs = np.arange(math.floor(minz), math.ceil(maxz), 0.5) + 0.25
        gx, gz = np.meshgrid(xs, zs)
        gx, gz = gx.ravel(), gz.ravel()
        inside = shapely.contains_xy(poly.buffer(-0.8), gx, gz) & ~shapely.contains_xy(self.deck_under.buffer(3.0), gx, gz)
        gx, gz = gx[inside], gz[inside]
        hv = self.sample(hgrid, ox, oz, cell, gx, gz)
        lv = self.level_raster_values(gx, gz)
        bad = int(np.count_nonzero(hv > lv + 0.15))
        parts = [g for g in getattr(poly, "geoms", [poly]) if g.area > 4.0]
        return bad, len(gx), len(parts)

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
                    out.append([px + side * (self.inlet_half[i] + rng.uniform(0.9, 1.9)), pz + rng.uniform(-1, 1), 0.0, 2 if side > 0 else 0, rng.uniform(1.0, 1.8)])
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
                    out.append([px + side * (self.stream_half[i] + rng.uniform(1.0, 2.2)), pz + rng.uniform(-2, 2), 0.0, 0 if rng.random() < 0.7 else 3, rng.uniform(0.8, 1.4)])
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
        rng = random.Random(404)
        parts = []
        for ctrl in (FOOT_WEST, FOOT_EAST):
            path = smooth_path(ctrl, 1.5)
            ph = [rng.uniform(0, math.tau) for _ in range(3)]
            half = [0.82 + 0.2 * math.sin(i * 0.11 + ph[0]) + 0.14 * math.sin(i * 0.31 + ph[1]) + 0.08 * math.sin(i * 0.77 + ph[2]) for i in range(len(path))]
            parts.append(smooth_geom(variable_buffer(path, half), spacing=0.6, sigma=0.9))
        return unary_union(parts)

    def crossing_plants(self, water_poly, rng):
        trees = []
        bushes = []
        keep = unary_union([water_poly.buffer(3.4), self.foot_path().buffer(1.8), self.corridor.buffer(2.0)])
        cx = (BRIDGES[1]["a"][0] + BRIDGES[1]["b"][0]) * 0.5
        cz = (BRIDGES[1]["a"][1] + BRIDGES[1]["b"][1]) * 0.5
        tries = 0
        while len(trees) < 9 and tries < 400:
            tries += 1
            a = rng.uniform(0, math.tau)
            d = rng.uniform(7.0, 24.0)
            x, z = cx + math.cos(a) * d, cz + math.sin(a) * d * 0.9
            if keep.contains(Point(x, z)) or any(math.hypot(x - t[0], z - t[1]) < 5.0 for t in trees):
                continue
            trees.append([x, z, rng.uniform(2.0, 2.9), rng.choice([2, 8, 3, 12])])
        tries = 0
        while len(bushes) < 12 and tries < 400:
            tries += 1
            a = rng.uniform(0, math.tau)
            d = rng.uniform(4.5, 20.0)
            x, z = cx + math.cos(a) * d, cz + math.sin(a) * d * 0.9
            if keep.contains(Point(x, z)):
                continue
            bushes.append([x, z, rng.uniform(0, math.tau), 3])
        return trees, bushes

    def promenade_zebras(self):
        bars = []
        count = int((CROSS_W - 0.6) / 0.85)
        for z in CROSS_Z:
            for k in range(count):
                x = CROSS_X + (k - (count - 1) * 0.5) * 0.85
                bars.append(LineString([(x, z - CROSS_DEPTH * 0.5), (x, z + CROSS_DEPTH * 0.5)]).buffer(0.26, cap_style="flat"))
        return bars

    def headwalls(self):
        cx, cz, half = CULVERT["x"], CULVERT["z"], CULVERT["half"]
        return [[cx + 1.0, cz - half - 0.8, math.pi, 35, 6.0], [cx + 1.0, cz + half + 1.0, 0.0, 35, 6.0]]

    def bridge_records(self, origin_fn):
        return [[b["a"][0], b["a"][1], b["b"][0], b["b"][1], b["w"], b["kind"], 1, FOOT_CUT if b["kind"] == 1 else CUT_REACH] for b in BRIDGES]
