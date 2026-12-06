import math

from shapely.geometry import LineString, Point, Polygon
from shapely.ops import nearest_points
from shapely.strtree import STRtree

import water as water_mod

DRIVE = {"motorway", "trunk", "primary", "secondary", "tertiary", "residential", "unclassified",
         "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link", "living_street"}
KINDS = {0, 1, 2, 5, 16, 17, 18, 21, 23, 24, 28}
POST_GAP = 1.15
WALL_GAP = 0.55
MAX_SHIFT = 1.3
REACH = 9.0
TURN = math.radians(14.0)


def _ang(a, b, c):
    d = math.atan2(c[1] - b[1], c[0] - b[0]) - math.atan2(b[1] - a[1], b[0] - a[0])
    return abs((d + math.pi) % (2 * math.pi) - math.pi)


class Bends:
    def __init__(self, edges):
        lines = []
        ends = {}
        for e in edges:
            if e["cls"] not in DRIVE or len(e["pts"]) < 2:
                continue
            pts = [(p[0], p[1]) for p in e["pts"]]
            lines.append((LineString(pts), e["w"] * 0.5, pts))
            for p in (pts[0], pts[-1]):
                ends.setdefault((round(p[0], 1), round(p[1], 1)), []).append(len(lines) - 1)
        spots = [k for k, v in ends.items() if len(v) >= 2]
        for g, _, pts in lines:
            n = max(2, int(g.length / 2.0))
            s = [g.interpolate(i / n, normalized=True).coords[0] for i in range(n + 1)]
            for i in range(2, n - 1):
                if _ang(s[i - 2], s[i], s[i + 2]) > TURN:
                    spots.append(s[i])
        self.roads = [g.buffer(w) for g, w, _ in lines]
        self.tree = STRtree(self.roads)
        self.spots = STRtree([Point(p) for p in spots])
        self.n_spots = len(spots)

    def near_spot(self, x, z):
        return len(self.spots.query(Point(x, z).buffer(REACH), predicate="intersects")) > 0

    def push(self, x, z, gap):
        x0, z0 = x, z
        for _ in range(6):
            p = Point(x, z)
            hit = None
            for i in self.tree.query(p.buffer(gap)):
                d = self.roads[i].distance(p)
                if d < gap - 0.02 and (hit is None or d < hit[0]):
                    hit = (d, i)
            if hit is None:
                return x, z
            d, i = hit
            if d <= 0.001:
                return None
            q = nearest_points(self.roads[i], p)[0]
            x += (x - q.x) / d * (gap - d)
            z += (z - q.y) / d * (gap - d)
            if math.hypot(x - x0, z - z0) > MAX_SHIFT:
                return None
        return None

    def culvert_polys(self, x, z):
        near = Point(x, z).buffer(16.0)
        return [self.roads[i].buffer(WALL_GAP) for i in self.tree.query(near, predicate="intersects")]


def _walls(data, ox, oz):
    out = []
    for b in data["buildings"]:
        r = b.get("r") or []
        if len(r) >= 6:
            out.append(Polygon([(r[i] + ox, r[i + 1] + oz) for i in range(0, len(r) - 1, 2)]))
    return out


def clear_chunk(data, bends, stat):
    ox, oz = data["origin"]
    walls = _walls(data, ox, oz)
    wt = STRtree(walls) if walls else None
    for name in ("props", "trees"):
        out = []
        for p in data.get(name, []):
            kind = p[3]
            x, z = p[0] + ox, p[1] + oz
            if name == "props" and kind == water_mod.CULVERT_PROP:
                if bends.near_spot(x, z):
                    polys = bends.culvert_polys(x, z)
                    q = water_mod.clip_culvert([x, z] + list(p[2:]), polys, STRtree(polys)) if polys else None
                    if q is not None and (abs(q[0] - x) > 0.01 or abs(q[1] - z) > 0.01 or q[4] != p[4]):
                        p = [round(q[0] - ox, 2), round(q[1] - oz, 2)] + q[2:]
                        stat["culvert"] = stat.get("culvert", 0) + 1
                    elif q is None and polys:
                        stat["culvert_tight"] = stat.get("culvert_tight", 0) + 1
                out.append(p)
                continue
            if (name == "trees" or kind in KINDS) and bends.near_spot(x, z):
                q = bends.push(x, z, POST_GAP)
                if q is None:
                    stat["tight"] = stat.get("tight", 0) + 1
                elif q != (x, z):
                    pt = Point(q)
                    if wt is not None and len(wt.query(pt.buffer(0.4), predicate="intersects")):
                        stat["building"] = stat.get("building", 0) + 1
                    else:
                        p = [round(q[0] - ox, 2), round(q[1] - oz, 2)] + list(p[2:])
                        stat[name] = stat.get(name, 0) + 1
            out.append(p)
        if name in data:
            data[name] = out


def make_hook(edges):
    bends = Bends(edges)
    stat = {}

    def hook(data, *_):
        clear_chunk(data, bends, stat)

    hook.stat = stat
    return hook
