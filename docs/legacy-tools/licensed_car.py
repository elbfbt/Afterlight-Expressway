"""Split a licensed GLB into clean material groups and render studio views.

The models ship as one 'car' material with a noisy baked atlas. Everything here
works off geometry: no part of the baked texture is used for the paint.
"""
import sys, json, struct, math
sys.path.insert(0, '/home/user/afterlight/tools')
import numpy as np
from PIL import Image, ImageDraw, ImageFont

PAINT = (0.055, 0.145, 0.285)
GLASS = (0.016, 0.024, 0.034)
TRIM = (0.60, 0.62, 0.65)
TYRE = (0.035, 0.036, 0.040)
RIM = (0.115, 0.122, 0.135)
DARK = (0.055, 0.058, 0.062)


def read_glb(path):
    d = open(path, 'rb').read()
    off = 12; js = None; bin_ = None
    while off < len(d):
        ln, typ = struct.unpack('<II', d[off:off + 8]); ch = d[off + 8:off + 8 + ln]; off += 8 + ln
        if typ == 0x4E4F534A: js = json.loads(ch)
        else: bin_ = ch
    return js, bin_


def acc(js, bin_, i):
    a = js['accessors'][i]; bv = js['bufferViews'][a['bufferView']]
    st = bv.get('byteOffset', 0) + a.get('byteOffset', 0); n = a['count']
    if a['type'] == 'VEC3':
        return np.frombuffer(bin_, dtype='<f4', count=n * 3, offset=st).reshape(n, 3).astype('f8')
    if a['type'] == 'VEC2':
        return np.frombuffer(bin_, dtype='<f4', count=n * 2, offset=st).reshape(n, 2).astype('f8')
    return np.frombuffer(bin_, dtype='<u4', count=n, offset=st).astype('i8')


def load_parts(path):
    js, bin_ = read_glb(path)
    parts = {}
    for node in js['nodes']:
        mi = node.get('mesh')
        if mi is None:
            continue
        prim = js['meshes'][mi]['primitives'][0]
        v = acc(js, bin_, prim['attributes']['POSITION'])
        n = acc(js, bin_, prim['attributes']['NORMAL'])
        idx = acc(js, bin_, prim['indices'])
        m = node.get('matrix')
        if m:
            M = np.array(m, dtype='f8').reshape(4, 4).T   # glTF stores column-major
            v = v @ M[:3, :3].T + M[:3, 3]
            n = n @ np.linalg.inv(M[:3, :3]).T
            ln = np.linalg.norm(n, axis=1); ln[ln == 0] = 1
            n = n / ln[:, None]
        parts[node.get('name', 'mesh%d' % mi)] = (v, n, idx.reshape(-1, 3))
    return parts


def normals_from(v, tris):
    nn = np.zeros_like(v)
    a, b, c = v[tris[:, 0]], v[tris[:, 1]], v[tris[:, 2]]
    fn = np.cross(b - a, c - a)
    for k in range(3):
        np.add.at(nn, tris[:, k], fn)
    ln = np.linalg.norm(nn, axis=1); ln[ln == 0] = 1
    return nn / ln[:, None]


def tri_normals(v, tris):
    a, b, c = v[tris[:, 0]], v[tris[:, 1]], v[tris[:, 2]]
    fn = np.cross(b - a, c - a)
    ln = np.linalg.norm(fn, axis=1)
    ln[ln == 0] = 1
    return fn / ln[:, None], (a + b + c) / 3.0


def clip_tris(v, tris, plane_y):
    """Split triangles at y = plane_y, so the sill line is straight, not jagged."""
    above, below, extra = [], [], []
    for tri in tris:
        ys = [v[i][1] for i in tri]
        if min(ys) >= plane_y:
            above.append(tuple(int(i) for i in tri)); continue
        if max(ys) <= plane_y:
            below.append(tuple(int(i) for i in tri)); continue
        poly_above, poly_below = [], []
        for k in range(3):
            a, b = int(tri[k]), int(tri[(k + 1) % 3])
            ya, yb = v[a][1], v[b][1]
            (poly_above if ya >= plane_y else poly_below).append(a)
            if (ya - plane_y) * (yb - plane_y) < 0:
                t = (plane_y - ya) / (yb - ya)
                extra.append(v[a] + (v[b] - v[a]) * t)
                idx = len(v) + len(extra) - 1
                poly_above.append(idx); poly_below.append(idx)
        for poly, out in ((poly_above, above), (poly_below, below)):
            for k in range(1, len(poly) - 1):
                out.append((poly[0], poly[k], poly[k + 1]))
    if extra:
        v = np.vstack([v, np.array(extra)])
    return v, np.array(above, dtype='i8').reshape(-1, 3), np.array(below, dtype='i8').reshape(-1, 3)


def classify_body(v, tris, belt_frac=0.66, glass_ny=0.55):
    """Glass = the cabin band: above the beltline, in the z range where the roof
    is, with a normal that is not facing up. Keeps the wing and trunk out."""
    fn, cen = tri_normals(v, tris)
    ymin, ymax = v[:, 1].min(), v[:, 1].max()
    belt = ymin + (ymax - ymin) * belt_frac
    bins = np.arange(v[:, 2].min(), v[:, 2].max() + 0.25, 0.25)
    idx = np.clip(np.digitize(v[:, 2], bins) - 1, 0, len(bins) - 2)
    prof = np.zeros(len(bins) - 1)
    for b in range(len(bins) - 1):
        sel = idx == b
        if sel.any():
            prof[b] = v[sel, 1].max()
    roof_line = belt + 0.45 * (ymax - belt)
    cabin = prof > roof_line
    if cabin.any():
        z0, z1 = bins[:-1][cabin].min(), bins[1:][cabin].max()
    else:
        z0, z1 = v[:, 2].min(), v[:, 2].max()
    in_cabin = (cen[:, 2] > z0 + 0.4) & (cen[:, 2] < z1 - 0.9)
    plane_y = belt + 0.12
    tri_maxy = v[tris][:, :, 1].max(axis=1)
    glass = in_cabin & (np.abs(fn[:, 1]) < glass_ny) & (tri_maxy > plane_y)
    return glass, fn, cen, belt


