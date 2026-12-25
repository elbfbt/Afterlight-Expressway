"""Minimal mesh builder + binary glTF (.glb) writer, plus an offline preview renderer."""
import json, math, struct
import numpy as np

class Mesh:
    def __init__(self, name, color=(0.6,0.6,0.6), metallic=0.0, roughness=0.5):
        self.name=name; self.color=color; self.metallic=metallic; self.roughness=roughness
        self.v=[]; self.n=[]; self.i=[]; self.uv=[]
    def add(self, verts, normals, faces, offset=None, uvs=None):
        base=len(self.v) if offset is None else offset
        n_new=len(verts)
        self.v.extend(verts); self.n.extend(normals)
        # UVs are all-or-nothing per mesh: once a mesh has them every later add
        # must supply them too, or the accessor count stops matching the vertex count.
        if uvs is not None or len(self.uv)>0:
            if uvs is None: uvs=[(0.0,0.0)]*n_new
            if len(uvs)!=n_new: raise ValueError('uv count %d != vertex count %d'%(len(uvs),n_new))
            if len(self.uv)<base: self.uv.extend([(0.0,0.0)]*(base-len(self.uv)))
            self.uv.extend(uvs)
        self.i.extend([base+k for f in faces for k in f])
        return base
    def tris(self): return len(self.i)//3
    def merge(self, other, offset=(0,0,0)):
        base=len(self.v); ox,oy,oz=offset
        self.v.extend([(x+ox,y+oy,z+oz) for (x,y,z) in other.v]); self.n.extend(other.n)
        if len(self.uv)>0 or len(other.uv)>0:
            if len(self.uv)<base: self.uv.extend([(0.0,0.0)]*(base-len(self.uv)))
            src=other.uv if len(other.uv)==len(other.v) else [(0.0,0.0)]*len(other.v)
            self.uv.extend(src)
        self.i.extend([base+k for k in other.i]); return self

def box_uvs(positions, normals, tile):
    """World-space box (triplanar) UVs: project onto the plane of the dominant
    normal axis. tile is studs per texture repeat. Isotropic maps (flake, weave,
    grain) are unaffected by the axis switch; the projection scale stays constant."""
    t=tile if tile and tile>0 else 1.0
    out=[]
    for (x,y,z),(nx,ny,nz) in zip(positions,normals):
        ax,ay,az=abs(nx),abs(ny),abs(nz)
        if ax>=ay and ax>=az: u,v=z,y
        elif ay>=az:          u,v=x,z
        else:                 u,v=x,y
        out.append((u/t,v/t))
    return out

def cyl_uvs(positions, axis='x', tile=8.0, tile_v=None):
    """Cylindrical UVs from final vertex positions: u is arc length around `axis`
    (angle * radius), v is the axial coordinate. Use to (re-)map a whole surface of
    revolution after it has been merged or translated, so every part shares one scale."""
    tv=tile_v if tile_v else tile
    out=[]
    for p in positions:
        x,y,z=p
        if axis=='x': ax,r,ang=x,math.hypot(y,z),math.atan2(z,y)
        elif axis=='y': ax,r,ang=y,math.hypot(x,z),math.atan2(x,z)
        else: ax,r,ang=z,math.hypot(x,y),math.atan2(y,x)
        if ang<0: ang+=2*math.pi
        out.append(((ang*r)/tile if tile else 0.0, ax/tv if tv else 0.0))
    return out

def apply_box_uvs(mesh, tile):
    """Give a whole mesh box-projected UVs. Use for parts built from panels and
    boxes; lofts and surfaces of revolution have their own generators."""
    if not mesh.v: return mesh
    mesh.uv=box_uvs(mesh.v,mesh.n,tile)
    return mesh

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

