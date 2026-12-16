import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

SPOTS = ["pond_shore_iso", "flats_street_low", "junction_traffic_iso", "night_town_iso", "village_houses_iso", "rain_town_iso"]
PREFIX = sys.argv[3] if len(sys.argv) > 3 else "style"
STYLES = [("legacy", "Legacy"), ("a", "A  Crisp pixel"), ("b", "B  Ink drawn"), ("c", "C  Detailed pixel")]
W = 640


def main() -> None:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("E:/shots")
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else root / "style_compare.png"
    try:
        font = ImageFont.truetype("arial.ttf", 18)
    except OSError:
        font = ImageFont.load_default()
    head = 28
    first = Image.open(root / (PREFIX + "_legacy") / (SPOTS[0] + ".png"))
    h = round(W * first.height / first.width)
    sheet = Image.new("RGB", (W * len(STYLES), (h + head) * len(SPOTS)), (16, 16, 18))
    d = ImageDraw.Draw(sheet)
    for r, spot in enumerate(SPOTS):
        for c, (sid, label) in enumerate(STYLES):
            p = root / (PREFIX + "_" + sid) / (spot + ".png")
            x, y = c * W, r * (h + head)
            d.text((x + 8, y + 4), spot + "  |  " + label, fill=(235, 235, 235), font=font)
            if p.exists():
                sheet.paste(Image.open(p).convert("RGB").resize((W, h), Image.LANCZOS), (x, y + head))
    sheet.save(out)
    print(out)


main()
