import heapq
import json
import math
import os
from collections import Counter

import numpy as np
from shapely import prepare
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import substring, unary_union
from shapely.strtree import STRtree

import roadfix
from roadfix import Net

MICRO_LINK = 8.0
CLUSTER_DIAMETER = 20.0
EXIT_GAP = 15.0
ACCESS_REACH = 10.0
BOUNDARY = 20.0
NEAR_MISS = 20.0
LOOP_LENGTH = 60.0
PARALLEL_GAP = 15.0
DETOUR_LIMIT = 150.0
RADII = {"motorway": 36.0, "trunk": 24.0, "primary": 18.0, "secondary": 14.0, "tertiary": 10.0}


def points(line):
    return [[round(x, 2), round(z, 2)] for x, z in line.coords]


def incident(edge, node):
    return edge["b"] if edge["a"] == node else edge["a"]


def permits(edge, node):
    return edge["ow"] == 0 or node == edge["a" if edge["ow"] == 1 else "b"]


def reach(net, start, blocked, limit, stop, route=False):
    distances = {start: 0.0}
    previous = {}
    queue = [(0.0, start)]
    while queue:
        cost, node = heapq.heappop(queue)
        if node == stop:
            if not route:
                return cost
            path = []
            while node != start:
                node, edge = previous[node]
                path.append(edge)
            return path
        if cost != distances[node]:
            continue
        for i in net.inc[node]:
            if i in blocked:
                continue
            edge = net.edges[i]
            other = incident(edge, node)
            if not permits(edge, node):
                continue
            length = cost + net.line(i).length
            if length <= limit and length < distances.get(other, math.inf):
                distances[other] = length
                previous[other] = (node, i)
                heapq.heappush(queue, (length, other))
    return None if route else math.inf


def reachable(net, start, blocked, limit):
    distances = {start: 0.0}
    queue = [(0.0, start)]
    while queue:
        cost, node = heapq.heappop(queue)
        if cost != distances[node]:
            continue
        for i in net.inc[node]:
            if i in blocked:
                continue
            edge = net.edges[i]
            other = incident(edge, node)
            if not permits(edge, node):
                continue
            length = cost + net.line(i).length
            if length <= limit and length < distances.get(other, math.inf):
                distances[other] = length
                heapq.heappush(queue, (length, other))
    return distances


class Context:
    def __init__(self, play, rank, land, plaza, landmark_path, lod1, elements, mapper, to_real, pin_zone):
        self.play = play
        self.rank = rank
        self.water = land["water"]
        self.urban = land["urban"]
        prepare(self.water)
        prepare(self.urban)
        self.boundary = play.boundary
        zones = [Point(x, z).buffer(r) for x, z, r in roadfix.OWNER_KEEP]
        zones.extend(g for g in (plaza, pin_zone) if g is not None and not g.is_empty)
        self.fixed_zones = STRtree(list(zones))
        if landmark_path and os.path.isfile(landmark_path):
            with open(landmark_path, encoding="utf-8") as file:
                for entry in json.load(file)["elements"]:
                    parcel = Polygon([to_real(lat, lon) for lat, lon in entry["ring"]])
                    center = Point(mapper.pt(parcel.centroid.x, parcel.centroid.y))
                    if play.intersects(center):
                        zones.append(center.buffer(max(12.0, math.sqrt(parcel.area) * 0.6)))
        self.lod1 = lod1
        self.frontage = STRtree([land[k] for k in ("field", "industrial", "commercial") if not land[k].is_empty])
        access = []
        vehicle_access = []
        for element in elements:
            tags = element.get("tags", {})
            separated = (tags.get("highway") in rank and
                         any(tags.get(key, "no") not in ("0", "no") for key in ("bridge", "tunnel", "layer")))
            if separated:
                geometry = [to_real(p["lat"], p["lon"]) for p in (element.get("geometry") or []) if p]
                if len(geometry) >= 2:
                    deck = mapper.geom(LineString(geometry), 20.0)
                    if play.intersects(deck):
                        zones.append(deck.buffer(5))
            if not (tags.get("entrance") or tags.get("barrier") == "gate" or tags.get("amenity") == "parking"
                    or tags.get("highway") == "bus_stop"):
                continue
            source = [element] if element["type"] == "node" else (element.get("geometry") or [])
            coords = [to_real(p["lat"], p["lon"]) for p in source if p]
            if coords:
                location = Point(mapper.pt(*np.mean(coords, axis=0)))
                if play.intersects(location):
                    access.append(location)
                    if tags.get("highway") == "bus_stop" or tags.get("amenity") == "parking":
                        vehicle_access.append(location)
        self.access_points = STRtree(access)
        self.vehicle_access = STRtree(vehicle_access)
        self.zones = STRtree(zones)

    def protected(self, line, edge, topology=True):
        return (edge.get("vs") or edge.get("rb") or (topology and edge["ow"]) or edge["cls"].endswith("_link")
                or edge["cls"] == "motorway" or line.distance(self.boundary) < BOUNDARY
                or len(self.zones.query(line, predicate="dwithin", distance=edge["w"] * 0.5 + 2.0))
                or self.water.intersects(line.buffer(edge["w"] * 0.5 + 2.0)))

    def width_locked(self, line, edge):
        return bool(edge.get("vs") or edge.get("rb") or edge["ow"] or edge["cls"].endswith("_link") or edge["cls"] == "motorway"
                    or line.distance(self.boundary) < BOUNDARY
                    or len(self.fixed_zones.query(line, predicate="dwithin", distance=edge["w"] * 0.5 + 2.0)))

    def access(self, line, edge, alternative=None, replacement_reach=None, frontage_area=20):
        distance = ACCESS_REACH + edge["w"] * 0.5
        if replacement_reach is None:
            replacement_reach = distance
        trees = [self.access_points] if self.lod1 is None else [self.access_points, self.lod1.tree]
        for tree in trees:
            for index in tree.query(line, predicate="dwithin", distance=distance):
                location = tree.geometries[index]
                if alternative is None or alternative.distance(location) > replacement_reach:
                    return True
        frontage = self.frontage.query(line, predicate="dwithin", distance=distance)
        if len(frontage):
            band = line.buffer(distance)
            if alternative is not None:
                band = band.difference(alternative.buffer(distance))
            return any(band.intersection(self.frontage.geometries[i]).area > frontage_area for i in frontage)
        return False


