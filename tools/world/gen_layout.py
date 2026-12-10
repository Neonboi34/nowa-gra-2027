import argparse
import json
import math
import os
import sys

import numpy as np
import shapely
from PIL import Image, ImageDraw
from scipy import ndimage, optimize
from shapely.geometry import MultiPolygon, Point, Polygon
from shapely.geometry.polygon import orient

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import world_warp as ww

OLD_LAYOUT = os.path.join(HERE, "layout_2611.json")
OUT_LAYOUT = os.path.join(HERE, "world_layout.json")
SKETCH = "docs/design/world-map-2026-12.png"
OLD_ACTS = os.path.join(ww.ROOT, "docs", "design", "world-acts.png")

ACT_OFFSETS = {
    "pomorze": (0, 97),
    "podlasie_mazury": (4, 99),
    "centrum": (2, 100),
    "czechoslowacja_krakow": (-2, 108),
    "praga_luzyce": (-6, 108),
    "lublin_lwow": (13, 107),
}
OLD_ACT_COLORS = {
    "pomorze": (107, 165, 179),
    "podlasie_mazury": (78, 255, 0),
    "centrum": (255, 255, 255),
    "czechoslowacja_krakow": (255, 0, 0),
    "praga_luzyce": (134, 0, 255),
    "lublin_lwow": (255, 255, 0),
}
NEW_ACT_COLORS = {
    "litwa": (78, 132, 79),
    "bialorus": (101, 19, 255),
    "ukraina_zachod": (77, 252, 252),
    "ukraina_wschod": (77, 0, 0),
    "rosja_pogranicze": (255, 148, 113),
}
CUTS_PX = [[[744, 509], [800, 497]]]

OLD_MAIN_SEEDS = [[361, 203], [268, 298], [214, 395], [90, 358], [421, 345]]
OLD_ISLET_SEEDS = {"rugen": [110, 131], "berlin": [117, 232], "gorzow": [172, 219], "bydgoszcz": [249, 199],
                   "grudziadz": [274, 172]}
OLD_PIECES = {"rugen", "berlin", "gorzow", "bydgoszcz", "grudziadz", "island", "main"}

RING_PARTS = [
    {"name": "Minsk surroundings", "codes": ["BY-MI", "BY-HM"], "center_ll": [27.56, 53.90], "piece": "minsk"},
    {"name": "Kyiv surroundings", "codes": ["UA-30", "UA-32"], "center_ll": [30.52, 50.45], "piece": "kyiv"},
    {"name": "Kherson surroundings", "codes": ["UA-65"], "center_ll": [32.60, 46.63], "piece": "kherson",
     "pad_ll": [32.62, 46.64, 4000.0]},
    {"name": "Zaporizhzhia surroundings", "codes": ["UA-23"], "center_ll": [35.17, 47.85], "piece": "zaporizhzhia"},
    {"name": "Brest surroundings", "codes": ["BY-BR"], "center_ll": [23.70, 52.10], "piece": "brest",
     "minus": ["Interwar Bialystok voivodeship, Bialowieza part"]},
    {"name": "Rostov and Taganrog surroundings", "codes": ["RU-ROS"], "center_ll": [39.30, 47.25], "piece": "rostov"},
]
ISLET_SEEDS_NEW = {
    "minsk": [[610, 152]],
    "kyiv": [[686, 367]],
    "kherson": [[713, 459]],
    "zaporizhzhia": [[764, 424]],
    "brest": [[467, 283]],
    "rostov": [[936, 398]],
}

LT_CODES = ["LT-AL", "LT-KL", "LT-KU", "LT-MR", "LT-PN", "LT-SA", "LT-TA", "LT-TE", "LT-UT", "LT-VL"]
BY_NAMES = ["BY-VI", "BY-MI", "BY-HM", "BY-MA", "BY-HO", "Belarus Hrodna oblast rest", "Belarus Brest oblast rest"]
UAW_CODES = ["UA-05", "UA-07", "UA-18", "UA-26", "UA-30", "UA-32", "UA-35", "UA-48", "UA-51", "UA-56", "UA-61",
             "UA-68", "UA-71", "UA-77"]
UAE_CODES = ["UA-53", "UA-63", "UA-09", "UA-14", "UA-12", "UA-23", "UA-65"]
DRUSKIENIKI = "Interwar Bialystok voivodeship, Druskieniki part"
LT_REST = "Lithuania Alytus without Druskininkai part"

