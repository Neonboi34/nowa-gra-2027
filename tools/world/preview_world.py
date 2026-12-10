import argparse
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "osm"))

import numpy as np
import shapely
import shapely.affinity
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage
from shapely.geometry.polygon import orient

import geo
import world_warp as ww

HERE = os.path.dirname(os.path.abspath(__file__))
SEA = (170, 200, 230)
GRID_STEP = 5000.0
ISLET_GRID_STEP = 2000.0
ACT_CORRIDOR = 20.0  # sketch px either side of a sketched act river where its real course is taken
ACT_END_R = 8.0      # sketch px around the sketched river ends, so channels reach their junctions
ACT_RIVER_W = 5.0    # sketch px width of an act-river water channel in overlay_land.png
JOINS = {"Bug": "Vistula", "San": "Vistula", "Vltava": "Elbe"}
JOIN_D = 10.0          # sketch px, max gap bridged between a tributary end and its main river
MOUTH_D = 12.0         # sketch px, a channel end this close to the coast (or outside land) is a river mouth
MOUTH_OVERSHOOT = 3.0  # sketch px, mouths are extended this far into the sea
TAPER_LEN = 14.0       # sketch px, channels narrow towards their source ends over this length
TAPER_MIN = 0.65       # relative half-width at a source end
COAST_CUT_D = 5.0      # sketch px, a channel is cut where its centre line first comes this close to the coast
                       # (seen from inland), so it does not leave a sliver of land along the shore
MIN_PART = 8.0         # sketch px, shorter pieces of an act river's real course are dropped
ISLET_ISLET_GAP = 4.0  # sketch px of water kept between two islets
CLIP_BUFFER = 0.5      # sketch px, warped land of a TPS piece is clipped to its own sketch piece plus this
CLIP_BUFFER_MAIN = 1.5
ACT_ZONE = 8.0
SEP_W = 3.5
ACT_SEP_W = 1.6
RIVER_DEV = 12.0
RIVER_BLEND = 8.0
RIVER_SMOOTH = 3.0
RIVER_JUNCTION = 4.0
RIVER_EXTEND_D = 26.0
RIVER_EXTEND = 10.0
RIVER_HALF = 1.9
RIVER_CORR = 9.0
JOIN_SNAP_D = 15.0
RIVER_END_FREE = 18.0
RIVER_VARY = 0.12
RIVER_WAVES = 3.0
SLIVER_FREE = 300.0
ISLAND_MAX = 3000
ISLAND_RING = 1.6
RIVER_ISLANDS = (
    ((405.5, 372.6), 3.0, 1.1, 38.0),
    ((406.0, 390.5), 3.2, 1.2, 0.0),
    ((392.5, 398.0), 3.0, 1.1, 78.0),
)
SLIVER_PART = 400.0
ACT_CLIP = 1.0
MAIN_CLIP_BOXES = ((385.0, -1000.0, 5000.0, 175.0), (420.0, -1000.0, 5000.0, 5000.0))
LAKE_SCALE = (0.9, 0.6)
LAKE_ROT = 25.0
ISLET_GAP = 2.5        # sketch px of water kept between an islet and the big pieces (e.g. the Rugia strait)
WARP_CLOSE = 0.6       # sketch px, water narrower than twice this (thinner than the coast stroke) is filled
MIN_WATER = 3.0        # sketch px2, smaller enclosed water left by that filling is filled too (it would be a dot)
FLARE_LEN = 8.0        # sketch px, estuary flare length at mouths
FLARE = 0.3            # relative extra half-width at a mouth
LAND_SS = 2            # supersampling of the land-map raster (raster px per render px)
SKETCH_SMOOTH = 0.7    # sketch px, gaussian smoothing of the pixel-traced sketch coast
WARP_SMOOTH = 0.35     # sketch px, gaussian smoothing of the warped coast
KEEP_BLEND = 3.0       # sketch px, half width of the soft band between sketch land and warped land
CHANNEL_SMOOTH = 0.25  # sketch px, gaussian smoothing of the channel edges
HALO_STRENGTH = 0.35   # darkening of the sea next to the coast
HALO_W = 2.0           # sketch px, decay length of that darkening
HALO_COLOR = (135, 170, 215)
CHANNEL_COLOR = (70, 120, 220)
COAST_W = 1.0          # sketch px (= 3 render px at scale 3), coast stroke width
COAST_COLOR = (15, 15, 15)
DASH_ALPHA_LAND = 0.4  # opacity of the dashed sketch rivers on overlay_land.png
FONT_PATH = "C:/Windows/Fonts/arial.ttf"


def get_font(size):
    try:
        return ImageFont.truetype(FONT_PATH, size)
    except Exception:
        return ImageFont.load_default(size=size)


def check_puwg():
    rng = np.random.default_rng(1)
    lon = rng.uniform(10, 27, 100)
    lat = rng.uniform(47, 55, 100)
    e, n = ww.puwg92_np(lat, lon)
    worst = 0.0
    for i in range(100):
        ge, gn = geo.puwg92(float(lat[i]), float(lon[i]))
        worst = max(worst, abs(ge - e[i]), abs(gn - n[i]))
    return worst


def warp_geometry(warp, geom, densify=2000.0):
    out = []
    g = shapely.segmentize(geom, densify)
    for name in warp.order:
        piece = warp.pieces[name]
        part = ww.polygonal(g.intersection(piece.real_poly))
        if part.is_empty:
            continue

        def fn(c, name=name):
            px, py = piece_px(warp, name, c[:, 0], c[:, 1])
            return np.stack([px, py], axis=1)

        out.append(ww.clean(shapely.transform(part, fn)))
    if not out:
        return ww.MultiPolygon()
    return ww.clean(shapely.union_all(out))


def piece_px(warp, name, e, n):
    return warp.pieces[name].forward_px(e, n)


def warp_lines(warp, geom):
    out = []
    for name in warp.order:
        piece = warp.pieces[name]
        part = geom.intersection(piece.real_poly)
        if part.is_empty:
            continue

        def fn(c, name=name):
            px, py = piece_px(warp, name, c[:, 0], c[:, 1])
            return np.stack([px, py], axis=1)

        out.append(shapely.transform(part, fn))
    return out


def iter_lines(geom):
    if geom.is_empty:
        return
    t = geom.geom_type
    if t == "LineString":
        yield list(geom.coords)
    elif t in ("MultiLineString", "GeometryCollection", "MultiPolygon"):
        for g in geom.geoms:
            yield from iter_lines(g)
    elif t == "Polygon":
        yield list(geom.exterior.coords)
        for r in geom.interiors:
            yield list(r.coords)


def iter_line_geoms(geom):
    for coords in iter_lines(geom):
        if len(coords) >= 2:
            yield shapely.LineString(coords)


def iter_polys(geom):
    if geom.is_empty:
        return
    t = geom.geom_type
    if t == "Polygon":
        yield geom
    elif t in ("MultiPolygon", "GeometryCollection"):
        for g in geom.geoms:
            yield from iter_polys(g)


def fill_geom(layer, geom, scale, color):
    d = ImageDraw.Draw(layer)
    for p in iter_polys(geom):
        d.polygon([(x * scale, y * scale) for x, y in p.exterior.coords], fill=color)
        for r in p.interiors:
            d.polygon([(x * scale, y * scale) for x, y in r.coords], fill=(0, 0, 0, 0))


def draw_lines(draw, geom, scale, fill, width):
    for coords in iter_lines(geom):
        pts = [(x * scale, y * scale) for x, y in coords]
        if len(pts) >= 2:
            draw.line(pts, fill=fill, width=width, joint="curve")


def draw_dashed(draw, coords, fill, width, dash=10.0, gap=6.0):
    on = True
    left = dash
    for (x0, y0), (x1, y1) in zip(coords[:-1], coords[1:]):
        seg = math.hypot(x1 - x0, y1 - y0)
        pos = 0.0
        while pos < seg:
            step = min(left, seg - pos)
            if on:
                a = pos / seg
                b = (pos + step) / seg
                draw.line([(x0 + (x1 - x0) * a, y0 + (y1 - y0) * a), (x0 + (x1 - x0) * b, y0 + (y1 - y0) * b)],
                          fill=fill, width=width)
            pos += step
            left -= step
            if left <= 1e-9:
                on = not on
                left = dash if on else gap


def base_canvas(warp, scale, fade=0.0):
    sk = warp.sketch
    w = sk["width"] * scale
    h = sk["height"] * scale
    path = os.path.join(ww.ROOT, warp.layout["sketch"])
    img = Image.open(path).convert("RGBA").resize((w, h), Image.LANCZOS)
    bg = Image.new("RGBA", (w, h), SEA + (255,))
    bg.alpha_composite(img)
    if fade > 0:
        white = Image.new("RGBA", (w, h), (255, 255, 255, int(255 * fade)))
        bg.alpha_composite(white)
    return bg