def adjusted(line, start, end, fade):
    length = line.length
    if length <= 0.01:
        return line
    ds = np.linspace(0.0, length, math.ceil(length / 2.0) + 1)
    original_start, original_end = np.array(line.coords[0]), np.array(line.coords[-1])
    coordinates = np.array([line.interpolate(d).coords[0] for d in ds])
    fade = min(fade, length / 2)
    for distances, shift in ((ds, np.asarray(start) - original_start),
                              (length - ds, np.asarray(end) - original_end)):
        factor = np.maximum(0.0, 1.0 - distances / fade)
        coordinates += (factor ** 2 * (3 - 2 * factor))[:, None] * shift
    return LineString(coordinates)


def angular_gap(a, b):
    return (b - a) % math.tau


def circle_arc(center, radius, start, end):
    sweep = angular_gap(end, start)
    steps = math.ceil(radius * sweep / 1.5)
    return [[round(center[0] + radius * math.cos(start - sweep * i / steps), 2),
             round(center[1] + radius * math.sin(start - sweep * i / steps), 2)] for i in range(steps + 1)]


def cut_arms(net, disk, center):
    cut = set()
    arms = []
    for i in net.live():
        line = net.line(i)
        if not disk.intersects(line) or disk.intersection(line).length < 0.1:
            continue
        cut.add(i)
        edge = net.edges[i]
        remainder = line.difference(disk)
        used = set()
        for part in getattr(remainder, "geoms", (remainder,)):
            if part.is_empty:
                continue
            ends = list(part.coords)
            for key, coord in (("a", line.coords[0]), ("b", line.coords[-1])):
                if ends[-1] == coord:
                    ends.reverse()
                if ends[0] != coord:
                    continue
                if key in used or part.length < 2:
                    return None, None
                used.add(key)
                bearing = Point(ends[-1])
                angle = math.atan2(bearing.y - center.y, bearing.x - center.x)
                arms.append((angle, i, key, LineString(ends)))
                break
            else:
                return None, None
    return cut, arms


def remove_redundant_arms(net, arms, cut, radius, cap, context):
    retained = sorted(arms, key=lambda a: (net.rank_of(a[1]), -a[3].length, a[1], a[2]))
    for candidate in reversed(retained.copy()):
        if len(retained) <= 3:
            break
        angle, i, key, line = candidate
        edge = net.edges[i]
        if sum(a[1] == i for a in arms) != 1 or context.protected(net.line(i), edge):
            continue
        for other in retained:
            theta, j, side, alternative = other
            if j == i or net.edges[j]["ow"] or net.rank_of(j) > net.rank_of(i):
                continue
            gap = min(angular_gap(angle, theta), angular_gap(theta, angle))
            if gap * radius >= EXIT_GAP and (len(retained) <= cap or gap > math.pi / 3):
                continue
            if context.access(line, edge, alternative):
                continue
            a, b = edge[key], net.edges[j][side]
            limit = min(DETOUR_LIMIT, line.length * 1.25 + 15 - alternative.length)
            if limit < 0:
                continue
            if max(reach(net, a, cut, limit, stop=b), reach(net, b, cut, limit, stop=a)) <= limit:
                retained.remove(candidate)
                break
    return sorted(retained, key=lambda a: a[0])


