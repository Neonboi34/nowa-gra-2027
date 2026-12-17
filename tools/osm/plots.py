import json
import math
import os
import random

import numpy as np
import shapely
from shapely import STRtree
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

import path_kinds as pk

GARAGE_BRICK, GARAGE_TIN, GARAGE_DOUBLE, DECOR_SLOT = 50, 51, 52, 53
WOODPILE, PALLET = 22, 25
VEG_BED, GREENHOUSE, WASH_LINE, DOGHOUSE, GARDEN_SET, RAIN_BARREL, COMPOST, SWING, GARDEN_DECO = range(40, 49)
FENCE, WALL, HEDGE = 12, 13, 26

ARCHETYPES = ("farmer", "gardener", "family", "handyman", "dog_lover", "griller", "neglected", "rich")
GARAGE_SIZE = {GARAGE_BRICK: (2.9, 4.8), GARAGE_TIN: (2.7, 4.5), GARAGE_DOUBLE: (5.2, 4.8)}
GARAGE_NAMES = {GARAGE_BRICK: "garage_brick", GARAGE_TIN: "garage_tin", GARAGE_DOUBLE: "garage_double", DECOR_SLOT: "decor_slot"}

FP = {GARAGE_BRICK: (1.45, 2.4), GARAGE_TIN: (1.35, 2.25), GARAGE_DOUBLE: (2.6, 2.4), DECOR_SLOT: (0.85, 0.85),
      WOODPILE: (1.0, 0.55), PALLET: (0.65, 0.5)}
MODE = {WOODPILE: "house", PALLET: "back"}
WEIGHT = {WOODPILE: 1.0, PALLET: 0.8}
MIN_AREA = {}
MAX = {WOODPILE: 2, PALLET: 1}

TIER_CUTS = (1.15, 1.6, 2.15, 2.8)
JITTER = 0.7
SMOOTH_RADIUS = 40.0
SMOOTH_WEIGHT = 0.5

GARAGE_CHANCE = (0.12, 0.25, 0.4, 0.55, 0.7)
GARAGE_KIND_W = (
    (0.75, 0.25, 0.0),
    (0.6, 0.4, 0.0),
    (0.35, 0.6, 0.05),
    (0.1, 0.7, 0.2),
    (0.0, 0.5, 0.5),
)
GARAGE_ARCH = {"farmer": 0.5, "gardener": 0.9, "family": 1.1, "handyman": 1.6, "dog_lover": 1.0, "griller": 1.0,
               "neglected": 0.8, "rich": 1.3}

DECOR_COUNT_W = (
    (6.0, 3.0, 1.0, 0.0),
    (4.0, 4.0, 2.0, 0.5),
    (2.5, 4.0, 3.0, 1.0),
    (1.5, 3.0, 3.0, 2.0),
    (1.0, 2.5, 3.5, 2.5),
)

ARCH_BASE_TOWN = (0.3, 2.0, 3.0, 2.0, 2.0, 2.0, 1.5, 0.8)
ARCH_BASE_VILLAGE = (3.0, 3.0, 1.5, 2.0, 2.0, 1.0, 2.0, 0.2)
ARCH_TIER = {
    "neglected": (4.0, 2.0, 1.0, 0.4, 0.05),
    "rich": (0.0, 0.05, 0.3, 2.0, 8.0),
    "family": (0.6, 0.9, 1.0, 1.3, 1.2),
    "griller": (0.6, 0.9, 1.0, 1.3, 1.2),
    "gardener": (0.8, 1.0, 1.2, 1.2, 0.9),
}

