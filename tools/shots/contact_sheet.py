import sys
from pathlib import Path
from PIL import Image, ImageDraw

COLS = 4
CELL_W = 480
LABEL_H = 22


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: contact_sheet.py <shots_dir> [out.png]")
        return 2
    src = Path(sys.argv[1])
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else src / "_sheet.png"
    files = sorted(p for p in src.glob("*.png") if not p.name.startswith("_"))
    if not files:
        print("no png files")
        return 1
    first = Image.open(files[0])
    cell_h = round(CELL_W * first.height / first.width)
    rows = (len(files) + COLS - 1) // COLS
    sheet = Image.new("RGB", (COLS * CELL_W, rows * (cell_h + LABEL_H)), (20, 20, 20))
    draw = ImageDraw.Draw(sheet)
    for i, f in enumerate(files):
        img = Image.open(f).convert("RGB").resize((CELL_W, cell_h), Image.LANCZOS)
        x = (i % COLS) * CELL_W
        y = (i // COLS) * (cell_h + LABEL_H)
        sheet.paste(img, (x, y + LABEL_H))
        draw.text((x + 4, y + 5), f.stem, fill=(255, 255, 255))
    sheet.save(out)
    print(out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
