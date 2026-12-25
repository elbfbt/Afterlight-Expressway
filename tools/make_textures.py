"""Procedural tiling texture set for Afterlight Expressway.

Everything here is generated from maths - no photos, no scanned material.
Tiles are seamless: noise is built in the frequency domain (periodic by
construction) and structural features are drawn wrapped at the edges.
"""
import numpy as np
from PIL import Image
from pathlib import Path
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).resolve().parent.parent / "assets" / "textures"
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(7)


def spectral(size, beta=2.0, seed=None):
    r = np.random.default_rng(seed) if seed is not None else rng
    n = r.normal(size=(size, size))
    fy = np.fft.fftfreq(size)[:, None]
    fx = np.fft.fftfreq(size)[None, :]
    f = np.sqrt(fx ** 2 + fy ** 2)
    f[0, 0] = 1.0
    amp = 1.0 / (f ** beta)
    amp[0, 0] = 0.0
    out = np.real(np.fft.ifft2(np.fft.fft2(n) * amp))
    return (out - out.mean()) / (out.std() + 1e-9)


def norm01(a):
    return (a - a.min()) / (a.max() - a.min() + 1e-9)


def pct(a, lo=1, hi=99):
    l, h = np.percentile(a, lo), np.percentile(a, hi)
    return np.clip((a - l) / (h - l + 1e-9), 0, 1)


def to_normal(height, strength=1.0):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    nx = -dx * strength * 8.0
    ny = -dy * strength * 8.0
    nz = np.ones_like(nx)
    ln = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
    rgb = np.stack([nx / ln, ny / ln, nz / ln], -1)
    return ((rgb * 0.5 + 0.5) * 255).clip(0, 255).astype(np.uint8)


def save(name, arr, mode=None):
    p = OUT / name
    (Image.fromarray(arr, mode) if mode else Image.fromarray(arr)).save(p, optimize=True)
    return p


def scatter(size, count, sigma, weight=1.0):
    a = np.zeros((size, size))
    ys = rng.integers(0, size, count)
    xs = rng.integers(0, size, count)
    np.add.at(a, (ys, xs), weight)
    return gaussian_filter(a, sigma, mode="wrap")


# ---------------------------------------------------------------- asphalt
S = 1024
mottle = spectral(S, 2.4, 11)
midn = spectral(S, 1.7, 12)
grain = spectral(S, 0.4, 13)
aggregate = pct(scatter(S, 14000, 0.8), 80, 99.9)
bigstone = pct(scatter(S, 2000, 1.7), 80, 99.9)
patch = pct(spectral(S, 3.2, 14), 20, 99)
patch = np.clip((patch - 0.6) * 3.0, 0, 1)

height = 0.55 * aggregate + 0.30 * bigstone + 0.10 * grain + 0.05 * midn
base = 0.215 + 0.018 * mottle + 0.010 * midn - 0.020 * patch
albedo = np.stack([
    base + 0.105 * aggregate + 0.030 * grain,
    base + 0.101 * aggregate + 0.029 * grain,
    base * 1.02 + 0.092 * aggregate + 0.028 * grain,
], -1)
save("asphalt_albedo.png", (np.clip(albedo, 0, 1) * 255).astype(np.uint8))
save("asphalt_normal.png", to_normal(gaussian_filter(height, 0.9, mode="wrap"), 0.42))
rough = np.clip(0.86 - 0.10 * aggregate + 0.05 * mottle - 0.06 * patch, 0, 1)
save("asphalt_roughness.png", (np.stack([rough] * 3, -1) * 255).astype(np.uint8))

# tyre-polished tracks: two darker bands per lane
TW, TH = 512, 512
ty, tx = np.mgrid[0:TH, 0:TW].astype(np.float64)
track = np.zeros((TH, TW))
for cx in (TW * 0.26, TW * 0.74):
    track += np.exp(-((tx - cx) ** 2) / (2 * (TW * 0.040) ** 2))
track *= 0.75 + 0.25 * norm01(spectral(512, 1.6, 15))
track = np.clip(track * 0.42, 0, 1)
save("tyre_tracks.png", np.dstack([np.full((TH, TW), 12.0), np.full((TH, TW), 12.0),
                                   np.full((TH, TW), 13.0), track * 255]).astype(np.uint8), "RGBA")

# ---------------------------------------------------------------- concrete wall
W, H = 1024, 512
yy, xx = np.mgrid[0:H, 0:W].astype(np.float64)
PX, PY = 4, 2
cw, chh = W / PX, H / PY
sx = np.minimum(xx % cw, cw - (xx % cw))
sy = np.minimum(yy % chh, chh - (yy % chh))
seam = np.clip(1.0 - np.minimum(sx, sy) / 2.5, 0, 1)

