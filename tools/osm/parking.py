import math

import numpy as np
from shapely.affinity import rotate, scale, translate
from shapely import contains_xy, prepare
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import nearest_points, unary_union
from shapely.strtree import STRtree


WIDTH_GAIN = 0.8
TAPER_LENGTH = 4.0
CAR_WIDTH = 2.45
LOT_SPACING = 60.0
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
    half_length = 2.6 if spot[4] == "kerb" else 2.5
    half_width = CAR_WIDTH / 2 if spot[4] == "kerb" else 1.25
    return translate(rotate(box(-half_length, -half_width, half_length, half_width),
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


def playable_outline(poly):
    angle = long_axis(poly)
    origin = poly.centroid.coords[0]
    local = rotate(poly, -angle, origin=origin, use_radians=True)
    x0, z0, x1, z1 = local.bounds
    grown = scale(local, max(1, 12.8 / (x1 - x0)), max(1, 12.2 / (z1 - z0)), origin=origin)
    return rotate(grown, angle, origin=origin, use_radians=True).union(poly)


def lot_layout(poly, road_index, blocked, driveways, angle, shift_x, shift_z, slant, limit):
    local = rotate(poly, -angle, origin=(0, 0), use_radians=True)
    prepare(local)
    x0, z0, x1, z1 = local.bounds
    depth = 5 * math.sin(slant) + 2.5 * abs(math.cos(slant))
    pitch = 2.5 / math.sin(slant) + 0.02
    rows = []
    for z in np.arange(z0 + 3.05 + shift_z, z1 - 3.0, 6.05 + 2 * depth):
        run = []
        for x in np.arange(x0 + pitch / 2 + shift_x, x1 - pitch / 2, pitch):
            if local.covers(box(x - pitch / 2, z - 3, x + pitch / 2, z + 3)):
                run.append(x)
            elif run:
                rows.append((z, run))
                run = []
        if run:
            rows.append((z, run))
    spots, marks, entries, aisles, paving = [], [], [], [], []
    if not len(road_index.geometries) or not rows:
        return spots, marks, entries, paving

    def row_distance(row):
        z, run = row
        line = rotate(LineString([(run[0], z), (run[-1], z)]), angle, origin=(0, 0), use_radians=True)
        return min(line.distance(road) for road in road_index.geometries)

    for z, run in sorted(rows, key=row_distance):
        if len(spots) >= limit:
            break
        stalls = []
        for x in run:
            for side in (-1, 1):
                p = rotate(Point(x, z + side * (3.03 + depth / 2)), angle, origin=(0, 0), use_radians=True)
                yaw = angle + side * slant
                spot = record(p.x, p.y, math.cos(yaw), math.sin(yaw), "lot")
                car = footprint(spot)
                if poly.covers(car.buffer(0.045)) and not len(driveways.query(car, predicate="intersects")):
                    stalls.append((spot, car, yaw))
        if not stalls:
            continue
        stalls = [(spot, car, yaw) for spot, car, yaw in stalls
                  if not any(car.intersects(previous) for previous in entries)]
        if not stalls:
            continue
        stall_index = STRtree([car for _, car, _ in stalls])
        accepted_index = STRtree([footprint(spot) for spot in spots])
        access = STRtree([*road_index.geometries, *aisles, *entries]) if aisles else road_index
        paths = []
        for x in run:
            p = rotate(Point(x, z), angle, origin=(0, 0), use_radians=True)
            near = access.query(p, predicate="dwithin", distance=18)
            for i in near:
                paths.append((p.distance(access.geometries[i]), [p, nearest_points(p, access.geometries[i])[1]]))
        for end in (run[0] - pitch / 2, run[-1] + pitch / 2):
            sign = -1 if end == run[0] - pitch / 2 else 1
            start = rotate(Point(end, z), angle, origin=(0, 0), use_radians=True)
            for extra in (2.0, 4.0, 7.0):
                q = rotate(Point(end + sign * extra, z), angle, origin=(0, 0), use_radians=True)
                for i in access.query(q, predicate="dwithin", distance=18):
                    target = nearest_points(q, access.geometries[i])[1]
                    paths.append((extra + q.distance(target), [start, q, target]))
        best_entry, kept = None, []
        for _, points in sorted(paths, key=lambda path: path[0]):
            entry = LineString(points).buffer(1.6, cap_style="flat", join_style="mitre")
            if len(blocked.query(entry, predicate="intersects")) or len(accepted_index.query(entry, predicate="intersects")):
                continue
            displaced = set(stall_index.query(entry, predicate="intersects"))
            if len(stalls) - len(displaced) <= len(kept):
                continue
            best_entry = entry
            kept = [stall for j, stall in enumerate(stalls) if j not in displaced]
            if not displaced:
                break
        if best_entry is None:
            continue
        kept = kept[:limit - len(spots)]
        if not kept:
            continue
        entries.append(best_entry)
        aisle = rotate(box(run[0] - pitch / 2, z - 3, run[-1] + pitch / 2, z + 3), angle, origin=(0, 0), use_radians=True)
        aisles.append(aisle)
        paving.append(aisle)
        for spot, car, yaw in kept:
            spots.append(spot)
            paving.append(car.buffer(0.04))
            for side in (-1, 1):
                stripe = box(-2.44, side * 1.205 - 0.035, 2.44, side * 1.205 + 0.035)
                marks.append(translate(rotate(stripe, yaw, origin=(0, 0), use_radians=True), *spot[:2]))
    return spots, marks, entries, paving


def fit_lot(poly, roads, blocked, driveways, angle, limit, both_axes=True, fine=False):
    search = poly.buffer(19)
    nearby = roads.geometries[roads.query(search, predicate="intersects")]
    roads = STRtree([road.intersection(search) for road in nearby])
    best = ([], [], [], [])
    for axis in ((angle, angle + math.pi / 2) if both_axes else (angle,)):
        local = rotate(poly, -axis, origin=(0, 0), use_radians=True)
        _, z0, _, z1 = local.bounds
        slants = (math.pi / 2,) if z1 - z0 >= 11.2 else (math.pi / 2, math.pi / 6)
        for slant in slants:
            depth = 5 * math.sin(slant) + 2.5 * abs(math.cos(slant))
            zs = np.arange(0.1, 6.05 + 2 * depth, 1.5) if fine else (
                0.1, depth + 0.1, min(depth * 0.5, max(0, (z1 - z0 - 6) / 2)), max(0, z1 - z0 - 6.1 - depth))
            for z in zs:
                for x in ((0.12, 0.7, 1.3, 1.9) if fine else (0.12, 0.85, 1.7)):
                    layout = lot_layout(poly, roads, blocked, driveways, axis, x, z, slant, limit)
                    if len(layout[0]) > len(best[0]):
                        best = layout
                        if len(best[0]) >= limit:
                            return best
    return best


def road_angle(roads, point):
    near = roads.geometries[roads.query(point, predicate="dwithin", distance=40)]
    if not len(near):
        return None
    ring = min((g.exterior for g in near), key=lambda r: r.distance(point))
    d = ring.project(point)
    a, b = ring.interpolate(max(0, d - 1.5)), ring.interpolate(min(ring.length, d + 1.5))
    return math.atan2(b.y - a.y, b.x - a.x)


def stall_target(real_area):
    return int(min(24, max(2, round(real_area / 60))))


def modules(count):
    cols = math.ceil(count / 2)
    shapes = [(cols * 2.52 + 0.4, 16.5)]
    if count >= 3:
        shapes.append((count * 2.52 + 0.4, 11.5))
    return shapes


OFFSETS = sorted(((dx, dz) for dx in range(-30, 31, 6) for dz in range(-30, 31, 6)),
                 key=lambda o: o[0] ** 2 + o[1] ** 2)


def place_lot(centre, angle_options, count, free, road_index, access_blocked, driveway_index):
    cx, cz = centre
    ladder = [want for want in sorted({count, math.ceil(count * 0.6), math.ceil(count * 0.35), 4, 2}, reverse=True)
              if want <= count]
    for want in ladder:
        for angle in angle_options:
            c, s = math.cos(angle), math.sin(angle)
            for width, depth in modules(want):
                for dx, dz in OFFSETS:
                    px, pz = cx + dx * c - dz * s, cz + dx * s + dz * c
                    rect = rotate(box(px - width / 2, pz - depth / 2, px + width / 2, pz + depth / 2),
                                  angle, origin=(px, pz), use_radians=True)
                    piece = rect.intersection(free)
                    if piece.is_empty or piece.area < 0.88 * rect.area:
                        continue
                    layout = fit_lot(piece, road_index, access_blocked, driveway_index, angle, want, False)
                    if len(layout[0]) >= want:
                        return layout, piece
    for radius in (13, 22, 34):
        area = free.intersection(Point(cx, cz).buffer(radius))
        if area.is_empty:
            continue
        for want in ladder:
            for angle in angle_options:
                layout = fit_lot(area, road_index, access_blocked, driveway_index, angle, want, False, True)
                if len(layout[0]) >= want:
                    return layout, area
    return None


def lots(mapped, apartments, yards, play, roads, sidewalks, blockers, yard_blockers, driveways, parts):
    spots, marks, placed, access_strips, report = [], [], [], [], []
    layers = {k: [] for k in LOT_LAYERS}
    fixed = [p for g in blockers for p in parts(g)]
    road_parts = parts(roads)
    side_parts = parts(sidewalks)
    road_index = STRtree(road_parts)
    side_index = STRtree(side_parts)
    play_index = STRtree(parts(play))
    whole_roads = STRtree(list(getattr(roads, "geoms", [roads])))
    access_index = STRtree(fixed)
    clipped = STRtree([*fixed, *road_parts, *side_parts])
    driveway_index = STRtree(driveways)

    def near(index, g):
        return unary_union(index.geometries[index.query(g)])

    def place(layout, surface):
        stalls, paint, entries, paving = layout
        entry_union, paving_union = unary_union(entries), unary_union(paving)
        local_play = near(play_index, entry_union.union(paving_union))
        access = entry_union.intersection(local_play)
        paved = paving_union.union(access.difference(near(side_index, access)).difference(
            near(road_index, access))).intersection(local_play)
        layers[surface].append(paved)
        placed.append(paved)
        access_strips.append(access)
        spots.extend(stalls)
        marks.extend(paint)
        return paved

    for key, poly, surface, real_area, warped_area in sorted(mapped, key=lambda row: -row[3]):
        count = stall_target(real_area)
        centre = poly.centroid
        reach = centre.buffer(64)
        local_placed = [g for g in placed if g.distance(centre) < 60]
        nearby = clipped.geometries[clipped.query(reach, predicate="intersects")]
        free = near(play_index, reach).intersection(reach).difference(unary_union([*nearby, *local_placed]))
        local_fixed = access_index.geometries[access_index.query(reach, predicate="intersects")]
        axis = road_angle(whole_roads, centre)
        angles = (axis, axis + math.pi / 2) if axis is not None else (long_axis(poly),)
        start = len(spots)
        paved_area = 0.0
        if not free.is_empty:
            found = place_lot((centre.x, centre.y), angles, count, free, road_index,
                              STRtree([*local_fixed, *local_placed]), driveway_index)
            if found is not None:
                paved_area = place(found[0], surface).area
        report.append(("osm", key, real_area, warped_area, paved_area, len(spots) - start, start))

    mapped_areas = STRtree(placed)
    mapped_count = len(placed)

    def crowded(piece):
        hits = [placed[i] for i in mapped_areas.query(piece, predicate="dwithin", distance=1)]
        return any(g.distance(piece) < 1 for g in (*hits, *placed[mapped_count:]))

    yard_fixed = [*fixed, *[p for g in yard_blockers for p in parts(g)]]
    yard_access = STRtree(yard_fixed)
    blocked = STRtree([*yard_fixed, *road_parts, *side_parts])
    prepare(yards)
    for building in apartments:
        if len(mapped_areas.query(building, predicate="dwithin", distance=40)) or any(
                g.distance(building) < LOT_SPACING for g in placed[mapped_count:]):
            continue
        cx, cz = building.centroid.coords[0]
        candidates = []
        axis = long_axis(building)
        for angle in (axis, axis + math.pi / 2):
            local = rotate(building, -angle, origin=(cx, cz), use_radians=True)
            x0, z0, x1, z1 = local.bounds
            for width, depth in ((13, 16.3), (10.5, 11.3), (8, 11.3)):
                for x in (x0 + width / 2, cx, x1 - width / 2):
                    for z in (z0 - 1.2 - depth / 2, z1 + 1.2 + depth / 2,
                              z0 - 4 - depth / 2, z1 + 4 + depth / 2, z0 - 7 - depth / 2, z1 + 7 + depth / 2):
                        piece = rotate(box(x - width / 2, z - depth / 2, x + width / 2, z + depth / 2),
                                       angle, origin=(cx, cz), use_radians=True)
                        if (yards.covers(piece) and not len(blocked.query(piece, predicate="intersects"))
                                and not crowded(piece)):
                            close = road_index.query(piece, predicate="dwithin", distance=12)
                            if len(close):
                                distance = min(piece.distance(road_parts[i]) for i in close)
                                candidates.append((distance, piece, angle))
        if not candidates:
            continue
        for _, piece, angle in sorted(candidates, key=lambda candidate: candidate[0]):
            local_fixed = yard_access.geometries[yard_access.query(piece, predicate="dwithin", distance=20)]
            access_blocked = STRtree([*local_fixed, *(g for g in placed if g.distance(piece) < 20)])
            layout = fit_lot(piece, road_index, access_blocked, driveway_index, angle, 8)
            if len(layout[0]) < 2:
                continue
            surface = LOT_LAYERS[int(round(cx + cz)) % len(LOT_LAYERS)]
            paved = place(layout, surface)
            report.append(("apartment", (round(cx, 2), round(cz, 2)), 0, 0, paved.area,
                           len(layout[0]), len(spots) - len(layout[0])))
            break
    return {k: unary_union(v) for k, v in layers.items()}, spots, marks, unary_union(access_strips), report