def loft_uvs(sections, tile=8.0, tile_v=None):
    """UVs for the vertex order loft() and the car lofts produce: section-major,
    ring order within a section. u is cumulative arc length around the ring,
    v is the axial coordinate. No caps are included, so this matches loft_body()."""
    tv=tile_v if tile_v else tile
    n=len(sections[0][1]); out=[]
    for z,pts in sections:
        cum=[0.0]
        for k in range(n):
            x0,y0=pts[k]; x1,y1=pts[(k+1)%n]
            cum.append(cum[-1]+math.hypot(x1-x0,y1-y0))
        for k in range(n):
            out.append((cum[k]/tile if tile else 0.0, z/tv if tv else 0.0))
    return out

def loft(mesh, sections, cap_start=True, cap_end=True, tile=8.0, tile_v=None):
    """sections: list of (z, [(x,y),...]) with equal point counts.

    UVs are arc length around the closed section ring (u) against distance along
    the axis (v), both in studs / tile. The single seam sits at ring point 0, which
    for a car body is the underside centre - out of sight. tile is the circumferential
    studs per repeat, tile_v the axial studs per repeat."""
    tv=tile_v if tile_v else tile
    n=len(sections[0][1]); verts=[]; faces=[]
    for z,pts in sections:
        for x,y in pts: verts.append((x,y,z))
    uvs=loft_uvs(sections,tile,tile_v)
    for si in range(len(sections)-1):
        a=si*n; b=(si+1)*n
        for k in range(n):
            k2=(k+1)%n
            faces.append([a+k,a+k2,b+k2,b+k])
    if cap_start:
        z=min(s[0] for s in sections)-0.001
        c=len(verts); verts.append((0,sum(p[1] for p in sections[0][1])/n,z)); uvs.append((0.0,z/tv))
        for k in range(n): faces.append([c,k,(k+1)%n])
    if cap_end:
        z=max(s[0] for s in sections)+0.001
        base=(len(sections)-1)*n
        c=len(verts); verts.append((0,sum(p[1] for p in sections[-1][1])/n,z)); uvs.append((0.0,z/tv))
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
    mesh.add([tuple(p) for p in v],[tuple(nn) for nn in normals],tris,uvs=uvs)

def revolve(mesh, profile, segments, axis='x', close=True, color_offset=None, tile=8.0, tile_v=None):
    """profile: list of (radius, axial) around axis; generates a surface of revolution.

    UVs are cylindrical: u is arc length around the ring (angle*radius) in studs/tile,
    v is the axial coordinate in studs/tile_v. Because u follows the local radius the
    pattern wraps over the shoulder of a tyre instead of shearing across it."""
    tv=tile_v if tile_v else tile
    verts=[]; faces=[]; uvs=[]; n=len(profile)
    for s in range(segments+1 if close else segments):
        a=2*math.pi*s/segments
        for r,ax in profile:
            if axis=='x': verts.append((ax, math.cos(a)*r, math.sin(a)*r))
            # the radial pair is written (sin, cos) so the ring turns the same way
            # about +y as it does about +x and +z; otherwise the winding is reversed
            elif axis=='y': verts.append((math.sin(a)*r, ax, math.cos(a)*r))
            else: verts.append((math.cos(a)*r, math.sin(a)*r, ax))
            uvs.append(((a*r)/tile if tile else 0.0, ax/tv if tv else 0.0))
    rings=(segments+1) if close else segments
    for s in range(segments if close else segments-1):
        for k in range(n-1):
            a=s*n+k; b=(s+1)*n+k
            # wound so the surface normal points away from the axis
            faces.append([a,b,b+1,a+1])
    tris=[]
    for f in faces:
        tris.append([f[0],f[1],f[2]]); tris.append([f[0],f[2],f[3]])
    v=np.array(verts,dtype=np.float64); t=np.array(tris,dtype=np.int64)
    normals=np.zeros_like(v)
    fn=np.cross(v[t[:,1]]-v[t[:,0]],v[t[:,2]]-v[t[:,0]])
    for k in range(3): np.add.at(normals,t[:,k],fn)
    ln=np.linalg.norm(normals,axis=1); ln[ln==0]=1; normals/=ln[:,None]
    mesh.add([tuple(p) for p in v],[tuple(nn) for nn in normals],tris,uvs=uvs)

