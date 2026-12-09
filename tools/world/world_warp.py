import json
import math
import os

import numpy as np
import shapely
import shapely.ops
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.interpolate import RBFInterpolator
from shapely.geometry import MultiPolygon, Point, Polygon
from shapely.geometry.polygon import orient

import shapefile

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
NE_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cache", "ne")

_A = 6378137.0
_F = 1.0 / 298.257222101
_E2 = _F * (2.0 - _F)
_EP2 = _E2 / (1.0 - _E2)
_K0 = 0.9993
_LON0 = math.radians(19.0)
_FE = 500000.0
_FN = -5300000.0
_E4 = _E2 * _E2
_E6 = _E4 * _E2
_M1 = 1.0 - _E2 / 4.0 - 3.0 * _E4 / 64.0 - 5.0 * _E6 / 256.0
_M2 = 3.0 * _E2 / 8.0 + 3.0 * _E4 / 32.0 + 45.0 * _E6 / 1024.0
_M3 = 15.0 * _E4 / 256.0 + 45.0 * _E6 / 1024.0
_M4 = 35.0 * _E6 / 3072.0

DENSIFY_DEG = 0.02
NORM_M = 100000.0
LAKE_MIN_AREA = 20
RIVER_OPEN = 5
RIVER_ZONE = 19
FILL_MIN_VALUE = 45
CUT_WIDTH = 3
SEED_MAX_D = 8.0


def puwg92_np(lat, lon):
    p = np.radians(np.asarray(lat, dtype=np.float64))
    l = np.radians(np.asarray(lon, dtype=np.float64))
    sp = np.sin(p)
    cp = np.cos(p)
    tp = np.tan(p)
    n = _A / np.sqrt(1.0 - _E2 * sp * sp)
    t = tp * tp
    c = _EP2 * cp * cp
    a = (l - _LON0) * cp
    m = _A * (_M1 * p - _M2 * np.sin(2 * p) + _M3 * np.sin(4 * p) - _M4 * np.sin(6 * p))
    x = _K0 * n * (a + (1 - t + c) * a ** 3 / 6.0 + (5 - 18 * t + t * t + 72 * c - 58 * _EP2) * a ** 5 / 120.0)
    y = _K0 * (m + n * tp * (a * a / 2.0 + (5 - t + 9 * c + 4 * c * c) * a ** 4 / 24.0
                             + (61 - 58 * t + t * t + 600 * c - 330 * _EP2) * a ** 6 / 720.0))
    return _FE + x, _FN + y


def project_geom(geom_ll):
    g = shapely.segmentize(geom_ll, DENSIFY_DEG)

    def fn(c):
        e, n = puwg92_np(c[:, 1], c[:, 0])
        return np.stack([e, n], axis=1)

    return shapely.transform(g, fn)


def polygonal(geom):
    if geom.is_empty:
        return MultiPolygon()
    if geom.geom_type == "Polygon":
        return MultiPolygon([geom])
    if geom.geom_type == "MultiPolygon":
        return geom
    parts = [g for g in getattr(geom, "geoms", []) if g.geom_type in ("Polygon", "MultiPolygon")]
    out = []
    for g in parts:
        out.extend(g.geoms if g.geom_type == "MultiPolygon" else [g])
    return MultiPolygon(out)


def largest_polygon(geom):
    mp = polygonal(geom)
    return max(mp.geoms, key=lambda g: g.area)


def clean(geom):
    return polygonal(geom.buffer(0))


def read_features(layer, fields, keep=None, with_geom=True):
    path = os.path.join(NE_DIR, layer, layer + ".shp")
    r = shapefile.Reader(path, encoding="utf-8")
    names = [f[0] for f in r.fields[1:]]
    idx = [names.index(f) for f in fields]
    out = []
    for i in range(len(r)):
        rec = r.record(i)
        d = {f: rec[j] for f, j in zip(fields, idx)}
        if keep is not None and not keep(d):
            continue
        geom = None
        if with_geom:
            s = r.shape(i)
            if s.shapeType == 0:
                continue
            geom = shapely.geometry.shape(s.__geo_interface__)
        out.append((d, geom))
    return out


