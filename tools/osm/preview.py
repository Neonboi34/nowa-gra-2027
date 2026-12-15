import argparse
import glob
import gzip
import json
import math
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sites import corners, dimensions

COLORS = {
    "farmland": (163, 153, 97), "grass": (107, 143, 77), "forest": (51, 79, 43), "wetland": (84, 105, 82),
    "residential": (133, 135, 120), "industrial": (128, 125, 120), "water": (51, 84, 115),
    "rail": (92, 79, 71), "road": (64, 64, 69), "sidewalk": (165, 162, 155), "curb": (205, 203, 196), "marks": (224, 224, 212),
    "gravel": (226, 213, 176), "flower": (214, 70, 150),
    "plaza": (196, 190, 178), "shore": (128, 112, 84), "marsh": (98, 122, 84),
    "parking_asphalt": (82, 82, 87), "parking_concrete": (128, 122, 115),
}
PICKET_PV = [(120, 80, 45), (190, 40, 35), (40, 140, 60), (45, 90, 200)]
PV_GARDEN = {40: (2.5, 1.5, (95, 160, 60)), 41: (3.0, 1.5, (235, 245, 235)), 42: (2.1, 0.6, (240, 90, 190)), 43: (1.0, 0.6, (150, 90, 40)),
             44: (1.3, 1.3, (255, 255, 120)), 45: (0.45, 0.45, (40, 90, 220)), 46: (0.6, 0.6, (110, 70, 40)), 47: (1.3, 0.85, (255, 140, 0)),
             48: (0.4, 0.4, (210, 40, 40))}
CROP_COLORS = [(214, 178, 84), (196, 176, 120), (205, 190, 110), (60, 110, 40), (80, 120, 50), (190, 175, 110),
               (120, 90, 60), (220, 205, 150), (90, 140, 60), (225, 215, 220), (50, 95, 45), (130, 150, 80)]