ARCH_BIAS = {
    "farmer": {"w": {VEG_BED: 3.0, GREENHOUSE: 1.6, COMPOST: 2.0, WOODPILE: 1.5, RAIN_BARREL: 1.5, GARDEN_DECO: 0.3,
                     GARDEN_SET: 0.5, SWING: 0.4}, "n": 1.15, "max": {VEG_BED: 3}},
    "gardener": {"w": {VEG_BED: 2.5, GREENHOUSE: 1.8, GARDEN_DECO: 2.0, COMPOST: 1.5, RAIN_BARREL: 1.5, GARDEN_SET: 1.2},
                 "n": 1.1, "max": {VEG_BED: 3, GARDEN_DECO: 3}},
    "family": {"w": {SWING: 4.0, GARDEN_SET: 1.6, VEG_BED: 0.8, WASH_LINE: 1.2}, "n": 1.1},
    "handyman": {"w": {WOODPILE: 4.0, PALLET: 3.0, COMPOST: 1.2, GARDEN_DECO: 0.3, RAIN_BARREL: 1.5}, "n": 1.0,
                 "max": {WOODPILE: 2}},
    "dog_lover": {"w": {DOGHOUSE: 6.0, GARDEN_SET: 1.2, SWING: 1.0}, "n": 1.0},
    "griller": {"w": {GARDEN_SET: 5.0, GARDEN_DECO: 1.3, VEG_BED: 0.6}, "n": 1.0},
    "neglected": {"w": {COMPOST: 2.0, WOODPILE: 1.5, PALLET: 1.5, GARDEN_DECO: 0.0, GARDEN_SET: 0.5, VEG_BED: 0.5,
                        SWING: 0.3, WASH_LINE: 1.0}, "n": 0.5, "messy": True},
    "rich": {"w": {GARDEN_DECO: 4.0, GARDEN_SET: 2.5, VEG_BED: 0.3, COMPOST: 0.2, WASH_LINE: 0.2, RAIN_BARREL: 0.5,
                   SWING: 1.5}, "n": 1.2, "max": {GARDEN_DECO: 3, GARDEN_SET: 1}},
}


def item_poly(x, z, yaw, hx, hz):
    c, s = math.cos(yaw), math.sin(yaw)
    return Polygon([(x + c * lx + s * lz, z - s * lx + c * lz) for lx, lz in ((-hx, -hz), (hx, -hz), (hx, hz), (-hx, hz))])


def is_residential(b):
    return b.get("k") in ("house", "farm") and not b.get("shed")


def load_config(path=None):
    path = path or os.path.join(os.path.dirname(os.path.abspath(__file__)), "plots_config.json")
    cfg = {"default": 0.0, "regions": {}}
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            cfg.update(json.load(f))
    return cfg


