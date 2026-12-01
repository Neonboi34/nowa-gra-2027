import argparse
import io
import json
import math
import os
import re
import sys
import time
import unicodedata

import requests
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CACHE = os.path.join(HERE, "cache")
LANDMARKS = os.path.join(ROOT, "tools", "osm", "cache", "south", "landmarks.json")
UA = "ref-fetch/0.1 (reference images; python-requests)"
COMMONS = "https://commons.wikimedia.org/w/api.php"
WIKIDATA = "https://www.wikidata.org/w/api.php"
ORTO = "https://mapy.geoportal.gov.pl/wss/service/PZGIK/ORTO/WMS/HighResolution"
VIEW_PROPS = ["P18", "P8592", "P8517", "P3451"]
SKIP_WORDS = ("map", "plan", "coat of arms", "herb", "logo", "signature", "podpis", "tablica", "plaque")
EVENT_RE = re.compile(r"festiwal|festival|konkurs|jury|koncert|concert|konferencj|conference|portrait|portret|mecz|match|wystaw|exhibition|obchody|ceremon|parade|parada", re.I)

S = requests.Session()
S.headers["User-Agent"] = UA


def _wait(r, i):
    ra = r.headers.get("Retry-After", "")
    t = float(ra) if ra.replace(".", "", 1).isdigit() else 4.0 * (2 ** i)
    time.sleep(min(max(t, 3.0), 60.0))


def _get(url, params, timeout):
    r = None
    for i in range(6):
        r = S.get(url, params=params, timeout=timeout)
        if r.status_code == 429 or r.status_code >= 500:
            _wait(r, i)
            continue
        r.raise_for_status()
        time.sleep(0.4)
        return r
    r.raise_for_status()


def get_json(url, params):
    return _get(url, params, 60).json()


def get_bytes(url, params=None):
    return _get(url, params, 120).content


def safe(label, fn, *args):
    try:
        return fn(*args)
    except Exception as ex:
        print("warning:", label, "failed:", ex)
        return []


def slugify(s):
    s = unicodedata.normalize("NFKD", s.replace("ł", "l").replace("Ł", "L"))
    s = "".join(c for c in s if not unicodedata.combining(c))
    s = re.sub(r"[^A-Za-z0-9]+", "_", s).strip("_").lower()
    return s[:60] or "place"


def load_landmark(key, path):
    items = json.load(open(path, encoding="utf-8"))["elements"]
    k = key.lower()
    for it in items:
        if it["osm"].lower() == k or it.get("wikidata", "").lower() == k:
            return it
    hits = [it for it in items if k in it["name"].lower()]
    if not hits:
        sys.exit("landmark not found: " + key)
    if len(hits) > 1:
        print("several matches, taking the best scored:", [(h["osm"], h["name"]) for h in hits[:8]])
    return hits[0]


def wikidata_info(qid):
    d = get_json(WIKIDATA, {"action": "wbgetentities", "ids": qid, "props": "claims|labels",
                            "languages": "pl|en", "format": "json"})
    e = d["entities"][qid]
    c = e.get("claims", {})

    def vals(p):
        return [x["mainsnak"].get("datavalue", {}).get("value") for x in c.get(p, [])]

    files = []
    for p in VIEW_PROPS:
        for v in vals(p):
            if isinstance(v, str):
                files.append(("wikidata " + p, "File:" + v))
    cat = next((v for v in vals("P373") if isinstance(v, str)), "")
    coord = next((v for v in vals("P625") if isinstance(v, dict)), None)
    label = e.get("labels", {}).get("pl", e.get("labels", {}).get("en", {})).get("value", qid)
    ll = (coord["latitude"], coord["longitude"]) if coord else None
    return label, files, cat, ll


def category_files(cat, limit, depth=1):
    out = []
    todo = [("Category:" + cat, 0)]
    seen = set()
    while todo and len(out) < limit * 3:
        title, lv = todo.pop(0)
        if title in seen:
            continue
        seen.add(title)
        d = get_json(COMMONS, {"action": "query", "list": "categorymembers", "cmtitle": title,
                               "cmtype": "file|subcat", "cmlimit": 200, "format": "json"})
        for m in d.get("query", {}).get("categorymembers", []):
            if m["ns"] == 6:
                out.append(("category " + title[9:], m["title"]))
            elif m["ns"] == 14 and lv < depth and not re.search(r"interior|wnętrz|people|events", m["title"], re.I) and not EVENT_RE.search(m["title"]):
                todo.append((m["title"], lv + 1))
    return out


