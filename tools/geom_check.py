"""Geometry checks that do not need eyes: bbox inflation from unreferenced verts,
arch/wheel fit, and whether the glass panels face outwards."""
import sys, json, struct
import numpy as np
sys.path.insert(0, './tools')

def load(path):
    d = open(path, 'rb').read()
    off = 12; js = None; bin_ = None
    while off < len(d):
        ln, typ = struct.unpack('<II', d[off:off + 8]); ch = d[off + 8:off + 8 + ln]; off += 8 + ln
        if typ == 0x4E4F534A: js = json.loads(ch)
        else: bin_ = ch
    def acc(i):
        a = js['accessors'][i]; bv = js['bufferViews'][a['bufferView']]
        st = bv.get('byteOffset', 0) + a.get('byteOffset', 0); n = a['count']
        if a['type'] == 'VEC3':
            return np.frombuffer(bin_, '<f4', n * 3, st).reshape(n, 3).astype('f8')
        return np.frombuffer(bin_, '<u4', n, st).astype('i8')
    out = []
    for prim in js['meshes'][0]['primitives']:
        v = acc(prim['attributes']['POSITION']); n = acc(prim['attributes']['NORMAL'])
        idx = acc(prim['indices']).reshape(-1, 3)
        out.append((js['materials'][prim['material']]['name'], v, n, idx))
    return out

A = './assets/'

print('== bbox: every vertex vs referenced vertices ==')
for p in (A + 'coupe_body.glb', A + 'coupe_glass.glb', A + 'traffic/traffic_sedan.glb',
          A + 'traffic/traffic_van.glb'):
    for name, v, n, idx in load(p):
        used = np.zeros(len(v), bool); np.logical_or.at(used, idx.ravel(), True)
        if (~used).sum() == 0: continue
        lo_all, hi_all = v.min(0), v.max(0)
        lo_u, hi_u = v[used].min(0), v[used].max(0)
        d = np.abs(np.concatenate([lo_all - lo_u, hi_all - hi_u])).max()
        print('  %-22s %-8s unreferenced %4d  bbox inflation %.4f studs  (all %.2f..%.2f vs used %.2f..%.2f)'
              % (p.split('assets/')[1], name, (~used).sum(), d, lo_all[0], hi_all[0], lo_u[0], hi_u[0]))

print()
print('== coupe: arch opening vs wheel ==')
body = load(A + 'coupe_body.glb')
v = body[0][1]
# arch centres from make_car
for cz, az in ((-4.55, 'front'), (4.50, 'rear')):
    sel = np.abs(v[:, 2] - cz) < 0.2
    if sel.any():
        print('  %s arch z=%.2f: body x extent %.2f..%.2f at that z, min y %.2f'
              % (az, cz, v[sel][:, 0].min(), v[sel][:, 0].max(), v[sel][:, 1].min()))
w = load(A + 'wheel.glb')
wv = w[0][1]
print('  wheel: x %.2f..%.2f (width %.2f), radius %.2f, axle y in game = -0.46'
      % (wv[:, 0].min(), wv[:, 0].max(), wv[:, 0].max() - wv[:, 0].min(), wv[:, 1].max()))
print('  -> wheel outer face must land inside the arch x band; arch radius 1.58 vs wheel radius %.2f'
      % wv[:, 1].max())

print()
print('== glass panel orientation (winding normal vs outward direction) ==')
g = load(A + 'coupe_glass.glb')[0]
v, n, idx = g[1], g[2], g[3]
a, b, c = v[idx[:, 0]], v[idx[:, 1]], v[idx[:, 2]]
fn = np.cross(b - a, c - a); ln = np.linalg.norm(fn, axis=1); ln[ln == 0] = 1; fn /= ln[:, None]
cen = (a + b + c) / 3
roof = cen[:, 1] > 2.35
sideR = (~roof) & (cen[:, 0] > 1.5)
sideL = (~roof) & (cen[:, 0] < -1.5)
for lab, sel, want in (('roof', roof, (0, 1, 0)), ('right side', sideR, (1, 0, 0)),
                       ('left side', sideL, (-1, 0, 0))):
    if sel.sum() == 0: print('  %-11s no triangles' % lab); continue
    d = fn[sel] @ np.array(want, 'f8')
    print('  %-11s tris %3d  outward %.0f%%  inward %.0f%%' %
          (lab, sel.sum(), 100 * (d > 0).mean(), 100 * (d < 0).mean()))

print()
print('== traffic: tyre outer face vs body flank ==')
for nm in ('sedan', 'suv', 'van', 'pickup'):
    m = load(A + 'traffic/traffic_%s.glb' % nm)
    # Primitive order is Paint, Glass, Lamp, Tail, Tyre, Rim. Selecting m[1]
    # accidentally measures the glass, not the wheel.
    body = next(part for part in m if part[0] == 'Paint')
    tyre = next(part for part in m if part[0] == 'Tyre')
    bv, wv = body[1], tyre[1]
    delta = bv[:, 0].max() - wv[:, 0].max()
    print('  %-7s body max x %.2f  tyre outer x %.2f  flank-minus-tyre %.2f studs'
          % (nm, bv[:, 0].max(), wv[:, 0].max(), delta))
