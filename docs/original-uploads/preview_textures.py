import numpy as np
from PIL import Image, ImageDraw
from pathlib import Path

T = Path(__file__).resolve().parent.parent / "assets" / "textures"
OUT = Path("/downloads/texture-sheet.jpg")
C = 400  # native-scale crop size


def crop(name, w=C, h=C):
    im = Image.open(T / name).convert("RGBA")
    W, H = im.size
    x, y = W // 2 - w // 2, H // 2 - h // 2
    # stitch a seam down the middle so tiling errors are visible
    out = Image.new("RGBA", (w, h))
    for yy in range(0, h, H):
        for xx in range(0, w, W):
            out.paste(im, (xx - x, yy - y))
    return out


def over(base_name, overlay_name):
    b = crop(base_name)
    o = crop(overlay_name)
    o = o.resize(b.size, Image.LANCZOS)
    return Image.alpha_composite(b, o)


def label(d, x, y, text):
    d.text((x + 6, y + C + 6), text, fill=(230, 230, 235))


cols = 3
sheet = Image.new("RGB", (C * cols + 40, (C + 34) * 2 + 30), (18, 18, 20))
d = ImageDraw.Draw(sheet)
items = [
    crop("asphalt_albedo.png"),
    crop("asphalt_normal.png"),
    crop("concrete_wall_albedo.png"),
    over("asphalt_albedo.png", "lane_paint.png"),
    over("asphalt_albedo.png", "tyre_tracks.png"),
    over("asphalt_albedo.png", "safety_stripe.png"),
]
names = ["asphalt albedo 1:1 + seam", "asphalt normal 1:1", "concrete wall 1:1",
         "lane paint over asphalt", "tyre tracks over asphalt", "safety stripe over asphalt"]
for i, (im, nm) in enumerate(zip(items, names)):
    x = 10 + (i % cols) * (C + 10)
    y = 10 + (i // cols) * (C + 34)
    sheet.paste(im.convert("RGB"), (x, y))
    label(d, x, y, nm)
sheet.save(OUT, quality=90)
print(OUT, sheet.size)
