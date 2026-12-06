import argparse
import collections
import gzip
import json
import math
import os

import numpy as np
import shapely
from shapely.geometry import LineString, Polygon, box
from shapely.ops import polygonize, unary_union

MINOR = {"residential", "service", "unclassified", "living_street"}


def components(pairs):
    par = {}

    def find(x):
        while par.setdefault(x, x) != x:
            par[x] = par[par[x]]
            x = par[x]
        return x

    for a, b in pairs:
        par[find(a)] = find(b)
    return len({find(x) for x in list(par)})


def width(p):
    return 2.0 * shapely.maximum_inscribed_circle(p, 0.5).length


def blocks_of(lines, win):
    return [p for p in polygonize(unary_union(lines)) if p.within(win.buffer(60.0))]


def cover(region_dir, win, half):
    size = 256.0
    x0, z0, x1, z1 = win.bounds
    tris = {"road": [], "sidewalk": []}
    blds = []
    for cx in range(int(math.floor(x0 / size)), int(math.floor(x1 / size)) + 1):
        for cz in range(int(math.floor(z0 / size)), int(math.floor(z1 / size)) + 1):
            fn = os.path.join(region_dir, "chunks", "c_%d_%d.json.gz" % (cx, cz))
            if not os.path.exists(fn):
                continue
            with gzip.open(fn, "rt", encoding="utf-8") as fh:
                d = json.load(fh)
            ox, oz = d["origin"]
            for k in tris:
                a = np.asarray(d["layers"].get(k, []), dtype=float).reshape(-1, 3, 2)
                a[:, :, 0] += ox
                a[:, :, 1] += oz
                for t in a:
                    if t[:, 0].max() >= x0 and t[:, 0].min() <= x1 and t[:, 1].max() >= z0 and t[:, 1].min() <= z1:
                        pg = Polygon(t)
                        if pg.area > 1e-6:
                            tris[k].append(pg)
            for b in d["buildings"]:
                r = np.asarray(b["r"], dtype=float).reshape(-1, 2) + (ox, oz)
                if len(r) >= 3 and win.contains(Polygon(r).centroid):
                    blds.append(Polygon(r))
    u = {k: unary_union(v).intersection(win) if v else Polygon() for k, v in tris.items()}
    ub = unary_union(blds).intersection(win) if blds else Polygon()
    total = unary_union([u["road"], u["sidewalk"], ub])
    A = win.area
    ha = A / 1e4
    return ("road %.1f%% sidewalk %.1f%% buildings %.1f%% (%d, %.1f/ha) all %.1f%%" % (
        100 * u["road"].area / A, 100 * u["sidewalk"].area / A, 100 * ub.area / A, len(blds), len(blds) / ha, 100 * total.area / A))


def summary(ws):
    if len(ws) == 0:
        return "no blocks"
    return "width p25/med/p75 %.0f/%.0f/%.0f m" % (np.percentile(ws, 25), np.median(ws), np.percentile(ws, 75))


def prune(E, G, win, target):
    alive = set(E)
    base = components([(E[j]["a"], E[j]["b"]) for j in alive])
    removed = 0.0
    while True:
        blocks = blocks_of([G[i] for i in alive], win)
        if not blocks:
            break
        ws = [width(b) for b in blocks]
        done = False
        for bi in np.argsort(ws):
            if ws[bi] >= target:
                break
            bnd = blocks[bi].boundary
            cand = sorted((i for i in alive if E[i]["cls"] in MINOR
                           and G[i].buffer(0.6).intersection(bnd).length > 0.5 * G[i].length), key=lambda i: G[i].length)
            for i in cand:
                rest = [(E[j]["a"], E[j]["b"]) for j in alive if j != i]
                deg = collections.Counter(x for ab in rest for x in ab)
                if deg[E[i]["a"]] == 0 or deg[E[i]["b"]] == 0 or components(rest) > base:
                    continue
                alive.discard(i)
                removed += G[i].intersection(win).length
                done = True
                break
            if done:
                break
        if not done:
            break
    return alive, removed


def main():
    ap = argparse.ArgumentParser(description="Street density and block widths around places; optional greedy pruning simulation.")
    ap.add_argument("region_dir")
    ap.add_argument("places", nargs="+", help="name:half_size_m, e.g. 'Bielsk Podlaski:220'")
    ap.add_argument("--cover", action="store_true", help="share of the window covered by roads, sidewalks and buildings from chunks")
    ap.add_argument("--prune", type=float, default=0.0, help="simulate pruning to this block width (m)")
    a = ap.parse_args()
    roads = json.load(open(os.path.join(a.region_dir, "roads.json"), encoding="utf-8"))
    region = json.load(open(os.path.join(a.region_dir, "region.json"), encoding="utf-8"))
    pos = {p["name"]: p["pos"] for p in region["places"]}
    for spec in a.places:
        name, half = spec.rsplit(":", 1)
        half = float(half)
        cx, cz = pos[name]
        win = box(cx - half, cz - half, cx + half, cz + half)
        E = {i: e for i, e in enumerate(roads["edges"]) if LineString(e["pts"]).intersects(win)}
        G = {i: LineString(E[i]["pts"]) for i in E}
        km2 = (2 * half) ** 2 / 1e6
        tot = sum(G[i].intersection(win).length for i in E)
        ws = np.array([width(b) for b in blocks_of(list(G.values()), win)])
        print("%s: %.0f km/km2, blocks %d, %s, under 45 m %.0f%%" % (
            name, tot / km2 / 1000, len(ws), summary(ws), 100 * (ws < 45).mean() if len(ws) else 0))
        if a.cover:
            print("   cover: " + cover(a.region_dir, win, half))
        if a.prune > 0:
            alive, removed = prune(E, G, win, a.prune)
            ws2 = np.array([width(b) for b in blocks_of([G[i] for i in alive], win)])
            print("   pruned %.0f%% length (%d edges): %s" % (100 * removed / max(tot, 1), len(E) - len(alive), summary(ws2)))


if __name__ == "__main__":
    main()
