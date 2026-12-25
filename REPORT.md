# Afterlight Expressway — fix and verification report

**Date:** 2026-12-25  
**Working copy:** `/home/user/afterlight/`  
**Scope:** offline Python asset/toolchain repair and numeric verification. This is **not** a completed Roblox engine playtest or a claim that all seven phases of the master build prompt are finished.

## Bottom line

I applied the asset-side fixes that could be made from the uploaded material, regenerated the meshes, and ran the available checks. The final offline audit is green:

- **18/18 GLBs** have valid containers and accessor bounds.
- **0 validator errors**, non-finite buffers, degenerate triangles, or inward winding/normal mismatches.
- **64/64 welded closed components** have positive signed volume.
- All primitives have finite UVs and valid tangent frames.
- The targeted tyre, glass, arch-liner, traffic-material, arch-clearance, ground-contact, and stance checks pass.
- The four car preview views, three hero/card renders, and a **780-frame** offline flythrough rendered successfully.

The two material blockers remain: **the actual Luau game source is absent**, and **your separate “11 things” list could not be recovered**. I also could not visually approve the car because I cannot inspect rendered images with my own eyes; the images are ready for you to review.

## What was fixed and applied

### 1. Mesh data and orientation

Applied in `tools/meshkit.py`, `tools/make_car.py`, `tools/make_traffic.py`, and `tools/make_world_meshes.py`:

- Corrected inward winding in surfaces of revolution, glass/roof/side panels, boxes, and world meshes.
- Corrected the `revolve(axis='y')` handedness.
- Rebuilt hard-edged boxes with four vertices per face (24 vertices per box), so adjacent faces do not share an incorrect normal.
- Fixed the box triangle emission and removed unreferenced zero-normal vertices during GLB export.
- Preserved separate traffic materials: `Paint`, `Glass`, `Lamp`, `Tail`, `Tyre`, and `Rim` instead of collapsing them into body-coloured/default materials.
- Corrected the mirrored coupé wheel-arch liners. Both sides now face toward the wheel opening; the final test reports **100% inward/axle-facing on all four liners**.
- Rebuilt the jersey barrier with independent hard-edge side/cap normals, and made the nose/tail loft profiles monotone when the roof collapses onto the beltline. This removed the remaining twisted rear-loft triangles.
- Corrected traffic arch centres to match both front and rear wheel stations. A generator assertion now rejects a mismatch between `arch` and `wheels`.
- Corrected traffic wheel vertical placement: wheels are merged at the body axle height before the common lift. All four traffic GLBs now have their lowest tyre point at **y = 0.0000**, rather than floating above the road.
- Kept traffic tyres approximately flush with the body flanks; the measured flank-minus-tyre delta is **-0.027 studs** for all four vehicles.

### 2. UVs, tangents, and materials

- Added physical-scale UV generation for lofts, boxes, panels, and surfaces of revolution.
- Added tangent generation with Gram–Schmidt orthogonalisation and handedness.
- Added and calibrated generated car material maps:
  - `car_paint_roughness.png`
  - `car_paint_metalness.png`
  - `rubber_normal.png`
  - `carbon_weave_normal.png`
  - `leather_normal.png`
- Embedded the car/traffic normal and packed metallic-roughness maps into the GLBs. Identical images are deduplicated and embedded images are capped at 512² to control size.
- World meshes retain physical-scale UVs. Their world textures still need Roblox `SurfaceAppearance`/asset-ID wiring; they are not claimed as completed Luau materials.

### 3. GLB format repair found in the final audit

Embedding PNGs initially left some subsequent vertex buffers on unaligned byte offsets. `meshkit.write_glb()` now pads buffer chunks so every buffer view starts on a four-byte boundary, while keeping each view’s actual `byteLength` unchanged. `validate_glb.py` now checks both buffer-view and accessor alignment, finite buffers, UVs, and tangent frames.

### 4. Preview and tooling repairs

- `preview_glb.py`: removed the nonexistent `coupe_roof.glb` load, removed the incorrect 90° wheel rotation, fixed asset/font paths, and added a cockpit view.
- `render_hero.py`: `VIEW` now appears in the output filename, so hero/thumb/icon no longer overwrite one another.
- Rewrote the working build script to use `__file__`-relative paths rather than the unavailable `/downloads` layout.
- Corrected the traffic stance audit to inspect the `Tyre` primitive rather than accidentally measuring `Glass`.
- Replaced misleading bounding-box/radial heuristics in the verifier with welded closed-component and targeted open-surface tests.

## Verification actually run

