import argparse
import glob
import gzip
import heapq
import io
import json
import math
import os
import sys
import time
import urllib.request
from pathlib import Path

import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage
from shapely.geometry import LineString, Polygon
from shapely.ops import unary_union

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo
from warp import BASE, Warp, centers_from_places

TILE_URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"
ZOOM = 12
TERRARIUM_SIGMA = 180.0
NMT_SHEET_CELL = 5.0
NMT_MIN_COVER = 0.35
SRC_GUGIK = "GUGiK NMT (geoportal.gov.pl)"
SRC_TERRARIUM = "Terrain Tiles (AWS Open Data, Mapzen terrarium): SRTM, EU-DEM and other sources"
RELIEF_CONFIG = Path(__file__).resolve().parents[1] / "world" / "relief.json"
RELIEF_BASE_SIGMA = 120.0
RELIEF_ROAD_GRADES = {
    "motorway": 0.06, "trunk": 0.065, "primary": 0.08,
    "secondary": 0.09, "tertiary": 0.10,
}


def relief_field(path, rx, rz):
    with open(path, encoding="utf-8") as f:
        config = json.load(f)
    if config.get("default", 1.0) != 1.0:
        raise ValueError("relief default must be 1.0")
    field = np.ones(rx.shape)
    for zone in config["zones"]:
        factor, band = float(zone["factor"]), float(zone["band_km"]) * 1000
        if not math.isfinite(factor) or not math.isfinite(band) or factor < 1 or band <= 0:
            raise ValueError("relief factor must be >= 1 and band_km must be > 0")
        if "polygon" in zone:
            poly = Polygon([geo.to_real(*p) for p in zone["polygon"]])
            if not poly.is_valid or poly.is_empty:
                raise ValueError("invalid relief polygon: " + zone["name"])
            x0, z0, x1, z1 = poly.bounds
            sel = (rx >= x0 - band) & (rx <= x1 + band) & (rz >= z0 - band) & (rz <= z1 + band)
            distance = shapely.distance(shapely.points(rx[sel], rz[sel]), poly)
        else:
            x, z = geo.to_real(*zone["center"])
            radius = float(zone["radius_km"]) * 1000
            if not math.isfinite(radius) or radius <= 0:
                raise ValueError("relief radius_km must be > 0")
            sel = np.s_[:]
            distance = np.hypot(rx - x, rz - z) - radius
        t = np.clip(1 - distance / band, 0, 1)
        field[sel] = np.maximum(field[sel], 1 + (factor - 1) * t * t * (3 - 2 * t))
    return field if (field > 1).any() else None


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
    extra = np.zeros(x.shape)
    for c in warp.centers:
        r = np.hypot(x - c.x, z - c.z)
        t = np.clip((r - c.rc) / (c.rt - c.rc), 0.0, 1.0)
        sm = t * t * (3 - 2 * t)
        v = c.s + (BASE - c.s) * sm
        if c.kind == "plaza":
            extra += v - BASE
        else:
            best = np.maximum(best, v)
    return best + extra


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