def spread_angles(angles, radius):
    gap = (EXIT_GAP + 0.1) / radius
    if len(angles) * gap >= math.tau:
        return None
    angles = np.asarray(angles)
    result = angles.copy()
    for _ in range(40):
        for i in range(len(result)):
            j = (i + 1) % len(result)
            deficit = gap - (result[j] - result[i] + (math.tau if j == 0 else 0))
            if deficit > 0:
                result[i] -= deficit * 0.5
                result[j] += deficit * 0.5
    gaps = np.diff(np.append(result, result[0] + math.tau))
    if min(gaps) < gap - 0.001 or max(abs(result - angles)) > math.radians(24):
        return None
    return result


def roundabouts(nodes, edges, centres, context, legacy=None):
    net = Net(nodes, edges, context.rank, ())
    islands = []
    stats = Counter()
    for x, z in centres:
        center = Point(x, z)
        if any(center.distance(Point(a, b)) < r + 30 for a, b, r, _ in islands):
            continue
        nearby = [net.edges[i] for i in net.live() if net.line(i).distance(center) < 26]
        if len(nearby) < 2:
            continue
        widths = [e["w"] for e in nearby]
        major = min(context.rank.get(e["cls"], 9) for e in nearby)
        cap = 5 if major <= 2 else 4
        width = 8.0 if max(widths) >= 10 else 7.0
        base = min(18.0, max(9.5, 5 + 0.45 * max(widths) + 0.3 * float(np.mean(widths))))
        plan = None
        for radius in (base, min(22.0, base + 3.0)):
            disk = center.buffer(radius, quad_segs=32)
            if (context.water.intersects(disk.buffer(width * 0.5))
                    or len(context.zones.query(disk, predicate="dwithin", distance=width * 0.5))
                    or disk.distance(context.play.boundary) < BOUNDARY):
                if plan is None and legacy is not None:
                    _, preserved, original_islands, original_nodes = legacy(
                        nodes, [net.edges[i] for i in net.live()], [(x, z)])
                    net = Net(nodes, preserved, context.rank, net.ring | original_nodes)
                    islands.extend(original_islands)
                    stats["protected_rings"] += len(original_islands)
                break
            cut, arms = cut_arms(net, disk, center)
            if not arms or any(net.edges[i].get("vs") or net.edges[i].get("rb")
                               or net.edges[i]["cls"].endswith("_link") for i in cut):
                continue
            retained = remove_redundant_arms(net, arms, cut, radius, cap, context)
            cap = 5 if min(net.rank_of(i) for _, i, _, _ in retained) <= 2 else 4
            angles = spread_angles([a[0] for a in retained], radius) if 3 <= len(retained) <= cap else None
            if len(retained) == 3 and major >= 3 and max(widths) <= 8:
                angles = None
            plan = (cut, arms, retained, angles, radius)
            if angles is not None:
                break
        if plan is None:
            continue
        cut, arms, retained, angles, radius = plan
        if angles is None and len(retained) < 2:
            continue
        targets = [(x, z)] if angles is None else [
            (x + radius * math.cos(theta), z + radius * math.sin(theta)) for theta in angles]
        revised = []
        for k, (_, i, key, line) in enumerate(retained):
            target = targets[0 if angles is None else k]
            shape = adjusted(line, line.coords[0], target, 24.0)
            if not shape.is_simple or shape.length < 2:
                break
            revised.append((i, key, points(shape)))
        if len(revised) != len(retained):
            continue
        cls = min((net.edges[i]["cls"] for _, i, _, _ in retained), key=lambda k: context.rank.get(k, 9))
        junctions = [net.add_node(*target) for target in targets]
        for k, (i, key, coords) in enumerate(revised):
            node = junctions[0 if angles is None else k]
            if key == "b":
                coords.reverse()
            coords[-1 if key == "a" else 0] = net.nodes[node]
            net.add_edge(dict(net.edges[i], **{"b" if key == "a" else "a": node}, pts=coords))
        for i in cut:
            net.drop_edge(i)
        stats["merged_arms"] += len(arms) - len(retained)
        if angles is None:
            stats["plain"] += 1
            continue
        net.ring.update(junctions)
        for k in range(len(junctions)):
            j = k - 1
            pts = circle_arc((x, z), radius, angles[k], angles[j])
            pts[0], pts[-1] = net.nodes[junctions[k]], net.nodes[junctions[j]]
            net.add_edge({"a": junctions[k], "b": junctions[j], "w": width, "cls": cls, "name": "",
                          "ow": 1, "rb": 1, "pts": pts})
        islands.append((x, z, radius, width))
        stats["rings"] += 1
    print("roadclean roundabouts", dict(stats), flush=True)
    return nodes, [net.edges[i] for i in net.live()], islands, net.ring

