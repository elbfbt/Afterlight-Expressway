"""Studio render of the licensed coupe with clean materials: three views."""
import sys, math, json, struct, os
sys.path.insert(0, '/home/user/afterlight/tools')
import numpy as np
import moderngl
from PIL import Image, ImageDraw, ImageFont
from licensed_car import load_parts, build_meshes, PAINT, GLASS, TYRE, RIM, DARK, TRIM


def flat(items):
    vs, ns, cs, idx = [], [], [], []
    base = 0
    for (name, v, n, f, col, metal, rough) in items:
        vs.append(v); ns.append(n)
        cs.append(np.tile(np.array(col, 'f4'), (len(v), 1)))
        idx.append(np.asarray(f, 'i8').reshape(-1) + base)
        base += len(v)
    return (np.vstack(vs).astype('f4'), np.vstack(ns).astype('f4'),
            np.vstack(cs).astype('f4'), np.concatenate(idx).astype('u4'))


def main(src='/downloads/01-sports-coupe-jdm-797adddb.glb', belt=0.66, tag='coupe', paint=PAINT):
    parts = load_parts(src)
    groups, wtyre, wrim, beltline = build_meshes(parts, belt)
    for k, (v, n, t) in parts.items():
        print(k, 'bbox', np.round(v.min(0), 2), np.round(v.max(0), 2))
    pv, pn, pf = groups['paint']
    gv, gn, gf = groups['glass']
    items = [('Paint', pv, pn, pf[0], paint, 0.55, 0.16),
             ('Glass', gv, gn, gf[0], GLASS, 0.0, 0.05)]
    for (v, n, f) in wtyre:
        items.append(('Tyre', v, n, f, TYRE, 0.0, 0.92))
    for (v, n, f) in wrim:
        items.append(('Rim', v, n, f, RIM, 0.45, 0.50))
    v, n, c, idx = flat(items)
    print('total tris', len(idx) // 3, 'glass tris', pf[0].__len__() // 3)

    ctx = moderngl.create_standalone_context(backend='egl')
    prog = ctx.program(
        vertex_shader='''#version 330
        in vec3 vertex; in vec3 normal; in vec3 color;
        uniform mat4 cam; out vec3 p; out vec3 n; out vec3 c;
        void main(){p=vertex;n=normal;c=color;gl_Position=cam*vec4(vertex,1.0);}''',
        fragment_shader='''#version 330
        uniform vec3 eye; uniform vec3 key; uniform float metal; uniform float rough;
        in vec3 p; in vec3 n; in vec3 c; out vec4 o;
        void main(){
          vec3 N=normalize(n); vec3 V=normalize(eye-p); vec3 L=normalize(key);
          if(dot(N,V)<0.0) N=-N;
          vec3 H=normalize(V+L);
          float ndl=max(0.0,dot(N,L));
          vec3 R=reflect(-V,N);
          vec3 env=mix(vec3(0.10,0.11,0.13), vec3(0.52,0.64,0.86), clamp(R.y*0.9+0.35,0.0,1.0));
          env+=vec3(1.0,0.95,0.86)*pow(max(0.0,dot(R,L)),90.0)*2.2;
          float fres=0.04+0.96*pow(1.0-max(0.0,dot(N,V)),5.0);
          float shin=mix(180.0, 14.0, rough);
          float spec=pow(max(0.0,dot(N,H)),shin)*(1.0-rough*0.7);
          vec3 base=c*(0.55+1.10*ndl);
          vec3 refl=env*(fres*(0.25+0.75*metal));
          vec3 col=base+refl+vec3(1.0,0.97,0.92)*spec*(0.35+0.65*metal);
          col+=vec3(1.0)*pow(max(0.0,dot(N,H)),600.0)*0.8*(1.0-rough);
          col=1.0-exp(-col*2.10);
          o=vec4(pow(col,vec3(0.92)),1.0);}''')
    buf = ctx.buffer(np.hstack([v, n, c]).astype('f4').tobytes())
    ibuf = ctx.buffer(idx.tobytes())
    vao2 = ctx.vertex_array(prog, [(buf, '3f 3f 3f', 'vertex', 'normal', 'color')], ibuf)
    ctx.enable(moderngl.DEPTH_TEST)

    order = []
    off = 0
    for (name, vv, nn, ff, col, metal, rough) in items:
        cnt = int(np.asarray(ff).size)
        order.append((name, off, cnt, metal, rough))
        off += cnt

    W, H = 960, 600
    fbo = ctx.simple_framebuffer((W, H), components=4)
    fbo.use()
    center = (v.min(0) + v.max(0)) / 2
    radius = np.linalg.norm(v.max(0) - v.min(0)) / 2

    def shot(az, el, title, n, dist_mul=2.30, fov=30):
        fbo.clear(0.075, 0.088, 0.115, 0)
        target = center + np.array([0, 0.15, 0])
        eye = target + np.array([math.cos(az) * math.cos(el), math.sin(el),
                                 math.sin(az) * math.cos(el)]) * radius * dist_mul
        f = target - eye; f /= np.linalg.norm(f)
        side = np.cross(f, [0, 1, 0]); side /= np.linalg.norm(side)
        u = np.cross(side, f)
        a = np.array([[*side, -side @ eye], [*u, -u @ eye], [*(-f), f @ eye], [0, 0, 0, 1]])
        near, far = 0.5, 400
        q = 1 / math.tan(math.radians(fov) / 2)
        pr = np.array([[q * H / W, 0, 0, 0], [0, q, 0, 0],
                       [0, 0, -(far + near) / (far - near), -2 * far * near / (far - near)],
                       [0, 0, -1, 0]])
        prog['cam'].write((pr @ a).astype('f4').T.tobytes())
        prog['eye'].value = tuple(eye)
        k = np.array([0.35, 0.62, 0.70]); k /= np.linalg.norm(k)
        prog['key'].value = tuple(k)
        for (name, start, cnt, metal, rough) in order:
            prog['metal'].value = metal
            prog['rough'].value = rough
            vao2.render(vertices=cnt, first=start)
        img = Image.frombytes('RGBA', (W, H), fbo.read(components=4)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        bg = Image.new('RGBA', (W, H), (14, 17, 22, 255)); bg.alpha_composite(img)
        d = ImageDraw.Draw(bg)
        d.text((24, 16), title, font=ImageFont.truetype('/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf', 24),
               fill='#dceaf2')
        bg.convert('RGB').save('/downloads/%s-view-%d.jpg' % (tag, n), quality=93)

    if os.environ.get('TURNTABLE'):
        os.makedirs('/tmp/turn', exist_ok=True)
        frames=int(os.environ.get('TURNTABLE_FRAMES','240'))
        for i in range(frames):
            az=math.radians(-126+360*i/frames)
            fbo.clear(0.075, 0.088, 0.115, 0)
            target=center+np.array([0,0.15,0])
            el=math.radians(12)
            eye=target+np.array([math.cos(az)*math.cos(el),math.sin(el),math.sin(az)*math.cos(el)])*radius*2.30
            fw=target-eye; fw/=np.linalg.norm(fw)
            side=np.cross(fw,[0,1,0]); side/=np.linalg.norm(side)
            up=np.cross(side,fw)
            a=np.array([[*side,-side@eye],[*up,-up@eye],[*(-fw),fw@eye],[0,0,0,1]])
            near,far=0.5,400; q=1/math.tan(math.radians(30)/2)
            pr=np.array([[q*H/W,0,0,0],[0,q,0,0],[0,0,-(far+near)/(far-near),-2*far*near/(far-near)],[0,0,-1,0]])
            prog['cam'].write((pr@a).astype('f4').T.tobytes())
            prog['eye'].value=tuple(eye)
            kk=np.array([0.35,0.62,0.70]); kk/=np.linalg.norm(kk)
            prog['key'].value=tuple(kk)
            for (name,start,cnt,metal,rough) in order:
                prog['metal'].value=metal; prog['rough'].value=rough
                vao2.render(vertices=cnt, first=start)
            img=Image.frombytes('RGBA',(W,H),fbo.read(components=4)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
            bg=Image.new('RGBA',(W,H),(14,17,22,255)); bg.alpha_composite(img)
            bg.convert('RGB').save('/tmp/turn/t%04d.jpg'%i, quality=92)
        print('turntable frames', frames)
        return
    shot(math.radians(-126), math.radians(14), 'rear three-quarter', 1)
    shot(math.radians(-40), math.radians(12), 'front three-quarter', 2)
    shot(math.radians(180), math.radians(2), 'side', 3)


if __name__ == '__main__':
    src = sys.argv[1] if len(sys.argv) > 1 else '/downloads/01-sports-coupe-jdm-797adddb.glb'
    belt = float(sys.argv[2]) if len(sys.argv) > 2 else 0.66
    tag = sys.argv[3] if len(sys.argv) > 3 else 'coupe'
    main(src, belt, tag)
