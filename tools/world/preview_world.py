import argparse
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "osm"))

import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFont
from shapely.geometry.polygon import orient

import geo
import world_warp as ww

HERE = os.path.dirname(os.path.abspath(__file__))
SEA = (170, 200, 230)
GRID_STEP = 5000.0
ISLET_GRID_STEP = 2000.0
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
            log("  %-26s real %7.2f km  px %5.2f%s" % (c["name"], c["real_dist"] / 1000.0, c["px_dist"], warn))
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

    log("== Rendering ==")
    overlay = base_canvas(warp, scale)
    layer = Image.new("RGBA", overlay.size, (0, 0, 0, 0))
    fill_geom(layer, uncovered, scale, (230, 30, 30, 120))
    overlay.alpha_composite(layer)
    layer = Image.new("RGBA", overlay.size, (0, 0, 0, 0))
    fill_geom(layer, lost, scale, (255, 140, 0, 130))
    overlay.alpha_composite(layer)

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
    lake_layer = Image.new("RGBA", overlay.size, (0, 0, 0, 0))
    for pg in lake_polys:
        fill_geom(lake_layer, warp_geometry(warp, pg), scale, (70, 120, 220, 255))
    overlay.alpha_composite(lake_layer)

    river_geoms = []
    for lname in ("ne_10m_rivers_lake_centerlines", "ne_10m_rivers_europe"):
        for d, g in ww.read_features(lname, ["name"]):
            river_geoms.append(g)
    rv = np.array(river_geoms, dtype=object)
    rv = rv[shapely.intersects(rv, lakes_ll)]
    river_draw = ImageDraw.Draw(overlay)
    for g in rv:
        pg = ww.project_geom(g)
        if not pg.intersects(ext_geom):
            continue
        for part in warp_lines(warp, pg.intersection(ext_geom)):
            draw_lines(river_draw, part, scale, (40, 90, 220, 255), 2)

    border_draw = ImageDraw.Draw(overlay)
    for rname in region_list(warp):
        if warp.region_kinds[rname] in ("admin1", "voivodeship"):
            draw_lines(border_draw, warped_regions[rname].boundary, scale, (130, 130, 130, 255), 1)
    for rname in region_list(warp):
        if warp.region_kinds[rname] == "admin0":
            draw_lines(border_draw, warped_regions[rname].boundary, scale, (90, 30, 120, 255), 3)

    for rname, pts_px in warp.layout["rivers_px"].items():
        draw_dashed(border_draw, [(x * scale, y * scale) for x, y in pts_px], (0, 220, 230, 255), 2)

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
            tx, ty = c["px"]
            tx *= scale
            ty *= scale
            border_draw.rectangle([tx - 4, ty - 4, tx + 4, ty + 4], outline=(230, 0, 0, 255), width=2)
            wx, wy = piece_px(warp, name, np.array([c["real"][0]]), np.array([c["real"][1]]))
            wx = float(wx[0]) * scale
            wy = float(wy[0]) * scale
            border_draw.line([(tx, ty), (wx, wy)], fill=(230, 0, 0, 255), width=1)
            text_halo(border_draw, (tx + 6, ty + 2), c["name"], font, (170, 0, 0, 255))
    for name in warp.islet_names:
        cen = warp.pieces[name].sketch_poly.centroid
        text_halo(border_draw, (cen.x * scale + 14, cen.y * scale - 8), name, get_font(14), (0, 60, 0, 255))
    title = "World warp v0 - M = %.2f km/px - smoothing %g" % (M / 1000.0, args.smoothing)
    text_halo(border_draw, (8, 6), title, big, (0, 0, 0, 255))
    overlay.convert("RGB").save(os.path.join(args.out, "overlay.png"))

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
        img.convert("RGB").save(os.path.join(args.out, fname))

    log("done in %.1f s" % (time.time() - t0))
    text = "\n".join(lines)
    with open(os.path.join(args.out, "report.txt"), "w", encoding="utf-8") as f:
        f.write(text + "\n")
    print(text)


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
