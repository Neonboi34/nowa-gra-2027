import gzip
import json
import math
import os

import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage
from scipy.spatial import cKDTree
from shapely.geometry import LineString, Polygon
from shapely.ops import unary_union
from shapely.strtree import STRtree

DEPTH = {"river": 1.8, "canal": 1.5, "stream": 0.55, "ditch": 0.3, "pond": 1.2, "oxbow": 1.2, "basin": 1.5,
         "wastewater": 1.5, "lake": 2.5, "reservoir": 2.5}
SLOPE = {"river": 0.5, "canal": 0.5, "stream": 0.6, "ditch": 0.5, "pond": 0.5, "oxbow": 0.5, "basin": 0.5,
         "wastewater": 0.5, "lake": 0.4, "reservoir": 0.4}
RIVERISH = {"river", "canal", "stream", "ditch"}
HW_MIN = 2.9
CARVE_PAD = 2.2
LAKE_GROW = 1.2
FLAT_FRAC = 0.35
FLAT_NARROW = 0.6
BANK_OFF = 2.0
LEVEL_DROP = 0.3
BANK_W = 2.5
BANK_UP = 0.08
SMALL_POND = 80.0
SMALL_PAD = 1.0
BANK_SLOPE = 0.45
LEVEL_NONE = -1000.0
DILATE = 3
MERGE_LEVEL = 0.35
MERGE_GAP = 0.4
MAX_CUT = 1.2
JOIN_BLEND = 30.0


def load(region_dir):
    path = os.path.join(region_dir, "water.json.gz")
    if not os.path.exists(path):
        return None
    with gzip.open(path, "rt", encoding="utf-8") as f:
        return json.load(f)


def resample(pts, ws, step=2.0):
    pts = np.asarray(pts, dtype=float)
    ws = np.asarray(ws, dtype=float)
    seg = np.hypot(np.diff(pts[:, 0]), np.diff(pts[:, 1]))
    keep = np.concatenate([[True], seg > 1e-6])
    pts, ws, seg = pts[keep], ws[keep], seg[keep[1:]]
    if len(pts) < 2:
        return None
    s = np.concatenate([[0.0], np.cumsum(seg)])
    total = float(s[-1])
    if total < 1.0:
        return None
    sn = np.unique(np.concatenate([np.arange(0.0, total, step), [total]]))
    return np.interp(sn, s, pts[:, 0]), np.interp(sn, s, pts[:, 1]), np.interp(sn, s, ws), sn


