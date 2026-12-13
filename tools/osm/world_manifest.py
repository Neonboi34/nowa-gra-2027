import argparse
import json
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("world", type=Path, help="directory containing region directories")
    parser.add_argument("--order", nargs="+", help="region names to include, in ownership order")
    parser.add_argument("--spawn-region", help="region to use for spawning")
    args = parser.parse_args()
    target = args.world / "world.json"
    previous = json.loads(target.read_text(encoding="utf-8")) if target.is_file() else {}
    regions = {p.parent.name: p for p in args.world.glob("*/region.json")}
    order = args.order
    if order is None:
        order = [piece["region"] for piece in previous.get("pieces", [])] if previous else sorted(regions)
    if not order or len(order) != len(set(order)) or any(name not in regions for name in order):
        parser.error("provide a nonempty order of distinct region directories with region.json")
    spawn = args.spawn_region or previous.get("spawn_region", order[0])
    if spawn not in order:
        parser.error("--spawn-region must be in the piece order")
    pieces = []
    for name in order:
        region = json.loads(regions[name].read_text(encoding="utf-8"))
        pieces.append({"region": name, "own": region.get("own", region["bounds"])})
    target.write_text(json.dumps({"pieces": pieces, "spawn_region": spawn}, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