def box(mesh, center, size, color=None, tile=8.0):
    """Axis-aligned box. Four vertices per face, not eight: a box corner belongs to
    three faces, and sharing one vertex across them forces one normal to stand in for
    three, which lights the sides as though they faced front or back. Twenty-four
    vertices is the correct topology for a hard-edged box."""
    cx,cy,cz=center; sx,sy,sz=size
    hx,hy,hz=sx/2,sy/2,sz/2
    faces=[
        ((0,0,-1),[(-hx,-hy,-hz),(hx,-hy,-hz),(hx,hy,-hz),(-hx,hy,-hz)]),
        ((0,0, 1),[(-hx,-hy,hz),(-hx,hy,hz),(hx,hy,hz),(hx,-hy,hz)]),
        ((1,0, 0),[(hx,-hy,-hz),(hx,-hy,hz),(hx,hy,hz),(hx,hy,-hz)]),
        ((-1,0,0),[(-hx,-hy,-hz),(-hx,hy,-hz),(-hx,hy,hz),(-hx,-hy,hz)]),
        ((0,1, 0),[(-hx,hy,-hz),(-hx,hy,hz),(hx,hy,hz),(hx,hy,-hz)]),
        ((0,-1,0),[(-hx,-hy,-hz),(hx,-hy,-hz),(hx,-hy,hz),(-hx,-hy,hz)]),
    ]
    verts=[];normals=[];uvs=[];tris=[]
    for nrm,pts in faces:
        # wind counter-clockwise seen from outside; flip if the corner order is not
        p0,p1,p2=np.array(pts[0]),np.array(pts[1]),np.array(pts[2])
        if np.dot(np.cross(p1-p0,p2-p0),np.array(nrm))<0:
            pts=[pts[0],pts[3],pts[2],pts[1]]
        base=len(verts)
        for (px,py,pz) in pts:
            verts.append((cx+px,cy+py,cz+pz)); normals.append(nrm)
        uvs.extend(box_uvs(verts[base:base+4],normals[base:base+4],tile))
        tris.append([base,base+1,base+2]); tris.append([base,base+2,base+3])
    mesh.add(verts,normals,tris,uvs=uvs)

def tangents(v, n, uv, idx):
    """Per-vertex tangent (VEC4, w = handedness) from positions, normals and UVs.

    Roblox expects OpenGL tangent-space normal maps and states that meshes should
    carry tangent data; a mesh without it can silently ignore the normal map. This
    is the standard per-triangle accumulation with Gram-Schmidt against the normal.
    Vertices on a UV seam share their tangent, which is a one-column artefact and
    acceptable here because every seam sits under the body or inside a wheel arch.
    """
    t = np.zeros((len(v), 3)); b = np.zeros((len(v), 3))
    tri = idx.reshape(-1, 3)
    for k in range(0, len(tri)):
        i0, i1, i2 = int(tri[k][0]), int(tri[k][1]), int(tri[k][2])
        p0, p1, p2 = v[i0], v[i1], v[i2]
        e1, e2 = p1 - p0, p2 - p0
        duv1 = uv[i1] - uv[i0]; duv2 = uv[i2] - uv[i0]
        den = duv1[0] * duv2[1] - duv2[0] * duv1[1]
        if abs(den) < 1e-12:
            continue
        r = 1.0 / den
        T = (e1 * duv2[1] - e2 * duv1[1]) * r
        B = (e2 * duv1[0] - e1 * duv2[0]) * r
        for j in (i0, i1, i2):
            t[j] += T; b[j] += B
    out = np.zeros((len(v), 4), dtype=np.float32)
    for j in range(len(v)):
        nj = n[j]
        tj = t[j] - nj * float(np.dot(nj, t[j]))
        ln = float(np.linalg.norm(tj))
        if ln < 1e-12:
            # degenerate UVs: pick any vector orthogonal to the normal
            a = np.array([1.0, 0.0, 0.0]) if abs(nj[0]) < 0.9 else np.array([0.0, 1.0, 0.0])
            tj = a - nj * float(np.dot(nj, a)); ln = float(np.linalg.norm(tj))
        tj = tj / ln
        w = 1.0 if float(np.dot(np.cross(nj, tj), b[j])) >= 0 else -1.0
        out[j] = (tj[0], tj[1], tj[2], w)
    return out

