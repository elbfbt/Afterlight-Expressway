"""Minimal mesh builder + binary glTF (.glb) writer, plus an offline preview renderer."""
import json, math, struct
import numpy as np

class Mesh:
    def __init__(self, name, color=(0.6,0.6,0.6), metallic=0.0, roughness=0.5):
        self.name=name; self.color=color; self.metallic=metallic; self.roughness=roughness
        self.v=[]; self.n=[]; self.i=[]; self.uv=[]
    def add(self, verts, normals, faces, offset=None, uvs=None):
        base=len(self.v) if offset is None else offset
        self.v.extend(verts); self.n.extend(normals)
        if uvs is not None:
            if len(self.uv)==0:
                self.uv=[(0.0,0.0)]*base
            self.uv.extend(uvs)
        self.i.extend([base+k for f in faces for k in f])
        return base
    def tris(self): return len(self.i)//3
    def merge(self, other, offset=(0,0,0)):
        base=len(self.v); ox,oy,oz=offset
        self.v.extend([(x+ox,y+oy,z+oz) for (x,y,z) in other.v]); self.n.extend(other.n)
        self.i.extend([base+k for k in other.i]); return self

def superellipse(half_w, y_center, half_h, exp, n, top_scale=1.0):
    pts=[]
    for k in range(n):
        a=2*math.pi*k/n
        c,s=math.cos(a),math.sin(a)
        x=half_w*math.copysign(abs(c)**(2/exp),c)
        y=half_h*math.copysign(abs(s)**(2/exp),s)
        w=1.0 if s<0 else top_scale
        pts.append((x*w, y_center+y))
    return pts

def loft(mesh, sections, cap_start=True, cap_end=True):
    """sections: list of (z, [(x,y),...]) with equal point counts."""
    n=len(sections[0][1]); verts=[]; faces=[]
    for z,pts in sections:
        for x,y in pts: verts.append((x,y,z))
    for si in range(len(sections)-1):
        a=si*n; b=(si+1)*n
        for k in range(n):
            k2=(k+1)%n
            faces.append([a+k,a+k2,b+k2,b+k])
    if cap_start:
        z=min(s[0] for s in sections)-0.001
        c=len(verts); verts.append((0,sum(p[1] for p in sections[0][1])/n,z))
        for k in range(n): faces.append([c,k,(k+1)%n])
    if cap_end:
        z=max(s[0] for s in sections)+0.001
        base=(len(sections)-1)*n
        c=len(verts); verts.append((0,sum(p[1] for p in sections[-1][1])/n,z))
        for k in range(n): faces.append([c,base+(k+1)%n,base+k])
    tris=[]
    for f in faces:
        if len(f)==4: tris.append([f[0],f[1],f[2]]); tris.append([f[0],f[2],f[3]])
        else: tris.append([f[0],f[1],f[2]])
    v=np.array(verts,dtype=np.float64); t=np.array(tris,dtype=np.int64)
    normals=np.zeros_like(v)
    fn=np.cross(v[t[:,1]]-v[t[:,0]],v[t[:,2]]-v[t[:,0]])
    for k in range(3): np.add.at(normals,t[:,k],fn)
    ln=np.linalg.norm(normals,axis=1); ln[ln==0]=1; normals/=ln[:,None]
    mesh.add([tuple(p) for p in v],[tuple(nn) for nn in normals],tris)

def revolve(mesh, profile, segments, axis='x', close=True, color_offset=None):
    """profile: list of (radius, axial) around axis; generates a surface of revolution."""
    verts=[]; faces=[]; n=len(profile)
    for s in range(segments+1 if close else segments):
        a=2*math.pi*s/segments
        for r,ax in profile:
            if axis=='x': verts.append((ax, math.cos(a)*r, math.sin(a)*r))
            elif axis=='y': verts.append((math.cos(a)*r, ax, math.sin(a)*r))
            else: verts.append((math.cos(a)*r, math.sin(a)*r, ax))
    rings=(segments+1) if close else segments
    for s in range(segments if close else segments-1):
        for k in range(n-1):
            a=s*n+k; b=(s+1)*n+k
            faces.append([a,a+1,b+1,b])
    tris=[]
    for f in faces:
        tris.append([f[0],f[1],f[2]]); tris.append([f[0],f[2],f[3]])
    v=np.array(verts,dtype=np.float64); t=np.array(tris,dtype=np.int64)
    normals=np.zeros_like(v)
    fn=np.cross(v[t[:,1]]-v[t[:,0]],v[t[:,2]]-v[t[:,0]])
    for k in range(3): np.add.at(normals,t[:,k],fn)
    ln=np.linalg.norm(normals,axis=1); ln[ln==0]=1; normals/=ln[:,None]
    mesh.add([tuple(p) for p in v],[tuple(nn) for nn in normals],tris)

