"""Offline preview of generated meshes: studio views of the car."""
import json, struct, math, os
import numpy as np
import moderngl
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, 'assets')
OUTDIR = ROOT
# the shipped scripts hardcode a Noto path that does not exist outside the
# original machine; fall back through the fonts that are actually present
FONT_CANDIDATES = [
    '/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf',
    '/usr/local/lib/python3.13/site-packages/matplotlib/mpl-data/fonts/ttf/DejaVuSans-Bold.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
]
def load_font(size):
    for p in FONT_CANDIDATES:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()

def load_glb(path):
    data=open(path,'rb').read()
    off=12; js=None; bin_=None
    while off<len(data):
        ln,typ=struct.unpack('<II',data[off:off+8]); chunk=data[off+8:off+8+ln]; off+=8+ln
        if typ==0x4E4F534A: js=json.loads(chunk)
        else: bin_=chunk
    out=[]
    for prim in js['meshes'][0]['primitives']:
        def acc(i):
            a=js['accessors'][i]; bv=js['bufferViews'][a['bufferView']]
            st=bv['byteOffset']; n=a['count']
            if a['type']=='VEC3': return np.frombuffer(bin_,dtype='<f4',count=n*3,offset=st).reshape(n,3)
            return np.frombuffer(bin_,dtype='<u4',count=n,offset=st)
        v=acc(prim['attributes']['POSITION']); nn=acc(prim['attributes']['NORMAL']); idx=acc(prim['indices'])
        mat=js['materials'][prim['material']]
        out.append({'v':v,'n':nn,'i':idx,'col':tuple(mat['pbrMetallicRoughness']['baseColorFactor'][:3]),'name':mat.get('name','')})
    return out

def pack(parts):
    rows=[]
    for p in parts:
        v=p['v'][p['i']]; n=p['n'][p['i']]
        col=np.tile(np.array(p['col'],dtype='f4'),(len(v),1))
        rows.append(np.hstack([v,n,col]))
    return np.vstack(rows).astype('f4')

if __name__=='__main__':
    A=ASSETS + '/'
    parts=[]
    # coupe_roof.glb has never been written by make_car.py; the roof is part of
    # coupe_glass.glb. Loading it raised FileNotFoundError on every run.
    for f in ['coupe_body.glb','coupe_glass.glb','coupe_lights.glb','coupe_interior.glb']:
        for p in load_glb(A+f):
            if p['name']=='Glass': p['col']=(0.09,0.13,0.17)
            if p['name']=='Lamp': p['col']=(0.95,0.95,0.86)
            if p['name']=='Tail': p['col']=(0.62,0.05,0.06)
            parts.append(p)
    body=pack(parts)
    wheel=pack(load_glb(A+'wheel.glb'))
    rows=[body]
    # wheel.glb is authored with its axis on +x, which is already the car's axle
    # axis, so it needs no rotation. The old 90-degree turn pointed the discs
    # forward. x is set so the tyre's outer face is flush with the body flank.
    for sx in (-1,1):
        for z in (-4.55,4.50):
            w=wheel.copy(); w[:,:3]+=np.array([sx*2.78,-0.46,z],dtype='f4'); rows.append(w)
    data=np.vstack(rows)
    ctx=moderngl.create_standalone_context(backend='egl')
    prog=ctx.program(vertex_shader='''#version 330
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
    buf=ctx.buffer(data.tobytes())
    vao=ctx.vertex_array(prog,[(buf,'3f 3f 3f','vertex','normal','color')])
    ctx.enable(moderngl.DEPTH_TEST)
    def shot(az,el,dist,title,n):
        w,h=960,600
        fbo=ctx.simple_framebuffer((w,h),components=4);fbo.use();fbo.clear(0.02,0.03,0.04,0)
        target=np.array([0,0.75,0]); eye=target+np.array([math.cos(az)*math.cos(el),math.sin(el),math.sin(az)*math.cos(el)])*dist
        f=target-eye; f/=np.linalg.norm(f); side=np.cross(f,[0,1,0]); side/=np.linalg.norm(side); u=np.cross(side,f)
        a=np.array([[*side,-side@eye],[*u,-u@eye],[*(-f),f@eye],[0,0,0,1]])
        near,far=0.5,200;q=1/math.tan(math.radians(28)/2)
        pr=np.array([[q*h/w,0,0,0],[0,q,0,0],[0,0,-(far+near)/(far-near),-2*far*near/(far-near)],[0,0,-1,0]])
        prog['cam'].write((pr@a).astype('f4').T.tobytes());prog['eye'].value=tuple(eye)
        k=np.array([0.4,0.7,0.6]);k/=np.linalg.norm(k);prog['key'].value=tuple(k)
        vao.render()
        img=Image.frombytes('RGBA',(w,h),fbo.read(components=4)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        bg=Image.new('RGBA',(w,h),(20,26,34,255));bg.alpha_composite(img)
        d=ImageDraw.Draw(bg);d.text((24,16),title,font=load_font(24),fill='#dceaf2')
        bg.convert('RGB').save(os.path.join(OUTDIR,'car-view-%d.jpg'%n),quality=93)
    shot(math.radians(-126),math.radians(15),25,'rear three-quarter',1)
    shot(math.radians(-40),math.radians(13),25,'front three-quarter',2)
    shot(math.radians(180),math.radians(2),27,'side',3)

    # Phase 1 pass test also wants a cockpit view. The body is authored +Z rearward,
    # so the driver sits just ahead of z=0 looking down -Z; the camera goes on the
    # driver's head and the near clip has to be short enough not to sit inside glass.
    def shot_at(eye, target, title, n, fov=34, near=0.12):
        w,h=960,600
        fbo=ctx.simple_framebuffer((w,h),components=4);fbo.use();fbo.clear(0.02,0.03,0.04,0)
        eye=np.array(eye,dtype='f8'); target=np.array(target,dtype='f8')
        f=target-eye; f/=np.linalg.norm(f)
        up=np.array([0.0,1.0,0.0])
        side=np.cross(f,up); side/=np.linalg.norm(side); u=np.cross(side,f)
        a=np.array([[*side,-side@eye],[*u,-u@eye],[*(-f),f@eye],[0,0,0,1]])
        far=200; q=1/math.tan(math.radians(fov)/2)
        pr=np.array([[q*h/w,0,0,0],[0,q,0,0],[0,0,-(far+near)/(far-near),-2*far*near/(far-near)],[0,0,-1,0]])
        prog['cam'].write((pr@a).astype('f4').T.tobytes());prog['eye'].value=tuple(eye)
        k=np.array([0.4,0.7,0.6]);k/=np.linalg.norm(k);prog['key'].value=tuple(k)
        vao.render()
        img=Image.frombytes('RGBA',(w,h),fbo.read(components=4)).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        bg=Image.new('RGBA',(w,h),(20,26,34,255));bg.alpha_composite(img)
        d=ImageDraw.Draw(bg);d.text((24,16),title,font=load_font(24),fill='#dceaf2')
        bg.convert('RGB').save(os.path.join(OUTDIR,'car-view-%d.jpg'%n),quality=93)

    # driver's eye, looking forward over the nose
    shot_at((0.0,1.92,0.55),(0.0,1.55,-6.0),'cockpit',4)
