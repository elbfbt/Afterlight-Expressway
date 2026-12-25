"""Afterlight coupe: single-loft body with an integrated greenhouse. Units are studs, +Z rearward."""
import math, json, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, './tools')

ROOT = Path(__file__).resolve().parent.parent
TEX = ROOT / 'assets' / 'textures'

# Which generated texture maps go on which material. The GLB carries them, so the
# material survives an import; the same table is what the Luau SurfaceAppearance
# wiring uses once the textures are uploaded.
MAPS = {
    'Paint':  {'normal': TEX / 'car_flake_normal.png',
               'roughness': TEX / 'car_paint_roughness.png',
               'metalness': TEX / 'car_paint_metalness.png'},
    'Carbon': {'normal': TEX / 'carbon_weave_normal.png'},
    'Rubber': {'normal': TEX / 'rubber_normal.png'},
    'Seat':   {'normal': TEX / 'leather_normal.png'},
    'Dash':   {'normal': TEX / 'leather_normal.png'},
}
from meshkit import Mesh, revolve, box, write_glb, catmull, box_uvs, loft_uvs, cyl_uvs

# studs per texture repeat. 8 studs is about 2.2 m, so the paint flake lands at
# roughly a millimetre and the carbon weave at a few millimetres - both read as
# the real material rather than as a texture.
# Studs per texture repeat, per material. These are physical scales, not guesses:
# a 1024px map over 3 studs (0.84 m) is 0.8 mm per texel, which is the right order
# for paint flake; the wheel is set so one repeat is nearly square in studs, because
# the circumference is 7x the tyre width and an 8.4 x 1.15 repeat stretches the
# grain into streaks.
TILE_BODY = 3.0
TILE_PANEL = 3.0
TILE_WHEEL_U = 1.4
TILE_WHEEL_V = 1.15
MESH_TILES = {
    'Carbon': 0.8,      # weave bundles read at a few millimetres
    'Grille': 3.0, 'Glass': 3.0, 'Lamp': 3.0, 'Tail': 3.0, 'Chrome': 3.0,
    'Rim': TILE_WHEEL_U, 'Disc': TILE_WHEEL_U, 'Caliper': 3.0,
    'Dash': 0.5, 'Seat': 0.5, 'Wheel': 0.5,   # leather grain
}

PAINT = (0.20, 0.23, 0.27)
GLASS = (0.05, 0.08, 0.11)
CARBON = (0.045, 0.05, 0.055)
CHROME = (0.66, 0.68, 0.70)
RUBBER = (0.042, 0.045, 0.048)
RIM = (0.58, 0.60, 0.62)
LAMP = (0.95, 0.95, 0.90)
TAIL = (0.55, 0.045, 0.05)
CALIPER = (0.72, 0.28, 0.05)
DARK = (0.03, 0.035, 0.04)

# z, half-width, sill height, beltline, roof
STATIONS = [
    (-7.70, 2.40, -0.90, 0.95, 1.06), (-7.40, 2.84, -1.08, 1.05, 1.13),
    (-7.00, 3.06, -1.20, 1.12, 1.19), (-6.40, 3.18, -1.26, 1.18, 1.25),
    (-5.60, 3.26, -1.29, 1.22, 1.31), (-4.80, 3.30, -1.31, 1.25, 1.35),
    (-4.00, 3.32, -1.31, 1.28, 1.41), (-3.20, 3.32, -1.31, 1.30, 1.49),
    (-2.60, 3.30, -1.31, 1.32, 1.72), (-2.00, 3.28, -1.31, 1.33, 2.20),
    (-1.40, 3.26, -1.31, 1.34, 2.62), (-0.80, 3.24, -1.31, 1.35, 2.88),
    (-0.20, 3.22, -1.31, 1.36, 2.96), (0.60, 3.20, -1.31, 1.36, 2.96),
    (1.40, 3.20, -1.31, 1.36, 2.90), (2.20, 3.20, -1.31, 1.35, 2.70),
    (3.00, 3.22, -1.31, 1.34, 2.30), (3.80, 3.24, -1.31, 1.32, 1.80),
    (4.50, 3.26, -1.31, 1.30, 1.46), (5.30, 3.26, -1.29, 1.28, 1.35),
    (6.10, 3.20, -1.26, 1.26, 1.31), (6.90, 3.08, -1.18, 1.22, 1.27),
    (7.50, 2.86, -1.02, 1.16, 1.21), (7.70, 2.62, -0.88, 1.10, 1.15),
]
ARCH_Z = (-4.55, 4.50)
ARCH_R = 1.58
AXLE_Y = -0.46


