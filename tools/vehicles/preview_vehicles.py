import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, "cache")
SS = 2
MAX_W = 2000
LIGHT = np.array([-0.35, 0.85, -0.4])
LIGHT = LIGHT / np.linalg.norm(LIGHT)


def load(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def tri_array(entry):
    a = np.array(entry["tris"], dtype=np.float64)
    pts = a[:, :9].reshape(-1, 3, 3)
    cols = a[:, 9:12]
    return pts, cols


def view_basis(yaw_deg, pitch_deg):
    yaw = math.radians(yaw_deg)
    pit = math.radians(pitch_deg)
    c_dir = np.array([math.sin(yaw) * math.cos(pit), math.sin(pit), -math.cos(yaw) * math.cos(pit)])
    d = -c_dir
    up = np.array([0.0, 1.0, 0.0])
    u = up - np.dot(up, d) * d
    u /= np.linalg.norm(u)
    r = np.cross(d, u)
    r /= np.linalg.norm(r)
    return r, u, d


def project(pts, mode, basis):
    if mode == "top":
        sx = pts[..., 0]
        sy = pts[..., 2]
        depth = -pts[..., 1]
        d = np.array([0.0, -1.0, 0.0])
    else:
        r, u, d = basis
        sx = pts @ r
        sy = -(pts @ u)
        depth = pts @ d
    return sx, sy, depth, d


def render(pts, cols, mode, basis, scale, w, h, ox, oy):
    W = w * SS
    H = h * SS
    zb = np.full((H, W), np.inf)
    img = np.empty((H, W, 3), dtype=np.float64)
    img[:] = (58, 62, 66)
    sx, sy, depth, d = project(pts, mode, basis)
    a = pts[:, 0]
    b = pts[:, 1]
    c = pts[:, 2]
    n = np.cross(c - a, b - a)
    ln = np.linalg.norm(n, axis=1)
    ok = ln > 1e-9
    nn = np.zeros_like(n)
    nn[ok] = n[ok] / ln[ok, None]
    vis = ok & (nn @ (-d) > 0.0)
    lam = 0.55 + 0.45 * np.clip(nn @ LIGHT, 0.0, None)
    px = (sx * scale + ox) * SS
    py = (sy * scale + oy) * SS
    for i in np.nonzero(vis)[0]:
        x0 = int(max(0, math.floor(px[i].min())))
        x1 = int(min(W - 1, math.ceil(px[i].max())))
        y0 = int(max(0, math.floor(py[i].min())))
        y1 = int(min(H - 1, math.ceil(py[i].max())))
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        ax, ay = px[i, 0], py[i, 0]
        bx, by = px[i, 1], py[i, 1]
        cx, cy = px[i, 2], py[i, 2]
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-12:
            continue
        l1 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / den
        l2 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / den
        l3 = 1.0 - l1 - l2
        eps = -0.02
        m = (l1 >= eps) & (l2 >= eps) & (l3 >= eps)
        if not m.any():
            continue
        z = l1 * depth[i, 0] + l2 * depth[i, 1] + l3 * depth[i, 2]
        sub = zb[y0:y1 + 1, x0:x1 + 1]
        upd = m & (z < sub - 1e-5)
        if not upd.any():
            continue
        sub[upd] = z[upd]
        col = np.clip(cols[i] * lam[i] * 255.0, 0, 255)
        img[y0:y1 + 1, x0:x1 + 1][upd] = col
    out = Image.fromarray(img.astype(np.uint8), "RGB")
    return out.resize((w, h), Image.LANCZOS)


VIEWS = [(45.0, 38.0), (225.0, 38.0)]


def main():
    dump = os.path.join(CACHE, "dump.json")
    only = None
    px_m = 0.0
    suffix = ""
    for a in sys.argv[1:]:
        if a.startswith("--only="):
            only = a[7:].split(",")
            suffix = "_sel"
        elif a.startswith("--scale="):
            px_m = float(a[8:])
        else:
            dump = a
    entries = load(dump)
    if only:
        entries = [e for e in entries if e["label"] in only]
    bases = [view_basis(y, p) for y, p in VIEWS]
    cats = {}
    for e in entries:
        cats.setdefault(e.get("cat", "all"), []).append(e)
    for cat, items in cats.items():
        data = []
        lmax = 0.0
        wmax = 0.0
        exts = [np.array([1e9, -1e9, 1e9, -1e9]) for _ in bases]
        for e in items:
            pts, cols = tri_array(e)
            data.append((e, pts, cols))
            lmax = max(lmax, e["L"])
            wmax = max(wmax, e["W"])
            for ext, basis in zip(exts, bases):
                sx, sy, _, _ = project(pts, "iso", basis)
                ext[0] = min(ext[0], sx.min())
                ext[1] = max(ext[1], sx.max())
                ext[2] = min(ext[2], sy.min())
                ext[3] = max(ext[3], sy.max())
        scale = px_m if px_m > 0 else min(150.0, 330.0 / (lmax + 0.6))
        tw = int((wmax + 0.8) * scale)
        th = int((lmax + 0.8) * scale)
        vws = [int((ext[1] - ext[0] + 0.6) * scale) for ext in exts]
        vhs = [int((ext[3] - ext[2] + 0.6) * scale) for ext in exts]
        ch = max([th] + vhs) + 16
        cw = tw + sum(vws) + 4 * (len(bases) + 1)
        cols_n = max(1, MAX_W // cw)
        rows_n = (len(data) + cols_n - 1) // cols_n
        sheet = Image.new("RGB", (cols_n * cw, rows_n * ch), (40, 42, 46))
        sd = ImageDraw.Draw(sheet)
        for k, (e, pts, cols) in enumerate(data):
            cx = (k % cols_n) * cw
            cy = (k // cols_n) * ch
            top = render(pts, cols, "top", None, scale, tw, th, tw / 2.0, th / 2.0)
            sheet.paste(top, (cx, cy + 16))
            x = cx + tw + 4
            for ext, basis, vw, vh in zip(exts, bases, vws, vhs):
                v = render(pts, cols, "iso", basis, scale, vw, vh, -ext[0] * scale + 0.3 * scale, -ext[2] * scale + 0.3 * scale)
                sheet.paste(v, (x, cy + 16))
                x += vw + 4
            sd.text((cx + 4, cy + 2), e["label"], fill=(255, 255, 255))
        out = os.path.join(CACHE, "preview_%s%s.png" % (cat, suffix))
        sheet.save(out)
        print(out, sheet.size)


if __name__ == "__main__":
    main()