def clear_change(net, index, line, edge, candidate, context, ignored=(), shared=(), settle=False):
    if not candidate.is_simple or candidate.length < 1:
        return False
    grown = candidate.buffer(edge["w"] * 0.5 + 2.0)
    new_ground = grown.difference(line.buffer(edge["w"] * 0.5 + 2.25))
    if context.water.intersects(new_ground):
        return False
    zone_hits = context.zones.query(new_ground, predicate="intersects")
    if settle:
        if any(context.zones.geometries[m].distance(candidate) < context.zones.geometries[m].distance(line) - 0.5
               for m in zone_hits):
            return False
    elif len(zone_hits):
        return False
    ids, lines, tree = index
    for k in tree.query(grown, predicate="dwithin", distance=edge["w"] * 0.5 + 2):
        j = ids[k]
        other = net.edges[j]
        if j in ignored or other is None:
            continue
        if {other["a"], other["b"]}.intersection(shared):
            continue
        clearance = (other["w"] + edge["w"]) * 0.5
        obstacle = net.line(j)
        if candidate.intersects(obstacle) and not line.intersects(obstacle):
            return False
        if candidate.distance(obstacle) + 0.25 < min(clearance, line.distance(obstacle)):
            return False
    return True


def spatial_index(net):
    ids = net.live()
    lines = [net.line(i) for i in ids]
    return ids, lines, STRtree(lines)


def collapse_junctions(net, context):
    changed = 0
    for _ in range(3):
        index = spatial_index(net)
        used = set()
        for i in sorted(index[0], key=lambda j: net.line(j).length):
            edge = net.edges[i]
            if edge is None:
                continue
            a, b = edge["a"], edge["b"]
            line = net.line(i)
            if (a == b or a in used or b in used or {a, b} & net.ring or min(net.deg(a), net.deg(b)) < 3
                    or line.length >= CLUSTER_DIAMETER
                    or context.protected(line, edge)):
                continue
            widths = [max(net.edges[j]["w"] for j in net.inc[n]) for n in (a, b)]
            if line.length >= max(MICRO_LINK, (widths[0] + widths[1]) * 0.5 + 2):
                continue
            joined = net.inc[a] | net.inc[b]
            internal = {j for j in joined if {net.edges[j]["a"], net.edges[j]["b"]} <= {a, b}}
            if any(context.protected(net.line(j), net.edges[j]) or net.line(j).length >= CLUSTER_DIAMETER
                   for j in internal):
                continue
            arms = sorted(joined - internal)
            if any(context.protected(net.line(j).intersection(Point(net.nodes[a]).buffer(30)),
                                     net.edges[j], topology=False) for j in arms):
                continue
            target = np.average([net.nodes[a], net.nodes[b]], axis=0, weights=[w * w for w in widths])
            replacements = []
            for j in arms:
                arm = net.edges[j]
                g = net.line(j)
                terminal = "a" if arm["a"] in (a, b) else "b"
                start = target if terminal == "a" else g.coords[0]
                end = target if terminal == "b" else g.coords[-1]
                cand = adjusted(g, start, end, 22.0)
                shared = {arm["a"], arm["b"]} - {a, b}
                if not clear_change(net, index, g, arm, cand, context, joined, shared):
                    break
                replacements.append((j, terminal, points(cand), cand))
            if len(replacements) != len(arms):
                continue
            overlap = False
            for k, (j, _, _, first) in enumerate(replacements):
                for h, _, _, second in replacements[:k]:
                    collision = first.intersection(second).difference(Point(target).buffer(edge["w"]))
                    if not collision.is_empty and net.line(j).intersection(net.line(h)).is_empty:
                        overlap = True
            if overlap:
                continue
            node = net.add_node(*target)
            for j, terminal, coords, _ in replacements:
                coords[0 if terminal == "a" else -1] = net.nodes[node]
                net.add_edge(dict(net.edges[j], **{terminal: node}, pts=coords))
            for j in joined:
                net.drop_edge(j)
            used.update((a, b, node))
            changed += 1
        if not used:
            break
    return changed


def detour(net, edge, excluded, limit):
    a, b = edge["a"], edge["b"]
    return max(reach(net, a, excluded, limit, stop=b), reach(net, b, excluded, limit, stop=a))


def parallel_length(short, long, gap=PARALLEL_GAP):
    run = longest = 0.0
    for d in np.arange(2.5, short.length - 2, 5):
        p = short.interpolate(d)
        s = long.project(p)
        if s < 2 or s > long.length - 2 or p.distance(long.interpolate(s)) > gap:
            run = 0.0
            continue
        u = np.subtract(short.interpolate(d + 2).coords[0], short.interpolate(d - 2).coords[0])
        v = np.subtract(long.interpolate(s + 2).coords[0], long.interpolate(s - 2).coords[0])
        if abs(np.dot(u, v)) >= math.cos(math.radians(20)) * np.linalg.norm(u) * np.linalg.norm(v):
            run += 5
            longest = max(longest, run)
        else:
            run = 0.0
    return longest


