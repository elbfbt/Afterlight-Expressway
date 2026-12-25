"""Hero still for the rendering pass: chase camera behind the coupe on the expressway.

This is an offline render from the same road maths the build uses, not a capture from
Roblox. It shows what the geometry, the textures and the new effects contribute; it
does not reproduce Roblox's own bloom, sun rays or atmosphere exactly.

  BEFORE=1  the previous look: flat light, no god rays, no water, no smoke
  (default) the new look: sun shafts, water, tyre smoke, warmer exposure
"""
import sys, math, os, json, struct
sys.path.insert(0, './tools')
import numpy as np
import moderngl
from PIL import Image, ImageDraw, ImageFont
import render_flythrough as R

AFTER = os.environ.get('BEFORE') != '1'
S0 = 2760.0
VIEW = os.environ.get('VIEW', 'hero')       # hero | thumb | icon
OUT = os.environ.get('OUT', '')


def scene(s_start, s_end):
    B = {'road': R.Batch(), 'concrete': R.Batch(), 'window': R.Batch(),
         'paint': R.Batch(), 'flat': R.Batch(), 'water': R.Batch()}
    R.ribbon(B['road'], s_start, s_end, -24.0, 24.0, 0.0, 16.0, (1, 1, 1))
    R.ribbon(B['paint'], s_start, s_end, -17.5, -17.1, 0.03, 8.0, (0.95, 0.95, 0.93))
    R.ribbon(B['paint'], s_start, s_end, 17.1, 17.5, 0.03, 8.0, (0.95, 0.95, 0.93))
    R.ribbon(B['paint'], s_start, s_end, 20.65, 22.15, 0.03, 1.5, (0.10, 0.66, 0.40))
    s = s_start
    while s < s_end:
        for x in (-6.0, 6.0):
            R.ribbon(B['paint'], s, s + 17.5, x - 0.2, x + 0.2, 0.03, 8.0, (0.95, 0.95, 0.93))
        s += R.SPACING
    R.wall(B['concrete'], s_start, s_end, R.WALL_X, 0.0, 7.4, -0.75, 48.0, 24.0, (1, 1, 1))
    R.wall(B['concrete'], s_start, s_end, R.WALL_X + 0.42, 7.4, 15.2, -0.55, 48.0, 24.0, (1, 1, 1))
    R.wall(B['concrete'], s_start, s_end, R.WALL_X + 0.30, 15.2, 15.7, -0.85, 48.0, 24.0, (0.85, 0.85, 0.85))
    R.wall(B['concrete'], s_start, s_end, R.BARRIER_X, 0.0, 1.25, 0.95, 48.0, 24.0, (0.98, 0.98, 0.98))
    R.wall(B['concrete'], s_start, s_end, R.BARRIER_X, 1.25, 2.64, 0.32, 48.0, 24.0, (0.92, 0.92, 0.92))
    # streetlights
    s = s_start
    while s < s_end:
        p, f, r, u = R.frame(s)
        for off in (-25.2, 26.0):
            base = p + r * off
            R.box(B['flat'], base + np.array([0, 9.5, 0]), (0.5, 19.0, 0.5), (0.16, 0.17, 0.19))
            R.box(B['flat'], base + np.array([0, 19.0, 0]) + r * (2.2 if off < 0 else -2.2),
                  (4.6, 0.32, 0.42), (0.16, 0.17, 0.19))
            R.box(B['flat'], base + np.array([0, 18.9, 0]) + r * (4.2 if off < 0 else -4.2),
                  (2.0, 0.30, 0.70), (1.0, 0.84, 0.60))
        s += R.SPACING * 5
    # skyline
    rng = np.random.default_rng(4712)
    for i in range(84):
        side = -1 if i % 2 == 0 else 1
        x = side * rng.uniform(700, 1520)
        z = rng.uniform(-1400, 1420)
        h = rng.uniform(26, 150); w = rng.uniform(20, 72); d = rng.uniform(26, 66)
        R.box(B['window'], np.array([x, h / 2 - 23, z]), (w, h, d), (1, 1, 1))
    if AFTER:
        # harbour water: a big plane that the shader ripples
        R.box(B['water'], np.array([0, -26.0, 900]), (3600, 1.0, 4200), (1, 1, 1))
    return B


