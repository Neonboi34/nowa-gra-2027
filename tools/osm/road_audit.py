import argparse
from collections import Counter, defaultdict
import gzip
import heapq
import json
import math
from pathlib import Path
import time

import numpy as np
import shapely
from shapely import LineString, Point, Polygon, STRtree


MAJOR = {"motorway", "trunk", "primary", "secondary"}
BORDER = 15
RING_GAP = 10
REACH = 150
CACHE = Path(__file__).resolve().parent / "cache" / "road_audit"
COLORS = {
    "short_stubs": "#ffae42", "long_dead_ends": "#ff5533", "major_dead_ends": "#ff839b",
    "kinks": "#ff3dc8", "zigzags": "#c678ff", "bulges": "#e6aaff", "self_intersections": "#ffffff",
    "tiny_loops": "#ffed55", "parallel_roads": "#4be8ff", "short_junction_edges": "#8faaff",
    "junction_clusters": "#6690ff", "roundabouts": "#ff976f", "close_exits": "#ff633f",
    "redundant_exits": "#ffc288", "alternate_paths": "#77df90", "steep_spans": "#dbdd8c",
    "long_straights": "#b2ffdc", "building_crossings": "#ff3355", "water_crossings": "#34aaff",
    "width_jumps": "#c7a6a6", "disconnected_components": "#99ff32",
}


def read_json(path):
    opener = gzip.open if path.suffix == ".gz" else open
    with opener(path, "rt", encoding="utf-8") as stream:
        return json.load(stream)


def xy(point):
    return [round(point.x, 2), round(point.y, 2)]


def line_parts(geometry):
    if geometry.geom_type == "LineString" and geometry.length > 0:
        yield geometry
    elif hasattr(geometry, "geoms"):
        for part in geometry.geoms:
            yield from line_parts(part)


def average_point(points):
    return Point(np.mean(points, axis=0))


def samples(line, spacing):
    marks = np.linspace(0, line.length, max(1, math.ceil(line.length / spacing)) + 1)
    return marks, shapely.line_interpolate_point(line, marks)


def triangles(flat, origin):
    vertices = np.asarray(flat, dtype=float).reshape(-1, 3, 2) + origin
    polys = shapely.polygons(vertices)
    return polys[shapely.area(polys) > 0]


def load_chunks(directory, region):
    buildings, bridges, walls = [], [], []
    access = defaultdict(list)
    for x, z in region["chunks"]:
        chunk = read_json(directory / "chunks" / f"c_{x}_{z}.json.gz")
        ox, oz = origin = chunk["origin"]
        buildings.extend(Polygon(np.asarray(b["r"]).reshape(-1, 2) + origin).buffer(0)
                         for b in chunk["buildings"] if len(b["r"]) >= 6)
        for name in ("parking", "plots", "fields"):
            access[name].extend(triangles(chunk["layers"].get(name, []), origin))
        for crop in chunk.get("crops", []):
            access["fields"].extend(triangles(crop[2:], origin))
        for prop in chunk.get("props", []):
            if prop[3] == 11:
                access["gates"].append(Point(prop[0] + ox, prop[1] + oz))
            if prop[3] == 35:
                walls.append(Point(prop[0] + ox, prop[1] + oz))
        for x0, z0, x1, z1, width, kind in chunk.get("bridges", []):
            if kind == 0:
                axis = LineString([(ox + x0, oz + z0), (ox + x1, oz + z1)])
                bridges.append(axis.buffer(width / 2 + 1, cap_style="square"))
    access["buildings"] = buildings
    return buildings, bridges, walls, access


