"""Four traffic silhouettes, lofted from cross-sections, same pipeline as the coupe.

Units are studs, +Z rearward, origin at ground level between the axles.
"""
import sys, math, json
sys.path.insert(0, '/downloads/afterlight/tools')
import numpy as np
from meshkit import Mesh, revolve, write_glb, catmull

GLASS = (0.05, 0.08, 0.11)
RUBBER = (0.042, 0.045, 0.048)
RIM = (0.55, 0.57, 0.59)
LAMP = (0.95, 0.94, 0.88)
TAIL = (0.52, 0.05, 0.05)
DARK = (0.03, 0.035, 0.04)
CHROME = (0.62, 0.64, 0.66)


def stations(L, W, sill, belt, roof, cab0, cab1, nose=1.6, tail=1.2, roof_flat=0.9):
    """z, half-width, sill y, beltline y, roof y - with a proper greenhouse."""
    z0, z1 = -L / 2, L / 2
    pts = []
    n = 20
    for i in range(n + 1):
        t = i / n
        z = z0 + (z1 - z0) * t
        # width: tapers at the nose and tail, full width in between
        wf = 1.0
        if z < z0 + nose:
            wf = 0.62 + 0.38 * ((z - z0) / nose) ** 0.7
        elif z > z1 - tail:
            wf = 0.70 + 0.30 * ((z1 - z) / tail) ** 0.6
        w = (W / 2) * wf
        # roof: ramp up at the front of the cabin, flat, ramp down at the back
        if z < cab0 - 1.35:
            r = belt
        elif z < cab0:
            k = (z - (cab0 - 1.35)) / 1.35
            r = belt + (roof - belt) * (k ** 1.6)
        elif z <= cab1:
            r = roof if roof_flat else roof
        elif z < cab1 + 1.35:
            k = (z - cab1) / 1.35
            r = roof - (roof - belt) * (k ** 1.5)
        else:
            r = belt
        # sill lifts at the ends so the car does not look like a brick on the floor
        b = sill + (0.10 if (z < z0 + nose * 0.5 or z > z1 - tail * 0.5) else 0.0)
        pts.append((z, w, b, belt, max(r, belt)))
    return pts


def interp_factory(table):
    def interp(z):
        for i in range(len(table) - 1):
            z0, w0, b0, e0, r0 = table[i]
            z1, w1, b1, e1, r1 = table[i + 1]
            if z0 <= z <= z1:
                t = (z - z0) / (z1 - z0)
                t = t * t * (3 - 2 * t)
                return (w0 + (w1 - w0) * t, b0 + (b1 - b0) * t,
                        e0 + (e1 - e0) * t, r0 + (r1 - r0) * t)
        s = table[0] if z < table[0][0] else table[-1]
        return s[1], s[2], s[3], s[4]
    return interp


def half_profile(W, yBot, yBelt, yRoof, samples=26):
    top = max(yRoof, yBelt + 0.06)
    ctrl = [(0.0, yBot), (0.45 * W, yBot - 0.01), (0.84 * W, yBot + 0.06),
            (0.97 * W, yBot + 0.30), (1.00 * W, yBelt - 0.30),
            (0.99 * W, yBelt - 0.04), (0.95 * W, yBelt + 0.04),
            (0.91 * W, yBelt + (top - yBelt) * 0.34), (0.86 * W, top - 0.26),
            (0.70 * W, top - 0.04), (0.0, top)]
    return catmull(ctrl, samples)


def add_tris(mesh, verts, tris):
    v = np.array(verts, dtype=float); t = np.array(tris, dtype=int)
    nn = np.zeros_like(v)
    fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    for k in range(3):
        np.add.at(nn, t[:, k], fn)
    ln = np.linalg.norm(nn, axis=1); ln[ln == 0] = 1
    nn /= ln[:, None]
    mesh.add([tuple(p) for p in v], [tuple(q) for q in nn], [list(q) for q in t])


