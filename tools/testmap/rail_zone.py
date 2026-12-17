import math

from shapely.geometry import LineString, Point, box
from shapely.ops import unary_union

PTS = [(338.0, 400.0), (770.0, 400.0), (776.0, 105.0), (1235.0, 105.0)]
RADIUS = 120.0
STEP = 2.0
LIFT = 0.30
CROSS_LIFT = 0.19
CROSS_SIDEWALK = 2.5
PLATFORM = 64.0
PLATFORM_WIDTH = 4.8
EDGE = 1.72
ISLAND_OFFSET = 2.0 * EDGE + PLATFORM_WIDTH
EASE = 40.0
LOOP_HALF = 90.0
GAUGE = 1.435
NAMES = ("Testowo Centrum", "Wierzbowa Lanka", "Bukowy Szczyt")
SPEED_LIMIT = 22.0


def _r(v, n=2):
    return round(float(v), n)


def _smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3.0 - 2.0 * x)


def _arc_round(pts, radius):
    out = []
    for i, v in enumerate(pts):
        if i == 0 or i == len(pts) - 1:
            out.append(tuple(map(float, v)))
            continue
        p, q = pts[i - 1], pts[i + 1]
        u1 = (v[0] - p[0], v[1] - p[1])
        l1 = math.hypot(*u1)
        u1 = (u1[0] / l1, u1[1] / l1)
        u2 = (q[0] - v[0], q[1] - v[1])
        l2 = math.hypot(*u2)
        u2 = (u2[0] / l2, u2[1] / l2)
        cross = u1[0] * u2[1] - u1[1] * u2[0]
        phi = math.acos(max(-1.0, min(1.0, u1[0] * u2[0] + u1[1] * u2[1])))
        t = radius * math.tan(phi / 2.0)
        entry = (v[0] - u1[0] * t, v[1] - u1[1] * t)
        s = 1.0 if cross > 0 else -1.0
        n1 = (-u1[1] * s, u1[0] * s)
        c = (entry[0] + n1[0] * radius, entry[1] + n1[1] * radius)
        a0 = math.atan2(entry[1] - c[1], entry[0] - c[0])
        steps = max(8, int(math.ceil(radius * phi / 2.0)))
        for k in range(steps + 1):
            a = a0 + s * phi * k / steps
            out.append((c[0] + radius * math.cos(a), c[1] + radius * math.sin(a)))
    return out


