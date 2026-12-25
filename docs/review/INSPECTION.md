# Afterlight Expressway — inspection (Phase 0)

Response to the master build prompt, section 5. Roles taken in turn: art director, vehicle artist,
physics engineer, camera/audio, world, interface, retention, hostile tester.

## 0. Read this first: what I could and could not inspect

The prompt says to read the place — hierarchy, scripts, car rig, lighting, UI. **I could not.**
Everything you have sent is the offline art/audio toolchain plus docs. Still missing:

- `src/**/*.luau` (all server, client and shared modules — the entire game)
- `tests/**` (all ten test scripts)
- `tools/bake_world.luau`, `tools/inject_world.luau`, `tools/apply-audio-ids.py`
- the licensed GLB sources (`01-sports-coupe-jdm-*.glb` etc.) and the built `.rbxl`
- the seven audio upload IDs and ten texture upload IDs

So: **handling, suspension, tyres, drivetrain, cameras, HUD, traffic AI, networking, retention and
the build are all unverified.** I am not going to guess at them. Everything below is either
executed and measured, or explicitly labelled as a doc claim I could not test.

I also cannot see images. I can render, but I cannot judge a silhouette. The Phase 1 pass test
("screenshots look like a car, not a toy") needs your eyes — section 6 tells you exactly what to
run and look at.

Nothing in `uploads/` was modified. My working copy is `/home/user/afterlight/` and my check
scripts are `validate_glb.py`, `geom_check.py`, `orient_check.py`, `preview_check.py`.

## 1. What exists (verified by running it)

**Audio** — `synthesize.py` makes 7 original WAVs, 24 kHz mono. Loops are exactly 3.000 s and
genuinely seamless (noise is an exact Fourier series over the window, so sample 0 meets sample N;
worst seam jump is 2.0x a normal sample step). No recordings, no third-party material. Matches
`README-2.md`.

**Textures** — `make_textures.py` makes all 10 files. Sizes match `texture-manifest.md` to the
kilobyte (asphalt albedo 1550 KB, concrete normal 675 KB, window grid 6.7 KB...). I stitched 2x2
repeats and measured the wrap discontinuity against the local step: every file tiles, ratios
0.86–1.72. The manifest's "tiles seamlessly in both axes" claim holds. `concrete_wall_normal` is
the only one above 1.2 — worth one glance at 1:1, not a blocker.

**Car meshes** — `make_car.py` builds a lofted coupé with real wheel arches, a greenhouse, glass,
lamps, tails, chrome, carbon, and an interior (dash, seats, steering wheel). 5 GLBs, split by
material. `preview_glb.py` and `render_car.py` are the studio previews.

**Traffic meshes** — `make_traffic.py` builds 4 lofted silhouettes (sedan, SUV, van, pickup) with
greenhouses, glass and lamps, plus wheels.

**World meshes** — `make_world_meshes.py` builds the road slab, noise wall (3 pieces), a real
jersey-barrier profile, a tunnel wall and 3 tower boxes. Each carries UVs in world studs / tile, so
a SurfaceAppearance tiles at the right physical scale with no extra scaling. Correct idea.

**Road maths** — `render_flythrough.py` uses R=510, S=2050, LEN=7304.4, SPACING=LEN/184=39.698.
That is exactly the "184 flat slabs" in `placeholder-inventory.md`. Renderer tiling constants
(asphalt 16, concrete 48x24, window 15x104) match the manifest. The Python and the docs agree.

**Container quality** — all 18 GLBs I generated: header length == file size, accessor bounds inside
the BIN chunk, indices inside the vertex counts, POSITION min/max exact, no NaN/Inf, no degenerate
triangles.

**Triangle budget** (brief Phase 1: each MeshPart under 20,000) — coupé body 11,208; glass 228;
lights 56; interior 136; wheel 1,304 (one mesh reused 4x); traffic 8,332–9,208. Comfortably
inside budget, with room to add detail.

**Place config** — `default.project.json` is a valid Rojo tree; `.server.luau` / `.client.luau`
map to Script / LocalScript as the README claims.

## 2. The five worst problems

