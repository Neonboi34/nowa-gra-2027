import math
import random
from collections import Counter, defaultdict

from shapely import STRtree, line_merge, unary_union
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import polygonize

LV, WOOD, MV, HV, POLE_TRANSFORMER, TOWER, KIOSK, SUBSTATION = range(8)
NAMES = ("lv_concrete", "lv_wood", "mv", "hv", "pole_transformer", "tower", "kiosk", "substation")
SPACING = {LV: (25, 40), MV: (40, 60), HV: (80, 120)}
CLEARANCE = (0.45, 0.4, 0.55, 3.2, 1.65, 2.7, 2.8, 8.6)
WIRE_REACH = {MV: 1.65, HV: 4.25}
RESIDENTIAL = {"house", "farm", "kamienica", "blok"}


def voltage(tags):
    values = (v.strip() for v in str(tags.get("voltage", "")).split(";"))
    return max((int(v) for v in values if v.isascii() and v.isdecimal()), default=0)


def line_kind(tags):
    volts = voltage(tags)
    if volts >= 60000 or (not volts and tags["power"] == "line"):
        return HV
    return MV if volts > 1000 else LV


def lines(geom):
    if geom.geom_type == "LineString" and not geom.is_empty:
        yield geom
    elif hasattr(geom, "geoms"):
        for member in geom.geoms:
            yield from lines(member)


def source_outline(el, project, linear):
    def coords(geometry):
        return [project(p["lat"], p["lon"]) for p in geometry]

    if el["type"] == "relation":
        rings = defaultdict(list)
        for member in el["members"]:
            points = coords(member["geometry"])
            if len(points) >= 2:
                rings[member["role"] or "outer"].append(LineString(points))
        outer = unary_union(list(polygonize(rings["outer"])))
        return outer.difference(unary_union(list(polygonize(rings["inner"]))))
    points = coords(el.get("geometry", []))
    if not linear and len(points) > 3 and points[0] == points[-1]:
        return Polygon(points).buffer(0)
    return LineString(points) if len(points) >= 2 else LineString()


def source(elements, mapper, project, play):
    routes, supports, sites = defaultdict(list), [], []
    for el in elements:
        tags = el.get("tags", {})
        power = tags.get("power")
        if power not in {"line", "minor_line", "pole", "tower", "portal", "substation", "transformer"}:
            continue
        if tags.get("location") in {"underground", "underwater"}:
            continue
        if el["type"] == "node":
            point = Point(mapper.pt(*project(el["lat"], el["lon"])))
        else:
            linear = power in {"line", "minor_line"}
            outline = source_outline(el, project, linear)
            if outline.is_empty:
                continue
            geometry = mapper.geom(outline)
            if linear:
                routes[line_kind(tags)].extend(lines(geometry.intersection(play)))
                continue
            point = geometry.representative_point()
        if not play.covers(point):
            continue
        if power in {"pole", "tower", "portal"}:
            volts = voltage(tags)
            kind = (HV if volts >= 60000 else MV if volts > 1000 else LV) if volts else None
            fallback = HV if power in {"tower", "portal"} else LV
            supports.append((point, kind, fallback, tags.get("material") == "wood"))
        elif power in {"substation", "transformer"}:
            if power == "substation":
                kind = SUBSTATION if (voltage(tags) >= 60000 or tags.get("substation") == "transmission"
                                      or el["type"] != "node" and geometry.area >= 150) else KIOSK
            else:
                kind = POLE_TRANSFORMER if tags.get("location") in {"pole", "overhead"} else KIOSK
            sites.append((point, kind))
    return routes, supports, sites


