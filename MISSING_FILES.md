# Missing files and publication blockers

The following were not present in the uploaded subset. They are intentionally not invented or reconstructed in this repository.

## Required for a complete Roblox place

- `src/shared/**/*.luau`
- `src/server/**/*.luau`, including the server entry point
- `src/client/**/*.luau`, including the client entry point
- `tests/**/*.luau`
- `tools/bake_world.luau`
- `tools/inject_world.luau`
- `tools/apply-audio-ids.py` (if audio ID baking is to be automated)
- A built `Afterlight-Expressway.rbxl` / `afterlight.rbxl`, if available
- Final Roblox asset IDs for the seven audio files and the texture/material set
- The Luau `AudioAssets.luau`, `UploadedAssets.luau`, and related asset tables when restoring `src/`

## Optional legacy material

The original licensed GLB sources were not uploaded. They are only needed if someone wants to run the optional scripts in `docs/legacy-tools/`; they are not needed for the canonical generated meshes.

## Verification limits

Without the Luau source and a Roblox client, handling, physics feel, traffic replication, HUD behavior, audio upload IDs, touch latency, device frame rate, retention systems, and the complete build cannot be verified. The offline report in `REPORT.md` does not claim otherwise.