**1. The 34 AI cars have no materials at all.** `make_traffic.build_vehicle` calls
`body.merge(glass)`, `body.merge(lamps)`, `body.merge(tails)` and `wheels.merge(wheel)` x4.
`Mesh.merge` copies vertices, normals and indices **but not the material**. Every traffic GLB comes
out with exactly two materials:

```
traffic_sedan.glb:  Paint [0.62,0.63,0.65]   Wheels [0.60,0.60,0.60]
```

152 glass triangles, 24 headlamp and 24 taillamp triangles are painted body colour; 2,592 wheel
triangles are flat mid-grey — the tyre (0.042) and rim (0.55) colours are discarded. So every AI car
has no glass, no lights and no visible rims. `preview_lineup.py` recolours by primitive name
(`if p['name'] == 'Glass'`), so the split was intended. `make_car.py` does it correctly. This is a
regression, and it is the single biggest visual gap in the game.

**2. Every wheel is lit from inside.** `revolve()` winds its quads inward and normals are derived
from the winding. Measured on `wheel.glb`: **0 of 300 tyre-tread triangles face outward.** Rim, disc,
caliper and the chrome exhaust tips use the same code path. The project's own flythrough shader does
not flip normals toward the eye, so rims render flat and dark there; `render_car` flips, which is why
the studio shot looks fine and the in-game look does not. Traffic tyres also sit 0.21–0.41 studs
inboard of the body flank, so the arches read empty.

**3. The coupé's glass is inside-out.** Tested against the body surface normal at the nearest point:
roof + windscreens 66 triangles, **100% oppose** the body (they face down); left flank 73 triangles,
**100% oppose**; right flank 66% agree. `roof_patch()` winds downward everywhere, and
`side_panel()` is correct for `side=+1` and inverted for `side=-1` because the left side is made by
negating x, which flips the winding. Result: the roof glass is lit from underneath and the left-side
glass reflects the road.

**4. The car has no material maps, so Phase 1's "each material reads differently" is not met yet.**
The coupé uses scalar `baseColorFactor` / metallic / roughness only. The one normal map the pipeline
makes (`car_flake_normal.png`) is not wired to the car, and there is no roughness or metalness map
for paint, glass, rubber, chrome, carbon or leather. The world meshes at least have UVs ready for a
SurfaceAppearance; the car does not have UVs at all. Right now paint, chrome and carbon differ only
by a number.

**5. The tools are not reproducible and two of them are broken as shipped.** Every script hardcodes
`/downloads/afterlight` (plus `/downloads/*.glb` and `/tmp/relay-tools`), and five hardcode
`/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf` (crashes here: `OSError: cannot open resource`).
`render_hero.py` loads `assets/licensed/coupe_{body,glass,wheels}.glb`, which nothing generates —
`export_licensed_traffic.py` only writes `sedan_*` and `muscle_*`. `preview_glb.py` loads a
`coupe_roof.glb` that `make_car.py` never writes, and rotates its wheels 90 degrees so the discs
face forward. `split_wheel()` is written but never called, so the licensed cars have no rims.
`VIEW=icon` overwrites the hero render because the filename ignores `VIEW`.

**Honourable mention (not a bug, a risk):** `README.md` says "no third-party models", but
`licensed_car.py` / `export_licensed_traffic.py` exist to convert downloaded GLBs. If the shipped car
is one of those, the claim is wrong and the licence must cover Roblox distribution. Settle that
deliberately — it is the kind of thing that kills a release later.

## 3. Keep / delete

**Keep unchanged:** `synthesize.py` (correct and honest), `make_textures.py` (correct, tiles, sizes
match the docs), `make_car.py`'s loft (the body is wound outward — signed volume +211.9, the only
part that is), `make_world_meshes.py`'s UV convention, `meshkit.write_glb` (produces valid glTF),
`default.project.json`, and the whole `placeholder-inventory.md` / `texture-manifest.md` /
`asset-pipeline.md` set — it is unusually honest and it made this inspection much faster.

**Fix, don't delete:** the traffic material split, `revolve()`, `roof_patch()`, `side_panel()`,
`box()`/`box_face()`/`uv_box()` winding, the `/downloads` and font paths, the `render_hero` /
`preview_glb` references.

