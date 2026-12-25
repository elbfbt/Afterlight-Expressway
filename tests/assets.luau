-- Asserts the uploaded asset table is complete and matches what the publisher reported.
-- A wrong or missing id fails here instead of showing up as a hole in the road.
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local r = require('@lune/roblox')
local place = r.deserializePlace(fs.readFile('afterlight.rbxl'))
local node = place:GetService('ReplicatedStorage').Afterlight.Assets
local Assets = luau.load(node.Source, { debugName = 'Assets' })()

local EXPECTED_IMAGES = {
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

local EXPECTED_MODELS = {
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

local EXPECTED_CARS = {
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

local failures = {}
local function check(label, actual, expected)
	if actual ~= expected then
		table.insert(failures, string.format('%s: expected %s, got %s', label, tostring(expected), tostring(actual)))
	end
end

local imageCount, modelCount, carCount = 0, 0, 0
for name, id in pairs(Assets.Images) do
	imageCount += 1
	check('image ' .. name, id, EXPECTED_IMAGES[name])
end
for name, id in pairs(Assets.Models) do
	modelCount += 1
	check('model ' .. name, id, EXPECTED_MODELS[name])
end

for name, id in pairs(Assets.Cars) do
	carCount += 1
	check('car ' .. name, id, EXPECTED_CARS[name])
end

-- 9 usable surface images; the concrete albedo that fails to load is in Assets.Unverified.
check('image count', imageCount, 9)
check('model count', modelCount, 13)
check('car count', carCount, 9)
check('total', imageCount + modelCount + carCount, 31)

local seen = {}
local function scan(kind, tbl)
	for name, id in pairs(tbl) do
		if type(id) ~= 'number' or id <= 0 or id % 1 ~= 0 then
			table.insert(failures, string.format('%s %s is not a positive integer id', kind, name))
		end
		if seen[id] then
			table.insert(failures, string.format('id %d reused by %s and %s %s', id, seen[id], kind, name))
		end
		seen[id] = kind .. ' ' .. name
	end
end
scan('image', Assets.Images)
-- The concrete albedo was reported as not resolving on the server (v9 log), so it is
-- parked in Assets.Unverified and no surface references it. Recorded, not used.
assert(Assets.Unverified and Assets.Unverified.ConcreteAlbedo == 136063315842287,
	'the concrete albedo that failed to load should stay recorded as unverified')
assert(Assets.Images.ConcreteAlbedo == nil, 'the unverified albedo must not be referenced by a surface')
scan('model', Assets.Models)
scan('car', Assets.Cars)

check('image url', Assets.image(12345), 'rbxassetid://12345')

if #failures > 0 then
	for _, f in ipairs(failures) do
		print('FAIL ' .. f)
	end
	error(string.format('%d asset table failures', #failures))
end
print('assets: 31 ids verified, 1 recorded as unverified (concrete albedo)')