def build_vehicle(name, table, arch_z, arch_r, axle_y, paint_rgb, extra=None, step=0.42):
    interp = interp_factory(table)
    W_max = max(s[1] for s in table)

    def section(z):
        W, yBot, yBelt, yRoof = interp(z)
        half = half_profile(W, yBot, yBelt, yRoof)
        pts = [(x, y) for x, y in half] + [(-x, y) for x, y in reversed(half[1:-1])]
        return (z, pts)

    zs = []
    z = table[0][0]
    while z < table[-1][0]:
        zs.append(z)
        z += 0.12 if any(abs(z - a) < arch_r + 0.5 for a in arch_z) else step
    zs.append(table[-1][0])
    sections = [section(z) for z in zs]

    body = Mesh('Paint', paint_rgb, metallic=0.45, roughness=0.32)
    n = len(sections[0][1])
    verts, quads = [], []
    for z, pts in sections:
        for x, y in pts:
            verts.append((x, y, z))
    for si in range(len(sections) - 1):
        a, b = si * n, (si + 1) * n
        cz = (sections[si][0] + sections[si + 1][0]) / 2
        for k in range(n):
            k2 = (k + 1) % n
            p0, p1, p2, p3 = verts[a + k], verts[a + k2], verts[b + k2], verts[b + k]
            cx = (p0[0] + p1[0] + p2[0] + p3[0]) / 4
            cy = (p0[1] + p1[1] + p2[1] + p3[1]) / 4
            if abs(cx) > W_max * 0.55 and cy < interp(cz)[2] + 1.05:
                if any((cz - az) ** 2 + (cy - axle_y) ** 2 < arch_r ** 2 for az in arch_z):
                    continue
            quads.append([a + k, a + k2, b + k2, b + k])
    tris = []
    for q in quads:
        tris.append([q[0], q[1], q[2]]); tris.append([q[0], q[2], q[3]])
    add_tris(body, verts, tris)

    def surface_x(z, y, side):
        W, yBot, yBelt, yRoof = interp(z)
        half = half_profile(W, yBot, yBelt, yRoof, 40)
        for i in range(len(half) - 1):
            (x0, y0), (x1, y1) = half[i], half[i + 1]
            if y1 == y0:
                continue
            if min(y0, y1) <= y <= max(y0, y1):
                t = (y - y0) / (y1 - y0)
                return side * (x0 + (x1 - x0) * t)
        return side * half[-1][0]

    glass = Mesh('Glass', GLASS, metallic=0.05, roughness=0.06)
    cab0 = next(s[0] for s in table if s[4] > s[3] + 0.35)
    cab1 = max(s[0] for s in table if s[4] > s[3] + 0.35)
    belt = interp(0.0)[2]
    roof = max(s[4] for s in table)
    # windscreen and backlight as roof patches over the ramps
    for z0, z1 in ((cab0 - 1.25, cab0 + 0.05), (cab1 - 0.05, cab1 + 1.25)):
        vz = [z0 + (z1 - z0) * i / 5 for i in range(6)]
        xs = [-0.78, -0.52, -0.26, 0.0, 0.26, 0.52, 0.78]
        gv, gq = [], []
        for z in vz:
            W, yBot, yBelt, yRoof = interp(z)
            for x in xs:
                gv.append((x * W, max(yRoof, yBelt) + 0.035, z))
        cols = len(xs)
        for i in range(len(vz) - 1):
            for j in range(cols - 1):
                a = i * cols + j
                gq.append([a, a + 1, a + cols + 1, a + cols])
        gt = []
        for q in gq:
            gt.append([q[0], q[1], q[2]]); gt.append([q[0], q[2], q[3]])
        add_tris(glass, gv, gt)
    # side glass follows the flank
    for side in (-1, 1):
        zz = [cab0 + 0.25 + (cab1 - cab0 - 0.5) * i / 4 for i in range(5)]
        yy = [belt + 0.30, belt + (roof - belt) * 0.55, roof - 0.22]
        gv, gq = [], []
        for z in zz:
            for y in yy:
                gv.append((surface_x(z, y, side) + side * 0.03, y, z))
        rows = len(yy)
        for i in range(len(zz) - 1):
            for j in range(rows - 1):
                a = i * rows + j
                gq.append([a, a + 1, (i + 1) * rows + j + 1, (i + 1) * rows + j])
        gt = []
        for q in gq:
            gt.append([q[0], q[1], q[2]]); gt.append([q[0], q[2], q[3]])
        add_tris(glass, gv, gt)

    lamps = Mesh('Lamp', LAMP, metallic=0.1, roughness=0.14)
    tails = Mesh('Tail', TAIL, metallic=0.1, roughness=0.24)
    zf, zr = table[0][0], table[-1][0]
    for sx in (-1, 1):
        xf = abs(surface_x(zf + 0.55, belt - 0.30, sx))
        xr = abs(surface_x(zr - 0.55, belt - 0.26, sx))
        box_face(lamps, (sx * xf * 0.55, belt - 0.30, zf + 0.50), (xf * 0.70, 0.28, 0.20))
        box_face(tails, (sx * xr * 0.55, belt - 0.26, zr - 0.50), (xr * 0.68, 0.24, 0.18))

    body.merge(glass); body.merge(lamps); body.merge(tails)
    if extra:
        extra(body, surface_x)
    return body, zs, sections


def box_face(mesh, center, size):
    cx, cy, cz = center
    sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
    v = [(cx - sx, cy - sy, cz - sz), (cx + sx, cy - sy, cz - sz),
         (cx + sx, cy + sy, cz - sz), (cx - sx, cy + sy, cz - sz),
         (cx - sx, cy - sy, cz + sz), (cx + sx, cy - sy, cz + sz),
         (cx + sx, cy + sy, cz + sz), (cx - sx, cy + sy, cz + sz)]
    f = [[0, 1, 2], [0, 2, 3], [5, 4, 7], [5, 7, 6], [4, 0, 3], [4, 3, 7],
         [1, 5, 6], [1, 6, 2], [3, 2, 6], [3, 6, 7], [4, 5, 1], [4, 1, 0]]
    add_tris(mesh, v, f)


