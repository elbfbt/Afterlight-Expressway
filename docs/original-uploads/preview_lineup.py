"""Offline studio render of the traffic silhouettes side by side."""
import sys, math, json, struct
sys.path.insert(0, '/downloads/afterlight/tools')
import numpy as np
import moderngl
from PIL import Image, ImageDraw, ImageFont
from preview_glb import load_glb, pack


def place(parts, offset, yaw=0.0):
    c, s = math.cos(yaw), math.sin(yaw)
    rot = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]], dtype='f4')
    out = []
    for p in parts:
        q = dict(p)
        q['v'] = (p['v'] @ rot.T) + np.array(offset, dtype='f4')
        q['n'] = p['n'] @ rot.T
        out.append(q)
    return out


def main():
    A = '/downloads/afterlight/assets/traffic/'
    names = ['sedan', 'suv', 'van', 'pickup']
    labels = ['sedan 7.2 x 15.8', 'SUV 7.9 x 16.6', 'van 8.2 x 18.9', 'pickup 7.7 x 18.3']
    parts = []
    xs = [-21, -7, 8, 24]
    for n, x in zip(names, xs):
        for p in load_glb(A + 'traffic_%s.glb' % n):
            if p['name'] == 'Glass':
                p['col'] = (0.09, 0.13, 0.17)
            if p['name'] == 'Lamp':
                p['col'] = (0.95, 0.95, 0.86)
            if p['name'] == 'Tail':
                p['col'] = (0.62, 0.05, 0.06)
            parts.append(place([p], (x, 0, 0), math.radians(-24))[0])
    ground = [{'v': np.array([[-90, 0, -60], [90, 0, -60], [90, 0, 60], [-90, 0, 60]], dtype='f4'),
               'n': np.array([[0, 1, 0]] * 4, dtype='f4'),
               'i': np.array([0, 1, 2, 0, 2, 3], dtype='u4'),
               'col': (0.055, 0.06, 0.07), 'name': 'Ground'}]
    data = pack(parts + ground)

    ctx = moderngl.create_standalone_context(backend='egl')
    prog = ctx.program(vertex_shader='''#version 330
    uniform mat4 cam; in vec3 vertex; in vec3 normal; in vec3 color;
    out vec3 p; out vec3 n; out vec3 c;
    void main(){p=vertex;n=normal;c=color;gl_Position=cam*vec4(vertex,1.0);}''',
    fragment_shader='''#version 330
    uniform vec3 eye; uniform vec3 key; in vec3 p; in vec3 n; in vec3 c; out vec4 o;
    void main(){ vec3 v=normalize(eye-p); vec3 h=normalize(v+key);
      float d=max(0.0,dot(n,key)); float rim=pow(1.0-max(0.0,dot(n,v)),2.2);
      float s=pow(max(0.0,dot(n,h)),44.0);
      vec3 col=c*(0.34+d*1.05)+vec3(0.5,0.6,0.75)*rim*0.45+vec3(1.0)*s*0.55;
      col=1.0-exp(-col*1.2); o=vec4(pow(col,vec3(0.9)),1.0);}''')
    buf = ctx.buffer(data.tobytes())
    vao = ctx.vertex_array(prog, [(buf, '3f 3f 3f', 'vertex', 'normal', 'color')])
    ctx.enable(moderngl.DEPTH_TEST)

    w, h = 1400, 620
    fbo = ctx.simple_framebuffer((w, h), components=4)
    fbo.use(); fbo.clear(0.02, 0.03, 0.04, 0)
    target = np.array([0, 2.0, 0])
    az, el, dist = math.radians(-74), math.radians(15), 66
    eye = target + np.array([math.cos(az) * math.cos(el), math.sin(el),
                             math.sin(az) * math.cos(el)]) * dist
    f = target - eye; f /= np.linalg.norm(f)
    side = np.cross(f, [0, 1, 0]); side /= np.linalg.norm(side)
    u = np.cross(side, f)
    a = np.array([[*side, -side @ eye], [*u, -u @ eye], [*(-f), f @ eye], [0, 0, 0, 1]])
    near, far, fov = 0.5, 400, 34
    q = 1 / math.tan(math.radians(fov) / 2)
    pr = np.array([[q * h / w, 0, 0, 0], [0, q, 0, 0],
                   [0, 0, -(far + near) / (far - near), -2 * far * near / (far - near)],
                   [0, 0, -1, 0]])
    prog['cam'].write((pr @ a).astype('f4').T.tobytes())
    prog['eye'].value = tuple(eye)
    k = np.array([0.42, 0.72, 0.55]); k /= np.linalg.norm(k)
    prog['key'].value = tuple(k)
    vao.render()
    img = Image.frombytes('RGBA', (w, h), fbo.read(components=4)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    bg = Image.new('RGBA', (w, h), (20, 26, 34, 255)); bg.alpha_composite(img)
    d = ImageDraw.Draw(bg)
    font = ImageFont.truetype('/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf', 22)
    d.text((24, 16), 'traffic silhouettes', font=font, fill='#dceaf2')
    small = ImageFont.truetype('/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf', 15)
    for lab, x in zip(list(reversed(labels)), xs):
        d.text((w // 2 + int(x * 9.2) - 60, h - 34), lab, font=small, fill='#9fb4c4')
    out = '/downloads/traffic-lineup.jpg'
    bg.convert('RGB').save(out, quality=93)
    print(out)


if __name__ == '__main__':
    main()