BCOL = {"kamienica": (215, 190, 160), "blok": (220, 214, 190), "house": (200, 120, 90), "hall": (165, 170, 180), "shop": (190, 200, 210), "farm": (170, 110, 80), "barn": (120, 92, 70), "landmark": (235, 60, 60)}
SITE_COLORS = {
    "fuel": "#ed596c", "convenience": "#64e080", "discount": "#52cbfa",
    "supermarket": "#d68aff", "grocery": "#a7e963", "kiosk": "#77ddc3",
    "pharmacy": "#36f5a1", "bakery": "#ffab55", "liquor": "#eb8fee", "mobile": "#425cfc",
    "hairdresser": "#fc8dbf", "billboard": "#fe6aab", "wall_billboard": "#ffb1d0",
    "school": "#fde457", "hospital": "#f8f6ea", "factory": "#8f91bd", "farm": "#ceae58",
    "monument": "#d7dbe3", "castle_wall": "#ac715f", "castle_tower": "#ac715f",
    "castle_gate": "#ac715f", "castle_keep": "#ac715f", "bus_stop": "#52a9ff", "car_dealer": "#19999a", "ptm": "#1d3f8f",
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("region_dir")
    ap.add_argument("out")
    ap.add_argument("--scale", type=float, default=1.5)
    ap.add_argument("--center", default="")
    ap.add_argument("--size", type=float, default=0)
    a = ap.parse_args()
    region = json.load(open(os.path.join(a.region_dir, "region.json"), encoding="utf-8"))
    minx, minz, maxx, maxz = region["bounds"]
    if a.center:
        cx, cz = [float(v) for v in a.center.split(",")]
        half = a.size * 0.5
        minx, minz, maxx, maxz = cx - half, cz - half, cx + half, cz + half
    S = a.scale
    img = Image.new("RGB", (int((maxx - minx) * S), int((maxz - minz) * S)), (120, 138, 82))
    dr = ImageDraw.Draw(img)

    def tri_fill(flat, ox, oz, col):
        for i in range(0, len(flat), 6):
            pts = [((flat[i + k] + ox - minx) * S, (flat[i + k + 1] + oz - minz) * S) for k in (0, 2, 4)]
            dr.polygon(pts, fill=col)

    chunks = []
    for f in glob.glob(os.path.join(a.region_dir, "chunks", "*.json.gz")):
        c = json.loads(gzip.decompress(open(f, "rb").read()).decode("utf-8"))
        ox, oz = c["origin"]
        if ox + 256 < minx or ox > maxx or oz + 256 < minz or oz > maxz:
            continue
        chunks.append(c)
    import base64, io
    for c in chunks:
        if "splat" not in c:
            continue
        sp = Image.open(io.BytesIO(base64.b64decode(c["splat"])))
        sz = int(256 * S)
        base = Image.new("RGB", (sz, sz), (107, 143, 77))
        for i, col in enumerate([(163, 153, 97), (51, 79, 43), (133, 135, 120)]):
            base.paste(Image.new("RGB", (sz, sz), col), (0, 0), sp.getchannel(i).resize((sz, sz)))
        img.paste(base, (int((c["origin"][0] - minx) * S), int((c["origin"][1] - minz) * S)))
    for c in chunks:
        for st in c.get("crops", []):
            tri_fill(st[2:], c["origin"][0], c["origin"][1], CROP_COLORS[int(st[0]) % len(CROP_COLORS)])
    for layer in ["shore", "marsh", "water", "rail", "road", "parking_asphalt", "parking_concrete", "gravel",
                  "flower", "plaza", "sidewalk", "curb", "sidewalk_end", "marks"]:
        for c in chunks:
            tri_fill(c["layers"].get(layer, c.get(layer, [])), c["origin"][0], c["origin"][1],
                     COLORS["curb" if layer == "sidewalk_end" else layer])
    for c in chunks:
        ox, oz = c["origin"]
        for t in c["trees"]:
            x, z, s = (t[0] + ox - minx) * S, (t[1] + oz - minz) * S, t[2] * S
            dr.ellipse([x - s, z - s, x + s, z + s], fill=(40, 70, 35) if t[3] == 0 else (70, 105, 45))
        for pr in c.get("props", []):
            x, z = (pr[0] + ox - minx) * S, (pr[1] + oz - minz) * S
            if pr[3] in (11, 12, 13, 37):
                hl = 1.7 if pr[3] == 11 else 1.25
                ca, sa = math.cos(pr[2]), -math.sin(pr[2])
                pick = PICKET_PV[int(pr[4]) % 4] if pr[3] == 37 and len(pr) > 4 else (90, 40, 30)
                dr.line([x - ca * hl * S, z - sa * hl * S, x + ca * hl * S, z + sa * hl * S],
                        fill=(200, 30, 200) if pr[3] == 11 else pick if pr[3] in (12, 37) else (20, 20, 20), width=2)
                continue
            if pr[3] == 38:
                col = (230, 230, 235) if len(pr) > 4 and int(pr[4]) == 1 else (240, 220, 80)
                dr.line([x - 3, z, x + 3, z], fill=col, width=2)
                dr.line([x, z - 4, x, z + 4], fill=col, width=2)
                if len(pr) > 4 and int(pr[4]) == 1:
                    dr.line([x - 2, z - 3, x + 2, z - 3], fill=col, width=1)
                continue
            if 40 <= pr[3] <= 48:
                hx, hz, col = PV_GARDEN[pr[3]]
                if pr[3] == 47 and len(pr) > 4 and int(pr[4]) == 1:
                    hx = hz = 1.6
                ca, sa = math.cos(pr[2]), math.sin(pr[2])
                gcorners = [(x + (ca * lx + sa * lz) * S, z + (-sa * lx + ca * lz) * S) for lx, lz in ((-hx, -hz), (hx, -hz), (hx, hz), (-hx, hz))]
                dr.polygon(gcorners, fill=col, outline=(30, 30, 30))
                continue
            if pr[3] == 18:
                dr.ellipse([x - 3, z - 3, x + 3, z + 3], fill=(60, 120, 230), outline=(255, 255, 255))
                continue
            if pr[3] == 24:
                dr.rectangle([x - 1.5, z - 1.5, x + 1.5, z + 1.5], fill=(240, 40, 40))
                continue
            if pr[3] == 26:
                dr.rectangle([x - 2, z - 2, x + 2, z + 2], fill=(20, 70, 25))
                continue
            if pr[3] == 27:
                rr = pr[4] * S
                dr.ellipse([x - rr, z - rr, x + rr, z + rr], fill=(150, 205, 240), outline=(60, 110, 160))
                continue
            if pr[3] == 28:
                dr.ellipse([x - 3, z - 3, x + 3, z + 3], fill=(255, 255, 255), outline=(0, 0, 0))
                continue
            if pr[3] == 29:
                dr.ellipse([x - 2, z - 2, x + 2, z + 2], fill=(250, 250, 250), outline=(120, 120, 120))
                continue
            if pr[3] == 30:
                dr.ellipse([x - 2, z - 2, x + 2, z + 2], fill=(60, 140, 60))
                continue
            if pr[3] in (31, 32, 34):
                dr.rectangle([x - 1, z - 1, x + 1, z + 1], fill=(90, 90, 200))
                continue
            col = (120, 80, 40) if pr[3] == 0 else (255, 150, 40) if pr[3] == 33 else (250, 230, 120)
            dr.rectangle([x - 1.5, z - 1.5, x + 1.5, z + 1.5], fill=col)
        for b in c["buildings"]:
            r = b["r"]
            pts = [((r[i] + ox - minx) * S, (r[i + 1] + oz - minz) * S) for i in range(0, len(r), 2)]
            col = BCOL.get(b["k"], (200, 200, 200))
            shade = min(1.0, 0.6 + b["h"] / 60.0)
            dr.polygon(pts, fill=tuple(int(v * shade) for v in col), outline=(40, 40, 40))
    for c in chunks:
        ox, oz = c["origin"]
        for b in c.get("bridges", []):
            dr.line([((b[0] + ox - minx) * S, (b[1] + oz - minz) * S), ((b[2] + ox - minx) * S, (b[3] + oz - minz) * S)],
                    fill=(255, 140, 0) if b[5] == 0 else (255, 0, 255), width=2)
        for wp in c.get("wprops", []):
            x, z = (wp[0] + ox - minx) * S, (wp[1] + oz - minz) * S
            dr.ellipse([x - 1.5, z - 1.5, x + 1.5, z + 1.5], fill=[(150, 170, 60), (245, 245, 245), (110, 70, 40), (140, 140, 135)][wp[3]])
    for c in chunks:
        ox, oz = c["origin"]
        scales = c.get("site_scales", [])
        for i, (x, z, yaw, kind, variant) in enumerate(c.get("sites", [])):
            width, depth = dimensions(kind, variant)
            scale = scales[i] if i < len(scales) else 1
            ring = corners(x, z, yaw, width * scale, depth * scale)
            dr.polygon([((px + ox - minx) * S, (pz + oz - minz) * S) for px, pz in ring],
                       fill=SITE_COLORS[kind], outline="#27252f")
        for sx, sz, ex, ez, _y0, _height, kind, _variant in c.get("site_walls", []):
            x = ((sx + ex) / 2 + ox - minx) * S
            z = ((sz + ez) / 2 + oz - minz) * S
            dr.ellipse((x - 3, z - 3, x + 3, z + 3), fill=SITE_COLORS[kind], outline="#27252f")
    for r in region.get("bus_routes", []):
        pts = [((p[0] - minx) * S, (p[1] - minz) * S) for p in r["pts"]]
        dr.line(pts, fill=(240, 200, 20), width=2)
    power_colors = [(215, 232, 247), (192, 154, 104), (248, 170, 72), (239, 96, 95)]
    for c in chunks:
        power = c.get("power", {})
        ox, oz = c["origin"]
        ends = power.get("ends", [])
        for i, j, kind, start, end in power.get("spans", []):
            x0, z0 = ends[i][:2]
            x1, z1 = ends[j][:2]
            pts = [((ox + x0 + (x1 - x0) * t - minx) * S, (oz + z0 + (z1 - z0) * t - minz) * S)
                   for t in (start, end)]
            dr.line(pts, fill=power_colors[kind], width=1 if kind == 0 else 2)
        for x, z, _, kind in power.get("poles", []):
            x, z = (x + ox - minx) * S, (z + oz - minz) * S
            radius = 3 if kind == 3 else 2
            dr.ellipse((x - radius, z - radius, x + radius, z + radius), fill=power_colors[kind], outline=(25, 25, 25))
        for x, z, _, kind in power.get("sites", []):
            x, z = (x + ox - minx) * S, (z + oz - minz) * S
            radius = 7 if kind == 7 else 4
            dr.rectangle((x - radius, z - radius, x + radius, z + radius), fill=(157, 125, 225), outline=(25, 25, 25))
    with open(os.path.join(a.region_dir, "roads.json"), encoding="utf-8") as f:
        parking = json.load(f).get("parking", [])
    for x, z, dx, dz, *kind in parking:
        if not (minx - 4 < x < maxx + 4 and minz - 4 < z < maxz + 4):
            continue
        fill = "#f3ce68" if not kind or kind[0] == "kerb" else "#8cd5de"
        outline = [((x + dx * along - dz * across - minx) * S, (z + dz * along + dx * across - minz) * S)
                   for along, across in ((-2.5, -0.95), (2.5, -0.95), (2.5, 0.95), (-2.5, 0.95))]
        dr.polygon(outline, fill=fill, outline="#594d37")
    sx, sz = region["spawn"]
    dr.ellipse([(sx - minx) * S - 5, (sz - minz) * S - 5, (sx - minx) * S + 5, (sz - minz) * S + 5], fill=(255, 0, 0))
    img.save(a.out)
    print("saved", a.out, img.size)


if __name__ == "__main__":
    main()