def write_glb(path, meshes, maps=None):
    """maps: optional {material_name: {normal: png, roughness: png, metalness: png}}.

    When supplied the textures are embedded in the GLB and wired to the glTF
    material (normalTexture, and roughness/metalness packed G/B into
    metallicRoughnessTexture). A glTF importer that honours PBR textures then
    arrives with the material already applied; one that does not simply ignores
    them. Either way the mesh is unchanged.
    """
    buffers=[]; views=[]; accessors=[]; prims=[]; materials=[]
    images=[]; textures=[]
    samplers=[{"magFilter":9729,"minFilter":9987,"wrapS":10497,"wrapT":10497}]
    offset=0

    def add_buffer_view(data, target=None):
        """Append a buffer view without breaking glTF's accessor alignment.

        PNG byte lengths are arbitrary. If an image is followed immediately by a
        float/uint32 vertex buffer, the next accessor can start on an unaligned
        address even though the GLB container itself is valid. Keep every view
        on a four-byte boundary; padding is unreferenced buffer data, not part of
        the view's byteLength.
        """
        nonlocal offset
        pad = (-offset) % 4
        if pad:
            buffers.append(b'\x00' * pad)
            offset += pad
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target is not None:
            view["target"] = target
        views.append(view)
        buffers.append(data)
        offset += len(data)
        return len(views) - 1

    import io
    from PIL import Image
    def encode(arr, maxdim=512):
        """PNG-encode, downscaling anything above maxdim. 512 is ample for a tiling
        detail map at driving-game distances and keeps the GLB inside the asset
        budget; the full-resolution maps stay in assets/textures for upload."""
        h, w = arr.shape[:2]
        if max(h, w) > maxdim:
            sc = maxdim / float(max(h, w))
            arr = np.asarray(Image.fromarray(arr).resize(
                (max(1, int(round(w * sc))), max(1, int(round(h * sc)))), Image.LANCZOS))
        buf = io.BytesIO(); Image.fromarray(arr).save(buf, format='PNG', optimize=True)
        return buf.getvalue()
    seen = {}
    def add_image_bytes(b):
        key = hash(b)
        if key in seen:
            return seen[key]
        image_view = add_buffer_view(b)
        images.append({"bufferView":image_view,"mimeType":"image/png"})
        textures.append({"sampler":0,"source":len(images)-1})
        seen[key] = len(textures) - 1
        return len(textures) - 1
    def load_rgb(p):
        return np.asarray(Image.open(p).convert('RGB'))
    def load_l(p):
        return np.asarray(Image.open(p).convert('L'))
    def pack_mr(rough_p, metal_p):
        """glTF metallicRoughness: G = roughness, B = metalness, R unused."""
        if rough_p and metal_p:
            r=load_l(rough_p); m=load_l(metal_p)
            if r.shape!=m.shape:
                m=np.asarray(Image.fromarray(m).resize((r.shape[1],r.shape[0]),Image.BILINEAR))
        elif rough_p:
            r=load_l(rough_p); m=np.zeros_like(r)
        elif metal_p:
            m=load_l(metal_p); r=np.full_like(m,255)
        else:
            return None
        out=np.zeros((r.shape[0],r.shape[1],3),dtype=np.uint8)
        out[:,:,0]=255; out[:,:,1]=r; out[:,:,2]=m
        return out
    for mi,m in enumerate(meshes):
        has_uv = len(m.uv)==len(m.v) and len(m.uv)>0
        # drop vertices no triangle references: they carry zero-length normals and
        # only inflate the accessor counts
        used=sorted(set(int(k) for k in m.i))
        remap={old:new for new,old in enumerate(used)}
        v=np.array([m.v[i] for i in used],dtype=np.float32)
        n=np.array([m.n[i] for i in used],dtype=np.float32)
        vb=v.tobytes(); nb=n.tobytes()
        uvb=np.array([m.uv[i] for i in used],dtype=np.float32).tobytes() if has_uv else b''
        idx=np.array([remap[int(k)] for k in m.i],dtype=np.uint32)
        ib=idx.tobytes()
        vmin=v.min(axis=0).tolist()
        vmax=v.max(axis=0).tolist()
        parts=[]
        # tangents are only meaningful where there are UVs to define a tangent frame
        if has_uv:
            tb = tangents(v, n, np.frombuffer(uvb, dtype=np.float32).reshape(-1, 2), idx).tobytes()
        else:
            tb = b''
        seq=[(vb,34962),(nb,34962)]
        if has_uv: seq.append((uvb,34962))
        if has_uv: seq.append((tb,34962))
        seq.append((ib,34963))
        for data,target in seq:
            parts.append(add_buffer_view(data, target))
        accessors.append({"bufferView":parts[0],"componentType":5126,"count":len(v),"type":"VEC3","min":vmin,"max":vmax})
        accessors.append({"bufferView":parts[1],"componentType":5126,"count":len(n),"type":"VEC3"})
        n_attr = 2
        if has_uv:
            accessors.append({"bufferView":parts[2],"componentType":5126,"count":len(used),"type":"VEC2"})
            accessors.append({"bufferView":parts[3],"componentType":5126,"count":len(v),"type":"VEC4"})
            n_attr = 4
        accessors.append({"bufferView":parts[-1],"componentType":5125,"count":len(idx),"type":"SCALAR"})
        mat={"name":m.name,"doubleSided":True,"pbrMetallicRoughness":{
            "baseColorFactor":[*m.color,1.0],"metallicFactor":m.metallic,"roughnessFactor":m.roughness}}
        spec=(maps or {}).get(m.name)
        if spec:
            if spec.get('normal'):
                mat["normalTexture"]={"index":add_image_bytes(encode(load_rgb(spec['normal']))),"texCoord":0,"scale":1.0}
            mr=pack_mr(spec.get('roughness'),spec.get('metalness'))
            if mr is not None:
                mat["metallicRoughnessTexture"]={"index":add_image_bytes(encode(mr)),"texCoord":0}
            # when a map is present the matching factor must be 1.0 or it multiplies
            if 'metallicRoughnessTexture' in mat:
                mat["pbrMetallicRoughness"]["metallicFactor"]=1.0
                mat["pbrMetallicRoughness"]["roughnessFactor"]=1.0
        materials.append(mat)
        base_i=len(accessors)-1-n_attr
        attrs={"POSITION":base_i,"NORMAL":base_i+1}
        if has_uv:
            attrs["TEXCOORD_0"]=base_i+2
            attrs["TANGENT"]=base_i+3
        prims.append({"attributes":attrs,"indices":len(accessors)-1,"material":mi})
    binary=b''.join(buffers)
    while len(binary)%4: binary+=b'\x00'
    gltf={"asset":{"version":"2.0","generator":"Afterlight meshkit"},"scene":0,
        "scenes":[{"nodes":[0]}],"nodes":[{"mesh":0,"name":path.split('/')[-1].replace('.glb','')}],
        "meshes":[{"primitives":prims}],"materials":materials,
        "buffers":[{"byteLength":len(binary)}],"bufferViews":views,"accessors":accessors}
    if images:
        gltf["images"]=images; gltf["textures"]=textures; gltf["samplers"]=samplers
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
