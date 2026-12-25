-- Per-car feel: every garage entry must actually reach its stated top speed, and the
-- order has to match what the cars look like. Fails the build if a number drifts.
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local r = require('@lune/roblox')

local place = r.deserializePlace(fs.readFile('afterlight.rbxl'))
local node = place:GetService('ReplicatedStorage').Afterlight.Assets
local Assets = luau.load(node.Source, { debugName = 'Assets' })()

local Tuning = luau.load(fs.readFile('src/shared/Tuning.luau'), { debugName = 'Tuning' })()
local H = luau.load(fs.readFile('src/shared/Handling.luau'), {
	debugName = 'Handling',
	environment = {
		script = { Parent = { Tuning = Tuning } },
		require = function(module)
			assert(module == Tuning)
			return Tuning
		end,
	},
})()

local function terminal(prof)
	local v = 0
	local dt = 1 / 120
	for _ = 1, 120 * 120 do
		local rpm = math.clamp(v / H.WHEEL_RADIUS * 3.2 * H.RATIOS[#H.RATIOS] * 60 / (2 * math.pi) + 170, H.IDLE, H.REDLINE)
		local power = H.LAUNCH * prof.accel * H.torque(rpm) * (0.82 + 0.14 * H.RATIOS[#H.RATIOS])
		local drag = H.AIR_DRAG * prof.drag * v * v
		v = math.max(0, v + (power - drag) * dt)
	end
	return v * 1.008 -- km/h
end

local failures = {}
local seen = {}
for _, name in ipairs(Assets.CarOrder) do
	seen[name] = true
end
-- the five bodies that are wired as soon as their ids land
for _, name in ipairs({ 'Wedge', 'Wagon', 'Pickup', 'Hatchback', 'Minivan' }) do
	seen[name] = true
end

local measured = {}
for name in pairs(seen) do
	local prof = Assets.profile(name)
	local top = terminal(prof)
	measured[name] = prof
	local drift = math.abs(top - prof.top) / prof.top
	if drift > 0.06 then
		table.insert(failures, string.format('%s reaches %.0f km/h against a stated %d', name, top, prof.top))
	end
	print(string.format('%-10s stated %3d  measured %3.0f km/h  accel %.2f  grip %.2f', name, prof.top, top, prof.accel, prof.grip))
end

local function expect(cond, message)
	if not cond then
		table.insert(failures, message)
	end
end

expect(measured.Coupe.top == 245, 'the coupe is the reference at 245')
expect(measured.Coupe.grip >= measured.Wedge.grip and measured.Coupe.accel >= measured.Wedge.accel,
	'the coupe stays the sharpest and the quickest')
for _, name in ipairs({ 'Sedan', 'Muscle', 'Wagon', 'Pickup', 'Hatchback', 'Minivan' }) do
	expect(measured.Wedge.top > measured[name].top, 'the wedge should be quicker than ' .. name)
end
expect(measured.Hatchback.top < measured.Wagon.top and measured.Minivan.top < measured.Wagon.top,
	'the hatchback and the minivan are the slow ones')
expect(measured.Pickup.grip < measured.Wagon.grip and measured.Pickup.grip < measured.Sedan.grip,
	'the pickup is the heaviest in the turns of the middle group')
expect(measured.Minivan.grip <= measured.Hatchback.grip, 'the minivan is softer than the hatchback')

if #failures > 0 then
	for _, f in ipairs(failures) do
		print('FAIL ' .. f)
	end
	error(string.format('%d garage failures', #failures))
end
print('PASS: every car reaches its own top speed and the order matches the shapes')
