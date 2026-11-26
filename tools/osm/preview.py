import argparse
import glob
import gzip
import json
import os

from PIL import Image, ImageDraw

COLORS = {
    "farmland": (163, 153, 97), "grass": (107, 143, 77), "forest": (51, 79, 43), "wetland": (84, 105, 82),
    "residential": (133, 135, 120), "industrial": (128, 125, 120), "water": (51, 84, 115),
    "rail": (92, 79, 71), "road": (64, 64, 69), "sidewalk": (165, 162, 155), "curb": (205, 203, 196), "marks": (224, 224, 212),
}
BCOL = {"kamienica": (215, 190, 160), "blok": (220, 214, 190), "house": (200, 120, 90), "hall": (165, 170, 180), "shop": (190, 200, 210), "farm": (170, 110, 80)}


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
    for layer in ["water", "rail", "road", "sidewalk", "curb", "marks"]:
        for c in chunks:
            tri_fill(c["layers"].get(layer, c.get(layer, [])), c["origin"][0], c["origin"][1], COLORS[layer])
    for c in chunks:
        ox, oz = c["origin"]
        for t in c["trees"]:
            x, z, s = (t[0] + ox - minx) * S, (t[1] + oz - minz) * S, t[2] * S
            dr.ellipse([x - s, z - s, x + s, z + s], fill=(40, 70, 35) if t[3] == 0 else (70, 105, 45))
        for pr in c.get("props", []):
            x, z = (pr[0] + ox - minx) * S, (pr[1] + oz - minz) * S
            col = (120, 80, 40) if pr[3] == 0 else (250, 230, 120)
            dr.rectangle([x - 1.5, z - 1.5, x + 1.5, z + 1.5], fill=col)
        for b in c["buildings"]:
            r = b["r"]
            pts = [((r[i] + ox - minx) * S, (r[i + 1] + oz - minz) * S) for i in range(0, len(r), 2)]
            col = BCOL.get(b["k"], (200, 200, 200))
            shade = min(1.0, 0.6 + b["h"] / 60.0)
            dr.polygon(pts, fill=tuple(int(v * shade) for v in col), outline=(40, 40, 40))
    for r in region.get("bus_routes", []):
        pts = [((p[0] - minx) * S, (p[1] - minz) * S) for p in r["pts"]]
        dr.line(pts, fill=(240, 200, 20), width=2)
    sx, sz = region["spawn"]
    dr.ellipse([(sx - minx) * S - 5, (sz - minz) * S - 5, (sx - minx) * S + 5, (sz - minz) * S + 5], fill=(255, 0, 0))
    img.save(a.out)
    print("saved", a.out, img.size)


if __name__ == "__main__":
    main()
