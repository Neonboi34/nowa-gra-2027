import math
import random

from shapely.geometry import LineString, Point, box
from shapely.ops import unary_union
from shapely.prepared import prep

BENCH, BIN, BUSH, ROCK = 0, 5, 3, 4
BAGS, CONTAINER, SHRINE, BEATER, PLAYGROUND, BALE, WOODPILE, POLE, PALLET, HEDGE = 15, 16, 18, 19, 20, 21, 22, 23, 25, 26
FENCE, WALL, PICKET = 12, 13, 37
VEG, GREENHOUSE, WASH, DOGHOUSE, GARDEN, BARREL, COMPOST, SWING, DECO = 40, 41, 42, 43, 44, 45, 46, 47, 48
GARAGE_BRICK, GARAGE_TIN = 50, 51
WHEELIE, BIG_BIN, COLUMN, NOTICE = 57, 58, 62, 63
OAK, BIRCH, PINE, SPRUCE, LINDEN, MAPLE, WILLOW, POPLAR, FRUIT, SAPLING, CHESTNUT, ROWAN, HORNBEAM, ALDER = 3, 2, 4, 5, 6, 7, 8, 9, 10, 12, 14, 15, 16, 17
RADII = {PLAYGROUND: 4.6, GARAGE_BRICK: 3.6, GARAGE_TIN: 3.4, GREENHOUSE: 3.6, VEG: 3.0, SWING: 2.4, GARDEN: 2.8, WASH: 2.4,
         CONTAINER: 1.9, BIG_BIN: 1.3, BALE: 1.4, WOODPILE: 1.6, BEATER: 1.6, BENCH: 1.2, SHRINE: 1.2, COLUMN: 1.0, NOTICE: 1.2}


def r2(v):
    return round(v, 2)