def box(mesh, center, size, color=None):
    cx,cy,cz=center; sx,sy,sz=size
    v=[(cx-sx/2,cy-sy/2,cz-sz/2),(cx+sx/2,cy-sy/2,cz-sz/2),(cx+sx/2,cy+sy/2,cz-sz/2),(cx-sx/2,cy+sy/2,cz-sz/2),
       (cx-sx/2,cy-sy/2,cz+sz/2),(cx+sx/2,cy-sy/2,cz+sz/2),(cx+sx/2,cy+sy/2,cz+sz/2),(cx-sx/2,cy+sy/2,cz+sz/2)]
    n=[(0,0,-1)]*4+[(0,0,1)]*4
    f=[[0,1,2,3],[4,7,6,5],[0,4,5,1],[3,2,6,7],[0,3,7,4],[1,5,6,2]]
    mesh.add(v,n,f)

def write_glb(path, meshes):
    buffers=[]; views=[]; accessors=[]; prims=[]; materials=[]
    offset=0
    for mi,m in enumerate(meshes):
        v=np.array(m.v,dtype=np.float32).tobytes()
        n=np.array(m.n,dtype=np.float32).tobytes()
        has_uv = len(m.uv)==len(m.v) and len(m.uv)>0
        uvb=np.array(m.uv,dtype=np.float32).tobytes() if has_uv else b''
        idx=np.array(m.i,dtype=np.uint32).tobytes()
        vmin=np.array(m.v,dtype=np.float32).min(axis=0).tolist()
        vmax=np.array(m.v,dtype=np.float32).max(axis=0).tolist()
        parts=[]
        seq=[(v,34962),(n,34962)]
        if has_uv: seq.append((uvb,34962))
        seq.append((idx,34963))
        for data,target in seq:
            views.append({"buffer":0,"byteOffset":offset,"byteLength":len(data),"target":target})
            buffers.append(data); offset+=len(data)
            parts.append(len(views)-1)
        accessors.append({"bufferView":parts[0],"componentType":5126,"count":len(m.v),"type":"VEC3","min":vmin,"max":vmax})
        accessors.append({"bufferView":parts[1],"componentType":5126,"count":len(m.n),"type":"VEC3"})
        if has_uv:
            accessors.append({"bufferView":parts[2],"componentType":5126,"count":len(m.uv),"type":"VEC2"})
        accessors.append({"bufferView":parts[-1],"componentType":5125,"count":len(m.i),"type":"SCALAR"})
        materials.append({"name":m.name,"doubleSided":True,"pbrMetallicRoughness":{
            "baseColorFactor":[*m.color,1.0],"metallicFactor":m.metallic,"roughnessFactor":m.roughness}})
        base_i=len(accessors)-3-(1 if has_uv else 0)
        attrs={"POSITION":base_i,"NORMAL":base_i+1}
        if has_uv: attrs["TEXCOORD_0"]=base_i+2
        prims.append({"attributes":attrs,"indices":len(accessors)-1,"material":mi})
    binary=b''.join(buffers)
    while len(binary)%4: binary+=b'\x00'
    gltf={"asset":{"version":"2.0","generator":"Afterlight meshkit"},"scene":0,
        "scenes":[{"nodes":[0]}],"nodes":[{"mesh":0,"name":path.split('/')[-1].replace('.glb','')}],
        "meshes":[{"primitives":prims}],"materials":materials,
        "buffers":[{"byteLength":len(binary)}],"bufferViews":views,"accessors":accessors}
    js=json.dumps(gltf,separators=(',',':')).encode()
    while len(js)%4: js+=b' '
    total=12+8+len(js)+8+len(binary)
    with open(path,'wb') as f:
        f.write(b'glTF'+struct.pack('<II',2,total))
        f.write(struct.pack('<I',len(js))+b'JSON'+js)
        f.write(struct.pack('<I',len(binary))+b'BIN\x00'+binary)
    return total


def catmull(points, samples):
    """Resample a polyline through control points with a Catmull-Rom spline."""
    pts=[points[0]]+list(points)+[points[-1]]
    out=[]
    segs=len(pts)-3
    for s in range(segs):
        p0,p1,p2,p3=pts[s],pts[s+1],pts[s+2],pts[s+3]
        steps=samples//segs + (1 if s<samples%segs else 0)
        for k in range(steps):
            t=k/steps; t2,t3=t*t,t*t*t
            x=0.5*((2*p1[0])+(-p0[0]+p2[0])*t+(2*p0[0]-5*p1[0]+4*p2[0]-p3[0])*t2+(-p0[0]+3*p1[0]-3*p2[0]+p3[0])*t3)
            y=0.5*((2*p1[1])+(-p0[1]+p2[1])*t+(2*p0[1]-5*p1[1]+4*p2[1]-p3[1])*t2+(-p0[1]+3*p1[1]-3*p2[1]+p3[1])*t3)
            out.append((x,y))
    out.append(tuple(points[-1]))
    return out