GROUPS = {
    "lt": {"names": LT_CODES, "exclude": [DRUSKIENIKI, "Lithuania Suwalki"],
           "minus": ["LT-MR", LT_REST, DRUSKIENIKI],
           "voronoi": ["lt_west", "lt_east"], "sketch": ["lt_west", "lt_east"]},
    "by": {"names": BY_NAMES, "exclude": [],
           "voronoi": ["by_left", "by_right", "by_mid", "by_bottom"],
           "sketch": ["by_left", "by_right", "by_mid", "by_bottom", "minsk"]},
    "uaw": {"names": UAW_CODES, "exclude": [], "minus": ["UA-48", "UA-51", "Uman strip"],
            "voronoi": ["ua_w_left", "ua_w_mid"],
            "sketch": ["ua_w_left", "ua_w_mid", "kyiv"]},
    "uae": {"names": UAE_CODES, "exclude": [], "voronoi": [],
            "sketch": ["ua_e_main", "zaporizhzhia", "kherson"]},
}
SINGLE_FITS = {
    "suwalki_lt": ["LT-MR", LT_REST],
    "zakarpattia": ["UA-21"],
    "crimea": ["UA-43", "UA-40"],
    "belgorod": ["RU-BEL"],
    "ua_w_south": ["UA-48", "UA-51", "Uman strip"],
    "ua_w_tip": ["Budjak"],
}
SINGLE_EXCLUDE = {"ua_w_south": ["Budjak"]}
BUDJAK_RING = [[28.1, 45.2], [30.6, 45.2], [30.6, 46.0], [30.35, 46.2], [29.9, 46.35], [29.6, 46.45], [28.9, 46.5],
               [28.1, 46.5]]
UMAN_RING = [[29.3, 48.55], [31.2, 48.55], [31.2, 49.05], [29.3, 49.05]]
PIN_M = 2246.44

NEW_SEEDS = {
    "lt_west": [[446, 57], [361, 88]],
    "lt_east": [[499, 123]],
    "suwalki_lt": [[420, 129]],
    "by_left": [[545, 193]],
    "by_right": [[686, 146]],
    "by_mid": [[621, 231]],
    "by_bottom": [[631, 286]],
    "ua_w_left": [[527, 396]],
    "ua_w_mid": [[626, 403]],
    "ua_w_south": [[606, 517]],
    "ua_w_tip": [[603, 609]],
    "ua_e_main": [[803, 384]],
    "crimea": [[840, 512]],
    "zakarpattia": [[419, 466]],
    "belgorod": [[818, 275]],
}

CITIES = {
    "lt_west": [("Vilnius", "Vilnius"), ("Kaunas", "Kaunas"), ("Klaipeda", "Klaipeda"), ("Siauliai", "Siauliai"),
                ("Panevezys", "Panevezys")],
    "suwalki_lt": [("Marijampole", [23.3541, 54.5594])],
    "by": [("Vitebsk", "Vitsyebsk"), ("Mogilev", "Mahilyow"), ("Gomel", "Homyel"), ("Babruysk", "Babruysk"),
           ("Baranavichy", "Baranavichy"), ("Pinsk", "Pinsk"), ("Lida", "Lida"), ("Polotsk", "Polatsk"),
           ("Orsha", "Orsha"), ("Mazyr", "Mazyr"), ("Maladzyechna", "Maladzyechna"), ("Barysaw", "Barysaw")],
    "uaw": [("Lutsk", "Lutsk"), ("Rivne", "Rivne"), ("Ternopil", "Ternopil"), ("Ivano-Frankivsk", "Ivano-Frankivsk"),
            ("Chernivtsi", "Chernivtsi"), ("Khmelnytskyi", "Khmelnytskyy"), ("Vinnytsia", "Vinnytsya"),
            ("Zhytomyr", "Zhytomyr"), ("Uman", "Uman"), ("Odesa", "Odessa"), ("Mykolaiv", "Mykolayiv"),
            ("Kropyvnytskyi", "Kirovohrad"), ("Cherkasy", "Cherkasy"), ("Bila Tserkva", "Bila Tserkva"),
            ("Kamianets-Podilskyi", "Kamyanets-Podilskyy"), ("Kovel", "Kovel")],
    "uae": [("Kharkiv", "Kharkiv"), ("Poltava", "Poltava"), ("Dnipro", "Dnipro"), ("Kryvyi Rih", "Kryvyy Rih"),
            ("Donetsk", "Donetsk"), ("Luhansk", "Luhansk"), ("Mariupol", "Mariupol"), 
            ("Kremenchuk", "Kremenchuk"), ("Horlivka", "Horlivka"), ("Kramatorsk", "Kramatorsk"),
            ("Melitopol", "Melitopol"), ("Berdyansk", "Berdyansk")],
    "crimea": [("Simferopol", "Simferopol"), ("Sevastopol", "Sevastapol")],
    "zakarpattia": [("Uzhhorod", "Uzhgorod"), ("Mukachevo", [22.7178, 48.4392])],
    "belgorod": [("Belgorod", "Belgorod"), ("Stary Oskol", "Starsy Oskol")],
}
CITY_COUNTRY = {"Vilnius": "Lithuania", "Kaunas": "Lithuania", "Klaipeda": "Lithuania", "Siauliai": "Lithuania",
                "Panevezys": "Lithuania", "Marijampole": "Lithuania"}