def prune_corridors(net, context):
    ids, lines, tree = spatial_index(net)
    stats = Counter()
    order = sorted(range(len(ids)), key=lambda k: (-net.rank_of(ids[k]), net.edges[ids[k]]["w"], -lines[k].length))
    for k in order:
        i = ids[k]
        edge = net.edges[i]
        g = lines[k]
        if (edge is None or net.rank_of(i) < 3 or {edge["a"], edge["b"]} & net.ring
                or context.protected(g, edge)):
            continue
        if edge["a"] == edge["b"] and g.length <= LOOP_LENGTH and not context.access(g, edge):
            net.drop_edge(i)
            stats["loops"] += 1
            continue
        if g.length < LOOP_LENGTH:
            limit = LOOP_LENGTH - g.length
            path = reach(net, edge["a"], {i}, limit, stop=edge["b"], route=True)
            if path and reach(net, edge["b"], {i}, limit, stop=edge["a"]) <= limit:
                alternative = unary_union([net.line(j) for j in path])
                if not context.access(g, edge, alternative):
                    net.drop_edge(i)
                    stats["loops"] += 1
                    continue
        if g.length < 18:
            continue
        for m in sorted(tree.query(g, predicate="dwithin", distance=PARALLEL_GAP)):
            j = ids[m]
            f = net.edges[j]
            h = lines[m]
            if (i == j or f is None or f["ow"] or f.get("rb") or h.length < 18
                    or (net.rank_of(j), -f["w"], j) >= (net.rank_of(i), -edge["w"], i)):
                continue
            short, long = sorted((g, h), key=lambda path: path.length)
            if parallel_length(short, long) < max(18, 0.65 * short.length):
                continue
            if context.access(g, edge, h):
                continue
            limit = min(DETOUR_LIMIT, g.length * 1.25 + 15)
            if detour(net, edge, {i}, limit) <= limit:
                net.drop_edge(i)
                stats["parallel"] += 1
                break
    return stats


def convert_parallel_tails(net, context, walks):
    gap = 20.0
    index = spatial_index(net)
    ids, lines, tree = index
    converted = 0
    for i, line in zip(ids, lines):
        edge = net.edges[i]
        if (edge is None or edge["cls"] not in ("residential", "living_street", "unclassified")
                or not 30 <= line.length <= 130 or context.protected(line, edge)
                or context.urban.distance(line) > 15):
            continue
        tips = [n for n in (edge["a"], edge["b"]) if net.deg(n) == 1]
        if len(tips) != 1:
            continue
        tip = tips[0]
        root = incident(edge, tip)
        p = Point(net.nodes[tip])
        for k in sorted(tree.query(line, predicate="dwithin", distance=gap),
                        key=lambda k: (lines[k].distance(p), ids[k])):
            j = ids[k]
            alt = net.edges[j]
            other = lines[k]
            if (i == j or alt is None or alt["ow"] or alt.get("rb")
                    or net.rank_of(j) > net.rank_of(i) or (alt["w"] + edge["w"]) * 0.5 + 1 > line.distance(other)
                    or parallel_length(line, other, gap) < max(30, 0.65 * min(line.length, other.length))
                    or p.distance(other) > gap):
                continue
            outward = reachable(net, root, {i}, 300)
            destinations = [n for n in (alt["a"], alt["b"]) if n in outward
                            and reach(net, n, {i}, 300, stop=root) <= 300]
            if not destinations:
                continue
            neighbors = [net.line(ids[m]) for m in tree.query(line, predicate="dwithin", distance=30)
                         if ids[m] != i and net.edges[ids[m]] is not None
                         and not net.edges[ids[m]]["ow"]
                         and any(n in outward for n in (net.edges[ids[m]]["a"], net.edges[ids[m]]["b"]))]
            alternative = unary_union(neighbors)
            if (line.difference(alternative.buffer(gap)).length > 15
                    or context.access(line, edge, alternative, replacement_reach=35, frontage_area=250)):
                continue
            vehicle_points = context.vehicle_access.query(line, predicate="dwithin", distance=edge["w"] * 0.5 + 6)
            if any(alternative.distance(context.vehicle_access.geometries[m]) > 8 for m in vehicle_points):
                continue
            s = other.project(p)
            link = LineString([p, other.interpolate(s)])
            if not clear_change(net, index, line, {"w": 1.8}, link, context, (i, j), ()):
                continue
            coords = list(line.coords) if edge["b"] == tip else list(reversed(line.coords))
            path = LineString(coords + [other.interpolate(s).coords[0]])
            rounded = bent_line(path, 2.0, 0.4)
            if rounded is not None and rounded.is_simple and rounded.hausdorff_distance(path) < 1:
                path = rounded
            walks.append({"pts": points(path), "w": 1.8, "wid": -i - 1, "surf": "paved"})
            net.drop_edge(i)
            converted += 1
            break
    return converted


