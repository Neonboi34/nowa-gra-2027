import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, "cache")
SS = 3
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
    img = Image.new("RGB", (w * SS, h * SS), (58, 62, 66))
    dr = ImageDraw.Draw(img)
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
    idx = np.nonzero(vis)[0]
    key = depth[idx].mean(axis=1)
    order = idx[np.argsort(-key)]
    lam = 0.55 + 0.45 * np.clip(nn @ LIGHT, 0.0, None)
    px = (sx * scale + ox) * SS
    py = (sy * scale + oy) * SS
    for i in order:
        col = tuple(int(max(0, min(255, round(v * lam[i] * 255)))) for v in cols[i])
        poly = [(px[i, 0], py[i, 0]), (px[i, 1], py[i, 1]), (px[i, 2], py[i, 2])]
        dr.polygon(poly, fill=col, outline=col)
    return img.resize((w, h), Image.LANCZOS)


def main():
    dump = os.path.join(CACHE, "dump.json")
    if len(sys.argv) > 1:
        dump = sys.argv[1]
    entries = load(dump)
    basis = view_basis(35.0, 40.0)
    cats = {}
    for e in entries:
        cats.setdefault(e["cat"], []).append(e)
    for cat, items in cats.items():
        data = []
        lmax = 0.0
        wmax = 0.0
        ext = np.zeros(4)
        ext[0] = ext[2] = 1e9
        ext[1] = ext[3] = -1e9
        for e in items:
            pts, cols = tri_array(e)
            data.append((e, pts, cols))
            lmax = max(lmax, e["L"])
            wmax = max(wmax, e["W"])
            sx, sy, _, _ = project(pts, "34", basis)
            ext[0] = min(ext[0], sx.min())
            ext[1] = max(ext[1], sx.max())
            ext[2] = min(ext[2], sy.min())
            ext[3] = max(ext[3], sy.max())
        scale = min(150.0, 330.0 / (lmax + 0.6))
        tw = int((wmax + 0.8) * scale)
        th = int((lmax + 0.8) * scale)
        vw = int((ext[1] - ext[0] + 0.6) * scale)
        vh = int((ext[3] - ext[2] + 0.6) * scale)
        ch = max(th, vh) + 16
        cw = tw + vw + 8
        cols_n = max(1, MAX_W // cw)
        rows_n = (len(data) + cols_n - 1) // cols_n
        sheet = Image.new("RGB", (cols_n * cw, rows_n * ch), (40, 42, 46))
        sd = ImageDraw.Draw(sheet)
        for k, (e, pts, cols) in enumerate(data):
            cx = (k % cols_n) * cw
            cy = (k // cols_n) * ch
            top = render(pts, cols, "top", basis, scale, tw, th, tw / 2.0, th / 2.0)
            v34 = render(pts, cols, "34", basis, scale, vw, vh, -ext[0] * scale + 0.3 * scale, -ext[2] * scale + 0.3 * scale)
            sheet.paste(top, (cx, cy + 16))
            sheet.paste(v34, (cx + tw + 4, cy + 16))
            sd.text((cx + 4, cy + 2), e["label"], fill=(255, 255, 255))
        out = os.path.join(CACHE, "preview_%s.png" % cat)
        sheet.save(out)
        print(out, sheet.size)


if __name__ == "__main__":
    main()
