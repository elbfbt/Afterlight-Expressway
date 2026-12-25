# Mesh data fixes — what changed and the proof

Scope of this pass: the mesh data bugs from `INSPECTION.md` findings 1, 2, 3 and the winding item,
plus two further bugs found while fixing them. Everything here was applied to the working copy in
`/home/user/afterlight/tools/`; `uploads/` is untouched. `baseline/` holds the pre-fix copies and
`diff -u baseline/<f> afterlight/tools/<f>` reproduces every change.

## Changes

**`meshkit.py`**
1. `revolve()` — quad order `[a,a+1,b+1,b]` → `[a,b,b+1,a+1]`. The old order wound every surface of
   revolution inward, and normals are derived from the winding, so tyres, rims, discs, calipers,
   exhaust tips and the steering wheel were all lit from inside.
2. `revolve(axis='y')` — the radial pair is now `(sin,cos)` instead of `(cos,sin)`. The `y` ring was
   parametrised with the opposite handedness to `x` and `z`, so the fix in (1) alone left the
   steering wheel inside-out. All three axes now turn the same way.
3. `box()` — **was emitting quads into a triangle index buffer.** Six 4-index faces = 24 indices,
   which `write_glb` wrote as 8 triangles. A box needs 12. Every `meshkit.box` part (coupé carbon,
   grille, lamps, tails, dash, seats, caliper) was geometrically mangled. Now 12 explicit triangles,
   wound outward to match the normals it already declared.
4. `write_glb()` — drops vertices no triangle references (they carried `(0,0,0)` normals: 786 in the
   coupé body, 358 in the sedan, 310 in the van) and compacts the accessors. `POSITION.min/max` are
   now computed from the referenced vertices only.

**`make_car.py`** — `roof_patch()` reversed (the roof and both windscreens faced down); `side_panel()`
reverses when `side < 0` (the left flank is the right one mirrored in x, which flips the winding).

**`make_traffic.py`** — the important one:
5. `build_vehicle` no longer merges glass/lamps/tails into the body. `Mesh.merge` copies vertices,
   normals and indices **but not the material**, so all 34 AI cars came out with body-coloured glass,
   no head/taillights and one default-grey wheel mesh. It now returns one mesh per material and
   `build()` emits `Paint, Glass, Lamp, Tail, Tyre, Rim`.
6. `wheel()` returns tyre and rim as separate meshes (previously both were merged into one
   `Mesh('Wheel')` and the tyre/rim colours were discarded).
7. `box_face()` triangles reversed (outward).
8. Traffic roof patch and side-glass winding, same as the coupé.

**`make_world_meshes.py`**
9. `uv_box()` — per-face winding check against the declared normal. The top and bottom faces were
   wound inward (the road's driving surface among them); the four sides were fine.
10. `profile_prism()` — orientation pass on the jersey barrier: sides outwards from the profile,
    caps along ±z. It was 50/50 mixed.

## Proof

Regenerated everything, then re-ran the checks. `validate_glb.py`: **18/18 containers valid**
(header length == file size, accessor bounds, index ranges, min/max exact, no NaN, no degenerate
triangles).

| Check | before | after |
| --- | --- | --- |
| tyre tread facing radially out | **0%** | **100%** |
| tyre diffuse, upper band / lower band | 0.044 / 0.474 (lit from below) | **0.472 / 0.046** (lit from above) |
| coupé glass agreeing with the body surface | roof 0%, left flank 0% | **100%** (roof, windscreens, both flanks) |
| traffic glass agreeing with the body surface | — | **98.7%** |
| world box faces outward | 66.7% | **100%** |
| `road_slab` signed volume | +907 (partial) | **+2721.17** = exact box volume 48 × 1.32 × 42.948 |
| traffic materials in the GLB | 2 (Paint, Wheels) | **6** (Paint, Glass, Lamp, Tail, Tyre, Rim) |
| `coupe_body/Carbon` triangles | 296 (15 boxes as 8 tris each) | **356** (15 boxes × 12 + 4 arch wells) |
| `Grille` / `Lamp` / `Tail` / `Dash` / `Seat` tris | 16 / 32 / 24 / 16 / 48 | **24 / 48 / 36 / 24 / 72** |
| parts with non-positive signed volume | Grille −3.64 | **0** (all 32 car/traffic parts positive) |
| zero-length normals | 786 / 358 / 310 | **0** |

`render_flythrough.py`, `render_hero.py` (hero + thumb) and `preview_textures.py` all still run on
the regenerated meshes.

Run it yourself:
```
cd /home/user/afterlight/tools
python3 make_textures.py && python3 make_car.py && python3 make_traffic.py && python3 make_world_meshes.py
python3 validate_glb.py ../assets/*.glb ../assets/*/*.glb
python3 verify_fixes.py
```

## Still open (not in this pass)

- **`render_hero.py` cannot run**: it loads `assets/licensed/coupe_{body,glass,wheels}.glb`, which
  nothing generates (`export_licensed_traffic.py` writes only `sedan_*` and `muscle_*`).
- **`split_wheel()` is dead code**, so the licensed cars have no rims and `render_car.py` paints the
  whole wheel as rubber.
- **`preview_glb.py`** loads a `coupe_roof.glb` that `make_car.py` never writes, and rotates its
  wheels 90° so the discs face forward.
- **Everything is hardcoded to `/downloads`** and to `/usr/share/fonts/.../NotoSans-Bold.ttf`.
- **`VIEW=icon`/`thumb` overwrite the hero** render (the output filename ignores `VIEW`).
- **Traffic wheels sit 0.21–0.41 studs inboard** of the body flank.
- **Doc drift**: README's "no third-party models" vs the downloaded licensed GLBs; "about 11 MB"
  vs ~7.2 MB reproducible; "eleven device sizes" vs "four iPad sizes"; the 11th texture
  (`car_flake_normal.png`) is in no document.
- **`licensed_car.py`** sets `doubleSided: false` where `meshkit` sets `true` — untested, because the
  source GLBs are not available.
- **The Luau source, the tests and the bake tools are still missing**, so Phases 2–7 of the brief
  remain unverified.