**Delete or finish:** `split_wheel()` (dead), `make_traffic.stations(roof_flat=...)` (dead branch),
`render_flythrough.frame()`'s `up` return (points -y, used nowhere).

**Do not rebuild:** the road maths, the texture set, the audio, the lofted body. They are good work.

## 4. Assets I need from you

1. **`src/` and `tests/` and the two bake tools** — as a `.zip`, or with `.luau` renamed to `.txt`.
   Without these I cannot do Phases 2–7 at all.
2. **The built `.rbxl`.** It is XML; if script sources serialize as text I can read the whole place
   hierarchy and scripts from it even without Roblox. Cheaper than a zip if the uploader prefers.
3. **The licensed GLB files** (or a note that they are licensed and I should treat them as opaque).
   Needed to rerun `render_car`, `export_licensed_traffic` and `render_hero`.
4. **The uploaded asset IDs** — 7 audio and 10 textures — and the `AudioAssets.luau` table.
5. **A decision on the road** (see 6).

## 5. Plan for Phase 1 (one beautiful car)

The existing coupé is already 80% of the way there: one continuous lofted body with arches,
greenhouse, glass, lamps, tails, chrome, carbon, interior and a 4-part wheel with caliper. I would
**improve it, not replace it** (prompt rule: keep what works).

1. **Fix the data bugs** in `make_traffic.py` / `meshkit.py` / `make_car.py` (findings 1, 2, 3 and
   the winding item). Regenerate. Re-validate: outward winding everywhere, one material per part,
   no zero-length normals.
2. **Give the car real UVs and a SurfaceAppearance per material**, and generate the missing maps:
   paint (base + flake normal + roughness + metalness), glass, rubber (tread normal), chrome, carbon
   (weave normal), leather (interior). This is the step that makes materials *read* differently
   rather than just being different numbers. Budget is fine — the body is 11.2k of a 20k allowance.
3. **Wheel arch and stance pass**: push the wheels out ~0.2 studs, confirm the arch ring clearance.
4. **Rig it**: one wheel mesh reused 4x, spin + steer, body roll/pitch, brake and reverse lights,
   turning steering wheel, tyre smoke, skid marks, exhaust. Visual meshes massless and
   non-colliding, invisible hull for collision (this part is Luau — needs the source).
5. **Render the four pass-test views** (front 3/4, side, rear, cockpit) at 1:1 and you judge them.
   I will not claim they look right; I cannot see them.

I would do step 1 immediately — it is small, it is verified, and it unblocks every later phase.

**Gate:** I stop after Phase 1 for your approval, per the brief.

## 6. One taste decision before I start

The brief's default fantasy is *"street-legal sports cars on a mountain touring road with timed
sections"*. The game you have built is **a banked dusk expressway with a tunnel, a skyline and a
harbour** — and the road maths, textures, world meshes, audio and docs are all committed to it.

- **Option A — keep the expressway.** Zero rebuilding, all existing assets stay valid, and the
  dusk/tunnel/skyline identity is already articulated in the docs. Phase 4 becomes "make the existing
  route worth driving" rather than "build a new one".
- **Option B — mountain touring road.** Matches the brief literally, but invalidates the road maths,
  the 184-slab layout, the tunnel, the skyline and most of the texture/UV work. Effectively a new game.
- **Option C — expressway now, mountain route later** as the first "new route" in the retention loop.

My recommendation is **A**, with C as the long-term plan: the existing world has a clear identity and
the brief's own rule 5 says one excellent road beats a huge empty map. But this is exactly the kind
of call the brief says to ask about, so I am asking.

## 7. How to check my claims yourself

```
cd /home/user/afterlight/tools
python3 make_textures.py && python3 make_car.py && python3 make_traffic.py && python3 make_world_meshes.py
python3 validate_glb.py ../assets/*.glb ../assets/*/*.glb
python3 orient_check.py
```

`orient_check.py` prints the orientation table; `validate_glb.py` prints container/accessor health.
Both are plain numpy, no Roblox needed.