def interp(z):
    for i in range(len(STATIONS) - 1):
        z0, w0, b0, e0, r0 = STATIONS[i]
        z1, w1, b1, e1, r1 = STATIONS[i + 1]
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0)
            t = t * t * (3 - 2 * t)
            return (w0 + (w1 - w0) * t, b0 + (b1 - b0) * t,
                    e0 + (e1 - e0) * t, r0 + (r1 - r0) * t)
    s = STATIONS[0] if z < STATIONS[0][0] else STATIONS[-1]
    return s[1], s[2], s[3], s[4]


def half_profile(W, yBot, yBelt, yRoof, samples=30):
    top = max(yRoof, yBelt + 0.08)
    rise = top - yBelt
    if rise < 0.50:
        # At the nose/tail the roof can collapse onto the beltline. Fixed
        # offsets such as top-0.34 then move below the belt and make the
        # Catmull-Rom profile loop through itself. Use monotone fractions of
        # the available rise instead of fixed stud offsets in that case.
        h6, h7, h8, h9 = (yBelt + rise * f for f in (0.15, 0.35, 0.65, 0.90))
    else:
        h6, h7, h8, h9 = yBelt + 0.05, yBelt + rise * 0.30, top - 0.34, top - 0.05
    ctrl = [(0.0, yBot), (0.40 * W, yBot - 0.01), (0.80 * W, yBot + 0.07), (0.96 * W, yBot + 0.32),
            (1.00 * W, yBelt - 0.34), (0.995 * W, yBelt - 0.05), (0.95 * W, h6),
            (0.92 * W, h7), (0.88 * W, h8), (0.74 * W, h9), (0.0, top)]
    return catmull(ctrl, samples)


def section(z, samples=30):
    W, yBot, yBelt, yRoof = interp(z)
    half = half_profile(W, yBot, yBelt, yRoof, samples)
    pts = [(x, y) for x, y in half] + [(-x, y) for x, y in reversed(half[1:-1])]
    return (z, pts)


def build_sections(step=0.30):
    zs = []
    z = STATIONS[0][0]
    while z < STATIONS[-1][0]:
        zs.append(z)
        near = any(abs(z - az) < ARCH_R + 0.5 for az in ARCH_Z)
        z += 0.10 if near else step
    zs.append(STATIONS[-1][0])
    return [section(z) for z in zs]


def add_tris(mesh, verts, tris, uvs=None):
    v = np.array(verts, dtype=float)
    t = np.array(tris, dtype=int)
    normals = np.zeros_like(v)
    fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    for k in range(3):
        np.add.at(normals, t[:, k], fn)
    ln = np.linalg.norm(normals, axis=1)
    ln[ln == 0] = 1
    normals /= ln[:, None]
    mesh.add([tuple(p) for p in v], [tuple(nn) for nn in normals], [list(q) for q in t], uvs=uvs)


def loft_body(mesh, sections, tile=TILE_BODY):
    n = len(sections[0][1])
    uvs = loft_uvs(sections, tile)
    verts = []
    quads = []
    for z, pts in sections:
        for x, y in pts:
            verts.append((x, y, z))
    for si in range(len(sections) - 1):
        a = si * n
        b = (si + 1) * n
        cz = (sections[si][0] + sections[si + 1][0]) / 2
        for k in range(n):
            k2 = (k + 1) % n
            p0, p1, p2, p3 = verts[a + k], verts[a + k2], verts[b + k2], verts[b + k]
            cx = (p0[0] + p1[0] + p2[0] + p3[0]) / 4
            cy = (p0[1] + p1[1] + p2[1] + p3[1]) / 4
            if abs(cx) > 1.9 and cy < 1.30:
                if any((cz - az) ** 2 + (cy - AXLE_Y) ** 2 < ARCH_R ** 2 for az in ARCH_Z):
                    continue
            quads.append([a + k, a + k2, b + k2, b + k])
    tris = []
    for q in quads:
        tris.append([q[0], q[1], q[2]])
        tris.append([q[0], q[2], q[3]])
    add_tris(mesh, verts, tris, uvs)


