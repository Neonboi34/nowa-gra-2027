import sys, os, json, gzip, glob, math
import numpy as np, shapely
from shapely.geometry import LineString, Polygon, Point
from shapely.strtree import STRtree
from collections import Counter
rd = sys.argv[1]
reg = json.load(open(os.path.join(rd, "region.json"), encoding="utf-8"))
rj = json.load(open(os.path.join(rd, "roads.json"), encoding="utf-8"))
B = []
for f in glob.glob(os.path.join(rd, "chunks", "*.json.gz")):
    c = json.loads(gzip.decompress(open(f, "rb").read()))
    ox, oz = c["origin"]
    for b in c["buildings"]:
        r = b["r"]
        B.append((b["k"], [(r[i] + ox, r[i + 1] + oz) for i in range(0, len(r), 2)], b["h"]))
print("buildings", len(B), Counter(k for k, _, _ in B).most_common())
edges = [e for e in rj["edges"] if not e.get("rb")]
lines = [LineString(e["pts"]) for e in edges]
lt = STRtree(lines)
polys = [Polygon(r) for _, r, _ in B]
cent = shapely.points([(p.centroid.x, p.centroid.y) for p in polys])
idx, dist = lt.query_nearest(cent, return_distance=True, all_matches=False)
ei = np.zeros(len(B), dtype=int); ei[idx[0]] = idx[1]
dd = np.zeros(len(B)); dd[idx[0]] = dist
bad_al, n_al = Counter(), Counter()
far = Counter()
for i, (k, r, h) in enumerate(B):
    if k == "landmark" or len(r) != 4:
        continue
    e0 = (r[1][0] - r[0][0], r[1][1] - r[0][1])
    a_b = math.atan2(e0[1], e0[0])
    diff = math.pi
    for j in lt.query(cent[i].buffer(dd[i] + 12.0)):
        ln = lines[j]
        t = ln.project(cent[i])
        p0 = ln.interpolate(max(0, t - 2)); p1 = ln.interpolate(min(ln.length, t + 2))
        a_r = math.atan2(p1.y - p0.y, p1.x - p0.x)
        diff = min(diff, abs(((a_b - a_r) + math.pi / 4) % (math.pi / 2) - math.pi / 4))
    if dd[i] < 40:
        n_al[k] += 1
        if math.degrees(diff) > 10:
            bad_al[k] += 1
    w = edges[ei[i]]["w"]
    if dd[i] - w / 2 > 30:
        far[k] += 1
print("misaligned >10deg to every road within nearest+12 m (bld within 40m of road):", {k: "%d/%d %.0f%%" % (bad_al[k], n_al[k], 100 * bad_al[k] / max(1, n_al[k])) for k in n_al})
print("far from any road (>30m from curb):", dict(far))
bt = STRtree(polys)
cov = Counter(); tot = Counter()
cen = [(c["pos"], c["core"], c["kind"]) for c in reg["centers"]]
def zone(x, z):
    best = 0.0
    for (gx, gz), rg, kind in cen:
        d = math.hypot(x - gx, z - gz)
        if d < rg:
            best = max(best, (1 - d / rg) * {"city": 1.0, "town": 0.5}.get(kind, 0.25))
    return "core" if best > 0.55 else "mid" if best > 0.25 else "outer" if best > 0 else "none"
for e, ln in zip(edges, lines):
    if e["cls"] not in ("residential", "tertiary", "secondary", "unclassified", "primary") or ln.length < 20:
        continue
    for t in np.arange(5, ln.length - 5, 6.0):
        p0 = ln.interpolate(t); p1 = ln.interpolate(min(ln.length, t + 1))
        a = math.atan2(p1.y - p0.y, p1.x - p0.x)
        for s in (-1, 1):
            o0, o1 = e["w"] / 2 + 2.5, e["w"] / 2 + 2.5 + 12.0
            nx, nz = -math.sin(a) * s, math.cos(a) * s
            q = LineString([(p0.x + nx * o0, p0.y + nz * o0), (p0.x + nx * o1, p0.y + nz * o1)])
            zn = zone(p0.x + nx * 8.0, p0.y + nz * 8.0)
            if zn == "none":
                continue
            tot[zn] += 1
            hit = bt.query(q, predicate="intersects")
            if len(hit):
                cov[zn] += 1
print("street frontage covered (building within 12 m behind sidewalk):", {z: "%.0f%% of %d" % (100 * cov[z] / tot[z], tot[z]) for z in tot})
