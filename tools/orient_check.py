"""Orientation test that matches how each part is built:
 - closed lofted body  -> signed volume
 - surface of revolution -> normal vs radial direction (tread) / vs axis (sidewall)
 - box                  -> stored normal vs direction from the box centre
 - flat panel           -> normal vs the outward direction of the panel
"""
import sys, json, struct
import numpy as np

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
        out.append((js['materials'][prim['material']]['name'],
                    acc(prim['attributes']['POSITION']), acc(prim['attributes']['NORMAL']),
                    acc(prim['indices']).reshape(-1, 3)))
    return out

def tri_normal(v, t):
    fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    ln = np.linalg.norm(fn, axis=1); ln[ln == 0] = 1
    return fn / ln[:, None], (v[t[:, 0]] + v[t[:, 1]] + v[t[:, 2]]) / 3

def pct(x): return round(100 * float(x), 1)

A = './assets/'

print('== wheel.glb: revolution orientation ==')
for name, v, n, t in load(A + 'wheel.glb'):
    fn, cen = tri_normal(v, t)
    r = np.linalg.norm(cen[:, 1:3], axis=1)          # distance from the x axis
    tread = r > 1.15
    radial = np.array([0, 1., 1.])
    d = fn[tread][:, 1:] @ np.array([1., 1.]) if False else (fn[tread][:, 1] * cen[tread][:, 1] + fn[tread][:, 2] * cen[tread][:, 2])
    # sidewall: normal should point along +/-x
    side = ~tread
    dx = np.abs(fn[side][:, 0])
    print('  %-8s tris %4d  tread tris %4d outward %5.1f%%   sidewall |n.x| mean %.2f  (open profile: %s)'
          % (name, len(t), tread.sum(), pct((d > 0).mean()), dx.mean(),
             'yes' if True else 'no'))

print()
print('== box-built parts: stored normal vs outward ==')
for p in (A + 'coupe_body.glb', A + 'coupe_lights.glb', A + 'coupe_interior.glb'):
    for name, v, n, t in load(p):
        if name in ('Paint', 'Chrome', 'Glass'): continue
        c = (v.min(0) + v.max(0)) / 2
        out = np.sign(v - c)
        out[out == 0] = 1
        d = (n * out).sum(1)
        print('  %-22s %-8s verts %4d  normal points outward %5.1f%%  inward %5.1f%%'
              % (p.split('assets/')[1], name, len(v), pct((d > 0).mean()), pct((d < 0).mean())))

print()
print('== lofted body: signed volume (closed mesh) ==')
for p in (A + 'coupe_body.glb', A + 'traffic/traffic_sedan.glb'):
    for name, v, n, t in load(p):
        if name != 'Paint': continue
        vol = np.einsum('ij,ij->i', v[t[:, 0]], np.cross(v[t[:, 1]], v[t[:, 2]])).sum() / 6
        print('  %-24s %-6s signed volume %+.1f  -> %s' % (p.split('assets/')[1], name, vol,
              'OUTWARD (correct)' if vol > 0 else 'INWARD (inside-out)'))

print()
print('== glass panels ==')
for p in (A + 'coupe_glass.glb', A + 'traffic/traffic_sedan.glb'):
    for name, v, n, t in load(p):
        if name != 'Glass': continue
        fn, cen = tri_normal(v, t)
        roof = cen[:, 1] > (v[:, 1].min() + v[:, 1].max()) / 2
        for lab, sel, want in (('roof', roof, (0, 1, 0)),
                               ('right flank', (~roof) & (cen[:, 0] > 0.5), (1, 0, 0)),
                               ('left flank', (~roof) & (cen[:, 0] < -0.5), (-1, 0, 0))):
            if sel.sum() == 0: continue
            d = fn[sel] @ np.array(want, 'f8')
            print('  %-24s %-12s tris %4d  outward %5.1f%%  inward %5.1f%%'
                  % (p.split('assets/')[1], lab, sel.sum(), pct((d > 0).mean()), pct((d < 0).mean())))
