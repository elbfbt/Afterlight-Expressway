--!strict
-- Loads the uploaded Models once, server side, and hands back MeshParts.
-- InsertService:LoadAsset only works for assets owned by the experience owner,
-- which these are (the publishing account uploaded them), and only on the server.
local InsertService = game:GetService('InsertService')
local Assets = require(game:GetService('ReplicatedStorage').Afterlight.Assets)

local Uploaded = {}
local cache: { [number]: Model } = {}
local surfaceFallbackWarnings: { [string]: boolean } = {}

local function warnIgnoredSurfaceMaps(part: BasePart, color: number?, normal: number?, rough: number?, emissive: number?)
	if not (normal or rough or emissive) then
		return
	end
	local key = tostring(color) .. ':' .. tostring(normal) .. ':' .. tostring(rough) .. ':' .. tostring(emissive)
	if surfaceFallbackWarnings[key] then
		return
	end
	surfaceFallbackWarnings[key] = true
	warn('Afterlight FALLBACK: surface ' .. part.Name .. ' keeps default normal/roughness/emissive maps; the runtime loader applies only albedo')
end

local function load(id: number): Model?
	if cache[id] then
		return cache[id]
	end
	local ok, model = pcall(function()
		return InsertService:LoadAsset(id)
	end)
	if not ok or not model then
		warn('Afterlight: could not load asset ' .. id)
		return nil
	end
	cache[id] = model
	return model
end

-- Returns a MeshPart sized and oriented like a plain part, or nil if the asset
-- is not available (the caller then keeps its box part as a fallback).
function Uploaded.mesh(id: number, size: Vector3, cframe: CFrame, name: string): MeshPart?
	local model = load(id)
	if not model then
		warn('Afterlight FALLBACK: mesh ' .. name .. ' asset ' .. id .. ' did not load; keeping the existing Part')
		return nil
	end
	local source: MeshPart? = nil
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA('MeshPart') then
			source = d
			break
		end
	end
	if not source then
		warn('Afterlight FALLBACK: mesh ' .. name .. ' asset ' .. id .. ' contains no MeshPart; keeping the existing Part')
		return nil
	end
	local part = source:Clone()
	part.Name = name
	part.Anchored = true
	part.CanCollide = true
	part.CastShadow = true
	part.Size = size
	part.CFrame = cframe
	return part
end

-- Roblox blocks a runtime script from writing SurfaceAppearance map properties (the
-- server log fills with "cannot write 'ColorMap' (lacking capability Plugin)"), so the
-- albedo goes on as a plain MeshPart texture instead, which is allowed, and only when
-- the image actually resolves. NormalMap, RoughnessMap and MetalnessMap are Plugin
-- Security and must be authored in Studio; Uploaded.model preserves any existing
-- SurfaceAppearance children instead of trying to write them at runtime. Anything
-- that fails leaves the part's own colour and material showing, which is the fallback:
-- an untextured surface still reads as concrete, never as a hole or a blank patch.
function Uploaded.surfaceAppearance(part: BasePart, color: number?, normal: number?, rough: number?, emissive: number?): nil
	warnIgnoredSurfaceMaps(part, color, normal, rough, emissive)
	if not color or not part:IsA('MeshPart') then
		return nil
	end
	if not load(color) then
		warn('Afterlight FALLBACK: surface image ' .. color .. ' did not resolve; the part keeps its colour')
		return nil
	end
	local applied, err = pcall(function()
		(part :: MeshPart).TextureID = Assets.image(color)
	end)
	if not applied then
		warn('Afterlight FALLBACK: texture ' .. color .. ' could not be applied to ' .. part.Name .. '; keeping its colour/material: ' .. tostring(err))
	end
	return nil
end

-- Clone the complete imported hierarchy, including every MeshPart and any
-- Studio-authored SurfaceAppearance children. Do not flatten this model: nested
-- transforms and appearance children must survive the template merge.
function Uploaded.model(id: number, name: string): Model?
	local source = load(id)
	if not source then
		warn('Afterlight FALLBACK: model ' .. name .. ' asset ' .. id .. ' did not load; the caller will use its fallback')
		return nil
	end
	local copy = source:Clone()
	copy.Name = name
	local meshParts = 0
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA('MeshPart') then
			meshParts += 1
		end
		if d:IsA('BasePart') then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CastShadow = true
		end
	end
	if meshParts == 0 then
		warn('Afterlight FALLBACK: model ' .. name .. ' asset ' .. id .. ' contains no MeshPart; the caller may use its fallback')
	end
	return copy
end

-- Swap a fallback part for the uploaded mesh. The fallback stays until the mesh is
-- loaded, sized, parented and has its appearance, so there is never a hole.
function Uploaded.swap(part: BasePart, id: number, configure: ((MeshPart) -> ())?): BasePart
	local mesh = Uploaded.mesh(id, part.Size, part.CFrame, part.Name)
	if not mesh then
		return part
	end
	mesh.Anchored = part.Anchored
	mesh.CanCollide = part.CanCollide
	mesh.CanQuery = part.CanQuery
	mesh.CanTouch = part.CanTouch
	mesh.CastShadow = part.CastShadow
	mesh.Transparency = part.Transparency
	-- Keep the baked look when no texture resolves: same colour, same material, so a
	-- failed asset leaves concrete looking like concrete instead of grey plastic.
	mesh.Color = part.Color
	mesh.Material = part.Material
	mesh.Reflectance = part.Reflectance
	mesh.CollisionGroup = part.CollisionGroup
	if configure then
		configure(mesh)
	end
	mesh.Parent = part.Parent
	part:Destroy()
	return mesh
end

-- Loads every uploaded asset once and reports what resolved, so a bad id shows up
-- in the log instead of as a missing wall in game.
function Uploaded.verifyAll(): (number, { string })
	local okCount, failures = 0, {}
	local seen: { [number]: boolean } = {}
	local function check(label: string, id: number, structural: boolean)
		if seen[id] then
			return
		end
		seen[id] = true
		if load(id) then
			okCount += 1
		elseif structural then
			table.insert(failures, label .. ' (' .. id .. ')')
		else
			-- A surface image that does not resolve costs a texture, not a wall: the part
			-- keeps its colour and material. Reported, never counted as a broken asset.
			warn('Afterlight FALLBACK: surface image ' .. label .. ' (' .. id .. ') did not resolve; the surface keeps its colour')
		end
	end
	for name, id in pairs(Assets.Images) do
		check('image ' .. name, id, false)
	end
	for name, id in pairs(Assets.Models) do
		check('model ' .. name, id, true)
	end
	for name, id in pairs(Assets.Cars) do
		check('car ' .. name, id, true)
	end
	return okCount, failures
end

return Uploaded