class Audit:
    def __init__(self, region, roads):
        self.edges = roads["edges"]
        self.nodes = np.asarray(roads["nodes"])
        self.points = shapely.points(self.nodes)
        self.play = Polygon(np.asarray(region["boundary"]).reshape(-1, 2)) if region.get("boundary") else shapely.box(*region["bounds"])
        self.boundary = self.play.boundary
        self.lines = [LineString(edge["pts"]) for edge in self.edges]
        clipped = shapely.intersection(self.lines, self.play)
        self.parts = {i: parts for i, g in enumerate(clipped) if (parts := list(line_parts(g)))}
        self.length = {i: self.lines[i].length for i in self.parts}
        self.adj = defaultdict(list)
        self.directed = defaultdict(list)
        for i in self.parts:
            edge = self.edges[i]
            a, b = edge["a"], edge["b"]
            self.adj[a].append((b, i))
            self.adj[b].append((a, i))
            if not self.play.covers(self.lines[i]):
                continue
            if edge["ow"] >= 0:
                self.directed[a].append((b, i))
            if edge["ow"] <= 0:
                self.directed[b].append((a, i))
        self.findings = {name: [] for name in COLORS}
        self.stats = {
            "exported_edges": len(self.edges), "exported_nodes": len(self.nodes),
            "active_edges": len(self.parts), "active_nodes": len(self.adj),
            "playable_road_km": round(sum(p.length for parts in self.parts.values() for p in parts) / 1000, 3),
            "active_edge_classes": dict(Counter(self.edges[i]["cls"] for i in self.parts)),
            "degree": dict(sorted(Counter(map(len, self.adj.values())).items())),
        }

    def add(self, category, point, **values):
        self.findings[category].append({"position": xy(point), **values})

    def topology(self, access, roads):
        limits = {"buildings": 10, "gates": 8, "parking": 7, "plots": 6, "fields": 4}
        access["parking"].extend(Point(p[:2]) for p in roads.get("parking", []))
        trees = {name: STRtree(access[name]) for name in limits}
        classified = Counter()
        for node, links in self.adj.items():
            if len(links) != 1:
                continue
            point = self.points[node]
            if not self.play.contains(point) or self.boundary.distance(point) <= BORDER:
                classified["border_or_outside"] += 1
                continue
            edge_id = links[0][1]
            edge = self.edges[edge_id]
            hits = [name for name, limit in limits.items() if len(trees[name].query(
                point, predicate="dwithin", distance=limit + edge["w"] / 2))]
            if hits:
                classified["access"] += 1
                classified.update(hits)
                continue
            seen = set()
            length = 0
            branch = []
            at = node
            while edge_id not in seen:
                seen.add(edge_id)
                branch.append(edge_id)
                length += self.length[edge_id]
                e = self.edges[edge_id]
                at = e["b"] if e["a"] == at else e["a"]
                if len(self.adj[at]) != 2:
                    break
                edge_id = next(i for _, i in self.adj[at] if i != edge_id)
            detail = dict(node=node, edge=links[0][1], cls=edge["cls"], length_m=round(length, 2), branch=branch)
            self.add("short_stubs" if length < 30 else "long_dead_ends", point, **detail)
            classes = sorted({self.edges[i]["cls"] for i in branch} & MAJOR)
            if classes:
                self.add("major_dead_ends", point, **detail, major_classes=classes)
        self.stats["dead_end_exclusions"] = dict(classified)
        self.components()
        junctions = [n for n, links in self.adj.items() if len(links) >= 3 and self.play.covers(self.points[n])]
        jset = set(junctions)
        for i in self.parts:
            e = self.edges[i]
            if self.length[i] < 8 and e["a"] in jset and e["b"] in jset:
                self.add("short_junction_edges", self.lines[i].interpolate(0.5, normalized=True), edge=i,
                         length_m=round(self.length[i], 2), ring=bool(e.get("rb")))
        jpts = self.points[junctions]
        tree = STRtree(jpts)
        groups = {}
        for n, pt in zip(junctions, jpts):
            near = tuple(sorted(junctions[i] for i in tree.query(pt, predicate="dwithin", distance=20)))
            if len(near) >= 3:
                groups.setdefault(near, n)
        membership = defaultdict(list)
        for group, center in sorted(groups.items(), key=lambda item: (-len(item[0]), item[0])):
            if any(set(group).issubset(other) for other in membership[group[0]]):
                continue
            for n in group:
                membership[n].append(group)
            self.add("junction_clusters", self.points[center], nodes=list(group), count=len(group))
        for node, links in self.adj.items():
            if len(links) != 2 or not self.play.covers(self.points[node]):
                continue
            i, j = (link[1] for link in links)
            w, v = sorted([self.edges[i]["w"], self.edges[j]["w"]])
            if v - w >= 3 and v >= 1.5 * w:
                self.add("width_jumps", self.points[node], node=node, edges=[i, j], widths_m=[w, v])

    def components(self):
        unseen = set(self.adj)
        components = []
        while unseen:
            start = min(unseen)
            queue = [start]
            unseen.remove(start)
            edges = set()
            for node in queue:
                for other, i in self.adj[node]:
                    edges.add(i)
                    if other in unseen:
                        unseen.remove(other)
                        queue.append(other)
            length = sum(p.length for i in edges for p in self.parts[i])
            components.append((length, queue, sorted(edges)))
        components.sort(reverse=True)
        self.stats["components"] = len(components)
        self.stats["largest_component_km"] = round(components[0][0] / 1000, 3) if components else 0
        for length, nodes, edges in components[1:]:
            longest = max((p for i in edges for p in self.parts[i]), key=lambda p: p.length)
            self.add("disconnected_components", longest.interpolate(0.5, normalized=True),
                     nodes=len(nodes), edges=edges, length_m=round(length, 2))


