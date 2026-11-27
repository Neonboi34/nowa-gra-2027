import argparse
import glob
import gzip
import io
import json
import math
import os
import sys
import time
import urllib.request

import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFilter
from shapely.geometry import LineString, Polygon
from shapely.ops import unary_union

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo
from warp import BASE, Warp, centers_from_places

TILE_URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"
ZOOM = 12


def load_warp(src):
    with open(src, encoding="utf-8") as f:
        elements = json.load(f)["elements"]
    places = []
    for el in elements:
        t = el.get("tags", {})
        if el["type"] == "node" and "place" in t and t.get("name"):
            x, z = geo.to_real(el["lat"], el["lon"])
            try:
                pop = int(float(t.get("population", "0").replace(" ", "")))
            except ValueError:
                pop = 0
            places.append({"name": t["name"], "type": t["place"], "x": x, "z": z, "population": pop})
    return Warp(centers_from_places(places))


def local_scale_vec(warp, x, z):
    best = np.full(x.shape, BASE)
    for c in warp.centers:
        r = np.hypot(x - c.x, z - c.z)
        t = np.clip((r - c.rc) / (c.rt - c.rc), 0.0, 1.0)
        sm = t * t * (3 - 2 * t)
        best = np.maximum(best, c.s + (BASE - c.s) * sm)
    return best


def inv_warp(warp, gx, gz):
    def f(x, z):
        p = warp.apply(np.stack([x, z], 1))
        return p[:, 0], p[:, 1]
    x = gx / BASE
    z = gz / BASE
    act = np.arange(x.size)
    for _ in range(40):
        if act.size == 0:
            break
        xa, za = x[act], z[act]
        fx, fz = f(xa, za)
        ex, ez = gx[act] - fx, gz[act] - fz
        done = np.hypot(ex, ez) < 1e-3
        ax, az = f(xa + 1.0, za)
        bx, bz = f(xa, za + 1.0)
        a, b, c, d = ax - fx, bx - fx, az - fz, bz - fz
        det = a * d - b * c
        det = np.where(np.abs(det) < 1e-12, 1e-12, det)
        dx = (d * ex - b * ez) / det
        dz = (-c * ex + a * ez) / det
        m = np.hypot(dx, dz)
        k = np.where(m > 5000.0, 5000.0 / np.maximum(m, 1e-9), 1.0)
        x[act] = xa + dx * k
        z[act] = za + dz * k
        act = act[~done]
    fx, fz = f(x, z)
    err = np.hypot(fx - gx, fz - gz)
    return x, z, err


def puwg_vec(lat, lon):
    p = np.radians(lat)
    l = np.radians(lon)
    sp, cp, tp = np.sin(p), np.cos(p), np.tan(p)
    n = geo._A / np.sqrt(1.0 - geo._E2 * sp * sp)
    t = tp * tp
    c = geo._EP2 * cp * cp
    a = (l - geo._LON0) * cp
    m = geo._A * (geo._M1 * p - geo._M2 * np.sin(2 * p) + geo._M3 * np.sin(4 * p) - geo._M4 * np.sin(6 * p))
    x = geo._K0 * n * (a + (1 - t + c) * a ** 3 / 6.0 + (5 - 18 * t + t * t + 72 * c - 58 * geo._EP2) * a ** 5 / 120.0)
    y = geo._K0 * (m + n * tp * (a * a / 2.0 + (5 - t + 9 * c + 4 * c * c) * a ** 4 / 24.0
                                 + (61 - 58 * t + t * t + 600 * c - 330 * geo._EP2) * a ** 6 / 720.0))
    return geo._FE + x - geo.ORIGIN_E, -(geo._FN + y - geo.ORIGIN_N)


def real_to_latlon(rx, rz):
    lat = np.full(rx.shape, 52.0)
    lon = np.full(rx.shape, 19.0)
    for _ in range(12):
        x0, z0 = puwg_vec(lat, lon)
        x1, z1 = puwg_vec(lat + 1e-4, lon)
        x2, z2 = puwg_vec(lat, lon + 1e-4)
        a, b = (x1 - x0) / 1e-4, (x2 - x0) / 1e-4
        c, d = (z1 - z0) / 1e-4, (z2 - z0) / 1e-4
        ex, ez = rx - x0, rz - z0
        det = a * d - b * c
        lat = lat + (d * ex - b * ez) / det
        lon = lon + (-c * ex + a * ez) / det
    return lat, lon


