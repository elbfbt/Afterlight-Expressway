"""Box and slab meshes for the road, the noise wall, the barrier and the towers.

Each mesh carries UVs in world studs divided by the tile size, so the texture
repeats at the right physical scale once the mesh is imported at 1:1. Roblox
MeshParts keep their mesh UVs, so a SurfaceAppearance on one of these tiles
correctly without any extra scaling.
"""
import sys, json
sys.path.insert(0, './tools')
import numpy as np
from meshkit import Mesh, write_glb

OUT = './assets/world/'
TILE_ASPHALT = 16.0     # studs per repeat
TILE_CONCRETE = (48.0, 24.0)  # studs per repeat, along length / up the wall
TILE_WINDOW = (15.0, 104.0)

FACES = [
    # (normal, u-axis, v-axis)
    ((0, 1, 0), (1, 0, 0), (0, 0, 1)),    # top
    ((0, -1, 0), (1, 0, 0), (0, 0, -1)),  # bottom
    ((1, 0, 0), (0, 0, -1), (0, 1, 0)),   # +x
    ((-1, 0, 0), (0, 0, 1), (0, 1, 0)),   # -x
    ((0, 0, 1), (1, 0, 0), (0, 1, 0)),    # +z
    ((0, 0, -1), (-1, 0, 0), (0, 1, 0)),  # -z
]


def uv_box(mesh, center, size, tile, tile_y=None):
    """Box with UVs in world studs / tile, so the texture tiles at real scale."""
    cx, cy, cz = center
    sx, sy, sz = (s / 2 for s in size)
    tu = tile if isinstance(tile, (int, float)) else tile[0]
    tv = (tile_y if tile_y is not None else
          (tile[1] if not isinstance(tile, (int, float)) else tile))
    verts, normals, uvs, faces = [], [], [], []
    for nrm, uax, vax in FACES:
        base = len(verts)
        pts = []
        for du, dv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            p = [cx, cy, cz]
            for k in range(3):
                p[k] += nrm[k] * (sx, sy, sz)[k]
                p[k] += uax[k] * du * (sx, sy, sz)[k]
                p[k] += vax[k] * dv * (sx, sy, sz)[k]
            # world-space planar UV from the two axes of this face
            u = sum(p[k] * uax[k] for k in range(3)) / tu
            v = sum(p[k] * vax[k] for k in range(3)) / tv
            pts.append((tuple(p), u, v))
        # the corner order above is CCW in (u,v), which is only outward when
        # uax x vax == nrm; reverse it on the faces where it is not
        p0, p1, p2 = np.array(pts[0][0]), np.array(pts[1][0]), np.array(pts[2][0])
        if np.dot(np.cross(p1 - p0, p2 - p0), nrm) < 0:
            pts = [pts[0], pts[3], pts[2], pts[1]]
        for (p, u, v) in pts:
            verts.append(p); normals.append(nrm); uvs.append((u, v))
        faces.append([base, base + 1, base + 2])
        faces.append([base, base + 2, base + 3])
    mesh.add(verts, normals, faces, uvs=uvs)


def profile_prism(mesh, profile, length, tile_u, tile_v):
    """Extrude a 2D (x,y) profile along +z with hard-edged normals.

    Each side quad gets its own vertices and one outward normal. Sharing vertices
    between adjacent profile edges would average normals across the sharp jersey
    barrier corners; sharing cap vertices with side vertices would do the same at
    the end caps. The audit welds positions only for topology testing, while the
    exported mesh retains these hard-edge vertices.
    """
    n = len(profile)
    z0, z1 = -length / 2, length / 2
    sgn = 1.0 if sum(profile[i][0] * profile[(i + 1) % n][1]
                     - profile[(i + 1) % n][0] * profile[i][1]
                     for i in range(n)) > 0 else -1.0

    # Side quads. For a CCW profile, (dy, -dx) is the outward right-hand normal.
    for i in range(n):
        j = (i + 1) % n
        xi, yi = profile[i]
        xj, yj = profile[j]
        dx, dy = xj - xi, yj - yi
        normal = np.array([sgn * dy, -sgn * dx, 0.0], dtype=float)
        normal /= np.linalg.norm(normal)
        corners = [(xi, yi, z0), (xj, yj, z0), (xj, yj, z1), (xi, yi, z1)]
        if sgn < 0:
            corners = [corners[0], corners[3], corners[2], corners[1]]
        uvs = [(p[2] / tile_u, p[1] / tile_v) for p in corners]
        mesh.add(corners, [tuple(normal)] * 4, [[0, 1, 2], [0, 2, 3]], uvs=uvs)

    # End caps have independent vertices and a single flat normal per cap.
    for z, cap_sign in ((z0, -1.0), (z1, 1.0)):
        center = (sum(p[0] for p in profile) / n,
                  sum(p[1] for p in profile) / n, z)
        verts = [center] + [(x, y, z) for x, y in profile]
        normals = [(0.0, 0.0, cap_sign)] * len(verts)
        uvs = [(0.0, 0.0)] + [(x / tile_u, y / tile_v) for x, y in profile]
        faces = []
        for i in range(n):
            a, b = 1 + i, 1 + (i + 1) % n
            tri = [0, a, b]
            p0, p1, p2 = (np.array(verts[k]) for k in tri)
            if np.dot(np.cross(p1 - p0, p2 - p0), (0, 0, cap_sign)) < 0:
                tri = [0, b, a]
            faces.append(tri)
        mesh.add(verts, normals, faces, uvs=uvs)


