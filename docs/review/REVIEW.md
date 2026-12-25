# Afterlight Expressway — check of what you uploaded

Scope first, because it changes what this report is worth: the 19 files are the **art/audio toolchain and the docs**. The actual game — `src/**/*.luau`, `tests/**`, `tools/bake_world.luau`, `tools/inject_world.luau` — is not here, so **the game logic, physics, HUD, networking, tests and build are unverified**. Everything below is checked by running the code, not by reading it.

Working copy with my additions: `/home/user/afterlight/` (your scripts in `tools/`, generated output in `assets/`). My check scripts: `tools/validate_glb.py`, `tools/geom_check.py`, `tools/orient_check.py`, `tools/preview_check.py`.

## Bottom line

The pipeline is genuine and mostly sound: it runs, the GLB output is structurally valid, the audio loops are truly seamless, and the road maths agrees with the docs. There are **two high-impact visual bugs in the generated car meshes** (A and B below) that will be visible in-game on every one of the 34 AI cars, plus one broken reference that stops `render_hero.py` running at all (E). None of them are subtle; all three are one-line-class fixes.

## What I ran and it works

| Tool | Result |
| --- | --- |
| `synthesize.py` | 7 WAVs, 24 kHz mono 16-bit. Loops are 3.000 s and genuinely seamless — the noise is an exact Fourier series over the window, so sample 0 meets sample N. Seam jump is 0.2–2.0x the typical sample-to-sample step (Tyre worst). No click. |
| `make_flake.py` | 1024² tileable normal map, 1.27 MB. |
| `make_car.py` | 5 GLB + 5 OBJ, clean run. Body 11,208 tris. |
| `make_traffic.py` | 4 GLB, 8.3–9.2k tris each, clean run. |
| `validate_glb.py` (mine) | All 9 GLBs: `header total == file size`, accessor bounds inside the BIN chunk, index ranges inside the vertex counts, `POSITION.min/max` match the data, **no NaN/Inf**, **0 degenerate triangles**. |
| `render_flythrough.py` | 240 frames rendered end-to-end once textures exist. |
| `render_hero.py` | hero / icon / `BEFORE=1` all render once the licensed GLBs and textures exist. |

Cross-checks that came out right: `render_flythrough.LEN = 2*2050 + 2*pi*510 = 7304.4` and `SPACING = 7304.4/184` — exactly the "184 flat slabs" the inventory claims. The tiling constants in the renderer (asphalt 16, concrete 48x24, window 15x104) match `texture-manifest.md`. `default.project.json` is a valid Rojo tree and `.server.luau` / `.client.luau` map to Script / LocalScript as the README describes.

## Findings, worst first

### A. Traffic materials are destroyed by `merge()` — high, visible on all 34 AI cars

`make_traffic.build_vehicle` does `body.merge(glass); body.merge(lamps); body.merge(tails)` and `wheels.merge(wheel)` x4. `Mesh.merge` copies vertices, normals and indices **but not the material**. So the colour each part was built with is thrown away:

```
traffic_sedan.glb materials:
   Paint   baseColor [0.62, 0.63, 0.65]  metallic 0.45  rough 0.32   <- body colour
   Wheels  baseColor [0.60, 0.60, 0.60]  metallic 0.00  rough 0.50   <- Mesh default
```

Merged into Paint: 152 glass tris, 24 headlamp tris, 24 taillamp tris. Merged into Wheels: 4 x 648 tris of tyre (0.042) and rim (0.55).

Result: **every AI car has body-coloured glass, no visible headlights or taillights, and mid-grey wheels** — no black rubber, no silver rim, no orange caliper. `preview_lineup.py` recolours by primitive name (`if p['name'] == 'Glass'`, `'Lamp'`, `'Tail'`), so the split was intended; the merge is a regression. `make_car.py` does this correctly (one mesh per material).

Fix: keep one `Mesh` per material and merge only same-material parts — 4 tyres into one `Tyre`, 4 rims into one `Rim` — the way `make_car.py` already does.

### B. `revolve()` is inside-out — high, visible on every wheel

`revolve()` builds quads as `[a, a+1, b+1, b]`, which winds inward, and `mesh.add` derives normals from the winding. Measured on `wheel.glb`: **0% of the 300 tyre-tread triangles face outward**. Same code path builds the rim, the brake disc, the caliper and the chrome exhaust tips, so all of them are lit from inside.

`render_flythrough.py` and the traffic half of `render_hero.py` do not flip normals toward the eye (`d = max(0.0, dot(n, key))`), so rims render flat and dark. `render_car.py` does flip, which is why the studio shot looks fine and the flythrough does not.

Fix: reverse the quad order in `revolve()` (or reverse the profile list) so the winding — and therefore the normals — point out.

### C. Glass panels face the wrong way — medium

Measured against the body surface normal at the nearest point:

| Panel | triangles | agree with body | oppose |
| --- | --- | --- | --- |
| roof + windscreens | 66 | 0% | 100% |
| left flank | 73 | 0% | 100% |
| right flank | 73 | 66% | 34% (the near-perpendicular group) |

`roof_patch()` winds its quads downward, so the whole greenhouse — roof, windscreen, backlight — is lit from underneath. `side_panel()` is correct for `side = +1` and inverted for `side = -1`, because the left side is produced by negating `x`, which flips the winding. So the left glass reflects the road and the right glass reflects the sky.