def smooth(a, k):
    if len(a) < 3:
        return a
    k = min(k, (len(a) - 1) // 2)
    if k < 1:
        return a
    return np.convolve(np.pad(a, k, mode="edge"), np.ones(2 * k + 1) / (2 * k + 1), mode="valid")


class WaterModel:
    def __init__(self, wd, sample, limit_slope, bilinear, log=print):
        self.log = log
        self.sample = sample
        self.limit_slope = limit_slope
        self.bilinear = bilinear
        self.rivers = []
        for r in wd["rivers"]:
            ws = r.get("ws") or [r["w"]] * len(r["pts"])
            rs = resample(r["pts"], ws)
            if rs is None:
                continue
            x, z, w, s = rs
            self.rivers.append({"kind": r["kind"], "x": x, "z": z, "w": w, "s": s, "name": r.get("name", "")})
        self.lakes = []
        for lk in wd["lakes"]:
            try:
                p = Polygon(lk["ring"], lk["holes"])
            except ValueError:
                continue
            if not p.is_valid:
                p = p.buffer(0)
            for q in ([p] if p.geom_type == "Polygon" else list(getattr(p, "geoms", []))):
                if not q.is_empty and q.geom_type == "Polygon" and q.area > 0.5:
                    g = q.buffer(LAKE_GROW, quad_segs=3)
                    self.lakes.append({"kind": lk["kind"], "poly": g if g.geom_type == "Polygon" else q})
        self.decks = wd.get("decks", [])
        self.log("water model: rivers", len(self.rivers), "samples", sum(len(r["x"]) for r in self.rivers),
                 "lakes", len(self.lakes), "decks", len(self.decks), flush=True)

    def lake_levels(self):
        for lk in self.lakes:
            ring = lk["poly"].exterior
            n = int(max(8, min(300, ring.length / 4.0)))
            pts = shapely.get_coordinates(shapely.line_interpolate_point(ring, np.linspace(0, ring.length, n, endpoint=False)))
            h = self.sample(pts[:, 0], pts[:, 1])
            lk["level"] = float(np.percentile(h, 10)) - 0.25

    def merge_lakes(self):
        idx = [i for i, lk in enumerate(self.lakes) if lk["kind"] not in RIVERISH]
        if len(idx) < 2:
            return
        polys = [self.lakes[i]["poly"].buffer(MERGE_GAP) for i in idx]
        tree = STRtree(polys)
        par = list(range(len(idx)))

        def find(a):
            while par[a] != a:
                par[a] = par[par[a]]
                a = par[a]
            return a

        pa, pb = tree.query(polys, predicate="intersects")
        for a, b in zip(pa, pb):
            if a < b and abs(self.lakes[idx[a]]["level"] - self.lakes[idx[b]]["level"]) <= MERGE_LEVEL:
                par[find(int(a))] = find(int(b))
        groups = {}
        for k in range(len(idx)):
            groups.setdefault(find(k), []).append(idx[k])
        drop = set()
        add = []
        for g in groups.values():
            if len(g) < 2:
                continue
            u = unary_union([self.lakes[i]["poly"].buffer(MERGE_GAP) for i in g]).buffer(-MERGE_GAP)
            parts = [u] if u.geom_type == "Polygon" else list(getattr(u, "geoms", []))
            parts = [q for q in parts if q.geom_type == "Polygon" and not q.is_empty and q.area > 0.5]
            if not parts:
                continue
            big = max(g, key=lambda i: self.lakes[i]["poly"].area)
            lev = min(self.lakes[i]["level"] for i in g)
            drop.update(g)
            add += [{"kind": self.lakes[big]["kind"], "poly": q, "level": lev} for q in parts]
        if drop:
            self.lakes = [lk for i, lk in enumerate(self.lakes) if i not in drop] + add
            self.log("merged lakes", len(drop), "->", len(add), flush=True)

    def river_levels(self):
        rv = self.rivers
        lake_polys = [lk["poly"] for lk in self.lakes if lk["kind"] not in RIVERISH]
        lake_tree = STRtree(lake_polys) if lake_polys else None
        lake_lev = np.array([lk["level"] for lk in self.lakes if lk["kind"] not in RIVERISH])
        for r in rv:
            x, z = r["x"], r["z"]
            dx = np.gradient(x)
            dz = np.gradient(z)
            ln = np.maximum(np.hypot(dx, dz), 1e-6)
            tx, tz = dx / ln, dz / ln
            r["tx"], r["tz"] = tx, tz
            off = r["w"] * 0.5 + BANK_OFF
            hl = self.sample(x - tz * off, z + tx * off)
            hr = self.sample(x + tz * off, z - tx * off)
            raw = smooth(np.minimum(hl, hr), 5) - LEVEL_DROP
            if lake_tree is not None and r["kind"] in ("river", "canal"):
                pts = shapely.points(x, z)
                pi, li = lake_tree.query(pts, predicate="within")
                if len(pi):
                    cap = np.full(len(x), np.inf)
                    np.minimum.at(cap, pi, lake_lev[li])
                    raw = np.minimum(raw, cap)
            r["raw"] = raw
            r["lev"] = np.minimum.accumulate(raw)
            r["tgt"] = None
        n = len(rv)
        if n == 0:
            return
        starts = np.array([[r["x"][0], r["z"][0]] for r in rv])
        ends = np.array([[r["x"][-1], r["z"][-1]] for r in rv])
        st_tree = cKDTree(starts)
        prev = [[] for _ in range(n)]
        nxt = [None] * n
        for i in range(n):
            for j in st_tree.query_ball_point(ends[i], 30.0):
                if j != i and (rv[j]["kind"] == rv[i]["kind"] or {rv[j]["kind"], rv[i]["kind"]} <= {"river", "canal"}):
                    prev[j].append(i)
                    nxt[i] = j
                    break
        allx = np.concatenate([r["x"] for r in rv])
        allz = np.concatenate([r["z"] for r in rv])
        owner = np.concatenate([np.full(len(r["x"]), i) for i, r in enumerate(rv)])
        loc = np.concatenate([np.arange(len(r["x"])) for r in rv])
        s_tree = cKDTree(np.stack([allx, allz], 1))
        n_conf = 0
        for i in range(n):
            if nxt[i] is not None:
                continue
            d, k = s_tree.query(ends[i], k=12, distance_upper_bound=8.0)
            for dd, kk in zip(np.atleast_1d(d), np.atleast_1d(k)):
                if not np.isfinite(dd):
                    break
                if owner[kk] != i and loc[kk] < len(rv[owner[kk]]["x"]):
                    rv[i]["tgt"] = (int(owner[kk]), int(loc[kk]))
                    n_conf += 1
                    break
        indeg = [len(p) for p in prev]
        order = [i for i in range(n) if indeg[i] == 0]
        done = set(order)
        head = 0
        while head < len(order):
            i = order[head]
            head += 1
            j = nxt[i]
            if j is not None and j not in done:
                if all(p in done for p in prev[j]):
                    order.append(j)
                    done.add(j)
        order += [i for i in range(n) if i not in done]
        for i in order:
            r = rv[i]
            cap = [rv[p]["lev"][-1] for p in prev[i] if "lev" in rv[p]]
            lev = np.minimum.accumulate(r["raw"])
            if cap:
                lev = np.minimum(lev, min(cap))
            r["lev"] = lev
        for _ in range(3):
            for i in range(n):
                r = rv[i]
                if r["tgt"] is None:
                    continue
                o, k = r["tgt"]
                target = rv[o]["lev"][k]
                lev = np.minimum.accumulate(r["raw"])
                cap = [rv[p]["lev"][-1] for p in prev[i]]
                if cap:
                    lev = np.minimum(lev, min(cap))
                dend = r["s"][-1] - r["s"]
                lev = np.maximum(np.minimum(lev, target + 0.01 * dend), target)
                r["lev"] = lev
        self.conf = n_conf
        self.limit_cut(nxt)

    def limit_cut(self, nxt):
        rv = self.rivers
        cut = np.concatenate([r["raw"] - r["lev"] for r in rv])
        self.log("river cut over %.1f m: samples" % MAX_CUT, int((cut > MAX_CUT).sum()), "of", len(cut),
                 "max %.1f" % cut.max(), flush=True)
        for r in rv:
            r["lev"] = np.maximum(r["lev"], np.minimum(smooth(r["raw"], 8), r["raw"]) - MAX_CUT)
        for i, j in enumerate(nxt):
            if j is None:
                continue
            a, b = rv[i], rv[j]
            m = min(a["lev"][-1], b["lev"][0])
            a["lev"] = a["lev"] + (m - a["lev"][-1]) * np.clip(1.0 - (a["s"][-1] - a["s"]) / JOIN_BLEND, 0.0, 1.0)
            b["lev"] = b["lev"] + (m - b["lev"][0]) * np.clip(1.0 - b["s"] / JOIN_BLEND, 0.0, 1.0)
        for r in rv:
            if r["tgt"] is None:
                continue
            o, k = r["tgt"]
            r["lev"] = r["lev"] + (rv[o]["lev"][k] - r["lev"][-1]) * np.clip(1.0 - (r["s"][-1] - r["s"]) / JOIN_BLEND, 0.0, 1.0)

    def violations(self):
        bad = 0
        for r in self.rivers:
            bad += int((np.diff(r["lev"]) > 1e-6).sum())
        return bad

    def segments(self):
        ax, az, bx, bz, la, lb, hw, kid = [], [], [], [], [], [], [], []
        names = list(DEPTH)
        for r in self.rivers:
            k = names.index(r["kind"])
            ax.append(r["x"][:-1])
            az.append(r["z"][:-1])
            bx.append(r["x"][1:])
            bz.append(r["z"][1:])
            la.append(r["lev"][:-1])
            lb.append(r["lev"][1:])
            hw.append(0.25 * (r["w"][:-1] + r["w"][1:]))
            kid.append(np.full(len(r["x"]) - 1, k))
        cat = lambda a: np.concatenate(a) if a else np.zeros(0)
        self.sg = {"ax": cat(ax), "az": cat(az), "bx": cat(bx), "bz": cat(bz), "la": cat(la), "lb": cat(lb),
                   "hw": cat(hw), "kid": cat(kid).astype(int)}
        self.sg["hweff"] = np.maximum(self.sg["hw"] + CARVE_PAD, HW_MIN)
        self.sg["maxd"] = np.array([DEPTH[names[k]] for k in self.sg["kid"]])
        self.sg["slope"] = np.array([SLOPE[names[k]] for k in self.sg["kid"]])
        c = np.stack([np.stack([self.sg["ax"], self.sg["az"]], 1), np.stack([self.sg["bx"], self.sg["bz"]], 1)], 1)
        self.seg_geoms = shapely.linestrings(c) if len(c) else np.zeros(0, dtype=object)
        self.seg_tree = STRtree(self.seg_geoms) if len(c) else None

    def river_contrib(self, px, pz):
        n = len(px)
        out = {"water": np.zeros(n, dtype=bool), "bed": np.full(n, np.inf), "lev": np.full(n, np.nan),
               "floor": np.full(n, -np.inf)}
        if self.seg_tree is None or n == 0:
            return out
        sg = self.sg
        rmax = float(sg["hweff"].max()) + BANK_W + 0.5
        pi, si = self.seg_tree.query_nearest(shapely.points(px, pz), max_distance=rmax, all_matches=False)
        if len(pi) == 0:
            return out
        ax, az, bx, bz = sg["ax"][si], sg["az"][si], sg["bx"][si], sg["bz"][si]
        dx, dz = bx - ax, bz - az
        l2 = np.maximum(dx * dx + dz * dz, 1e-9)
        t = np.clip(((px[pi] - ax) * dx + (pz[pi] - az) * dz) / l2, 0.0, 1.0)
        a = np.hypot(px[pi] - (ax + t * dx), pz[pi] - (az + t * dz))
        lev = sg["la"][si] + t * (sg["lb"][si] - sg["la"][si])
        hwe = sg["hweff"][si]
        wat = a < hwe
        frac = np.where(hwe < 4.0, FLAT_NARROW, FLAT_FRAC)
        depth = sg["maxd"][si] * np.clip((hwe - a) / (hwe - frac * hwe), 0.0, 1.0)
        bank = (~wat) & (a <= hwe + BANK_W)
        out["lev"][pi] = lev
        out["water"][pi] = wat
        out["bed"][pi[wat]] = (lev - depth)[wat]
        out["floor"][pi[bank]] = (lev + BANK_UP)[bank]
        return out

    def lake_contrib(self, px, pz, riv_near):
        n = len(px)
        out = {"water": np.zeros(n, dtype=bool), "bed": np.full(n, np.inf), "lev": np.full(n, np.nan),
               "floor": np.full(n, -np.inf)}
        if not self.lakes or n == 0:
            return out
        polys = np.array([lk["poly"] for lk in self.lakes], dtype=object)
        bounds = shapely.boundary(polys)
        kinds = [lk["kind"] for lk in self.lakes]
        maxd = np.array([DEPTH[k] for k in kinds])
        slope = np.array([SLOPE[k] for k in kinds])
        pad = np.array([SMALL_PAD if lk["poly"].area < SMALL_POND and k not in RIVERISH else 0.0 for lk, k in zip(self.lakes, kinds)])
        lev_poly = np.array([lk["level"] for lk in self.lakes])
        riverish = np.array([k in RIVERISH for k in kinds])
        tree = STRtree(polys)
        pts = shapely.points(px, pz)
        pi, li = tree.query(pts, predicate="within")
        d_eff = np.full(n, -np.inf)
        lid = np.full(n, -1)
        if len(pi):
            dist = shapely.distance(pts[pi], bounds[li])
            dd = dist + pad[li]
            best = np.full(n, -np.inf)
            np.maximum.at(best, pi, dd)
            sel = dd >= best[pi] - 1e-9
            d_eff[pi[sel]] = dd[sel]
            lid[pi[sel]] = li[sel]
        outside = np.flatnonzero(lid < 0)
        bank_e = np.full(n, np.inf)
        if len(outside):
            rm = float(pad.max()) + BANK_W + 0.5
            qi, qj = tree.query_nearest(pts[outside], max_distance=rm, all_matches=False)
            if len(qi):
                oi = outside[qi]
                dist = shapely.distance(pts[oi], polys[qj])
                inpad = dist < pad[qj]
                d_eff[oi[inpad]] = (pad[qj] - dist)[inpad]
                lid[oi[inpad]] = qj[inpad]
                bk = ~inpad & (dist - pad[qj] <= BANK_W)
                bank_e[oi[bk]] = (dist - pad[qj])[bk]
                out["lev"][oi[bk]] = lev_poly[qj[bk]]
                out["floor"][oi[bk]] = lev_poly[qj[bk]] + BANK_UP
        wat = lid >= 0
        li_ = lid[wat]
        lev = lev_poly[li_].copy()
        rv_lev = riv_near[wat]
        use_riv = riverish[li_] & np.isfinite(rv_lev)
        lev[use_riv] = rv_lev[use_riv]
        out["water"][wat] = True
        out["lev"][wat] = lev
        out["bed"][wat] = lev - np.minimum(maxd[li_], slope[li_] * d_eff[wat])
        return out

    def carve(self, h0, ox, oz, cell):
        hh, ww = h0.shape
        self.lake_levels()
        self.merge_lakes()
        self.river_levels()
        self.segments()
        img = Image.new("L", (ww, hh), 0)
        dr = ImageDraw.Draw(img)
        for lk in self.lakes:
            p = lk["poly"]
            dr.polygon([((x - ox) / cell, (z - oz) / cell) for x, z in p.exterior.coords], fill=255)
        for r in self.rivers:
            hwmax = float(np.max(np.maximum(r["w"] * 0.5, HW_MIN)))
            dr.line([((x - ox) / cell, (z - oz) / cell) for x, z in zip(r["x"], r["z"])], fill=255,
                    width=int(math.ceil(2.0 * hwmax / cell)) + 3)
        rad = int(math.ceil((BANK_W + SMALL_PAD + 2.0) / cell)) + 1
        cand_img = np.asarray(img.filter(ImageFilter.MaxFilter(2 * rad + 1))) > 0
        ci = np.flatnonzero(cand_img.ravel())
        gx = ox + (ci % ww) * cell
        gz = oz + (ci // ww) * cell
        self.log("water cells candidate", len(ci), flush=True)
        rc = self.river_contrib(gx, gz)
        near_lev = np.full(len(ci), np.nan)
        allx = np.concatenate([r["x"] for r in self.rivers]) if self.rivers else np.zeros(0)
        if len(allx):
            allz = np.concatenate([r["z"] for r in self.rivers])
            allv = np.concatenate([r["lev"] for r in self.rivers])
            d, k = cKDTree(np.stack([allx, allz], 1)).query(np.stack([gx, gz], 1), distance_upper_bound=60.0)
            ok = np.isfinite(d)
            near_lev[ok] = allv[k[ok]]
        lc = self.lake_contrib(gx, gz, near_lev)
        water = rc["water"] | lc["water"]
        bed = np.minimum(rc["bed"], lc["bed"])
        lev = np.where(lc["water"] & np.isfinite(lc["lev"]), lc["lev"], np.where(rc["water"], rc["lev"], np.nan))
        floor = np.maximum(rc["floor"], lc["floor"])
        h = h0.copy().ravel()
        hc = h[ci]
        low = water & (bed < hc)
        hc = np.where(low, bed, hc)
        h[ci] = hc
        h = h.reshape(hh, ww)
        h = self.limit_slope(h, cell, BANK_SLOPE)
        hf = h.ravel()
        bank = (~water) & np.isfinite(floor)
        hf[ci[bank]] = np.maximum(hf[ci[bank]], floor[bank])
        h = -self.limit_slope(-hf.reshape(hh, ww), cell, BANK_SLOPE)
        wmask = np.zeros(hh * ww, dtype=bool)
        wmask[ci[water]] = True
        lg = np.full(hh * ww, LEVEL_NONE, dtype=np.float32)
        lg[ci[water]] = lev[water].astype(np.float32)
        wmask = wmask.reshape(hh, ww)
        lg = lg.reshape(hh, ww)
        if wmask.any():
            dist, idx = ndimage.distance_transform_edt(~wmask, return_indices=True)
            near = lg[idx[0], idx[1]]
            lg = np.where(dist <= DILATE, near, LEVEL_NONE).astype(np.float32)
        self.level_grid = lg
        self.wmask = wmask
        bk = np.zeros(hh * ww, dtype=bool)
        bk[ci[bank & (floor < np.inf)]] = True
        self.bankmask = bk.reshape(hh, ww)
        return h, lg

    def stats(self, h, ox, oz, cell):
        km = {}
        for r in self.rivers:
            km[r["kind"]] = km.get(r["kind"], 0.0) + float(r["s"][-1]) / 1000.0
        print("water: cells", int(self.wmask.sum()), "level cells", int((self.level_grid > LEVEL_NONE).sum()),
              "river km", {k: round(v, 1) for k, v in km.items()}, "confluences", getattr(self, "conf", 0),
              "monotonicity violations", self.violations(), flush=True)
        for kind in ("river", "canal", "stream", "ditch"):
            ds = []
            for r in self.rivers:
                if r["kind"] != kind:
                    continue
                gxs, gzs = (r["x"] - ox) / cell, (r["z"] - oz) / cell
                ins = (gxs >= 1) & (gzs >= 1) & (gxs <= h.shape[1] - 2) & (gzs <= h.shape[0] - 2)
                hs = self.bilinear(h, gxs[ins], gzs[ins])
                ds.append(r["lev"][ins] - hs)
            d = np.concatenate(ds) if ds else np.zeros(0)
            if len(d):
                print("  centre depth", kind, "n", len(d), "p5/p50/p95/min %.2f %.2f %.2f %.2f" % tuple(np.percentile(d, [5, 50, 95, 0])), flush=True)
        gz_, gx_ = np.gradient(h, cell)
        s = np.hypot(gx_, gz_)
        if self.bankmask.any():
            print("  bank slope p50 %.3f p95 %.3f max %.3f" % (np.percentile(s[self.bankmask], 50), np.percentile(s[self.bankmask], 95),
                                                                 s[self.bankmask].max()), flush=True)

    def over_water(self, px, pz, margin=1.0):
        out = np.zeros(len(px), dtype=bool)
        if len(px) == 0:
            return out
        pts = shapely.points(px, pz)
        if self.seg_tree is not None:
            rmax = float(self.sg["hw"].max()) + margin
            pi, si = self.seg_tree.query_nearest(pts, max_distance=rmax, all_matches=False)
            if len(pi):
                sg = self.sg
                ax, az, bx, bz = sg["ax"][si], sg["az"][si], sg["bx"][si], sg["bz"][si]
                dx, dz = bx - ax, bz - az
                l2 = np.maximum(dx * dx + dz * dz, 1e-9)
                t = np.clip(((px[pi] - ax) * dx + (pz[pi] - az) * dz) / l2, 0.0, 1.0)
                a = np.hypot(px[pi] - (ax + t * dx), pz[pi] - (az + t * dz))
                out[pi[a < sg["hw"][si] + margin]] = True
        if self.lake_tree is not None:
            pi, li = self.lake_tree.query(pts, predicate="dwithin", distance=margin)
            out[pi] = True
        return out

    def prepare_lakes(self):
        polys = np.array([lk["poly"] for lk in self.lakes], dtype=object)
        self.lake_tree = STRtree(polys) if len(polys) else None

    def level_at(self, px, pz, ox, oz, cell):
        ix = np.clip(np.rint((px - ox) / cell).astype(int), 0, self.level_grid.shape[1] - 1)
        iz = np.clip(np.rint((pz - oz) / cell).astype(int), 0, self.level_grid.shape[0] - 1)
        return self.level_grid[iz, ix]

    def deck_profiles(self, h0, ox, oz, cell, sample, step=2.0):
        lines, profs, widths = [], [], []
        for x0, z0, x1, z1, w in self.decks:
            ln = math.hypot(x1 - x0, z1 - z0)
            if ln < 1.0:
                continue
            n = max(2, int(math.ceil(ln / step)) + 1)
            t = np.linspace(0.0, 1.0, n)
            xs = x0 + (x1 - x0) * t
            zs = z0 + (z1 - z0) * t
            ha = float(sample(np.array([x0 - (x1 - x0) / ln * 3.0]), np.array([z0 - (z1 - z0) / ln * 3.0]))[0])
            hb = float(sample(np.array([x1 + (x1 - x0) / ln * 3.0]), np.array([z1 + (z1 - z0) / ln * 3.0]))[0])
            hp = ha + (hb - ha) * t
            lv = self.level_at(xs, zs, ox, oz, cell)
            hp = np.where(lv > LEVEL_NONE + 1.0, np.maximum(hp, lv + 0.8), hp)
            lines.append(LineString([(x0, z0), (x1, z1)]))
            profs.append((t * ln, hp))
            widths.append(float(w))
        return lines, profs, widths
