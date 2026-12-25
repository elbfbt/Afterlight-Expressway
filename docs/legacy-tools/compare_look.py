"""Side-by-side of the previous look and the new one, labelled."""
from PIL import Image, ImageDraw, ImageFont

a = Image.open('/home/user/afterlight-look-before.jpg').convert('RGB')
b = Image.open('/home/user/afterlight-look-after.jpg').convert('RGB')
w, h = a.size
pad, top = 12, 46
out = Image.new('RGB', (w * 2 + pad * 3, h + top + pad), (12, 14, 18))
out.paste(a, (pad, top))
out.paste(b, (pad * 2 + w, top))
d = ImageDraw.Draw(out)
font = ImageFont.truetype('/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf', 22)
d.text((pad, 12), 'BEFORE  flat light, no sun, matte road', font=font, fill='#cfd8e3')
d.text((pad * 2 + w, 12), 'AFTER  dusk sky, sun shafts, wet sheen', font=font, fill='#ffe9c9')
out.save('/home/user/afterlight-look-compare.jpg', quality=92)
print('saved', out.size)