def surface_x(z, y, side):
    W, yBot, yBelt, yRoof = interp(z)
    half = half_profile(W, yBot, yBelt, yRoof, 44)
    for i in range(len(half) - 1):
        (x0, y0), (x1, y1) = half[i], half[i + 1]
        if y1 == y0:
            continue
        if min(y0, y1) <= y <= max(y0, y1):
            t = (y - y0) / (y1 - y0)
            return side * (x0 + (x1 - x0) * t)
    return side * half[-1][0]


def side_panel(mesh, zs, ys, side, offset=0.03):
    verts = []
    quads = []
    for z in zs:
        for y in ys:
            verts.append((surface_x(z, y, side) + side * offset, y, z))
    rows = len(ys)
    for i in range(len(zs) - 1):
        for j in range(rows - 1):
            a = i * rows + j
            q = [a, a + 1, (i + 1) * rows + j + 1, (i + 1) * rows + j]
            # the left flank is the right one mirrored in x, which flips the winding
            if side < 0:
                q = [q[0], q[3], q[2], q[1]]
            quads.append(q)
    tris = []
    for q in quads:
        tris.append([q[0], q[1], q[2]])
        tris.append([q[0], q[2], q[3]])
    add_tris(mesh, verts, tris)


def roof_patch(mesh, zs, xs, offset=0.03):
    verts = []
    quads = []
    for z in zs:
        W, yBot, yBelt, yRoof = interp(z)
        for x in xs:
            verts.append((x * W, yRoof + offset, z))
    cols = len(xs)
    for i in range(len(zs) - 1):
        for j in range(cols - 1):
            a = i * cols + j
            # roof panel: wound so the normal points up, out of the roof
            quads.append([a, a + cols, a + cols + 1, a + 1])
    tris = []
    for q in quads:
        tris.append([q[0], q[1], q[2]])
        tris.append([q[0], q[2], q[3]])
    add_tris(mesh, verts, tris)


def arch_well(mesh, cz, side, segs=22):
    r = ARCH_R - 0.07
    x0 = side * 2.15
    x1 = side * 3.31
    verts = []
    quads = []
    for s in range(segs + 1):
        a = math.pi * s / segs
        y = AXLE_Y + math.sin(a) * r
        z = cz + math.cos(a) * r
        verts.append((x0, y, z))
        verts.append((x1, y, z))
    for s in range(segs):
        q = [2 * s, 2 * s + 1, 2 * s + 3, 2 * s + 2]
        # This is the liner seen from inside the wheel opening. Its normal must
        # point toward the axle on both sides. Mirroring x reverses the winding,
        # so the positive-x side needs the opposite quad order to the negative-x
        # side (the same reason side_panel() has a mirrored case).
        if side > 0:
            q = [q[0], q[3], q[2], q[1]]
        quads.append(q)
    tris = []
    for q in quads:
        tris.append([q[0], q[1], q[2]])
        tris.append([q[0], q[2], q[3]])
    add_tris(mesh, verts, tris)


