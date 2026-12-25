"""Targeted, geometry-aware checks for the Afterlight asset fixes.

Some parts are open panels or open profiles of revolution, so a single signed-
volume or bounding-box test is not valid for the whole file. This script uses
welded connected components for closed solids and a specific radial/glass test
for the open parts. It deliberately does not claim that an open rim can be
proved outward by a radial test.
"""
import sys
import glob
import numpy as np
from scipy.spatial import cKDTree

sys.path.insert(0, './tools')
from validate_glb import load, acc

A = './assets/'
ok = True


def parts(path):
    *_, js, bin_ = load(path)
    for prim in js['meshes'][0]['primitives']:
        yield (js['materials'][prim['material']]['name'],
               acc(js, bin_, prim['attributes']['POSITION']).astype(float),
               acc(js, bin_, prim['attributes']['NORMAL']).astype(float),
               acc(js, bin_, prim['indices']).reshape(-1, 3))


def tri(v, t):
    fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    ln = np.linalg.norm(fn, axis=1)
    ln[ln == 0] = 1
    return fn / ln[:, None], (v[t[:, 0]] + v[t[:, 1]] + v[t[:, 2]]) / 3


def signed_volume(v, t):
    return float(np.einsum('ij,ij->i', v[t[:, 0]],
                           np.cross(v[t[:, 1]], v[t[:, 2]])).sum() / 6)


def report(label, pct, thresh=99.0):
    global ok
    good = pct >= thresh
    ok = ok and good
    print('  %-58s %6.1f%%  %s' % (label, pct, 'PASS' if good else 'CHECK'))


def check(label, condition, detail=''):
    global ok
    ok = ok and bool(condition)
    print('  %-58s %s %s' % (label, 'PASS' if condition else 'CHECK', detail))


def welded_components(v, t, tol=1e-4):
    """Weld coincident positions, then find triangle-connected components.

    A hard-edged box intentionally has four vertices per face. Without welding,
    each face looks like a separate open component and its signed volume is
    meaningless. Welding restores the actual box topology for this audit only;
    the exported GLB keeps the hard-edge vertices and their distinct normals.
    """
    keys = [tuple(np.round(x / tol).astype(np.int64)) for x in v]
    ids = {}
    wid = []
    coords = []
    for i, key in enumerate(keys):
        if key not in ids:
            ids[key] = len(coords)
            coords.append(v[i])
        wid.append(ids[key])
    wt = np.asarray(wid, dtype=np.int64)[t]
    parent = list(range(len(coords)))

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    for triangle in wt:
        for other in triangle[1:]:
            a, b = find(int(triangle[0])), find(int(other))
            if a != b:
                parent[b] = a
    groups = {}
    for k, triangle in enumerate(wt):
        groups.setdefault(find(int(triangle[0])), []).append(k)
    return np.asarray(coords), wt, list(groups.values())


def is_closed(wt, indices):
    edges = {}
    for k in indices:
        triangle = wt[k]
        for a, b in ((triangle[0], triangle[1]),
                     (triangle[1], triangle[2]),
                     (triangle[2], triangle[0])):
            edge = tuple(sorted((int(a), int(b))))
            edges[edge] = edges.get(edge, 0) + 1
    return bool(edges) and all(count == 2 for count in edges.values())


# ---------------------------------------------------------------- wheels
print('== wheel.glb: tread and disc bands must face radially out ==')
for name, v, n, t in parts(A + 'wheel.glb'):
    if name not in ('Rubber', 'Disc'):
        continue
    fn, cen = tri(v, t)
    r = np.linalg.norm(cen[:, 1:3], axis=1)
    band = r > (1.20 if name == 'Rubber' else 0.65)
    d = fn[band, 1] * cen[band, 1] + fn[band, 2] * cen[band, 2]
    report('wheel.glb/%s radial band (%d tris)' % (name, band.sum()),
           100 * (d > 0).mean())

print('== steering wheel: revolution normals vs radial direction ==')
for name, v, n, t in parts(A + 'coupe_interior.glb'):
    if name != 'Wheel':
        continue
    fn, cen = tri(v, t)
    c = (v.min(0) + v.max(0)) / 2
    radial = np.stack([cen[:, 0] - c[0], np.zeros(len(cen)),
                       cen[:, 2] - c[2]], 1)
    rl = np.linalg.norm(radial, axis=1)
    rl[rl == 0] = 1
    d = (fn * radial / rl[:, None]).sum(1)
    report('coupe_interior.glb/Wheel radial (%d tris)' % len(t),
           100 * (d > 0).mean())


# ---------------------------------------------------------------- arch liners
print('== coupe arch liners: normals must point toward the axle ==')
for name, v, n, t in parts(A + 'coupe_body.glb'):
    if name != 'Carbon':
        continue
    wv, wt, groups = welded_components(v, t)
    for indices in groups:
        # Each arch liner is one 22-segment strip: 44 triangles. Box components
        # have 12 triangles and are covered by the closed-component audit below.
        if len(indices) != 44:
            continue
        tt = wt[np.asarray(indices)]
        fn, cen = tri(wv, tt)
        unique_v = wv[np.unique(tt)]
        cz = (unique_v[:, 2].min() + unique_v[:, 2].max()) / 2
        radial = np.stack([np.zeros(len(cen)), cen[:, 1] + 0.46,
                           cen[:, 2] - cz], 1)
        radial /= np.linalg.norm(radial, axis=1)[:, None]
        d = (fn * radial).sum(1)
        side = 'right' if cen[:, 0].mean() > 0 else 'left'
        report('arch liner %s z=%+.2f (%d tris)' % (side, cz, len(tt)),
               100 * (d < 0).mean())


