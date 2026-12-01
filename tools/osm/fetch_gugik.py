import argparse
import gzip
import json
import math
import os
import re
import sys
import threading
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
import zipfile
from concurrent.futures import ThreadPoolExecutor, as_completed

import numpy as np
from shapely.geometry import Polygon
from shapely.ops import unary_union

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo

WFS = ("https://mapy.geoportal.gov.pl/wss/service/PZGIK/NumerycznyModelTerenuEVRF2007/WFS/Skorowidze"
       "?SERVICE=WFS&VERSION=2.0.0&REQUEST=GetFeature&TYPENAMES=gugik:SkorowidzNMT{year}"
       "&COUNT={count}&STARTINDEX={start}&BBOX={nmin:.1f},{emin:.1f},{nmax:.1f},{emax:.1f},urn:ogc:def:crs:EPSG::2180")
YEARS = range(2018, 2027)
PAGE = 1000
LOD1_URL = "https://integracja.gugik.gov.pl/Budynki3D/pobierz.php?plik=powiaty/lod1/{teryt}_gml.zip"
NS_G = "{http://www.gugik.gov.pl}"
NS_GML = "{http://www.opengis.net/gml/3.2}"
CRS_1992 = "PL-1992"
CRS_2000_PREFIX = "PL-2000:S"
ZONES_2000 = (5, 6, 7, 8)
K0_2000 = 0.999923
COVERED_SKIP = 0.99
BLOCK = 5
MIN_VALID = 0.4

POSLIST = re.compile(r"<gml:posList[^>]*>([^<]*)</gml:posList>")
BUILDING = re.compile(r"<bldg:Building\b.*?</bldg:Building>", re.S)
BUILDING_ID = re.compile(r'name="buildingId">\s*<gen:value>([^<]*)</gen:value>')
LOWER = re.compile(r"<gml:lowerCorner>([^<]*)</gml:lowerCorner>")
UPPER = re.compile(r"<gml:upperCorner>([^<]*)</gml:upperCorner>")


def http_get(url, timeout=120, retries=3):
    last = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "terrain-builder"})
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return r.read()
        except Exception as e:
            last = e
            time.sleep(2.0 * (attempt + 1))
    raise RuntimeError("download failed: %s (%s)" % (url, last))


def http_save(url, dest, timeout=180, retries=3):
    last = None
    part = dest + ".part"
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "terrain-builder"})
            with urllib.request.urlopen(req, timeout=timeout) as r, open(part, "wb") as f:
                while True:
                    buf = r.read(1 << 20)
                    if not buf:
                        break
                    f.write(buf)
            os.replace(part, dest)
            return
        except Exception as e:
            last = e
            time.sleep(2.0 * (attempt + 1))
    if os.path.exists(part):
        os.remove(part)
    raise RuntimeError("download failed: %s (%s)" % (url, last))


def bbox_en(bbox, margin):
    s, w, n, e = bbox
    es, ns = [], []
    for lat in (s, n):
        for lon in (w, e):
            pe, pn = geo.puwg92(lat, lon)
            es.append(pe)
            ns.append(pn)
    return min(es) - margin, min(ns) - margin, max(es) + margin, max(ns) + margin


def query_index(year, emin, nmin, emax, nmax):
    out = []
    start = 0
    while True:
        data = http_get(WFS.format(year=year, count=PAGE, start=start, nmin=nmin, emin=emin, nmax=nmax, emax=emax))
        root = ET.fromstring(data)
        if root.tag.endswith("ExceptionReport"):
            raise RuntimeError("WFS error: " + data[:300].decode("utf-8", "replace"))
        returned = int(root.get("numberReturned", "0"))
        for m in root:
            for f in m:
                rec = {"godlo": f.findtext(NS_G + "godlo", "").strip(),
                       "year": int(f.findtext(NS_G + "akt_rok", "0") or 0),
                       "format": f.findtext(NS_G + "format", "").strip(),
                       "res": f.findtext(NS_G + "char_przestrz", "").strip(),
                       "crs": f.findtext(NS_G + "uklad_xy", "").strip(),
                       "poly": polygon_en(f),
                       "url": f.findtext(NS_G + "url_do_pobrania", "").strip()}
                if rec["godlo"] and rec["url"]:
                    out.append(rec)
        start += returned
        if returned < PAGE:
            break
    return out


