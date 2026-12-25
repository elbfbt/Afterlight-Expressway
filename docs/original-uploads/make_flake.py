"""Clearcoat flake normal map, for upload later.

Roblox has no clearcoat shader. The closest honest thing is a fine metal-flake normal
map on a low-roughness SurfaceAppearance: the flakes catch the sun as individual
sparkles rather than one uniform sheen.
"""
import numpy as np
from PIL import Image
from pathlib import Path
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).resolve().parent.parent / 'assets' / 'textures' / 'car_flake_normal.png'
S = 1024
rng = np.random.default_rng(21)

count = 42000
ys = rng.integers(0, S, count)
xs = rng.integers(0, S, count)
h = np.zeros((S, S))
np.add.at(h, (ys, xs), 1.0)
h = gaussian_filter(h, 0.9, mode='wrap')
gx = np.roll(h, -1, 1) - np.roll(h, 1, 1)
gy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
strength = 2.4
nx = -gx * strength
ny = -gy * strength
nz = np.ones_like(nx)
ln = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
rgb = np.stack([nx / ln, ny / ln, nz / ln], -1)
img = ((rgb * 0.5 + 0.5) * 255).clip(0, 255).astype(np.uint8)
Image.fromarray(img).save(OUT, optimize=True)
print(OUT.name, OUT.stat().st_size // 1024, 'KB')
