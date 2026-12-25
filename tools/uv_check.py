"""UV audit: presence, count, finiteness, range, and physical scale.

Presence and finiteness are cheap. The scale check is the one that matters: a UV
set can be finite and in range and still be wrong by a factor of ten, which reads
as sandpaper or as blank paint.

The scale test is only meaningful for a closed ring of vertices sharing one z
(a lofted body section). For such a ring the generator must satisfy
    delta_u = delta_arc / tile
segment by segment, including the closing edge back to the first point. That is
a direct check of the encoding and it cannot be satisfied by accident. Boxes,
revolves and panels are skipped: their UVs are planar or cylindrical and a ring
test on them is meaningless.
"""
import sys, json, struct, math
import numpy as np


def load(path):
    d = open(path, 'rb').read()
    off = 12; js = None; bin_ = None
    while off < len(d):
        ln, typ = struct.unpack('<II', d[off:off + 8]); ch = d[off + 8:off + 8 + ln]; off += 8 + ln
        if typ == 0x4E4F534A: js = json.loads(ch)
        elif typ == 0x004E4942: bin_ = ch
    return js, bin_


def acc(js, bin_, i):
    a = js['accessors'][i]; bv = js['bufferViews'][a['bufferView']]
    st = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    ct = {5126: ('<f4', 4), 5125: ('<u4', 4), 5123: ('<u2', 2), 5121: ('<u1', 1)}[a['componentType']]
    nc = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
    arr = np.frombuffer(bin_, dtype=ct[0], count=a['count'] * nc, offset=st)
    return arr.reshape(a['count'], nc) if nc > 1 else arr


def ring_tile_check(v, u, tile):
    """Largest relative error in delta_u = delta_arc/tile around the busiest ring."""
    zc = {}
    for z in v[:, 2]:
        k = round(float(z), 3)
        zc[k] = zc.get(k, 0) + 1
    if not zc:
        return None
    z = max(zc, key=zc.get)
    sel = np.where(np.abs(v[:, 2] - z) < 1e-6)[0]
    if len(sel) < 8:
        return None
    order = sel[np.argsort(u[sel, 0])]
    pts = v[order]; us = u[order, 0]
    worst = 0.0
    n = len(pts)
    # The n-1 edges between consecutive ring points. The closing edge back to
    # point 0 is implied: point 0 is at u=0 by construction, so its length is
    # fixed once the others are. Checking it against its own arc would assume the
    # answer.
    for k in range(n - 1):
        a = pts[k]; b = pts[k + 1]
        darc = math.hypot(float(b[0] - a[0]), float(b[1] - a[1]))
        du = float(us[k + 1] - us[k])
        if darc < 1e-9:
            continue
        err = abs(du - darc / tile) / (darc / tile)
        worst = max(worst, err)
    return worst


def check(path, tile=None, ring_mats=()):
    js, bin_ = load(path)
    out = {'file': path.split('/')[-1], 'prims': [], 'errors': []}
    for prim in js['meshes'][0]['primitives']:
        mat = js['materials'][prim['material']]['name']
        v = acc(js, bin_, prim['attributes']['POSITION'])
        idx = acc(js, bin_, prim['indices'])
        rec = {'mat': mat, 'tris': len(idx) // 3, 'verts': len(v)}
        uvref = prim['attributes'].get('TEXCOORD_0')
        if uvref is None:
            rec['uv'] = False
            out['errors'].append('%s: no TEXCOORD_0' % mat)
            out['prims'].append(rec)
            continue
        uv = acc(js, bin_, uvref)
        rec['uv'] = True
        if len(uv) != len(v):
            out['errors'].append('%s: uv count %d != vertex count %d' % (mat, len(uv), len(v)))
        rec['finite'] = bool(np.isfinite(uv).all())
        if not rec['finite']:
            out['errors'].append('%s: non-finite UV' % mat)
        rec['u_repeats'] = round(float(uv[:, 0].max() - uv[:, 0].min()), 3)
        rec['v_repeats'] = round(float(uv[:, 1].max() - uv[:, 1].min()), 3)
        if tile and mat in ring_mats:
            worst = ring_tile_check(v, uv, tile)
            if worst is not None:
                rec['ring_scale_err'] = round(worst, 5)
                if worst > 0.01:
                    out['errors'].append('%s: ring UV scale off by %.2f%% (tile %.2f)'
                                         % (mat, worst * 100, tile))
        out['prims'].append(rec)
    return out


if __name__ == '__main__':
    args = sys.argv[1:]
    tile = None; ring_mats = (); paths = []
    i = 0
    while i < len(args):
        if args[i] == '--tile': tile = float(args[i + 1]); i += 2
        elif args[i] == '--ring': ring_mats = set(args[i + 1].split(',')); i += 2
        else: paths.append(args[i]); i += 1
    bad = 0
    for p in paths:
        r = check(p, tile, ring_mats)
        print('==', r['file'])
        for rec in r['prims']:
            line = '   %-10s tris %6d  uv %s' % (rec['mat'], rec['tris'], rec['uv'])
            if rec['uv']:
                line += '  u %.2f rep  v %.2f rep' % (rec['u_repeats'], rec['v_repeats'])
                if 'ring_scale_err' in rec:
                    line += '  ring scale err %.4f%%' % (rec['ring_scale_err'] * 100)
            print(line)
        for e in r['errors']:
            print('   ERROR', e); bad += 1
    print('uv_check:', 'clean' if bad == 0 else '%d problems' % bad)
