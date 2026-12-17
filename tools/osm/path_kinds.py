import math

from shapely.geometry import LineString, box

D_SLAB, D_ASPHALT, D_KOSTKA, D_STRIPS, D_GRAVEL, D_DIRT, D_TRYLINKA = range(7)
G_STEP, G_PAVER, G_GRAVEL, G_WORN, G_BRICK = range(7, 12)
P_ASPHALT, P_MINERAL, P_PAVER = range(12, 15)
F_DIRT, F_NEEDLES, F_TWOTRACK, F_SAND = range(15, 19)
KIND_COUNT = 19

DRIVE_KINDS = [D_SLAB, D_ASPHALT, D_KOSTKA, D_STRIPS, D_GRAVEL, D_DIRT, D_TRYLINKA]
GARDEN_KINDS = [G_STEP, G_PAVER, G_GRAVEL, G_WORN, G_BRICK]
PARK_KINDS = [P_ASPHALT, P_MINERAL, P_PAVER]
FOREST_KINDS = [F_DIRT, F_NEEDLES, F_TWOTRACK, F_SAND]

DRIVE_WEIGHTS = {
    0: {D_STRIPS: 3, D_DIRT: 1, D_GRAVEL: 3, D_TRYLINKA: 1, D_SLAB: 1, D_ASPHALT: 1},
    1: {D_STRIPS: 2, D_GRAVEL: 3, D_SLAB: 2, D_TRYLINKA: 2, D_ASPHALT: 2, D_KOSTKA: 1},
    2: {D_KOSTKA: 3, D_SLAB: 2, D_ASPHALT: 2, D_GRAVEL: 1, D_TRYLINKA: 1, D_STRIPS: 1},
    3: {D_KOSTKA: 5, D_SLAB: 1, D_ASPHALT: 1},
    4: {D_KOSTKA: 6, D_SLAB: 1, D_ASPHALT: 1},
}
GARDEN_WEIGHTS = {
    0: {G_WORN: 4, G_STEP: 3, G_GRAVEL: 2},
    1: {G_WORN: 2, G_STEP: 3, G_GRAVEL: 2, G_PAVER: 2, G_BRICK: 1},
    2: {G_STEP: 3, G_PAVER: 3, G_GRAVEL: 2, G_BRICK: 2, G_WORN: 1},
    3: {G_PAVER: 4, G_BRICK: 3, G_STEP: 2, G_GRAVEL: 2},
    4: {G_PAVER: 4, G_BRICK: 4, G_STEP: 2, G_GRAVEL: 2},
}


def pick_weighted(table, u):
    total = sum(table.values())
    x = u * total
    for kind, w in table.items():
        x -= w
        if x < 0:
            return kind
    return next(iter(table))


def pick_drive(u, tier, rural=False):
    table = dict(DRIVE_WEIGHTS[max(0, min(4, tier))])
    if rural:
        table[D_DIRT] = table.get(D_DIRT, 0) + 3
        table[D_STRIPS] = table.get(D_STRIPS, 0) + 2
        table[D_GRAVEL] = table.get(D_GRAVEL, 0) + 1
    return pick_weighted(table, u)


def pick_garden(u, tier):
    return pick_weighted(GARDEN_WEIGHTS[max(0, min(4, tier))], u)


def drive_width(kind, u):
    if kind == D_STRIPS:
        return 2.3 + 0.5 * u
    if kind in (D_DIRT, D_GRAVEL):
        return 2.6 + 1.0 * u
    return 2.8 + 0.9 * u


def flare_width(kind, w):
    if kind in (D_STRIPS, D_DIRT):
        return w
    return w + 2.2


def record(kind, seed, width, pts, w0=None, w1=None, tier=2):
    flat = []
    for x, z in pts:
        flat += [round(x, 2), round(z, 2)]
    return [int(kind), int(seed) & 0xffff, round(width, 2), flat,
            round(width if w0 is None else w0, 2), round(width if w1 is None else w1, 2), int(tier)]


def split_chunks(rec, chunk):
    pts = [(rec[3][i], rec[3][i + 1]) for i in range(0, len(rec[3]), 2)]
    line = LineString(pts)
    out = {}
    if line.length < 0.3:
        return out
    x0, z0, x1, z1 = line.bounds
    cx0, cx1 = int(math.floor(x0 / chunk)), int(math.floor(x1 / chunk))
    cz0, cz1 = int(math.floor(z0 / chunk)), int(math.floor(z1 / chunk))
    for cx in range(cx0, cx1 + 1):
        for cz in range(cz0, cz1 + 1):
            cell = box(cx * chunk - 0.05, cz * chunk - 0.05, (cx + 1) * chunk + 0.05, (cz + 1) * chunk + 0.05)
            part = line.intersection(cell)
            if part.is_empty:
                continue
            geoms = list(part.geoms) if hasattr(part, "geoms") else [part]
            for g in geoms:
                if g.geom_type != "LineString" or g.length < 0.3:
                    continue
                coords = list(g.coords)
                ox, oz = cx * chunk, cz * chunk
                first_kept = abs(coords[0][0] - pts[0][0]) < 0.06 and abs(coords[0][1] - pts[0][1]) < 0.06
                last_kept = abs(coords[-1][0] - pts[-1][0]) < 0.06 and abs(coords[-1][1] - pts[-1][1]) < 0.06
                w = rec[2]
                piece = [rec[0], rec[1], w, [], rec[4] if first_kept else w, rec[5] if last_kept else w, rec[6]]
                for x, z in coords:
                    piece[3] += [round(x - ox, 2), round(z - oz, 2)]
                out.setdefault((cx, cz), []).append(piece)
    return out
