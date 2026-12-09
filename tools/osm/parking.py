import math

import numpy as np
from shapely.affinity import rotate, translate
from shapely import contains_xy, prepare
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import nearest_points, unary_union
from shapely.strtree import STRtree


WIDTH_GAIN = 0.8
TAPER_LENGTH = 4.0
CAR_WIDTH = 2.45
LOT_LAYERS = ("parking_asphalt", "parking_concrete")


def frame(line, distance):
    p = line.interpolate(distance)
    a = line.interpolate(max(0, distance - 0.6))
    b = line.interpolate(min(line.length, distance + 0.6))
    length = a.distance(b)
    return p.x, p.y, (b.x - a.x) / length, (b.y - a.y) / length


def road_strip(line, edge, start, end):
    sections = []
    for distance in np.linspace(start - TAPER_LENGTH, end + TAPER_LENGTH,
                                math.ceil((end - start + 2 * TAPER_LENGTH) / 0.75) + 1):
        x, z, dx, dz = frame(line, distance)
        t = min(1.0, (distance - start + TAPER_LENGTH) / TAPER_LENGTH,
                (end + TAPER_LENGTH - distance) / TAPER_LENGTH)
        half = (edge["w"] + WIDTH_GAIN * t * t * (3 - 2 * t)) * 0.5
        sections.append(((x - dz * half, z + dx * half), (x + dz * half, z - dx * half)))
    return unary_union([Polygon((a, b, d, c)).buffer(0) for (a, b), (c, d) in zip(sections, sections[1:])])


def record(x, z, dx, dz, kind, *extra):
    return [*(round(v, 3) for v in (x, z, dx, dz)), kind, *extra]


def footprint(spot):
    x, z, dx, dz = spot[:4]
    half_length = 2.6 if spot[4] == "kerb" else 3.1
    return translate(rotate(box(-half_length, -CAR_WIDTH / 2, half_length, CAR_WIDTH / 2),
                            math.atan2(dz, dx), origin=(0, 0), use_radians=True), x, z)


def kerb_spots(candidates, roads, sidewalks, widths, blockers):
    road_search = roads.buffer(0.03)
    sidewalk_search = sidewalks.buffer(0.04)
    for geom in (roads, road_search, sidewalk_search):
        prepare(geom)
    kept = []
    footprints = []
    by_edge = {}
    for ei, line, distance, side, half in candidates:
        x, z, dx, dz = frame(line, distance)
        nx, nz = -side * dz, side * dx
        inner, outer = half - 0.65, half + 0.65
        if not contains_xy(roads, x + nx * inner, z + nz * inner) or contains_xy(roads, x + nx * outer, z + nz * outer):
            continue
        for _ in range(8):
            mid = (inner + outer) * 0.5
            if contains_xy(roads, x + nx * mid, z + nz * mid):
                inner = mid
            else:
                outer = mid
        edge = Point(x + nx * mid, z + nz * mid)
        walkable = False
        if widths[ei] >= 2.5:
            walkable = all(sidewalk_search.covers(Point(edge.x + dx * along + nx * across,
                                                        edge.y + dz * along + nz * across))
                           for along in (-2.8, 0.0, 2.8) for across in (0.25, 1.3, 2.45))
        offset = 0.3 if walkable else 1.35
        spot = record(edge.x - nx * offset, edge.y - nz * offset, dx * side, dz * side, "kerb", walkable)
        car = footprint(spot)
        if len(blockers.query(car, predicate="intersects")) or (not walkable and not road_search.covers(car)):
            continue
        others = by_edge.setdefault(ei, [])
        if any(abs(distance - d) < 5.3 and (side == s or (not walkable and not w and half < 3.75))
               for d, s, w in others):
            continue
        others.append((distance, side, walkable))
        kept.append(spot)
        footprints.append(car)
    nearby = STRtree(footprints)
    accepted = set()
    result = []
    for i, car in enumerate(footprints):
        if accepted.isdisjoint(nearby.query(car, predicate="intersects")):
            accepted.add(i)
            result.append(kept[i])
    return result


def long_axis(poly):
    rect = poly.minimum_rotated_rectangle
    corners = list(rect.exterior.coords)
    axis = max(zip(corners, corners[1:]), key=lambda ab: math.dist(*ab))
    return math.atan2(axis[1][1] - axis[0][1], axis[1][0] - axis[0][0])