def main():
    s_start, s_end = S0 - 40, S0 + 900
    B = scene(s_start, s_end)

    car_meshes = []
    for n in ('coupe_body', 'coupe_glass'):
        car_meshes.append(R.load_glb_indexed('./assets/preview_standins/%s.glb' % n))
    wheel_meshes = [R.load_glb_indexed('./assets/preview_standins/coupe_wheels.glb')]
    traffic = []
    for n in ('sedan_body', 'muscle_body'):
        traffic.append(R.load_glb_indexed('./assets/preview_standins/%s.glb' % n))

    ctx = moderngl.create_standalone_context(backend='egl')
    prog = ctx.program(
        vertex_shader='''#version 330
        uniform mat4 cam; uniform mat4 model;
        in vec3 vertex; in vec3 normal; in vec2 uv; in vec3 color;
        out vec3 p; out vec3 n; out vec2 t; out vec3 c;
        void main(){ vec4 wp=model*vec4(vertex,1.0); p=wp.xyz; n=mat3(model)*normal;
          t=uv; c=color; gl_Position=cam*wp; }''',
        fragment_shader='''#version 330
        uniform vec3 eye; uniform vec3 key; uniform vec3 sky; uniform int mode;
        uniform sampler2D tex; uniform float emissive; uniform float time; uniform float wet; uniform float rim; uniform float fill; uniform vec3 paint; uniform float gradBase; uniform float gradTop;
        in vec3 p; in vec3 n; in vec2 t; in vec3 c; out vec4 o;
        void main(){
          vec3 base=c*paint; float a=1.0; vec3 N=normalize(n);
          if(gradTop>gradBase){ // painted metal: dark sills, bright shoulder
             float gy=clamp((p.y-gradBase)/max(gradTop-gradBase,0.001),0.0,1.0);
             base*=mix(0.30,1.38,gy*gy);
          }
          if(mode==1){ vec4 s=texture(tex,t); base=s.rgb*c; a=s.a; }
          if(mode==3){ // rippling water: animated normals, no texture needed
             float w1=sin(p.x*0.055+time*1.4)+sin(p.z*0.041-time*1.1);
             float w2=sin((p.x+p.z)*0.031+time*0.7);
             N=normalize(vec3(w1*0.045,1.0,w2*0.045));
             base=vec3(0.055,0.085,0.115);
          }
          vec3 V=normalize(eye-p); vec3 H=normalize(V+key);
          float d=max(0.0,dot(N,key));
          float fres=0.04+0.96*pow(1.0-max(0.0,dot(N,V)),5.0);
          vec3 env=mix(vec3(0.10,0.12,0.16), vec3(0.55,0.66,0.88), clamp(N.y*0.5+0.5,0.0,1.0));
          vec3 R=reflect(-V,N);
          env+=vec3(1.0,0.93,0.80)*pow(max(0.0,dot(R,key)),120.0)*3.0;
          float spec=pow(max(0.0,dot(N,H)),64.0);
          vec3 col=base*(0.42+d*1.05)*(1.0-wet*0.35)+env*fres*(0.25+0.75*(1.0-a*0.0))*0.55+vec3(1.0)*spec*(0.25+wet*0.75);
          col+=base*emissive;
          col+=vec3(1.0,0.80,0.58)*pow(fres,2.2)*rim;
          col+=base*fill;
          float fog=clamp((length(eye-p)-200.0)/1500.0,0.0,1.0);
          col=mix(col,sky,fog*0.55);
          o=vec4(pow(1.0-exp(-col*1.9),vec3(0.92)),a);
        }''')
    prog['sky'].value = (0.34, 0.40, 0.55) if AFTER else (0.30, 0.37, 0.50)
    k = np.array([0.32, 0.66, -0.68]); k /= np.linalg.norm(k)
    prog['key'].value = tuple(k)
    prog['time'].value = 2.0
    prog['wet'].value = 0.0
    prog['rim'].value = 0.0
    prog['fill'].value = 0.0
    prog['gradBase'].value = 0.0
    prog['gradTop'].value = 0.0

    def tex(path, rgba=True):
        im = Image.open(path)
        im = im.convert('RGBA') if rgba else im.convert('RGB')
        t = ctx.texture(im.size, 4 if rgba else 3, im.tobytes())
        t.build_mipmaps()
        t.filter = (moderngl.LINEAR_MIPMAP_LINEAR, moderngl.LINEAR)
        t.repeat_x = t.repeat_y = True
        t.anisotropy = 8.0
        return t

    T = './assets/textures/'
    tex_asphalt = tex(T + 'asphalt_albedo.png', rgba=False)
    tex_concrete = tex(T + 'concrete_wall_albedo.png', rgba=False)
    tex_window = tex(T + 'window_grid.png', rgba=False)
    tex_paint = tex(T + 'lane_paint.png')

    buffers = {}
    for name, b in B.items():
        d = b.data()
        if len(d):
            buffers[name] = ctx.vertex_array(prog, [(ctx.buffer(d.tobytes()), '3f 3f 2f 3f',
                                                     'vertex', 'normal', 'uv', 'color')])

    # smoke billboards: camera-facing quads with a soft radial alpha
    smokeprog = ctx.program(
        vertex_shader='''#version 330
        uniform mat4 cam; uniform vec3 eye; uniform vec3 centre; uniform float size;
        in vec2 position; out vec2 uv;
        void main(){
          vec3 f=normalize(centre-eye);
          vec3 r=normalize(cross(vec3(0,1,0),f));
          vec3 u=cross(f,r);
          vec3 p=centre+(r*position.x+u*position.y)*size;
          uv=position.xy; gl_Position=cam*vec4(p,1.0); }''',
        fragment_shader='''#version 330
        uniform vec3 tint; uniform float alpha; in vec2 uv; out vec4 o;
        void main(){
          float d=length(uv);
          float a=alpha*smoothstep(1.0,0.15,d);
          o=vec4(tint,a); }''')
    smoke_vao = ctx.vertex_array(smokeprog, [(ctx.buffer(np.array(
        [-1, -1, 1, -1, 1, 1, -1, -1, 1, 1, -1, 1], dtype='f4').tobytes()), '2f', 'position')])

    def smoke_puff(centre, size, alpha):
        smokeprog['cam'].write((pr @ cam).astype('f4').T.tobytes())
        smokeprog['eye'].value = tuple(float(v) for v in eye)
        smokeprog['centre'].value = tuple(float(x) for x in centre)
        smokeprog['size'].value = float(size)
        smokeprog['tint'].value = (0.74, 0.76, 0.80)
        smokeprog['alpha'].value = float(alpha)
        smoke_vao.render()

    def car_vao(mesh):
        v, n, c, idx = mesh
        d = np.hstack([v, n, np.zeros((len(v), 2), 'f4'), c]).astype('f4')
        return ctx.vertex_array(prog, [(ctx.buffer(d.tobytes()), '3f 3f 2f 3f',
                                        'vertex', 'normal', 'uv', 'color')], ctx.buffer(idx.tobytes()))

    coupe = [car_vao(m) for m in car_meshes]
    coupe_wheels = [car_vao(m) for m in wheel_meshes]
    traffic_vaos = [car_vao(m) for m in traffic]

    skyprog = ctx.program(
        vertex_shader='''#version 330
        in vec2 pos; out vec2 uv;
        void main(){ uv=pos*0.5+0.5; gl_Position=vec4(pos,0.999,1.0); }''',
        fragment_shader='''#version 330
        uniform float after; uniform vec2 sun; in vec2 uv; out vec4 o;
        void main(){
          float horizon=1.0-uv.y;
          vec3 low=mix(vec3(0.10,0.10,0.13), vec3(0.86,0.60,0.44), after);
          vec3 high=mix(vec3(0.02,0.03,0.05), vec3(0.16,0.26,0.46), after);
          vec3 col=mix(high,low,pow(clamp(horizon,0.0,1.0),after>0.5?2.2:1.6));
          float d=distance(uv,sun);
          col+=vec3(1.0,0.78,0.52)*exp(-d*d*200.0)*after*2.8;
          col+=vec3(1.0,0.82,0.58)*exp(-d*d*18.0)*after*0.42;
          o=vec4(col,1.0); }''')
    quad = ctx.buffer(np.array([-1, -1, 3, -1, -1, 3], dtype='f4').tobytes())
    skyvao = ctx.vertex_array(skyprog, [(quad, '2f', 'pos')])
    skyprog['after'].value = 1.0 if AFTER else 0.0
    skyprog['sun'].value = (0.80, 0.16) if AFTER else (0.5, 0.5)

    W, H = int(os.environ.get('W', 512 if VIEW == 'icon' else 1280)), int(os.environ.get('H', 512 if VIEW == 'icon' else 720))
    fbo = ctx.simple_framebuffer((W, H), components=4)
    fbo.use()
    ctx.enable(moderngl.DEPTH_TEST)

    # camera: chase height behind the player car, or a close card shot
    p, f, r, u = R.frame(S0)
    car_pos = p + r * 6.0
    if VIEW == 'icon':
        # three-quarter rear, low enough that the wheels sit in their arches
        eye = car_pos + np.array([0, 4.5, 0]) - f * 21.0 + r * 5.0
        target = car_pos + np.array([0, 1.55, 0]) + f * 13.0 + r * 0.4
        fov = 54
    elif VIEW == 'thumb':
        # three-quarter rear so the wheels, arches and wing read, still showing the road
        eye = car_pos + np.array([0, 4.3, 0]) - f * 19.0 + r * 5.2
        target = car_pos + np.array([0, 1.55, 0]) + f * 15.0 + r * 1.2
        fov = 52
    else:
        eye = p + np.array([0, 7.4, 0]) - f * 18.0 + r * 3.0
        target = R.frame(S0 + 120)[0] + np.array([0, 3.0, 0])
        fov = 58
    fw = target - eye; fw /= np.linalg.norm(fw)
    side = np.cross(fw, [0, 1, 0]); side /= np.linalg.norm(side)
    up = np.cross(side, fw)
    cam = np.array([[*side, -side @ eye], [*up, -up @ eye], [*(-fw), fw @ eye], [0, 0, 0, 1]])
    near, far = 0.5, 4000
    # put the sun where the shot can see it: ahead, high and off to one side, so the
    # car gets a rim light and the shafts cross the frame
    if VIEW in ('thumb', 'icon'):
        # aim the sun at a chosen point on the card, just above the wall line, by
        # building the camera ray that hits it
        su_u, su_v = (0.72, 0.115) if VIEW == 'thumb' else (0.80, 0.135)
        tanv = math.tan(math.radians(fov) / 2)
        k = fw + side * ((2 * su_u - 1) * tanv * (W / H)) + up * ((1 - 2 * su_v) * tanv)
    else:
        k = fw * 0.60 + up * 0.55 - side * 0.38
    k = k / np.linalg.norm(k)
    k /= np.linalg.norm(k)
    prog['key'].value = tuple(float(v) for v in k)
    q = 1 / math.tan(math.radians(fov) / 2)
    pr = np.array([[q * H / W, 0, 0, 0], [0, q, 0, 0],
                   [0, 0, -(far + near) / (far - near), -2 * far * near / (far - near)],
                   [0, 0, -1, 0]])
    prog['cam'].write((pr @ cam).astype('f4').T.tobytes())
    prog['eye'].value = tuple(eye)
    sun_uv = None
    clip = (pr @ cam) @ np.array([*(eye + k * 6000.0), 1.0])
    if clip[3] > 0:
        su = clip[:3] / clip[3]
        sun_uv = (su[0] * 0.5 + 0.5, 0.5 - su[1] * 0.5)
        # the sky shader's uv runs bottom-up; sun_uv is in image space (top-down)
        skyprog['sun'].value = (min(max(sun_uv[0], 0.0), 1.0), min(max(1.0 - sun_uv[1], 0.0), 1.0))

    fbo.clear(0.06, 0.07, 0.09, 0)
    ctx.disable(moderngl.DEPTH_TEST)
    skyvao.render()
    ctx.enable(moderngl.DEPTH_TEST)
    prog['paint'].value = (1.0, 1.0, 1.0)
    for name, texture, mode, em in (('road', tex_asphalt, 1, 0.0), ('concrete', tex_concrete, 1, 0.0),
                                    ('window', tex_window, 1, 0.85), ('flat', tex_asphalt, 0, 0.0),
                                    ('water', tex_asphalt, 3 if AFTER else 1, 0.0)):
        if name not in buffers:
            continue
        texture.use(0)
        prog['tex'].value = 0
        prog['mode'].value = mode
        prog['emissive'].value = em
        # the wet sheen is a reflection of the key light on the road; kept low on the cards
        # so it reads as damp asphalt instead of a blown-out pool
        prog['wet'].value = ((0.5 if VIEW in ('thumb', 'icon') else 1.0) if (AFTER and name == 'road') else 0.0)
        prog['model'].write(np.eye(4, dtype='f4').T.tobytes())
        buffers[name].render()
    # paint pass on top
    if 'paint' in buffers:
        ctx.enable(moderngl.BLEND)
        tex_paint.use(0)
        prog['tex'].value = 0
        prog['mode'].value = 1
        prog['emissive'].value = 0.0
        buffers['paint'].render()
        ctx.disable(moderngl.BLEND)

    # the player coupe, three lanes to the left, and traffic ahead
    def place(vao, pos, rot, scale=1.0):
        m = np.eye(4)
        m[:3, :3] = rot * scale
        m[:3, 3] = pos
        prog['model'].write(m.astype('f4').T.tobytes())
        vao.render()

    prog['mode'].value = 0
    prog['emissive'].value = 0.0
    prog['rim'].value = 0.9 if VIEW == 'icon' else (1.05 if VIEW == 'thumb' else 0.0)
    prog['fill'].value = 0.9 if VIEW == 'icon' else (0.95 if VIEW == 'thumb' else 0.0)
    # store cards get a brighter paint than the in-game navy: a 64 px icon needs the car to
    # separate from the road, and the card is a poster, not a screenshot
    prog['paint'].value = (1.18, 1.14, 1.10) if VIEW == 'icon' else ((1.15, 1.12, 1.08) if VIEW == 'thumb' else (1.0, 1.0, 1.0))
    pp, pf, prr, pu = R.frame(S0)
    # the licensed car is authored with its origin at mid height, so a car drawn straight
    # onto the road frame is buried up to its sills: lift it by half its height
    car_world = pp + prr * 6.0 + np.array([0, 2.45, 0])
    prog['gradBase'].value = float(car_world[1] - 2.35)
    prog['gradTop'].value = float(car_world[1] + 2.40)
    # the licensed mesh faces the opposite way to the road frame; turn it so the car
    # drives away from the camera and the traffic ahead is genuinely ahead
    flip = np.array([[-1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, -1.0]])
    car_rot = R.car_rot(pf) @ flip
    place(coupe[0], car_world, car_rot)
    prog['gradBase'].value = 0.0
    prog['gradTop'].value = 0.0
    # tyres are near black in the source file; a lift keeps them readable as wheels
    prog['paint'].value = (3.4, 3.4, 3.5)
    for w in coupe_wheels:
        place(w, car_world, car_rot)
    prog['paint'].value = (1.18, 1.14, 1.10) if VIEW == 'icon' else ((1.15, 1.12, 1.08) if VIEW == 'thumb' else (1.0, 1.0, 1.0))
    place(coupe[1], car_world, car_rot)
    if AFTER:
        # tyre smoke off the rear wheels: layered puffs, the honest stand-in for the
        # volumetric smoke in the reel
        ctx.enable(moderngl.BLEND)
        ctx.blend_func = moderngl.SRC_ALPHA, moderngl.ONE_MINUS_SRC_ALPHA
        for (back, up, side, size, alpha) in (
                (3.0, 0.35, 3.9, 1.5, 0.34), (4.6, 0.9, 4.3, 2.3, 0.22),
                (6.8, 1.8, 4.7, 3.2, 0.13), (2.8, 0.30, -3.9, 1.4, 0.32),
                (4.4, 0.85, -4.3, 2.2, 0.20), (6.4, 1.7, -4.7, 3.0, 0.12)):
            centre = pp - pf * back + np.array([0, up, 0]) + prr * side
            smoke_puff(centre, size, alpha)
        ctx.disable(moderngl.BLEND)
    for (s, lane, ti) in ((S0 + 70, -6, 0), (S0 + 120, 6, 1), (S0 + 190, -18, 0), (S0 + 240, 18, 1)):
        tp, tf, tr, tu = R.frame(s)
        place(traffic_vaos[ti], tp + tr * lane + np.array([0, 2.45, 0]), R.car_rot(tf) @ flip)

    img = Image.frombytes('RGBA', (W, H), fbo.read(components=4)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    bg = Image.new('RGBA', (W, H), (18, 22, 30, 255))
    bg.alpha_composite(img)
    out = bg.convert('RGB')

    if AFTER:
        if VIEW in ('thumb', 'icon'):
            out = post(out, sun_uv, 1.26, 0.55, 0.28, True)
        else:
            out = post(out, sun_uv, 1.12, 0.75, 0.7, True)
    if VIEW in ('thumb', 'icon'):
        out = card_finish(out, VIEW)
    if OUT:
        name = OUT
    else:
        # VIEW has to be in the filename: without it hero, thumb and icon all
        # write the same file and the last one silently wins.
        name = './afterlight-look-%s-%s.jpg' % ('after' if AFTER else 'before', VIEW)
    if name.lower().endswith('.png'):
        out.save(name)
    else:
        out.save(name, quality=93)
    print(name)


def card_finish(img, view):
    """Store-card finishing: a touch of vignette so the middle reads at small size, and
    the title only where it stays legible."""
    a = np.asarray(img).astype(np.float32) / 255.0
    h, w, _ = a.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx, ny = xx / w - 0.5, yy / h - 0.5
    v = 1.0 - np.clip((nx * nx + ny * ny) * (1.35 if view == 'icon' else 0.95), 0.0, 0.45)
    a = a * v[..., None]
    img = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    if view == 'thumb':
        d = ImageDraw.Draw(img)
        size = int(h * 0.070)
        font = ImageFont.truetype('/usr/local/lib/python3.13/site-packages/matplotlib/mpl-data/fonts/ttf/DejaVuSans-Bold.ttf', size)
        text = 'Afterlight Expressway'
        x, y = int(w * 0.042), int(h * 0.055)
        for ox, oy, col in ((3, 3, (0, 0, 0)), (0, 0, (245, 240, 232))):
            d.text((x + ox, y + oy), text, font=font, fill=col)
        d.rectangle([x + 2, y + int(size * 1.30), x + int(size * 1.0), y + int(size * 1.38)],
                    fill=(120, 220, 170))
    return img


def post(img, sun_uv=None, contrast=1.12, ray_strength=0.75, glow_gain=0.7, blur_rays=True):
    """Screen-space sun shafts and a bloom pass, done the same way a game would: from
    the bright pixels of the frame, blurred and smeared toward the sun."""
    a = np.asarray(img).astype(np.float32) / 255.0
    h, w, _ = a.shape
    lum = a.max(axis=2)
    bright = np.clip((lum - 0.62) / 0.38, 0, 1)
    if sun_uv is None:
        sun_uv = (0.78, 0.10)
    sx, sy = int(w * sun_uv[0]), int(h * sun_uv[1])
    off = max(0.0, -sun_uv[0], sun_uv[0] - 1.0, -sun_uv[1], sun_uv[1] - 1.0)
    sun_strength = max(0.0, 1.0 - off * 1.6)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dx, dy = xx - sx, yy - sy
    dist = np.sqrt(dx * dx + dy * dy) + 1e-3
    rays = np.zeros((h, w), np.float32)
    for k in range(1, 14):
        ox = (dx / dist * k * 26).astype(np.int32)
        oy = (dy / dist * k * 26).astype(np.int32)
        sx2 = np.clip(xx + ox, 0, w - 1).astype(np.int32)
        sy2 = np.clip(yy + oy, 0, h - 1).astype(np.int32)
        rays += bright[sy2, sx2] * (1.0 / k)
    rays = rays / (rays.max() + 1e-6)
    if blur_rays:
        rs = np.asarray(Image.fromarray((np.clip(rays, 0, 1) * 255).astype(np.uint8))
                        .resize((max(w // 8, 8), max(h // 8, 8)), Image.BILINEAR))
        rays = np.asarray(Image.fromarray(rs).resize((w, h), Image.BICUBIC)).astype(np.float32) / 255.0
    rays *= np.clip(1.0 - dist / (w * 0.95), 0, 1) ** 2
    glow = np.exp(-(dist / (w * 0.10)) ** 2) * 0.13
    warm = np.array([1.0, 0.86, 0.62], np.float32)
    a = a + (rays[..., None] * ray_strength + glow[..., None] * glow_gain) * warm * sun_strength
    # soft bloom from the bright pass
    small = np.asarray(Image.fromarray((bright * 255).astype(np.uint8)).resize((w // 8, h // 8), Image.BILINEAR))
    blur = np.asarray(Image.fromarray(small).resize((w, h), Image.BICUBIC)).astype(np.float32) / 255.0
    a = a + blur[..., None] * np.array([0.55, 0.60, 0.72], np.float32) * 0.30
    a = 1.0 - np.exp(-a * 1.18)
    a = (a - 0.5) * contrast + 0.5
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))


if __name__ == '__main__':
    main()