def mend_tip(net, node, i, index, context, touched):
    edge = net.edges[i]
    g = net.line(i)
    p = Point(net.nodes[node])
    ids, lines, tree = index
    candidates = sorted(tree.query(p, predicate="dwithin", distance=NEAR_MISS),
                        key=lambda k: (lines[k].distance(p), ids[k]))
    for k in candidates:
        j = ids[k]
        other = net.edges[j]
        h = lines[k]
        if (j == i or j in touched or other is None or context.protected(h, other)
                or {other["a"], other["b"]} & {edge["a"], edge["b"]}
                or {other["a"], other["b"]} & net.ring):
            continue
        s = h.project(p)
        target = None
        if min(s, h.length - s) < MICRO_LINK:
            target = other["a"] if s < h.length * 0.5 else other["b"]
            s = 0.0 if target == other["a"] else h.length
        q = h.interpolate(s)
        d = q.distance(p)
        if d < 0.5:
            continue
        interior = g.interpolate(min(8.0, g.length * 0.5) if edge["a"] == node
                                 else max(g.length - 8.0, g.length * 0.5))
        heading = np.subtract(p.coords[0], interior.coords[0])
        delta = np.subtract(q.coords[0], p.coords[0])
        tangent = np.subtract(h.interpolate(min(h.length, s + 3)).coords[0],
                              h.interpolate(max(0.0, s - 3)).coords[0])
        if (np.dot(heading, delta) < 0.65 * np.linalg.norm(heading) * d
                or (target is None and abs(np.dot(delta, tangent)) > 0.7 * d * np.linalg.norm(tangent))):
            continue
        coords = list(g.coords)
        if edge["a"] == node:
            coords.insert(0, q.coords[0])
        else:
            coords.append(q.coords[0])
        candidate = LineString(coords)
        shared = (edge["a"], edge["b"]) if target is None else (edge["a"], edge["b"], target)
        if not clear_change(net, index, g, edge, candidate, context, (i, j), shared):
            continue
        if min(reach(net, node, set(), LOOP_LENGTH, stop=n) + extra
               for n, extra in ((other["a"], s), (other["b"], h.length - s))) + d <= LOOP_LENGTH:
            continue
        if target is None:
            target = net.split(j, s)
        terminal = "a" if edge["a"] == node else "b"
        coords = points(candidate)
        coords[0 if terminal == "a" else -1] = net.nodes[target]
        net.drop_edge(i)
        net.add_edge(dict(edge, **{terminal: target}, pts=coords))
        touched.update((i, j))
        return True
    return False


def branch_length(net, node, edge_id):
    length = 0.0
    while True:
        edge = net.edges[edge_id]
        length += net.line(edge_id).length
        node = incident(edge, node)
        if net.deg(node) != 2 or node in net.ring or length >= 70:
            return length
        edge_id = next(iter(net.inc[node] - {edge_id}))


def dead_ends(net, context):
    stats = Counter()
    index = spatial_index(net)
    touched = set()
    for node in sorted(net.inc):
        if net.deg(node) != 1 or node in net.ring:
            continue
        i = next(iter(net.inc[node]))
        edge = net.edges[i]
        line = net.line(i)
        if context.protected(line, edge) or incident(edge, node) in net.ring:
            continue
        endpoint = Point(net.nodes[node])
        if mend_tip(net, node, i, index, context, touched):
            stats["snapped"] += 1
            continue
        if (net.rank_of(i) >= 4 and net.deg(incident(edge, node)) >= 3 and line.length < max(42, edge["w"] * 5)
                and not context.access(line, edge)):
            net.drop_edge(i)
            stats["empty_stubs"] += 1
            continue
        if (branch_length(net, node, i) >= 70 and not context.urban.intersects(endpoint.buffer(20))
                and not context.access(endpoint, edge)):
            radius = max(6.0, edge["w"] * 0.65)
            disk = endpoint.buffer(radius)
            ids, _, tree = index
            if (context.play.contains(disk) and not context.water.intersects(disk)
                    and not len(context.zones.query(disk, predicate="intersects"))
                    and all(ids[k] == i or net.edges[ids[k]] is None
                            for k in tree.query(disk, predicate="intersects"))):
                edge["turnaround"] = [node, radius]
                stats["turnarounds"] += 1
    return stats


def bent_line(line, radius, tolerance):
    vertices = np.asarray(line.simplify(tolerance).coords)
    out = [vertices[0]]
    for a, b, c in zip(vertices, vertices[1:], vertices[2:]):
        u, v = b - a, c - b
        lu, lv = np.linalg.norm(u), np.linalg.norm(v)
        if min(lu, lv) < 0.01:
            continue
        u, v = u / lu, v / lv
        angle = math.atan2(u[0] * v[1] - u[1] * v[0], np.dot(u, v))
        if abs(angle) < math.radians(5):
            out.append(b)
            continue
        if abs(angle) >= math.radians(165):
            return None
        tangent = radius * math.tan(abs(angle) / 2)
        if tangent > 0.49 * min(lu, lv):
            return None
        start = b - tangent * u
        center = start + radius * math.copysign(1, angle) * np.array([-u[1], u[0]])
        bearing = math.atan2(start[1] - center[1], start[0] - center[0])
        for theta in np.linspace(bearing, bearing + angle, max(3, math.ceil(abs(angle) * radius / 1.5) + 1)):
            out.append(center + radius * np.array([math.cos(theta), math.sin(theta)]))
    out.append(vertices[-1])
    return LineString(out)