def build():
    groups = {}
    paint = Mesh('Paint', PAINT, metallic=.55, roughness=.26)
    loft_body(paint, build_sections())
    carbon = Mesh('Carbon', CARBON, metallic=.2, roughness=.5)
    for cz in ARCH_Z:
        arch_well(carbon, cz, 1)
        arch_well(carbon, cz, -1)
    box(carbon, (0, -1.24, -7.26), (5.30, 0.10, 0.95))
    box(carbon, (0, -1.18, 7.30), (5.10, 0.12, 0.85))
    for sx in (-1, 1):
        box(carbon, (sx * 3.30, -1.20, 0.10), (0.24, 0.26, 6.00))
        box(carbon, (sx * 3.44, 1.60, -1.75), (0.44, 0.22, 0.58))
        box(carbon, (sx * 3.26, 1.54, -1.92), (0.18, 0.14, 0.20))
    box(carbon, (0, 1.52, 7.20), (4.70, 0.09, 0.92))
    for sx in (-1, 1):
        box(carbon, (sx * 1.62, 1.20, 7.24), (0.13, 0.62, 0.22))
    for dx in (-1.6, -0.55, 0.55, 1.6):
        box(carbon, (dx, -1.08, 7.28), (0.09, 0.30, 0.76))
    grille = Mesh('Grille', DARK, metallic=.2, roughness=.55)
    box(grille, (0, 0.40, -7.42), (2.20, 0.34, 0.10))
    box(grille, (0, -0.78, -7.44), (3.70, 0.20, 0.08))
    chrome = Mesh('Chrome', CHROME, metallic=.95, roughness=.16)
    for dx in (-1.62, -0.96, 0.96, 1.62):
        tip = Mesh('x')
        revolve(tip, [(0.16, -0.16), (0.185, 0.0), (0.16, 0.16)], 14, axis='z', tile=TILE_PANEL)
        chrome.merge(tip, (dx, -1.00, 7.54))
    glass = Mesh('Glass', GLASS, metallic=.05, roughness=.06)
    roof_patch(glass, [-2.55, -2.2, -1.8, -1.4, -1.0, -0.65],
               [-0.80, -0.55, -0.28, 0.0, 0.28, 0.55, 0.80], 0.035)
    roof_patch(glass, [2.05, 2.35, 2.65, 2.95, 3.25, 3.55, 3.85],
               [-0.72, -0.48, -0.24, 0.0, 0.24, 0.48, 0.72], 0.035)
    for side in (-1, 1):
        side_panel(glass, [-1.35, -1.0, -0.6, -0.2, 0.2, 0.6], [1.62, 1.85, 2.05, 2.25], side)
        side_panel(glass, [0.95, 1.25, 1.55, 1.85], [1.62, 1.85, 2.05, 2.20], side)
    lamps = Mesh('Lamp', LAMP, metallic=.1, roughness=.12)
    for sx in (-1, 1):
        box(lamps, (sx * 1.95, 0.70, -7.44), (1.30, 0.26, 0.12))
        box(lamps, (sx * 1.42, 0.30, -7.48), (0.42, 0.13, 0.09))
    tails = Mesh('Tail', TAIL, metallic=.1, roughness=.22)
    for sx in (-1, 1):
        box(tails, (sx * 1.86, 0.74, 7.52), (1.90, 0.24, 0.10))
    box(tails, (0, 0.74, 7.50), (1.60, 0.09, 0.08))
    groups['coupe_body.glb'] = [paint, carbon, grille, chrome]
    groups['coupe_glass.glb'] = [glass]
    groups['coupe_lights.glb'] = [lamps, tails]

    tyre = Mesh('Rubber', RUBBER, metallic=.0, roughness=.88)
    revolve(tyre, [(0.92, -0.52), (1.04, -0.55), (1.18, -0.54), (1.28, -0.46), (1.33, -0.30),
                   (1.33, 0.30), (1.28, 0.46), (1.18, 0.54), (1.04, 0.55), (0.92, 0.52),
                   (0.90, 0.34), (0.90, -0.34)], 30, axis='x',
            tile=TILE_WHEEL_U, tile_v=TILE_WHEEL_V)
    rim = Mesh('Rim', RIM, metallic=.92, roughness=.22)
    revolve(rim, [(0.26, 0.30), (0.55, 0.34), (0.80, 0.36), (0.88, 0.42), (0.84, 0.47),
                  (0.55, 0.46), (0.30, 0.42), (0.26, 0.32)], 30, axis='x',
            tile=TILE_WHEEL_U, tile_v=TILE_WHEEL_V)
    for k in range(5):
        a = k * math.tau / 5
        v = []
        for (rr, ax, wd) in [(0.30, 0.38, 0.12), (0.86, 0.38, 0.08)]:
            v.append((ax, math.cos(a) * rr - math.sin(a) * wd, math.sin(a) * rr + math.cos(a) * wd))
            v.append((ax, math.cos(a) * rr + math.sin(a) * wd, math.sin(a) * rr - math.cos(a) * wd))
            v.append((ax + 0.08, math.cos(a) * rr + math.sin(a) * wd, math.sin(a) * rr - math.cos(a) * wd))
            v.append((ax + 0.08, math.cos(a) * rr - math.sin(a) * wd, math.sin(a) * rr + math.cos(a) * wd))
        f = [[0, 1, 2], [0, 2, 3], [4, 6, 5], [4, 7, 6], [0, 3, 7], [0, 7, 4],
             [1, 5, 6], [1, 6, 2], [0, 4, 5], [0, 5, 1], [3, 2, 6], [3, 6, 7]]
        add_tris(rim, v, f)
    rim.uv = cyl_uvs(rim.v, 'x', TILE_WHEEL_U, TILE_WHEEL_V)
    disc = Mesh('Disc', (0.28, 0.29, 0.31), metallic=.85, roughness=.38)
    revolve(disc, [(0.28, 0.18), (0.70, 0.18), (0.70, 0.25), (0.28, 0.25)], 26, axis='x',
            tile=TILE_WHEEL_U, tile_v=TILE_WHEEL_V)
    caliper = Mesh('Caliper', CALIPER, metallic=.35, roughness=.38)
    box(caliper, (0.26, 0.50, 0.14), (0.24, 0.34, 0.30))
    groups['wheel.glb'] = [tyre, rim, disc, caliper]

    dash = Mesh('Dash', (0.07, 0.08, 0.09), metallic=.05, roughness=.75)
    box(dash, (0, 1.66, -1.35), (4.30, 0.34, 1.00))
    box(dash, (0, 1.86, -1.76), (4.10, 0.14, 0.30))
    seats = Mesh('Seat', (0.09, 0.095, 0.105), metallic=.05, roughness=.8)
    for sx in (-1, 1):
        box(seats, (sx * 1.02, 1.72, 0.40), (1.00, 0.34, 1.10))
        box(seats, (sx * 1.02, 2.26, 0.94), (1.00, 0.92, 0.24))
        box(seats, (sx * 1.02, 2.66, 0.92), (0.60, 0.22, 0.22))
    sw = Mesh('Wheel', (0.05, 0.05, 0.06), metallic=.1, roughness=.6)
    tmp = Mesh('x')
    revolve(tmp, [(0.24, -0.05), (0.29, 0.0), (0.24, 0.05)], 18, axis='y', tile=TILE_PANEL)
    sw.merge(tmp, (-1.02, 1.90, -1.08))
    groups['coupe_interior.glb'] = [dash, seats, sw]

    # Every mesh must leave with UVs: a SurfaceAppearance cannot be applied to a
    # mesh that has none, and a half-mapped mesh would tile at two different scales.
    # The body already has arc-length UVs from loft_body; the rest are panels, boxes
    # and small parts, which read correctly under a box projection.
    for meshes in groups.values():
        for m in meshes:
            if len(m.uv) != len(m.v):
                m.uv = box_uvs(m.v, m.n, MESH_TILES.get(m.name, TILE_PANEL))
    return groups


