import math

import shapely
from shapely import STRtree
from shapely.geometry import Point, Polygon


PROP_HALF_SIZES = {
    0: (1.15, 0.6), 1: (1.2, 1.2), 2: (0.9, 0.9), 5: (0.55, 0.55),
    11: (1.7, 0.25), 12: (1.25, 0.25), 23: (1.2, 1.2), 24: (0.8, 0.8),
    33: (1.2, 1.2), 54: (0.55, 0.55), 55: (0.55, 0.55), 56: (0.55, 0.6),
    57: (0.6, 0.65), 58: (0.9, 0.8), 59: (6.1, 0.95), 60: (0.85, 0.5),
    61: (1.25, 0.25), 62: (0.85, 0.85), 63: (1.15, 0.45), 64: (1.2, 0.5),
    65: (0.65, 0.45), 66: (0.65, 0.45), 67: (0.65, 0.45), 68: (0.65, 0.45),
    69: (1.25, 0.35),
}


def prop_footprint(prop):
    x, z, yaw, kind = prop[:4]
    hx, hz = PROP_HALF_SIZES[kind]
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
