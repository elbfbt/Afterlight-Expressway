# What a better look needs, and who can upload it

Checked against Roblox's own docs on 18 Dec 2026: <https://create.roblox.com/docs/cloud/guides/usage-assets> and the announcement at <https://devforum.roblox.com/t/open-cloud-upload-support-for-more-asset-types/4022082>.

## Three tiers, by what they cost

**No upload at all - pure code, I can do it offline today.**
Lighting values, `Sky`, `Atmosphere`, `Bloom`, `ColorCorrection`, `SunRays`, `DepthOfField`, part materials, `PointLight`/`SpotLight` placement, camera work, HUD art built from frames and labels, VFX (`ParticleEmitter`, `Beam`, `Trail`), emissive materials, part-based body shaping with wedges, cylinders and rotated panels. This is where most of the gap to a polished look sits, and none of it needs an account.

**Uploaded images - needed for anything that reads as a real surface.**
Asphalt, lane markings, glass, window grids, paint, signage. Per the docs, images upload through the Assets API (`assetType: Image`, png/jpeg/bmp/tga, under 8000x8000) and are then referenced as `rbxassetid://` in `Texture`, `Decal` or `SurfaceAppearance`. Not updatable once uploaded, so each revision is a new ID.

**Uploaded models - only if the car or scenery must be a real mesh.**
Per the docs, `assetType: Model` accepts .fbx/.glb/.gltf/.rbxm and imports as a package containing `MeshPart`s. Mesh assets themselves (`assetType: Mesh`) only accept content downloaded from the asset delivery API, so a mesh is not uploaded directly - it arrives inside a Model. 20 MB per upload.

## The dependency this creates

Every upload is made by the account that owns the experience, so whoever holds that session has to do it: images for surfaces, models if the car becomes a mesh. Audio already works this way, which is why the seven WAVs went out separately.

## Practical recommendation for the rework

Start with the free tier: lighting, post FX, materials, camera, HUD, VFX and part-based body shaping. It changes the read of the frame more than swapping one box for one mesh, and it can be reviewed offline as renders before anything is uploaded.

Then request a small image set (asphalt, markings, glass, window grid, paint) - five or six uploads, not fifty. A custom car mesh is the last step, and only if the free tier still is not close enough.