fine = norm01(spectral(512, 1.3, 21))
fine = np.array(Image.fromarray((fine * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)) / 255.0
colnoise = rng.normal(size=(1, W))
colnoise = gaussian_filter(colnoise, (0, 2.2), mode="wrap")
colnoise = norm01(colnoise)
vstreak = colnoise * (0.55 + 0.45 * norm01(np.sin(yy * 0.013 + xx * 0.001)))
vstreak = pct(vstreak, 5, 95)
pores = pct(scatter(512, 5000, 0.7), 70, 99.8)
pores = np.array(Image.fromarray((pores * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)) / 255.0

panel = np.zeros((H, W))
for r in range(PY):
    for c in range(PX):
        panel[int(r * chh):int((r + 1) * chh), int(c * cw):int((c + 1) * cw)] = rng.normal(0, 0.018)

holes = np.zeros((H, W))
for r in range(PY):
    for c in range(PX):
        for fy in (0.3, 0.7):
            for fx in (0.3, 0.7):
                cy_, cx_ = r * chh + fy * chh, c * cw + fx * cw
                holes += np.exp(-(((yy - cy_) ** 2 + (xx - cx_) ** 2) / (2 * 4.0 ** 2)))

grime = np.clip((yy % chh) / chh, 0, 1) ** 3 * 0.05
cbase = 0.545 + 0.055 * fine - 0.075 * vstreak - 0.10 * pores + panel - 0.34 * seam + grime
cbase -= 0.20 * holes
concrete = np.stack([cbase * 1.02, cbase * 1.00, cbase * 0.94], -1)
save("concrete_wall_albedo.png", (np.clip(concrete, 0, 1) * 255).astype(np.uint8))
cheight = 0.5 * fine - 0.9 * seam - 0.5 * holes + 0.10 * vstreak
save("concrete_wall_normal.png", to_normal(cheight, 0.6))

# ---------------------------------------------------------------- lane paint
PW, PH = 512, 512
py, px = np.mgrid[0:PH, 0:PW].astype(np.float64)
w1 = norm01(spectral(512, 1.0, 31))
w2 = pct(spectral(512, 0.7, 32), 30, 99)
chip = np.clip((w2 - 0.74) * 5.5, 0, 1) * np.clip((w1 - 0.42) * 2.2, 0, 1)
alpha = np.clip(1.0 - chip * 0.55, 0, 1)
val = 0.91 + 0.05 * (1 - w1) - 0.20 * chip
paint = np.stack([val, val * 0.998, val * 0.965], -1)
save("lane_paint.png", np.dstack([(np.clip(paint, 0, 1) * 255),
                                  alpha * 255]).astype(np.uint8), "RGBA")

gy = norm01(spectral(512, 1.1, 41))
gy = np.array(Image.fromarray((gy * 255).astype(np.uint8)).resize((256, 512), Image.BICUBIC)) / 255.0
gcover = np.clip(1.18 - gy * 0.45, 0, 1)
gval = 0.95 - 0.10 * gy
grgb = np.dstack([np.full((512, 256), 24.0) * gval, np.full((512, 256), 158.0) * gval,
                  np.full((512, 256), 96.0) * gval])
save("safety_stripe.png", np.dstack([grgb, gcover * 255]).astype(np.uint8), "RGBA")

# ---------------------------------------------------------------- window grid
GW, GH = 512, 512
cols, rows = 6, 8
ri = (np.arange(GH) / (GH / rows)).astype(int).clip(0, rows - 1)
ci = (np.arange(GW) / (GW / cols)).astype(int).clip(0, cols - 1)
gy2, gx2 = np.mgrid[0:GH, 0:GW].astype(np.float64)
fx = (gx2 % (GW / cols)) / (GW / cols)
fy = (gy2 % (GH / rows)) / (GH / rows)
win = ((fx > 0.10) & (fx < 0.90) & (fy > 0.22) & (fy < 0.78)).astype(np.float64)
floor_lit = np.array([1.0 if rng.random() < 0.55 else 0.0 for _ in range(rows)])
lit = np.array([[floor_lit[r] * (0.35 + 0.65 * rng.random()) for _ in range(cols)] for r in range(rows)])
emissive = gaussian_filter(win * lit[np.ix_(ri, ci)], 0.6, mode="wrap")
facade = 0.045 + 0.020 * (1 - win)
rgb = np.stack([facade + emissive, facade + emissive * 0.88, facade + emissive * 0.62], -1)
save("window_grid.png", (np.clip(rgb, 0, 1) * 255).astype(np.uint8))
save("window_grid_emissive.png", (np.clip(np.stack([emissive, emissive * 0.88, emissive * 0.62], -1), 0, 1) * 255).astype(np.uint8))

for p in sorted(OUT.iterdir()):
    img = Image.open(p)
    print(f"{p.name:28s} {img.size[0]}x{img.size[1]} {p.stat().st_size/1024:7.1f} KB {img.mode}")
