"""Draw the real HUD rects (exported by tests/touch.luau) at a device size, so the safe
area and every collision can be inspected by eye instead of trusted as numbers."""
import json, sys
from PIL import Image, ImageDraw

data = json.load(open('/tmp/hud-layout.json'))
index = int(sys.argv[1]) if len(sys.argv) > 1 else 0
out = sys.argv[2] if len(sys.argv) > 2 else '/downloads/afterlight-hud-check.png'
d = data[index]
W, H = d['w'], d['h']
top, bottom = d['top'], d['bottom']
img = Image.new('RGB', (W, H), (22, 26, 38))
dr = ImageDraw.Draw(img, 'RGBA')
for y in range(H):
    t = y / H
    dr.line([(0, y), (W, y)], fill=(int(26 + 26 * t), int(30 + 22 * t), int(48 + 18 * t)))
# road, horizon and the gantry sign the HUD must stay off
dr.rectangle([0, H * 0.46, W, H], fill=(48, 50, 58))
dr.line([(0, H * 0.46), (W, H * 0.46)], fill=(120, 124, 132))
dr.rectangle([0, H * 0.60, W, H], fill=(36, 38, 46))
dr.polygon([(W * 0.46, H * 0.60), (W * 0.54, H * 0.60), (W * 0.78, H), (W * 0.22, H)], fill=(56, 58, 66))
gx0, gx1, gy0, gy1 = W * 0.30, W * 0.70, H * 0.27, H * 0.37
dr.rectangle([gx0, gy0, gx1, gy1], fill=(30, 60, 52), outline=(90, 200, 180))
dr.text((gx0 + 8, gy0 + 6), 'GANTRY SIGN - kept clear', fill=(150, 230, 215))
dr.rectangle([0, 0, W, top], fill=(14, 16, 22, 255))
dr.text((W * 0.5 - 40, top * 0.3), 'Roblox topbar (reserved)', fill=(150, 160, 175))
dr.rectangle([0, H - bottom, W, H], fill=(14, 16, 22, 255))
colours = {
    'steer': (46, 74, 92), 'brake': (52, 60, 74), 'gas': (34, 86, 88),
    'cluster': (18, 28, 38), 'score': (18, 28, 38), 'rank': (16, 26, 34), 'menu': (24, 40, 52),
    'notice': (20, 70, 66), 'banner': (72, 26, 26), 'panel': (12, 18, 26),
}
for name, r in d['rects'].items():
    x, y, w, h = r
    closed = name == 'panel'
    y += top  # IgnoreGuiInset is false, so GUI space starts below Roblox's topbar
    dr.rounded_rectangle([x, y, x + w, y + h], radius=10,
                         fill=None if closed else colours.get(name, (60, 60, 60)) + (235,),
                         outline=(120, 200, 190, 200))
    label = name + (' (closed)' if closed else '')
    dr.text((x + 8, y + 6), label, fill=(150, 175, 190))
    s = d['scale']
    if name == 'cluster':
        dr.text((x + 10 * s, y + 16 * s), '0', fill=(240, 246, 248))
        dr.text((x + 12 * s, y + 52 * s), 'KM/H', fill=(176, 198, 208))
        dr.text((x + w - 60 * s, y + 14 * s), 'D1', fill=(112, 236, 206))
    if name == 'score':
        dr.text((x + 10 * s, y + 12 * s), '10  PTS', fill=(255, 196, 108))
        dr.text((x + w - 56 * s, y + 12 * s), 'x2', fill=(112, 236, 206))
        dr.text((x + 10 * s, y + 34 * s), 'BEST 0:42.10', fill=(176, 198, 208))
    if name == 'rank':
        dr.text((x + 10 * s, y + 8 * s), 'ROOKIE', fill=(240, 246, 248))
        dr.text((x + 10 * s, y + 26 * s), 'NEXT: STREET RACER', fill=(176, 198, 208))
    if name == 'notice':
        dr.text((x + w / 2 - 40 * s, y + 8 * s), 'NEAR MISS x3', fill=(240, 246, 248))
    if name == 'menu':
        dr.text((x + w / 2 - 12 * s, y + 12 * s), 'MENU', fill=(240, 246, 248))
img.save(out)
print(out, W, H, 'scale %.3f' % d['scale'])