class Network:
    def __init__(self, play, obstacles, roofs, seed):
        self.play = play
        self.obstacles = [STRtree(getattr(g, "geoms", (g,))) for g in obstacles if not g.is_empty]
        self.roofs = STRtree(roofs)
        self.obstacles.append(self.roofs)
        self.rng = random.Random(seed)
        self.poles, self.spans, self.sites = [], [], []
        self.grid = defaultdict(list)
        self.links = set()

    def nearby(self, point):
        x, z = math.floor(point.x / 16), math.floor(point.y / 16)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                yield from self.grid[x + dx, z + dz]

    def clear(self, point, kind):
        area = point.buffer(CLEARANCE[kind] + 0.2, quad_segs=8)
        return self.play.covers(area) and not any(
            len(index.query(area, predicate="intersects")) for index in self.obstacles
        )

    def add(self, point, yaw, kind):
        point = Point(round(point.x, 3), round(point.y, 3))
        for pos, index, available, other in self.nearby(point):
            distance = pos.distance(point)
            if available and kind == other and distance < 1:
                return index
            if distance < CLEARANCE[kind] + CLEARANCE[other] + 0.6:
                return None
        if not self.clear(point, kind):
            return None
        pole = kind <= HV
        entries = self.poles if pole else self.sites
        index = len(entries) if pole else None
        entries.append([point.x, point.y, round(yaw, 5), kind])
        self.grid[math.floor(point.x / 16), math.floor(point.y / 16)].append((point, index, pole, kind))
        return index if pole else len(entries) - 1

    def trace(self, route, kind, homes=None, wood=False, anchors=()):
        low, high = SPACING[kind]
        if route.length < 8 and not anchors:
            return []
        spacing = self.rng.uniform(low, high)
        stops = dict(anchors)
        distances = sorted({0.0, route.length, *stops})
        targets = [0.0]
        for start, end in zip(distances, distances[1:]):
            count = max(1, round((end - start) / spacing))
            targets.extend(start + i * (end - start) / count for i in range(1, count))
            targets.append(end)
        if anchors:
            clearance = 2 * CLEARANCE[kind] + 0.6
            nearest, furthest = min(stops), max(stops)
            if 0 < nearest < clearance:
                targets.pop(0)
            if 0 < route.length - furthest < clearance:
                targets.pop()
        prev, added = None, []
        for i, distance in enumerate(targets):
            step_before = distance - targets[i - 1] if i else spacing
            step_after = targets[i + 1] - distance if i + 1 < len(targets) else spacing
            step = min(step_before, step_after)
            found = None
            anchor = stops.get(distance)
            support_kind = WOOD if kind == LV and (anchor[1] if anchor else wood) else kind
            for shift in (0, -0.12, 0.12, -0.24, 0.24, -0.36, 0.36):
                offset = distance + shift * step
                if not 0 <= offset <= route.length:
                    continue
                point = anchor[0] if anchor and shift == 0 else route.interpolate(offset)
                if homes is not None and not len(homes.query(point, predicate="dwithin", distance=30)):
                    continue
                before, after = route.interpolate(max(0, offset - 1)), route.interpolate(offset + 1)
                yaw = math.atan2(after.x - before.x, after.y - before.y) % math.pi
                found = self.add(point, yaw, support_kind)
                if found is not None:
                    added.append(found)
                    break
            if found is None:
                if not anchors:
                    prev = None
                continue
            if prev is not None and prev != found:
                chord = LineString([self.poles[j][:2] for j in (prev, found)])
                link = (*sorted((prev, found)), kind)
                wire = chord.buffer(WIRE_REACH[kind]) if kind in WIRE_REACH else chord
                if (chord.length <= high * 1.25 and self.play.covers(chord)
                        and not len(self.roofs.query(wire, predicate="intersects"))
                        and link not in self.links):
                    self.links.add(link)
                    self.spans.append([prev, found, kind])
            prev = found
        return added

    def place_site(self, center, kind, reach):
        phase = self.rng.uniform(0, math.tau)
        for radius in (0, 4, 8, 14, 22, 32, 46, 64):
            if radius > reach:
                break
            for i in range(12 if radius else 1):
                angle = phase + i * math.tau / 12
                point = Point(center.x + radius * math.cos(angle), center.y + radius * math.sin(angle))
                if self.add(point, angle, kind) is not None:
                    return True
        return False


def frontage(network, edges, buildings, mapped_lv):
    homes = STRtree([Point(b["c"]) for b in buildings if b["k"] in RESIDENTIAL])
    mapped = STRtree(mapped_lv)
    for edge in edges:
        if edge.get("br") or edge.get("tn"):
            continue
        street = LineString(edge["pts"])
        if street.length < 18 or len(homes.query(street, predicate="dwithin", distance=34)) < 2:
            continue
        if len(mapped.query(street, predicate="dwithin", distance=20)):
            continue
        wood = network.rng.random() < 0.23
        offsets = [street.offset_curve(side * (edge["w"] * 0.5 + gap), join_style="bevel")
                   for side in (-1, 1) for gap in (2.1, 3.6, 5.2)]
        choices = [(len(homes.query(route, predicate="dwithin", distance=24)), route)
                   for geom in offsets for route in lines(geom)]
        for _, route in sorted(choices, key=lambda row: row[0], reverse=True):
            count = len(network.spans)
            network.trace(route, LV, homes, wood)
            if len(network.spans) > count:
                break
    return homes


def connect_site(network):
    site = network.sites[-1]
    center = Point(site[:2])
    candidates = [(center.distance(point), index) for point, index, available, kind in network.nearby(center)
                  if available and kind in (LV, WOOD) and 6 <= center.distance(point) <= 38]
    for _, index in sorted(candidates):
        x, z = network.poles[index][:2]
        chord = LineString([site[:2], (x, z)])
        if not network.play.covers(chord) or len(network.roofs.query(chord, predicate="intersects")):
            continue
        site[2] = round(math.atan2(x - center.x, z - center.y) % math.pi, 5)
        network.spans.append([index, len(network.poles), LV])
        network.poles.append(site)
        return