def roughness(line):
    coords = np.array([line.interpolate(s).coords[0]
                       for s in np.linspace(0, line.length, max(3, math.ceil(line.length / 4) + 1))])
    steps = np.diff(coords, axis=0)
    directions = np.arctan2(steps[:, 1], steps[:, 0])
    turns = np.abs((np.diff(directions) + math.pi) % math.tau - math.pi)
    score = float(np.sum(np.maximum(0, turns - math.radians(15)) ** 2))
    if len(coords) >= 11:
        chords = coords[9:-1] - coords[1:-9]
        offsets = coords[5:-5] - coords[1:-9]
        baselines = np.linalg.norm(chords, axis=1)
        excursion = abs(chords[:, 0] * offsets[:, 1] - chords[:, 1] * offsets[:, 0]) / np.maximum(baselines, 1)
        aligned = abs((directions[9:] - directions[:-9] + math.pi) % math.tau - math.pi) <= math.radians(25)
        score += float(np.sum(np.maximum(0, excursion[aligned & (baselines >= 15)] - 4.5) ** 2)) / 9
    return score + (0 if line.is_simple else 20)


def straighten_short_links(net, context):
    index = spatial_index(net)
    count = 0
    for i, g in zip(*index[:2]):
        edge = net.edges[i]
        if edge is None or g.length > 10 or edge.get("vs") or edge.get("rb"):
            continue
        a, b = edge["a"], edge["b"]
        if a == b or a in net.ring or b in net.ring or net.deg(a) != 2 or net.deg(b) != 2:
            continue
        j, k = (next(iter(net.inc[n] - {i})) for n in (a, b))
        first, last = net.edges[j], net.edges[k]
        if (j == k or first["ow"] or last["ow"] or first.get("vs") or last.get("vs")
                or {incident(first, a), incident(last, b)} & net.ring
                or not first["name"] or any(first[key] != last[key] for key in ("name", "cls", "w"))):
            continue
        if g.distance(context.boundary) < BOUNDARY or edge["cls"] == "motorway":
            continue
        left, right = net.line(j), net.line(k)
        if first["a"] == a:
            left = left.reverse()
        if last["b"] == b:
            right = right.reverse()
        if min(left.length, right.length) < 14:
            continue
        start, end = incident(first, a), incident(last, b)
        if start == end:
            continue
        original = LineString([*left.coords, *list(g.coords)[1:], *list(right.coords)[1:]])
        leading = substring(left, 0, left.length - 12)
        trailing = substring(right, 12, right.length)
        bypass = LineString([*leading.coords, *trailing.coords])
        candidate = None
        for tolerance in (0.6, 1.5):
            candidate = bent_line(bypass, RADII.get(first["cls"], 7.0), tolerance)
            if candidate is not None:
                break
        if (candidate is None or candidate.hausdorff_distance(original) > 5
                or roughness(candidate) >= roughness(original) * 0.65
                or not clear_change(net, index, original, first, candidate, context, {i, j, k}, {start, end}, True)):
            continue
        coords = points(candidate)
        coords[0], coords[-1] = net.nodes[start], net.nodes[end]
        for old in (i, j, k):
            net.drop_edge(old)
        net.add_edge(dict(first, a=start, b=end, pts=coords))
        count += 1
    return count


def smooth_approaches(net, context):
    index = spatial_index(net)
    changed = 0
    for i, g in zip(*index[:2]):
        edge = net.edges[i]
        if context.protected(g, edge, topology=False) or {edge["a"], edge["b"]} & net.ring or g.length < 6:
            continue
        score = roughness(g)
        if score < 0.04:
            continue
        radius = RADII.get(edge["cls"], 7.0)
        for tolerance in (1.0, 2.0, 3.5, 5.0, 7.0):
            candidate = bent_line(g, radius, tolerance)
            if candidate is None:
                candidate = bent_line(g, radius * 0.6, tolerance)
            if (candidate is None or candidate.hausdorff_distance(g) > 7
                    or roughness(candidate) >= score * 0.72):
                continue
            if not clear_change(net, index, g, edge, candidate, context, (i,), (edge["a"], edge["b"])):
                continue
            coords = points(candidate)
            coords[0], coords[-1] = net.nodes[edge["a"]], net.nodes[edge["b"]]
            edge["pts"] = coords
            changed += 1
            break
    return changed


def flatten_width_pulses(net, context):
    total = 0
    for _ in range(4):
        changes = []
        for i in net.live():
            edge = net.edges[i]
            a, b = edge["a"], edge["b"]
            if a == b or a in net.ring or b in net.ring or edge.get("rb"):
                continue
            line = net.line(i)
            if line.length >= 40 or context.width_locked(line, edge):
                continue
            arms = []
            for n in (a, b):
                others = [net.edges[k] for k in net.inc[n] if k != i]
                if net.deg(n) == 2:
                    arms.extend(others)
                else:
                    arms.extend(arm for arm in others if arm["cls"] == edge["cls"] and arm["name"]
                                and arm["name"] == edge["name"] and not arm.get("rb"))
            arms = [arm for arm in arms if arm["cls"] == edge["cls"] and arm["name"] == edge["name"]]
            if not arms:
                continue
            narrower = [arm["w"] for arm in arms if edge["w"] - arm["w"] >= 1.5]
            if narrower and all(arm["w"] <= edge["w"] for arm in arms):
                changes.append((edge, max(narrower)))
        for edge, width in changes:
            edge["w"] = width
        total += len(changes)
        if not changes:
            break
    return total


