"""Offline flythrough render of the highway, straight from the build's road maths.

This is a render, not in-game capture: flat directional light, one fog term, no
Roblox lighting, no shadows. It shows the road, the wall, the shoulder stripe,
the traffic and the tunnel at chase height.
"""
import sys, math, json, struct, os, shutil
sys.path.insert(0, '/downloads/afterlight/tools')
import numpy as np
import moderngl
from PIL import Image

R, S, A = 510.0, 2050.0, math.pi * 510.0
LEN = 2 * S + 2 * A
H = S / 2
WALL_X, BARRIER_X = 26.4, -23.8
SPACING = 7304.4 / 184


def sample(s):
    s = s % LEN
    if s < S:
        x, z, dx, dz = -R, H - s, 0.0, -1.0
    elif s < S + A:
        v = s - S; a = v / R
        x, z, dx, dz = -R * math.cos(a), -H - R * math.sin(a), math.sin(a), -math.cos(a)
    elif s < 2 * S + A:
        x, z, dx, dz = R, -H + s - S - A, 0.0, 1.0
    else:
        v = s - 2 * S - A; a = v / R
        x, z, dx, dz = R * math.cos(a), H + R * math.sin(a), -math.sin(a), math.cos(a)
    phase = 2 * math.pi * s / LEN
    y = 20 + math.sin(phase) * 9 + math.sin(phase * 2) * 3
    return np.array([x, y, z]), np.array([dx, 0.0, dz])


def frame(s):
    p, f = sample(s)
    f = f / np.linalg.norm(f)
    right = np.array([-f[2], 0.0, f[0]])
    up = np.cross(f, right)
    return p, f, right, up


class Batch:
    def __init__(self):
        self.v, self.n, self.uv, self.c = [], [], [], []

    def quad(self, p0, p1, p2, p3, n, uvs, col):
        for p, t in ((p0, uvs[0]), (p1, uvs[1]), (p2, uvs[2])):
            self.v.append(p); self.n.append(n); self.uv.append(t); self.c.append(col)
        for p, t in ((p0, uvs[0]), (p2, uvs[2]), (p3, uvs[3])):
            self.v.append(p); self.n.append(n); self.uv.append(t); self.c.append(col)

    def data(self):
        if not self.v:
            return np.zeros((0, 11), dtype='f4')
        return np.hstack([np.array(self.v, 'f4'), np.array(self.n, 'f4'),
                          np.array(self.uv, 'f4'), np.array(self.c, 'f4')]).astype('f4')


def ribbon(batch, s0, s1, x0, x1, dy, tile, col, step=6.0):
    s = s0
    while s < s1:
        s2 = min(s + step, s1)
        p0, f0, r0, u0 = frame(s)
        p1, f1, r1, u1 = frame(s2)
        a = p0 + r0 * x0 + np.array([0, dy, 0])
        b = p0 + r0 * x1 + np.array([0, dy, 0])
        c = p1 + r1 * x1 + np.array([0, dy, 0])
        d = p1 + r1 * x0 + np.array([0, dy, 0])
        nrm = np.cross(b - a, c - a)
        ln = np.linalg.norm(nrm)
        nrm = nrm / ln if ln > 0 else np.array([0, 1, 0])
        batch.quad(a, b, c, d, nrm,
                   [(x0 / tile, s / tile), (x1 / tile, s / tile),
                    (x1 / tile, s2 / tile), (x0 / tile, s2 / tile)], col)
        s = s2


def wall(batch, s0, s1, x, y0, y1, off, tile_u, tile_v, col, step=6.0):
    s = s0
    while s < s1:
        s2 = min(s + step, s1)
        p0, f0, r0, u0 = frame(s)
        p1, f1, r1, u1 = frame(s2)
        a = p0 + r0 * (x + off) + np.array([0, y0, 0])
        b = p0 + r0 * (x + off) + np.array([0, y1, 0])
        c = p1 + r1 * (x + off) + np.array([0, y1, 0])
        d = p1 + r1 * (x + off) + np.array([0, y0, 0])
        n = -r0 if x > 0 else r0
        batch.quad(a, b, c, d, n,
                   [(s / tile_u, y0 / tile_v), (s / tile_u, y1 / tile_v),
                    (s2 / tile_u, y1 / tile_v), (s2 / tile_u, y0 / tile_v)], col)
        s = s2