def lot_layout(poly, road_point, driveways, angle, shift_x, shift_z):
    local = rotate(poly, -angle, origin=(0, 0), use_radians=True)
    prepare(local)
    x0, z0, x1, z1 = local.bounds
    road_z = rotate(road_point, -angle, origin=(0, 0), use_radians=True).y
    side = 1 if road_z < (z0 + z1) * 0.5 else -1
    end = z1 if side == 1 else z0
    spots, marks, pads = [], [], []
    for z in np.arange(end - side * (3.3 + shift_z), z0 if side == 1 else z1, -side * 12.3):
        for x in np.arange(x0 + 1.55 + shift_x, x1 - 1.45, 2.9):
            stall = box(x - 1.45, z - 3.25, x + 1.45, z + 3.25)
            aisle = box(x - 1.45, min(z, z - side * 8.5), x + 1.45, max(z, z - side * 8.5))
            if not local.covers(stall) or not local.covers(aisle):
                continue
            p = rotate(Point(x, z), angle, origin=(0, 0), use_radians=True)
            spot = record(p.x, p.y, -math.sin(angle) * side, math.cos(angle) * side, "lot")
            if len(driveways.query(footprint(spot), predicate="intersects")):
                continue
            spots.append(spot)
            pads.append(rotate(stall.union(aisle), angle, origin=(0, 0), use_radians=True))
            for u in (x - 1.45, x + 1.45):
                stripe = box(u - 0.045, z - 3.15, u + 0.045, z + 3.15)
                marks.append(rotate(stripe, angle, origin=(0, 0), use_radians=True))
    return spots, marks, pads


def fit_lot(poly, roads, driveways, angle):
    road_point = nearest_points(poly, roads)[1]
    return max((lot_layout(poly, road_point, driveways, axis, x, z)
                for axis in (angle, angle + math.pi * 0.5)
                for x in (0, 0.95, 1.9) for z in (0, 1.5, 3.0)), key=lambda layout: len(layout[0]))


def lots(mapped, apartments, town, yards, roads, sidewalks, blockers, driveways, parts):
    spots, marks, placed = [], [], []
    layers = {k: [] for k in LOT_LAYERS}
    blocked = STRtree([p for g in (*blockers, roads, sidewalks) for p in parts(g)])
    driveway_index = STRtree(driveways)
    for poly, surface in mapped:
        if poly.is_empty or poly.area < 5:
            continue
        angle = long_axis(poly)
        for grow in (0, 5, 8):
            envelope = poly if grow == 0 else poly.buffer(grow).intersection(town)
            cuts = unary_union([*blocked.geometries[blocked.query(envelope, predicate="intersects")], *placed])
            pieces = [p for p in parts(envelope.difference(cuts)) if p.area >= 35 and p.distance(roads) < 15]
            layouts = [(p, *fit_lot(p, roads, driveway_index, angle)) for p in pieces]
            if not layouts:
                continue
            piece, stalls, paint, pads = max(layouts, key=lambda layout: len(layout[1]))
            if not stalls:
                continue
            paved = piece if grow == 0 else unary_union(pads).buffer(0.22).intersection(piece)
            spots.extend(stalls)
            marks.extend(paint)
            placed.append(paved)
            layers[surface].append(paved)
            break
    mapped_areas = STRtree([poly for poly, _ in mapped])
    access_blocked = STRtree([p for g in blockers for p in parts(g)])
    prepare(yards)
    for building in apartments:
        cx, cz = building.centroid.coords[0]
        candidates = []
        axis = long_axis(building)
        for angle in (axis, axis + math.pi * 0.5):
            local = rotate(building, -angle, origin=(cx, cz), use_radians=True)
            x0, z0, x1, z1 = local.bounds
            for x in (x0 + 4.5, cx, x1 - 4.5):
                for z in (z0 - 8.0, z1 + 8.0):
                    piece = rotate(box(x - 4.5, z - 6, x + 4.5, z + 6), angle,
                                   origin=(cx, cz), use_radians=True)
                    if (yards.covers(piece) and not len(blocked.query(piece, predicate="intersects"))
                            and not len(mapped_areas.query(piece, predicate="dwithin", distance=2))
                            and not any(g.distance(piece) < 2 for g in placed)):
                        candidates.append((piece, angle))
        for piece, angle in sorted(candidates, key=lambda candidate: roads.distance(candidate[0])):
            a, b = nearest_points(piece, roads)
            if a.distance(b) > 12:
                break
            access = LineString([a, b]).buffer(1.7)
            if len(access_blocked.query(access, predicate="intersects")) or any(g.intersects(access) for g in placed):
                continue
            stalls, paint, _ = fit_lot(piece, roads, driveway_index, angle)
            if not stalls:
                continue
            surface = LOT_LAYERS[int(round(cx + cz)) % len(LOT_LAYERS)]
            paved = piece.union(access.difference(sidewalks).difference(roads))
            layers[surface].append(paved)
            placed.append(paved)
            spots.extend(stalls)
            marks.extend(paint)
            break
    return {k: unary_union(v) for k, v in layers.items()}, spots, marks, len(placed)