# ---------------------------------------------------------------- glass
def body_normals(path, mat):
    bv, bn, bt = [p for p in parts(path) if p[0] == mat][0][1:]
    fn_b = tri(bv, bt)[0]
    accumulated = np.zeros_like(bv)
    for k in range(3):
        np.add.at(accumulated, bt[:, k], fn_b)
    lengths = np.linalg.norm(accumulated, axis=1)
    lengths[lengths == 0] = 1
    accumulated /= lengths[:, None]
    return bv, accumulated


print('== glass: winding normal vs the body surface normal ==')
for glass_file, body_file, bmat in (
        ('coupe_glass.glb', 'coupe_body.glb', 'Paint'),
        ('traffic/traffic_sedan.glb', 'traffic/traffic_sedan.glb', 'Paint')):
    bv, bn2 = body_normals(A + body_file, bmat)
    tree = cKDTree(bv)
    for name, v, n, t in parts(A + glass_file):
        if name != 'Glass':
            continue
        fn, cen = tri(v, t)
        _, idx = tree.query(cen)
        d = (fn * bn2[idx]).sum(1)
        report('%s/Glass (%d tris)' % (glass_file, len(t)),
               100 * (d > 0.3).mean(), 90.0)


# ---------------------------------------------------------------- closed solids
print('== welded closed components: signed volume must be positive ==')
closed_total = 0
for path in sorted(glob.glob(A + '*.glb') + glob.glob(A + 'traffic/*.glb')
                   + glob.glob(A + 'world/*.glb')):
    file_closed = 0
    minimum = float('inf')
    failures = []
    for name, v, n, t in parts(path):
        wv, wt, groups = welded_components(v, t)
        for indices in groups:
            if not is_closed(wt, indices):
                continue
            volume = signed_volume(wv, wt[np.asarray(indices)])
            file_closed += 1
            minimum = min(minimum, volume)
            if volume <= 1e-7:
                failures.append('%s component %d (%+.5f)' % (name, len(failures), volume))
    closed_total += file_closed
    if file_closed:
        check('%s: %d closed components' % (path.split('assets/')[-1], file_closed),
              not failures, 'min volume %+.4f' % minimum)
        for failure in failures:
            print('    ', failure)
print('  total closed components checked:', closed_total)


# ---------------------------------------------------------------- traffic materials
print('== traffic materials, arch clearance and stance ==')
from make_traffic import SPECS
expected = {'Paint', 'Glass', 'Lamp', 'Tail', 'Tyre', 'Rim'}
for path in sorted(glob.glob(A + 'traffic/*.glb')):
    ps = list(parts(path))
    names = {p[0] for p in ps}
    check(path.split('/')[-1] + ': six material slots', names == expected,
          ','.join(sorted(names)))
    body = next(p for p in ps if p[0] == 'Paint')
    tyre = next(p for p in ps if p[0] == 'Tyre')
    # This is a stance sanity check, not an arch-clearance proof. The arch cut
    # is circular in z/y; the outer tyre face should be approximately flush
    # with the widest body flank, not buried inside it.
    delta = body[1][:, 0].max() - tyre[1][:, 0].max()
    check(path.split('/')[-1] + ': tyre/flank stance', abs(delta) <= 0.10,
          'flank-minus-tyre %.3f studs' % delta)
    contact = tyre[1][:, 1].min()
    check(path.split('/')[-1] + ': tyre contact height', abs(contact) <= 0.01,
          'lowest tyre y %.4f studs' % contact)

    # Check the lower outer flank inside each arch circle. A correct cut has no
    # body triangles there at either the front or rear wheel station.
    spec = SPECS[path.split('traffic_')[-1].split('.glb')[0]]
    bv, bt = body[1], body[3]
    centers = (bv[bt[:, 0]] + bv[bt[:, 1]] + bv[bt[:, 2]]) / 3
    wheel_y = (tyre[1][:, 1].min() + tyre[1][:, 1].max()) / 2
    arch_counts = []
    for z in sorted({z for z, _ in spec['wheels']}):
        d2 = (centers[:, 2] - z) ** 2 + (centers[:, 1] - wheel_y) ** 2
        in_arch = ((d2 < (spec['arch_r'] * 0.92) ** 2) &
                   (np.abs(centers[:, 0]) > spec['W'] * 0.5 * 0.55) &
                   (centers[:, 1] < wheel_y + spec['arch_r']))
        arch_counts.append(int(in_arch.sum()))
    check(path.split('/')[-1] + ': front/rear arch clearance', not any(arch_counts),
          'body triangles in arch regions %s' % arch_counts)


print()
print('ALL CHECKS PASS' if ok else 'SOME CHECKS NEED A LOOK')
sys.exit(0 if ok else 1)
