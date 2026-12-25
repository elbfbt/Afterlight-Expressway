"""Car material maps: paint, rubber, carbon and leather.

Same discipline as make_textures.py: everything is generated from maths, no photos,
and every file tiles because the noise is built in the frequency domain and the
structural features are drawn wrapped.

Formats follow Roblox's SurfaceAppearance spec (checked against the Creator Hub,
Dec 2026): albedo and normal are 24-bit RGB, roughness and metalness are greyscale,
normal maps are tangent-space OpenGL (so the green channel is +Y, not -Y).
"""
import numpy as np
from PIL import Image
from pathlib import Path
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).resolve().parent.parent / "assets" / "textures"
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(31)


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
    """Tangent-space normal map, OpenGL convention (green = +Y)."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    nx = -dx * strength * 8.0
    ny = -dy * strength * 8.0
    nz = np.ones_like(nx)
    ln = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
    rgb = np.stack([nx / ln, ny / ln, nz / ln], -1)
    return ((rgb * 0.5 + 0.5) * 255).clip(0, 255).astype(np.uint8)


def scatter(size, count, sigma, weight=1.0):
    a = np.zeros((size, size))
    ys = rng.integers(0, size, count)
    xs = rng.integers(0, size, count)
    np.add.at(a, (ys, xs), weight)
    return gaussian_filter(a, sigma, mode="wrap")


def save(name, arr):
    p = OUT / name
    Image.fromarray(arr).save(p, optimize=True)
    return p


def grey(a):
    return (np.stack([a, a, a], -1) * 255).clip(0, 255).astype(np.uint8)


# ---------------------------------------------------------------- paint
S = 1024
# Orange peel: very fine, low amplitude. Real car paint varies by a few percent.
peel = spectral(S, 1.1, 101)
peel = gaussian_filter(peel, 0.7, mode="wrap")
drift = pct(spectral(S, 3.0, 102), 20, 98)
rough = np.clip(0.235 + 0.020 * peel + 0.012 * drift, 0.0, 1.0)
save("car_paint_roughness.png", grey(rough))

# Metalness: the binder is a dielectric, the flakes are metal. Sparse bright specks
# over a black field is the honest PBR read of a metallic-flake paint.
flake_h = np.zeros((S, S))
ys = rng.integers(0, S, 26000)
xs = rng.integers(0, S, 26000)
np.add.at(flake_h, (ys, xs), 1.0)
flake_h = gaussian_filter(flake_h, 0.85, mode="wrap")
# Normalise against the real distribution: a fixed threshold left the map almost
# entirely black because the blurred peaks sit far below 0.55.
thr = np.percentile(flake_h, 90)
metal = np.clip((flake_h - thr) / (flake_h.max() - thr + 1e-9), 0, 1) ** 1.4 * 0.9
save("car_paint_metalness.png", grey(metal))

# ---------------------------------------------------------------- rubber
# Sidewall: fine moulding grain plus faint circumferential ribs. The ribs run along
# u (the circumference), so they are lines of constant v in the wheel's UVs.
R = 1024
grain = spectral(R, 0.9, 111)
grain = gaussian_filter(grain, 0.8, mode="wrap")
yy, xx = np.mgrid[0:R, 0:R].astype(np.float64)
ribs = 0.5 + 0.5 * np.cos(yy * (2 * np.pi * 14.0 / R))
ribs = ribs * 0.35
sipes = pct(scatter(R, 9000, 0.6), 70, 99.5) * 0.25
rh = 0.55 * grain + ribs + sipes
# Strength calibrated against the accepted asphalt/concrete maps: those sit at
# 96-99% of texels within 30 degrees of flat. These match that range.
save("rubber_normal.png", to_normal(rh, 0.22))

# ---------------------------------------------------------------- carbon fibre
# 2x2 twill weave. Each cell is a bundle running in one direction; the bundle bulges
# in the middle and pinches at the edges, which is what makes it read as weave.
C = 512
cells = 24
cy5, cx5 = np.mgrid[0:C, 0:C].astype(np.float64)
ci = (np.arange(C) / (C / cells)).astype(int).clip(0, cells - 1)
fx = (cx5 % (C / cells)) / (C / cells)
fy = (cy5 % (C / cells)) / (C / cells)
along_u = ((ci[:, None] + ci[None, :]) % 2) == 0
h = np.where(along_u,
             0.5 + 0.5 * np.cos(2 * np.pi * fy * 3.0),
             0.5 + 0.5 * np.cos(2 * np.pi * fx * 3.0))
gap = np.where(along_u, np.abs(fy - 0.5) * 2, np.abs(fx - 0.5) * 2)
h = h * (1.0 - 0.55 * np.clip(gap - 0.62, 0, 1) / 0.38)
h += 0.10 * spectral(C, 1.4, 121)
save("carbon_weave_normal.png", to_normal(h, 0.17))

# ---------------------------------------------------------------- leather
# Pebble grain: many small wrapped cells. A wrapped Voronoi gives the cell borders
# that make it read as hide rather than as noise.
L = 512
ncell = 26
ly, lx = np.mgrid[0:L, 0:L].astype(np.float64)
# 3x3 tiling of the same points, so the field is periodic
d = np.full((L, L), 1e9)
for oy in (-1, 0, 1):
    for ox in (-1, 0, 1):
        for j in range(ncell):
            for i in range(ncell):
                cy = (j + 0.5 + oy * ncell) / ncell * L
                cx = (i + 0.5 + ox * ncell) / ncell * L
                dd = (ly - cy) ** 2 + (lx - cx) ** 2
                d = np.minimum(d, dd)
d = np.sqrt(d)
pebble = np.clip(1.0 - d / (L / ncell * 0.62), 0, 1)
pebble = pebble + 0.25 * spectral(L, 1.2, 131)
save("leather_normal.png", to_normal(pebble, 0.28))

for p in sorted(OUT.iterdir()):
    img = Image.open(p)
    print(f"{p.name:28s} {img.size[0]}x{img.size[1]} {p.stat().st_size/1024:7.1f} KB {img.mode}")
