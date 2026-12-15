import math

import shapely
from shapely import STRtree
from shapely.geometry import Point, Polygon
from shapely.ops import unary_union


PROP_HALF_SIZES = {
    0: (1.15, 0.6), 1: (1.2, 1.2), 2: (0.9, 0.9), 5: (0.55, 0.55),
    11: (1.7, 0.25), 12: (1.25, 0.25), 23: (1.2, 1.2), 24: (0.8, 0.8),
    33: (1.2, 1.2), 54: (0.55, 0.55), 55: (0.55, 0.55), 56: (0.55, 0.6),
    57: (0.6, 0.65), 58: (0.9, 0.8), 59: (6.1, 0.95), 60: (0.85, 0.5),
    61: (1.25, 0.25), 62: (0.85, 0.85), 63: (1.15, 0.45), 64: (1.2, 0.5),
    65: (0.65, 0.45), 66: (0.65, 0.45), 67: (0.65, 0.45), 68: (0.65, 0.45),
    69: (1.25, 0.35), 70: (4.2, 4.2),
}


DEFAULT_HALF = (0.6, 0.6)
ENTRANCE_CLEARANCE = 3.0
BILLBOARD_CLEARANCE = 6.0
BILLBOARD_HOUSE_GAP = 15.0
BILLBOARD = 59
FENCE_BANNER = 61
GATE_PROP = 11
FENCE_PROP = 12
STREET_KINDS = frozenset([0, 1, 2, 5, 24, 33, *range(54, 70)])


def prop_footprint(prop):
    x, z, yaw, kind = prop[:4]
    hx, hz = PROP_HALF_SIZES.get(kind, DEFAULT_HALF)
    c, s = math.cos(yaw), math.sin(yaw)
    return Polygon([(x + c * a + s * b, z - s * a + c * b)
                    for a, b in ((-hx, -hz), (hx, -hz), (hx, hz), (-hx, hz))])


def crown_clearance(tree):
    return tree[2] * (1.6 if tree[3] >= 2 else 1.15) + 0.35


def clear_street_trees(trees, props, stops=(), blockers=()):
    footprints = [prop_footprint(p) for p in props if p[3] in PROP_HALF_SIZES]
    footprints.extend(Point(stop["pos"]).buffer(2.5) for stop in stops)
    footprints.extend(blockers)
    if not footprints or not trees:
        return trees
    hits = STRtree(footprints).query(shapely.points([t[:2] for t in trees]),
                                    predicate="dwithin", distance=[crown_clearance(t) for t in trees])
    dropped = set(hits[0].tolist())
    return [tree for i, tree in enumerate(trees) if i not in dropped]


class EntranceGuard:
    def __init__(self, entrances, corridors=(), areas=(), houses=(), lots=()):
        self.entrances = [Point(p) for p in entrances]
        self.zone = unary_union(list(corridors) + list(areas)) if corridors or areas else Polygon()
        self.houses = unary_union(list(houses)) if houses else Polygon()
        self.lots = unary_union(list(lots)) if lots else Polygon()

    def blocked(self, prop, ignore_lots=False):
        kind = prop[3]
        fp = prop_footprint(prop)
        clearance = BILLBOARD_CLEARANCE if kind == BILLBOARD else ENTRANCE_CLEARANCE
        if any(fp.distance(e) < clearance for e in self.entrances):
            return True
        if not self.zone.is_empty and fp.intersects(self.zone):
            return True
        if not ignore_lots and not self.lots.is_empty and fp.intersects(self.lots):
            return True
        return kind == BILLBOARD and not self.houses.is_empty and fp.distance(self.houses) < BILLBOARD_HOUSE_GAP


def overlaps_any(prop, footprints, margin=0.15):
    fp = prop_footprint(prop).buffer(margin)
    return any(fp.intersects(other) for other in footprints)


def relocate(prop, guard, taken, axis, limit=60.0, step=1.0):
    k = 0.0
    while k <= limit:
        for sign in ((1.0,) if k == 0 else (1.0, -1.0)):
            cand = [prop[0] + axis[0] * k * sign, prop[1] + axis[1] * k * sign, *prop[2:]]
            if not guard.blocked(cand) and not overlaps_any(cand, taken):
                return cand
        k += step
    return None