def polygon_en(feature):
    node = feature.find(".//" + NS_GML + "posList")
    if node is None or not node.text:
        return []
    v = [float(x) for x in node.text.split()]
    return [(v[i + 1], v[i]) for i in range(0, len(v) - 1, 2)]


def zone_2000(crs):
    if crs.startswith(CRS_2000_PREFIX):
        try:
            z = int(crs[len(CRS_2000_PREFIX):])
        except ValueError:
            return None
        return z if z in ZONES_2000 else None
    return None


def tm_params(crs):
    if crs == CRS_1992:
        return geo._LON0, geo._K0, geo._FE, geo._FN
    z = zone_2000(crs)
    return math.radians(3.0 * z), K0_2000, z * 1000000.0 + 500000.0, 0.0


def tm_forward(lat, lon, prm):
    lon0, k0, fe, fn = prm
    p = np.radians(lat)
    l = np.radians(lon)
    sp, cp, tp = np.sin(p), np.cos(p), np.tan(p)
    n = geo._A / np.sqrt(1.0 - geo._E2 * sp * sp)
    t = tp * tp
    c = geo._EP2 * cp * cp
    a = (l - lon0) * cp
    m = geo._A * (geo._M1 * p - geo._M2 * np.sin(2 * p) + geo._M3 * np.sin(4 * p) - geo._M4 * np.sin(6 * p))
    x = k0 * n * (a + (1 - t + c) * a ** 3 / 6.0 + (5 - 18 * t + t * t + 72 * c - 58 * geo._EP2) * a ** 5 / 120.0)
    y = k0 * (m + n * tp * (a * a / 2.0 + (5 - t + 9 * c + 4 * c * c) * a ** 4 / 24.0
                            + (61 - 58 * t + t * t + 600 * c - 330 * geo._EP2) * a ** 6 / 720.0))
    return fe + x, fn + y


def tm_inverse(e, n, prm):
    lon0 = prm[0]
    lat = np.full(e.shape, 52.0)
    lon = np.full(e.shape, math.degrees(lon0))
    d = 1e-5
    for _ in range(8):
        x0, y0 = tm_forward(lat, lon, prm)
        x1, y1 = tm_forward(lat + d, lon, prm)
        x2, y2 = tm_forward(lat, lon + d, prm)
        a, b = (x1 - x0) / d, (x2 - x0) / d
        c, dd = (y1 - y0) / d, (y2 - y0) / d
        ex, ey = e - x0, n - y0
        det = a * dd - b * c
        lat = lat + (dd * ex - b * ey) / det
        lon = lon + (-c * ex + a * ey) / det
    return lat, lon


def convert(e, n, src, dst):
    lat, lon = tm_inverse(e, n, tm_params(src))
    return tm_forward(lat, lon, tm_params(dst))


def format_rank(fmt):
    if fmt == "ARC/INFO ASCII GRID":
        return 2
    if fmt == "ASCII XYZ GRID":
        return 1
    return 0


def choose_sheets(records, crs_ok):
    best = {}
    for r in records:
        rank = format_rank(r["format"])
        if rank == 0 or not crs_ok(r["crs"]) or not r["res"].startswith("1.00"):
            continue
        key = (rank, r["year"])
        cur = best.get(r["godlo"])
        if cur is None or key > cur[0]:
            best[r["godlo"]] = (key, r)
    return {g: v[1] for g, v in best.items()}