def river_zone(rivers_px, width, height):
    img = Image.new("L", (width, height), 0)
    d = ImageDraw.Draw(img)
    r = RIVER_ZONE / 2.0
    for pts in rivers_px.values():
        d.line([tuple(p) for p in pts], fill=255, width=RIVER_ZONE, joint="curve")
        for x, y in pts:
            d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    return np.asarray(img) > 0


def load_sketch(path, rivers_px, cuts=()):
    img = Image.open(path).convert("RGBA")
    arr = np.asarray(img)
    alpha = arr[:, :, 3]
    h, w = alpha.shape
    pad = RIVER_OPEN // 2
    raw = alpha < 128
    padded = np.pad(raw, pad, mode="edge")
    opened = ndimage.binary_opening(padded, structure=np.ones((RIVER_OPEN, RIVER_OPEN)))[pad:-pad, pad:-pad]
    zone = river_zone(rivers_px, w, h)
    water = np.where(zone, opened, raw)
    lab, n = ndimage.label(water)
    border = set(np.unique(np.concatenate([lab[0, :], lab[-1, :], lab[:, 0], lab[:, -1]])).tolist()) - {0}
    sea = np.isin(lab, list(border))
    lakes = np.zeros_like(water)
    for i in range(1, n + 1):
        if i in border:
            continue
        m = lab == i
        if m.sum() >= LAKE_MIN_AREA:
            lakes |= m
    land = ~sea
    fill = (alpha >= 128) & (arr[:, :, :3].max(axis=2) > FILL_MIN_VALUE)
    if cuts:
        cut_img = Image.new("L", (w, h), 0)
        cut_draw = ImageDraw.Draw(cut_img)
        for pts in cuts:
            cut_draw.line([tuple(p) for p in pts], fill=255, width=CUT_WIDTH)
        fill &= np.asarray(cut_img) == 0
    dark = (alpha >= 128) & ~fill
    dark_lab, _ = ndimage.label(dark)
    touching = np.unique(dark_lab[ndimage.binary_dilation(fill, iterations=2) & dark])
    lone = dark & ~np.isin(dark_lab, touching)
    blobs, _ = ndimage.label(fill | lone)
    return {"alpha": alpha, "water": water, "sea": sea, "lakes": lakes, "land": land, "width": w, "height": h,
            "blobs": blobs, "fill_blobs": blobs > 0}


def mask_to_polygon(mask):
    boxes = []
    for y in range(mask.shape[0]):
        row = np.concatenate([[0], mask[y].astype(np.int8), [0]])
        d = np.diff(row)
        starts = np.nonzero(d == 1)[0]
        ends = np.nonzero(d == -1)[0]
        for s, e in zip(starts, ends):
            boxes.append((s, y, e, y + 1))
    if not boxes:
        return MultiPolygon()
    arr = np.array(boxes, dtype=np.float64)
    geoms = shapely.box(arr[:, 0], arr[:, 1], arr[:, 2], arr[:, 3])
    return polygonal(shapely.union_all(geoms).simplify(0.5))