def wheel(mesh):
    tyre = Mesh('Rubber', RUBBER, metallic=0.0, roughness=0.88)
    revolve(tyre, [(0.86, -0.46), (0.98, -0.49), (1.10, -0.48), (1.20, -0.41),
                   (1.24, -0.27), (1.24, 0.27), (1.20, 0.41), (1.10, 0.48),
                   (0.98, 0.49), (0.86, 0.46), (0.84, 0.30), (0.84, -0.30)], 18, axis='x')
    rim = Mesh('Rim', RIM, metallic=0.9, roughness=0.25)
    revolve(rim, [(0.24, 0.26), (0.52, 0.30), (0.76, 0.32), (0.82, 0.38),
                  (0.78, 0.42), (0.52, 0.41), (0.28, 0.37), (0.24, 0.28)], 18, axis='x')
    mesh.merge(tyre); mesh.merge(rim)


SPECS = {
    'sedan': dict(L=15.8, W=7.2, sill=-1.30, belt=1.05, roof=2.95, cab0=-2.2, cab1=2.6,
                  arch=(4.6, 5.0), arch_r=1.42, axle=-0.44, paint=(0.62, 0.63, 0.65),
                  wheels=[(4.6, 2.90), (4.6, -2.90), (-4.6, 2.90), (-4.6, -2.90)]),
    'suv': dict(L=16.6, W=7.9, sill=-1.34, belt=1.32, roof=3.85, cab0=-2.8, cab1=5.0,
                arch=(4.8, 5.2), arch_r=1.56, axle=-0.42, paint=(0.16, 0.17, 0.19),
                wheels=[(4.8, 3.10), (4.8, -3.10), (-4.8, 3.10), (-4.8, -3.10)]),
    'van': dict(L=18.6, W=8.2, sill=-1.30, belt=1.55, roof=4.55, cab0=-6.3, cab1=7.6,
                arch=(5.4, 5.8), arch_r=1.50, axle=-0.40, paint=(0.72, 0.72, 0.70),
                wheels=[(5.4, 3.20), (5.4, -3.20), (-5.4, 3.20), (-5.4, -3.20)]),
    'pickup': dict(L=17.6, W=7.7, sill=-1.26, belt=1.42, roof=3.60, cab0=-3.4, cab1=1.9,
                   arch=(4.9, 5.3), arch_r=1.58, axle=-0.40, paint=(0.36, 0.10, 0.10),
                   wheels=[(4.9, 3.00), (4.9, -3.00), (-4.9, 3.00), (-4.9, -3.00)]),
}


def build():
    groups = {}
    wheel_mesh = Mesh('Wheel'); wheel(wheel_mesh)
    for name, s in SPECS.items():
        table = stations(s['L'], s['W'], s['sill'], s['belt'], s['roof'],
                         s['cab0'], s['cab1'])
        extra = None
        if name == 'pickup':
            def extra(mesh, sxf, s=s):
                # bed walls behind the cab
                for sx in (-1, 1):
                    xw = abs(sxf(5.4, s['belt'] + 0.10, sx))
                    box_face(mesh, (sx * (xw - 0.18), s['belt'] + 0.42, 5.4),
                             (0.36, 0.84, 8.2))
                box_face(mesh, (0, s['belt'] + 0.42, 9.35), (s['W'] * 0.90, 0.84, 0.30))
        body, zs, sections = build_vehicle(name, table, s['arch'], s['arch_r'],
                                           s['axle'], s['paint'], extra)
        lift = -s['axle'] + 1.24          # wheel contact at y = 0
        wheels = Mesh('Wheels')
        for (z, x) in s['wheels']:
            wheels.merge(wheel_mesh, (x, s['axle'], z))
        body.v = [(x, y + lift, z) for (x, y, z) in body.v]
        wheels.v = [(x, y + lift, z) for (x, y, z) in wheels.v]
        groups['traffic_%s.glb' % name] = [body, wheels]
    return groups


if __name__ == '__main__':
    report = []
    for name, meshes in build().items():
        path = '/downloads/afterlight/assets/traffic/' + name
        import os
        os.makedirs(os.path.dirname(path), exist_ok=True)
        size = write_glb(path, meshes)
        allv = np.array([v for m in meshes for v in m.v])
        lo, hi = allv.min(axis=0), allv.max(axis=0)
        report.append({'file': name, 'tris': sum(m.tris() for m in meshes), 'bytes': size,
                       'size': [round(float(hi[i] - lo[i]), 2) for i in range(3)]})
    print(json.dumps(report, indent=1))