def text_halo(draw, xy, text, font, fill):
    draw.text(xy, text, font=font, fill=fill, stroke_width=2, stroke_fill=(255, 255, 255, 230))


def region_list(warp):
    return list(warp.regions.keys())


def stats_line(lin, aniso, fold, med_ref=None):
    if len(lin) == 0:
        return "n=0"
    ref = np.median(lin) if med_ref is None else med_ref
    p5, p50, p95 = np.percentile(lin, [5, 50, 95])
    return "n=%d scale(m/m) p5=%.3f med=%.3f p95=%.3f aniso p95=%.2f max=%.2f folds=%d" % (
        len(lin), p5, p50, p95, np.percentile(aniso, 95), aniso.max(), int(fold.sum()))


def compute_grid(warp):
    cells = {}
    for name in warp.order:
        piece = warp.pieces[name]
        step = ISLET_GRID_STEP if piece.kind == "islet" else GRID_STEP
        h = step / 2.0
        minx, miny, maxx, maxy = piece.real_poly.bounds
        gx = np.arange(math.floor(minx / step) * step, maxx + step, step) + h
        gy = np.arange(math.floor(miny / step) * step, maxy + step, step) + h
        xx, yy = np.meshgrid(gx, gy)
        xx = xx.ravel()
        yy = yy.ravel()
        inside = shapely.contains_xy(piece.real_poly, xx, yy)
        xx = xx[inside]
        yy = yy[inside]
        lin, aniso, fold = warp.jacobian_world(name, xx, yy)
        corners = []
        for dx, dy in ((-h, -h), (h, -h), (h, h), (-h, h)):
            px, py = piece.forward_px(xx + dx, yy + dy)
            corners.append(np.stack([px, py], axis=1))
        corners = np.stack(corners, axis=1)
        cells[name] = {"e": xx, "n": yy, "lin": lin, "aniso": aniso, "fold": fold, "corners": corners}
    return cells


def corner_order_check(piece):
    real_poly = orient(piece.real_main, 1.0)
    pts = [(c["real"][0], c["real"][1]) for c in piece.corners]
    real_pos = [real_poly.exterior.project(ww.Point(p)) for p in pts]
    sk = piece.sketch_main
    flipped = ww.Polygon([(x, -y) for x, y in sk.exterior.coords])
    sk_poly = orient(flipped, 1.0)
    px_pos = [sk_poly.exterior.project(ww.Point(c["px"][0], -c["px"][1])) for c in piece.corners]
    seq_r = list(np.argsort(real_pos))
    seq_p = list(np.argsort(px_pos))
    k = seq_r.index(0)
    seq_r = seq_r[k:] + seq_r[:k]
    k = seq_p.index(0)
    seq_p = seq_p[k:] + seq_p[:k]
    names = [c["name"] for c in piece.corners]
    return seq_r == seq_p, [names[i] for i in seq_r], [names[i] for i in seq_p]


def save_png(img, out_dir, name, log):
    path = os.path.join(out_dir, name)
    try:
        img.save(path)
    except OSError:
        stem, ext = os.path.splitext(name)
        alt = stem + "_new" + ext
        img.save(os.path.join(out_dir, alt))
        log("WARN %s locked, saved as %s" % (name, alt))


def smoothstep(x, e0, e1):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def drop_specks(geom, min_island=2.0, min_hole=1.0):
    """Drop polygons below min_island px2 and holes below min_hole px2. Returns (geom, islands, holes)."""
    polys = []
    n_isl = 0
    n_hole = 0
    for p in iter_polys(geom):
        if p.area < min_island:
            n_isl += 1
            continue
        holes = [r for r in p.interiors if shapely.Polygon(r).area >= min_hole]
        n_hole += len(p.interiors) - len(holes)
        polys.append(shapely.Polygon(p.exterior, holes))
    return shapely.MultiPolygon(polys), n_isl, n_hole


def rasterize(geom, W, H, R):
    img = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(img)
    for p in iter_polys(geom):
        d.polygon([(x * R, y * R) for x, y in p.exterior.coords], fill=255, outline=255)
        for r in p.interiors:
            d.polygon([(x * R, y * R) for x, y in r.coords], fill=0)
    return np.asarray(img) > 0


def sdf(mask):
    """Signed distance in raster px, negative inside."""
    din = ndimage.distance_transform_edt(mask).astype(np.float32)
    dout = ndimage.distance_transform_edt(~mask).astype(np.float32)
    return np.where(mask, -(din - 0.5), dout - 0.5).astype(np.float32)


def chaikin(pts, iters=2):
    pts = np.asarray(pts, dtype=float)
    for _ in range(iters):
        if len(pts) < 3:
            break
        q = 0.75 * pts[:-1] + 0.25 * pts[1:]
        r = 0.25 * pts[:-1] + 0.75 * pts[1:]
        new = np.empty((2 * len(q), 2))
        new[0::2] = q
        new[1::2] = r
        pts = np.vstack([pts[:1], new, pts[-1:]])
    return pts


def channel_polygon(parts_by_river, land_pre, log):
    """parts_by_river: {river: [smoothed coordinate arrays]}. Joins tributaries, classifies and extends
    the line ends, and returns the union of variable-width capsules."""
    ext_lines = shapely.union_all([shapely.LineString(p.exterior.coords) for p in iter_polys(land_pre)])
    data = {rn: [{"pts": pts, "cls": [None, None]} for pts in parts] for rn, parts in parts_by_river.items()}
    for trib, main in JOINS.items():
        if trib not in data or main not in data:
            continue
        main_line = shapely.union_all([shapely.LineString(e["pts"]) for e in data[main]])
        best = None
        for i, e in enumerate(data[trib]):
            for k, idx in ((0, 0), (1, -1)):
                dd = main_line.distance(shapely.Point(e["pts"][idx]))
                if best is None or dd < best[0]:
                    best = (dd, i, k)
        if best is not None and best[0] <= JOIN_D:
            _, i, k = best
            e = data[trib][i]
            q = main_line.interpolate(main_line.project(shapely.Point(e["pts"][0 if k == 0 else -1])))
            qp = np.array([[q.x, q.y]])
            e["pts"] = np.vstack([qp, e["pts"]]) if k == 0 else np.vstack([e["pts"], qp])
            e["cls"][k] = "junction"
    capsules = []
    for rn, entries in data.items():
        for e in entries:
            # Seen from the inland end (a junction or an end far from the coast), the channel ends where
            # the real course first reaches the coast: the rest would run along the shore.
            pts = np.asarray(shapely.segmentize(shapely.LineString(e["pts"]), 1.0).coords)
            near = (shapely.distance(ext_lines, shapely.points(pts)) <= COAST_CUT_D) | \
                ~shapely.contains_xy(land_pre, pts[:, 0], pts[:, 1])
            starts = []
            for k in (0, 1):
                idx = 0 if k == 0 else -1
                if e["cls"][k] == "junction":
                    starts.insert(0, k)
                elif not near[idx] and ext_lines.distance(shapely.Point(pts[idx])) > MOUTH_D:
                    starts.append(k)
            if starts:
                k = starts[0]
                order = np.arange(len(pts)) if k == 0 else np.arange(len(pts))[::-1]
                hit = np.nonzero(near[order])[0]
                if len(hit):
                    i = order[hit[0]]
                    cut = pts[:i + 1] if k == 0 else pts[i:]
                    if len(cut) >= 2:
                        e["pts"] = cut
            for k in (0, 1):
                if e["cls"][k] is not None:
                    continue
                pts = e["pts"]
                end = pts[0] if k == 0 else pts[-1]
                prev = pts[1] if k == 0 else pts[-2]
                pt = shapely.Point(end)
                if not land_pre.contains(pt):
                    e["cls"][k] = "mouth"
                    continue
                dd = ext_lines.distance(pt)
                if dd > MOUTH_D:
                    e["cls"][k] = "source"
                    continue
                q = ext_lines.interpolate(ext_lines.project(pt))
                v = np.array([q.x - end[0], q.y - end[1]])
                if np.hypot(*v) < 1e-6:
                    v = end - prev
                v = v / max(np.hypot(*v), 1e-9)
                new = np.array([[q.x + v[0] * MOUTH_OVERSHOOT, q.y + v[1] * MOUTH_OVERSHOOT]])
                e["pts"] = np.vstack([new, pts]) if k == 0 else np.vstack([pts, new])
                e["cls"][k] = "mouth"
        for e in entries:
            line = shapely.segmentize(shapely.LineString(e["pts"]), 1.0)
            c = np.asarray(line.coords)
            s = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(c, axis=0).T))])
            r = np.full(len(c), ACT_RIVER_W / 2.0)
            for k, d_end in ((0, s), (1, s[-1] - s)):
                cl = e["cls"][k]
                if cl == "source":
                    r = r * (TAPER_MIN + (1 - TAPER_MIN) * smoothstep(d_end, 0.0, TAPER_LEN))
                elif cl == "mouth":
                    r = r * (1 + FLARE * (1 - smoothstep(d_end, 0.0, FLARE_LEN)))
            b = shapely.buffer(shapely.points(c), r)
            capsules.extend(shapely.convex_hull(shapely.union(b[:-1], b[1:])))
        log("  %-7s parts %d, ends: %s" % (rn, len(entries), ", ".join(c for e in entries for c in e["cls"])))
    return ww.clean(shapely.union_all(capsules)) if capsules else shapely.MultiPolygon()