def sketch_pieces(sk, seeds, separate=(), gap=0.0):
    blobs = sk["blobs"]
    dist, idx = ndimage.distance_transform_edt(blobs == 0, return_indices=True)
    nearest = blobs[idx[0], idx[1]]
    ids = {}
    for name, pts in seeds.items():
        got = set()
        for sx, sy in pts:
            sx = int(sx)
            sy = int(sy)
            if dist[sy, sx] > SEED_MAX_D:
                raise ValueError("seed of piece %s at %d,%d is %.1f px from any fill" % (name, sx, sy, dist[sy, sx]))
            got.add(int(nearest[sy, sx]))
        ids[name] = got
    used = {}
    for name, got in ids.items():
        for b in got:
            if b in used:
                raise ValueError("pieces %s and %s share a sketch fill blob" % (used[b], name))
            used[b] = name
    out = {}
    for name, got in ids.items():
        mask = np.isin(nearest, list(got)) & (dist <= SEED_MAX_D) & sk["land"] & ~sk["lakes"]
        out[name] = (mask, None)
    if separate and gap > 0:
        names = list(out)
        dists = {n: ndimage.distance_transform_edt(~out[n][0]) for n in names}
        cut = {n: out[n][0].copy() for n in names}
        for i, a in enumerate(names):
            for b in names[i + 1:]:
                if a not in separate and b not in separate:
                    continue
                cut[a] &= ~(dists[b] <= gap / 2.0)
                cut[b] &= ~(dists[a] <= gap / 2.0)
        out = {n: (cut[n], None) for n in names}
    return {n: (m, mask_to_polygon(m)) for n, (m, _) in out.items()}


def umeyama(src, dst):
    n = len(src)
    mx = src.mean(axis=0)
    my = dst.mean(axis=0)
    xc = src - mx
    yc = dst - my
    cov = yc.T @ xc / n
    u, d, vt = np.linalg.svd(cov)
    s = np.eye(2)
    if np.linalg.det(u) * np.linalg.det(vt) < 0:
        s[1, 1] = -1.0
    rot = u @ s @ vt
    var = (xc ** 2).sum() / n
    c = float(np.trace(np.diag(d) @ s) / var)
    t = my - c * rot @ mx
    return c, rot, t


def snap_to_ring(poly, x, y):
    ring = poly.exterior
    d = ring.project(Point(x, y))
    p = ring.interpolate(d)
    return p.x, p.y, math.hypot(p.x - x, p.y - y), d


