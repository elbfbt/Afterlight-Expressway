# External dependencies and verification limits

The Luau client, server, shared modules, tests, and bake/inject tools are present in this repository.

The supplied source document did not include the original binary `baked/world.rbxm`, `baked/lighting.rbxm`, or WAV payloads. No substitute binary files were added. The build regenerates the two RBXM files from the included Luau source; existing WAV files are unchanged.

The Lune tests do not replace a Roblox engine session. Uploaded asset IDs, audio resolution, replication, physics feel, touch latency, device performance, and visual approval still require Roblox-side verification.
