# Tools

Run canonical tools from the repository root. The publish copy uses repository-relative paths; the pristine scripts with the original absolute paths are preserved in `docs/original-uploads/`.

## Asset generation

```sh
python3 tools/make_textures.py
python3 tools/make_flake.py
python3 tools/make_car_materials.py
python3 tools/make_car.py
python3 tools/make_traffic.py
python3 tools/make_world_meshes.py
python3 tools/synthesize.py
```

## Validation and previews

```sh
python3 tools/validate_glb.py assets/*.glb assets/traffic/*.glb assets/world/*.glb
python3 tools/uv_check.py assets/*.glb assets/traffic/*.glb assets/world/*.glb
python3 tools/verify_fixes.py
python3 tools/preview_glb.py
python3 tools/render_hero.py
```

`tools/build.sh` expects the missing Luau bake/inject files described in `../MISSING_FILES.md`. Lune and Rojo must be installed and available on `PATH`.

Scripts in `../docs/legacy-tools/` are optional legacy converters and are not part of the canonical Roblox build.