def plan_sheets(records):
    s92 = choose_sheets(records, lambda c: c == CRS_1992)
    s00 = choose_sheets(records, lambda c: zone_2000(c) is not None)
    polys = []
    for r in s92.values():
        if len(r["poly"]) >= 4:
            g = Polygon(r["poly"])
            polys.append(g if g.is_valid else g.buffer(0))
    covered = unary_union(polys) if polys else Polygon()
    needed = {}
    for godlo, r in s00.items():
        if len(r["poly"]) < 4:
            needed[godlo] = r
            continue
        g = Polygon(r["poly"])
        if not g.is_valid:
            g = g.buffer(0)
        if g.area <= 0 or g.difference(covered).area / g.area > 1.0 - COVERED_SKIP:
            needed[godlo] = r
    merged = dict(s92)
    merged.update(needed)
    return merged, len(s92), len(s00), len(needed)


def parse_asc(text):
    head = {}
    pos = 0
    while True:
        end = text.index("\n", pos)
        parts = text[pos:end].split()
        if len(parts) != 2 or not parts[0][0].isalpha():
            break
        head[parts[0].lower()] = float(parts[1])
        pos = end + 1
    ncols, nrows = int(head["ncols"]), int(head["nrows"])
    cell = head["cellsize"]
    nodata = head.get("nodata_value", -9999.0)
    if "xllcenter" in head:
        ec0 = head["xllcenter"]
        nc_last = head["yllcenter"]
    else:
        ec0 = head["xllcorner"] + cell / 2.0
        nc_last = head["yllcorner"] + cell / 2.0
    grid = np.array(text[pos:].split(), dtype=np.float32).reshape(nrows, ncols)
    grid[grid == np.float32(nodata)] = np.nan
    return grid, ec0, nc_last + (nrows - 1) * cell, cell


def parse_xyz(text):
    arr = np.array(text.split(), dtype=np.float64).reshape(-1, 3)
    emin, emax = arr[:, 0].min(), arr[:, 0].max()
    nmin, nmax = arr[:, 1].min(), arr[:, 1].max()
    ncols = int(round(emax - emin)) + 1
    nrows = int(round(nmax - nmin)) + 1
    grid = np.full((nrows, ncols), np.nan, dtype=np.float32)
    ci = np.rint(arr[:, 0] - emin).astype(int)
    ri = np.rint(nmax - arr[:, 1]).astype(int)
    grid[ri, ci] = arr[:, 2]
    grid[grid < -500.0] = np.nan
    return grid, emin, nmax, 1.0