CORNER_STRIDE_KM = 90.0
CORNER_MIN_PX = 7.0
CORNER_MAX_SNAP = 14.0
AREA_PAD = 140
VORONOI_PAD = 400
SIMPLIFY_PX = 0.9
MIN_CORNERS = 10
ANCHOR_MAX_MOVE = 8.0


def inverse_puwg(e, n):
    e = np.asarray(e, dtype=np.float64)
    n = np.asarray(n, dtype=np.float64)
    lat = (n + 5300000.0) / (0.9993 * 111200.0)
    lon = 19.0 + (e - 500000.0) / (0.9993 * 111320.0 * np.cos(np.radians(lat)))
    for _ in range(8):
        e0, n0 = ww.puwg92_np(lat, lon)
        h = 1e-5
        e1, n1 = ww.puwg92_np(lat, lon + h)
        e2, n2 = ww.puwg92_np(lat + h, lon)
        j11 = (e1 - e0) / h
        j21 = (n1 - n0) / h
        j12 = (e2 - e0) / h
        j22 = (n2 - n0) / h
        det = j11 * j22 - j12 * j21
        de = e - e0
        dn = n - n0
        lon = lon + (j22 * de - j12 * dn) / det
        lat = lat + (-j21 * de + j11 * dn) / det
    return lon, lat


def load_old_acts():
    img = np.asarray(Image.open(OLD_ACTS).convert("RGBA")).astype(int)
    dist = {}
    for k, c in OLD_ACT_COLORS.items():
        m = (np.abs(img[:, :, :3] - np.array(c)).sum(axis=2) < 14) & (img[:, :, 3] > 230)
        dist[k] = ndimage.distance_transform_edt(~m)
    return dist


class Remapper:
    def __init__(self):
        self.dist = load_old_acts()

    def offset(self, x, y):
        xi = int(min(max(round(x), 0), 478))
        yi = int(min(max(round(y), 0), 376))
        d = {k: self.dist[k][yi, xi] for k in self.dist}
        dm = min(d.values())
        near = [k for k in d if d[k] <= dm + 4.0 and d[k] <= 30]
        if not near:
            near = [min(d, key=d.get)]
        return (sum(ACT_OFFSETS[k][0] for k in near) / len(near), sum(ACT_OFFSETS[k][1] for k in near) / len(near))

    def point(self, p):
        o = self.offset(p[0], p[1])
        return [int(round(p[0] + o[0])), int(round(p[1] + o[1]))]


def sim_apply(params, e, n, M0):
    logc, th, tx, ty = params
    c = math.exp(logc) / M0
    cs = c * math.cos(th)
    sn = c * math.sin(th)
    gx = cs * e - sn * n + tx
    gy = sn * e + cs * n + ty
    return gx, -gy


def sim_inverse(params, px, py, M0):
    logc, th, tx, ty = params
    c = math.exp(logc) / M0
    gx = np.asarray(px, dtype=np.float64) - tx
    gy = -np.asarray(py, dtype=np.float64) - ty
    cs = math.cos(th)
    sn = math.sin(th)
    e = (cs * gx + sn * gy) / c
    n = (-sn * gx + cs * gy) / c
    return e, n


def raster_poly(geom, params, M0, origin, size):
    img = Image.new("L", (size[0], size[1]), 0)
    d = ImageDraw.Draw(img)
    for p in ww.polygonal(geom).geoms:
        c = np.asarray(p.exterior.coords)
        px, py = sim_apply(params, c[:, 0], c[:, 1], M0)
        d.polygon(list(zip(px - origin[0], py - origin[1])), fill=255)
        for r in p.interiors:
            c = np.asarray(r.coords)
            px, py = sim_apply(params, c[:, 0], c[:, 1], M0)
            d.polygon(list(zip(px - origin[0], py - origin[1])), fill=0)
    return np.asarray(img) > 0