def _resample(path, step):
    cum = [0.0]
    for a, b in zip(path, path[1:]):
        cum.append(cum[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    total = cum[-1]
    count = max(2, int(round(total / step)))
    pts = []
    j = 0
    for k in range(count + 1):
        d = total * k / count
        while j < len(cum) - 2 and cum[j + 1] < d:
            j += 1
        seg = cum[j + 1] - cum[j]
        f = 0.0 if seg < 1e-9 else (d - cum[j]) / seg
        pts.append((path[j][0] + (path[j + 1][0] - path[j][0]) * f, path[j][1] + (path[j + 1][1] - path[j][1]) * f))
    return pts, total


def build(roads, terrain_height):
    raw = _arc_round(PTS, RADIUS)
    pts, length = _resample(raw, STEP)
    line = LineString(pts)
    crossings = []
    for rd, path in roads:
        hit = line.intersection(LineString(path))
        geoms = [hit] if hit.geom_type == "Point" else (list(hit.geoms) if hasattr(hit, "geoms") else [])
        for g in geoms:
            if g.geom_type != "Point":
                continue
            s = line.project(g)
            if 20.0 < s < length - 20.0:
                crossings.append({"id": "x_%s" % rd["id"], "road": rd["id"], "s": _r(s), "pos": [_r(g.x), _r(g.y)], "w": rd["w"]})
    crossings.sort(key=lambda c: c["s"])
    runs = []
    start = None
    last = None
    for i in range(1, len(pts)):
        h = math.atan2(pts[i][1] - pts[i - 1][1], pts[i][0] - pts[i - 1][0])
        if last is None or abs(math.remainder(h - last, math.tau)) > 1e-5:
            if start is not None:
                runs.append((start, i - 1, last))
            start = i - 1
        last = h
    runs.append((start, len(pts) - 1, last))
    crossing_s = [c["s"] for c in crossings]
    free = []
    for r in runs:
        lo = r[0] * length / (len(pts) - 1)
        hi = r[1] * length / (len(pts) - 1)
        if r[1] - r[0] > 40 and not any(lo - 30.0 < cs < hi + 30.0 for cs in crossing_s):
            free.append(r)
    if not free:
        raise SystemExit("rail has no straight section for the passing loop")
    run = max(free, key=lambda r: r[1] - r[0])
    s_lo = run[0] * length / (len(pts) - 1)
    s_hi = run[1] * length / (len(pts) - 1)
    center_b = _r((s_lo + s_hi) * 0.5)
    if (s_hi - s_lo) < 2.0 * LOOP_HALF + 20.0:
        raise SystemExit("straight section too short for the loop %.1f" % (s_hi - s_lo))
    loop = {"s0": _r(center_b - LOOP_HALF), "s1": _r(center_b + LOOP_HALF), "ease": EASE, "offset": ISLAND_OFFSET, "side": 1}
    out_pts = []
    for i, p in enumerate(pts):
        s = length * i / (len(pts) - 1)
        k = 1.0
        for c in crossings:
            flat = c["w"] * 0.5 + CROSS_SIDEWALK + 1.0
            k = min(k, _smooth((abs(s - c["s"]) - flat) / 10.0))
        lift = CROSS_LIFT + (LIFT - CROSS_LIFT) * k
        h = terrain_height(p[0], p[1])
        if h > 0.06:
            raise SystemExit("rail over terrain relief at %s (%.2f)" % (p, h))
        out_pts.append([_r(p[0]), _r(h + lift), _r(p[1])])
    stations = [
        {"id": "centrum", "name": NAMES[0], "s": _r(2.0 + PLATFORM * 0.5), "length": PLATFORM, "width": PLATFORM_WIDTH,
         "side": -1, "island": False, "terminus": "start", "building": True},
        {"id": "lanka", "name": NAMES[1], "s": center_b, "length": PLATFORM, "width": PLATFORM_WIDTH,
         "side": 1, "island": True, "terminus": "", "building": False},
        {"id": "szczyt", "name": NAMES[2], "s": _r(length - 2.0 - PLATFORM * 0.5), "length": PLATFORM, "width": PLATFORM_WIDTH,
         "side": 1, "island": False, "terminus": "end", "building": False},
    ]
    signals = [
        {"s": _r(loop["s0"] - 14.0), "dir": 1, "lane": 0, "guard": "zone"},
        {"s": _r(loop["s1"] - 49.0), "dir": 1, "lane": 0, "guard": "far"},
        {"s": _r(loop["s1"] + 14.0), "dir": -1, "lane": 0, "guard": "zone"},
        {"s": _r(loop["s0"] + 49.0), "dir": -1, "lane": 1, "guard": "near"},
    ]
    data = {
        "gauge": GAUGE, "speed_limit": SPEED_LIMIT,
        "lines": [{"id": "testowo", "name": "Testowo Line", "points": out_pts, "length": _r(length), "loop": loop}],
        "stations": stations, "crossings": crossings, "signals": signals,
    }
    loop_pts = []
    for i, p in enumerate(pts):
        s = length * i / (len(pts) - 1)
        if loop["s0"] <= s <= loop["s1"]:
            tx = pts[min(i + 1, len(pts) - 1)][0] - pts[max(i - 1, 0)][0]
            tz = pts[min(i + 1, len(pts) - 1)][1] - pts[max(i - 1, 0)][1]
            l = math.hypot(tx, tz)
            tx, tz = tx / l, tz / l
            prof = _smooth((s - loop["s0"]) / EASE) * _smooth((loop["s1"] - s) / EASE)
            loop_pts.append((p[0] + (-tz) * ISLAND_OFFSET * prof, p[1] + tx * ISLAND_OFFSET * prof))
    zone = unary_union([line.buffer(8.5), LineString(loop_pts).buffer(8.5)])
    ax, az = pts[0]
    zone = unary_union([zone, box(ax - 6.0, az - 24.0, ax + 90.0, az + 6.0)])
    return data, zone