Fix: reverse the quad order in `roof_patch()`; in `side_panel()` (and the equivalent code in `make_traffic.py`) reverse the order when `side < 0`.

### D. `box()` / `box_face()` wind inward — low-medium

`meshkit.box()` declares outward normals but winds the faces inward (75% of a box's triangles oppose their own stored normal). `make_traffic.box_face()` derives normals from the winding, so its headlamps, taillights and pickup bed get inward normals too.

Impact is smaller than it looks: Roblox lights from the stored normals, and `meshkit.write_glb` sets `doubleSided: true`, so most viewers show it correctly. It is still wrong data — any backface-culling viewer shows these parts inside-out.

Fix: reverse the face list in `box()` and `box_face()`.

### E. `render_hero.py` loads GLBs the pipeline never produces — high, it cannot run

```
render_hero.py:  assets/licensed/coupe_body.glb, coupe_glass.glb, coupe_wheels.glb
export_licensed_traffic.py JOBS:  sedan, muscle  only
```

Nothing generates a licensed `coupe`. Reproduced: `FileNotFoundError: .../assets/licensed/coupe_body.glb`. Fix: add a `('01-sports-coupe-jdm-797adddb.glb', 'coupe', <belt>, <paint>)` job, or point the hero at the generated `assets/coupe_body.glb`.

### F. `split_wheel()` is dead code — medium

`build_meshes()` returns `wheels_rim = []` unconditionally and never calls the `split_wheel()` it defines. So `render_car.py` paints the whole wheel with `TYRE` (the rim is rubber-black in the studio render) and `export_licensed_traffic.py` writes only the tyre group — **the licensed traffic cars have no rims at all**. Either call it or delete it and say the wheels are one material.

### G. Unreferenced vertices with zero-length normals — low

`coupe_body.glb` Paint: **786** unreferenced vertices; sedan **358**, van **310**. They are the points skipped by the wheel-arch cut, and their normals are `(0,0,0)`. They are never drawn and do **not** inflate the bounding box (measured 0.000 studs of difference), so framing is safe — but any tool that normalises a normal will turn them into NaN. Fix: drop unreferenced vertices in `write_glb`, or do not emit the points the arch cut skips.

### H. Nothing runs off your machine — medium

Every tool hardcodes `/downloads/afterlight` (plus `/downloads/*.glb` and `/tmp/relay-tools` in `build.sh`), and five scripts hardcode `/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf`. Verified here: the font path raises `OSError: cannot open resource`. `make_flake.py` is the only one that does it right (`Path(__file__).resolve().parent`). Fix: derive paths from `__file__`, and fall back through a couple of font paths.

### I. `render_hero.py` output collision — low

`VIEW` (hero / thumb / icon) does not reach the output filename, so all three write `afterlight-look-after.jpg`. Running the icon after the hero silently overwrites the hero — reproduced (the "hero" file on disk is 512x512, i.e. the icon). Fix: put `VIEW` in the filename.

### J. Traffic wheels sit inboard — low, aesthetic

Tyre outer face vs the widest body point: sedan 0.21, SUV 0.36, van 0.41, pickup 0.36 studs. The arches are cut for the wheel (arch radius 1.42–1.58 vs tyre 1.24, concentric at the axle — that part is right), so it is only a stance read. Worth a look in-engine; pushing out ~0.2 studs would fill the arches.

### K. Doc drift — low, but the docs are one of the stronger parts of this submission

- `README.md`: "no third-party models" vs `licensed_car.py` / `export_licensed_traffic.py`, which exist to convert downloaded GLBs (`01-sports-coupe-jdm-797adddb.glb`, `02-modern-sedan-aa89504f.glb`, `03-muscle-coupe-d52e7300.glb`). If the shipped car is one of those, the claim is wrong and the licence needs to cover Roblox distribution. Worth settling deliberately.
- `README.md`: "about 11 MB of binary" vs ~7.2 MB reproducible from the checked-in generators (5.08 MB textures + 2.1 MB GLB/OBJ).
- `README.md` says the `touch` test covers "eleven device sizes"; `placeholder-inventory.md` #31 says "tested at four iPad sizes".
- `texture-manifest.md` lists ten textures; `make_flake.py` writes an eleventh (`car_flake_normal.png`) that no document mentions.
- `placeholder-inventory.md` is excellent and I could not fault its internal consistency — but note it is a self-report, and #40 ("every check is offline... frame time, physics feel, replication and touch latency are all unverified") is the honest headline.

### L. Dead code, harmless

`make_traffic.stations(roof_flat=0.9)` contains `r = roof if roof_flat else roof`. `render_flythrough.frame()` returns an `up` vector that points `-y`; it is unused everywhere. `licensed_car.build_meshes` sets `n2 = None` and then recomputes normals, which is fine but reads as accidental.

## What I need to actually check the game

At minimum: `src/**/*.luau`, `tests/**`, `tools/bake_world.luau`, `tools/inject_world.luau`, `tools/make_textures.py`, `tools/apply-audio-ids.py`, `tools/preview_glb.py`. If the uploader rejects `.luau`, renaming to `.txt` (or putting them in a `.zip`) usually gets through; the Luau is plain text so nothing is lost.

Then I can verify the claims I could only take on trust here: boot order and its guards, the traffic packet format, the HUD layout numbers, `Look.luau`'s property allowlist, the build, and whether the tests actually pass.