def signed_turn(v1, v2):
    cross = v1[:, 0] * v2[:, 1] - v1[:, 1] * v2[:, 0]
    return np.degrees(np.arctan2(cross, np.sum(v1 * v2, axis=1)))


def peak_runs(indices, strengths, gap=1):
    for run in np.split(indices, np.flatnonzero(np.diff(indices) > gap) + 1):
        if len(run):
            yield int(run[np.argmax(strengths[run])])


def shape_checks(audit):
    parallels = []
    for i, parts in audit.parts.items():
        edge = audit.edges[i]
        if edge.get("rb"):
            continue
        if not audit.lines[i].is_simple:
            original = audit.lines[i]
            ring = shapely.get_coordinates(original)
            segments = shapely.linestrings(np.stack([ring[:-1], ring[1:]], axis=1))
            left, right = STRtree(segments).query(segments, predicate="intersects")
            seen = set()
            for a, b in zip(left, right):
                if b <= a:
                    continue
                hit = segments[a].intersection(segments[b])
                if hit.length == 0 and (b == a + 1 or (original.is_closed and a == 0 and b == len(segments) - 1)):
                    continue
                pt = hit.representative_point()
                if not pt.is_empty and audit.play.covers(pt) and tuple(xy(pt)) not in seen:
                    seen.add(tuple(xy(pt)))
                    audit.add("self_intersections", pt, edge=i, overlap_m=round(hit.length, 2))
        if audit.lines[i].is_closed and audit.length[i] <= 60:
            audit.add("tiny_loops", parts[0].interpolate(0.5, normalized=True), edges=[i],
                      length_m=round(audit.length[i], 2))
        for part in parts:
            if part.length >= 30:
                parallels.append((i, part))
            marks, points = samples(part, 2)
            coords = shapely.get_coordinates(points)
            offset = 2
            if len(coords) >= 2 * offset + 1:
                turns = signed_turn(coords[offset:-offset] - coords[:-2 * offset],
                                    coords[2 * offset:] - coords[offset:-offset])
                strength = np.abs(turns)
                for k in peak_runs(np.flatnonzero(strength > 60), strength):
                    audit.add("kinks", points[k + offset], edge=i, turn_deg=round(float(strength[k]), 1))
                peaks = sorted(k for sign in (-1, 1)
                               for k in peak_runs(np.flatnonzero(sign * turns >= 25), strength))
                for a, b in zip(peaks, peaks[1:]):
                    distance = marks[b] - marks[a]
                    if turns[a] * turns[b] < 0 and 4 <= distance <= 24:
                        audit.add("zigzags", points[(a + b) // 2 + offset], edge=i,
                                  turns_deg=[round(float(turns[k]), 1) for k in (a, b)], gap_m=round(float(distance), 1))
            if part.length >= 34:
                half = round(15 / (marks[1] - marks[0]))
                left, center, right = coords[2:-2 * half], coords[half + 2:-half], coords[2 * half + 2:]
                baseline = np.linalg.norm(right - left, axis=1)
                midpoint = shapely.points(center)
                chords = shapely.linestrings(np.stack([left, right], axis=1))
                excursion = shapely.distance(midpoint, chords)
                entry = left - coords[:-2 * half - 2]
                leave = right - coords[2 * half:-2]
                aligned = np.abs(signed_turn(entry, leave)) <= 25
                for k in peak_runs(np.flatnonzero((excursion >= 5) & (baseline >= 15) & aligned), excursion, gap=3):
                    audit.add("bulges", points[k + half + 2], edge=i, offset_m=round(float(excursion[k]), 2))
            simple = shapely.get_coordinates(part.simplify(1))
            lengths = np.linalg.norm(np.diff(simple, axis=0), axis=1)
            for k in np.flatnonzero(lengths >= 250):
                audit.add("long_straights", average_point(simple[k:k + 2]), edge=i, length_m=round(float(lengths[k]), 2))
    parallel_checks(audit, parallels)


def parallel_checks(audit, parts):
    lines = [p for _, p in parts]
    tree = STRtree(lines)
    best = {}
    for a, (i, line) in enumerate(parts):
        for b in tree.query(line, predicate="dwithin", distance=15):
            j, other = parts[b]
            if b <= a or i == j:
                continue
            short, long = sorted((line, other), key=lambda g: g.length)
            marks, pts = samples(short, 4)
            on_long = shapely.line_locate_point(long, pts)
            nearest = shapely.line_interpolate_point(long, on_long)
            distance = shapely.distance(pts, nearest)
            along_short = shapely.get_coordinates(shapely.line_interpolate_point(short, marks + 2))
            along_short -= shapely.get_coordinates(shapely.line_interpolate_point(short, marks - 2))
            along_long = shapely.get_coordinates(shapely.line_interpolate_point(long, on_long + 2))
            along_long -= shapely.get_coordinates(shapely.line_interpolate_point(long, on_long - 2))
            norm = np.linalg.norm(along_short, axis=1) * np.linalg.norm(along_long, axis=1)
            parallel = np.abs(np.sum(along_short * along_long, axis=1)) >= math.cos(math.radians(20)) * norm
            inside = (on_long > 0.1) & (on_long < long.length - 0.1)
            keep = np.flatnonzero((distance <= 15) & parallel & inside)
            runs = np.split(keep, np.flatnonzero(np.diff(keep) > 1) + 1)
            run = max(runs, key=len)
            span = marks[run[-1]] - marks[run[0]] if len(run) else 0
            if span < max(30, 0.5 * short.length):
                continue
            key = tuple(sorted((i, j)))
            if key not in best or span > best[key][0]:
                best[key] = (span, pts[run[len(run) // 2]], float(np.median(distance[run])))
    for (i, j), (span, point, gap) in sorted(best.items()):
        audit.add("parallel_roads", point, edges=[i, j], parallel_m=round(span, 2), median_gap_m=round(gap, 2),
                  classes=[audit.edges[k]["cls"] for k in (i, j)])

def reachable(audit, graph, start, limit, blocked, skip_edge=None):
    best = {start: (0.0, ())}
    queue = [(0.0, start, ())]
    while queue:
        distance, node, path = heapq.heappop(queue)
        if distance != best[node][0]:
            continue
        for other, i in graph[node]:
            cost = distance + audit.length[i]
            if i != skip_edge and other not in blocked and cost <= limit and cost < best.get(other, (math.inf,))[0]:
                new_path = path + (i,)
                best[other] = cost, new_path
                heapq.heappush(queue, (cost, other, new_path))
    return best


def roundabouts(audit, roads, gap):
    ring_ids = {i for i in audit.parts if audit.edges[i].get("rb")}
    ring_nodes = {audit.edges[i][key] for i in ring_ids for key in ("a", "b")}
    by_class = defaultdict(list)
    for x, z, radius, width in roads.get("islands", []):
        center = Point(x, z)
        ids = sorted(i for i in ring_ids if abs(audit.points[audit.edges[i]["a"]].distance(center) - radius) < 0.1
                     and abs(audit.points[audit.edges[i]["b"]].distance(center) - radius) < 0.1)
        if not ids:
            continue
        nodes = sorted({audit.edges[i]["a"] for i in ids})
        exits = {}
        for node in nodes:
            for other, i in audit.directed[node]:
                if i not in ring_ids:
                    exits.setdefault(node, []).append((other, i))
        coverage = {}
        for node, arms in exits.items():
            coverage[node] = set()
            for other, i in arms:
                if other not in ring_nodes and audit.length[i] <= REACH:
                    coverage[node].update(reachable(audit, audit.directed, other,
                                                    REACH - audit.length[i], ring_nodes))
        angles = {n: math.atan2(audit.nodes[n][1] - z, audit.nodes[n][0] - x) for n in exits}
        order = sorted(exits, key=angles.get)
        close, redundant = 0, 0
        for k, a in enumerate(order):
            for b in order[k + 1:]:
                delta = angles[b] - angles[a]
                arc = radius * min(delta, 2 * math.pi - delta)
                detail = dict(center=[x, z], nodes=[a, b], arc_m=round(arc, 2))
                point = audit.points[a]
                if arc < gap:
                    close += 1
                    audit.add("close_exits", point, **detail)
                if coverage[a] and coverage[a] == coverage[b]:
                    redundant += 1
                    audit.add("redundant_exits", point, **detail, reachable_nodes=sorted(coverage[a]))
        cls = audit.edges[ids[0]]["cls"]
        by_class[cls].append(radius)
        audit.add("roundabouts", center, cls=cls, radius_m=radius, width_m=width, ring_edges=ids,
                  attachment_nodes=len(nodes), exits=len(exits), outbound_arms=sum(map(len, exits.values())),
                  exits_by_node={n: [i for _, i in arms] for n, arms in exits.items()},
                  close_pairs=close, redundant_pairs=redundant)
    audit.stats["roundabout_radii_by_class"] = {
        cls: {"count": len(radii), "min_m": min(radii), "median_m": float(np.median(radii)), "max_m": max(radii)}
        for cls, radii in sorted(by_class.items())
    }


def path_checks(audit):
    graph = defaultdict(list)
    for a, links in audit.directed.items():
        for b, i in links:
            if a != b and not audit.edges[i].get("rb"):
                graph[a].append((b, i))
    for start in sorted(graph):
        branches = list(graph[start])
        if len(branches) < 2:
            continue
        paths = defaultdict(list)
        for neighbor, i in branches:
            if audit.length[i] > REACH:
                continue
            for end, (cost, tail) in reachable(audit, graph, neighbor, REACH - audit.length[i], {start}).items():
                paths[end].append((cost + audit.length[i], (i,) + tail))
        for end, options in paths.items():
            options.sort()
            for index, (distance, first) in enumerate(options):
                for longer, second in options[index + 1:]:
                    if not set(first).isdisjoint(second):
                        continue
                    nodes = [{audit.edges[i][k] for i in path for k in ("a", "b")} for path in (first, second)]
                    if nodes[0] & nodes[1] != {start, end}:
                        continue
                    if longer <= 1.25 * distance:
                        audit.add("alternate_paths", average_point(audit.nodes[[start, end]]),
                                  nodes=[start, end], paths=[first, second],
                                  lengths_m=[round(distance, 2), round(longer, 2)])
                        break
                else:
                    continue
                break
    entries = audit.findings["alternate_paths"]
    audit.stats["alternate_path_unordered_pairs"] = len({tuple(sorted(f["nodes"])) for f in entries})


def loop_checks(audit):
    graph = defaultdict(list)
    candidates = []
    for i, length in audit.length.items():
        edge = audit.edges[i]
        a, b = edge["a"], edge["b"]
        if a != b and length < 60 and not edge.get("rb") and audit.play.covers(audit.lines[i]):
            graph[a].append((b, i))
            graph[b].append((a, i))
            candidates.append((a, b, i))
    cycles = set()
    for a, b, i in candidates:
        replacement = reachable(audit, graph, a, 60 - audit.length[i], set(), skip_edge=i).get(b)
        if replacement is None:
            continue
        length, path = replacement
        ids = tuple(sorted((i,) + path))
        if ids in cycles:
            continue
        cycles.add(ids)
        longest = max(ids, key=audit.length.get)
        audit.add("tiny_loops", audit.lines[longest].interpolate(0.5, normalized=True),
                  edges=list(ids), length_m=round(length + audit.length[i], 2))


def crossing_checks(audit, directory, buildings, bridges, walls):
    bt = STRtree(buildings)
    path = directory / "water.json.gz"
    audit.stats["source_water_checked"] = path.exists()
    waters = []
    if path.exists():
        data = read_json(path)
        for river in data["rivers"]:
            pts = np.asarray(river["pts"])
            widths = np.asarray(river.get("ws", [river["w"]] * len(pts)))
            if len(pts) < 2:
                continue
            segments = shapely.linestrings(np.stack([pts[:-1], pts[1:]], axis=1))
            widths = np.maximum(0.1, (widths[:-1] + widths[1:]) / 4)
            waters.extend(shapely.buffer(segments, widths, quad_segs=3))
        waters.extend(Polygon(lake["ring"], lake.get("holes", [])).buffer(0) for lake in data["lakes"])
    wt, br, cw = STRtree(waters), STRtree(bridges), STRtree(walls)
    supported = Counter()
    for i, parts in audit.parts.items():
        for part in parts:
            for k in bt.query(part, predicate="intersects"):
                hit = part.intersection(buildings[k])
                if hit.length >= 1:
                    audit.add("building_crossings", hit.representative_point(), edge=i, building=int(k),
                              overlap_m=round(hit.length, 2), cls=audit.edges[i]["cls"])
            hits = wt.query(part, predicate="intersects")
            if not len(hits):
                continue
            pieces = [part.intersection(waters[k]) for k in hits]
            merged = shapely.line_merge(shapely.union_all(pieces))
            for section in line_parts(merged):
                if section.length < 2:
                    continue
                point = section.interpolate(0.5, normalized=True)
                if len(br.query(point, predicate="intersects")):
                    supported["bridge"] += 1
                elif len(cw.query(point, predicate="dwithin", distance=audit.edges[i]["w"] / 2 + 5)):
                    supported["culvert"] += 1
                else:
                    audit.add("water_crossings", point, edge=i, overlap_m=round(section.length, 2),
                              cls=audit.edges[i]["cls"])
    audit.stats["supported_water_spans"] = dict(supported)


def terrain(audit, directory, region):
    meta = region.get("terrain")
    if meta is None:
        audit.stats["terrain"] = None
        return
    cell = meta["cell"]
    origin = np.asarray(meta["origin"])
    grid = np.fromfile(directory / meta["file"], dtype="<f4").reshape(meta["h"], meta["w"])
    xs = origin[0] + np.arange(meta["w"]) * cell
    zs = origin[1] + np.arange(meta["h"]) * cell
    shapely.prepare(audit.play)
    inside = shapely.intersects_xy(audit.play, xs[None, :], zs[:, None])
    playable_heights = grid[inside]
    grades, weights = [], []
    for i, parts in audit.parts.items():
        steepest = None
        for part in parts:
            marks, points = samples(part, cell)
            fx, fz = ((shapely.get_coordinates(points) - origin) / cell).T
            ix = np.clip(np.floor(fx).astype(int), 0, meta["w"] - 2)
            iz = np.clip(np.floor(fz).astype(int), 0, meta["h"] - 2)
            tx, tz = fx - ix, fz - iz
            covered = (tx >= 0) & (tx <= 1) & (tz >= 0) & (tz <= 1)
            h00, h10 = grid[iz, ix], grid[iz, ix + 1]
            h01, h11 = grid[iz + 1, ix], grid[iz + 1, ix + 1]
            h = np.where(tx + tz <= 1, h00 + (h10 - h00) * tx + (h01 - h00) * tz,
                         h11 + (h01 - h11) * (1 - tx) + (h10 - h11) * (1 - tz))
            dist = np.diff(marks)
            pct = np.abs(np.diff(h)) / dist * 100
            valid = covered[:-1] & covered[1:] & (dist >= 1)
            grades.extend(pct[valid])
            weights.extend(dist[valid])
            if valid.any():
                k = int(np.argmax(np.where(valid, pct, -1)))
                if steepest is None or pct[k] > steepest[0]:
                    steepest = pct[k], part.interpolate((marks[k] + marks[k + 1]) / 2)
        if steepest and steepest[0] >= 5:
            audit.add("steep_spans", steepest[1], edge=i, grade_pct=round(float(steepest[0]), 2))
    bounds = [round(float(f(playable_heights)), 3) for f in (np.min, np.max)] if playable_heights.size else None
    stats = {"playable_height_m": bounds, "relief_m": round(bounds[1] - bounds[0], 3) if bounds else None,
             "grid_height_m": [round(float(f(grid)), 3) for f in (np.min, np.max)], "samples": len(grades)}
    if grades:
        order = np.argsort(grades)
        grades = np.asarray(grades)[order]
        weights = np.asarray(weights)[order]
        cumulative = np.cumsum(weights)
        stats.update({"sampled_km": round(float(cumulative[-1]) / 1000, 3),
                      "grade_percentiles": {p: round(float(grades[min(len(grades) - 1, np.searchsorted(
                          cumulative, p / 100 * cumulative[-1]))]), 3) for p in (50, 75, 90, 95, 99, 100)},
                      "length_pct_below_grade": {
                          p: round(float(weights[grades < p].sum() / cumulative[-1] * 100), 2) for p in (0.5, 1, 2, 5)}})
    audit.stats["terrain"] = stats


def draw_png(directory, audit, bounds, buildings):
    from PIL import Image, ImageDraw

    cache = CACHE / directory.name
    cache.mkdir(parents=True, exist_ok=True)
    btree = STRtree(buildings)
    views = [("overview", bounds, None)]
    rankings = [("roundabouts", "redundant_pairs"), ("parallel_roads", "parallel_m"),
                ("major_dead_ends", "length_m"), ("kinks", "turn_deg"), ("steep_spans", "grade_pct")]
    for name, field in rankings:
        if audit.findings[name]:
            finding = max(audit.findings[name], key=lambda f: f[field])
            x, z = finding["position"]
            half = 170
            views.append((name, (x - half, z - half, x + half, z + half), finding))
    for name, (x0, z0, x1, z1), focus in views:
        scale = (1100 if focus is None else 680) / max(x1 - x0, z1 - z0)
        width = math.ceil((x1 - x0) * scale)
        height = math.ceil((z1 - z0) * scale)
        img = Image.new("RGB", (max(width, 420), height + 152), "#172228")
        draw = ImageDraw.Draw(img)

        def px(x, z):
            return ((x - x0) * scale, (z - z0) * scale)

        view = shapely.box(x0, z0, x1, z1)
        if focus is not None:
            for i in btree.query(view):
                for poly in shapely.get_parts(buildings[i]):
                    draw.polygon([px(*p) for p in poly.exterior.coords], fill="#39494b")
        for parts in audit.parts.values():
            for part in parts:
                if view.intersects(part):
                    draw.line([px(*p) for p in part.coords], fill="#667a83", width=2 if focus else 1)
        for category, entries in audit.findings.items():
            for entry in entries:
                x, z = entry["position"]
                if x0 <= x <= x1 and z0 <= z <= z1:
                    u, v = px(x, z)
                    r = 3 if focus else 2
                    draw.ellipse((u - r, v - r, u + r, v + r), fill=COLORS[category])
        if focus is not None:
            u, v = px(*focus["position"])
            draw.ellipse((u - 10, v - 10, u + 10, v + 10), outline="white", width=2)
        draw.rectangle((0, height, img.width, img.height), fill="#101819")
        label = f"{directory.name} | {name.replace('_', ' ')} | north up | {1 / scale:.2f} m/px"
        if focus:
            label += f" | ({focus['position'][0]:.1f}, {focus['position'][1]:.1f})"
        draw.text((8, height + 5), label, fill="white")
        for i, (category, color) in enumerate(COLORS.items()):
            x = 8 + (i % 3) * ((img.width - 12) // 3)
            z = height + 25 + (i // 3) * 17
            draw.rectangle((x, z + 4, x + 7, z + 11), fill=color)
            draw.text((x + 11, z), category.replace("_", " "), fill="white")
        img.save(cache / f"{name}.png")
    print(f"PNG: {cache}")


def main():
    parser = argparse.ArgumentParser(description="Audit the generated road network in game metres.")
    parser.add_argument("region_dir", type=Path)
    parser.add_argument("--png", action="store_true")
    parser.add_argument("--json", type=Path, dest="output")
    parser.add_argument("--exit-gap", type=float, default=RING_GAP, help="Close roundabout exit spacing in metres")
    args = parser.parse_args()
    if not math.isfinite(args.exit_gap) or args.exit_gap <= 0:
        parser.error("--exit-gap must be positive and finite")
    start = time.perf_counter()
    region = read_json(args.region_dir / "region.json")
    roads = read_json(args.region_dir / "roads.json")
    audit = Audit(region, roads)
    buildings, bridges, walls, access = load_chunks(args.region_dir, region)
    audit.topology(access, roads)
    shape_checks(audit)
    roundabouts(audit, roads, args.exit_gap)
    path_checks(audit)
    loop_checks(audit)
    crossing_checks(audit, args.region_dir, buildings, bridges, walls)
    terrain(audit, args.region_dir, region)
    counts = {name: len(entries) for name, entries in audit.findings.items()}
    if args.png:
        draw_png(args.region_dir, audit, region["bounds"], buildings)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        result = {"region": region["id"], "thresholds": {"border_m": BORDER, "exit_arc_m": args.exit_gap,
                  "route_reach_m": REACH}, "statistics": audit.stats, "counts": counts, "findings": audit.findings}
        with args.output.open("w", encoding="utf-8") as stream:
            json.dump(result, stream, indent=2, allow_nan=False)
            stream.write("\n")
    stats = audit.stats
    print(f"{region['id']}: {stats['active_edges']} active edges, {stats['active_nodes']} active nodes,"
          f" {stats['playable_road_km']:.3f} km inside region")
    for group in (list(counts)[:7], list(counts)[7:14], list(counts)[14:]):
        print(" | ".join(f"{key}: {counts[key]}" for key in group))
    print("Degree:", stats["degree"], "| Components:", stats["components"],
          "| Dead-end exclusions:", stats["dead_end_exclusions"])
    if stats["terrain"]:
        print("Terrain:", stats["terrain"])
    print(f"Runtime: {time.perf_counter() - start:.2f} s")


if __name__ == "__main__":
    main()
