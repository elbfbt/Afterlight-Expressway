# Afterlight Expressway

An original Roblox highway-traffic racer project, arranged here from the files that were available for review.

> **Publication status:** this is a GitHub-ready arrangement of the available project files, **not a complete playable Roblox place yet**. The upload did not include the Luau game source, tests, Luau bake/inject tools, a built `.rbxl`, or final Roblox asset IDs. See [MISSING_FILES.md](MISSING_FILES.md) before building or publishing.

## Roblox / Rojo layout

`default.project.json` is the authoritative Rojo mapping:

| Repository folder | Roblox location |
| --- | --- |
| `src/shared/` | `ReplicatedStorage.Afterlight` |
| `src/server/` | `ServerScriptService.Afterlight` |
| `src/client/` | `StarterPlayer.StarterPlayerScripts.Afterlight` |

The folders currently contain placeholders because the actual `.luau` files were not uploaded. Do not treat the empty folders as implemented gameplay.

## What is included

- `default.project.json` — Rojo project configuration.
- `tools/` — Python asset generators, offline validators, and preview/render tools.
- `assets/` — generated GLB/OBJ meshes and generated PNG textures.
- `audio/` — seven generated WAV sources. Roblox `SoundId` upload IDs still need to be supplied.
- `baked/` — placeholder for generated world bake output; no bake output was uploaded.
- `docs/original-uploads/` — pristine uploaded documentation and tools for provenance, unchanged.
- `docs/review/` — inspection, review, and fix notes.
- `docs/previews/` — final offline car pass-test and hero renders.
- `docs/legacy-tools/` — optional legacy licensed-conversion scripts, separated from the Roblox build path.
- `REPORT.md` — final offline fix and verification report.

`assets/preview_standins/` contains **generated preview fixtures only**. They are copies of original generated meshes used by `tools/render_hero.py`; they are not licensed models and are not required by the Roblox place. Remove them before a release if preview-only duplicates are unwanted.

## Build after restoring the missing source

Install Lune and Rojo and put both on `PATH`, then restore the files listed in `MISSING_FILES.md`:

```sh
sh tools/build.sh
```

The script runs `bake_world.luau`, builds with Rojo, and runs `inject_world.luau`. It cannot complete in this repository until those Luau files are restored.

## Offline asset regeneration

Run these commands from the repository root:

```sh
python3 tools/make_textures.py
python3 tools/make_flake.py
python3 tools/make_car_materials.py
python3 tools/make_car.py
python3 tools/make_traffic.py
python3 tools/make_world_meshes.py
```

Python dependencies include NumPy, Pillow, SciPy, and ModernGL with an EGL backend for the renderers.

## Offline verification

```sh
python3 tools/validate_glb.py assets/*.glb assets/traffic/*.glb assets/world/*.glb
python3 tools/uv_check.py assets/*.glb assets/traffic/*.glb assets/world/*.glb
python3 tools/uv_check.py --tile 3.0 --ring Paint assets/coupe_body.glb assets/traffic/*.glb
python3 tools/verify_fixes.py
```

The final report records the exact results. These are offline checks, not a Roblox engine playtest.

## Originality and licensing

The generated meshes, textures, and audio in the canonical project are procedural/original outputs. No licensed source GLBs were uploaded. The optional scripts under `docs/legacy-tools/` require unavailable third-party source files and are not part of the canonical generated-asset pipeline. Review all files and choose an appropriate license before making a public release.
