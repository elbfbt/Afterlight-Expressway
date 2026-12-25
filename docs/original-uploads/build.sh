#!/bin/sh
# One build: bake the world, build the place with rojo, inject the world + lighting.
set -e
cd /downloads/afterlight
export PATH=/tmp/relay-tools:$PATH
lune run tools/bake_world.luau
rojo build -o afterlight.rbxl
lune run tools/inject_world.luau
cp afterlight.rbxl /downloads/Afterlight-Expressway.rbxl
echo "done: /downloads/Afterlight-Expressway.rbxl ($(wc -c < afterlight.rbxl) bytes)"