class Piece:
    kind = "tps"

    def __init__(self, name, spec, real_poly, sketch_mask, sketch_poly, smoothing):
        self.name = name
        self.real_poly = real_poly
        self.real_main = largest_polygon(real_poly)
        self.sketch_mask = sketch_mask
        self.sketch_poly = sketch_poly
        self.sketch_main = largest_polygon(sketch_poly)
        shapely.prepare(self.real_poly)
        shapely.prepare(self.sketch_poly)
        self.smoothing = smoothing
        self.corners = []
        for c in spec["corners"]:
            e, n = puwg92_np(c["ll"][1], c["ll"][0])
            e = float(e)
            n = float(n)
            se, sn, dr, sr = snap_to_ring(self.real_main, e, n)
            px, py, dp, sp = snap_to_ring(self.sketch_main, c["px"][0], c["px"][1])
            self.corners.append({"name": c["name"], "real": (se, sn), "real_dist": dr, "real_pos": sr,
                                 "px": (px, py), "px_dist": dp, "px_pos": sp, "px_orig": tuple(c["px"]),
                                 "ll": tuple(c["ll"])})
        self.anchors = []
        for a in spec["anchors"]:
            e, n = puwg92_np(a["ll"][1], a["ll"][0])
            self.anchors.append({"name": a["name"], "en": (float(e), float(n)), "px": tuple(a["px"]),
                                 "ll": tuple(a["ll"])})
        src = np.array([c["real"] for c in self.corners] + [a["en"] for a in self.anchors])
        dst = np.array([(c["px"][0], -c["px"][1]) for c in self.corners] + [(a["px"][0], -a["px"][1]) for a in self.anchors])
        self.src = src
        self.dst = dst
        self.sim_scale, self.sim_rot, self.sim_t = umeyama(src, dst)
        sim = self._sim(src)
        self.sim_rms = float(np.sqrt(((sim - dst) ** 2).sum(axis=1).mean()))
        self.rotation_deg = math.degrees(math.atan2(self.sim_rot[1, 0], self.sim_rot[0, 0]))
        self.src_mean = src.mean(axis=0)
        self.tps = RBFInterpolator((src - self.src_mean) / NORM_M, dst - sim, kernel="thin_plate_spline",
                                   degree=1, smoothing=smoothing)
        self.metres_per_px = 1.0 / self.sim_scale
        self.reverse = None

    def _sim(self, en):
        return self.sim_scale * (en @ self.sim_rot.T) + self.sim_t

    def forward_px(self, e, n):
        en = np.stack([np.ravel(e), np.ravel(n)], axis=1).astype(np.float64)
        out = self._sim(en) + self.tps((en - self.src_mean) / NORM_M)
        shape = np.shape(e)
        return out[:, 0].reshape(shape), (-out[:, 1]).reshape(shape)

    def build_reverse(self, step=3000.0, neighbors=48):
        minx, miny, maxx, maxy = self.real_poly.bounds
        gx = np.arange(math.floor(minx / step) * step, maxx + step, step)
        gy = np.arange(math.floor(miny / step) * step, maxy + step, step)
        xx, yy = np.meshgrid(gx, gy)
        xx = xx.ravel()
        yy = yy.ravel()
        inside = shapely.contains_xy(self.real_poly, xx, yy)
        xx = xx[inside]
        yy = yy[inside]
        px, py = self.forward_px(xx, yy)
        pts = np.stack([px, py], axis=1) / 100.0
        vals = (np.stack([xx, yy], axis=1) - self.src_mean) / NORM_M
        self.reverse = RBFInterpolator(pts, vals, kernel="thin_plate_spline", degree=1, neighbors=neighbors)

    def inverse_px(self, px, py, steps=3, h=500.0):
        px = np.ravel(px).astype(np.float64)
        py = np.ravel(py).astype(np.float64)
        if self.reverse is None:
            self.build_reverse()
        en = self.reverse(np.stack([px, py], axis=1) / 100.0) * NORM_M + self.src_mean
        e = en[:, 0].copy()
        n = en[:, 1].copy()
        for _ in range(steps):
            fx, fy = self.forward_px(e, n)
            ax, ay = self.forward_px(e + h, n)
            bx, by = self.forward_px(e - h, n)
            cx, cy = self.forward_px(e, n + h)
            dx, dy = self.forward_px(e, n - h)
            j11 = (ax - bx) / (2 * h)
            j21 = (ay - by) / (2 * h)
            j12 = (cx - dx) / (2 * h)
            j22 = (cy - dy) / (2 * h)
            det = j11 * j22 - j12 * j21
            det = np.where(np.abs(det) < 1e-18, 1e-18, det)
            rx = fx - px
            ry = fy - py
            e = e - (j22 * rx - j12 * ry) / det
            n = n - (-j21 * rx + j11 * ry) / det
        return e, n


def extend_line(line, dist):
    c = list(line.coords)
    (x0, y0), (x1, y1) = c[1], c[0]
    d0 = math.hypot(x1 - x0, y1 - y0)
    (x2, y2), (x3, y3) = c[-2], c[-1]
    d1 = math.hypot(x3 - x2, y3 - y2)
    head = (x1 + (x1 - x0) / d0 * dist, y1 + (y1 - y0) / d0 * dist)
    tail = (x3 + (x3 - x2) / d1 * dist, y3 + (y3 - y2) / d1 * dist)
    return shapely.LineString([head] + c + [tail])


def split_by_river(poly, river_name, keep_pts, notes):
    feats = read_features("ne_10m_rivers_lake_centerlines", ["name"], keep=lambda d: d["name"] == river_name)
    if not feats:
        raise ValueError("river %s not found in ne_10m_rivers_lake_centerlines" % river_name)
    merged = shapely.line_merge(shapely.union_all([project_geom(g) for _, g in feats]))
    inside = merged.intersection(poly)
    lines = [g for g in getattr(inside, "geoms", [inside]) if g.geom_type == "LineString"]
    merged_inside = shapely.line_merge(shapely.union_all(lines))
    pieces = list(getattr(merged_inside, "geoms", [merged_inside]))
    line = max(pieces, key=lambda g: g.length)
    cut = extend_line(line, 150000.0)
    parts = list(shapely.ops.split(poly, cut).geoms)
    keep = [g for g in parts if any(g.contains(shapely.Point(x, y)) for x, y in keep_pts)]
    if not keep:
        raise ValueError("no part of the split by %s contains a keep point" % river_name)
    notes.append("split by %s: layer ne_10m_rivers_lake_centerlines, %d feature(s), %d line piece(s) inside polygon, "
                 "used the longest (%.0f km), %d parts, kept %d (%.0f km2 of %.0f km2)" % (
                     river_name, len(feats), len(pieces), line.length / 1000.0, len(parts), len(keep),
                     sum(g.area for g in keep) / 1e6, poly.area / 1e6))
    return shapely.union_all(keep)