def split_wheel(v, tris):
    cy, cz = v[:, 1].mean(), v[:, 2].mean()
    r = np.sqrt((v[:, 1] - cy) ** 2 + (v[:, 2] - cz) ** 2)
    rmax = np.percentile(r, 99)
    rt = r[tris].mean(axis=1)
    tyre = rt > 0.92          # tyre sidewall and tread; inside is rim, disc and caliper
    return tyre, rmax


def build_meshes(parts, belt_frac=0.66, glass_ny=0.55):
    body = parts['Body']
    v, n, tris = body
    glass_mask, fn, cen, belt = classify_body(v, tris, belt_frac, glass_ny)
    groups = {'paint': ([], [], []), 'glass': ([], [], [])}

    def emit(key, verts, norms, faces):
        vs, ns, fs = groups[key]
        base = sum(len(x) for x in vs)
        vs.append(verts); ns.append(norms); fs.append(faces + base)

    plane_y = belt + 0.12
    straddle, keep_glass, keep_paint = [], [], []
    for i, t in enumerate(tris):
        ys = [v[t[k]][1] for k in range(3)]
        if glass_mask[i]:
            (straddle if min(ys) < plane_y else keep_glass).append(t)
        else:
            keep_paint.append(t)
    v2, n2 = v, n
    if straddle:
        v2, up, down = clip_tris(v, np.array(straddle, dtype='i8'), plane_y)
        n2 = None
        keep_glass.extend(up.tolist())
        keep_paint.extend(down.tolist())
    emit('paint', v2, n2, np.array(keep_paint, dtype='i8'))
    emit('glass', v2, n2, np.array(keep_glass, dtype='i8'))

    wheels_tyre, wheels_rim = [], []
    for name, (wv, wn, wt) in parts.items():
        if not name.startswith('Wheel'):
            continue
        # uncut: the original wheel geometry, already placed by its node matrix
        wheels_tyre.append((wv, wn, wt))
    flat_groups = {}
    for k, (vs, ns, fs) in groups.items():
        vv = np.vstack(vs); ff = np.concatenate(fs)
        flat_groups[k] = (vv, normals_from(vv, ff), [ff])
    return flat_groups, wheels_tyre, wheels_rim, belt


def write_glb(path, items):
    """items: list of (name, verts, normals, faces, color, metallic, roughness)"""
    buffers = []; views = []; accessors = []; prims = []; materials = []
    offset = 0
    for (name, v, n, f, col, metal, rough) in items:
        v = np.asarray(v, 'f4'); n = np.asarray(n, 'f4'); idx = np.asarray(f, 'u4').reshape(-1)
        data = [v.tobytes(), n.tobytes(), idx.tobytes()]
        targets = [34962, 34962, 34963]
        parts = []
        for d, t in zip(data, targets):
            views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(d), "target": t})
            buffers.append(d); offset += len(d)
            parts.append(len(views) - 1)
        accessors.append({"bufferView": parts[0], "componentType": 5126, "count": len(v), "type": "VEC3",
                          "min": v.min(axis=0).tolist(), "max": v.max(axis=0).tolist()})
        accessors.append({"bufferView": parts[1], "componentType": 5126, "count": len(n), "type": "VEC3"})
        accessors.append({"bufferView": parts[2], "componentType": 5125, "count": len(idx), "type": "SCALAR"})
        materials.append({"name": name, "doubleSided": False, "pbrMetallicRoughness": {
            "baseColorFactor": [*col, 1.0], "metallicFactor": metal, "roughnessFactor": rough}})
        prims.append({"attributes": {"POSITION": len(accessors) - 3, "NORMAL": len(accessors) - 2},
                      "indices": len(accessors) - 1, "material": len(materials) - 1})
    binary = b''.join(buffers)
    while len(binary) % 4:
        binary += b'\x00'
    gltf = {"asset": {"version": "2.0", "generator": "afterlight licensed_car"},
            "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": path.split('/')[-1][:-4]}],
            "meshes": [{"primitives": prims}], "materials": materials,
            "buffers": [{"byteLength": len(binary)}], "bufferViews": views, "accessors": accessors}
    js = json.dumps(gltf, separators=(',', ':')).encode()
    while len(js) % 4:
        js += b' '
    total = 12 + 8 + len(js) + 8 + len(binary)
    with open(path, 'wb') as f:
        f.write(b'glTF' + struct.pack('<II', 2, total))
        f.write(struct.pack('<I', len(js)) + b'JSON' + js)
        f.write(struct.pack('<I', len(binary)) + b'BIN\x00' + binary)
    return total


if __name__ == '__main__':
    src = sys.argv[1] if len(sys.argv) > 1 else '/downloads/01-sports-coupe-jdm-797adddb.glb'
    belt_frac = float(sys.argv[2]) if len(sys.argv) > 2 else 0.66
    parts = load_parts(src)
    print({k: (len(v), len(t)) for k, (v, n, t) in parts.items()})
    groups, wtyre, wrim, belt = build_meshes(parts, belt_frac)
    print('beltline y =', round(belt, 2), 'glass tris', len(groups['glass'][2][0]),
          'paint tris', len(groups['paint'][2][0]))