def box(batch, center, size, col, uv_scale=(1 / 15.0, 1 / 104.0)):
    cx, cy, cz = center
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    faces = [((0, 0, 1), (1, 0, 0), (0, 1, 0)), ((0, 0, -1), (-1, 0, 0), (0, 1, 0)),
             ((1, 0, 0), (0, 0, -1), (0, 1, 0)), ((-1, 0, 0), (0, 0, 1), (0, 1, 0)),
             ((0, 1, 0), (1, 0, 0), (0, 0, 1)), ((0, -1, 0), (1, 0, 0), (0, 0, -1))]
    for nrm, uax, vax in faces:
        pts = []
        for du, dv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            p = np.array([cx, cy, cz], 'f8')
            for k in range(3):
                p[k] += nrm[k] * (hx, hy, hz)[k] + uax[k] * du * (hx, hy, hz)[k] + vax[k] * dv * (hx, hy, hz)[k]
            pts.append(p)
        uvs = [(p @ np.array(uax) * uv_scale[0], p @ np.array(vax) * uv_scale[1]) for p in pts]
        batch.quad(pts[0], pts[1], pts[2], pts[3], np.array(nrm, 'f8'), uvs, col)


def car_rot(f):
    zc = -f / np.linalg.norm(f)
    yc = np.array([0.0, 1.0, 0.0])
    xc = np.cross(yc, zc)
    return np.stack([xc, yc, zc], axis=1)


def load_glb_indexed(path):
    """One merged indexed mesh per file: per-instance draws instead of copies."""
    data = open(path, 'rb').read()
    off = 12; js = None; bin_ = None
    while off < len(data):
        ln, typ = struct.unpack('<II', data[off:off + 8]); chunk = data[off + 8:off + 8 + ln]; off += 8 + ln
        if typ == 0x4E4F534A: js = json.loads(chunk)
        else: bin_ = chunk
    vs, ns, cs, idx = [], [], [], []
    base = 0
    for prim in js['meshes'][0]['primitives']:
        def acc(i):
            a = js['accessors'][i]; bv = js['bufferViews'][a['bufferView']]
            st = bv['byteOffset']; n = a['count']
            if a['type'] == 'VEC3':
                return np.frombuffer(bin_, dtype='<f4', count=n * 3, offset=st).reshape(n, 3)
            return np.frombuffer(bin_, dtype='<u4', count=n, offset=st)
        v = acc(prim['attributes']['POSITION']); nn = acc(prim['attributes']['NORMAL']); ii = acc(prim['indices'])
        col = js['materials'][prim['material']]['pbrMetallicRoughness']['baseColorFactor'][:3]
        vs.append(v); ns.append(nn); cs.append(np.tile(np.array(col, 'f4'), (len(v), 1)))
        idx.append(ii + base); base += len(v)
    return (np.vstack(vs).astype('f4'), np.vstack(ns).astype('f4'),
            np.vstack(cs).astype('f4'), np.concatenate(idx).astype('u4'))


def build_scene(s_start, s_end):
    B = {'road': Batch(), 'concrete': Batch(), 'window': Batch(), 'paint': Batch(), 'flat': Batch()}
    ribbon(B['road'], s_start - 60, s_end + 60, -24.0, 24.0, 0.0, 16.0, (1, 1, 1))
    ribbon(B['paint'], s_start - 60, s_end + 60, -17.5, -17.1, 0.03, 8.0, (0.95, 0.95, 0.93))
    ribbon(B['paint'], s_start - 60, s_end + 60, 17.1, 17.5, 0.03, 8.0, (0.95, 0.95, 0.93))
    ribbon(B['paint'], s_start - 60, s_end + 60, 20.65, 22.15, 0.03, 1.5, (0.10, 0.66, 0.40))
    s = s_start - 60
    while s < s_end + 60:
        for x in (-6.0, 6.0):
            ribbon(B['paint'], s, s + 17.5, x - 0.2, x + 0.2, 0.03, 8.0, (0.95, 0.95, 0.93))
        s += SPACING
    wall(B['concrete'], s_start - 60, s_end + 60, WALL_X, 0.0, 7.4, -0.75, 48.0, 24.0, (1, 1, 1))
    wall(B['concrete'], s_start - 60, s_end + 60, WALL_X + 0.42, 7.4, 15.2, -0.55, 48.0, 24.0, (1, 1, 1))
    wall(B['concrete'], s_start - 60, s_end + 60, WALL_X + 0.30, 15.2, 15.7, -0.85, 48.0, 24.0, (0.85, 0.85, 0.85))
    wall(B['concrete'], s_start - 60, s_end + 60, BARRIER_X, 0.0, 1.25, 0.95, 48.0, 24.0, (0.98, 0.98, 0.98))
    wall(B['concrete'], s_start - 60, s_end + 60, BARRIER_X, 1.25, 2.64, 0.32, 48.0, 24.0, (0.92, 0.92, 0.92))
    s = s_start - 60
    while s < s_end + 60:
        p, f, r, u = frame(s)
        for off in (-25.2, 26.0):
            base = p + r * off
            box(B['flat'], base + np.array([0, 9.5, 0]), (0.5, 19.0, 0.5), (0.16, 0.17, 0.19))
            box(B['flat'], base + np.array([0, 19.0, 0]) + r * (2.2 if off < 0 else -2.2),
                (4.6, 0.32, 0.42), (0.16, 0.17, 0.19))
            box(B['flat'], base + np.array([0, 18.9, 0]) + r * (4.2 if off < 0 else -4.2),
                (2.0, 0.30, 0.70), (1.0, 0.84, 0.60))
        s += SPACING * 5
    s = 3100
    while s < 3540:
        for side in (-1, 1):
            wall(B['concrete'], s, s + 6, side * 24.45, 0.0, 15.0, 0.0, 48.0, 24.0, (0.55, 0.58, 0.62))
        s += 6
    ribbon(B['concrete'], 3100, 3540, -25.0, 25.0, 14.6, 24.0, (0.45, 0.48, 0.52), step=6.0)
    s = 3100
    while s < 3540:
        p, f, r, u = frame(s)
        box(B['flat'], p + np.array([0, 13.9, 0]), (1.9, 0.22, 0.62), (1.0, 0.76, 0.49))
        s += 12
    rng = np.random.default_rng(4712)
    for i in range(84):
        side = -1 if i % 2 == 0 else 1
        x = side * rng.uniform(700, 1520)
        z = rng.uniform(-1400, 1420)
        h = rng.uniform(26, 150); w = rng.uniform(20, 72); d = rng.uniform(26, 66)
        box(B['window'], np.array([x, h / 2 - 23, z]), (w, h, d), (1, 1, 1))
    return B


