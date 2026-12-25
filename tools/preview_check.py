"""Look at what make_car.py / make_traffic.py actually produce.

Renders the generated GLBs with the same shading the flythrough uses, plus a
per-mesh orientation and normal-health report.
"""
import sys, math, os
sys.path.insert(0, './tools')
import numpy as np
import moderngl
from PIL import Image, ImageDraw, ImageFont
import render_flythrough as R

A = './assets/'
T = './assets/textures/'


def report(path):
    d = open(path, 'rb').read()
    import json, struct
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

    for prim in js['meshes'][0]['primitives']:
        v = acc(prim['attributes']['POSITION']); n = acc(prim['attributes']['NORMAL'])
        idx = acc(prim['indices']).reshape(-1, 3)
        used = np.zeros(len(v), bool); np.logical_or.at(used, idx.ravel(), True)
        nl = np.linalg.norm(n, axis=1)
        zero = int(((nl < 1e-6) & used).sum())
        unused = int((~used).sum())
        # signed volume: negative means the winding is inward
        a, b, c = v[idx[:, 0]], v[idx[:, 1]], v[idx[:, 2]]
        vol = float(np.einsum('ij,ij->i', a, np.cross(b, c)).sum() / 6.0)
        ext = float(np.linalg.norm(v.max(0) - v.min(0)))
        print('  %-10s tris %6d  zero-normal(used) %4d  unreferenced %4d  signed-vol %+.3f (%.1f%% of bbox^3)'
              % (js['materials'][prim['material']]['name'], len(idx), zero, unused, vol, 100 * vol / ext ** 3))


def load(path):
    return R.load_glb_indexed(path)


def make_shader(ctx):
    prog = ctx.program(vertex_shader='''#version 330
    uniform mat4 cam; uniform mat4 model; in vec3 vertex; in vec3 normal; in vec2 uv; in vec3 color;
    out vec3 p; out vec3 n; out vec3 c;
    void main(){ vec4 wp=model*vec4(vertex,1.0); p=wp.xyz; n=mat3(model)*normal; c=color;
      gl_Position=cam*wp; }''',
    fragment_shader='''#version 330
    uniform vec3 eye; uniform vec3 key; in vec3 p; in vec3 n; in vec3 c; out vec4 o;
    void main(){
      vec3 N=normalize(n); if(dot(N,normalize(eye-p))<0.0) N=-N;
      vec3 v=normalize(eye-p); vec3 h=normalize(v+key);
      float d=max(0.0,dot(N,key));
      float rim=pow(1.0-max(0.0,dot(N,v)),2.4);
      float s=pow(max(0.0,dot(N,h)),48.0);
      vec3 col=c*(0.36+d*1.02)+vec3(0.5,0.6,0.75)*rim*0.5+vec3(1.0)*s*0.6;
      col=1.0-exp(-col*1.25); o=vec4(pow(col,vec3(0.9)),1.0);}''')
    k = np.array([0.42, 0.72, 0.55]); k /= np.linalg.norm(k)
    prog['key'].value = tuple(k)
    return prog


def vao_for(ctx, prog, mesh):
    v, n, c, idx = mesh
    d = np.hstack([v, n, c]).astype('f4')
    return ctx.vertex_array(prog, [(ctx.buffer(d.tobytes()), '3f 3f 3f', 'vertex', 'normal', 'color')],
                            ctx.buffer(idx.tobytes()))


def look(eye, target, fov, W, H, near=0.5, far=800):
    fw = target - eye; fw = fw / np.linalg.norm(fw)
    side = np.cross(fw, [0, 1, 0]); side /= np.linalg.norm(side)
    up = np.cross(side, fw)
    cam = np.array([[*side, -side @ eye], [*up, -up @ eye], [*(-fw), fw @ eye], [0, 0, 0, 1]])
    q = 1 / math.tan(math.radians(fov) / 2)
    pr = np.array([[q * H / W, 0, 0, 0], [0, q, 0, 0],
                   [0, 0, -(far + near) / (far - near), -2 * far * near / (far - near)], [0, 0, -1, 0]])
    return pr @ cam