def block_mean(grid, ec0, nc0):
    c0 = int(math.floor(ec0 / BLOCK))
    r0 = int(math.floor(nc0 / BLOCK))
    lead_c = int(math.floor(ec0 - c0 * BLOCK + 1e-6))
    lead_r = int(math.ceil((r0 + 1) * BLOCK - nc0 - 1e-6)) - 1
    rows, cols = grid.shape
    tr = int(math.ceil((rows + lead_r) / BLOCK)) * BLOCK
    tc = int(math.ceil((cols + lead_c) / BLOCK)) * BLOCK
    pad = np.full((tr, tc), np.nan, dtype=np.float32)
    pad[lead_r:lead_r + rows, lead_c:lead_c + cols] = grid
    blk = pad.reshape(tr // BLOCK, BLOCK, tc // BLOCK, BLOCK)
    valid = ~np.isnan(blk)
    cnt = valid.sum(axis=(1, 3))
    tot = np.where(valid, blk, 0.0).sum(axis=(1, 3), dtype=np.float64)
    out = np.where(cnt >= MIN_VALID * BLOCK * BLOCK, tot / np.maximum(cnt, 1), np.nan).astype(np.float32)
    return out, float(c0 * BLOCK), float((r0 + 1) * BLOCK)


def safe_name(godlo):
    return re.sub(r"[^A-Za-z0-9._-]", "_", godlo)


def read_raw(rec, raw):
    try:
        if raw.endswith(".zip"):
            with zipfile.ZipFile(raw) as z:
                names = [n for n in z.namelist() if not n.endswith("/")]
                text = z.read(names[0]).decode("ascii", "replace")
        else:
            with open(raw, "r", encoding="ascii", errors="replace") as f:
                text = f.read()
    finally:
        os.remove(raw)
    if rec["format"] == "ASCII XYZ GRID":
        return parse_xyz(text)
    return parse_asc(text)


def resample_to_1992(h, e0, n0, crs):
    ph, pw = h.shape
    ee = np.concatenate([np.linspace(e0, e0 + pw * BLOCK, 17), np.full(17, e0), np.full(17, e0 + pw * BLOCK),
                         np.linspace(e0, e0 + pw * BLOCK, 17)])
    nn = np.concatenate([np.full(17, n0), np.linspace(n0, n0 - ph * BLOCK, 17), np.linspace(n0, n0 - ph * BLOCK, 17),
                         np.full(17, n0 - ph * BLOCK)])
    ce, cn = convert(ee, nn, crs, CRS_1992)
    c0 = int(math.floor(ce.min() / BLOCK))
    c1 = int(math.ceil(ce.max() / BLOCK))
    r0 = int(math.floor(cn.min() / BLOCK))
    r1 = int(math.ceil(cn.max() / BLOCK))
    cols = (np.arange(c0, c1) + 0.5) * BLOCK
    rows = r1 * BLOCK - (np.arange(r1 - r0) + 0.5) * BLOCK
    ge, gn = np.meshgrid(cols, rows)
    se, sn = convert(ge.ravel(), gn.ravel(), CRS_1992, crs)
    fx = ((se - e0) / BLOCK - 0.5).reshape(ge.shape)
    fy = ((n0 - sn) / BLOCK - 0.5).reshape(ge.shape)
    inside = (fx >= -0.5) & (fy >= -0.5) & (fx <= pw - 0.5) & (fy <= ph - 0.5)
    fx = np.clip(fx, 0.0, pw - 1.001)
    fy = np.clip(fy, 0.0, ph - 1.001)
    ix = np.floor(fx).astype(int)
    iy = np.floor(fy).astype(int)
    tx = fx - ix
    ty = fy - iy
    num = np.zeros(ge.shape)
    den = np.zeros(ge.shape)
    for dy, dx, w in ((0, 0, (1 - tx) * (1 - ty)), (0, 1, tx * (1 - ty)), (1, 0, (1 - tx) * ty), (1, 1, tx * ty)):
        v = h[iy + dy, ix + dx]
        ok = ~np.isnan(v)
        num += np.where(ok, v, 0.0) * w
        den += np.where(ok, w, 0.0)
    out = np.where(inside & (den >= 0.5), num / np.maximum(den, 1e-9), np.nan).astype(np.float32)
    keep_r = np.flatnonzero(~np.isnan(out).all(axis=1))
    keep_c = np.flatnonzero(~np.isnan(out).all(axis=0))
    if keep_r.size == 0 or keep_c.size == 0:
        return out[:1, :1], float(c0 * BLOCK), float(r1 * BLOCK)
    out = out[keep_r[0]:keep_r[-1] + 1, keep_c[0]:keep_c[-1] + 1]
    return out, float((c0 + keep_c[0]) * BLOCK), float((r1 - keep_r[0]) * BLOCK)


def process_sheet(rec, nmt_dir, raw_dir):
    name = safe_name(rec["godlo"])
    npz = os.path.join(nmt_dir, name + ".npz")
    raw = os.path.join(raw_dir, name + ("_" + os.path.basename(rec["url"])))
    http_save(rec["url"], raw)
    grid, ec0, nc0, cell = read_raw(rec, raw)
    if abs(cell - 1.0) > 1e-6:
        raise RuntimeError("unexpected cell size %s in %s" % (cell, rec["godlo"]))
    h, e0, n0 = block_mean(grid, ec0, nc0)
    del grid
    if rec["crs"] != CRS_1992:
        h, e0, n0 = resample_to_1992(h, e0, n0, rec["crs"])
    tmp = npz + ".tmp.npz"
    np.savez(tmp, h=h, e0=np.float64(e0), n0=np.float64(n0), cell=np.float64(BLOCK),
             year=np.int64(rec["year"]), url=np.str_(rec["url"]), crs=np.str_(rec["crs"]))
    os.replace(tmp, npz)
    return name


def rebuild_index(nmt_dir):
    path = os.path.join(nmt_dir, "index.json")
    old = {}
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            old = json.load(f)
    index = {}
    for fn in sorted(os.listdir(nmt_dir)):
        if not fn.endswith(".npz") or fn.endswith(".tmp.npz"):
            continue
        stem = fn[:-4]
        with np.load(os.path.join(nmt_dir, fn)) as d:
            shape = d["h"].shape
            e0, n0 = float(d["e0"]), float(d["n0"])
            prev = old.get(stem, {})
            index[stem] = {"year": int(d["year"]) if "year" in d.files else prev.get("year", 0),
                           "url": str(d["url"]) if "url" in d.files else prev.get("url", ""),
                           "crs": str(d["crs"]) if "crs" in d.files else CRS_1992,
                           "npz": fn,
                           "bounds": [e0, n0 - shape[0] * BLOCK, e0 + shape[1] * BLOCK, n0]}
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(index, f, separators=(",", ":"))
    os.replace(tmp, path)
    return index


def fetch_nmt(args, bbox):
    emin, nmin, emax, nmax = bbox_en(bbox, args.margin_m)
    nmt_dir = os.path.join(args.cache, "nmt5")
    raw_dir = os.path.join(args.cache, "raw")
    os.makedirs(nmt_dir, exist_ok=True)
    os.makedirs(raw_dir, exist_ok=True)
    records = []
    for year in YEARS:
        got = query_index(year, emin, nmin, emax, nmax)
        print("index %d: %d records" % (year, len(got)), flush=True)
        records.extend(got)
    sheets, n92, n00, n00_needed = plan_sheets(records)
    print("sheets for bbox: %d (PL-1992 %d, PL-2000 %d of %d needed) (E %.0f..%.0f N %.0f..%.0f)" %
          (len(sheets), n92, n00_needed, n00, emin, emax, nmin, nmax), flush=True)
    todo = [rec for godlo, rec in sorted(sheets.items())
            if not os.path.exists(os.path.join(nmt_dir, safe_name(godlo) + ".npz"))]
    print("cached %d, to download %d" % (len(sheets) - len(todo), len(todo)), flush=True)
    failures = []
    done = 0
    t0 = time.time()
    try:
        with ThreadPoolExecutor(max_workers=args.workers) as ex:
            futs = {ex.submit(process_sheet, rec, nmt_dir, raw_dir): rec["godlo"] for rec in todo}
            for fut in as_completed(futs):
                godlo = futs[fut]
                try:
                    fut.result()
                except Exception as e:
                    failures.append((godlo, str(e)))
                    print("FAILED", godlo, e, flush=True)
                    continue
                done += 1
                if done % 20 == 0 or done == len(todo):
                    print("%d/%d sheets, %.1f s per sheet wall" % (done, len(todo), (time.time() - t0) / done), flush=True)
    finally:
        index = rebuild_index(nmt_dir)
    area = 0.0
    for godlo in sheets:
        b = index.get(safe_name(godlo), {}).get("bounds")
        if b:
            area += (b[2] - b[0]) * (b[3] - b[1]) / 1e6
    print("nmt summary: %d sheets, %.0f km2 bounds, %d downloaded, %d failures" % (len(sheets), area, done, len(failures)), flush=True)
    for godlo, msg in failures:
        print("  failure", godlo, msg)
    return len(failures)


def building_record(text, env_box):
    rings = []
    for m in POSLIST.finditer(text):
        v = np.array(m.group(1).split(), dtype=np.float64)
        if v.size >= 12 and v.size % 3 == 0:
            rings.append(v.reshape(-1, 3))
    if not rings:
        return None
    zmin = min(float(r[:, 2].min()) for r in rings)
    zmax = max(float(r[:, 2].max()) for r in rings)
    polys = []
    for r in rings:
        if r[:, 2].max() - r[:, 2].min() < 0.02 and abs(float(r[0, 2]) - zmin) < 0.02:
            p = Polygon(r[:, :2])
            if not p.is_valid:
                p = p.buffer(0)
            if not p.is_empty:
                polys.append(p)
    if not polys:
        return None
    u = unary_union(polys)
    if u.geom_type != "Polygon":
        parts = [g for g in getattr(u, "geoms", []) if g.geom_type == "Polygon"]
        if not parts:
            return None
        u = max(parts, key=lambda g: g.area)
    height = zmax - zmin
    if u.area < 4.0 or height <= 0.0:
        return None
    c = u.centroid
    if not (env_box[0] <= c.x <= env_box[2] and env_box[1] <= c.y <= env_box[3]):
        return None
    m = BUILDING_ID.search(text)
    bid = m.group(1) if m else ""
    ring = [round(float(v), 1) for xy in list(u.exterior.coords)[:-1] for v in xy]
    return [bid, round(c.x, 1), round(c.y, 1), round(u.area, 1), round(height, 1), round(zmin, 1), ring]


def fetch_lod1(args, bbox):
    lod_dir = os.path.join(args.cache, "lod1")
    os.makedirs(lod_dir, exist_ok=True)
    env_box = bbox_en(bbox, args.margin_m)
    buildings = []
    seen = set()
    for teryt in [t.strip() for t in args.lod1.split(",") if t.strip()]:
        zp = os.path.join(lod_dir, "%s_gml.zip" % teryt)
        if not os.path.exists(zp):
            print("downloading lod1", teryt, flush=True)
            http_save(LOD1_URL.format(teryt=teryt), zp, timeout=300)
        n0 = len(buildings)
        with zipfile.ZipFile(zp) as z:
            for name in z.namelist():
                if not name.lower().endswith(".gml"):
                    continue
                text = z.read(name).decode("utf-8", "replace")
                lo, up = LOWER.search(text), UPPER.search(text)
                if lo and up:
                    a, b = [float(v) for v in lo.group(1).split()[:2]], [float(v) for v in up.group(1).split()[:2]]
                    if b[0] < env_box[0] or a[0] > env_box[2] or b[1] < env_box[1] or a[1] > env_box[3]:
                        continue
                for m in BUILDING.finditer(text):
                    rec = building_record(m.group(0), env_box)
                    if rec is None:
                        continue
                    key = rec[0] or (rec[1], rec[2])
                    if key in seen:
                        continue
                    seen.add(key)
                    buildings.append(rec)
        print("lod1 %s: %d buildings kept" % (teryt, len(buildings) - n0), flush=True)
    out = os.path.join(args.cache, "lod1_%s.json.gz" % args.name)
    with gzip.open(out, "wt", encoding="utf-8") as f:
        json.dump({"crs": "EPSG:2180", "source": "GUGiK LoD1 3D building models", "buildings": buildings},
                  f, separators=(",", ":"))
    if buildings:
        hs = np.array([b[4] for b in buildings])
        print("lod1 total %d buildings, height min %.1f p10 %.1f p50 %.1f p90 %.1f max %.1f" %
              ((len(buildings), hs.min()) + tuple(np.percentile(hs, [10, 50, 90])) + (hs.max(),)), flush=True)
    print("wrote", out, flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bbox", required=True)
    ap.add_argument("--margin-m", type=float, default=2000.0)
    ap.add_argument("--cache", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "cache", "gugik"))
    ap.add_argument("--nmt", action="store_true")
    ap.add_argument("--lod1", default="")
    ap.add_argument("--name", default="region")
    ap.add_argument("--workers", type=int, default=4)
    args = ap.parse_args()
    bbox = [float(v) for v in args.bbox.split(",")]
    os.makedirs(args.cache, exist_ok=True)
    bad = 0
    if args.nmt:
        bad += fetch_nmt(args, bbox)
    if args.lod1:
        fetch_lod1(args, bbox)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