def part_code_list(part):
    return list(part["codes"]) if "codes" in part else [part["code"]]


def ll_polygons(polys):
    out = []
    for rings in polys:
        out.append(Polygon(rings[0], rings[1:]))
    return clean(project_geom(shapely.union_all(out)))


def load_regions(extent_cfg):
    notes = []
    parts_cfg = extent_cfg.get("admin1_parts", [])
    helpers = list(extent_cfg.get("helper_admin1", []))
    part_codes = []
    for p in parts_cfg:
        part_codes.extend(part_code_list(p))
    regions = {}
    a0 = read_features("ne_10m_admin_0_countries", ["ADM0_A3"], keep=lambda d: d["ADM0_A3"] in extent_cfg["admin0"])
    found = {}
    for d, g in a0:
        found.setdefault(d["ADM0_A3"], []).append(g)
    for code in extent_cfg["admin0"]:
        if code not in found:
            raise ValueError("admin0 %s not found" % code)
        regions[code] = clean(project_geom(shapely.union_all(found[code])))
    a1 = read_features("ne_10m_admin_1_states_provinces", ["iso_3166_2", "adm0_a3", "name"],
                       keep=lambda d: d["iso_3166_2"] in extent_cfg["admin1"] or d["iso_3166_2"] in part_codes
                       or d["iso_3166_2"] in helpers or d["adm0_a3"] == "POL")
    found1 = {}
    voiv = {}
    for d, g in a1:
        if d["iso_3166_2"] in extent_cfg["admin1"] or d["iso_3166_2"] in part_codes or d["iso_3166_2"] in helpers:
            found1.setdefault(d["iso_3166_2"], []).append(g)
        if d["adm0_a3"] == "POL":
            voiv.setdefault("PL " + d["name"], []).append(g)
    for code in list(extent_cfg["admin1"]) + part_codes + helpers:
        if code not in found1:
            raise ValueError("admin1 %s not found" % code)
    for code in list(extent_cfg["admin1"]) + helpers:
        regions[code] = clean(project_geom(shapely.union_all(found1[code])))
    kinds = {code: "admin0" for code in extent_cfg["admin0"]}
    kinds.update({code: "admin1" for code in extent_cfg["admin1"]})
    kinds.update({code: "helper" for code in helpers})
    for part in parts_cfg:
        base = clean(project_geom(shapely.union_all([g for c in part_code_list(part) for g in found1[c]])))
        if "within_ll" in part:
            ring = clean(project_geom(Polygon(part["within_ll"])))
            geom = base.intersection(ring)
            if "pad_ll" in part:
                pe, pn = puwg92_np(part["pad_ll"][1], part["pad_ll"][0])
                geom = clean(geom.union(Point(float(pe), float(pn)).buffer(part["pad_ll"][2])))
            notes.append("part %s: %s within ring, %.0f km2 of %.0f km2" % (
                part["name"], "+".join(part_code_list(part)), geom.area / 1e6, base.area / 1e6))
        elif "split_by_river" in part:
            keep_pts = [tuple(float(v) for v in puwg92_np(lat, lon)) for lon, lat in part["keep_ll"]]
            geom = split_by_river(base, part["split_by_river"], keep_pts, notes)
        elif "minus" in part:
            geom = base
        else:
            raise ValueError("unknown admin1 part spec %s" % part["name"])
        if "minus" in part:
            before = geom.area
            geom = geom.difference(shapely.union_all([regions[m] for m in part["minus"]]))
            notes.append("part %s: minus %s, %.0f km2 of %.0f km2" % (
                part["name"], ", ".join(part["minus"]), geom.area / 1e6, before / 1e6))
        regions[part["name"]] = clean(geom)
        kinds[part["name"]] = "admin1"
    for name, gs in voiv.items():
        regions[name] = clean(project_geom(shapely.union_all(gs)))
        kinds[name] = "voivodeship"
    return regions, kinds, notes