def load_nmt(nmt_dir, res, emin, nmin, emax, nmax):
    index_path = os.path.join(nmt_dir, "index.json")
    if not os.path.exists(index_path):
        return None
    with open(index_path, encoding="utf-8") as f:
        index = json.load(f)
    f5 = int(round(res / NMT_SHEET_CELL))
    if abs(f5 * NMT_SHEET_CELL - res) > 1e-6 or f5 < 1:
        raise SystemExit("--nmt-res must be a multiple of %.0f m" % NMT_SHEET_CELL)
    sel = [v for v in index.values()
           if v["bounds"][2] > emin and v["bounds"][0] < emax and v["bounds"][3] > nmin and v["bounds"][1] < nmax]
    if not sel:
        return None
    emin = max(emin, min(v["bounds"][0] for v in sel))
    emax = min(emax, max(v["bounds"][2] for v in sel))
    nmin = max(nmin, min(v["bounds"][1] for v in sel))
    nmax = min(nmax, max(v["bounds"][3] for v in sel))
    e_left = math.floor(emin / res) * res
    n_top = math.ceil(nmax / res) * res
    wc = int(math.ceil((emax - e_left) / res))
    hr = int(math.ceil((n_top - nmin) / res))
    acc = np.zeros((hr, wc), dtype=np.float32)
    cnt = np.zeros((hr, wc), dtype=np.float32)
    for v in sel:
        d = np.load(os.path.join(nmt_dir, v["npz"]))
        g = d["h"]
        gc0 = int(round((float(d["e0"]) - e_left) / NMT_SHEET_CELL))
        gr0 = int(round((n_top - float(d["n0"])) / NMT_SHEET_CELL))
        cs, rs = max(0, -gc0), max(0, -gr0)
        ce, re_ = min(g.shape[1], wc * f5 - gc0), min(g.shape[0], hr * f5 - gr0)
        if ce <= cs or re_ <= rs:
            continue
        g = g[rs:re_, cs:ce]
        gc0 += cs
        gr0 += rs
        lc, lr = gc0 % f5, gr0 % f5
        tr = int(math.ceil((g.shape[0] + lr) / f5)) * f5
        tc = int(math.ceil((g.shape[1] + lc) / f5)) * f5
        pad = np.full((tr, tc), np.nan, dtype=np.float32)
        pad[lr:lr + g.shape[0], lc:lc + g.shape[1]] = g
        blk = pad.reshape(tr // f5, f5, tc // f5, f5)
        ok = ~np.isnan(blk)
        r0, c0 = gr0 // f5, gc0 // f5
        acc[r0:r0 + tr // f5, c0:c0 + tc // f5] += np.where(ok, blk, 0.0).sum(axis=(1, 3), dtype=np.float32)
        cnt[r0:r0 + tr // f5, c0:c0 + tc // f5] += ok.sum(axis=(1, 3)).astype(np.float32)
    good = cnt >= NMT_MIN_COVER * f5 * f5
    mos = np.where(good, acc / np.maximum(cnt, 1.0), np.nan)
    print("nmt sheets", len(sel), "mosaic", wc, "x", hr, "at", res, "m, valid %.1f%%" % (100.0 * good.mean()), flush=True)
    return mos, e_left, n_top


def nmt_heights(nmt_dir, res, sigma, rx, rz):
    e = rx + geo.ORIGIN_E
    n = geo.ORIGIN_N - rz
    m = 3.0 * sigma + 2.0 * res
    got = load_nmt(nmt_dir, res, float(e.min()) - m, float(n.min()) - m, float(e.max()) + m, float(n.max()) + m)
    out = np.full(rx.shape, np.nan)
    if got is None:
        return out
    mos, e_left, n_top = got
    valid = ~np.isnan(mos)
    sp = sigma / res
    num = gauss(np.where(valid, mos, 0.0).astype(np.float64), sp)
    den = gauss(valid.astype(np.float64), sp)
    del valid
    hs = np.where(den >= NMT_MIN_COVER, num / np.maximum(den, 1e-9), np.nan)
    del num, den, mos
    cx = (e - e_left) / res - 0.5
    cy = (n_top - n) / res - 0.5
    inside = (cx >= 0) & (cy >= 0) & (cx <= hs.shape[1] - 1.001) & (cy <= hs.shape[0] - 1.001)
    out[inside] = bilinear(hs, cx[inside], cy[inside])
    return out


def terrarium_heights(cache, lat, lon, sigma):
    mos, mx0, my0 = fetch_mosaic(cache, lat, lon)
    m_per_px = 156543.03392 * math.cos(math.radians(float(lat.mean()))) / (2 ** ZOOM)
    mos_s = gauss(mos, sigma / m_per_px)
    px, py = merc_px(lat, lon, ZOOM)
    return bilinear(mos_s, px - mx0, py - my0)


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


BANK_RES = 0.5
BANK_MARGIN = 5
BANK_TILE = 96
BANK_FAR = 99.0
IN_BASE = 0.08
IN_SET = 3.0
IN_SLOPE = 0.35
DEPTH_CAP = 1.0
OUT_BASE = 0.2
OUT_SLOPE = 0.08
OUT_REACH = 4.0
DRY_MIN = 0.75
DRY_MAX = 3.0
BRIDGE_FALL = 1.0
ROAD_FALL = 7.0


def water_triangles(region_dir):
    out = []
    for fn in glob.glob(os.path.join(region_dir, "chunks", "c_*.json.gz")):
        with gzip.open(fn, "rt", encoding="utf-8") as f:
            d = json.load(f)
        ox, oz = d["origin"]
        flat = d.get("layers", {}).get("water", [])
        n = len(flat) // 6 * 6
        if n:
            a = np.asarray(flat[:n], dtype=np.float64).reshape(-1, 6)
            a[:, 0::2] += ox
            a[:, 1::2] += oz
            out.append(a)
    return np.concatenate(out) if out else np.zeros((0, 6))


def signed_distance_grid(tris, gox, goz, cell, w, hh):
    s = int(round(cell / BANK_RES))
    sd = np.full((hh, w), BANK_FAR, dtype=np.float32)
    dry = []
    if len(tris) == 0:
        return sd, np.zeros((0, 2))
    tx = (tris[:, 0::2] - gox) / cell
    tz = (tris[:, 1::2] - goz) / cell
    tx0, tx1, tz0, tz1 = tx.min(1), tx.max(1), tz.min(1), tz.max(1)
    for vz0 in range(0, hh, BANK_TILE):
        for vx0 in range(0, w, BANK_TILE):
            vx1, vz1 = min(w, vx0 + BANK_TILE), min(hh, vz0 + BANK_TILE)
            a0x, a0z = max(0, vx0 - BANK_MARGIN), max(0, vz0 - BANK_MARGIN)
            a1x, a1z = min(w, vx1 + BANK_MARGIN), min(hh, vz1 + BANK_MARGIN)
            sel = np.flatnonzero((tx1 >= a0x) & (tx0 <= a1x - 1) & (tz1 >= a0z) & (tz0 <= a1z - 1))
            if len(sel) == 0:
                continue
            pw, ph = (a1x - a0x - 1) * s + 1, (a1z - a0z - 1) * s + 1
            img = Image.new("L", (pw, ph), 0)
            dr = ImageDraw.Draw(img)
            for k in sel:
                dr.polygon([((tx[k, m] - a0x) * s, (tz[k, m] - a0z) * s) for m in range(3)], fill=255)
            mask = np.asarray(img) > 0
            if not mask.any():
                continue
            if mask.all():
                sdp = np.full(mask.shape, BANK_FAR, dtype=np.float32)
            else:
                din = ndimage.distance_transform_edt(mask)
                dout = ndimage.distance_transform_edt(~mask)
                sdp = np.where(mask, (din - 0.5) * BANK_RES, -(dout - 0.5) * BANK_RES).astype(np.float32)
            r0, c0 = (vz0 - a0z) * s, (vx0 - a0x) * s
            sd[vz0:vz1, vx0:vx1] = sdp[r0:(vz1 - a0z - 1) * s + 1:s, c0:(vx1 - a0x - 1) * s + 1:s]
            band = (sdp > DRY_MIN) & (sdp < DRY_MAX)
            band[:, :c0] = False
            band[:r0, :] = False
            band[:, (vx1 - a0x) * s:] = False
            band[(vz1 - a0z) * s:, :] = False
            band[1::2, :] = False
            band[:, 1::2] = False
            rr, cc = np.nonzero(band)
            if len(rr):
                dry.append(np.stack([a0x + cc / s, a0z + rr / s], 1))
    return sd, (np.concatenate(dry) if dry else np.zeros((0, 2)))


def terrain_tri(h, fx, fz):
    hh, ww = h.shape
    fx = np.clip(fx, 0.0, ww - 1.0001)
    fz = np.clip(fz, 0.0, hh - 1.0001)
    ix = fx.astype(int)
    iz = fz.astype(int)
    tx = fx - ix
    tz = fz - iz
    h00, h10, h01, h11 = h[iz, ix], h[iz, ix + 1], h[iz + 1, ix], h[iz + 1, ix + 1]
    low = tx + tz <= 1.0
    val = np.where(low, h00 + (h10 - h00) * tx + (h01 - h00) * tz, h11 + (h01 - h11) * (1 - tx) + (h10 - h11) * (1 - tz))
    return val, ix, iz, low


def shape_banks(h, level, sd, dry_pts, gox, goz, cell, lines=None, widths=None):
    hh, ww = h.shape
    valid = (level > -500.0) & np.isfinite(level)
    if not valid.any():
        return h
    dist, idx = ndimage.distance_transform_edt(~valid, return_indices=True)
    lf = level[idx[0], idx[1]].astype(np.float64)
    ok = dist <= 8.0
    h = h.astype(np.float64).copy()
    cand = ok & (sd > -OUT_REACH) & (sd < BANK_FAR * 0.5)
    ci = np.flatnonzero(cand.ravel())
    protect = np.zeros(hh * ww, dtype=bool)
    if lines and len(ci):
        pts = shapely.points(gox + (ci % ww) * cell, goz + (ci // ww) * cell)
        tree = shapely.STRtree(lines)
        reach = max(widths) * 0.5 + 1.5
        ip, il = tree.query_nearest(pts, max_distance=reach, all_matches=False)
        dd = shapely.distance(pts[ip], np.array(lines, dtype=object)[il])
        near = dd <= np.array(widths)[il] * 0.5 + 1.5
        protect[ci[ip[near]]] = True
    protect = protect.reshape(hh, ww)
    act = cand & ~protect
    sdf = sd.astype(np.float64)
    depth = np.clip(IN_BASE + IN_SLOPE * sdf, IN_BASE, DEPTH_CAP)
    tgt_in = lf - depth
    lower = act & (sdf > 0.0) & (h > tgt_in)
    setin = act & (sdf > 0.0) & (sdf <= IN_SET) & (h < tgt_in) & (lf - h < 2.5)
    need = lf + OUT_BASE + OUT_SLOPE * (-sdf)
    raise_ = act & (sdf <= 0.0) & (h < need) & (lf - h < 2.0)
    lift = (h - tgt_in)[lower]
    h = np.where(lower | setin, tgt_in, h)
    h = np.where(raise_, need, h)
    nfix = 0
    ndry0 = ndry1 = 0
    if len(dry_pts):
        fx = (dry_pts[:, 0]).copy()
        fz = (dry_pts[:, 1]).copy()
        lp = lf[np.clip(np.rint(fz).astype(int), 0, hh - 1), np.clip(np.rint(fx).astype(int), 0, ww - 1)]
        okp = ok[np.clip(np.rint(fz).astype(int), 0, hh - 1), np.clip(np.rint(fx).astype(int), 0, ww - 1)]
        fx, fz, lp = fx[okp], fz[okp], lp[okp]
        for it in range(4):
            val, ix, iz, low = terrain_tri(h, fx, fz)
            bad = val > lp - 0.04
            if it == 0:
                ndry0 = int(bad.sum())
            if not bad.any():
                break
            ix, iz, low, lpb = ix[bad], iz[bad], low[bad], lp[bad]
            vx = np.where(low[:, None], np.stack([ix, ix + 1, ix], 1), np.stack([ix + 1, ix, ix + 1], 1))
            vz = np.where(low[:, None], np.stack([iz, iz, iz + 1], 1), np.stack([iz + 1, iz + 1, iz], 1))
            for k in range(3):
                free = ~protect[vz[:, k], vx[:, k]]
                tg = lpb[free] - IN_BASE - 0.05 * (it + 1)
                np.minimum.at(h, (vz[free, k], vx[free, k]), tg)
                nfix += int(free.sum())
        val, _, _, _ = terrain_tri(h, fx, fz)
        ndry1 = int((val > lp - 0.04).sum())
    print("banks: candidates", int(cand.sum()), "protected", int((cand & protect).sum()), "lowered", int(lower.sum()),
          "raised", int(raise_.sum()), "lower lift p50/p95/max %.2f/%.2f/%.2f" % ((float(np.median(lift)), float(np.percentile(lift, 95)), float(lift.max())) if lift.size else (0, 0, 0)),
          "dry samples", len(dry_pts), "dry before/after fix", ndry0, ndry1, flush=True)
    return h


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


def limit_slope_var(h, cell, smax, iters=200):
    lim = smax * cell
    dl = lim * math.sqrt(2.0)
    for _ in range(iters):
        prev = h
        m = h.copy()
        m[1:, :] = np.minimum(m[1:, :], h[:-1, :] + lim[1:, :])
        m[:-1, :] = np.minimum(m[:-1, :], h[1:, :] + lim[:-1, :])
        m[:, 1:] = np.minimum(m[:, 1:], h[:, :-1] + lim[:, 1:])
        m[:, :-1] = np.minimum(m[:, :-1], h[:, 1:] + lim[:, :-1])
        m[1:, 1:] = np.minimum(m[1:, 1:], h[:-1, :-1] + dl[1:, 1:])
        m[:-1, :-1] = np.minimum(m[:-1, :-1], h[1:, 1:] + dl[:-1, :-1])
        m[1:, :-1] = np.minimum(m[1:, :-1], h[:-1, 1:] + dl[1:, :-1])
        m[:-1, 1:] = np.minimum(m[:-1, 1:], h[1:, :-1] + dl[:-1, 1:])
        h = m
        if np.abs(h - prev).max() < 1e-4:
            break
    return h


def road_profiles(roads, hgrid, ox, oz, cell, max_grade, step=2.0, wm=None, grades=None):
    nodes = roads["nodes"]
    node_h = [float(sample_grid(hgrid, ox, oz, cell, np.array([n[0]]), np.array([n[1]]))[0]) for n in nodes]
    deg = {}
    for ed in roads["edges"]:
        for k in ("a", "b"):
            deg[ed[k]] = deg.get(ed[k], 0) + 1
    for _ in range(3):
        acc = {}
        for ei, ed in enumerate(roads["edges"]):
            ln = LineString(ed["pts"]).length
            eg = max_grade if grades is None else grades[ei]
            for k, o in (("a", "b"), ("b", "a")):
                acc.setdefault(ed[k], []).append((node_h[ed[o]], ln, eg))
        new = list(node_h)
        for i, lst in acc.items():
            lo = max(hh - eg * ln for hh, ln, eg in lst)
            hi = min(hh + eg * ln for hh, ln, eg in lst)
            if lo <= hi:
                new[i] = min(max(node_h[i], lo), hi)
        node_h = new
    lines, profs, widths = [], [], []
    for ei, ed in enumerate(roads["edges"]):
        g = LineString(ed["pts"])
        ln = g.length
        max_grade_e = max_grade if grades is None else grades[ei]
        n = max(2, int(math.ceil(ln / step)) + 1)
        d = np.linspace(0.0, ln, n)
        pts = shapely.get_coordinates(shapely.line_interpolate_point(g, d))
        hp = sample_grid(hgrid, ox, oz, cell, pts[:, 0], pts[:, 1])
        fl = None
        if wm is not None:
            ov = wm.over_water(pts[:, 0], pts[:, 1])
            if ov.any():
                good = ~ov
                if good.sum() >= 2:
                    ix = np.arange(n)
                    hp[ov] = np.interp(ix[ov], ix[good], hp[good])
                lv = wm.level_at(pts[:, 0], pts[:, 1], ox, oz, cell)
                fl = np.where(ov & (lv > -999.0), lv + 0.8, -np.inf)
        k = max(1, int(round(12.0 / step)))
        if n > 2 * k + 1:
            hp = np.convolve(np.pad(hp, k, mode="edge"), np.ones(2 * k + 1) / (2 * k + 1), mode="valid")
        ha, hb = node_h[ed["a"]], node_h[ed["b"]]
        t = d / max(ln, 1e-6)
        base = ha + (hb - ha) * t
        dev = hp - (hp[0] + (hp[-1] - hp[0]) * t)
        hp = base + dev
        if fl is not None:
            hp = np.maximum(hp, fl)
        for _ in range(4):
            hp[1:] = np.minimum(hp[1:], hp[:-1] + max_grade_e * step)
            hp[1:] = np.maximum(hp[1:], hp[:-1] - max_grade_e * step)
            hp[:-1] = np.minimum(hp[:-1], hp[1:] + max_grade_e * step)
            hp[:-1] = np.maximum(hp[:-1], hp[1:] - max_grade_e * step)
            hp[0], hp[-1] = ha, hb
            if fl is not None:
                hp = np.maximum(hp, fl)
        lines.append(g)
        profs.append((d, hp))
        widths.append(float(ed["w"]))
    return lines, profs, widths


def burn_roads(h, gx, gz, lines, profs, widths, cell, falloff=7.0, fall=None):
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
    gi = cand[idx_p]
    fo = falloff if fall is None else fall.ravel()[gi]
    t = np.clip((dist - half) / fo, 0.0, 1.0)
    wgt = 1.0 - t * t * (3 - 2 * t)
    out[gi] = out[gi] * (1 - wgt) + hr * wgt
    return out.reshape(h.shape)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--region-dir", required=True)
    ap.add_argument("--cell", type=float, default=4.0)
    ap.add_argument("--vscale", type=float, default=0.3)
    ap.add_argument("--real-sigma", type=float, default=None)
    ap.add_argument("--dem", choices=("gugik", "terrarium"), default="gugik")
    ap.add_argument("--nmt-dir", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "cache", "gugik", "nmt5"))
    ap.add_argument("--nmt-res", type=float, default=10.0)
    ap.add_argument("--game-sigma", type=float, default=14.0)
    ap.add_argument("--max-slope", type=float, default=0.07)
    ap.add_argument("--road-grade", type=float, default=0.05)
    ap.add_argument("--relief-config", default=str(RELIEF_CONFIG))
    ap.add_argument("--ref", type=float, default=None, help="shared real height datum for region pieces")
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
    n_fallback = 0
    if args.dem == "gugik":
        sigma = args.real_sigma if args.real_sigma is not None else 50.0
        hflat = nmt_heights(args.nmt_dir, args.nmt_res, sigma, rx, rz)
        miss = np.isnan(hflat)
        n_fallback = int(miss.sum())
        print("dem points", hflat.size, "from gugik", hflat.size - n_fallback, "fallback terrarium", n_fallback, flush=True)
        if n_fallback:
            hflat[miss] = terrarium_heights(cache, lat[miss], lon[miss], TERRARIUM_SIGMA)
    else:
        sigma = args.real_sigma if args.real_sigma is not None else TERRARIUM_SIGMA
        hflat = terrarium_heights(cache, lat, lon, sigma)
        n_fallback = hflat.size
    hreal = hflat.reshape(ch, cw)
    if seam.any():
        good = (~seam).astype(float)
        num = gauss(hreal * good, 2.0)
        den = gauss(good, 2.0)
        hreal = np.where(seam, num / np.maximum(den, 1e-6), hreal)
    print("real height %.1f..%.1f m" % (hreal.min(), hreal.max()), flush=True)
    relief = relief_field(args.relief_config, rx, rz)
    if relief is not None:
        relief = relief.reshape(ch, cw)
        rbase = gauss(hreal, RELIEF_BASE_SIGMA / (cell * cc))
        hreal = rbase + (hreal - rbase) * relief
        print("relief zone: hit %.1f%% max factor %.2f real height %.1f..%.1f m" % (
            100.0 * float((relief > 1).mean()), float(relief.max()), hreal.min(), hreal.max()), flush=True)

    gx, gz = grid_xy(ox, oz, cell, w, hh)
    hreal_f = bilinear(hreal, (gx - ox) / (cell * cc), (gz - oz) / (cell * cc))
    ref = float(np.percentile(hreal_f, 5)) if args.ref is None else args.ref
    print("terrain ref %.3f" % ref, flush=True)
    h = (hreal_f - ref) * args.vscale
    slope_stats(h, cell, "raw")
    h = gauss(h, args.game_sigma / cell)
    slope_stats(h, cell, "smoothed")
    if relief is None:
        h = limit_slope(h, cell, args.max_slope)
    else:
        rfine = bilinear(relief, (gx - ox) / (cell * cc), (gz - oz) / (cell * cc))
        smax = np.minimum(args.max_slope * rfine, max(0.25, args.max_slope))
        h = limit_slope_var(h, cell, smax)
    h = gauss(h, 6.0 / cell)
    slope_stats(h, cell, "limited")

    import water_terrain as wt
    wd = wt.load(args.region_dir)
    wm = None
    if wd is not None:
        h0 = h
        wm = wt.WaterModel(wd, lambda x, z: sample_grid(h0, ox, oz, cell, x, z), limit_slope, bilinear)
        h, level_grid = wm.carve(h0, ox, oz, cell)
        wm.prepare_lakes()
        wm.stats(h, ox, oz, cell)
        inside = None
        slope_stats(h, cell, "carved")
    else:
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

    grades = None
    if relief is not None:
        rmax = float(relief.max())
        grades = []
        for ed in roads["edges"]:
            mx, mz = ed["pts"][len(ed["pts"]) // 2]
            f = float(sample_grid(rfine, ox, oz, cell, np.array([mx]), np.array([mz]))[0])
            t = min(max((f - 1.0) / (rmax - 1.0), 0.0), 1.0)
            cg = RELIEF_ROAD_GRADES.get(ed.get("cls", ""), 0.10)
            grades.append(args.road_grade + (max(cg, args.road_grade) - args.road_grade) * t)
    if wm is not None:
        lines, profs, widths = road_profiles(roads, h0, ox, oz, cell, args.road_grade, wm=wm, grades=grades)
        dl, dp, dw = wm.deck_profiles(h0, ox, oz, cell, lambda x, z: sample_grid(h0, ox, oz, cell, x, z))
        print("road profiles", len(lines), "decks", len(dl), flush=True)
        lines, profs, widths = lines + dl, profs + dp, widths + dw
    else:
        lines, profs, widths = road_profiles(roads, h, ox, oz, cell, args.road_grade, grades=grades)
    sd = dry_pts = None
    if wm is not None:
        tris = water_triangles(args.region_dir)
        sd, dry_pts = signed_distance_grid(tris, ox, oz, cell, w, hh)
        print("[%.0f s] signed distance grid, water triangles" % (time.time() - T0), len(tris), "dry samples", len(dry_pts), flush=True)
    fall = None if sd is None else np.where((sd > 0.0) & (sd < BANK_FAR * 0.5), BRIDGE_FALL, ROAD_FALL)
    h = burn_roads(h, gx, gz, lines, profs, widths, cell, fall=fall)
    if wm is not None:
        h = shape_banks(h, level_grid, sd, dry_pts, ox, oz, cell, lines=lines, widths=widths)
    s = slope_stats(h, cell, "final")

    if args.dem == "gugik" and n_fallback == 0:
        source = SRC_GUGIK
    elif args.dem == "gugik" and n_fallback < rx.size:
        source = SRC_GUGIK + ", fallback " + SRC_TERRARIUM
    else:
        source = SRC_TERRARIUM
    h32 = h.astype("<f4")
    with open(os.path.join(args.region_dir, "height.bin"), "wb") as f:
        f.write(h32.tobytes())
    if wm is not None:
        with open(os.path.join(args.region_dir, "water_level.bin"), "wb") as f:
            f.write(level_grid.astype("<f4").tobytes())
    region["terrain"] = {"file": "height.bin", "origin": [ox, oz], "cell": cell, "w": w, "h": hh,
                         "min": round(float(h.min()), 2), "max": round(float(h.max()), 2),
                         "source": source, "ref": round(ref, 3)}
    if wm is not None:
        region["terrain"]["water"] = {"file": "water_level.bin"}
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