def fit_similarity(real, target_mask, M0, log, label):
    ys, xs = np.nonzero(target_mask)
    x0 = int(xs.min()) - AREA_PAD
    y0 = int(ys.min()) - AREA_PAD
    x1 = int(xs.max()) + AREA_PAD
    y1 = int(ys.max()) + AREA_PAD
    size = (x1 - x0, y1 - y0)
    tgt = np.zeros((size[1], size[0]), dtype=bool)
    ty0 = max(y0, 0)
    tx0 = max(x0, 0)
    sub = target_mask[ty0:y1, tx0:x1]
    tgt[ty0 - y0:ty0 - y0 + sub.shape[0], tx0 - x0:tx0 - x0 + sub.shape[1]] = sub
    simple = real.simplify(2500.0)
    cen = simple.centroid
    tc = (xs.mean(), ys.mean())
    c0 = math.sqrt(tgt.sum() / max(simple.area, 1.0))
    log0 = math.log(c0 * M0)

    def cost(v):
        m = raster_poly(simple, (v[0], v[1], v[2], v[3]), M0, (x0, y0), size)
        iou = (m & tgt).sum() / max((m | tgt).sum(), 1)
        return -iou + 0.0004 * abs(math.degrees(v[1])) + 0.15 * abs(v[0] - log0)

    best = None
    for th0 in (-30, -15, 0, 15, 30):
        for k in (0.9, 1.0, 1.1):
            logc = log0 + math.log(k)
            th = math.radians(th0)
            c = math.exp(logc) / M0
            gx = c * (math.cos(th) * cen.x - math.sin(th) * cen.y)
            gy = c * (math.sin(th) * cen.x + math.cos(th) * cen.y)
            x_init = np.array([logc, th, tc[0] - gx, -tc[1] - gy])
            simplex = [x_init]
            for i, step in enumerate((0.05, 0.1, 12.0, 12.0)):
                v = x_init.copy()
                v[i] += step
                simplex.append(v)
            res = optimize.minimize(cost, x_init, method="Nelder-Mead",
                                    options={"xatol": 1e-3, "fatol": 1e-4, "maxiter": 500,
                                             "initial_simplex": np.array(simplex)})
            if best is None or res.fun < best.fun:
                best = res
    params = tuple(float(v) for v in best.x)
    m = raster_poly(simple, params, M0, (x0, y0), size)
    iou = (m & tgt).sum() / max((m | tgt).sum(), 1)
    log("fit %-12s IoU %.3f scale %.0f m/px rotation %.1f deg" % (
        label, iou, M0 / math.exp(params[0]), math.degrees(params[1])))
    return params, iou


def disk_ring(center_ll, base, target_area, minus_geom):
    e, n = ww.puwg92_np(center_ll[1], center_ll[0])
    c = Point(float(e), float(n))
    b = base if minus_geom is None else base.difference(minus_geom)
    lo, hi = 1000.0, 600000.0
    for _ in range(40):
        mid = 0.5 * (lo + hi)
        a = b.intersection(c.buffer(mid, quad_segs=32)).area
        if a < target_area:
            lo = mid
        else:
            hi = mid
    r = 0.5 * (lo + hi)
    ang = np.linspace(0.0, 2.0 * math.pi, 129)[:-1]
    lon, lat = inverse_puwg(c.x + r * np.cos(ang), c.y + r * np.sin(ang))
    ring = [[round(float(a), 4), round(float(b_), 4)] for a, b_ in zip(lon, lat)]
    return ring, r


def voronoi_cells(masks, shape, pad):
    h, w = shape
    lab = np.zeros((h + 2 * pad, w + 2 * pad), dtype=np.int32)
    names = list(masks)
    for i, nme in enumerate(names):
        lab[pad:pad + h, pad:pad + w][masks[nme]] = i + 1
    dist, idx = ndimage.distance_transform_edt(lab == 0, return_indices=True)
    near = lab[idx[0], idx[1]]
    out = {}
    for i, nme in enumerate(names):
        poly = ww.mask_to_polygon(near == i + 1)
        poly = shapely.transform(poly, lambda c: c - pad)
        out[nme] = poly.simplify(SIMPLIFY_PX)
    return out