def write_obj(path, meshes):
    with open(path, 'w') as f:
        f.write('# Afterlight coupe, generated by tools/make_car.py\n')
        base = 1
        for m in meshes:
            f.write('o %s\n' % m.name)
            for v in m.v:
                f.write('v %.4f %.4f %.4f\n' % v)
            for n in m.n:
                f.write('vn %.4f %.4f %.4f\n' % n)
            for k in range(0, len(m.i), 3):
                a, b, c = m.i[k], m.i[k + 1], m.i[k + 2]
                f.write('f %d//%d %d//%d %d//%d\n' % (a + base, a + base, b + base, b + base, c + base, c + base))
            base += len(m.v)


if __name__ == '__main__':
    groups = build()
    report = []
    for name, meshes in groups.items():
        path = str(ROOT / 'assets' / name)
        size = write_glb(path, meshes, MAPS)
        write_obj(path.replace('.glb', '.obj'), meshes)
        allv = np.array([v for m in meshes for v in m.v])
        lo = allv.min(axis=0)
        hi = allv.max(axis=0)
        report.append({'file': name, 'bytes': size, 'tris': sum(m.tris() for m in meshes),
                       'bbox': [round(float(x), 2) for x in list(lo) + list(hi)]})
    print(json.dumps(report, indent=1))