def traffic_instances(s0, s1):
    """Positions only: the meshes themselves are drawn per instance."""
    rng = np.random.default_rng(99)
    out = []
    s = s0
    lanes = (-18.0, -6.0, 6.0, 18.0)
    while s < s1:
        for lane in lanes:
            if rng.random() < 0.30:
                continue
            p, f, r, u = frame(s + rng.uniform(-14, 14))
            pos = p + r * (lane + rng.uniform(-1.2, 1.2))
            out.append((int(rng.integers(0, 5)), pos, car_rot(f), float(rng.uniform(0.95, 1.05))))
        s += rng.uniform(46, 96)
    return out


def main():
    s_start = float(os.environ.get('FLY_START', '2540'))
    s_end = s_start + 2210.0
    B = build_scene(s_start, s_end)
    car_meshes = []
    for n in ('sedan', 'suv', 'van', 'pickup'):
        car_meshes.append(load_glb_indexed('/downloads/afterlight/assets/traffic/traffic_%s.glb' % n))
    car_meshes.append(load_glb_indexed('/downloads/afterlight/assets/coupe_body.glb'))
    instances = traffic_instances(s_start - 40, s_end + 160)

    ctx = moderngl.create_standalone_context(backend='egl')
    prog = ctx.program(
        vertex_shader='''#version 330
        uniform mat4 cam; uniform mat4 model; in vec3 vertex; in vec3 normal; in vec2 uv; in vec3 color;
        out vec3 p; out vec3 n; out vec2 t; out vec3 c;
        void main(){ vec4 wp=model*vec4(vertex,1.0); p=wp.xyz;
          n=mat3(model)*normal; t=uv; c=color; gl_Position=cam*wp;}''',
        fragment_shader='''#version 330
        uniform vec3 eye; uniform vec3 key; uniform vec3 sky; uniform int mode;
        uniform sampler2D tex; uniform float emissive;
        in vec3 p; in vec3 n; in vec2 t; in vec3 c; out vec4 o;
        void main(){
          vec3 base=c; float a=1.0;
          if(mode>0){ vec4 s=texture(tex,t); base=s.rgb*c; a=s.a; }
          vec3 v=normalize(eye-p); vec3 h=normalize(v+key);
          float d=max(0.0,dot(n,key));
          float spec=pow(max(0.0,dot(n,h)),38.0);
          vec3 col=base*(0.42+d*1.00)+vec3(1.0)*spec*0.18+base*emissive;
          float fog=clamp((length(eye-p)-120.0)/900.0,0.0,1.0);
          col=mix(col,sky,fog*0.85);
          o=vec4(pow(1.0-exp(-col*1.25),vec3(0.92)),a);}''')
    prog['sky'].value = (0.30, 0.37, 0.50)
    k = np.array([0.35, 0.72, -0.55]); k /= np.linalg.norm(k)
    prog['key'].value = tuple(k)

    def tex(path, rgba=True):
        im = Image.open(path)
        im = im.convert('RGBA') if rgba else im.convert('RGB')
        t = ctx.texture(im.size, 4 if rgba else 3, im.tobytes())
        t.build_mipmaps()
        t.filter = (moderngl.LINEAR_MIPMAP_LINEAR, moderngl.LINEAR)
        t.repeat_x = t.repeat_y = True
        t.anisotropy = 8.0
        return t

    T = '/downloads/afterlight/assets/textures/'
    tex_asphalt = tex(T + 'asphalt_albedo.png', rgba=False)
    tex_concrete = tex(T + 'concrete_wall_albedo.png', rgba=False)
    tex_window = tex(T + 'window_grid.png', rgba=False)
    tex_paint = tex(T + 'lane_paint.png')

    buffers = {}
    car_vaos = []
    for (v, n, c, idx) in car_meshes:
        d = np.hstack([v, n, np.zeros((len(v), 2), 'f4'), c]).astype('f4')
        vb = ctx.buffer(d.tobytes())
        ib = ctx.buffer(idx.tobytes())
        car_vaos.append(ctx.vertex_array(prog, [(vb, '3f 3f 2f 3f', 'vertex', 'normal', 'uv', 'color')], ib))
    for k2, b in B.items():
        d = b.data()
        if len(d):
            buf = ctx.buffer(d.tobytes())
            buffers[k2] = ctx.vertex_array(prog, [(buf, '3f 3f 2f 3f', 'vertex', 'normal', 'uv', 'color')])

    W, Hh, FPS, DUR = 1280, 720, 30, float(os.environ.get('FLY_DUR', '26'))
    fbo = ctx.simple_framebuffer((W, Hh), components=4)
    fbo.use()
    ctx.enable(moderngl.DEPTH_TEST)
    out_dir = '/tmp/fly'
    shutil.rmtree(out_dir, ignore_errors=True)
    os.makedirs(out_dir, exist_ok=True)
    speed = 85.0
    for i in range(int(FPS * DUR)):
        s = s_start + speed * (i / FPS)
        p, f, r, u = frame(s)
        p2, f2, r2, u2 = frame(s + 55)
        eye = p + np.array([0, 6.2, 0]) + r * 2.0
        target = p2 + np.array([0, 3.4, 0]) + r2 * 1.0
        fw = target - eye; fw /= np.linalg.norm(fw)
        side = np.cross(fw, [0, 1, 0]); side /= np.linalg.norm(side)
        up = np.cross(side, fw)
        cam = np.array([[*side, -side @ eye], [*up, -up @ eye], [*(-fw), fw @ eye], [0, 0, 0, 1]])
        near, far, fov = 0.5, 4000, 62
        q = 1 / math.tan(math.radians(fov) / 2)
        pr = np.array([[q * Hh / W, 0, 0, 0], [0, q, 0, 0],
                       [0, 0, -(far + near) / (far - near), -2 * far * near / (far - near)],
                       [0, 0, -1, 0]])
        prog['cam'].write((pr @ cam).astype('f4').T.tobytes())
        prog['eye'].value = tuple(eye)
        prog['model'].write(np.eye(4, dtype='f4').T.tobytes())
        fbo.clear(0.19, 0.24, 0.35, 0)
        for name, texture, mode, emissive in (('road', tex_asphalt, 1, 0.0),
                                              ('concrete', tex_concrete, 1, 0.0),
                                              ('window', tex_window, 1, 0.85),
                                              ('flat', tex_asphalt, 0, 0.0)):
            if name not in buffers:
                continue
            texture.use(0)
            prog['tex'].value = 0
            prog['mode'].value = mode
            prog['emissive'].value = emissive
            buffers[name].render()
        prog['mode'].value = 0
        prog['emissive'].value = 0.0
        for (ti, pos, rot, sc) in instances:
            m = np.eye(4)
            m[:3, :3] = rot * sc
            m[:3, 3] = pos
            prog['model'].write(m.astype('f4').T.tobytes())
            car_vaos[ti].render()
        prog['model'].write(np.eye(4, dtype='f4').T.tobytes())
        if 'paint' in buffers:
            ctx.enable(moderngl.BLEND)
            tex_paint.use(0)
            prog['tex'].value = 0
            prog['mode'].value = 1
            prog['emissive'].value = 0.0
            buffers['paint'].render()
            ctx.disable(moderngl.BLEND)
        img = Image.frombytes('RGBA', (W, Hh), fbo.read(components=4)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        img.convert('RGB').save('%s/f%04d.jpg' % (out_dir, i), quality=92)
        if i % 60 == 0:
            print('frame', i, flush=True)
    print('rendered', int(FPS * DUR))


if __name__ == '__main__':
    main()