| Check | Final result |
| --- | --- |
| `python3 tools/validate_glb.py assets/*.glb assets/traffic/*.glb assets/world/*.glb` | **18 files, 18 valid containers, 0 errors** |
| `python3 tools/uv_check.py assets/*.glb assets/traffic/*.glb assets/world/*.glb` | **clean** |
| `python3 tools/uv_check.py --tile 3.0 --ring Paint assets/coupe_body.glb assets/traffic/*.glb` | **clean; ring-scale error 0.0010–0.0020%** |
| `python3 tools/verify_fixes.py` | **ALL CHECKS PASS** |
| Closed-component audit | **64/64 positive signed volume** |
| Tangent/alignment/finite-buffer checks in `validate_glb.py` | **0 errors** |
| `python3 tools/preview_glb.py` | Four views rendered |
| `python3 tools/render_hero.py` with `VIEW=hero`, `thumb`, and `icon` | Three distinct renders rendered |
| `python3 tools/render_flythrough.py` | **780 frames rendered** |

These are offline checks, not Roblox engine tests. In particular, they do not prove handling, replication, audio upload IDs, HUD behaviour, touch latency, frame rate on a device, or the visual quality of the car.

## Phase 1 pass-test images for your eyes

- `/home/user/car-pass-test.jpg` — contact sheet with rear three-quarter, front three-quarter, side, and cockpit views.
- `/home/user/afterlight/car-view-1.jpg` through `car-view-4.jpg` — individual 960×600 views.
- `/home/user/afterlight-look-after-hero.jpg`
- `/home/user/afterlight-look-after-thumb.jpg`
- `/home/user/afterlight-look-after-icon.jpg`

Please approve or reject the Phase 1 look before treating Phase 1 as complete. The master prompt’s screenshot gate requires your visual judgment; I have not claimed that gate passed.

## About your “11 things”

I searched the uploaded Markdown files and the available conversation context. There is **no separate 11-item instruction list** on disk or in the material available to me.

For this pass I interpreted “the 11 things I gave u” as the **11 pre-existing generated texture PNGs**: the ten files from `make_textures.py` plus `car_flake_normal.png` from `make_flake.py`. The five additional car maps listed above bring the texture directory to **16 PNGs**.

**This is an assumption, not a confirmed interpretation.** If your eleven items were eleven code, gameplay, or design changes instead, send those eleven items and I will apply them separately.

## What remains blocked or unfinished

1. **Luau source and engine tests are missing.** `/home/user/afterlight/src/` and `/home/user/afterlight/tests/` are empty, and no `.luau` files are present in the workspace. Therefore I could not apply or verify the handling, rig, camera, HUD, networking, audio-ID, retention, or test changes. `tools/build.sh` cannot complete without the real `bake_world.luau` and `inject_world.luau`.
2. **The selected mountain-road direction is not implemented here.** The saved decision was Option B, a mountain touring road. The current Python render/world tools still contain the original expressway maths (including the 184-slab route, tunnel, and skyline). I have not represented that as a completed Phase 4 rebuild; it needs the real road/source files and a separate world rebuild.
3. **Phases 2–7 cannot be claimed complete.** Handling, speed/weight/sound integration, first-five-minutes playtest, retention systems, measurement, and engine polish require the missing Luau source and a Roblox playtest.
4. **Visual approval is still required.** The numeric render checks do not establish that the silhouette, materials, cockpit, or road look good.
5. **Licensed-source status is unresolved.** No licensed source GLBs were uploaded. `assets/licensed/*.glb` currently contains temporary copies of generated meshes solely so the offline hero preview can run; they are **not real licensed conversions and must not be shipped or mistaken for third-party assets**. The original/no-third-party-content claim cannot be verified for the missing game source and missing uploaded assets.

## How to continue

Please provide the real source as a ZIP, or rename `.luau` files to `.txt` if the uploader rejects them:

- `src/**/*.luau`
- `tests/**/*.luau`
- `tools/bake_world.luau` and `tools/inject_world.luau`
- the built `.rbxl`, if available
- the eleven items, if they were not the texture interpretation above

Then the next safe steps are: inspect the real Luau before editing it, run the engine tests inside Roblox/Lune where supported, check current Roblox API documentation before adding properties or asset IDs, and playtest one phase at a time. I will not invent replacement game source or claim unrun code works.

## Useful offline commands

```bash
cd /home/user/afterlight

python3 tools/make_textures.py
python3 tools/make_flake.py
python3 tools/make_car_materials.py
python3 tools/make_car.py
python3 tools/make_traffic.py
python3 tools/make_world_meshes.py

python3 tools/validate_glb.py assets/*.glb assets/traffic/*.glb assets/world/*.glb
python3 tools/uv_check.py assets/*.glb assets/traffic/*.glb assets/world/*.glb
python3 tools/uv_check.py --tile 3.0 --ring Paint assets/coupe_body.glb assets/traffic/*.glb
python3 tools/verify_fixes.py

python3 tools/preview_glb.py
python3 tools/render_hero.py
VIEW=thumb python3 tools/render_hero.py
VIEW=icon python3 tools/render_hero.py
```

The earlier inspection documents (`INSPECTION.md`, `REVIEW.md`, and `FIXES.md`) are historical review notes. This report is the final status for the work described above.
