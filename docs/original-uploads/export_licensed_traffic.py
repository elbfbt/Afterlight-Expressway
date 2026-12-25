import sys, os
sys.path.insert(0, '/downloads/afterlight/tools')
from licensed_car import load_parts, build_meshes, write_glb, PAINT, GLASS, TYRE, RIM

OUT = '/downloads/afterlight/assets/licensed/'
os.makedirs(OUT, exist_ok=True)
JOBS = [
    ('02-modern-sedan-aa89504f.glb', 'sedan', 0.70, (0.30, 0.31, 0.33)),
    ('03-muscle-coupe-d52e7300.glb', 'muscle', 0.68, (0.34, 0.09, 0.10)),
]
for src, name, belt, paint in JOBS:
    parts = load_parts('/downloads/' + src)
    groups, wtyre, wrim, beltline = build_meshes(parts, belt)
    pv, pn, pf = groups['paint']
    gv, gn, gf = groups['glass']
    write_glb(OUT + name + '_body.glb', [('Paint', pv, pn, pf[0], paint, 0.55, 0.18)])
    write_glb(OUT + name + '_glass.glb', [('Glass', gv, gn, gf[0], GLASS, 0.0, 0.05)])
    wheels = []
    for i, (v, n, f) in enumerate(wtyre):
        wheels.append(('Tyre%d' % i, v, n, f, TYRE, 0.0, 0.92))
    write_glb(OUT + name + '_wheels.glb', wheels)
    print(name, 'paint', len(pf[0]), 'tris, glass', len(gf[0]), 'tris, belt', round(beltline, 2))