def scale_alpha(img, factor):
    arr = np.asarray(img).copy()
    arr[..., 3] = np.clip(arr[..., 3].astype(np.float32) * factor, 0, 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


def piece_label_map(warp):
    groups = {}
    for name in warp.order:
        if name != warp.main_name:
            groups[name] = warp.pieces[name].sketch_mask
    for k, (m, _) in main_act_pieces(warp).items():
        groups[warp.main_name + "_" + k] = m
    names = list(groups)
    lab = np.zeros(warp.sketch["blobs"].shape, dtype=np.int32)
    for i, nme in enumerate(names):
        lab[groups[nme] & (lab == 0)] = i + 1
    return lab, names


def find_slivers(warp, cov, scale, keep=()):
    lab, names = piece_label_map(warp)
    lab = ndimage.maximum_filter(lab, size=5)
    up = np.repeat(np.repeat(lab, scale, axis=0), scale, axis=1)
    h = min(up.shape[0], cov.shape[0])
    w = min(up.shape[1], cov.shape[1])
    rl, n = ndimage.label(cov[:h, :w] > 0.04)
    if not n:
        return []
    keep_u = shapely.union_all([k.buffer(1.0) for k in keep]) if len(keep) else None
    sizes = np.bincount(rl.ravel(), minlength=n + 1)
    objs = ndimage.find_objects(rl)
    owner = {}
    for i in range(1, n + 1):
        sl = objs[i - 1]
        sub = (rl[sl] == i)
        ids = up[sl][sub]
        ids = ids[ids > 0]
        owner[i] = int(np.bincount(ids).argmax()) if len(ids) else 0
    best = {}
    for i in range(1, n + 1):
        o = owner[i]
        if o and sizes[i] > best.get(o, 0):
            best[o] = sizes[i]
    out = []
    px2 = float(scale * scale)
    for i in range(1, n + 1):
        o = owner[i]
        area = sizes[i] / px2
        sliver = (o == 0 and area < SLIVER_FREE) or (o != 0 and sizes[i] < best[o] and area < SLIVER_PART)
        if sliver and keep_u is not None:
            sl0 = objs[i - 1]
            cxy = shapely.Point((sl0[1].start + sl0[1].stop) / 2.0 / scale, (sl0[0].start + sl0[0].stop) / 2.0 / scale)
            if keep_u.contains(cxy):
                sliver = False
        if sliver:
            sl = objs[i - 1]
            out.append(shapely.box(sl[1].start / scale - 0.5, sl[0].start / scale - 0.5,
                                   sl[1].stop / scale + 0.5, sl[0].stop / scale + 0.5))
    return out


def river_corridor(warp):
    if not hasattr(warp, "corridor_cache"):
        body = shapely.union_all([shapely.LineString(v).buffer(RIVER_CORR) for v in warp.layout["rivers_px"].values()])
        ends = shapely.union_all([shapely.Point(v[i]).buffer(RIVER_END_FREE) for v in warp.layout["rivers_px"].values()
                                  for i in (0, -1)])
        warp.corridor_cache = body.difference(ends)
    return warp.corridor_cache


def river_channels(warp, parts_by_river, land_pre, log):
    rivers = warp.layout["rivers_px"]
    ext_lines = shapely.union_all([shapely.LineString(p.exterior.coords) for p in iter_polys(land_pre)])
    paths = {}
    for rname, pts_px in rivers.items():
        seg = np.asarray(shapely.segmentize(shapely.LineString(pts_px), 1.0).coords)
        tgt = seg.copy()
        hit = 0
        if rname in parts_by_river:
            real = shapely.union_all([shapely.LineString(c) for c in parts_by_river[rname]])
            for i, q in enumerate(seg):
                pt = shapely.Point(q)
                if real.distance(pt) <= RIVER_DEV:
                    n = real.interpolate(real.project(pt))
                    tgt[i] = (n.x, n.y)
                    hit += 1
        d = ndimage.gaussian_filter1d(tgt - seg, RIVER_BLEND, axis=0, mode="nearest")
        path = ndimage.gaussian_filter1d(seg + d, RIVER_SMOOTH, axis=0, mode="nearest")
        paths[rname] = path
        log("act river %-7s one channel, %d of %d samples follow the real course" % (rname, hit, len(seg)))
    others = {rn: shapely.LineString(pa) for rn, pa in paths.items()}
    for rname, path in paths.items():
        main = JOINS.get(rname)
        for idx in (0, -1):
            q = shapely.Point(path[idx])
            if main in others:
                o = others[main]
                n = o.interpolate(o.project(q))
                if o.distance(q) < JOIN_SNAP_D:
                    path[idx] = (n.x, n.y)
                    continue
            near = [(o.distance(q), on) for on, o in others.items() if on != rname]
            if near and min(near)[0] < RIVER_JUNCTION * 2.0:
                o = others[min(near)[1]]
                n = o.interpolate(o.project(q))
                path[idx] = (n.x, n.y)
        others[rname] = shapely.LineString(path)
    parts = []
    for rname, path in paths.items():
        pts = path
        for end, idx in ((0, 0), (1, -1)):
            q = shapely.Point(pts[idx])
            at_junction = any(other.distance(q) < RIVER_JUNCTION for on, other in others.items() if on != rname)
            if at_junction or ext_lines.distance(q) > RIVER_EXTEND_D:
                continue
            nb = pts[1] if end == 0 else pts[-2]
            v = pts[idx] - nb
            v = v / max(np.hypot(*v), 1e-9)
            ext = pts[idx] + v * RIVER_EXTEND
            pts = np.vstack([ext, pts]) if end == 0 else np.vstack([pts, ext])
        t = np.linspace(0.0, 1.0, len(pts))
        w = RIVER_HALF * (1.0 + RIVER_VARY * np.sin(2 * np.pi * (t * RIVER_WAVES + hash(rname) % 7 / 7.0)))
        for k in range(len(pts) - 1):
            parts.append(shapely.LineString(pts[k:k + 2]).buffer(float(w[k]), cap_style="round", quad_segs=6))
    return ww.clean(shapely.union_all(parts))


def render_land_map(warp, warped_all, layers, out_dir, scale, log, extra_water=()):
    sk = warp.sketch
    M = warp.metres_per_px
    ext_geom = warp.extent

    warped_c, a, b = drop_specks(warped_all)
    log("land map specks: warped land dropped %d islands, %d holes" % (a, b))
    # Sketch land with ISLET_GAP of water kept between the islets and the big pieces: a strait drawn
    # thinner than that (Rugia) would otherwise disappear under the coast stroke.
    tps_sk = shapely.union_all([warp.pieces[n].sketch_poly for n in warp.tps_names])
    isl_polys = {n: warp.pieces[n].sketch_poly for n in warp.islet_names}
    isl_parts = []
    for n, g in isl_polys.items():
        if n == "brest":
            tip = shapely.box(471, 299, 503, 318)
            rounded = g.buffer(-2.2).buffer(2.2)
            g = g.difference(tip).union(rounded.intersection(tip))
        others = [o for k, o in isl_polys.items() if k != n]
        if others:
            g = g.difference(shapely.union_all(others).buffer(ISLET_ISLET_GAP / 2.0))
        isl_parts.append(g)
    isl_sk = shapely.union_all(isl_parts)
    sketch_c, a, b = drop_specks(shapely.union_all([tps_sk, isl_sk.difference(tps_sk.buffer(ISLET_GAP))]))
    log("land map specks: sketch land dropped %d islands, %d holes" % (a, b))

    # Keep the sketch as drawn in the tear between the TPS pieces (the river cutting Pomerania off)
    # and on the islet cities: there the warped land is replaced by sketch land.
    keep_d = 15.0
    tps_buf = [warp.pieces[n].sketch_poly.buffer(keep_d) for n in warp.tps_names]
    pairs = warp.layout.get("keep_tps_pairs")
    keep = []
    for i, na in enumerate(warp.tps_names):
        for j in range(i + 1, len(warp.tps_names)):
            nb = warp.tps_names[j]
            if pairs is None or [na, nb] in pairs or [nb, na] in pairs:
                keep.append(tps_buf[i].intersection(tps_buf[j]))
    keep += [warp.pieces[n].sketch_poly.buffer(keep_d) for n in warp.islet_names]
    keep = ww.clean(shapely.union_all(keep))
    river_banks = shapely.union_all([
        shapely.LineString([(144, 259), (153, 270)]).buffer(3.5),
        shapely.LineString([(160, 280), (171, 292)]).buffer(4.5),
        shapely.LineString([(64, 293), (87, 296), (99, 305), (101, 314), (113, 320),
                            (117, 328), (119, 337), (125, 345), (124, 357),
                            (130, 359), (140, 361), (143, 368)]).buffer(7.5),
    ])
    keep = keep.difference(river_banks)
    warped_c = ww.clean(warped_c.union(river_banks))
    land_pre = ww.clean(shapely.union_all([warped_c.difference(keep), sketch_c.intersection(keep)]))
    land_pre, a, b = drop_specks(land_pre)
    log("land map specks: merged land dropped %d islands, %d holes" % (a, b))

    # Act-separating rivers (layout rivers_px) cut as water channels, along the real (warped)
    # river course near each sketched river, cut to the sketched stretch.
    feats = {}
    for lname in ("ne_10m_rivers_lake_centerlines", "ne_10m_rivers_europe"):
        got = {}
        for d, g in ww.read_features(lname, ["name"], keep=lambda d: d["name"] in warp.layout["rivers_px"]):
            got.setdefault(d["name"], []).append(g)
        for rn, gs in got.items():
            feats.setdefault(rn, gs)  # the centerlines layer wins, europe only fills in what it lacks
    parts_by_river = {}
    for rname, pts_px in warp.layout["rivers_px"].items():
        if rname not in feats:
            log("act river %s: not in Natural Earth, skipped" % rname)
            continue
        real = ww.project_geom(shapely.union_all(feats[rname]))
        wl = shapely.union_all(warp_lines(warp, real.intersection(ext_geom)))
        sk_line = shapely.LineString(pts_px)
        corridor = shapely.union_all([sk_line.buffer(ACT_CORRIDOR, cap_style="flat"),
                                      shapely.Point(pts_px[0]).buffer(ACT_END_R),
                                      shapely.Point(pts_px[-1]).buffer(ACT_END_R)])
        part = wl.intersection(corridor)
        parts = [g for g in shapely.get_parts(shapely.line_merge(shapely.union_all(list(iter_line_geoms(part)))))
                 if g.length >= 3.0]
        if parts:
            # merge again without the dropped stubs (they leave 3-way nodes that split the course)
            parts = [g for g in shapely.get_parts(shapely.line_merge(shapely.union_all(parts)))
                     if g.length >= MIN_PART]
        if not parts:
            log("act river %s: real course not found near the sketch line, skipped" % rname)
            continue
        ch = shapely.union_all(parts)
        dev = max(sk_line.distance(shapely.Point(c)) for g in parts for c in g.coords)
        log("act river %-7s real course %.0f km in channel (sketch line %.0f km), max %.1f px from sketch line, %d parts" % (
            rname, ch.length * M / 1000.0, sk_line.length * M / 1000.0, dev, len(parts)))
        parts_by_river[rname] = [chaikin(shapely.simplify(g, 0.4).coords, 2) for g in parts]
    channel_poly = river_channels(warp, parts_by_river, land_pre, log)
    isl = []
    for (cx, cy), rx, ry, ang in RIVER_ISLANDS:
        e = shapely.affinity.scale(shapely.Point(cx, cy).buffer(1.0, quad_segs=16), rx, ry)
        e = shapely.affinity.rotate(e, ang, origin=(cx, cy))
        isl.append(e.buffer(0.35).buffer(-0.35))
    warp.river_islands = isl
    channel_poly = ww.clean(shapely.union_all([channel_poly] + [e.buffer(ISLAND_RING) for e in isl]))
    if extra_water:
        channel_poly = ww.clean(channel_poly.union(shapely.union_all(extra_water).difference(river_banks)))

    def lerp_into(col, target, a):
        col += (np.array(target, dtype=np.float32) - col) * a[..., None]

    def raster(ss):
        R = scale * ss
        W, H = sk["width"] * R, sk["height"] * R
        F_sk = ndimage.gaussian_filter(sdf(rasterize(sketch_c, W, H, R)), SKETCH_SMOOTH * R)
        F_wp = ndimage.gaussian_filter(sdf(rasterize(warped_c, W, H, R)), WARP_SMOOTH * R)
        # closing: fill water thinner than the coast stroke (bodden, narrow straits), it would only blot the coast
        dil = F_wp < WARP_CLOSE * R
        del F_wp
        lab, _ = ndimage.label(~dil)
        small = np.bincount(lab.ravel()) < MIN_WATER * R * R
        small[0] = False
        dil |= small[lab]
        del lab, small
        F_wp = ndimage.gaussian_filter(sdf(dil) + np.float32(WARP_CLOSE * R), 0.25 * R)
        del dil
        K = sdf(rasterize(keep, W, H, R))
        w = smoothstep(K, KEEP_BLEND * R, -KEEP_BLEND * R).astype(np.float32)
        del K
        F = w * F_sk + (1.0 - w) * F_wp
        del w, F_sk, F_wp
        C = ndimage.gaussian_filter(sdf(rasterize(channel_poly, W, H, R)), CHANNEL_SMOOTH * R)
        L = np.maximum(F, -C)
        Ii = ndimage.gaussian_filter(sdf(rasterize(shapely.union_all(warp.river_islands), W, H, R)), 0.2 * R)
        L = np.minimum(L, Ii)
        del Ii
        Cw = np.maximum(F, C)
        del C
        halo = HALO_STRENGTH * np.exp(-np.maximum(L, 0.0) / (HALO_W * R))
        col = np.empty((H, W, 3), dtype=np.float32)
        col[:] = np.array(SEA, dtype=np.float32)
        lerp_into(col, HALO_COLOR, halo)
        del halo
        t = smoothstep(F, 0.0, -4.0 * R).astype(np.float32)
        a = np.clip(0.5 - Cw, 0.0, 1.0) * t
        lerp_into(col, CHANNEL_COLOR, a)
        del t, a, Cw, F
        cov = np.clip(0.5 - L, 0.0, 1.0).astype(np.float32)
        lerp_into(col, (255, 255, 255), cov)
        hw = COAST_W * R / 2.0
        a = np.clip(hw + 0.5 - np.abs(L), 0.0, 1.0)
        lerp_into(col, COAST_COLOR, a)
        del a, L
        img = Image.fromarray(np.clip(col + 0.5, 0, 255).astype(np.uint8), "RGB").reduce(ss).convert("RGBA")
        del col
        cov_img = Image.fromarray((cov * 255 + 0.5).astype(np.uint8), "L").reduce(ss)
        return img, np.asarray(cov_img, dtype=np.float32) / 255.0

    for _ in range(4):
        cov0 = raster(1)[1]
        cut = find_slivers(warp, cov0, scale, warp.river_islands)
        if not cut:
            break
        log("land map slivers removed: %d" % len(cut))
        channel_poly = ww.clean(shapely.union_all([channel_poly] + cut))

    for attempt in range(5):
        try:
            land_img, cov_r = raster(LAND_SS)
        except MemoryError:
            log("WARN land map: out of memory with supersampling %d, rendered without it" % LAND_SS)
            land_img, cov_r = raster(1)
        cut = find_slivers(warp, cov_r, scale, warp.river_islands)
        if not cut or attempt == 4:
            break
        log("land map slivers removed after final render: %d" % len(cut))
        channel_poly = ww.clean(shapely.union_all([channel_poly] + cut))
    assert land_img.size == layers["labels"].size, (land_img.size, layers["labels"].size)

    hb = layers["hydro"].copy()
    hb.alpha_composite(layers["borders_land"])
    land_img.alpha_composite(scale_alpha(hb, cov_r))
    dash = layers["dash"].copy()
    fill_geom(dash, river_banks, scale, (0, 0, 0, 0))
    land_img.alpha_composite(scale_alpha(dash, DASH_ALPHA_LAND))
    land_img.alpha_composite(layers["labels"])
    save_png(land_img.convert("RGB"), out_dir, "overlay_land.png", log)
    return cov_r


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--smoothing", type=float, default=1e-3)
    ap.add_argument("--out", default=os.path.join(HERE, "cache", "preview"))
    ap.add_argument("--scale", type=int, default=3)
    args = ap.parse_args()
    t0 = time.time()
    os.makedirs(args.out, exist_ok=True)
    lines = []

    def log(s=""):
        lines.append(s)

    warp = ww.WorldWarp.load(os.path.join(HERE, "world_layout.json"), args.smoothing)
    M = warp.metres_per_px
    sk = warp.sketch
    scale = args.scale

    log("World warp v0 report, smoothing %g" % args.smoothing)
    log("")
    log("PUWG92 vectorised vs geo.puwg92, 100 random points: max difference %.6f mm" % (check_puwg() * 1000.0))
    log("")
    log("== Similarity per piece (TPS pieces) ==")
    for name in warp.tps_names:
        p = warp.pieces[name]
        log("%s: scale %.1f m/px, rotation %.2f deg, RMS %.2f px, correspondences %d (corners %d, anchors %d)" % (
            name, p.metres_per_px, p.rotation_deg, p.sim_rms, len(p.src), len(p.corners), len(p.anchors)))
    log("")
    log("== Islets (similarity only, rotation of the main piece) ==")
    log("M0 (main anchors only, used for disk/capsule sizing) = %.1f m/px" % warp.m0)
    for name in warp.islet_names:
        p = warp.pieces[name]
        log("%-10s %-30s scale %7.1f m/px (x%.3f of M0), rotation %.2f deg, real area %6.0f km2, sketch area %5.0f px2 "
            "= %6.0f km2 at M, overlap IoU %.2f" % (
                name, p.how, p.metres_per_px, p.metres_per_px / warp.m0, p.rotation_deg, p.real_area / 1e6,
                p.sketch_area, p.sketch_area * (warp.metres_per_px / 1000.0) ** 2, p.iou))
    log("")
    log("== Extent notes ==")
    for note in warp.notes:
        log(note)
    log("")
    bx0, by0, bx1, by1 = warp.sketch_land.bounds
    log("M (%s) = %.2f m/px = %.3f km/px" % (warp.main_name, M, M / 1000.0))
    log("World size: %.0f x %.0f km (sketch land bbox %.0f x %.0f px)" % (
        (bx1 - bx0) * M / 1000.0, (by1 - by0) * M / 1000.0, bx1 - bx0, by1 - by0))
    log("Canvas size: %.0f x %.0f km" % (sk["width"] * M / 1000.0, sk["height"] * M / 1000.0))
    log("")

    log("== Corner snapping ==")
    for name in warp.tps_names:
        p = warp.pieces[name]
        log("[%s]" % name)
        for c in p.corners:
            warn = ""
            if c["real_dist"] > 25000:
                warn += " WARN real>25km"
            if c["px_dist"] > 6:
                warn += " WARN px>6"
            log("  %-26s real %7.2f km  px %5.2f%s" % (c["name"] or "(auto)", c["real_dist"] / 1000.0, c["px_dist"], warn))
    log("")

    log("== Corner order (both rings counter-clockwise, north-up) ==")
    for name in warp.tps_names:
        ok, sr, sp = corner_order_check(warp.pieces[name])
        if ok:
            log("[%s] OK: %s" % (name, " > ".join(sr)))
        else:
            log("[%s] MISMATCH" % name)
            log("  real  : %s" % " > ".join(sr))
            log("  sketch: %s" % " > ".join(sp))
    log("")

    log("== Anchor sanity ==")
    anchor_res = {}
    anchor_warp = {}
    problems = 0
    for name in warp.tps_names:
        p = warp.pieces[name]
        res = []
        for a in p.anchors:
            e, n = a["en"]
            pt = ww.Point(e, n)
            if not p.real_poly.contains(pt):
                d = p.real_poly.distance(pt)
                if d > 2000:
                    problems += 1
                    log("  [%s] %s: real point is %.1f km outside the real piece polygon" % (name, a["name"], d / 1000.0))
            x, y = a["px"]
            ix = min(max(int(x), 0), sk["width"] - 1)
            iy = min(max(int(y), 0), sk["height"] - 1)
            if sk["lakes"][iy, ix]:
                problems += 1
                log("  [%s] %s: px %s lies in a sketch lake" % (name, a["name"], a["px"]))
            elif sk["sea"][iy, ix]:
                problems += 1
                log("  [%s] %s: px %s lies in the sketch sea" % (name, a["name"], a["px"]))
            elif not p.sketch_mask[iy, ix]:
                problems += 1
                log("  [%s] %s: px %s is not in this piece's sketch land" % (name, a["name"], a["px"]))
            fx, fy = p.forward_px(np.array([e]), np.array([n]))
            anchor_warp[(name, a["name"])] = (float(fx[0]), float(fy[0]))
            res.append(math.hypot(fx[0] - x, fy[0] - y))
        anchor_res[name] = np.array(res)
    if problems == 0:
        log("  no anchor problems")
    log("")

    log("== Anchor residuals after fit (px) ==")
    for name in warp.tps_names:
        p = warp.pieces[name]
        r = anchor_res[name]
        if len(r) == 0:
            log("[%s] no anchors" % name)
            continue
        order = np.argsort(-r)
        log("[%s] median %.2f px, mean %.2f px, max %.2f px" % (name, np.median(r), r.mean(), r.max()))
        for i in order[:10]:
            log("  %-22s %6.2f px" % (p.anchors[i]["name"], r[i]))
    allr = np.concatenate([anchor_res[n] for n in warp.tps_names])
    log("all anchors: median %.2f px, p95 %.2f px" % (np.median(allr), np.percentile(allr, 95)))
    log("")

    cells = compute_grid(warp)

    log("== Distortion (5 km grid, 2 km on islets, scale = sqrt(s1*s2) world m per real m, aniso = s1/s2) ==")
    for name in warp.order:
        c = cells[name]
        log("piece %-10s %s" % (name, stats_line(c["lin"], c["aniso"], c["fold"])))
    all_e = np.concatenate([cells[n]["e"] for n in warp.order])
    all_n = np.concatenate([cells[n]["n"] for n in warp.order])
    all_lin = np.concatenate([cells[n]["lin"] for n in warp.order])
    all_an = np.concatenate([cells[n]["aniso"] for n in warp.order])
    all_fold = np.concatenate([cells[n]["fold"] for n in warp.order])
    log("")
    log("-- per region --")
    for rname in region_list(warp):
        poly = warp.regions[rname]
        m = shapely.contains_xy(poly, all_e, all_n)
        log("%-28s %s" % (rname, stats_line(all_lin[m], all_an[m], all_fold[m])))
    log("")

    log("== Coverage (world km2) ==")
    km2 = M * M / 1e6
    sketch_land = warp.sketch_land
    warped_pieces = {}
    for name in warp.order:
        warped_pieces[name] = warp_geometry(warp, warp.pieces[name].real_poly)
    warped_all = ww.clean(shapely.union_all(list(warped_pieces.values())))
    uncovered = ww.clean(sketch_land.difference(warped_all))
    lost = ww.clean(warped_all.difference(sketch_land))
    log("sketch land total: %.0f km2" % (sketch_land.area * km2))
    log("warped real land total: %.0f km2" % (warped_all.area * km2))
    log("uncovered sketch land: %.0f km2 (%.1f%% of sketch land)" % (
        uncovered.area * km2, 100.0 * uncovered.area / sketch_land.area))
    log("lost real land (into sea/strait/lakes): %.0f km2 (%.1f%% of warped land)" % (
        lost.area * km2, 100.0 * lost.area / warped_all.area))
    log("-- lost per region --")
    warped_regions = {}
    for rname in region_list(warp):
        wg = warp_geometry(warp, warp.regions[rname])
        warped_regions[rname] = wg
        lg = ww.clean(wg.difference(sketch_land))
        log("%-28s warped %9.0f km2  lost %8.0f km2 (%5.1f%%)" % (
            rname, wg.area * km2, lg.area * km2, 100.0 * lg.area / max(wg.area, 1e-9)))
    log("")

    log("== Inverse round trip (random points in sketch pieces) ==")
    rng = np.random.default_rng(7)
    pts = []
    spans = []
    for name in warp.order:
        poly = warp.pieces[name].sketch_poly
        minx, miny, maxx, maxy = poly.bounds
        k = 200 if warp.pieces[name].kind == "islet" else 1000
        got = []
        while len(got) < k:
            cx = rng.uniform(minx, maxx, 4000)
            cy = rng.uniform(miny, maxy, 4000)
            ins = shapely.contains_xy(poly, cx, cy)
            got.extend(zip(cx[ins], cy[ins]))
        spans.append((name, len(pts), len(pts) + k))
        pts.extend(got[:k])
    pts = np.array(pts)
    X = pts[:, 0] * M
    Z = pts[:, 1] * M
    ie, in_ = warp.inverse(X, Z)
    err = np.full(len(pts), np.nan)
    for name, a, b in spans:
        fx, fz = warp.forward_piece(name, ie[a:b], in_[a:b])
        err[a:b] = np.hypot(fx - X[a:b], fz - Z[a:b]) / M
    log("%d points: median %.5f px, max %.5f px, NaN %d" % (
        len(pts), np.nanmedian(err), np.nanmax(err), int(np.isnan(err).sum())))
    for name, a, b in spans:
        log("  %-10s median %.5f px, max %.5f px" % (name, np.nanmedian(err[a:b]), np.nanmax(err[a:b])))
    log("")

    render_pieces = []
    extra_water = []
    lake_pieces = warp.layout.get("lake_pieces", [])
    for name in warp.order:
        g = warped_pieces[name]
        piece = warp.pieces[name]
        if piece.kind == "tps" and name != "island":
            if name in lake_pieces:
                near = warp.pieces[lake_pieces[name]].sketch_poly.centroid
                holes = [shapely.Polygon(r) for poly in ww.polygonal(g).geoms for r in poly.interiors]
                holes = [h for h in holes if h.area >= 4.0]
                if holes:
                    hole = min(holes, key=lambda h: h.centroid.distance(near))
                    c = hole.centroid
                    t = shapely.affinity.rotate(hole, -LAKE_ROT, origin=c)
                    t = shapely.affinity.scale(t, LAKE_SCALE[0], LAKE_SCALE[1], origin=c)
                    t = shapely.affinity.rotate(t, LAKE_ROT, origin=c)
                    lobes = [t]
                    for ang, dist, rad in ((20, 1.0, 0.55), (115, 0.9, 0.45), (200, 1.05, 0.5), (290, 0.85, 0.4), (350, 1.1, 0.3)):
                        r0 = math.sqrt(t.area / math.pi)
                        ox = c.x + math.cos(math.radians(ang)) * dist * r0
                        oy = c.y + math.sin(math.radians(ang)) * dist * r0 * 0.7
                        lobes.append(shapely.Point(ox, oy).buffer(rad * r0, quad_segs=8))
                    t = shapely.union_all(lobes).buffer(-0.5).buffer(0.5)
                    extra_water.append(t.buffer(0.5).buffer(-0.5))
                g = ww.clean(shapely.union_all([shapely.Polygon(p.exterior) for p in ww.polygonal(g).geoms]))
            if name == warp.main_name:
                acts = [v[1] for v in main_act_pieces(warp).values()]
                zone = shapely.union_all([acts[i].buffer(ACT_ZONE).intersection(acts[j].buffer(ACT_ZONE))
                                          for i in range(len(acts)) for j in range(i + 1, len(acts))])
                zone = zone.difference(river_corridor(warp))
                inside = shapely.union_all([a.buffer(ACT_CLIP) for a in acts])
                g = ww.clean(shapely.union_all([g.difference(zone), g.intersection(zone).intersection(inside)]))
                east = shapely.union_all([shapely.box(*b) for b in MAIN_CLIP_BOXES])
                g = ww.clean(shapely.union_all([g.difference(east),
                                                g.intersection(east).intersection(
                                                    piece.sketch_poly.buffer(CLIP_BUFFER_MAIN))]))
            else:
                keep_over = warp.layout.get("overflow_keep", {}).get(name)
                g = piece.sketch_poly
                if keep_over:
                    a = [x for x in piece.anchors if x["name"] == keep_over["anchor"]][0]
                    fx, fy = piece.forward_px(np.array([a["en"][0]]), np.array([a["en"][1]]))
                    disk = shapely.Point(float(fx[0]), float(fy[0])).buffer(keep_over["radius"], quad_segs=32)
                    g = ww.clean(shapely.union_all([g, warped_pieces[name].intersection(disk)]))
        render_pieces.append(g)
    warped_render = ww.clean(shapely.union_all(render_pieces))
    act_polys = {k: v[1] for k, v in main_act_pieces(warp).items()}
    ak = list(act_polys)
    for i, ka in enumerate(ak):
        for kb in ak[i + 1:]:
            if act_polys[ka].distance(act_polys[kb]) < 6.0:
                z = act_polys[ka].buffer(ACT_SEP_W).intersection(act_polys[kb].buffer(ACT_SEP_W))
                z = z.difference(river_corridor(warp))
                if not z.is_empty:
                    extra_water.append(z.buffer(0.4))
    sep = [n for n in warp.layout.get("separate_pieces", []) if n in warp.pieces]
    sep_polys = {n: warp.pieces[n].sketch_poly for n in sep}
    others = [n for n in warp.order if n not in sep and warp.pieces[n].kind == "tps" and n != "island"]
    for i, na in enumerate(sep):
        for nb in sep[i + 1:] + others:
            ga = sep_polys[na]
            gb = sep_polys.get(nb, warp.pieces[nb].sketch_poly)
            if ga.distance(gb) < 6.0:
                z = ga.buffer(SEP_W).intersection(gb.buffer(SEP_W))
                if not z.is_empty:
                    extra_water.append(z.buffer(0.6))
    log("== Rendering ==")
    overlay = base_canvas(warp, scale)
    layer = Image.new("RGBA", overlay.size, (0, 0, 0, 0))
    fill_geom(layer, uncovered, scale, (230, 30, 30, 120))
    overlay.alpha_composite(layer)
    layer = Image.new("RGBA", overlay.size, (0, 0, 0, 0))
    fill_geom(layer, lost, scale, (255, 140, 0, 130))
    overlay.alpha_composite(layer)
    # Decorations go on transparent layers so they can be put on both the sketch overlay and
    # overlay_land.png (land = warped real land: orange "lost" added, red "uncovered" removed).
    sketch_overlay = overlay

    def new_layer():
        return Image.new("RGBA", sketch_overlay.size, (0, 0, 0, 0))

    hydro = new_layer()
    borders_full = new_layer()
    borders_land = new_layer()
    dash = new_layer()
    labels = new_layer()

    lakes = []
    for lname in ("ne_10m_lakes", "ne_10m_lakes_europe"):
        for d, g in ww.read_features(lname, ["name"]):
            lakes.append(g)
    lakes_ll = shapely.box(8, 46, 30, 57)
    lake_arr = np.array(lakes, dtype=object)
    lake_arr = lake_arr[shapely.intersects(lake_arr, lakes_ll)]
    ext_geom = warp.extent
    lake_polys = []
    for g in lake_arr:
        try:
            pg = ww.clean(ww.project_geom(g))
        except Exception:
            continue
        if pg.intersects(ext_geom):
            lake_polys.append(pg.intersection(ext_geom))
    lake_layer = new_layer()
    for pg in lake_polys:
        fill_geom(lake_layer, warp_geometry(warp, pg), scale, (70, 120, 220, 255))
    hydro.alpha_composite(lake_layer)

    river_geoms = []
    for lname in ("ne_10m_rivers_lake_centerlines", "ne_10m_rivers_europe"):
        for d, g in ww.read_features(lname, ["name"]):
            river_geoms.append(g)
    rv = np.array(river_geoms, dtype=object)
    rv = rv[shapely.intersects(rv, lakes_ll)]
    river_draw = ImageDraw.Draw(hydro)
    for g in rv:
        pg = ww.project_geom(g)
        if not pg.intersects(ext_geom):
            continue
        for part in warp_lines(warp, pg.intersection(ext_geom)):
            draw_lines(river_draw, part, scale, (40, 90, 220, 255), 2)

    # borders_full: every region line; borders_land: the same minus the stretches that coincide with
    # warped piece edges / coasts (coastal duplicates, islet circles), keeping inland borders.
    bf_draw = ImageDraw.Draw(borders_full)
    bl_draw = ImageDraw.Draw(borders_land)
    edge_zone = warped_all.boundary.buffer(0.75)
    for kinds, color, width in ((("admin1", "voivodeship"), (130, 130, 130, 255), 1),
                                (("admin0",), (90, 30, 120, 255), 3)):
        for rname in region_list(warp):
            if warp.region_kinds[rname] in kinds:
                line = warped_regions[rname].boundary
                draw_lines(bf_draw, line, scale, color, width)
                draw_lines(bl_draw, line.difference(edge_zone), scale, color, width)

    dash_draw = ImageDraw.Draw(dash)
    for rname, pts_px in warp.layout["rivers_px"].items():
        draw_dashed(dash_draw, [(x * scale, y * scale) for x, y in pts_px], (0, 220, 230, 255), 2)

    border_draw = ImageDraw.Draw(labels)

    anchor_names = set()
    for name in warp.order:
        for a in warp.pieces[name].anchors:
            anchor_names.add(a["name"].lower())
    font = get_font(11)
    big = get_font(20)
    places = ww.read_features("ne_10m_populated_places", ["NAMEASCII", "LATITUDE", "LONGITUDE", "POP_MAX", "FEATURECLA"],
                              keep=lambda d: d["POP_MAX"] >= 150000 or "capital" in str(d["FEATURECLA"]).lower(),
                              with_geom=False)
    pl_names = []
    pl_ll = []
    for d, _ in places:
        pl_names.append(d["NAMEASCII"])
        pl_ll.append((d["LONGITUDE"], d["LATITUDE"]))
    pl_ll = np.array(pl_ll)
    fx, fz = warp.forward_ll(pl_ll[:, 0], pl_ll[:, 1])
    for nm, x, z in zip(pl_names, fx, fz):
        if np.isnan(x) or nm.lower() in anchor_names:
            continue
        cx = x / M * scale
        cy = z / M * scale
        border_draw.ellipse([cx - 2, cy - 2, cx + 2, cy + 2], fill=(50, 50, 50, 255))
        text_halo(border_draw, (cx + 4, cy - 6), nm, font, (90, 90, 90, 255))

    for name in warp.order:
        p = warp.pieces[name]
        for a in p.anchors:
            tx, ty = a["px"]
            wx, wy = anchor_warp[(name, a["name"])]
            tx *= scale
            ty *= scale
            wx *= scale
            wy *= scale
            if math.hypot(tx - wx, ty - wy) / scale > 1.0:
                border_draw.line([(tx, ty), (wx, wy)], fill=(160, 0, 0, 255), width=1)
            border_draw.ellipse([tx - 4, ty - 4, tx + 4, ty + 4], outline=(230, 0, 0, 255), width=2)
            border_draw.ellipse([wx - 2, wy - 2, wx + 2, wy + 2], fill=(0, 0, 0, 255))
            text_halo(border_draw, (wx + 4, wy - 6), a["name"], font, (0, 0, 0, 255))
        for c in p.corners:
            if not c["name"]:
                continue
            tx, ty = c["px"]
            tx *= scale
            ty *= scale
            border_draw.rectangle([tx - 4, ty - 4, tx + 4, ty + 4], outline=(230, 0, 0, 255), width=2)
            wx, wy = piece_px(warp, name, np.array([c["real"][0]]), np.array([c["real"][1]]))
            wx = float(wx[0]) * scale
            wy = float(wy[0]) * scale
            border_draw.line([(tx, ty), (wx, wy)], fill=(230, 0, 0, 255), width=1)
            if c["name"]:
                text_halo(border_draw, (tx + 6, ty + 2), c["name"], font, (170, 0, 0, 255))
    for name in warp.islet_names:
        cen = warp.pieces[name].sketch_poly.centroid
        text_halo(border_draw, (cen.x * scale + 14, cen.y * scale - 8), name, get_font(14), (0, 60, 0, 255))
    title = "World warp v0 - M = %.2f km/px - smoothing %g" % (M / 1000.0, args.smoothing)
    text_halo(border_draw, (8, 6), title, big, (0, 0, 0, 255))
    for layer in (hydro, borders_full, dash, labels):
        sketch_overlay.alpha_composite(layer)
    save_png(sketch_overlay.convert("RGB"), args.out, "overlay.png", log)
    cov = render_land_map(warp, warped_render, {"hydro": hydro, "borders_land": borders_land, "dash": dash,
                                          "labels": labels}, args.out, scale, log, extra_water)

    for fname, mode in (("distortion_scale.png", "scale"), ("distortion_aniso.png", "aniso")):
        img = base_canvas(warp, scale, fade=0.65)
        d = ImageDraw.Draw(img)
        for name in warp.order:
            c = cells[name]
            ref = warp.pieces[name] if warp.pieces[name].kind == "tps" else warp.pieces[warp.main_name]
            cr = cells[ref.name]
            med = np.median(cr["lin"][~cr["fold"]])
            for i in range(len(c["e"])):
                poly = [(float(x) * scale, float(y) * scale) for x, y in c["corners"][i]]
                if c["fold"][i]:
                    col = (0, 0, 0, 255)
                elif mode == "scale":
                    col = scale_color(math.log2(c["lin"][i] / med))
                else:
                    col = aniso_color(c["aniso"][i])
                d.polygon(poly, fill=col)
        text_halo(d, (8, 6), "%s - %s" % (title, "log2 linear scale vs piece median" if mode == "scale" else "anisotropy"),
                  big, (0, 0, 0, 255))
        draw_legend(d, img.size, mode, font)
        save_png(img.convert("RGB"), args.out, fname, log)

    act_table(warp, log)
    save_png(check_components(warp, cov, scale, log), args.out, "components.png", log)
    log("done in %.1f s" % (time.time() - t0))
    text = "\n".join(lines)
    with open(os.path.join(args.out, "report.txt"), "w", encoding="utf-8") as f:
        f.write(text + "\n")
    print(text)


def main_act_pieces(warp):
    seeds = warp.layout["pieces"][warp.main_name]["seeds_px"]
    got = ww.sketch_pieces(warp.sketch, {"act%d" % i: [sd] for i, sd in enumerate(seeds)})
    return {k: v for k, v in got.items()}


ACT_CITIES = {
    "podlasie_mazury": [("Bialystok", 23.15, 53.13), ("Olsztyn", 20.49, 53.78), ("Grodno", 23.83, 53.68),
                        ("Kaliningrad", 20.51, 54.71), ("Marijampole", 23.35, 54.56), ("Suwalki", 22.93, 54.10)],
    "lublin_lwow": [("Lublin", 22.57, 51.25), ("Lviv", 24.03, 49.84), ("Brest", 23.69, 52.09), ("Uzhhorod", 22.30, 48.62)],
    "centrum": [("Warsaw", 21.01, 52.23), ("Lodz", 19.46, 51.76), ("Poznan", 16.93, 52.41), ("Kielce", 20.63, 50.87),
                ("Radom", 21.15, 51.40)],
    "pomorze": [("Gdansk", 18.65, 54.35), ("Szczecin", 14.55, 53.43), ("Schwerin", 11.41, 53.63), ("Berlin", 13.40, 52.52),
                ("Gorzow", 15.24, 52.73), ("Bydgoszcz", 18.00, 53.12), ("Grudziadz", 18.75, 53.48)],
    "czechoslowacja_krakow": [("Krakow", 19.94, 50.06), ("Tarnow", 20.99, 50.01), ("Ostrava", 18.29, 49.84),
                              ("Brno", 16.61, 49.19), ("Dresden", 13.74, 51.05), ("Bratislava", 17.11, 48.15), ("Kosice", 21.26, 48.72)],
    "litwa": [("Klaipeda", 21.14, 55.71), ("Kaunas", 23.90, 54.90), ("Vilnius", 25.28, 54.69), ("Siauliai", 23.31, 55.93)],
    "bialorus": [("Minsk", 27.56, 53.90), ("Pinsk", 26.10, 52.11), ("Baranavichy", 26.01, 53.13), ("Vitebsk", 30.20, 55.19),
                 ("Gomel", 30.98, 52.44), ("Mogilev", 30.34, 53.90)],
    "ukraina_zachod": [("Odesa", 30.72, 46.48), ("Ivano-Frankivsk", 24.71, 48.92), ("Lutsk", 25.34, 50.75),
                       ("Kyiv", 30.52, 50.45), ("Zhytomyr", 28.66, 50.25), ("Chernivtsi", 25.94, 48.29)],
    "ukraina_wschod": [("Kharkiv", 36.23, 49.99), ("Dnipro", 35.05, 48.46), ("Simferopol", 34.10, 44.95),
                       ("Kherson", 32.62, 46.64), ("Zaporizhzhia", 35.14, 47.84), ("Donetsk", 37.80, 48.00)],
    "rosja_pogranicze": [("Rostov", 39.70, 47.24), ("Belgorod", 36.59, 50.60)],
    "praga_luzyce": [("Prague", 14.42, 50.09), ("Plzen", 13.38, 49.75), ("Leipzig", 12.37, 51.34)],
}


def act_table(warp, log):
    log("")
    log("== Acts -> islands -> key cities (act colour of the sketch under the warped city) ==")
    img = np.asarray(Image.open(os.path.join(ww.ROOT, warp.layout["sketch"])).convert("RGBA")).astype(int)
    cols = {k: np.array(v) for k, v in warp.layout["acts"]["colors"].items()}
    act_masks = main_act_pieces(warp)
    names = list(warp.order)
    all_masks = {n: (warp.pieces[n].sketch_mask, None) for n in names if n != warp.main_name}
    for k, v in act_masks.items():
        all_masks["main/" + k] = v
    island_act = {}
    for n, (m, _) in all_masks.items():
        sel = m & (img[..., 3] >= 128) & (img[..., :3].sum(axis=2) > 60)
        if sel.sum() < 5:
            continue
        med = np.median(img[..., :3][sel], axis=0)
        island_act[n] = min((np.abs(med - v).sum(), kk) for kk, v in cols.items())[1]
    for act_name, plist in warp.layout["acts"]["pieces"].items():
        for n in plist:
            if n != warp.main_name:
                island_act[n] = act_name
    wrong = 0
    for act, cities in ACT_CITIES.items():
        log("%s: pieces %s" % (act, ", ".join(warp.layout["acts"]["pieces"][act])))
        for cname, lon, lat in cities:
            x, z = warp.forward_ll(lon, lat)
            if not np.isfinite(x):
                log("  %-16s outside the warped real pieces" % cname)
                wrong += 1
                continue
            px, py = float(x) / warp.metres_per_px, float(z) / warp.metres_per_px
            ix = min(max(int(round(px)), 0), img.shape[1] - 1)
            iy = min(max(int(round(py)), 0), img.shape[0] - 1)
            island = "water"
            for n in names:
                if warp.pieces[n].sketch_mask[iy, ix]:
                    island = n
                    if n == warp.main_name:
                        for k, (m, _) in act_masks.items():
                            if m[iy, ix]:
                                island = "main/" + k
            got = island_act.get(island, "none")
            if island == "water":
                best = None
                for n, (m, _) in all_masks.items():
                    ys, xs = np.nonzero(m[max(iy - 6, 0):iy + 7, max(ix - 6, 0):ix + 7])
                    if len(xs):
                        d = np.hypot(ys - 6, xs - 6).min()
                        if best is None or d < best[0]:
                            best = (d, n)
                if best:
                    got = island_act.get(best[1], "none")
            ok = got == act
            if not ok:
                wrong += 1
            log("  %-16s px (%5.1f, %5.1f) island %-14s colour act %-22s %s" % (
                cname, px, py, island, got, "ok" if ok else "MISMATCH"))
    log("act/city mismatches: %d" % wrong)


def check_components(warp, cov, scale, log):
    log("")
    log("== Land components (sketch vs render) ==")
    sk = warp.sketch
    groups = {}
    for name in warp.order:
        if name != warp.main_name:
            groups[name] = warp.pieces[name].sketch_mask
    for k, (m, _) in main_act_pieces(warp).items():
        groups[warp.main_name + "_" + k] = m
    names = list(groups)
    sk_lab = np.zeros(sk["blobs"].shape, dtype=np.int32)
    for i, nme in enumerate(names):
        sk_lab[groups[nme] & (sk_lab == 0)] = i + 1
    n_sk = len(names)
    sk_up = np.repeat(np.repeat(sk_lab, scale, axis=0), scale, axis=1)
    h = min(sk_up.shape[0], cov.shape[0])
    w = min(sk_up.shape[1], cov.shape[1])
    sk_up = sk_up[:h, :w]
    rn_lab, n_rn = ndimage.label(cov[:h, :w] > 0.5)
    isl_ids = set()
    for k_ in warp.river_islands:
        cx_, cy_ = k_.centroid.x, k_.centroid.y
        v_ = rn_lab[int(cy_ * scale), int(cx_ * scale)]
        if v_ and (rn_lab == v_).sum() < ISLAND_MAX:
            isl_ids.add(int(v_))
    log("intended river islands (San channel): %d, render components %s" % (len(warp.river_islands), sorted(isl_ids)))
    pair = {}
    sizes_r = np.bincount(rn_lab.ravel(), minlength=n_rn + 1)
    sizes_s = np.bincount(sk_up.ravel(), minlength=n_sk + 1)
    both = (rn_lab > 0) & (sk_up > 0)
    keys = rn_lab[both] * (n_sk + 1) + sk_up[both]
    uniq, cnt = np.unique(keys, return_counts=True)
    for k, c in zip(uniq, cnt):
        pair[(int(k // (n_sk + 1)), int(k % (n_sk + 1)))] = int(c)
    big_r = [i for i in range(1, n_rn + 1) if i not in isl_ids and sizes_r[i] >= 60 * scale * scale / 9]
    big_s = [i for i in range(1, n_sk + 1) if sizes_s[i] >= 20 * scale * scale]
    log("sketch pieces/acts expected as separate land components: %d (>= 20 px2: %d)" % (n_sk, len(big_s)))
    log("render land components: %d (>= %d render px: %d)" % (n_rn, int(60 * scale * scale / 9), len(big_r)))
    min_ov = 40 * scale
    bad = 0
    for r in big_r:
        hits = sorted([(c, sidx) for (ri, sidx), c in pair.items() if ri == r and c >= min_ov and c >= 0.03 * min(sizes_r[r], sizes_s[sidx])], reverse=True)
        if len(hits) != 1:
            bad += 1
            ys, xs = np.nonzero(rn_lab == r)
            log("render component %d (bbox %d-%d x %d-%d sketch px) overlaps %d sketch pieces: %s" % (
                r, xs.min() / scale, xs.max() / scale, ys.min() / scale, ys.max() / scale, len(hits), ", ".join("%s(%d px)" % (names[s_ - 1], c) for c, s_ in hits)))
    for sidx in big_s:
        hits = sorted([(c, ri) for (ri, si), c in pair.items() if si == sidx and c >= min_ov and c >= 0.03 * min(sizes_r[ri], sizes_s[sidx])], reverse=True)
        if len(hits) != 1:
            bad += 1
            ys, xs = np.nonzero(sk_lab == sidx)
            log("sketch piece %s (centre %.0f,%.0f px) overlaps %d render components: %s" % (
                names[sidx - 1], xs.mean(), ys.mean(), len(hits),
                ", ".join("%d(%d px at %.0f,%.0f)" % (r_, c, np.nonzero(rn_lab == r_)[1].mean() / scale,
                                                      np.nonzero(rn_lab == r_)[0].mean() / scale) for c, r_ in hits)))
    log("component mismatches: %d" % bad)
    import colorsys
    pal = np.zeros((n_rn + 1, 3), dtype=np.uint8)
    for i in range(1, n_rn + 1):
        r, g, bl = colorsys.hsv_to_rgb((i * 0.381966) % 1.0, 0.75, 0.85)
        pal[i] = (int(r * 255), int(g * 255), int(bl * 255))
    pal[0] = (255, 255, 255)
    return Image.fromarray(pal[rn_lab], "RGB")


def scale_color(v):
    v = max(-2.0, min(2.0, v)) / 2.0
    if v < 0:
        t = -v
        return (int(255 - 200 * t), int(255 - 150 * t), 255, 255)
    t = v
    return (255, int(255 - 200 * t), int(255 - 220 * t), 255)


def aniso_color(a):
    t = max(0.0, min(1.0, (a - 1.0) / 3.0))
    return (int(255 + (110 - 255) * t), int(255 + (20 - 255) * t), int(255 + (140 - 255) * t), 255)


def draw_legend(d, size, mode, font):
    w, h = size
    x0 = 20
    y0 = h - 50
    bw = 300
    for i in range(bw):
        t = i / (bw - 1)
        if mode == "scale":
            col = scale_color(-2 + 4 * t)
        else:
            col = aniso_color(1 + 3 * t)
        d.line([(x0 + i, y0), (x0 + i, y0 + 18)], fill=col)
    d.rectangle([x0, y0, x0 + bw, y0 + 18], outline=(0, 0, 0, 255))
    labels = ["x0.25 compressed", "1", "x4 stretched"] if mode == "scale" else ["1", "2.5", ">= 4"]
    text_halo(d, (x0, y0 + 22), labels[0], font, (0, 0, 0, 255))
    text_halo(d, (x0 + bw // 2 - 8, y0 + 22), labels[1], font, (0, 0, 0, 255))
    text_halo(d, (x0 + bw - 60, y0 + 22), labels[2], font, (0, 0, 0, 255))
    d.rectangle([x0 + bw + 20, y0, x0 + bw + 38, y0 + 18], fill=(0, 0, 0, 255))
    text_halo(d, (x0 + bw + 44, y0 + 2), "fold", font, (0, 0, 0, 255))


if __name__ == "__main__":
    main()