class Islet:
    kind = "islet"

    def __init__(self, name, real_poly, sketch_mask, sketch_poly, rot, how):
        self.name = name
        self.how = how
        self.real_poly = real_poly
        self.real_main = largest_polygon(real_poly)
        self.sketch_mask = sketch_mask
        self.sketch_poly = sketch_poly
        self.sketch_main = largest_polygon(sketch_poly)
        shapely.prepare(self.real_poly)
        shapely.prepare(self.sketch_poly)
        self.real_area = real_poly.area
        self.sketch_area = sketch_poly.area
        self.sim_rot = rot
        self.rotation_deg = math.degrees(math.atan2(rot[1, 0], rot[0, 0]))
        self.sim_scale = math.sqrt(self.sketch_area / self.real_area)
        self.metres_per_px = 1.0 / self.sim_scale
        rc = real_poly.centroid
        sc = sketch_poly.centroid
        self.sim_t = np.array([sc.x, -sc.y]) - self.sim_scale * rot @ np.array([rc.x, rc.y])
        warped = shapely.transform(self.real_main, lambda c: np.stack(self.forward_px(c[:, 0], c[:, 1]), axis=1))
        self.iou = warped.intersection(self.sketch_main).area / max(warped.union(self.sketch_main).area, 1e-9)
        self.corners = []
        self.anchors = []

    def forward_px(self, e, n):
        en = np.stack([np.ravel(e), np.ravel(n)], axis=1).astype(np.float64)
        out = self.sim_scale * (en @ self.sim_rot.T) + self.sim_t
        shape = np.shape(e)
        return out[:, 0].reshape(shape), (-out[:, 1]).reshape(shape)

    def inverse_px(self, px, py):
        tgt = np.stack([np.ravel(px), -np.ravel(py)], axis=1).astype(np.float64)
        en = ((tgt - self.sim_t) @ self.sim_rot) / self.sim_scale
        return en[:, 0], en[:, 1]


def main_scale(spec):
    src = []
    dst = []
    for a in spec["anchors"]:
        e, n = puwg92_np(a["ll"][1], a["ll"][0])
        src.append((float(e), float(n)))
        dst.append((a["px"][0], -a["px"][1]))
    c, _, _ = umeyama(np.array(src), np.array(dst))
    return 1.0 / c


def islet_geometry(spec, extent, regions, area, notes, name):
    keys = [k for k in ("admin1", "part_containing_ll", "center_ll", "segment_ll") if k in spec]
    if len(keys) != 1:
        raise ValueError("islet %s needs exactly one geometry key, has %s" % (name, keys))
    key = keys[0]
    if key == "admin1":
        return clean(shapely.union_all([regions[c] for c in spec["admin1"]])), "admin1 " + "+".join(spec["admin1"])
    if key == "part_containing_ll":
        e, n = puwg92_np(spec[key][1], spec[key][0])
        pt = shapely.Point(float(e), float(n))
        parts = polygonal(extent).geoms
        hits = [g for g in parts if g.contains(pt)]
        if not hits:
            raise ValueError("islet %s: no extent part contains %s" % (name, spec[key]))
        notes.append("islet %s: extent part containing %s has %.0f km2, extent has %d parts" % (
            name, spec[key], hits[0].area / 1e6, len(parts)))
        return clean(hits[0]), "extent part"
    if key == "center_ll":
        e, n = puwg92_np(spec[key][1], spec[key][0])
        r = math.sqrt(area / math.pi)
        return shapely.Point(float(e), float(n)).buffer(r, quad_segs=32), "disk r=%.1f km" % (r / 1000.0)
    pts = [tuple(float(v) for v in puwg92_np(lat, lon)) for lon, lat in spec[key]]
    seg = shapely.LineString(pts)
    length = seg.length
    r = (-length + math.sqrt(length * length + math.pi * area)) / math.pi
    return seg.buffer(r, quad_segs=32), "capsule L=%.1f km r=%.1f km" % (length / 1000.0, r / 1000.0)