def geo_files(lat, lon, radius, limit):
    d = get_json(COMMONS, {"action": "query", "list": "geosearch", "gscoord": f"{lat}|{lon}",
                           "gsradius": int(min(radius, 10000)), "gslimit": min(limit, 500),
                           "gsnamespace": 6, "format": "json"})
    return [("geo %d m" % g["dist"], g["title"]) for g in d.get("query", {}).get("geosearch", [])]


def search_files(text, limit):
    d = get_json(COMMONS, {"action": "query", "list": "search", "srsearch": text, "srnamespace": 6,
                           "srlimit": min(limit, 50), "format": "json"})
    return [("search", s["title"]) for s in d.get("query", {}).get("search", [])]


def strip_html(s):
    return re.sub(r"<[^>]+>", "", s or "").strip()


def image_infos(titles, width):
    out = {}
    for i in range(0, len(titles), 40):
        d = get_json(COMMONS, {"action": "query", "prop": "imageinfo", "titles": "|".join(titles[i:i + 40]),
                               "iiprop": "url|size|mime|extmetadata", "iiurlwidth": width, "format": "json"})
        norm = {n["to"]: n["from"] for n in d.get("query", {}).get("normalized", [])}
        for p in d.get("query", {}).get("pages", {}).values():
            ii = (p.get("imageinfo") or [None])[0]
            if not ii:
                continue
            md = ii.get("extmetadata", {})
            out[norm.get(p["title"], p["title"])] = {
                "title": p["title"], "mime": ii.get("mime", ""), "w": ii.get("width", 0), "h": ii.get("height", 0),
                "thumb": ii.get("thumburl", ii.get("url")), "page": ii.get("descriptionurl", ""),
                "author": strip_html(md.get("Artist", {}).get("value", ""))[:120],
                "license": md.get("LicenseShortName", {}).get("value", ""),
                "date": strip_html(md.get("DateTimeOriginal", {}).get("value", ""))[:40],
                "desc": strip_html(md.get("ImageDescription", {}).get("value", ""))[:200],
            }
    return out


def ortho(lat, lon, half_m, px, out_path, ring=None):
    dlat = half_m / 111320.0
    dlon = half_m / (111320.0 * math.cos(math.radians(lat)))
    s, n, w, e = lat - dlat, lat + dlat, lon - dlon, lon + dlon
    data = get_bytes(ORTO, {"SERVICE": "WMS", "REQUEST": "GetMap", "VERSION": "1.3.0", "LAYERS": "Raster",
                            "STYLES": "", "CRS": "EPSG:4326", "BBOX": f"{s},{w},{n},{e}", "WIDTH": px,
                            "HEIGHT": px, "FORMAT": "image/jpeg"})
    img = Image.open(io.BytesIO(data)).convert("RGB")
    dr = ImageDraw.Draw(img)
    if ring:
        pts = [((lo - w) / (e - w) * px, (n - la) / (n - s) * px) for la, lo in ring]
        dr.line(pts + pts[:1], fill=(255, 40, 40), width=2)
    m_per_px = 2 * half_m / px
    bar = 50 if half_m > 120 else 20
    bl = bar / m_per_px
    dr.rectangle([10, px - 28, 18 + bl, px - 8], fill=(0, 0, 0))
    dr.line([14, px - 14, 14 + bl, px - 14], fill=(255, 255, 255), width=3)
    dr.text((18, px - 27), f"{bar} m", fill=(255, 255, 255))
    dr.text((px - 30, 8), "N", fill=(255, 255, 255))
    img.save(out_path, quality=90)
    return {"bbox_lat_lon": [s, w, n, e], "m_per_px": round(m_per_px, 3)}


