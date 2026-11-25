import argparse
import glob
import json
import os

from PIL import Image, ImageDraw

COLORS = {
    "farmland": (163, 153, 97), "grass": (107, 143, 77), "forest": (51, 79, 43), "wetland": (84, 105, 82),
    "residential": (133, 135, 120), "industrial": (128, 125, 120), "water": (51, 84, 115),
    "rail": (92, 79, 71), "road": (64, 64, 69), "marks": (224, 224, 212),
}
BCOL = {"city": (215, 190, 160), "block": (220, 214, 190), "house": (200, 120, 90), "industrial": (165, 170, 180)}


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

    chunks = [json.load(open(f, encoding="utf-8")) for f in glob.glob(os.path.join(a.region_dir, "chunks", "*.json"))]
    for layer in ["farmland", "grass", "forest", "wetland", "residential", "industrial", "water"]:
        for c in chunks:
            tri_fill(c["layers"].get(layer, []), c["origin"][0], c["origin"][1], COLORS[layer])
    for layer in ["rail", "road", "marks"]:
        for c in chunks:
            tri_fill(c.get(layer, []), c["origin"][0], c["origin"][1], COLORS[layer])
    for c in chunks:
        ox, oz = c["origin"]
        for t in c["trees"]:
            x, z, s = (t[0] + ox - minx) * S, (t[1] + oz - minz) * S, t[2] * S
            dr.ellipse([x - s, z - s, x + s, z + s], fill=(40, 70, 35) if t[3] == 0 else (70, 105, 45))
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
