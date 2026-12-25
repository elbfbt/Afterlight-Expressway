# Placeholder inventory

Every place the current build is deliberately provisional. Written from the source, not from memory of intent. Grouped by what a rework would touch.

## Look and art (the reason it reads as a grey box)

1. **Car body** - `src/shared/Models.luau` builds the coupe from 33 flat `Part` panels, axis-aligned boxes with no bevels, curvature, seams or shut lines. No MeshPart, no SurfaceAppearance, no textures anywhere in the project (verified: zero Texture/Decal/MeshPart instances).
2. **Wheels** - three `Part` cylinders per corner (tyre, rim, hub), 18 sides, no sidewall, spokes, brake disc or caliper.
3. **Glass** - opaque plastic slabs. No transparency, no interior, no seat, no driver, no mirrors that reflect.
4. **Paint** - 6 flat RGB colours on AI cars, one on the player. No metallic, no clearcoat, no dirt, no livery.
5. **Traffic variety** - three box archetypes (coupe, van, bus) differing only in dimensions.
6. **Road surface** - 184 flat slabs, colour only, no asphalt texture, no normal detail, no wet/reflection, no skid marks, no road wear in the lanes.
7. **Markings** - separate thin parts for dashes, shoulder lines and barrier reflectors. No texture atlas, no arrows, no exit lettering, no signs.
8. **Barriers and gantries** - plain concrete boxes; no guardrail profile, no bolts, no gantry lattice, no signage art (gantry text is a `SurfaceGui` label).
9. **Skyline** - 91 plain boxes with 1-3 neon strips as "windows". No window grids, no signage, no rooftop detail, no silhouettes at distance.
10. **Lighting** - `Lighting` property values plus one `Atmosphere`. No `Sky` object, no ColorCorrection, Bloom, SunRays or DepthOfField, so neon never glows and there is no post-processing at all.
11. **Lamps** - street lamp heads are neon parts with no light cast. Only the tunnel has `PointLight`s (one per 3 slabs).
12. **Tunnel** - box walls, roof, neon strips, point lights. No portals, no tiling, no interior detail.
13. **Ground** - a single flat blue plane at y=-25. No shoreline, no water motion, no reflections.
14. **VFX** - none. No tyre smoke, no exhaust, no contact sparks, no speed effects, no headlight beams.
15. **Player representation** - `CharacterAutoLoads = false`; the player is a camera attached to a car. No avatar, no driver figure.
16. **Materials** - default Roblox materials (Asphalt, Concrete, Metal, SmoothPlastic, Neon) with no custom material maps.

## Handling and physics

17. **Tyre model** - fixed grip circle (mu 1.11), linear lateral response clamped at the limit, 12% falloff past peak. No load sensitivity, temperature, wear, pressure, slip-ratio curve or combined-slip detail.
18. **Suspension** - one spring/damper per corner (`H.SPRING = 19.5`, `H.DAMP = 7.0`). No anti-roll bars, camber, toe, bump stops, unsprung mass or ackermann.
19. **Aero** - quadratic drag only. No downforce, no aero balance, no draft.
20. **Gearbox** - automatic only, 6 ratios, no manual shifting, clutch, launch control or rev limiter cut.
21. **Damage** - none. No deformation, no mechanical failure, no cost.
22. **Traffic contact** - a swept 2D box test in road coordinates; the reaction impulse is applied straight back along the car's own forward axis, not along the true contact normal. No spin-out, no scrape.
23. **Barriers** - ordinary Roblox collision on box parts. Hitting one is a hard stop with no scrape, sparks or damage.
24. **Road friction** - slab `PhysicalProperties` friction 0.14 and density 1.0, arbitrary values; only matters if the chassis grounds out.

## Traffic

25. **Behaviour** - three fixed lanes, speed following, braking, indicating and lane changes. No overtaking on pace difference beyond a lane shift, no merging traffic, no police or rivals, no per-driver personality beyond cruise speed.
26. **Density** - 34 cars per player, fixed. No slider, no time-of-day density, no trucks with trailers.
27. **Sharing** - traffic is seeded and simulated per player on the server, so no two players ever share a traffic field. This is a single-player-in-a-place model, not a world.
28. **Traffic rendering** - rigid models rebuilt per player; a car beyond 550 studs is not instantiated and beyond 790 is destroyed. Pop-in is deliberate.

## Camera and interface

29. **Cameras** - two modes (chase, hood), fixed offsets and FOV. No look-back, no orbit, no interior, no FOV or sensitivity setting.
30. **HUD** - `TextLabel`/`Frame`/`TextButton` only. No dial, needle, minimap, lap delta, speed-unit toggle, icons or art.
31. **Touch controls** - a fixed slide bar plus two pads, tested at four iPad sizes. No layout editor, no tilt steering, no dead-zone setting.
32. **Menus** - none. No title screen, pause, settings, tutorial or onboarding. Mode buttons sit on the HUD.

## Audio

33. **Sources** - seven synthesised WAVs, not recordings. Two engine loops crossfaded by rpm, no per-gear character, no exhaust pops, no turbo, no doppler for passing cars, no tunnel reverb.
34. **IDs** - all zero, so the shipped place is silent until the seven uploads are baked in.
35. **Ambience** - none beyond wind and tyre. No city bed, no rain, no distant traffic.

## Systems and meta

36. **Progress** - session best only, held as a player attribute. No DataStore, no saved times, no leaderboard, no unlocks, no currency.
37. **Modes** - free drive and one 7-checkpoint sprint on one layout. No variants, weather or time of day.
38. **Networking** - `UnreliableRemoteEvent` traffic packets, per-player sessions. No multiplayer race, ghosts or spectating.
39. **Performance** - `StreamingEnabled = false`; all ~3,750 world parts plus up to 34 traffic rigs load at once. Never profiled on a device.

## Test coverage

40. **No engine session.** Every check is offline: geometry probes, handling maths, traffic logic, HUD layout under a device mock, packaging. Frame time, physics feel, replication and touch latency are all unverified.