def fill_holes(geom):
    return clean(shapely.union_all([Polygon(p.exterior) for p in polygonal(geom).geoms]))


def tps_region(spec, regions):
    geom = None
    if "region_ll" in spec:
        geom = clean(project_geom(Polygon(spec["region_ll"])))
    if "region_names" in spec:
        names = clean(shapely.union_all([regions[n] for n in spec["region_names"]]))
        geom = names if geom is None else clean(geom.intersection(names))
    if "cell_ll" in spec:
        cell = ll_polygons(spec["cell_ll"])
        geom = cell if geom is None else clean(geom.intersection(cell))
    if geom is None:
        raise ValueError("piece has no region")
    if "exclude_names" in spec:
        geom = clean(geom.difference(shapely.union_all([regions[n] for n in spec["exclude_names"]])))
    return geom


class WorldWarp:
    def __init__(self):
        self.pieces = {}
        self.order = []
        self.tps_names = []
        self.islet_names = []
        self.sketch = None
        self.layout = None
        self.regions = {}
        self.region_kinds = {}
        self.notes = []
        self.extent = None
        self.metres_per_px = None
        self.m0 = None
        self.main_name = None

    @classmethod
    def prepare(cls, layout):
        self = cls()
        if layout.get("version") != 2:
            raise ValueError("layout version 2 required")
        self.layout = layout
        sk = load_sketch(os.path.join(ROOT, layout["sketch"]), layout["rivers_px"], layout.get("cuts_px", ()))
        self.sketch = sk
        specs = layout["pieces"]
        self.masks = sketch_pieces(sk, {k: v["seeds_px"] for k, v in specs.items()}, set(layout.get("separate_pieces", [])),
                                   layout.get("separate_gap", 0.0))
        self.regions, self.region_kinds, region_notes = load_regions(layout["extent"])
        self.notes.extend(region_notes)
        ext_names = list(layout["extent"]["admin0"]) + list(layout["extent"]["admin1"])
        ext_names += [p["name"] for p in layout["extent"].get("admin1_parts", [])]
        self.extent = clean(shapely.union_all([self.regions[c] for c in ext_names]))
        rest = [k for k, v in specs.items() if v.get("rest")]
        if len(rest) != 1:
            raise ValueError("exactly one piece needs rest: true")
        self.main_name = rest[0]
        self.m0 = layout.get("metres_per_px") or main_scale(specs[rest[0]])
        remaining = self.extent
        self.reals = {}
        self.hows = {}
        for name, spec in specs.items():
            if spec["kind"] != "islet":
                continue
            area = self.masks[name][1].area * self.m0 ** 2
            geom, how = islet_geometry(spec, self.extent, self.regions, area, self.notes, name)
            self.reals[name] = clean(geom)
            self.hows[name] = how
            remaining = clean(remaining.difference(self.reals[name]))
        for name, spec in specs.items():
            if spec["kind"] != "tps":
                continue
            if spec.get("rest"):
                self.reals[name] = remaining
            else:
                self.reals[name] = clean(remaining.intersection(tps_region(spec, self.regions)))
                remaining = clean(remaining.difference(self.reals[name]))
                if spec.get("fill_holes"):
                    self.reals[name] = fill_holes(self.reals[name])
        return self

    @classmethod
    def load(cls, layout_path, smoothing=1e-3):
        with open(layout_path, "r", encoding="utf-8") as f:
            layout = json.load(f)
        self = cls.prepare(layout)
        self.smoothing = smoothing
        specs = layout["pieces"]
        for name, spec in specs.items():
            if spec["kind"] == "tps":
                self.pieces[name] = Piece(name, spec, self.reals[name], self.masks[name][0], self.masks[name][1], spec.get("smoothing", smoothing))
                self.tps_names.append(name)
        main = self.pieces[self.main_name]
        for name, spec in specs.items():
            if spec["kind"] == "islet":
                self.pieces[name] = Islet(name, self.reals[name], self.masks[name][0], self.masks[name][1], main.sim_rot,
                                          self.hows[name])
                self.islet_names.append(name)
        self.order = list(specs.keys())
        self.metres_per_px = layout.get("metres_per_px") or main.metres_per_px
        self.sketch_land = shapely.union_all([self.pieces[n].sketch_poly for n in self.order])
        return self

    def piece_of_real(self, e, n):
        e = np.asarray(e, dtype=np.float64)
        n = np.asarray(n, dtype=np.float64)
        idx = np.full(e.shape, -1, dtype=np.int64)
        for i, name in enumerate(self.order):
            inside = shapely.contains_xy(self.pieces[name].real_poly, e, n) & (idx < 0)
            idx[inside] = i
        return idx

    def forward_en(self, e, n):
        e = np.asarray(e, dtype=np.float64)
        n = np.asarray(n, dtype=np.float64)
        shape = e.shape
        e = e.ravel()
        n = n.ravel()
        idx = self.piece_of_real(e, n)
        x = np.full(e.shape, np.nan)
        z = np.full(e.shape, np.nan)
        for i, name in enumerate(self.order):
            m = idx == i
            if m.any():
                px, py = self.pieces[name].forward_px(e[m], n[m])
                x[m] = px * self.metres_per_px
                z[m] = py * self.metres_per_px
        return x.reshape(shape), z.reshape(shape)

    def forward_ll(self, lon, lat):
        e, n = puwg92_np(lat, lon)
        return self.forward_en(e, n)

    def forward_piece(self, name, e, n):
        px, py = self.pieces[name].forward_px(e, n)
        return px * self.metres_per_px, py * self.metres_per_px

    def inverse(self, x, z):
        x = np.asarray(x, dtype=np.float64)
        z = np.asarray(z, dtype=np.float64)
        shape = x.shape
        px = x.ravel() / self.metres_per_px
        py = z.ravel() / self.metres_per_px
        e = np.full(px.shape, np.nan)
        n = np.full(px.shape, np.nan)
        taken = np.zeros(px.shape, dtype=bool)
        for name in self.order:
            p = self.pieces[name]
            m = shapely.contains_xy(p.sketch_poly, px, py) & ~taken
            if m.any():
                e[m], n[m] = p.inverse_px(px[m], py[m])
                taken |= m
        return e.reshape(shape), n.reshape(shape)

    def jacobian_world(self, name, e, n, h=500.0):
        ax, az = self.forward_piece(name, e + h, n)
        bx, bz = self.forward_piece(name, e - h, n)
        cx, cz = self.forward_piece(name, e, n + h)
        dx, dz = self.forward_piece(name, e, n - h)
        a = (ax - bx) / (2 * h)
        c = -(az - bz) / (2 * h)
        b = (cx - dx) / (2 * h)
        d = -(cz - dz) / (2 * h)
        qe = (a + d) / 2
        qf = (a - d) / 2
        qg = (c + b) / 2
        qh = (c - b) / 2
        q = np.hypot(qe, qh)
        r = np.hypot(qf, qg)
        s1 = q + r
        s2 = q - r
        fold = s2 <= 0
        lin = np.sqrt(s1 * np.abs(s2))
        aniso = s1 / np.maximum(np.abs(s2), 1e-12)
        return lin, aniso, fold
