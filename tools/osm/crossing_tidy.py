import argparse
import glob
import gzip
import json
import math
import os

HEADWALL = 35
WALL_NEAR = 3.5
SIDE_GAP = 2.5
CHUNK = 256.0


def seg_dist(x, z, b):
    dx, dz = b[2] - b[0], b[3] - b[1]
    l2 = dx * dx + dz * dz
    t = max(0.0, min(1.0, ((x - b[0]) * dx + (z - b[1]) * dz) / l2)) if l2 > 1e-9 else 0.0
    return math.hypot(x - b[0] - t * dx, z - b[1] - t * dz)


def merge_side_decks(bridges):
    feet = [i for i, b in enumerate(bridges) if b[5] == 1]
    drop = set()
    out = []
    for b in bridges:
        if b[5] != 0:
            continue
        ln = math.hypot(b[2] - b[0], b[3] - b[1])
        if ln < 0.5:
            out.append(b)
            continue
        ux, uz = (b[2] - b[0]) / ln, (b[3] - b[1]) / ln
        cx, cz = 0.5 * (b[0] + b[2]), 0.5 * (b[1] + b[3])
        s0, s1, l0, l1 = -ln / 2, ln / 2, -b[4] / 2, b[4] / 2
        for i in feet:
            f = bridges[i]
            fl = math.hypot(f[2] - f[0], f[3] - f[1])
            if i in drop or fl < 0.5 or abs((f[2] - f[0]) * ux + (f[3] - f[1]) * uz) / fl < 0.97:
                continue
            mx, mz = 0.5 * (f[0] + f[2]) - cx, 0.5 * (f[1] + f[3]) - cz
            s, l = mx * ux + mz * uz, -mx * uz + mz * ux
            if abs(s) > (ln + fl) / 2 - 0.5 or abs(l) > (b[4] + f[4]) / 2 + SIDE_GAP:
                continue
            drop.add(i)
            s0, s1 = min(s0, s - fl / 2), max(s1, s + fl / 2)
            l0, l1 = min(l0, l - f[4] / 2), max(l1, l + f[4] / 2)
        m = (l0 + l1) / 2
        ox, oz = cx - uz * m, cz + ux * m
        out.append([ox + ux * s0, oz + uz * s0, ox + ux * s1, oz + uz * s1, l1 - l0, 0])
    return out + [bridges[i] for i in feet if i not in drop]


def drop_walls(walls, bridges):
    keep = []
    for p in sorted(walls, key=lambda q: -q[4]):
        if any(seg_dist(p[0], p[1], b) < b[4] / 2 + (WALL_NEAR if b[5] == 0 else 1.5) for b in bridges):
            continue
        if any(math.hypot(p[0] - q[0], p[1] - q[1]) < (p[4] + q[4]) / 4 and math.cos(p[2] - q[2]) > 0.85 for q in keep):
            continue
        keep.append(p)
    return keep


def tidy(bridges, walls):
    merged = merge_side_decks(bridges)
    return merged, drop_walls(walls, merged)


def r2(v):
    return round(float(v), 2)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--region-dir", required=True)
    args = ap.parse_args()
    chunks = {}
    bridges, walls = [], []
    for path in glob.glob(os.path.join(args.region_dir, "chunks", "*.json.gz")):
        with gzip.open(path, "rt", encoding="utf-8") as f:
            d = json.load(f)
        ox, oz = d["origin"]
        br = [[b[0] + ox, b[1] + oz, b[2] + ox, b[3] + oz, b[4], b[5]] for b in d.get("bridges", [])]
        wl = [[p[0] + ox, p[1] + oz] + p[2:] for p in d.get("props", []) if p[3] == HEADWALL]
        if br or wl:
            chunks[(math.floor(ox / CHUNK + 0.5), math.floor(oz / CHUNK + 0.5))] = (path, d)
            bridges += br
            walls += wl
    nb, nw = tidy(bridges, walls)
    print("bridges", len(bridges), "->", len(nb), "headwalls", len(walls), "->", len(nw))
    keep = {(round(p[0], 2), round(p[1], 2)) for p in nw}
    by = {}
    for b in nb:
        k = (math.floor((b[0] + b[2]) / 2 / CHUNK), math.floor((b[1] + b[3]) / 2 / CHUNK))
        by.setdefault(k if k in chunks else min(chunks, key=lambda c: abs(c[0] - k[0]) + abs(c[1] - k[1])), []).append(b)
    changed = 0
    for k, (path, d) in chunks.items():
        ox, oz = d["origin"]
        props = [p for p in d.get("props", []) if p[3] != HEADWALL or (round(p[0] + ox, 2), round(p[1] + oz, 2)) in keep]
        br = [[r2(b[0] - ox), r2(b[1] - oz), r2(b[2] - ox), r2(b[3] - oz), r2(b[4]), b[5]] for b in by.get(k, [])]
        if len(props) == len(d.get("props", [])) and sorted(br) == sorted(d.get("bridges", [])):
            continue
        d["props"], d["bridges"] = props, br
        raw = json.dumps(d, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
        with open(path, "wb") as f:
            f.write(gzip.compress(raw, 9, mtime=0))
        changed += 1
    print("chunks changed", changed)


if __name__ == "__main__":
    main()
