--!strict
-- Volumetric-looking headlights, built the only way Roblox allows.
--
-- There is no volumetric light transport in this engine: no participating media,
-- no light shafts, no ray marching. What reads as volume on screen is a Beam with
-- a transparency gradient plus a real SpotLight for the actual illumination. The
-- Beam is fake geometry; the SpotLight is the part that lights the road.
--
-- The maths is separated into Headlights.config so it can be checked offline.
local Headlights = {}

export type Config = {
	range: number,
	angle: number,
	brightness: number,
	width0: number,
	width1: number,
	innerTransparency: number,
	outerTransparency: number,
}

-- Brighter and narrower as speed rises: a light that gets wider with speed reads
-- as fog, not as headlights. `night` is 0..1 so dusk can fade the beams in.
function Headlights.config(speed: number, night: number): Config
	local crisp = math.clamp(math.abs(speed) / 240, 0, 1)
	local lit = math.clamp(night, 0, 1)
	return {
		range = 78 + crisp * 22,
		angle = 62 - crisp * 10,
		brightness = (1.7 + crisp * .9) * lit,
		-- The near end of the beam is narrow and the far end wide, which is what
		-- makes it read as a cone instead of a rectangle.
		width0 = 1.6,
		width1 = 9 + crisp * 3.5,
		innerTransparency = 1 - .26 * lit,
		outerTransparency = 1 - .015 * lit,
	}
end

local function make(class: string, parent: Instance, props: {[string]: any}): Instance?
	local ok, instance = pcall(Instance.new, class)
	if not ok or not instance then return nil end
	for key, value in pairs(props) do
		pcall(function() (instance :: any)[key] = value end)
	end
	pcall(function() instance.Parent = parent end)
	return instance
end

-- Attach two beams and two spotlights to the chassis. Every step is pcall-guarded:
-- a client that cannot build the effect loses the glow, never the frame.
function Headlights.new(chassis: BasePart)
	local state = { beams = {}, lights = {}, config = Headlights.config(0, 1) }
	for _, side in ipairs({ -1, 1 }) do
		local near = make('Attachment', chassis, {
			Name = 'HeadlightNear' .. side,
			Position = Vector3.new(2.05 * side, .85, -7.3),
		})
		local far = make('Attachment', chassis, {
			Name = 'HeadlightFar' .. side,
			Position = Vector3.new(1.1 * side, .55, -72),
		})
		if near and far then
			local beam = make('Beam', chassis, {
				Name = 'HeadlightVolume' .. side,
				Attachment0 = near,
				Attachment1 = far,
				FaceCamera = true,
				LightEmission = .55,
				LightInfluence = .25,
				Color = ColorSequence.new(Color3.fromRGB(255, 236, 206)),
				Width0 = 1.6,
				Width1 = 9,
				Segments = 4,
			})
			if beam then table.insert(state.beams, beam) end
		end
		local light = make('SpotLight', chassis, {
			Name = 'HeadlightLamp' .. side,
			Range = 78,
			Angle = 62,
			Brightness = 1.7,
			Shadows = true,
			Face = Enum.NormalId.Front,
			Color = Color3.fromRGB(255, 238, 212),
		})
		if light then table.insert(state.lights, light) end
	end
	return state
end

-- Apply a config to an existing rig. Cheap enough to call every frame.
function Headlights.apply(state: any, config: Config)
	if not state then return end
	state.config = config
	for _, light in ipairs(state.lights or {}) do
		pcall(function()
			light.Range = config.range
			light.Angle = config.angle
			light.Brightness = config.brightness
		end)
	end
	for _, beam in ipairs(state.beams or {}) do
		pcall(function()
			beam.Width0 = config.width0
			beam.Width1 = config.width1
			beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, config.innerTransparency),
				NumberSequenceKeypoint.new(1, config.outerTransparency),
			})
		end)
	end
end

return Headlights