def px_poly_to_ll(poly, params, M0):
    rings = []
    for p in ww.polygonal(poly).geoms:
        got = []
        for r in [p.exterior] + list(p.interiors):
            c = np.asarray(r.coords)
            e, n = sim_inverse(params, c[:, 0], c[:, 1], M0)
            lon, lat = inverse_puwg(e, n)
            got.append([[round(float(a), 4), round(float(b), 4)] for a, b in zip(lon, lat)])
        rings.append(got)
    return rings


def longest_increasing(vals):
    import bisect
    tails = []
    tail_idx = []
    prev = [-1] * len(vals)
    for i, v in enumerate(vals):
        k = bisect.bisect_left(tails, v)
        if k == len(tails):
            tails.append(v)
            tail_idx.append(i)
        else:
            tails[k] = v
            tail_idx[k] = i
        prev[i] = tail_idx[k - 1] if k > 0 else -1
    out = []
    i = tail_idx[-1] if tail_idx else -1
    while i >= 0:
        out.append(i)
        i = prev[i]
    return out[::-1]


def make_corners(real_poly, sketch_poly, params, M0, label, log):
    real_main = ww.largest_polygon(real_poly)
    ring = orient(real_main, 1.0).exterior
    sk_ring = orient(ww.largest_polygon(sketch_poly), -1.0).exterior
    length = ring.length
    n = max(MIN_CORNERS * 3, int(length / (CORNER_STRIDE_KM * 1000.0 / 3.0)))
    pts = [ring.interpolate(i * length / n) for i in range(n)]
    e = np.array([p.x for p in pts])
    nn = np.array([p.y for p in pts])
    px, py = sim_apply(params, e, nn, M0)
    snapped = []
    for x, y in zip(px, py):
        d = sk_ring.project(Point(x, y))
        q = sk_ring.interpolate(d)
        snapped.append((d, q.x, q.y, math.hypot(q.x - x, q.y - y)))
    ls = sk_ring.length
    best = []
    for k in range(n):
        seq = []
        idx = []
        for j in range(n):
            i = (k + j) % n
            if snapped[i][3] > CORNER_MAX_SNAP * 2:
                continue
            seq.append((snapped[i][0] - snapped[k][0]) % ls)
            idx.append(i)
        if not seq:
            continue
        keep = longest_increasing(seq)
        if len(keep) > len(best):
            best = [idx[t] for t in keep]
    stride_pts = max(1, int(round(n / max(MIN_CORNERS * 2, 1))))
    chosen = []
    last = None
    for i in best:
        q = snapped[i]
        if q[3] > CORNER_MAX_SNAP:
            continue
        if last is not None and math.hypot(q[1] - last[0], q[2] - last[1]) < CORNER_MIN_PX:
            continue
        chosen.append(i)
        last = (q[1], q[2])
    if len(chosen) > 2 and math.hypot(snapped[chosen[0]][1] - snapped[chosen[-1]][1],
                                      snapped[chosen[0]][2] - snapped[chosen[-1]][2]) < CORNER_MIN_PX:
        chosen = chosen[:-1]
    lon, lat = inverse_puwg(e[chosen], nn[chosen])
    corners = []
    for t, i in enumerate(chosen):
        corners.append({"name": "", "ll": [round(float(lon[t]), 4), round(float(lat[t]), 4)],
                        "px": [round(snapped[i][1], 2), round(snapped[i][2], 2)]})
    worst = max([snapped[i][3] for i in chosen]) if chosen else 0.0
    log("corners %-12s %3d of %3d candidates, ring %.0f km, worst snap %.1f px" % (
        label, len(corners), n, length / 1000.0, worst))
    return corners


def find_cities(wanted):
    places = ww.read_features("ne_10m_populated_places", ["NAMEASCII", "LATITUDE", "LONGITUDE", "ADM0NAME", "POP_MAX"],
                              with_geom=False)
    table = {}
    for d, _ in places:
        table.setdefault(d["NAMEASCII"], []).append(d)
    out = {}
    for label, ne in wanted:
        if isinstance(ne, list):
            out[label] = ne
            continue
        hits = table.get(ne, [])
        if label in CITY_COUNTRY:
            hits = [h for h in hits if h["ADM0NAME"] == CITY_COUNTRY[label]]
        if not hits:
            out[label] = None
            continue
        h = max(hits, key=lambda x: x["POP_MAX"])
        out[label] = [round(h["LONGITUDE"], 4), round(h["LATITUDE"], 4)]
    return out