def contact_sheet(paths, labels, out_path, cols=4, cw=420, ch=315):
    rows = max(1, math.ceil(len(paths) / cols))
    sheet = Image.new("RGB", (cols * cw, rows * ch), (24, 24, 24))
    dr = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("arial.ttf", 13)
    except OSError:
        font = ImageFont.load_default()
    for i, (p, lab) in enumerate(zip(paths, labels)):
        im = Image.open(p).convert("RGB")
        im.thumbnail((cw - 6, ch - 22))
        x, y = (i % cols) * cw, (i // cols) * ch
        sheet.paste(im, (x + (cw - im.width) // 2, y + 20 + (ch - 22 - im.height) // 2))
        dr.text((x + 4, y + 4), lab[:60], fill=(255, 230, 120), font=font)
    sheet.save(out_path, quality=88)


def main():
    ap = argparse.ArgumentParser(description="Fetch reference photos and an orthophoto of a real place.")
    ap.add_argument("--landmark", default="", help="OSM id (w123), wikidata id or name part from landmarks.json")
    ap.add_argument("--landmarks", default=LANDMARKS)
    ap.add_argument("--wikidata", default="")
    ap.add_argument("--latlon", default="", help="lat,lon")
    ap.add_argument("--search", default="", help="Commons full-text search")
    ap.add_argument("--category", default="", help="Commons category name without 'Category:'")
    ap.add_argument("--name", default="")
    ap.add_argument("--radius", type=float, default=120, help="geosearch radius in metres")
    ap.add_argument("--ortho", type=float, default=0, help="orthophoto half size in metres, 0 = auto, -1 = none")
    ap.add_argument("--ortho-px", type=int, default=1400)
    ap.add_argument("--max", type=int, default=16)
    ap.add_argument("--width", type=int, default=960)
    ap.add_argument("--no-photos", action="store_true")
    ap.add_argument("--keep-interior", action="store_true")
    a = ap.parse_args()

    name, qid, cat, ll, ring = a.name, a.wikidata, a.category, None, None
    lm = None
    if a.landmark:
        lm = load_landmark(a.landmark, a.landmarks)
        name = name or lm["name"] or lm["osm"]
        qid = qid or lm.get("wikidata", "")
        ll = (lm["center"]["lat"], lm["center"]["lon"])
        ring = lm.get("ring")
    if a.latlon:
        ll = tuple(float(v) for v in a.latlon.split(","))
    cands = []
    if qid:
        label, files, wcat, wll = wikidata_info(qid)
        name = name or label
        cat = cat or wcat
        ll = ll or wll
        cands += files
    if not name:
        name = a.search or cat or (f"{ll[0]:.5f}_{ll[1]:.5f}" if ll else "")
    if not name:
        sys.exit("give --landmark, --wikidata, --latlon, --search or --category")
    out = os.path.join(CACHE, slugify(name))
    os.makedirs(out, exist_ok=True)
    index = {"name": name, "wikidata": qid, "category": cat, "latlon": ll, "osm": lm["osm"] if lm else "",
             "fetched": time.strftime("%Y-%m-%d"), "note": "Reference only. Not for use as game assets.",
             "photos": []}

    if ll and a.ortho >= 0:
        half = a.ortho
        if half == 0:
            half = 150.0
            if ring:
                ys = [p[0] for p in ring]
                xs = [p[1] for p in ring]
                ext = max((max(ys) - min(ys)) * 111320.0,
                          (max(xs) - min(xs)) * 111320.0 * math.cos(math.radians(ll[0])))
                half = max(60.0, ext * 0.9)
        info = ortho(ll[0], ll[1], half, a.ortho_px, os.path.join(out, "ortho.jpg"), ring)
        index["ortho"] = dict(info, file="ortho.jpg", source="GUGiK ORTO WMS HighResolution",
                              license="Geoportal.gov.pl, free reuse (Prawo geodezyjne art. 40a)")
        print("ortho", info)

    if not a.no_photos:
        if cat:
            cands += safe("category", category_files, cat, a.max)
        if a.search:
            cands += safe("search", search_files, a.search, a.max * 2)
        if ll:
            cands += safe("geosearch", geo_files, ll[0], ll[1], a.radius, a.max * 3)
        seen, uniq, stems = set(), [], {}
        for src, t in cands:
            if t in seen:
                continue
            seen.add(t)
            stem = re.sub(r"[\s_\-,()]*\d+[\s_\-()]*$", "", os.path.splitext(t)[0]).lower()
            stems[stem] = stems.get(stem, 0) + 1
            if stems[stem] > 2:
                continue
            low = t.lower()
            if any(wd in low for wd in SKIP_WORDS) or EVENT_RE.search(t):
                continue
            if not a.keep_interior and re.search(r"interior|wnętrz|wnetrz|inside", low):
                continue
            uniq.append((src, t))
        infos = safe("imageinfo", image_infos, [t for _, t in uniq[: a.max * 3]], a.width) or {}
        paths, labels = [], []
        for src, t in uniq:
            if len(paths) >= a.max:
                break
            ii = infos.get(t)
            if not ii or ii["mime"] not in ("image/jpeg", "image/png", "image/webp") or not ii["thumb"]:
                continue
            fn = "p%02d.jpg" % len(paths)
            try:
                data = get_bytes(ii["thumb"])
                Image.open(io.BytesIO(data)).convert("RGB").save(os.path.join(out, fn), quality=88)
            except Exception as ex:
                print("skip", t, ex)
                continue
            paths.append(os.path.join(out, fn))
            labels.append("%d %s" % (len(paths) - 1, t[5:]))
            index["photos"].append(dict(ii, file=fn, found_by=src))
        if paths:
            contact_sheet(paths, labels, os.path.join(out, "sheet.jpg"))
        print("photos", len(paths), "of", len(uniq), "candidates")

    json.dump(index, open(os.path.join(out, "index.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("saved", out)


if __name__ == "__main__":
    main()
