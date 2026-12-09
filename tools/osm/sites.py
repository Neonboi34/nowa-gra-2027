import hashlib
import json
import math
import random
from collections import Counter, defaultdict
from pathlib import Path
import unicodedata

from shapely import STRtree, get_parts, make_valid
from shapely.geometry import LineString, Point, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import nearest_points, unary_union


FRONTS = {
    "bakery": "bakery", "alcohol": "liquor", "mobile_phone": "mobile",
    "hairdresser": "hairdresser", "kiosk": "kiosk", "newsagent": "kiosk",
    "chemist": "pharmacy", "pharmacy": "pharmacy", "grocery": "grocery",
    "general": "grocery",
}
MAIN_ROADS = {"trunk", "primary", "secondary", "tertiary"}
FACILITIES = {"fuel", "discount", "supermarket", "school", "hospital", "factory", "farm", "car_dealer"}


def stable(value):
    return int.from_bytes(hashlib.blake2s(value.encode(), digest_size=4).digest(), "big")


def classify(tags, key, area=0):
    name = " ".join(tags.get(k, "") for k in ("brand", "operator", "name")).casefold().replace("ł", "l")
    name = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    value = stable(key)
    amenity, shop, historic = (tags.get(k) for k in ("amenity", "shop", "historic"))
    if amenity == "fuel":
        brand_key = tags.get("brand") or tags.get("operator") or tags.get("name") or key
        brand = 0 if "orlen" in name else 1 if "shell" in name else 2 + stable(brand_key.casefold()) % 3
        return "fuel", 10 * brand + value % 3
    if amenity in {"school", "hospital"}:
        return amenity, int(area > 3500)
    if amenity == "pharmacy":
        return "pharmacy", value % 2
    if tags.get("advertising") in {"billboard", "board"}:
        return "wall_billboard" if tags.get("support") == "wall" else "billboard", value % 3
    if shop in FRONTS:
        return FRONTS[shop], value % 2
    if shop == "convenience":
        return ("convenience" if "zabka" in name else "grocery"), value % 2
    if shop == "supermarket":
        if "stokrotka" in name or ("biedronka" not in name and area > 2100):
            return "supermarket", 0
        return "discount", int(area > 1500)
    if shop == "car":
        return "car_dealer", int("used" in name or "komis" in name)
    if historic in {"castle", "ruins"}:
        part = tags.get("building", "")
        kind = {"tower": "castle_tower", "gatehouse": "castle_gate"}.get(part, "castle_keep")
        if tags.get("barrier") == "wall":
            kind = "castle_wall"
        return kind, int(tags.get("material") not in {"brick", "bricks"})
    if historic in {"memorial", "monument"}:
        return "monument", 1 if tags.get("memorial") == "obelisk" else 2 if historic == "memorial" else 0
    if tags.get("landuse") == "farmyard":
        return "farm", int(area < 6500)
    if tags.get("landuse") == "industrial" or tags.get("man_made") == "works":
        wood = ("sawmill", "wood", "tartak", "drewno", "timber")
        dairy = ("dairy", "mlecz", "milk")
        industry = name + " " + tags.get("industrial", "") + " " + tags.get("product", "")
        return "factory", 0 if any(w in industry for w in wood) else 1 if any(w in industry for w in dairy) else 2
    if tags.get("highway") == "bus_stop" or tags.get("public_transport") == "platform" and tags.get("bus") == "yes":
        return "bus_stop", value % 3
    return None


def dimensions(kind, variant):
    return {
        "fuel": (24 if variant % 10 >= 3 else 18, 19),
        "convenience": (8.3, 5.9), "kiosk": (3.5, 3.4),
        "discount": (22 + 4 * variant, 21 + 4 * variant), "supermarket": (17, 20),
        "school": (34, 30), "hospital": (36, 32), "factory": (38, 29),
        "farm": (14, 12) if variant else (39, 31),
        "car_dealer": (20 + 4 * variant, 19), "billboard": (6.2, 1),
        "monument": (8.4, 8.4) if variant == 3 else (5.8, 5.8),
        "castle_wall": (8.2, 6.9), "castle_keep": (8.3, 7.8),
        "castle_tower": (6.2, 7.1), "castle_gate": (9, 6.9),
        "bus_stop": (6.3 + 0.5 * variant, 2.7),
    }[kind]