def intervals(a, b, chunk_size):
    cuts = {0.0, 1.0}
    for lo, hi in zip(a, b):
        for index in range(math.floor(min(lo, hi) / chunk_size) + 1, math.ceil(max(lo, hi) / chunk_size)):
            cuts.add((index * chunk_size - lo) / (hi - lo))
    cuts = sorted(cuts)
    for start, end in zip(cuts, cuts[1:]):
        if end - start < 1e-10:
            continue
        mid = (start + end) / 2
        key = tuple(math.floor((lo + (hi - lo) * mid) / chunk_size) for lo, hi in zip(a, b))
        yield key, start, end


def buckets(network, poles, chunk_size):
    chunks = defaultdict(lambda: {"poles": [], "sites": [], "ends": [], "spans": []})
    end_refs = defaultdict(dict)

    def local(record, key):
        x, z, yaw, kind = record
        return [round(x - key[0] * chunk_size, 3), round(z - key[1] * chunk_size, 3), yaw, kind]

    for label, records in (("poles", poles), ("sites", network.sites)):
        for record in records:
            key = tuple(math.floor(v / chunk_size) for v in record[:2])
            chunks[key][label].append(local(record, key))
    for a, b, kind in network.spans:
        for key, start, end in intervals(network.poles[a][:2], network.poles[b][:2], chunk_size):
            chunk = chunks[key]
            refs = end_refs[key]
            for pole in (a, b):
                if pole not in refs:
                    refs[pole] = len(chunk["ends"])
                    chunk["ends"].append(local(network.poles[pole], key))
            chunk["spans"].append([refs[a], refs[b], kind, start, end])
    return chunks


def mapped_network(network, routes, supports):
    merged_routes, kinds = [], []
    for kind, members in routes.items():
        merged = unary_union(members)
        if merged.geom_type == "MultiLineString":
            merged = line_merge(merged)
        for route in lines(merged):
            merged_routes.append(route)
            kinds.append(kind)
    index = STRtree(merged_routes)
    anchors = defaultdict(list)
    standalone = []
    for point, kind, fallback, wood in supports:
        candidates = [i for i in index.query(point, predicate="dwithin", distance=3)
                      if kind is None or kinds[i] == kind]
        if not candidates:
            kind = fallback if kind is None else kind
            standalone.append((point, WOOD if kind == LV and wood else kind))
            continue
        i = min(candidates, key=lambda i: (merged_routes[i].distance(point), kinds[i] != fallback, i))
        anchors[i].append((merged_routes[i].project(point), (point, wood)))
    for i, route in enumerate(merged_routes):
        network.trace(route, kinds[i], anchors=anchors[i])
    for point, kind in standalone:
        network.add(point, 0.0, kind)


def build(elements, mapper, project, play, edges, buildings, places, obstacles, roofs, props, chunk_size, seed):
    routes, supports, sites = source(elements, mapper, project, play)
    legacy = [Point(p[:2]).buffer(1.5) for p in props if p[3] == 23]
    roof_parts = [*getattr(roofs, "geoms", (roofs,)), *(Polygon(b["ring"]) for b in buildings)]
    network = Network(play, obstacles, roof_parts, seed + 701)
    if legacy:
        network.obstacles.append(STRtree(legacy))
    for point, kind in sites:
        network.place_site(point, kind, 32)
    mapped_network(network, routes, supports)
    first_synthetic = len(network.poles)
    homes = frontage(network, edges, buildings, routes[LV])
    for place in places:
        category = place["type"]
        if category not in {"hamlet", "village", "town", "city"}:
            continue
        center = Point(place["pos"])
        reach = 95 if category in {"village", "hamlet"} else 210
        nearby = homes.query(center, predicate="dwithin", distance=reach)
        if not len(nearby):
            continue
        count = 1 if category in {"village", "hamlet"} else 3
        existing = [Point(site[:2]) for site in network.sites
                    if (count == 1 or site[-1] == TOWER) and center.distance(Point(site[:2])) < reach]
        targets = sorted((homes.geometries[i] for i in nearby), key=center.distance)
        for target in targets:
            if len(existing) >= count:
                break
            if any(point.distance(target) < (65 if count == 1 else 95) for point in existing):
                continue
            kind = POLE_TRANSFORMER if count == 1 and network.rng.random() < 0.7 else TOWER
            if network.place_site(target, kind, 22):
                existing.append(Point(network.sites[-1][:2]))
                connect_site(network)

    used = {end for a, b, _ in network.spans for end in (a, b)}
    poles = [p for i, p in enumerate(network.poles) if p[-1] <= HV and (i < first_synthetic or i in used)]
    counts = [Counter(NAMES[row[-1]] for row in rows) for rows in (poles, network.spans, network.sites)]
    chunks = buckets(network, poles, chunk_size)
    print("power poles", dict(counts[0]), "spans", dict(counts[1]), "sites", dict(counts[2]),
          "span pieces", sum(len(chunk["spans"]) for chunk in chunks.values()), flush=True)
    return chunks
