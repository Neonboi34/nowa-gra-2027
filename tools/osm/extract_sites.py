import argparse
from collections import Counter
import json
from pathlib import Path
import sys

import osmium

sys.path.insert(0, str(Path(__file__).resolve().parent))
from sites import classify


class Extractor(osmium.SimpleHandler):
    def __init__(self, bbox):
        super().__init__()
        self.bbox = bbox
        self.features = []
        self.buildings = []

    def inside(self, lat, lon):
        south, west, north, east = self.bbox
        return south <= lat <= north and west <= lon <= east

    def node(self, node):
        if not self.inside(node.lat, node.lon):
            return
        tags = dict(node.tags)
        if classify(tags, str(node.id)):
            self.features.append(dict(type="node", id=node.id, lat=node.lat, lon=node.lon, tags=tags))

    def way(self, way):
        if way.is_closed():
            return
        tags = dict(way.tags)
        if not classify(tags, str(way.id)):
            return
        points = [{"lat": p.lat, "lon": p.lon} for p in way.nodes if p.location.valid()]
        if len(points) >= 2 and any(self.inside(p["lat"], p["lon"]) for p in points):
            self.features.append(dict(type="way", id=way.id, geometry=points, tags=tags))

    def area(self, area):
        tags = dict(area.tags)
        kind = classify(tags, str(area.orig_id()))
        if not kind and not tags.get("building"):
            return
        for outer in area.outer_rings():
            points = [{"lat": p.lat, "lon": p.lon} for p in outer]
            if len(points) < 4 or not any(self.inside(p["lat"], p["lon"]) for p in points):
                continue
            feature = dict(type="way" if area.from_way() else "relation", id=area.orig_id(),
                           geometry=points, tags=tags)
            if kind:
                self.features.append(feature)
            if tags.get("building"):
                self.buildings.append(points)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--pbf", required=True)
    parser.add_argument("--bbox", required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    handler = Extractor(tuple(map(float, args.bbox.split(","))))
    handler.apply_file(args.pbf, locations=True)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with args.out.open("w", encoding="utf-8") as out:
        json.dump({"elements": handler.features, "buildings": handler.buildings}, out,
                  ensure_ascii=False, separators=(",", ":"))
    print(Counter(classify(f["tags"], str(f["id"]))[0] for f in handler.features), flush=True)


if __name__ == "__main__":
    main()