def corners(x, z, yaw, width, depth):
    c, s = math.cos(yaw), math.sin(yaw)
    return [(x + c * a + s * b, z - s * a + c * b)
            for a, b in ((-width / 2, -depth / 2), (width / 2, -depth / 2),
                         (width / 2, depth / 2), (-width / 2, depth / 2))]


def polygons(geometry):
    if geometry is None or geometry.is_empty:
        return []
    return [p for p in get_parts(geometry) if p.geom_type == "Polygon"]


def source_features(elements, source, mapper, to_real, play):
    raw = json.loads(Path(source).read_text(encoding="utf-8")) if source else {}
    merged = {(e["type"], e["id"]): e for e in elements if classify(e.get("tags", {}), "")}
    for e in raw.get("elements", []):
        merged[e["type"], e["id"]] = e
    bounds = play.buffer(10)
    features = []
    for (typ, oid), element in sorted(merged.items()):
        tags = element["tags"]
        key = f"{typ}/{oid}"
        geom = element.get("geometry", [])
        shape = None
        if typ == "node":
            point = Point(mapper.pt(*to_real(element["lat"], element["lon"])))
            area = 0
        elif len(geom) >= 4 and geom[0] == geom[-1]:
            points = [to_real(p["lat"], p["lon"]) for p in geom]
            area = Polygon(points).area
            parts = polygons(make_valid(Polygon([mapper.pt(*p) for p in points])))
            if not parts:
                continue
            shape = max(parts, key=lambda p: p.area)
            point = shape.representative_point()
        elif len(geom) >= 2:
            shape = LineString([mapper.pt(*to_real(p["lat"], p["lon"])) for p in geom])
            point = shape.interpolate(0.5, normalized=True)
            area = 0
        else:
            continue
        if bounds.covers(point) or (shape is not None and bounds.intersects(shape)):
            kind, variant = classify(tags, key, area)
            features.append((kind, variant, point, shape, tags))
    footprints = []
    for ring in raw.get("buildings", []):
        pts = [to_real(p["lat"], p["lon"]) for p in ring]
        area = Polygon(pts).area
        footprints.extend((p, area) for p in polygons(make_valid(Polygon([mapper.pt(*p) for p in pts])))
                          if bounds.intersects(p))
    features.sort(key=lambda f: (f[0] not in FACILITIES, not bool(f[4].get("building")), f[3] is None))
    return features, footprints

