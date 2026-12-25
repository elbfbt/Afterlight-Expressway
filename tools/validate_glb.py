"""Independent GLB check: container, accessor bounds, index range, normal health,
and whether the triangle winding agrees with the stored vertex normals."""
import sys, json, struct
import numpy as np

def load(path):
    d = open(path, 'rb').read()
    magic, ver, total = struct.unpack('<4sII', d[:12])
    assert magic == b'glTF', 'bad magic'
    off = 12; js = None; bin_ = None
    while off < len(d):
        ln, typ = struct.unpack('<II', d[off:off + 8]); ch = d[off + 8:off + 8 + ln]; off += 8 + ln
        if typ == 0x4E4F534A: js = json.loads(ch)
        elif typ == 0x004E4942: bin_ = ch
    return ver, total, len(d), js, bin_

def acc(js, bin_, i):
    a = js['accessors'][i]; bv = js['bufferViews'][a['bufferView']]
    st = bv.get('byteOffset', 0) + a.get('byteOffset', 0); n = a['count']
    ct = {5126: ('<f4', 4), 5125: ('<u4', 4), 5123: ('<u2', 2), 5121: ('<u1', 1)}[a['componentType']]
    ncomp = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
    need = st + n * ncomp * ct[1]
    assert need <= len(bin_), 'accessor %d overruns BIN (%d > %d)' % (i, need, len(bin_))
    arr = np.frombuffer(bin_, dtype=ct[0], count=n * ncomp, offset=st)
    return arr.reshape(n, ncomp) if ncomp > 1 else arr

def check(path):
    ver, total, size, js, bin_ = load(path)
    rep = {'file': path.split('/')[-1], 'gltf': ver, 'header_total': total, 'file_size': size,
           'container_ok': total == size, 'meshes': [], 'errors': []}
    if js['buffers'][0]['byteLength'] != len(bin_):
        rep['errors'].append('buffer byteLength %d != BIN chunk %d' % (js['buffers'][0]['byteLength'], len(bin_)))
    for i, bv in enumerate(js['bufferViews']):
        if bv.get('byteOffset', 0) + bv['byteLength'] > len(bin_):
            rep['errors'].append('bufferView %d overruns BIN' % i)
        # The writer uses float32 and uint32 accessors. Keeping every view on a
        # four-byte boundary also covers images followed by vertex data.
        if bv.get('byteOffset', 0) % 4:
            rep['errors'].append('bufferView %d is not four-byte aligned' % i)
    for i, a in enumerate(js['accessors']):
        bv = js['bufferViews'][a['bufferView']]
        component_size = {5126: 4, 5125: 4, 5123: 2, 5121: 1}[a['componentType']]
        absolute_offset = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
        if absolute_offset % component_size:
            rep['errors'].append('accessor %d is not component-aligned' % i)
    for prim in js['meshes'][0]['primitives']:
        v = acc(js, bin_, prim['attributes']['POSITION'])
        n = acc(js, bin_, prim['attributes']['NORMAL'])
        idx = acc(js, bin_, prim['indices'])
        if idx.max() >= len(v): rep['errors'].append('index %d >= vertex count %d' % (idx.max(), len(v)))
        t = idx.reshape(-1, 3)
        a, b, c = v[t[:, 0]], v[t[:, 1]], v[t[:, 2]]
        fn = np.cross(b - a, c - a)
        ln = np.linalg.norm(fn, axis=1); area2 = ln.copy(); ln[ln == 0] = 1
        fn = fn / ln[:, None]
        nl = np.linalg.norm(n, axis=1)
        # per-triangle: does the winding normal agree with the stored vertex normals?
        dots = (fn[:, None, :] * n[t]).sum(axis=2)   # (tris, 3)
        agree = (dots > 0).sum(axis=1)
        inward = int((agree == 0).sum())             # all three vertex normals oppose the winding
        mixed = int(((agree > 0) & (agree < 3)).sum())
        rep.setdefault('mixed_tris', 0)
        rep['mixed_tris'] += mixed
        degen = int((area2 < 1e-9).sum())
        if not np.isfinite(v).all() or not np.isfinite(n).all():
            rep['errors'].append('non-finite position or normal')
        mm = prim['attributes'].get('TEXCOORD_0')
        if mm is not None:
            uv = acc(js, bin_, mm)
            if not np.isfinite(uv).all():
                rep['errors'].append('non-finite UV')
        tangent_ref = prim['attributes'].get('TANGENT')
        if tangent_ref is not None:
            tangent = acc(js, bin_, tangent_ref)
            lengths = np.linalg.norm(tangent[:, :3], axis=1)
            orthogonal = np.abs((tangent[:, :3] * n).sum(axis=1))
            if (not np.isfinite(tangent).all() or
                    np.any(np.abs(lengths - 1.0) > 1e-3) or
                    np.any(orthogonal > 1e-3) or
                    np.any(np.abs(np.abs(tangent[:, 3]) - 1.0) > 1e-3)):
                rep['errors'].append('invalid tangent frame')
        rep['meshes'].append({
            'mat': js['materials'][prim['material']]['name'],
            'tris': len(t), 'verts': len(v),
            'min': [round(float(x), 3) for x in v.min(0)], 'max': [round(float(x), 3) for x in v.max(0)],
            'norm_len_min': round(float(nl.min()), 4), 'norm_len_max': round(float(nl.max()), 4),
            'winding_agrees': '%d/%d' % (len(t) - inward, len(t)),
            'pct_inward': round(100.0 * inward / len(t), 3),
            'inward_count': inward, 'mixed_count': mixed, 'mixed': mixed,
            'degenerate': degen, 'uv': mm is not None,
            'doubleSided': js['materials'][prim['material']].get('doubleSided', False),
        })
        # accessor min/max must match the data
        pa = js['accessors'][prim['attributes']['POSITION']]
        if 'min' in pa and not np.allclose(pa['min'], v.min(0), atol=1e-4):
            rep['errors'].append('POSITION min mismatch %s vs %s' % (pa['min'], v.min(0)))
        if 'max' in pa and not np.allclose(pa['max'], v.max(0), atol=1e-4):
            rep['errors'].append('POSITION max mismatch')
    return rep

if __name__ == '__main__':
    for p in sys.argv[1:]:
        r = check(p)
        print('==', r['file'], 'glTF', r['gltf'], 'container_ok', r['container_ok'],
              'header', r['header_total'], 'file', r['file_size'])
        for m in r['meshes']:
            print('   %-10s tris %6d verts %6d  bbox %s..%s  |n| %.3f..%.3f  inward %5.2f%% (%d)  mixed %5d  degen %d  uv %s  ds %s'
                  % (m['mat'], m['tris'], m['verts'], m['min'], m['max'], m['norm_len_min'],
                     m['norm_len_max'], m['pct_inward'], m['inward_count'], m['mixed'], m['degenerate'], m['uv'], m['doubleSided']))
        for e in r['errors']: print('   ERROR:', e)