class PlotModel:
    def __init__(self, seed, region, config=None, towns=(), cities=()):
        self.seed = int(seed)
        cfg = config if config is not None else load_config()
        self.region_mod = float(cfg.get("regions", {}).get(region, cfg.get("default", 0.0)))
        self.towns = list(towns)
        self.cities = list(cities)
        self.driveways = []
        self.path_chunks = {}
        self.stats = {}
        self.scores = []

    def count(self, key, n=1):
        self.stats[key] = self.stats.get(key, 0) + n

    def rng(self, x, z, salt=0):
        n = (int(round(x * 10.0)) * 73856093) ^ (int(round(z * 10.0)) * 19349663) ^ (salt * 83492791) ^ (self.seed * 2654435761)
        return random.Random(n & ((1 << 62) - 1))

    def hrand(self, x, z, salt=0):
        return self.rng(x, z, salt).random()

    def settle(self, x, z):
        for gx, gz, r in self.cities:
            if math.hypot(x - gx, z - gz) < r:
                return 2
        for gx, gz, r in self.towns:
            if math.hypot(x - gx, z - gz) < r:
                return 1
        return 0

    def base_score(self, x, z, house_area, plot_area):
        if plot_area is None:
            ratio = 3.2
        else:
            ratio = plot_area / max(house_area, 20.0)
        area_pts = min(max((ratio - 2.0) / 3.0, 0.0), 1.0) * 2.0
        size_pts = min(max((house_area - 60.0) / 120.0, 0.0), 1.0)
        return self.settle(x, z) + area_pts + size_pts + self.region_mod

    def tier_of(self, score):
        return sum(1 for c in TIER_CUTS if score >= c)

    def pick_archetype(self, rng, tier, village, farm):
        base = ARCH_BASE_VILLAGE if village else ARCH_BASE_TOWN
        w = []
        for name, b in zip(ARCHETYPES, base):
            m = ARCH_TIER[name][tier] if name in ARCH_TIER else 1.0
            if farm and name == "farmer":
                m *= 4.0
            w.append(b * m)
        if sum(w) <= 0.0:
            return 2
        return rng.choices(range(len(ARCHETYPES)), w)[0]

    def finish(self, b, score, house_xy, village, rng):
        tier = self.tier_of(score + rng.uniform(-JITTER, JITTER))
        ar = self.pick_archetype(rng, tier, village, b.get("k") == "farm")
        b["wt"] = tier
        b["ar"] = ar
        self.count("tier%d" % tier)
        self.count("ar_" + ARCHETYPES[ar])
        return tier, ar

    def assign_local(self, b, poly, plot_area):
        c = poly.centroid
        rng = self.rng(c.x, c.y, 1)
        score = self.base_score(c.x, c.y, poly.area, plot_area)
        self.scores.append(score)
        return self.finish(b, score, (c.x, c.y), True, rng)

    def assign(self, buildings, polys, plots, skip_zone=None):
        ids = []
        for i, b in enumerate(buildings):
            if not is_residential(b) or "wt" in b or polys[i].is_empty:
                continue
            if skip_zone is not None and skip_zone.intersects(polys[i]):
                continue
            ids.append(i)
        if not ids:
            return
        cx = np.array([polys[i].centroid.x for i in ids])
        cz = np.array([polys[i].centroid.y for i in ids])
        raw = np.zeros(len(ids))
        for n, i in enumerate(ids):
            plot = plots.get(i)
            pa = plot.area if plot is not None else (None if not buildings[i].get("row") else 1.0 * polys[i].area * 1.6)
            raw[n] = self.base_score(cx[n], cz[n], polys[i].area, pa)
        pts = shapely.points(cx, cz)
        a, b = STRtree(pts).query(pts, predicate="dwithin", distance=SMOOTH_RADIUS)
        m = a != b
        a, b = a[m], b[m]
        tot = np.zeros(len(ids))
        cnt = np.zeros(len(ids))
        np.add.at(tot, a, raw[b])
        np.add.at(cnt, a, 1.0)
        avg = np.where(cnt > 0, tot / np.maximum(cnt, 1.0), raw)
        score = raw * (1.0 - SMOOTH_WEIGHT) + avg * SMOOTH_WEIGHT
        for n, i in enumerate(ids):
            rng = self.rng(cx[n], cz[n], 1)
            self.scores.append(float(score[n]))
            self.finish(buildings[i], float(score[n]), (cx[n], cz[n]), bool(buildings[i].get("v")), rng)

    def bias(self, ar, tier, village):
        spec = ARCH_BIAS[ARCHETYPES[ar]]
        out = {"w": dict(spec["w"]), "n": spec["n"], "max": dict(spec.get("max", {})), "cap": 5}
        if spec.get("messy"):
            out["messy"] = True
        if tier == 4:
            out["n"] *= 1.1
        if tier == 0:
            out["n"] *= 0.85
        out["extra"] = () if village else tuple(k for k in (WOODPILE, PALLET) if out["w"].get(k, 0.0) > 0.0)
        return out

    def fence_style(self, owner_xy, tier, arch):
        h = self.hrand(owner_xy[0], owner_xy[1], 5)
        name = ARCHETYPES[arch]
        wall_p = (0.0, 0.0, 0.04, 0.14, 0.32)[tier] + (0.1 if name == "rich" else 0.0)
        hedge_p = (0.0, 0.0, 0.04, 0.12, 0.2)[tier] + (0.08 if name in ("rich", "gardener") else 0.0)
        if h < wall_p:
            return WALL
        if h < wall_p + hedge_p:
            return HEDGE
        return FENCE

    def fence_flaw(self, x, z, tier):
        if tier != 0:
            return 0, 0.0
        h = self.hrand(x, z, 6)
        if h < 0.12:
            return 1, 0.0
        if h < 0.3:
            return 0, (h - 0.2) * 1.2
        return 0, 0.0

    def plan_garage(self, rng, plot, house, others, gate, front, street, check, avoid, tier, ar, farm, probe_block=None):
        if front is None:
            return None
        ch = GARAGE_CHANCE[tier] * GARAGE_ARCH[ARCHETYPES[ar]] * (0.35 if farm else 1.0)
        if rng.random() >= ch:
            return None
        self.count("garage_rolled")
        c = house.centroid
        inner = plot.buffer(-0.3, join_style=2)
        cut = [house.buffer(0.5, join_style=2)] + [o.buffer(0.5, join_style=2) for o in others]
        cut += [Point(x, z).buffer(max(r - 0.8, 0.4), quad_segs=3) for x, z, r in avoid]
        if gate is not None:
            cut.append(Point(gate[0], gate[1]).buffer(2.4, quad_segs=3))
            if math.hypot(gate[0] - c.x, gate[1] - c.y) > 1.0:
                cut.append(LineString([gate, (c.x, c.y)]).buffer(1.3, cap_style=2))
        free = inner.difference(unary_union(cut)) if not inner.is_empty else inner
        if free.area < 24.0:
            self.count("garage_nofree")
            return None
        kw = GARAGE_KIND_W[tier]
        kind = rng.choices((GARAGE_TIN, GARAGE_BRICK, GARAGE_DOUBLE), kw)[0]
        gw, gd = GARAGE_SIZE[kind]
        mrr = house.minimum_rotated_rectangle
        d = front
        if mrr.geom_type == "Polygon":
            cs = list(mrr.exterior.coords)
            axes = []
            for (x0, z0), (x1, z1) in zip(cs[:2], cs[1:3]):
                ln = math.hypot(x1 - x0, z1 - z0)
                if ln > 0.1:
                    axes.append(((x1 - x0) / ln, (z1 - z0) / ln))
            best = None
            for ax in axes:
                for sg in (-1.0, 1.0):
                    dot = (ax[0] * sg) * front[0] + (ax[1] * sg) * front[1]
                    if best is None or dot > best[0]:
                        best = (dot, (ax[0] * sg, ax[1] * sg))
            if best is not None and best[0] >= 0.9:
                d = best[1]
        shapely.prepare(free)
        free_small = plot.buffer(-0.2, join_style=2).difference(unary_union(
            [house.buffer(0.3, join_style=2)] + [o.buffer(0.3, join_style=2) for o in others]
            + [Point(x, z).buffer(max(r - 0.8, 0.4), quad_segs=3) for x, z, r in avoid]))
        shapely.prepare(free_small)
        minx, minz, maxx, maxz = free.bounds
        best = None
        gxs0, gzs0 = np.meshgrid(np.arange(minx, maxx, 0.4), np.arange(minz, maxz, 0.4))
        gxs0, gzs0 = gxs0.ravel(), gzs0.ravel()
        m = shapely.contains_xy(free, gxs0, gzs0)
        gxs0, gzs0 = gxs0[m], gzs0[m]
        cands = []
        base_yaw = math.atan2(d[0], d[1])
        for off in (0.0, 0.26, -0.26, 0.52, -0.52, 0.79, -0.79, 1.05, -1.05):
            if gxs0.size == 0:
                break
            yw = base_yaw + off
            cy, sy = math.cos(yw), math.sin(yw)
            corners = np.stack([
                np.stack([gxs0 + cy * lx + sy * lz, gzs0 - sy * lx + cy * lz], axis=1)
                for lx, lz in ((-gw * 0.5, -gd * 0.5), (gw * 0.5, -gd * 0.5), (gw * 0.5, gd * 0.5), (-gw * 0.5, gd * 0.5))], axis=1)
            inside = np.nonzero(shapely.contains(free, shapely.polygons(corners)))[0]
            for ii in inside.tolist():
                cands.append((abs(off) * 1.5, float(gxs0[ii]), float(gzs0[ii]), yw))
        if not cands:
            self.count("garage_nofit")
            return None
        rng.shuffle(cands)
        for pen, x, z, yaw in cands[:120]:
            d = (math.sin(yaw), math.cos(yaw))
            poly = item_poly(x, z, yaw, gw * 0.5, gd * 0.5)
            door = (x + d[0] * gd * 0.5, z + d[1] * gd * 0.5)
            ray = LineString([door, (door[0] + d[0] * 40.0, door[1] + d[1] * 40.0)])
            inter = plot.exterior.intersection(ray)
            geoms = [g for g in getattr(inter, "geoms", [inter]) if g.geom_type == "Point"]
            if not geoms:
                self.count("fail_ray")
                continue
            hit = min(geoms, key=lambda g: g.distance(Point(door)))
            dl = math.hypot(hit.x - door[0], hit.y - door[1])
            if dl < 0.6 or dl > 14.0:
                self.count("fail_len")
                continue
            if gate is not None and math.hypot(hit.x - gate[0], hit.y - gate[1]) < 3.7:
                self.count("fail_gate")
                continue
            sd = street.distance(hit)
            if sd > 12.0 or street.distance(Point(door)) < sd + 0.5:
                self.count("fail_street")
                continue
            s = plot.exterior.project(hit)
            p1, p2 = plot.exterior.interpolate(s - 0.8), plot.exterior.interpolate(s + 0.8)
            tl = math.hypot(p2.x - p1.x, p2.y - p1.y)
            if tl < 1.45:
                self.count("fail_corner")
                continue
            t = ((p2.x - p1.x) / tl, (p2.y - p1.y) / tl)
            if abs(t[0] * d[0] + t[1] * d[1]) > 0.6:
                self.count("fail_angle")
                continue
            ls = max(dl - 0.4, 0.05)
            strip = item_poly(door[0] + d[0] * (0.05 + ls * 0.5), door[1] + d[1] * (0.05 + ls * 0.5), yaw, gw * 0.45, ls * 0.5)
            if not shapely.contains(free_small, strip):
                self.count("fail_strip")
                continue
            probe = Point(hit.x + d[0] * 0.9, hit.y + d[1] * 0.9)
            if probe_block is not None and probe_block.contains(probe):
                self.count("fail_probe")
                continue
            if check is not None:
                pts = list(poly.exterior.coords[:4]) + list(strip.exterior.coords[:4]) + [(x, z)]
                cx_ = np.array([p_[0] for p_ in pts])
                cz_ = np.array([p_[1] for p_ in pts])
                if not check(cx_, cz_).all():
                    self.count("fail_check")
                    continue
            sc = dl + pen + rng.uniform(0.0, 2.0)
            if best is None or sc < best[0]:
                best = (sc, x, z, door, hit, dl, t, poly, strip, yaw, d)
        if best is None:
            self.count("garage_nofit")
            return None
        _, x, z, door, hit, dl, t, poly, strip, yaw, d = best
        n_gates = 2 if kind == GARAGE_DOUBLE else 1
        gyaw = math.atan2(-t[1], t[0])
        gates = []
        for k in range(n_gates):
            off = (k - (n_gates - 1) * 0.5) * 3.4
            gates.append((hit.x + t[0] * off, hit.y + t[1] * off, gyaw))
        ext = min(max(street.distance(hit) + 0.6, 1.0), 6.0)
        dw = 5.0 if kind == GARAGE_DOUBLE else gw * 0.95
        total = dl + ext
        drive = item_poly(door[0] + d[0] * total * 0.5, door[1] + d[1] * total * 0.5, yaw, dw * 0.5, total * 0.5)
        self.count("garage")
        self.count("garage_" + GARAGE_NAMES[kind])
        u1 = self.hrand(door[0], door[1], 31)
        u2 = self.hrand(door[0], door[1], 32)
        dkind = pk.pick_drive(u1, tier, farm)
        dwidth = max(pk.drive_width(dkind, u2), dw)
        rec = pk.record(dkind, int(u2 * 65535), dwidth, [(door[0] + d[0] * total, door[1] + d[1] * total), (door[0], door[1])],
                        w0=pk.flare_width(dkind, dwidth), tier=tier)
        block = unary_union([poly.buffer(0.7, join_style=2), strip.buffer(0.7, join_style=2)])
        return {"item": [round(x, 2), round(z, 2), round(yaw, 2), kind], "drive": drive, "gates": gates, "block": block,
                "poly": poly, "hit": (hit.x, hit.y), "rec": rec}

    def plan_decor(self, rng, plot, house, others, gate, street, check, avoid, tier, village, block):
        n_w = list(DECOR_COUNT_W[tier])
        if village:
            n_w = [n_w[0] * 0.7, n_w[1], n_w[2] * 1.2, n_w[3] * 1.3]
        n = rng.choices((0, 1, 2, 3), n_w)[0]
        if n == 0:
            return []
        inner = plot.buffer(-0.9, join_style=2)
        cut = [house.buffer(1.0, join_style=2)] + [o.buffer(1.0, join_style=2) for o in others]
        cut += [Point(x, z).buffer(r, quad_segs=3) for x, z, r in avoid]
        if gate is not None:
            cut.append(Point(gate[0], gate[1]).buffer(2.6, quad_segs=3))
        if block is not None:
            cut.append(block)
        free = inner.difference(unary_union(cut)) if not inner.is_empty else inner
        if free.is_empty:
            return []
        free = free.buffer(-math.hypot(*FP[DECOR_SLOT]))
        lim = street.distance(plot) + 3.2
        out = []
        for _ in range(n):
            if free.is_empty or free.area < 1.0:
                break
            minx, minz, maxx, maxz = free.bounds
            px = np.array([rng.uniform(minx, maxx) for _ in range(60)])
            pz = np.array([rng.uniform(minz, maxz) for _ in range(60)])
            m = shapely.contains_xy(free, px, pz)
            if not m.any():
                break
            px, pz = px[m], pz[m]
            sd = shapely.distance(shapely.points(px, pz), street)
            m = sd <= lim
            if check is not None and m.any():
                m &= check(px, pz)
            if not m.any():
                continue
            i = int(np.nonzero(m)[0][rng.randrange(int(m.sum()))])
            x, z = float(px[i]), float(pz[i])
            out.append([round(x, 2), round(z, 2), round(rng.uniform(-math.pi, math.pi), 2), DECOR_SLOT, rng.randrange(1, 65535)])
            free = free.difference(Point(x, z).buffer(2.48, quad_segs=8))
        self.count("decor", len(out))
        return out

    def add_drive(self, poly, rec=None):
        self.driveways.append((poly, rec))

    def chunk_hook(self, data, full, inner, cb):
        rows = self.path_chunks.get((data["cx"], data["cz"]))
        if rows:
            data["paths"] = rows

    def merge_layers(self, layers, roads, zone=None, chunk=256.0):
        if not self.driveways:
            return
        for poly, rec in self.driveways:
            if rec is None:
                continue
            if zone is not None and not zone.is_empty and zone.intersects(poly):
                continue
            if roads is not None and not roads.is_empty and poly.difference(roads).area < 0.5 * poly.area:
                continue
            for key, pieces in pk.split_chunks(rec, chunk).items():
                self.path_chunks.setdefault(key, []).extend(pieces)
        legacy = [poly for poly, rec in self.driveways if rec is None]
        if not legacy:
            return
        g = unary_union(legacy)
        if roads is not None and not roads.is_empty:
            g = g.difference(roads)
        if zone is not None and not zone.is_empty:
            g = g.difference(zone)
        if g.is_empty:
            return
        old = layers.get("parking_concrete")
        layers["parking_concrete"] = unary_union([old, g]) if old is not None and not old.is_empty else g

    def report(self):
        t = [self.stats.get("tier%d" % i, 0) for i in range(5)]
        tot = max(1, sum(t))
        print("plots tiers", t, ["%.0f%%" % (100.0 * v / tot) for v in t], flush=True)
        print("plots archetypes", {a: self.stats.get("ar_" + a, 0) for a in ARCHETYPES}, flush=True)
        if self.scores:
            q = np.percentile(np.array(self.scores), (10, 35, 70, 90))
            print("plots score percentiles 10/35/70/90", [round(float(v), 2) for v in q], flush=True)
        print("plots stats", {k: v for k, v in self.stats.items() if not k.startswith(("tier", "ar_"))}, flush=True)
