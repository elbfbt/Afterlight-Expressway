#!/bin/sh
# One build: bake the world, build the place with rojo, inject the world + lighting.
# Paths are relative to this script so the tree can live anywhere.
set -e
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(dirname "$HERE")
cd "$ROOT"
# Lune and Rojo must be installed and available on PATH.

lune run tools/bake_world.luau
# Trace occlusion and bounce into the world colours before it is packed.
lune run tools/bake_ao.luau
rojo build -o afterlight.rbxl
lune run tools/inject_world.luau
cp afterlight.rbxl Afterlight-Expressway.rbxl
echo "done: $ROOT/Afterlight-Expressway.rbxl ($(wc -c < afterlight.rbxl) bytes)"
# Gate the artifact: a build that cannot be published should not look finished.
lune run tools/preflight.luau