def merc_px(lat, lon, z):
    n = 2 ** z * 256
    x = (lon + 180.0) / 360.0 * n
    s = np.sin(np.radians(lat))
    y = (0.5 - np.log((1 + s) / (1 - s)) / (4 * math.pi)) * n
    return x, y


def fetch_mosaic(cache, lat, lon, margin_px=64):
    px, py = merc_px(lat, lon, ZOOM)
    x0 = int((px.min() - margin_px) // 256)
    x1 = int((px.max() + margin_px) // 256)
    y0 = int((py.min() - margin_px) // 256)
    y1 = int((py.max() + margin_px) // 256)
    os.makedirs(cache, exist_ok=True)
    mos = np.zeros(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256), dtype=np.float32)
    for ty in range(y0, y1 + 1):
        for tx in range(x0, x1 + 1):
            fn = os.path.join(cache, "t_%d_%d_%d.png" % (ZOOM, tx, ty))
            if not os.path.exists(fn):
                req = urllib.request.Request(TILE_URL.format(z=ZOOM, x=tx, y=ty), headers={"User-Agent": "terrain-builder"})
                with urllib.request.urlopen(req, timeout=60) as r:
                    data = r.read()
                with open(fn, "wb") as f:
                    f.write(data)
            im = np.asarray(Image.open(fn).convert("RGB"), dtype=np.float64)
            h = im[:, :, 0] * 256.0 + im[:, :, 1] + im[:, :, 2] / 256.0 - 32768.0
            mos[(ty - y0) * 256:(ty - y0 + 1) * 256, (tx - x0) * 256:(tx - x0 + 1) * 256] = h
    print("dem tiles", (x1 - x0 + 1) * (y1 - y0 + 1), flush=True)
    return mos, x0 * 256, y0 * 256


def box_blur(a, r, axis):
    if r < 1:
        return a
    pad = [(0, 0)] * a.ndim
    pad[axis] = (r + 1, r)
    p = np.pad(a, pad, mode="edge")
    c = np.cumsum(p, axis=axis)
    hi = np.take(c, np.arange(2 * r + 1, c.shape[axis]), axis=axis)
    lo = np.take(c, np.arange(0, c.shape[axis] - 2 * r - 1), axis=axis)
    return (hi - lo) / (2 * r + 1)


def gauss(a, sigma_px):
    if sigma_px <= 0.3:
        return a
    r = max(1, int(round(math.sqrt(12.0 * sigma_px * sigma_px / 3.0 + 1.0) / 2.0)))
    for _ in range(3):
        a = box_blur(a, r, 0)
        a = box_blur(a, r, 1)
    return a


def bilinear(img, x, y):
    x = np.clip(x, 0, img.shape[1] - 1.001)
    y = np.clip(y, 0, img.shape[0] - 1.001)
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx = x - x0
    fy = y - y0
    a = img[y0, x0] * (1 - fx) + img[y0, x0 + 1] * fx
    b = img[y0 + 1, x0] * (1 - fx) + img[y0 + 1, x0 + 1] * fx
    return a * (1 - fy) + b * fy


def water_mask(region_dir, gox, goz, cell, w, h):
    img = Image.new("L", (w, h), 0)
    dr = ImageDraw.Draw(img)
    for fn in glob.glob(os.path.join(region_dir, "chunks", "c_*.json.gz")):
        with gzip.open(fn, "rt", encoding="utf-8") as f:
            d = json.load(f)
        ox, oz = d["origin"]
        flat = d.get("layers", {}).get("water", [])
        for i in range(0, len(flat) - 5, 6):
            dr.polygon([((flat[i + k] + ox - gox) / cell, (flat[i + k + 1] + oz - goz) / cell) for k in (0, 2, 4)], fill=255)
    inside = np.asarray(img) > 127
    if not inside.any():
        return None, None
    r = int(round(10.0 / cell))
    near = np.asarray(img.filter(ImageFilter.MaxFilter(2 * r + 1))) > 127
    return inside, near


def grid_xy(ox, oz, cell, w, h):
    xs = ox + np.arange(w) * cell
    zs = oz + np.arange(h) * cell
    return np.meshgrid(xs, zs)


def sample_grid(hgrid, ox, oz, cell, x, z):
    return bilinear(hgrid, (x - ox) / cell, (z - oz) / cell)


T0 = time.time()


def slope_stats(h, cell, label):
    print("[%.0f s]" % (time.time() - T0), end=" ")
    gz, gx = np.gradient(h, cell)
    s = np.hypot(gx, gz)
    print(label, "range %.1f..%.1f m" % (h.min(), h.max()),
          "slope p50 %.3f p95 %.3f p99 %.3f max %.3f" % tuple(np.percentile(s, [50, 95, 99, 100])), flush=True)
    return s


def limit_slope(h, cell, smax, iters=200):
    lim = smax * cell
    dl = smax * cell * math.sqrt(2.0)
    for _ in range(iters):
        prev = h
        m = h.copy()
        m[1:, :] = np.minimum(m[1:, :], h[:-1, :] + lim)
        m[:-1, :] = np.minimum(m[:-1, :], h[1:, :] + lim)
        m[:, 1:] = np.minimum(m[:, 1:], h[:, :-1] + lim)
        m[:, :-1] = np.minimum(m[:, :-1], h[:, 1:] + lim)
        m[1:, 1:] = np.minimum(m[1:, 1:], h[:-1, :-1] + dl)
        m[:-1, :-1] = np.minimum(m[:-1, :-1], h[1:, 1:] + dl)
        m[1:, :-1] = np.minimum(m[1:, :-1], h[:-1, 1:] + dl)
        m[:-1, 1:] = np.minimum(m[:-1, 1:], h[1:, :-1] + dl)
        h = m
        if np.abs(h - prev).max() < 1e-4:
            break
    return h


def road_profiles(roads, hgrid, ox, oz, cell, max_grade, step=2.0):
    nodes = roads["nodes"]
    node_h = [float(sample_grid(hgrid, ox, oz, cell, np.array([n[0]]), np.array([n[1]]))[0]) for n in nodes]
    deg = {}
    for ed in roads["edges"]:
        for k in ("a", "b"):
            deg[ed[k]] = deg.get(ed[k], 0) + 1
    for _ in range(3):
        acc = {}
        for ed in roads["edges"]:
            ln = LineString(ed["pts"]).length
            for k, o in (("a", "b"), ("b", "a")):
                acc.setdefault(ed[k], []).append((node_h[ed[o]], ln))
        new = list(node_h)
        for i, lst in acc.items():
            lo = max(hh - max_grade * ln for hh, ln in lst)
            hi = min(hh + max_grade * ln for hh, ln in lst)
            if lo <= hi:
                new[i] = min(max(node_h[i], lo), hi)
        node_h = new
    lines, profs, widths = [], [], []
    for ed in roads["edges"]:
        g = LineString(ed["pts"])
        ln = g.length
        n = max(2, int(math.ceil(ln / step)) + 1)
        d = np.linspace(0.0, ln, n)
        pts = shapely.get_coordinates(shapely.line_interpolate_point(g, d))
        hp = sample_grid(hgrid, ox, oz, cell, pts[:, 0], pts[:, 1])
        k = max(1, int(round(12.0 / step)))
        if n > 2 * k + 1:
            hp = np.convolve(np.pad(hp, k, mode="edge"), np.ones(2 * k + 1) / (2 * k + 1), mode="valid")
        ha, hb = node_h[ed["a"]], node_h[ed["b"]]
        t = d / max(ln, 1e-6)
        base = ha + (hb - ha) * t
        dev = hp - (hp[0] + (hp[-1] - hp[0]) * t)
        hp = base + dev
        for _ in range(4):
            hp[1:] = np.minimum(hp[1:], hp[:-1] + max_grade * step)
            hp[1:] = np.maximum(hp[1:], hp[:-1] - max_grade * step)
            hp[:-1] = np.minimum(hp[:-1], hp[1:] + max_grade * step)
            hp[:-1] = np.maximum(hp[:-1], hp[1:] - max_grade * step)
            hp[0], hp[-1] = ha, hb
        lines.append(g)
        profs.append((d, hp))
        widths.append(float(ed["w"]))
    return lines, profs, widths


def burn_roads(h, gx, gz, lines, profs, widths, cell, falloff=7.0):
    tree = shapely.STRtree(lines)
    maxw = max(widths) if widths else 0.0
    ox, oz = float(gx[0, 0]), float(gz[0, 0])
    img = Image.new("L", (h.shape[1], h.shape[0]), 0)
    dr = ImageDraw.Draw(img)
    for g, wd in zip(lines, widths):
        px = [((x - ox) / cell, (z - oz) / cell) for x, z in g.coords]
        dr.line(px, fill=255, width=int(math.ceil((wd + 2.0 * falloff + 4.0) / cell)) + 2)
        r = (wd * 0.5 + falloff + 2.0) / cell + 1
        for x, z in (px[0], px[-1]):
            dr.ellipse((x - r, z - r, x + r, z + r), fill=255)
    cand = np.flatnonzero(np.asarray(img).ravel() > 0)
    pts = shapely.points(gx.ravel()[cand], gz.ravel()[cand])
    idx_p, idx_l = tree.query_nearest(pts, max_distance=maxw * 0.5 + falloff, all_matches=False)
    out = h.ravel().copy()
    dist = shapely.distance(pts[idx_p], np.array(lines, dtype=object)[idx_l])
    proj = shapely.line_locate_point(np.array(lines, dtype=object)[idx_l], pts[idx_p])
    hr = np.empty(len(idx_p))
    order = np.argsort(idx_l, kind="stable")
    cuts = np.flatnonzero(np.diff(idx_l[order])) + 1
    for grp in np.split(order, cuts):
        if len(grp) == 0:
            continue
        d, hp = profs[idx_l[grp[0]]]
        hr[grp] = np.interp(proj[grp], d, hp)
    half = np.array(widths)[idx_l] * 0.5 + 1.0
    t = np.clip((dist - half) / falloff, 0.0, 1.0)
    wgt = 1.0 - t * t * (3 - 2 * t)
    gi = cand[idx_p]
    out[gi] = out[gi] * (1 - wgt) + hr * wgt
    return out.reshape(h.shape)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--region-dir", required=True)
    ap.add_argument("--cell", type=float, default=4.0)
    ap.add_argument("--vscale", type=float, default=0.3)
    ap.add_argument("--real-sigma", type=float, default=180.0)
    ap.add_argument("--game-sigma", type=float, default=14.0)
    ap.add_argument("--max-slope", type=float, default=0.07)
    ap.add_argument("--road-grade", type=float, default=0.05)
    ap.add_argument("--preview", default="")
    ap.add_argument("--zoom", type=int, default=12)
    args = ap.parse_args()

    with open(os.path.join(args.region_dir, "region.json"), encoding="utf-8") as f:
        region = json.load(f)
    with open(os.path.join(args.region_dir, "roads.json"), encoding="utf-8") as f:
        roads = json.load(f)
    global ZOOM
    ZOOM = args.zoom
    warp = load_warp(args.src)
    cell = args.cell
    b = region["bounds"]
    margin = 64.0
    ox = math.floor((b[0] - margin) / cell) * cell
    oz = math.floor((b[1] - margin) / cell) * cell
    w = int(math.ceil((b[2] + margin - ox) / cell)) + 1
    hh = int(math.ceil((b[3] + margin - oz) / cell)) + 1
    print("grid", w, "x", hh, "cell", cell, flush=True)

    cc = 4
    cw, ch = (w - 1) // cc + 2, (hh - 1) // cc + 2
    cgx, cgz = grid_xy(ox, oz, cell * cc, cw, ch)
    rx, rz, err = inv_warp(warp, cgx.ravel(), cgz.ravel())
    seam = (err > 0.5).reshape(ch, cw)
    print("inverse warp seam points", int(seam.sum()), "of", seam.size, flush=True)
    lat, lon = real_to_latlon(rx, rz)
    chk = puwg_vec(lat, lon)
    print("latlon max error %.3f m" % max(np.abs(chk[0] - rx).max(), np.abs(chk[1] - rz).max()),
          "lat %.4f..%.4f lon %.4f..%.4f" % (lat.min(), lat.max(), lon.min(), lon.max()), flush=True)
    cache = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cache", "dem")
    mos, mx0, my0 = fetch_mosaic(cache, lat, lon)
    m_per_px = 156543.03392 * math.cos(math.radians(float(lat.mean()))) / (2 ** ZOOM)
    mos_s = gauss(mos, args.real_sigma / m_per_px)
    px, py = merc_px(lat, lon, ZOOM)
    hreal = bilinear(mos_s, px - mx0, py - my0).reshape(ch, cw)
    if seam.any():
        good = (~seam).astype(float)
        num = gauss(hreal * good, 2.0)
        den = gauss(good, 2.0)
        hreal = np.where(seam, num / np.maximum(den, 1e-6), hreal)
    print("real height %.1f..%.1f m" % (hreal.min(), hreal.max()), flush=True)

    gx, gz = grid_xy(ox, oz, cell, w, hh)
    hreal_f = bilinear(hreal, (gx - ox) / (cell * cc), (gz - oz) / (cell * cc))
    ref = float(np.percentile(hreal_f, 5))
    h = (hreal_f - ref) * args.vscale
    slope_stats(h, cell, "raw")
    h = gauss(h, args.game_sigma / cell)
    slope_stats(h, cell, "smoothed")
    h = limit_slope(h, cell, args.max_slope)
    h = gauss(h, 6.0 / cell)
    slope_stats(h, cell, "limited")

    inside, near = water_mask(args.region_dir, ox, oz, cell, w, hh)
    if inside is not None:
        dpad = 5
        lowered = h.copy()
        for _ in range(dpad):
            p = np.pad(lowered, 1, mode="edge")
            lowered = np.minimum.reduce([p[1:-1, 1:-1], p[:-2, 1:-1], p[2:, 1:-1], p[1:-1, :-2], p[1:-1, 2:]])
        lowered = gauss(lowered, 8.0 / cell) - 0.6
        wmask = gauss(np.where(inside, 1.0, np.where(near, 0.5, 0.0)), 3.0 / cell)
        h = h * (1 - wmask) + np.minimum(h, lowered) * wmask
        print("water cells", int(inside.sum()), flush=True)

    lines, profs, widths = road_profiles(roads, h, ox, oz, cell, args.road_grade)
    h = burn_roads(h, gx, gz, lines, profs, widths, cell)
    s = slope_stats(h, cell, "final")

    h32 = h.astype("<f4")
    with open(os.path.join(args.region_dir, "height.bin"), "wb") as f:
        f.write(h32.tobytes())
    region["terrain"] = {"file": "height.bin", "origin": [ox, oz], "cell": cell, "w": w, "h": hh,
                         "min": round(float(h.min()), 2), "max": round(float(h.max()), 2),
                         "source": "Terrain Tiles (AWS Open Data, Mapzen terrarium): SRTM, EU-DEM and other sources"}
    with open(os.path.join(args.region_dir, "region.json"), "w", encoding="utf-8") as f:
        json.dump(region, f, separators=(",", ":"), ensure_ascii=False)
    print("terrain written", w, hh, flush=True)

    if args.preview:
        gzz, gxx = np.gradient(h, cell)
        light = np.clip(0.55 + (-gxx * 0.6 + gzz * 0.8) * 4.0, 0, 1)
        hn = (h - h.min()) / max(1e-6, h.max() - h.min())
        rgb = np.stack([0.3 + 0.6 * hn, 0.45 + 0.35 * hn, 0.25 + 0.2 * hn], -1) * light[..., None]
        Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).save(args.preview)


if __name__ == "__main__":
    main()