def render(path, prog, vaos, eye, target, fov, W=1100, H=620, title='', model=None):
    """vaos: list of (vertex_array, model_matrix)."""
    ctx = prog.ctx
    fbo = ctx.simple_framebuffer((W, H), components=4)
    fbo.use(); fbo.clear(0.03, 0.04, 0.06, 0)
    ctx.enable(moderngl.DEPTH_TEST)
    prog['cam'].write(look(eye, target, fov, W, H).astype('f4').T.tobytes())
    prog['eye'].value = tuple(float(x) for x in eye)
    for v, m in vaos:
        prog['model'].write((np.eye(4) if m is None else m).astype('f4').T.tobytes())
        v.render()
    img = Image.frombytes('RGBA', (W, H), fbo.read(components=4)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    bg = Image.new('RGBA', (W, H), (18, 22, 30, 255)); bg.alpha_composite(img)
    if title:
        d = ImageDraw.Draw(bg)
        d.text((20, 14), title, font=ImageFont.truetype('/usr/local/lib/python3.13/site-packages/matplotlib/mpl-data/fonts/ttf/DejaVuSans-Bold.ttf', 22), fill='#dceaf2')
    return bg.convert('RGB')


def placed(vaos, pos, yaw=0.0, scale=1.0):
    c, s = math.cos(yaw), math.sin(yaw)
    rot = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    m = np.eye(4); m[:3, :3] = rot * scale; m[:3, 3] = pos
    return m


def main():
    print('--- normal / orientation report ---')
    for p in (A + 'coupe_body.glb', A + 'coupe_glass.glb', A + 'coupe_lights.glb',
              A + 'wheel.glb', A + 'coupe_interior.glb', A + 'traffic/traffic_sedan.glb'):
        print(p.split('assets/')[1]); report(p)

    ctx = moderngl.create_standalone_context(backend='egl')
    prog = make_shader(ctx)

    body = load(A + 'coupe_body.glb'); glass = load(A + 'coupe_glass.glb')
    wheel = load(A + 'wheel.glb'); lights = load(A + 'coupe_lights.glb')
    vb, vg, vw, vl = [vao_for(ctx, prog, m) for m in (body, glass, wheel, lights)]

    # wheels: axis x, radius 1.33; arches at z=-4.55 / +4.50, axle y=-0.46
    wheels = [placed([vw], (sx * 2.95, -0.46, z)) for z in (-4.55, 4.50) for sx in (-1, 1)]

    views = [(-126, 14, 'rear 3/4'), (-40, 12, 'front 3/4'), (180, 3, 'side'), (90, 40, 'top')]
    centre = np.array([0, 0.8, 0]); radius = 9.5
    for i, (az, el, name) in enumerate(views):
        eye = centre + np.array([math.cos(math.radians(az)) * math.cos(math.radians(el)),
                                 math.sin(math.radians(el)),
                                 math.sin(math.radians(az)) * math.cos(math.radians(el))]) * radius * 1.25
        draw = [(vb, None), (vg, None), (vl, None)] + [(vw, w) for w in wheels]
        img = render(None, prog, draw, eye, centre, 34, title='coupe ' + name)
        img.save('./preview_coupe_%d.jpg' % i, quality=92)
        print('coupe view', name)

    # traffic lineup
    names = ['sedan', 'suv', 'van', 'pickup']
    vaos = [vao_for(ctx, prog, load(A + 'traffic/traffic_%s.glb' % n)) for n in names]
    xs = [-21, -7, 8, 24]
    target = np.array([0, 2.2, 0]); dist = 62; az, el, fov = math.radians(-74), math.radians(14), 34
    eye = target + np.array([math.cos(az) * math.cos(el), math.sin(el), math.sin(az) * math.cos(el)]) * dist
    fbo = ctx.simple_framebuffer((1400, 620), components=4)
    fbo.use(); fbo.clear(0.02, 0.03, 0.045, 0); ctx.enable(moderngl.DEPTH_TEST)
    prog['cam'].write(look(eye, target, fov, 1400, 620).astype('f4').T.tobytes())
    prog['eye'].value = tuple(float(x) for x in eye)
    for v, x in zip(vaos, xs):
        prog['model'].write(placed([v], (x, 0, 0), math.radians(-24)).astype('f4').T.tobytes())
        v.render()
    img = Image.frombytes('RGBA', (1400, 620), fbo.read(components=4)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    bg = Image.new('RGBA', (1400, 620), (18, 22, 30, 255)); bg.alpha_composite(img)
    d = ImageDraw.Draw(bg); small = ImageFont.truetype('/usr/local/lib/python3.13/site-packages/matplotlib/mpl-data/fonts/ttf/DejaVuSans-Bold.ttf', 16)
    for n, x in zip(names, xs):
        d.text((700 + int(x * 9.5) - 30, 580), n, font=small, fill='#9fb4c4')
    bg.convert('RGB').save('./preview_traffic.jpg', quality=92)
    print('traffic lineup saved')


if __name__ == '__main__':
    main()