def clean(nodes, edges, ring_nodes, context, walks=None):
    net = Net(nodes, edges, context.rank, ring_nodes)
    stats = Counter(junctions=collapse_junctions(net, context))
    stats.update(prune_corridors(net, context))
    if walks is not None:
        stats["parallel_tails"] = convert_parallel_tails(net, context, walks)
    stats.update(dead_ends(net, context))
    stats["straightened_links"] = straighten_short_links(net, context)
    stats["width_pulses"] = flatten_width_pulses(net, context)
    stats["smoothed"] = smooth_approaches(net, context)
    print("roadclean network", dict(stats), flush=True)
    return nodes, [net.edges[i] for i in net.live()]


def taper_surfaces(nodes, edges, context):
    net = Net(nodes, edges, context.rank, ())
    edge_ids, lines, tree = spatial_index(net)
    widths = {}
    for node, ids in net.inc.items():
        if len(ids) == 3:
            pairs = [(p, q) for p in ids for q in ids if p < q and edges[p]["name"] and edges[p]["name"] == edges[q]["name"]
                     and edges[p]["cls"] == edges[q]["cls"]]
            if len(pairs) != 1:
                continue
            ids = pairs[0]
        if len(ids) != 2:
            continue
        i, j = sorted(ids, key=lambda k: edges[k]["w"])
        narrow, wide = edges[i], edges[j]
        d = wide["w"] - narrow["w"]
        if (d < 1.25 or narrow.get("rb") or wide.get("rb")
                or narrow.get("vs") or wide.get("vs")
                or Point(nodes[node]).distance(context.boundary) < BOUNDARY):
            continue
        widths.setdefault(i, {})[node] = wide["w"]
    result = []
    accepted = 0
    for i, edge in enumerate(edges):
        g = net.line(i)
        surface = g.buffer(edge["w"] * 0.5, quad_segs=4, cap_style="flat")
        targets = widths.get(i, {})
        available = g.length * 0.9 / max(1, len(targets))
        if not targets or available < 3:
            result.append(surface)
        else:
            length = g.length
            tapers = {node: (target, min(available, 4 * (target - edge["w"])))
                      for node, target in targets.items()}
            distances = list(np.linspace(0, length, math.ceil(length / 1.5) + 1))
            for node, (_, taper) in tapers.items():
                distances.append(taper if node == edge["a"] else length - taper)
            sections = []
            for position in sorted(set(distances)):
                width = edge["w"]
                for node, (target, taper) in tapers.items():
                    distance = position if node == edge["a"] else length - position
                    t = max(0, 1 - distance / taper)
                    width += (target - edge["w"]) * t * t * (3 - 2 * t)
                before = g.interpolate(max(0, position - 0.6))
                after = g.interpolate(min(length, position + 0.6))
                dx, dz = after.x - before.x, after.y - before.y
                half = width * 0.5 / (math.hypot(dx, dz) or 1)
                p = g.interpolate(position)
                sections.append(((p.x - dz * half, p.y + dx * half), (p.x + dz * half, p.y - dx * half)))
            strips = [Polygon((a, b, d, c)).buffer(0) for (a, b), (c, d) in zip(sections, sections[1:])]
            tapered = unary_union([surface, *strips])
            added = tapered.difference(surface)
            neighbors = (edge_ids[k] for k in tree.query(added, predicate="dwithin", distance=12))
            blocked = any(j != i and not ({edges[j]["a"], edges[j]["b"]} & {edge["a"], edge["b"]})
                          and lines[j].distance(added) < edges[j]["w"] * 0.5 for j in neighbors)
            if blocked or context.water.intersects(added) or len(context.zones.query(added, predicate="intersects")):
                result.append(surface)
            else:
                result.append(tapered)
                edge["taper"] = [[node, *tapers[node]] for node in sorted(tapers)]
                accepted += len(tapers)
        if "turnaround" in edge:
            node, radius = edge["turnaround"]
            result.append(Point(nodes[node]).buffer(radius, quad_segs=12))
    print("roadclean tapered ends", accepted, flush=True)
    return result


def clip_roundabout_rails(rail_surface, edges, islands):
    if rail_surface.is_empty:
        return rail_surface
    footprint = unary_union([LineString(edge["pts"]).buffer(edge["w"] * 0.5 + 2.0)
                             for edge in edges if edge.get("rb")] + [islands])
    return rail_surface.difference(footprint)