SPACING = 7304.4 / 184  # Road.LENGTH / segments, straight from the build

def build():
    groups = {}
    stone = (0.30, 0.31, 0.32)

    road = Mesh('Asphalt', stone, metallic=0.0, roughness=0.85)
    uv_box(road, (0, 0, 0), (48.0, 1.32, SPACING + 3.25), TILE_ASPHALT)
    groups['road_slab.glb'] = [road]

    wall_low = Mesh('ConcreteLower', (0.55, 0.55, 0.54), metallic=0.0, roughness=0.9)
    uv_box(wall_low, (0, 0, 0), (1.5, 7.4, SPACING + 3.3), TILE_CONCRETE)
    groups['noise_wall_lower.glb'] = [wall_low]

    wall_up = Mesh('ConcreteUpper', (0.55, 0.55, 0.54), metallic=0.0, roughness=0.9)
    uv_box(wall_up, (0, 0, 0), (1.1, 9.6, SPACING + 3.3), TILE_CONCRETE)
    groups['noise_wall_upper.glb'] = [wall_up]

    wall_cap = Mesh('ConcreteCap', (0.44, 0.44, 0.43), metallic=0.0, roughness=0.92)
    uv_box(wall_cap, (0, 0, 0), (1.7, 0.55, SPACING + 3.3), TILE_CONCRETE)
    groups['noise_wall_cap.glb'] = [wall_cap]

    # jersey barrier: the real profile - wide flared base, waist, narrow head
    barrier = Mesh('Barrier', (0.52, 0.52, 0.51), metallic=0.0, roughness=0.9)
    prof = [(-0.95, 0.0), (0.95, 0.0), (0.95, 0.32), (0.42, 1.17),
            (0.30, 2.47), (0.30, 2.64), (-0.30, 2.64), (-0.30, 2.47),
            (-0.42, 1.17), (-0.95, 0.32)]   # origin at the base, 2.64 tall
    profile_prism(barrier, prof, SPACING + 3.3, TILE_CONCRETE[0], TILE_CONCRETE[1])
    groups['jersey_barrier.glb'] = [barrier]

    tunnel = Mesh('TunnelWall', (0.30, 0.32, 0.35), metallic=0.0, roughness=0.92)
    uv_box(tunnel, (0, 0, 0), (0.94, 15.0, SPACING + 3.45), TILE_CONCRETE)
    groups['tunnel_wall.glb'] = [tunnel]

    for name, size in (('tower_a.glb', (24.0, 78.0, 34.0)),
                       ('tower_b.glb', (46.0, 130.0, 52.0)),
                       ('tower_c.glb', (66.0, 44.0, 60.0))):
        tw = Mesh('Tower', (0.11, 0.13, 0.17), metallic=0.0, roughness=0.75)
        uv_box(tw, (0, 0, 0), size, TILE_WINDOW, TILE_WINDOW[1])
        groups[name] = [tw]
    return groups


if __name__ == '__main__':
    import os
    os.makedirs(OUT, exist_ok=True)
    report = []
    for name, meshes in build().items():
        path = OUT + name
        size = write_glb(path, meshes)
        m = meshes[0]
        u = np.array(m.uv)
        report.append({'file': name, 'tris': sum(x.tris() for x in meshes),
                       'bytes': size, 'uv_u': [round(float(u[:, 0].min()), 2), round(float(u[:, 0].max()), 2)],
                       'uv_v': [round(float(u[:, 1].min()), 2), round(float(u[:, 1].max()), 2)]})
    print(json.dumps(report, indent=1))