def fmt(obj, level=0, depth=3):
    pad = " " * (level + 1)
    if isinstance(obj, dict) and level < depth:
        items = ["%s%s: %s" % (pad, json.dumps(k), fmt(v, level + 1, depth)) for k, v in obj.items()]
        return "{\n" + ",\n".join(items) + "\n" + " " * level + "}"
    if isinstance(obj, list) and obj and all(isinstance(x, dict) for x in obj):
        items = [pad + json.dumps(x, ensure_ascii=False) for x in obj]
        return "[\n" + ",\n".join(items) + "\n" + " " * level + "]"
    return json.dumps(obj, ensure_ascii=False)


def assemble_extent(old, parts):
    ext = json.loads(json.dumps(old["extent"]))
    extra = ["RU-BEL", "UA-21", "UA-43", "UA-40"] + UAW_CODES + UAE_CODES + ["BY-VI", "BY-MI", "BY-HM", "BY-MA",
                                                                            "BY-HO"] + LT_CODES
    seen = set()
    ext["admin1"] = [c for c in list(ext["admin1"]) + extra if not (c in seen or seen.add(c))]
    ext["admin1_parts"] = list(ext["admin1_parts"]) + parts
    ext["helper_admin1"] = ["BY-BR", "RU-ROS"]
    return ext


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--smoothing", type=float, default=1e-3)
    args = ap.parse_args()

    def log(s):
        print(s, flush=True)

    old = json.load(open(OLD_LAYOUT, "r", encoding="utf-8"))
    rm = Remapper()

    def remap_entries(entries):
        out = []
        for e in entries:
            d = dict(e)
            d["px"] = rm.point(e["px"])
            out.append(d)
        return out

    rivers = {k: [rm.point(p) for p in v] for k, v in old["rivers_px"].items()}
    rivers["San"].append([404.0, 432.0])
    rivers["Elbe"] = [[53, 288], [61, 292], [85, 294], [98, 303], [101, 315],
                      [112, 320], [117, 327], [118, 337], [125, 345]]
    rivers["Vltava"][-5:] = [[143, 365], [138, 358], [129, 355], [125, 352], [125, 345]]
    sk = ww.load_sketch(os.path.join(ww.ROOT, SKETCH), rivers, CUTS_PX)
    seeds_all = {k: [list(v)] for k, v in OLD_ISLET_SEEDS.items()}
    seeds_all["island"] = [rm.point(old["pieces"]["island"]["seed_px"])]
    seeds_all.update(ISLET_SEEDS_NEW)
    seeds_all.update(NEW_SEEDS)
    seeds_all["main"] = OLD_MAIN_SEEDS
    masks = ww.sketch_pieces(sk, seeds_all)
    main_old = old["pieces"]["main"]
    M0 = PIN_M
    log("M0 %.1f m/px" % M0)
    log("sketch areas (px2): " + ", ".join("%s %.0f" % (k, v[1].area) for k, v in masks.items()))

    parts = [{"name": LT_REST, "code": "LT-AL", "minus": [DRUSKIENIKI]},
             {"name": "Budjak", "code": "UA-51", "within_ll": BUDJAK_RING},
             {"name": "Uman strip", "code": "UA-71", "within_ll": UMAN_RING},
             {"name": "Belarus Hrodna oblast rest", "code": "BY-HR",
              "minus": ["Interwar Bialystok voivodeship, Grodno part"]}]
    regions, kinds, notes = ww.load_regions(assemble_extent(old, parts))
    for rp in RING_PARTS:
        base = ww.clean(shapely.union_all([regions[c] for c in rp["codes"]]))
        minus = shapely.union_all([regions[m] for m in rp["minus"]]) if "minus" in rp else None
        target = masks[rp["piece"]][1].area * M0 * M0
        ring, r = disk_ring(rp["center_ll"], base, target, minus)
        spec = {"name": rp["name"], "codes": rp["codes"], "within_ll": ring}
        if "minus" in rp:
            spec["minus"] = rp["minus"]
        if "pad_ll" in rp:
            spec["pad_ll"] = rp["pad_ll"]
        parts.append(spec)
        log("ring %-34s r=%.1f km target %.0f km2" % (rp["name"], r / 1000.0, target / 1e6))
    parts.append({"name": "Belarus Brest oblast rest", "code": "BY-BR",
                  "minus": ["Interwar Bialystok voivodeship, Bialowieza part", "Brest surroundings"]})
    ext = assemble_extent(old, parts)
    regions, kinds, notes = ww.load_regions(ext)

    fits = {}
    group_cells = {}
    for gname, g in GROUPS.items():
        real = ww.clean(shapely.union_all([regions[n] for n in g["names"]]))
        sketch_names = list(g["sketch"])
        if g.get("minus"):
            real = ww.clean(real.difference(shapely.union_all([regions[m] for m in g["minus"]])))
        if gname == "uae":
            real = ww.clean(shapely.union_all([real, regions["UA-43"], regions["UA-40"]]))
            sketch_names.append("crimea")
        target = np.zeros((sk["height"], sk["width"]), dtype=bool)
        for nme in sketch_names:
            target |= masks[nme][0]
        params, iou = fit_similarity(real, target, M0, log, gname)
        fits[gname] = params
        if g["voronoi"]:
            cells = voronoi_cells({nme: masks[nme][0] for nme in g["voronoi"]}, (sk["height"], sk["width"]),
                                  VORONOI_PAD)
            group_cells[gname] = {nme: px_poly_to_ll(c, params, M0) for nme, c in cells.items()}
    piece_fit = {}
    for gname, g in GROUPS.items():
        for nme in g["voronoi"]:
            piece_fit[nme] = fits[gname]
    piece_fit["ua_e_main"] = fits["uae"]
    for nme, names in SINGLE_FITS.items():
        real = ww.clean(shapely.union_all([regions[n] for n in names]))
        if nme in SINGLE_EXCLUDE:
            real = ww.clean(real.difference(shapely.union_all([regions[m] for m in SINGLE_EXCLUDE[nme]])))
        piece_fit[nme], _ = fit_similarity(real, masks[nme][0], M0, log, nme)

    pieces = {}
    for nme, seed in OLD_ISLET_SEEDS.items():
        spec = dict(old["pieces"][nme])
        spec.pop("seed_px")
        spec["seeds_px"] = [seed]
        pieces[nme] = spec
    for rp in RING_PARTS:
        pieces[rp["piece"]] = {"kind": "islet", "seeds_px": ISLET_SEEDS_NEW[rp["piece"]], "admin1": [rp["name"]]}
    island = dict(old["pieces"]["island"])
    island.pop("seed_px")
    island["seeds_px"] = [rm.point(old["pieces"]["island"]["seed_px"])]
    island["corners"] = remap_entries(island["corners"])
    island["anchors"] = remap_entries(island["anchors"])
    pieces["island"] = island
    new_names = ["suwalki_lt", "zakarpattia", "crimea", "belgorod", "ua_w_tip", "ua_w_south"]
    pieces["suwalki_lt"] = {"kind": "tps", "seeds_px": NEW_SEEDS["suwalki_lt"], "region_names": SINGLE_FITS["suwalki_lt"]}
    for nme in ("zakarpattia", "crimea", "belgorod", "ua_w_tip", "ua_w_south"):
        pieces[nme] = {"kind": "tps", "seeds_px": NEW_SEEDS[nme], "region_names": SINGLE_FITS[nme]}
        if nme in SINGLE_EXCLUDE:
            pieces[nme]["exclude_names"] = SINGLE_EXCLUDE[nme]
    for gname, g in GROUPS.items():
        for nme in g["voronoi"]:
            spec = {"kind": "tps", "seeds_px": NEW_SEEDS[nme], "region_names": g["names"],
                    "cell_ll": group_cells[gname][nme]}
            if gname == "lt":
                spec["exclude_names"] = [DRUSKIENIKI]
            pieces[nme] = spec
            new_names.append(nme)
    pieces["ua_e_main"] = {"kind": "tps", "seeds_px": NEW_SEEDS["ua_e_main"], "region_names": UAE_CODES,
                           "fill_holes": True, "smoothing": 0.02}
    new_names.append("ua_e_main")
    for nme in new_names:
        pieces[nme]["corners"] = []
        pieces[nme]["anchors"] = []
    pieces["main"] = {"kind": "tps", "rest": True, "seeds_px": OLD_MAIN_SEEDS,
                      "corners": remap_entries(main_old["corners"]), "anchors": remap_entries(main_old["anchors"])}
    order = ["rugen", "berlin", "gorzow", "bydgoszcz", "grudziadz", "minsk", "kyiv", "kherson", "zaporizhzhia",
             "brest", "rostov", "island", "suwalki_lt", "zakarpattia", "crimea", "belgorod", "ua_w_tip",
             "ua_w_south", "lt_west", "lt_east", "by_left", "by_right", "by_mid", "by_bottom", "ua_w_left",
             "ua_w_mid", "ua_e_main", "main"]
    colors = dict(old["acts"]["colors"])
    colors.update({k: list(v) for k, v in NEW_ACT_COLORS.items()})
    layout = {"version": 2, "sketch": SKETCH, "metres_per_px": PIN_M, "cuts_px": CUTS_PX,
              "keep_tps_pairs": [["island", "main"]], "lake_pieces": {"ua_w_mid": "kyiv"},
              "separate_pieces": [k for k in order if k not in OLD_PIECES], "separate_gap": 4.0,
              "overflow_keep": {"ua_w_south": {"anchor": "Odesa", "radius": 14.0}},
              "extent": ext,
              "acts": {"image": SKETCH, "colors": colors, "pieces": {
                  "pomorze": ["island", "rugen", "berlin", "gorzow", "bydgoszcz", "grudziadz"],
                  "podlasie_mazury": ["main", "suwalki_lt"],
                  "centrum": ["main"], "czechoslowacja_krakow": ["main"], "praga_luzyce": ["main"],
                  "lublin_lwow": ["main", "zakarpattia", "brest"],
                  "litwa": ["lt_west", "lt_east"],
                  "bialorus": ["by_left", "by_right", "by_mid", "by_bottom", "minsk"],
                  "ukraina_zachod": ["ua_w_left", "ua_w_mid", "ua_w_south", "ua_w_tip", "kyiv"],
                  "ukraina_wschod": ["ua_e_main", "crimea", "zaporizhzhia", "kherson"],
                  "rosja_pogranicze": ["belgorod", "rostov"]}},
              "pieces": {k: pieces[k] for k in order}, "rivers_px": rivers}
    warp0 = ww.WorldWarp.prepare(layout)
    reals = warp0.reals
    for nme in new_names:
        log("real %-12s %8.0f km2, sketch %6.0f px2 = %8.0f km2" % (
            nme, reals[nme].area / 1e6, warp0.masks[nme][1].area, warp0.masks[nme][1].area * M0 * M0 / 1e6))
    for nme in new_names:
        pieces[nme]["corners"] = make_corners(reals[nme], warp0.masks[nme][1], piece_fit[nme], M0, nme, log)

    wanted = [c for lst in CITIES.values() for c in lst]
    found = find_cities(wanted)
    for label, ll in found.items():
        if ll is None:
            log("city %s not found in Natural Earth" % label)
            continue
        e, n = ww.puwg92_np(ll[1], ll[0])
        pt = Point(float(e), float(n))
        owner = [nme for nme in new_names if reals[nme].contains(pt)]
        if not owner:
            log("city %-18s lies in no new piece, skipped" % label)
            continue
        pieces[owner[0]]["anchors"].append({"name": label, "ll": ll, "px": None})
    for nme in new_names:
        spec = pieces[nme]
        if not spec["anchors"]:
            continue
        pc = ww.Piece(nme, {"corners": spec["corners"], "anchors": []}, reals[nme], warp0.masks[nme][0],
                      warp0.masks[nme][1], args.smoothing)
        inner = ndimage.distance_transform_edt(warp0.masks[nme][0]) >= 3.0
        if not inner.any():
            inner = warp0.masks[nme][0]
        d_in, idx = ndimage.distance_transform_edt(~inner, return_indices=True)
        for a in spec["anchors"]:
            e, n = ww.puwg92_np(a["ll"][1], a["ll"][0])
            fx, fy = pc.forward_px(np.array([float(e)]), np.array([float(n)]))
            x = float(fx[0])
            y = float(fy[0])
            xi = int(min(max(round(x), 0), sk["width"] - 1))
            yi = int(min(max(round(y), 0), sk["height"] - 1))
            if not inner[yi, xi]:
                xi2 = int(idx[1][yi, xi])
                yi2 = int(idx[0][yi, xi])
                moved = math.hypot(xi2 - x, yi2 - y)
                log("anchor %-18s [%s] predicted %.1f,%.1f outside, %s %d,%d (%.1f px)" % (
                    a["name"], nme, x, y, "dropped, would move to" if moved > ANCHOR_MAX_MOVE else "moved to",
                    xi2, yi2, moved))
                if moved > ANCHOR_MAX_MOVE:
                    continue
                x = float(xi2)
                y = float(yi2)
            a["px"] = [round(x, 1), round(y, 1)]

    for nme in new_names:
        pieces[nme]["anchors"] = [a for a in pieces[nme]["anchors"] if a["px"] is not None]
    with open(OUT_LAYOUT, "w", encoding="utf-8") as f:
        f.write(fmt(layout) + "\n")
    log("wrote %s" % OUT_LAYOUT)


if __name__ == "__main__":
    main()