class Placer:
    def __init__(self, blocked, props, trees, size):
        self.size = size
        self.free = prep(blocked)
        self.cells = {}
        self.props = []
        self.trees = []
        self.cars = []
        for p in props:
            self._mark(p[0], p[1], RADII.get(p[3], 0.8))
        for t in trees:
            self._mark(t[0], t[1], 0.9)

    def _mark(self, x, z, r):
        self.cells.setdefault((int(x // 8), int(z // 8)), []).append((x, z, r))

    def clear(self, x, z, r):
        if not (2.0 < x < self.size - 2.0 and 2.0 < z < self.size - 2.0):
            return False
        cx, cz = int(x // 8), int(z // 8)
        for i in range(cx - 1, cx + 2):
            for j in range(cz - 1, cz + 2):
                for ox, oz, o in self.cells.get((i, j), ()):
                    if (x - ox) ** 2 + (z - oz) ** 2 < (r + o) ** 2:
                        return False
        return not self.free.intersects(Point(x, z).buffer(r, 4))

    def prop(self, x, z, yaw, kind, *extra):
        r = RADII.get(kind, 0.8)
        if not self.clear(x, z, r):
            return False
        self._mark(x, z, r)
        self.props.append([r2(x), r2(z), r2(yaw), kind, *extra])
        return True

    def car(self, x, z, dx, dz):
        if not self.clear(x, z, 1.7):
            return False
        self._mark(x, z, 1.7)
        self.cars.append([r2(x), r2(z), float(dx), float(dz), "drive"])
        return True

    def tree(self, x, z, size, kind, gap=1.4):
        if not self.clear(x, z, gap):
            return False
        self._mark(x, z, gap)
        self.trees.append([r2(x), r2(z), r2(size), kind])
        return True


def garage_row(pl, x, z, along_x, count, kind, face):
    step = 3.9 if kind == GARAGE_BRICK else 3.7
    for k in range(count):
        px, pz = (x + k * step, z) if along_x else (x, z + k * step)
        r = RADII[kind]
        RADII[kind] = step * 0.5 - 0.02
        pl.prop(px, pz, face, kind)
        RADII[kind] = r


def courtyard(pl, rng, b):
    x0, z0, x1, z1 = b
    cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
    garage_row(pl, x0 + 3, z0 + 4, True, rng.randint(4, 6), GARAGE_BRICK, 0.0)
    garage_row(pl, x1 - 24, z1 - 4, True, rng.randint(3, 5), GARAGE_TIN, math.pi)
    pl.prop(cx + rng.uniform(-14, 14), z0 + 14, 0.0, BEATER)
    for k in range(3):
        pl.prop(x1 - 5, z0 + 10 + k * 3.0, -math.pi / 2, BIG_BIN, k)
    pl.prop(x1 - 5, z0 + 21, 0.4, BAGS)
    for k in range(5):
        pl.prop(rng.uniform(x0 + 6, x1 - 6), rng.uniform(z0 + 14, z1 - 12), rng.uniform(0, 6.28), WASH if k % 2 else BENCH)
    for k in range(4):
        pl.prop(rng.uniform(x0 + 4, x1 - 4), rng.uniform(z0 + 10, z1 - 10), rng.uniform(0, 6.28), rng.choice([WOODPILE, PALLET, BARREL]))
    for k in range(9):
        pl.car(x0 + 5 + k * 3.5, z0 + 11.5, 0.0, -1.0)
        pl.car(x1 - 32 + k * 3.5, z1 - 11.5, 0.0, 1.0)
    for kind in (PLAYGROUND, SWING, CONTAINER, GREENHOUSE, VEG, GARDEN, VEG):
        for _ in range(30):
            if pl.prop(rng.uniform(x0 + 10, x1 - 10), rng.uniform(z0 + 18, z1 - 18), rng.choice([0.0, math.pi / 2]), kind):
                break
    islands = 0
    for _ in range(80):
        hx, hz = rng.uniform(x0 + 8, x1 - 8), rng.uniform(z0 + 17, z1 - 17)
        if islands >= 6 or not pl.clear(hx, hz, 5.0):
            continue
        islands += 1
        pl.tree(hx, hz, rng.uniform(3.2, 4.0), rng.choice([CHESTNUT, LINDEN, MAPLE]), 1.6)
        turn = rng.uniform(0, 1.5)
        for k in range(3):
            ang = k * math.tau / 3 + turn
            pl.prop(hx + math.cos(ang) * 3.4, hz + math.sin(ang) * 3.4, math.pi / 2 - ang, BENCH if k else BIN)
        for k in range(5):
            ang = rng.uniform(0, math.tau)
            pl.prop(hx + math.cos(ang) * 5.4, hz + math.sin(ang) * 5.4, ang, BUSH)
    for k in range(18):
        pl.tree(rng.uniform(x0 + 5, x1 - 5), rng.uniform(z0 + 10, z1 - 10), rng.uniform(2.2, 3.2), rng.choice([BIRCH, LINDEN, FRUIT, ROWAN]), 2.2)
    for k in range(16):
        pl.prop(rng.uniform(x0 + 3, x1 - 3), rng.uniform(z0 + 3, z1 - 3), rng.uniform(0, 6.28), BUSH)


def estate(pl, rng, b):
    x0, z0, x1, z1 = b
    for k in range(3):
        pl.prop(rng.uniform(x0 + 12, x1 - 12), rng.uniform(z0 + 12, z1 - 12), rng.choice([0.0, 1.57]), PLAYGROUND)
    for k in range(4):
        px, pz = rng.uniform(x0 + 8, x1 - 8), rng.uniform(z0 + 8, z1 - 8)
        for i in range(3):
            pl.prop(px + i * 2.7, pz, 0.0, BIG_BIN, i)
        pl.prop(px - 3.6, pz, 0.0, BEATER)
    for k in range(16):
        pl.prop(rng.uniform(x0 + 5, x1 - 5), rng.uniform(z0 + 5, z1 - 5), rng.choice([0.0, 1.57, 3.14, 4.71]), BENCH)
    garage_row(pl, x1 - 50, z1 - 5, True, 9, GARAGE_TIN, math.pi)
    for k in range(44):
        pl.tree(rng.uniform(x0 + 4, x1 - 4), rng.uniform(z0 + 4, z1 - 4), rng.uniform(1.9, 3.6), rng.choice([BIRCH, LINDEN, MAPLE, ROWAN, CHESTNUT, PINE]), 2.6)
    for k in range(50):
        pl.prop(rng.uniform(x0 + 3, x1 - 3), rng.uniform(z0 + 3, z1 - 3), rng.uniform(0, 6.28), BUSH)


def allotments(pl, rng, b):
    x0, z0, x1, z1 = b
    cols = max(1, int((x1 - x0) // 15))
    w = (x1 - x0) / cols
    for i in range(cols):
        for zz, sign in ((z0, 1.0), (z1, -1.0)):
            depth = (z1 - z0) * 0.5 - 1.8
            if depth < 9:
                continue
            cx = x0 + (i + 0.5) * w
            inner = zz + sign * depth
            for s in range(int(depth // 2)):
                pl.prop(x0 + i * w, zz + sign * (1 + s * 2.0), math.pi / 2, HEDGE)
            pl.prop(cx - w * 0.22, zz + sign * 4.0, rng.choice([0.0, math.pi]), VEG)
            pl.prop(cx + w * 0.22, zz + sign * 4.4, 0.0, rng.choice([GREENHOUSE, VEG, GARDEN]), rng.randrange(6))
            pl.prop(cx, inner - sign * 2.5, 0.0, rng.choice([SWING, GARDEN, WOODPILE]), rng.randrange(2))
            pl.prop(cx + w * 0.36, inner - sign * 5.5, 0.0, rng.choice([BARREL, COMPOST]))
            pl.prop(cx - w * 0.3, inner - sign * 5.0, 0.0, DECO, rng.randrange(3))
            for k in range(3):
                pl.tree(cx + rng.uniform(-w * 0.4, w * 0.4), zz + sign * rng.uniform(7, depth), rng.uniform(1.4, 2.1), rng.choice([FRUIT, FRUIT, ROWAN]), 1.8)


def grove(pl, rng, cx, cz, radius, mix, density):
    for _ in range(int(radius * radius * density)):
        a, d = rng.uniform(0, math.tau), radius * math.sqrt(rng.random())
        edge = d / radius
        x, z = cx + math.cos(a) * d * 1.15, cz + math.sin(a) * d * 0.9
        if edge > 0.72 and rng.random() < 0.65:
            pl.prop(x, z, rng.uniform(0, 6.28), BUSH)
        else:
            pl.tree(x, z, rng.uniform(1.7, 3.6) * (1.0 - 0.25 * edge), rng.choice(mix), 2.1)


def countryside(pl, rng, size, relief, town):
    mixes = [[BIRCH, BIRCH, PINE, SAPLING], [OAK, HORNBEAM, LINDEN, SAPLING], [PINE, PINE, SPRUCE, BIRCH], [ALDER, WILLOW, BIRCH], [SPRUCE, PINE, ROWAN]]
    placed = 0
    while placed < 92:
        x, z = rng.uniform(30, size - 30), rng.uniform(30, size - 30)
        if town.contains(Point(x, z)):
            continue
        grove(pl, rng, x, z, rng.uniform(9, 34) if placed % 7 else 48.0, mixes[placed % len(mixes)], rng.uniform(0.045, 0.08))
        placed += 1
    for _ in range(34):
        x, z, a = rng.uniform(60, size - 60), rng.uniform(60, size - 60), rng.uniform(0, math.pi)
        if town.contains(Point(x, z)):
            continue
        for k in range(rng.randint(14, 34)):
            px, pz = x + math.cos(a) * k * 3.4 + rng.uniform(-1, 1), z + math.sin(a) * k * 3.4 + rng.uniform(-1, 1)
            if not (20 < px < size - 20 and 20 < pz < size - 20):
                break
            if rng.random() < 0.22:
                pl.tree(px, pz, rng.uniform(1.8, 3.0), rng.choice([WILLOW, POPLAR, ROWAN, FRUIT, OAK]), 1.6)
            else:
                pl.prop(px, pz, rng.uniform(0, 6.28), BUSH)
    for _ in range(1500):
        x, z = rng.uniform(20, size - 20), rng.uniform(20, size - 20)
        g = math.hypot(float(relief(x + 3, z) - relief(x - 3, z)), float(relief(x, z + 3) - relief(x, z - 3))) / 6.0
        if g > 0.07 and rng.random() < 0.65:
            for k in range(rng.randint(1, 4)):
                pl.prop(x + rng.uniform(-3, 3), z + rng.uniform(-3, 3), rng.uniform(0, 6.28), ROCK)
        elif rng.random() < 0.3 and not town.contains(Point(x, z)):
            pl.tree(x, z, rng.uniform(1.6, 3.4), rng.choice([OAK, BIRCH, WILLOW, FRUIT, ROWAN, 11]), 2.0)
    for _ in range(14):
        x, z = rng.uniform(60, size - 60), rng.uniform(60, size - 60)
        if town.contains(Point(x, z)):
            continue
        for k in range(rng.randint(4, 9)):
            pl.prop(x + rng.uniform(-22, 22), z + rng.uniform(-22, 22), rng.uniform(0, 6.28), BALE)


def verge_rows(pl, rng, roads, town):
    for path, width, cls in roads:
        d = 18.0
        side = 1.0
        kind = {"tertiary": [LINDEN, MAPLE, ROWAN], "secondary": [BIRCH, ROWAN], "primary": [POPLAR], "residential": [FRUIT, WILLOW]}[cls]
        while d < path.length - 18.0:
            p, q = path.interpolate(d), path.interpolate(d + 0.5)
            tx, tz = (q.x - p.x) / 0.5, (q.y - p.y) / 0.5
            wave = math.sin(d / 73.0 + width) + 0.5 * math.sin(d / 31.0)
            if not town.contains(p) and wave > -0.35:
                off = width * 0.5 + rng.uniform(5.2, 6.4)
                pl.tree(p.x - tz * side * off, p.y + tx * side * off, rng.uniform(2.1, 3.3), rng.choice(kind), 2.4)
            side = -side
            d += rng.uniform(8.5, 13.0)


def dress(props, trees, blocked, blocks, roads, size, relief):
    rng = random.Random(90210)
    town = box(130, 130, 670, 700)
    pl = Placer(blocked, props, trees, size)
    for plan, b in blocks:
        x0, z0, x1, z1 = b
        if plan == "kamienica":
            courtyard(pl, rng, (x0 + 18, z0 + 18, x1 - 18, z1 - 18))
        elif plan == "blocks":
            estate(pl, rng, b)
        elif plan == "houses":
            allotments(pl, rng, (x0 + 6, z0 + 36, x1 - 6, z1 - 36))
        elif plan == "mixed":
            garage_row(pl, x0 + 6, z0 + 48, True, 8, GARAGE_BRICK, 0.0)
            garage_row(pl, x0 + 6, z0 + 60, True, 8, GARAGE_BRICK, math.pi)
            for k in range(10):
                pl.prop(rng.uniform(x0 + 60, x1 - 24), rng.uniform(z0 + 6, z0 + 44), rng.uniform(0, 6.28), rng.choice([PALLET, CONTAINER, BARREL, WOODPILE]))
            for k in range(22):
                pl.prop(rng.uniform(x0 + 4, x1 - 4), rng.uniform(z0 + 4, z1 - 4), rng.uniform(0, 6.28), BUSH)
            for k in range(18):
                pl.tree(rng.uniform(x0 + 4, x1 - 4), rng.uniform(z0 + 4, z1 - 4), rng.uniform(1.8, 3.1), rng.choice([BIRCH, MAPLE, FRUIT, SAPLING]), 2.6)
        else:
            for k in range(40):
                pl.prop(rng.uniform(x0 + 5, x1 - 5), rng.uniform(z0 + 5, z1 - 5), rng.uniform(0, 6.28), BUSH)
    verge_rows(pl, rng, roads, town)
    countryside(pl, rng, size, relief, town)
    return pl.props, pl.trees, pl.cars


def kerb_parking(edges, nodes, props, blocks, keep_out):
    rng = random.Random(3317)
    zones = unary_union([box(b[0] - 9, b[1] - 9, b[2] + 9, b[3] + 9) for plan, b in blocks if plan in ("kamienica", "blocks", "mixed")])
    taken = [Point(p[0], p[1]).buffer(0.45) for p in props]
    solid = prep(unary_union(taken + [keep_out]))
    spots = []
    for e in edges:
        for a, b in zip(e["pts"], e["pts"][1:]):
            length = math.dist(a, b)
            if length < 60:
                continue
            dx, dz = (b[0] - a[0]) / length, (b[1] - a[1]) / length
            for side in (1.0, -1.0):
                nx, nz = -dz * side, dx * side
                off = e["w"] * 0.5 + 0.45
                at = 24.0
                while at < length - 24.0:
                    run = rng.randint(2, 5)
                    for _ in range(run):
                        x, z = a[0] + dx * at + nx * off, a[1] + dz * at + nz * off
                        at += 6.6
                        if at > length - 18.0 or not zones.contains(Point(x + nx * 5.0, z + nz * 5.0)):
                            continue
                        if any(math.dist((x, z), n[:2]) < 21.0 for n in nodes):
                            continue
                        foot = LineString([(x - dx * 2.6, z - dz * 2.6), (x + dx * 2.6, z + dz * 2.6)]).buffer(0.95, cap_style="flat")
                        if solid.intersects(foot):
                            continue
                        spots.append([r2(x), r2(z), r2(dx * side), r2(dz * side), "kerb", True])
                    at += rng.uniform(9.0, 26.0)
    return spots