class Placement:
    def __init__(self, play, edges, buildings, blocked, protected, props, trees, roads, sidewalks):
        self.play = play
        self.buildings = buildings
        self.protected = protected
        self.roads = roads
        self.sidewalks = sidewalks
        self.lines = [LineString(e["pts"]) for e in edges]
        self.line_index = STRtree(self.lines)
        self.polys = [make_valid(Polygon(b["ring"])) for b in buildings]
        self.build_index = STRtree(self.polys)
        self.blocked = STRtree([p for g in blocked if g is not None for p in polygons(g)])
        items = [Point(t[0], t[1]).buffer(max(0.7, min(2, t[2]))) for t in trees]
        for x, z, yaw, kind, *extra in props:
            if kind in (11, 12, 13, 37):
                items.append(Polygon(corners(x, z, yaw, 3.5 if kind == 11 else 2.7, 0.6)))
            elif kind != 14:
                items.append(Point(x, z).buffer(extra[0] if kind == 27 and extra else 0.65))
        self.obstacles = STRtree(items)
        self.removed = set()
        self.occupied = []
        self.occupied_labels = []
        self.access = []
        self.free = []
        self.walls = []
        self.hosts = set()
        self.counts = defaultdict(Counter)

    def near(self, point, kinds, limit):
        return any(k in kinds and p.distance(point) < limit for p, k in self.occupied_labels)

    def frontage(self, point, line=None):
        line = self.lines[self.line_index.nearest(point)] if line is None else line
        dist = line.project(point)
        near = line.interpolate(dist)
        a, b = line.interpolate(max(0, dist - 2)), line.interpolate(dist + 2)
        yaw = math.atan2(a.y - b.y, b.x - a.x)
        if math.sin(yaw) * (near.x - point.x) + math.cos(yaw) * (near.y - point.y) < 0:
            yaw += math.pi
        return near, yaw

    def host(self, point, outline, limit):
        search = (outline if outline is not None else point).buffer(limit)
        candidates = [i for i in self.build_index.query(search, predicate="intersects")
                      if i not in self.removed and not self.protected.intersects(self.polys[i])]
        if outline is not None:
            return min(candidates, key=lambda i: (-self.polys[i].intersection(outline).area,
                                                  self.polys[i].distance(point), i), default=None)
        return min(candidates, key=lambda i: (self.polys[i].distance(point), self.polys[i].centroid.distance(point), i),
                   default=None)

    def wall(self, point, host, kind, variant, source):
        if host is None or host in self.hosts or self.buildings[host]["h"] < 2.1:
            return False
        poly = self.polys[host]
        if poly.geom_type != "Polygon":
            return False
        ring = list(orient(poly).exterior.coords)
        faces = []
        for a, b in zip(ring, ring[1:]):
            length = math.dist(a, b)
            if length < 2.5:
                continue
            mid = Point((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
            near, _ = self.frontage(mid)
            nx, nz = (b[1] - a[1]) / length, (a[0] - b[0]) / length
            if (near.x - mid.x) * nx + (near.y - mid.y) * nz < 0.7 or near.distance(mid) > 27:
                continue
            face = LineString([a, b])
            trim = (length - min(length - 0.3, 8.5)) / 2
            start, end = face.interpolate(length - trim), face.interpolate(trim)
            test = Polygon([(p.x + nx * depth, p.y + nz * depth)
                            for p, depth in ((start, 0.04), (end, 0.04), (end, 0.50), (start, 0.50))])
            if self.blocked.query(test, predicate="intersects").size:
                continue
            if any(i != host and i not in self.removed for i in self.build_index.query(test, predicate="intersects")):
                continue
            faces.append((near.distance(mid) + 0.35 * point.distance(mid), start.coords[0], end.coords[0]))
        if not faces:
            return False
        _, start, end = min(faces)
        record = [*start, *end, 0, self.buildings[host]["h"], kind, variant]
        self.walls.append((self.buildings[host]["c"], record))
        self.hosts.add(host)
        self.occupied_labels.append((point, kind))
        self.counts[source][kind] += 1
        return True

    def put(self, point, yaw, kind, variant, source, fit=None, host=None, driveway=True):
        width, depth = dimensions(kind, variant)
        scales = (1, 0.9) if kind in {"fuel", "discount", "supermarket", "car_dealer"} else (1, 0.8, 0.64, 0.52)
        if fit is None:
            scales = (1,)
        for scale in scales:
            poly = Polygon(corners(point.x, point.y, yaw, width * scale, depth * scale))
            safe = poly.buffer(0.24, join_style=2)
            if (fit is not None and not fit.covers(poly)) or not self.play.covers(safe):
                continue
            if self.protected.intersects(safe) or self.blocked.query(safe, predicate="intersects").size:
                continue
            if any(g.intersects(safe) for g in self.occupied + self.access):
                continue
            hit = [i for i in self.build_index.query(safe, predicate="intersects") if i not in self.removed]
            if any(i != host or i in self.hosts or not poly.buffer(1).covers(self.polys[i]) for i in hit):
                continue
            if self.obstacles.query(safe, predicate="intersects").size:
                continue
            approach = None
            if driveway:
                front = Point(point.x + math.sin(yaw) * depth * scale / 2,
                              point.y + math.cos(yaw) * depth * scale / 2)
                if self.roads.is_empty or self.roads.distance(front) > 17:
                    continue
                target = nearest_points(front, self.roads)[1]
                corridor = LineString([front, target]).buffer(1.7 if kind in FACILITIES else 0.85, cap_style=2)
                approach = corridor.difference(self.roads).difference(self.sidewalks).difference(poly)
                if self.protected.intersects(corridor) or self.obstacles.query(approach, predicate="intersects").size:
                    continue
                if any(g.intersects(approach) for g in self.occupied):
                    continue
                if any(i not in self.removed and i not in hit
                       for i in self.build_index.query(approach, predicate="intersects")):
                    continue
                if self.other_ground.query(approach, predicate="intersects").size:
                    continue
            self.removed.update(hit)
            if approach is not None and not approach.is_empty:
                self.access.append(approach)
            self.occupied.append(poly)
            self.free.append(([point.x, point.y, round(yaw, 5), kind, variant], scale))
            self.occupied_labels.append((point, kind))
            self.counts[source][kind] += 1
            return True
        return False

    def osm(self, features, footprints):
        footprint_index = STRtree([p for p, _ in footprints])
        for kind, variant, point, outline, tags in features:
            if self.protected.intersects(outline if outline is not None else point):
                continue
            nearby = footprint_index.query(point, predicate="intersects")
            building = outline if tags.get("building") and outline is not None and outline.area > 0 else None
            if building is None and len(nearby):
                building, real_area = min((footprints[i] for i in nearby), key=lambda item: item[1])
                if kind in {"discount", "supermarket"} and outline is None:
                    kind, variant = classify(tags, "", real_area)
            host = self.host(point, building if building is not None else outline, 5 if kind in FACILITIES else 9)
            if kind == "wall_billboard":
                self.wall(point, host, kind, variant, "osm")
                continue
            if kind in FRONTS.values() or kind == "convenience":
                if self.wall(point, host, kind, variant, "osm"):
                    continue
                if kind not in {"convenience", "kiosk"}:
                    continue
                variant = 0 if kind == "convenience" else 2
            if self.near(point, {kind}, 8 if kind in {"bus_stop", "monument"} else 17):
                continue
            fit = outline if outline is not None and outline.area > 0 and not tags.get("building") else building
            anchor = building.centroid if building is not None else point
            anchors = [anchor]
            if fit is not None and host is not None and fit.covers(self.polys[host].centroid):
                anchors.append(self.polys[host].centroid)
            if fit is not None and outline is not None and not tags.get("building") and kind in FACILITIES:
                search = fit.intersection(self.play).intersection(anchor.buffer(55))
                if not search.is_empty:
                    x0, z0, x1, z1 = search.bounds
                    grid = [Point(x, z) for x in range(math.floor(x0), math.ceil(x1), 5)
                            for z in range(math.floor(z0), math.ceil(z1), 5)]
                    anchors.extend(sorted((p for p in grid if search.contains(p)), key=anchor.distance))
            placed = False
            if kind == "bus_stop":
                near, yaw = self.frontage(point)
                anchors.extend(Point(near.x - math.sin(yaw) * offset, near.y - math.cos(yaw) * offset)
                               for offset in range(5, 11))
                fit = None
                host = None
            for anchor in anchors:
                _, yaw = self.frontage(anchor)
                if kind == "castle_wall" and isinstance(outline, LineString):
                    a, b = outline.interpolate(0.25, normalized=True), outline.interpolate(0.75, normalized=True)
                    yaw = math.atan2(a.y - b.y, b.x - a.x)
                if self.put(anchor, yaw, kind, variant, "osm", fit, host if fit is not None else None,
                            driveway=kind in FACILITIES or kind in {"kiosk", "convenience"}):
                    placed = True
                    break
            if not placed and kind in FACILITIES and host is not None:
                close = self.polys[host].distance(point) <= 5 or outline is not None and outline.intersects(self.polys[host])
                if close:
                    self.wall(point, host, kind, 1 if kind == "supermarket" else variant, "osm")

    def fill(self, places, centers, villages, edges, islands, rng):
        shops = {"convenience", "grocery", "discount", "supermarket"}
        for village in villages:
            point = Point(village["c"])
            homes = [i for i in self.build_index.query(point.buffer(50), predicate="intersects")
                     if self.buildings[i].get("v") and self.buildings[i]["k"] in {"house", "farm"}]
            if len(homes) < 12 or self.near(point, shops, 55):
                continue
            for i in sorted(homes, key=lambda i: (self.polys[i].distance(point), i)):
                if not self.protected.intersects(self.polys[i]) and self.wall(point, i, "convenience", 1, "fill"):
                    break
        for x, z, radius, label in centers:
            center = Point(x, z)
            if label not in {"town", "city"} or not self.play.intersects(center.buffer(radius * 1.8)):
                continue
            central = sorted(i for i in self.build_index.query(center.buffer(max(35, radius * 0.7)), predicate="intersects")
                             if self.buildings[i]["k"] in {"kamienica", "blok"} or self.buildings[i].get("row"))
            rng.shuffle(central)
            placed = 0
            for i in central:
                if placed >= min(10, max(2, len(central) // 10)):
                    break
                point = self.polys[i].centroid
                kinds = ("convenience", "grocery", "bakery", "pharmacy", "hairdresser", "mobile", "liquor")
                if i not in self.removed and not self.protected.intersects(self.polys[i]) and not self.near(point, set(kinds), 12):
                    placed += self.wall(point, i, rng.choice(kinds), rng.randrange(2), "fill")
            fuel = not self.near(center, {"fuel"}, max(125, 1.7 * radius))
            ads = 0
            links = sorted(i for i in self.line_index.query(center.buffer(radius * 2.0), predicate="intersects")
                           if edges[i].get("cls") in MAIN_ROADS and self.lines[i].length >= 12)
            rng.shuffle(links)
            for i in links:
                line, edge = self.lines[i], edges[i]
                for fraction in (0.25, 0.5, 0.75):
                    near = line.interpolate(fraction, normalized=True)
                    if not radius * 0.72 <= center.distance(near) <= radius * 1.8:
                        continue
                    a = line.interpolate(max(0, fraction * line.length - 2))
                    b = line.interpolate(fraction * line.length + 2)
                    yaw = math.atan2(a.y - b.y, b.x - a.x)
                    for heading in (yaw, yaw + math.pi):
                        for kind in ("fuel", "billboard"):
                            if (kind == "fuel" and not fuel) or (kind == "billboard" and ads >= 2):
                                continue
                            v = rng.randrange(5) * 10 + rng.randrange(3) if kind == "fuel" else rng.randrange(6)
                            depth = dimensions(kind, v)[1]
                            offset = edge["w"] / 2 + depth / 2 + (5 if kind == "fuel" else 3.3)
                            point = Point(near.x - math.sin(heading) * offset, near.y - math.cos(heading) * offset)
                            if self.near(point, {kind}, 90) or any(
                                p["type"] in {"village", "hamlet"} and Point(p["pos"]).distance(point) < 35
                                for p in places
                            ):
                                continue
                            if self.put(point, heading, kind, v, "fill", driveway=kind == "fuel"):
                                if kind == "fuel":
                                    fuel = False
                                else:
                                    ads += 1
                if not fuel and ads >= 2:
                    break
        for x, z, *_ in islands:
            point = Point(x, z)
            if not self.near(point, {"monument"}, 10):
                self.put(point, 0, "monument", 3, "fill", driveway=False)


def build(elements, source, mapper, to_real, play, edges, buildings, props, trees, places, centers, villages,
          islands, roads, sidewalks, protected, other_ground, chunk_size, seed, triangulate):
    features, footprints = source_features(elements, source, mapper, to_real, play)
    reserved = unary_union([p for p in protected if p is not None] +
                           [Polygon(b["ring"]).buffer(3) for b in buildings if b["k"] == "landmark"])
    placement = Placement(play, edges, buildings, [roads, sidewalks, *other_ground], reserved, props, trees, roads, sidewalks)
    placement.other_ground = STRtree([p for g in other_ground for p in polygons(g)])
    placement.osm(features, footprints)
    placement.fill(places, centers, villages, edges, islands, random.Random(seed ^ 0x517E))
    buildings[:] = [b for i, b in enumerate(buildings) if i not in placement.removed]
    print("sites", {k: dict(sorted(v.items())) for k, v in placement.counts.items()},
          "replaced buildings", len(placement.removed), flush=True)
    records = defaultdict(list)
    scales = defaultdict(list)
    walls = defaultdict(list)
    for record, scale in placement.free:
        cx, cz = (math.floor(v / chunk_size) for v in record[:2])
        records[cx, cz].append([round(record[0] - cx * chunk_size, 2), round(record[1] - cz * chunk_size, 2), *record[2:]])
        scales[cx, cz].append(scale)
    for anchor, wall in placement.walls:
        cx, cz = (math.floor(v / chunk_size) for v in anchor)
        local = [round(v - (cx if i % 2 == 0 else cz) * chunk_size, 2) for i, v in enumerate(wall[:4])]
        walls[cx, cz].append(local + wall[4:])
    access = STRtree(placement.access)

    def write(data, full, inner, cb):
        key = data["cx"], data["cz"]
        if key in records:
            data["sites"] = records[key]
            if any(scale != 1 for scale in scales[key]):
                data["site_scales"] = scales[key]
        if key in walls:
            data["site_walls"] = walls[key]
        for i in access.query(full, predicate="intersects"):
            polys = polygons(placement.access[i].intersection(cb))
            data["layers"]["gravel"].extend(triangulate(polys, *data["origin"]))

    return write
