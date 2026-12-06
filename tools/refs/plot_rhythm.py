import argparse
import math
import os
import sys
import time

import requests
from shapely import wkt
from shapely.geometry import LineString, Point

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "osm"))
from geo import puwg92

UA = {"User-Agent": "ref-fetch/0.1"}
OVERPASS = "https://overpass-api.de/api/interpreter"
ULDK = "https://uldk.gugik.gov.pl/"


def longest_street(lat, lon, rad, classes):
    q = f'[out:json][timeout:60];way(around:{rad},{lat},{lon})[highway~"^({classes})$"];out geom;'
    for i in range(4):
        r = requests.post(OVERPASS, data={"data": q}, headers=UA, timeout=90)
        if r.status_code == 200 and r.text.startswith("{"):
            break
        time.sleep(5 + 10 * i)
    here = Point(*puwg92(lat, lon))
    best = None
    for w in r.json()["elements"]:
        pts = [puwg92(g["lat"], g["lon"]) for g in w["geometry"]]
        if len(pts) > 1:
            ln = LineString(pts)
            key = (round(ln.distance(here) / 25.0), -ln.length)
            if best is None or key < best[2]:
                best = (ln, w.get("tags", {}).get("highway", ""), key)
    return best[:2] if best else None


def parcel_at(x, y):
    r = requests.get(ULDK, params={"request": "GetParcelByXY", "xy": f"{x:.1f},{y:.1f},2180", "result": "id,geom_wkt"},
                     headers=UA, timeout=30).text.strip().split("\n")
    if r[0] != "0" or len(r) < 2 or "|" not in r[1]:
        return None, None
    pid, g = r[1].split("|", 1)
    return pid, wkt.loads(g.split(";", 1)[1])


def q(vals, f):
    return vals[min(len(vals) - 1, int(len(vals) * f))]


def main():
    ap = argparse.ArgumentParser(description="Measure real plot rhythm along the street closest to a point (ULDK parcels).")
    ap.add_argument("lat", type=float)
    ap.add_argument("lon", type=float)
    ap.add_argument("--radius", type=int, default=400)
    ap.add_argument("--classes", default="secondary|tertiary|unclassified|residential")
    ap.add_argument("--step", type=float, default=8.0)
    ap.add_argument("--offset", type=float, default=22.0)
    ap.add_argument("--max-length", type=float, default=900.0)
    a = ap.parse_args()
    found = longest_street(a.lat, a.lon, a.radius, a.classes)
    if not found:
        sys.exit("no street found")
    line, hw = found
    print("street", hw, "length %.0f m" % line.length)
    seen = {}
    cx, cy = puwg92(a.lat, a.lon)
    mid = line.project(Point(cx, cy))
    s = max(0.0, mid - a.max_length * 0.5)
    end = min(line.length, mid + a.max_length * 0.5)
    while s < end:
        p = line.interpolate(s)
        p2 = line.interpolate(min(s + 1.0, line.length))
        dx, dy = p2.x - p.x, p2.y - p.y
        ln = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / ln, dx / ln
        for side in (1, -1):
            try:
                pid, poly = parcel_at(p.x + nx * a.offset * side, p.y + ny * a.offset * side)
            except Exception:
                continue
            if pid is None or pid in seen:
                continue
            band = a.offset + 4.0
            mrr = poly.minimum_rotated_rectangle
            xs, ys = mrr.exterior.coords.xy
            e1 = math.hypot(xs[1] - xs[0], ys[1] - ys[0])
            e2 = math.hypot(xs[2] - xs[1], ys[2] - ys[1])
            seen[pid] = (poly.intersection(line.buffer(band)).area / band, poly.area, max(e1, e2))
            time.sleep(0.15)
        s += a.step
    if not seen:
        sys.exit("no parcels")
    fr = sorted(v[0] for v in seen.values() if v[1] < 20000)
    ar = sorted(v[1] for v in seen.values())
    lg = sorted(v[2] for v in seen.values())
    print("parcels", len(seen))
    print("frontage m p25/med/p75: %.0f / %.0f / %.0f" % (q(fr, 0.25), q(fr, 0.5), q(fr, 0.75)))
    print("area m2 median %.0f, p75 %.0f" % (q(ar, 0.5), q(ar, 0.75)))
    print("long side median %.0f m" % q(lg, 0.5))


if __name__ == "__main__":
    main()
