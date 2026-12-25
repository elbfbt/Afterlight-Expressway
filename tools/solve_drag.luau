-- Solves the drag multiplier each car needs to actually reach its stated top speed.
local fs = require('@lune/fs')
local luau = require('@lune/luau')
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

local CARS = {
	{ 'Coupe', 245, 1.00, 1.00 },
	{ 'Wedge', 238, 0.97, 0.97 },
	{ 'Muscle', 232, 0.95, 0.87 },
	{ 'Sedan', 216, 0.87, 0.93 },
	{ 'Wagon', 203, 0.81, 0.87 },
	{ 'Pickup', 196, 0.79, 0.79 },
	{ 'Hatchback', 186, 0.78, 0.91 },
	{ 'Minivan', 178, 0.74, 0.81 },
}

local function terminal(accel, drag)
	local v = 0
	local dt = 1 / 120
	for _ = 1, 120 * 90 do
		local rpm = math.clamp(v / H.WHEEL_RADIUS * 3.2 * H.RATIOS[#H.RATIOS] * 60 / (2 * math.pi) + 170, H.IDLE, H.REDLINE)
		local power = H.LAUNCH * accel * H.torque(rpm) * (0.82 + 0.14 * H.RATIOS[#H.RATIOS])
		v = math.max(0, v + (power - H.AIR_DRAG * drag * v * v) * dt)
	end
	return v * 1.008
end

for _, car in ipairs(CARS) do
	local name, top, accel = car[1], car[2], car[3]
	local lo, hi = 0.05, 20.0
	for _ = 1, 40 do
		local mid = (lo + hi) / 2
		if terminal(accel, mid) > top then
			lo = mid
		else
			hi = mid
		end
	end
	local drag = (lo + hi) / 2
	print(string.format('\t%s = { top = %d, accel = %.2f, grip = %.2f, drag = %.4f },  -- %.0f km/h',
		name, top, accel, car[4], drag, terminal(accel, drag)))
end
