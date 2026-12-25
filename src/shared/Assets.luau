--!strict
-- Uploaded asset ids. Images: use the Image id (not the Decal id) in texture properties.
local Assets = {}

Assets.Images = {
	AsphaltAlbedo = 109703386553525,
	AsphaltNormal = 92698778486297,
	AsphaltRoughness = 120717668510157,
	ConcreteNormal = 86457562452950,
	LanePaint = 85157024533375,
	SafetyStripe = 87988559007670,
	TyreTracks = 122929089439472,
	WindowGrid = 130218509902844,
	WindowGridEmissive = 122108292454758,
}

-- Uploaded ids that do not resolve on the server, kept for the record only. The v9
-- server log reported "could not load asset 136063315842287" for the concrete albedo,
-- so nothing references it any more: the concrete surfaces fall back to their own
-- colour and Concrete material, which reads the same at speed. Re-upload it, confirm it
-- loads, then move it back into Assets.Images.
Assets.Unverified = {
	ConcreteAlbedo = 136063315842287,
}

-- Models, uploaded 1:1 with no rescale. Each imports as a package containing MeshParts.
Assets.Models = {
	RoadSlab = 99460027414904,
	NoiseWallLower = 96796488848755,
	NoiseWallUpper = 93428680434178,
	NoiseWallCap = 92024721960936,
	JerseyBarrier = 103289459317498,
	TunnelWall = 96647590320985,
	TowerA = 74018780234315,
	TowerB = 80875230056619,
	TowerC = 129357396025388,
	TrafficSedan = 99053780728246,
	TrafficSuv = 102597193431510,
	TrafficVan = 97894688337697,
	TrafficPickup = 105418999095576,
}

-- Licensed cars, uploaded 1:1 with no rescale. Body, glass and wheels are separate so
-- the wheels can spin and steer and the glass keeps its own material.
Assets.Cars = {
	CoupeBody = 94222617916237,
	CoupeGlass = 132874530866034,
	CoupeWheels = 105509178627957,
	SedanBody = 123301795122182,
	SedanGlass = 72009996717096,
	SedanWheels = 91726632238832,
	MuscleBody = 137226831211112,
	MuscleGlass = 96223060540025,
	MuscleWheels = 82662035935883,
}

-- Garage order. Adding a car means adding its three ids above and its name here.
Assets.CarOrder = { 'Coupe', 'Sedan', 'Muscle' }

-- Per-car feel: top speed in km/h, acceleration scale, grip scale. The coupe is the
-- reference at 245 and 1.0. Nothing here is tuned to a decimal; the point is that
-- switching cars is obvious.
-- drag is solved by tools/solve_drag.luau so each car actually reaches its stated top
-- instead of falling short because of the shape of the torque curve.
Assets.Handling = {
	Coupe = { top = 245, accel = 1.00, grip = 1.00, drag = 1.0040 },
	Wedge = { top = 238, accel = 0.97, grip = 0.97, drag = 1.0565 },
	Muscle = { top = 232, accel = 0.95, grip = 0.87, drag = 1.1090 },
	Sedan = { top = 216, accel = 0.87, grip = 0.93, drag = 1.2206 },
	Wagon = { top = 203, accel = 0.81, grip = 0.87, drag = 1.3201 },
	Pickup = { top = 196, accel = 0.79, grip = 0.79, drag = 1.3966 },
	Hatchback = { top = 186, accel = 0.78, grip = 0.91, drag = 1.5511 },
	Minivan = { top = 178, accel = 0.74, grip = 0.81, drag = 1.6194 },
}
Assets.HandlingReference = 245

-- Drag multiplier that lands the car at its own top speed for a given power scale.
function Assets.profile(name: string): { top: number, accel: number, grip: number, drag: number }
	local h = (Assets.Handling :: any)[name] or Assets.Handling.Coupe
	return { top = h.top, accel = h.accel, grip = h.grip, drag = h.drag }
end

-- Body, glass and wheels ids for one car, or nil if the car is not wired yet.
function Assets.carParts(name: string): ({ number }?, { number }?, { number }?)
	local body = (Assets.Cars :: any)[name .. 'Body']
	local glass = (Assets.Cars :: any)[name .. 'Glass']
	local wheels = (Assets.Cars :: any)[name .. 'Wheels']
	if body and glass and wheels then
		return { body, glass, wheels }
	end
	return nil, nil, nil
end

-- Wheel centres in car-local studs, from the source file's node transforms.
Assets.CoupeWheelsLocal = {
	{ -2.908, -1.292, -4.696 },
	{ 2.884, -1.181, -4.624 },
	{ -2.906, -1.128, 4.585 },
	{ 2.887, -1.185, 4.568 },
}

-- Studs per texture repeat, matching the UVs baked into the world meshes.
Assets.Tile = {
	Asphalt = 16,
	ConcreteU = 48,
	ConcreteV = 24,
	WindowU = 15,
	WindowV = 104,
	LanePaint = 8,
	SafetyStripe = 1.5,
	TyreTracks = 13,
}

function Assets.carIds(): { [string]: number }
	return Assets.Cars
end

function Assets.image(id: number): string
	return 'rbxassetid://' .. id
end

function Assets.surfaceAppearance(parent: Instance, color: number?, normal: number?, rough: number?, emissive: number?): SurfaceAppearance
	local sa = Instance.new('SurfaceAppearance')
	sa.ColorMap = if color then Assets.image(color) else ''
	sa.NormalMap = if normal then Assets.image(normal) else ''
	sa.RoughnessMap = if rough then Assets.image(rough) else ''
	sa.EmissiveMap = if emissive then Assets.image(emissive) else ''
	sa.Parent = parent
	return sa
end

return Assets
