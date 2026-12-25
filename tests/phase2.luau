-- Phase 2 offline checks. These execute the real handling maths and the real
-- Drive.update accumulator with a small mock physics world. They are not a
-- Roblox Studio/physics-engine test and do not validate replication or visuals.
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local rbx = require('@lune/roblox')

local function loadHandling()
	local tuning = luau.load(fs.readFile('src/shared/Tuning.luau'), { debugName = 'Tuning' })()
	local handling = luau.load(fs.readFile('src/shared/Handling.luau'), {
		debugName = 'Handling',
		environment = {
			script = { Parent = { Tuning = tuning } },
			require = function(module)
				assert(module == tuning)
				return tuning
			end,
		},
	})()
	return handling, tuning
end

local H, T = loadHandling()
local function close(a, b, epsilon)
	return math.abs(a - b) <= (epsilon or 1e-5)
end

-- Pure curve, load-transfer, surface, and assist checks.
assert(H.slipCurve(0) == 0)
assert(H.slipCurve(.5) < H.slipCurve(1))
assert(H.slipCurve(1) > H.slipCurve(1.25))
assert(H.slipCurve(1.25) > H.slipCurve(2))
assert(H.slipCurve(-.5) == H.slipCurve(.5))
local fl, ft, use = H.grip(80, 60, 40, 1.11)
assert(use > 1 and math.sqrt(fl ^ 2 + ft ^ 2) <= 40 * 1.11 + 1e-5)
local peakLong, peakLat = H.grip(40 * 1.11, 0, 40, 1.11)
local overLong = H.grip(80 * 1.11, 0, 40, 1.11)
assert(math.abs(overLong) < math.abs(peakLong), 'post-peak tyre force must fall gently')
local brakingLong, brakingLat = H.weightTransfer(-30, 0, 250, 35.04)
local gasLong = H.weightTransfer(20, 0, 250, 35.04)
assert(brakingLong > 0 and brakingLat == 0, 'braking must produce forward load transfer')
assert(gasLong < 0, 'acceleration must produce rearward load transfer')
local _, corneringLat = H.weightTransfer(0, 20, 250, 35.04)
assert(corneringLat > 0, 'cornering must produce lateral load transfer')
local rollTransfer = H.antiRoll(.2, 0, 0, 0, 250, 35.04)
assert(rollTransfer > 0 and rollTransfer <= 250 * 35.04 * T.ANTI_ROLL_MAX,
	'anti-roll bar must transfer a mass-scaled, bounded load')
assert(H.surface('asphalt').grip > H.surface('wet').grip)
assert(H.surface('wet').grip > H.surface('gravel').grip)
assert(H.surface('gravel').grip > H.surface('grass').grip)
assert(H.surface('grass').roll > H.surface('gravel').roll)
assert(H.absBrake(100, .95, true) < 100)
assert(H.absBrake(100, .95, false) == 100)
assert(H.tractionDrive(100, .95, 1, true) < 100)
assert(H.tractionDrive(100, .95, 1, false) == 100)
assert(T.DRIVE_WEIGHTS.FWD[1] > 0 and T.DRIVE_WEIGHTS.FWD[3] == 0)
assert(T.DRIVE_WEIGHTS.RWD[1] == 0 and T.DRIVE_WEIGHTS.RWD[3] > 0)
assert(T.ASSISTS.abs and T.ASSISTS.tc and T.ASSISTS.stability and T.ASSISTS.steering)
print('PASS: Phase 2 slip curve, shared grip limit, weight transfer, surfaces, drivetrain and assist defaults')

-- A minimal deterministic physics world for exercising Drive itself. The mock
-- integrates the impulses queued by Drive at fixed-step boundaries. It deliberately
-- implements only flat/raised planar ground and simple rigid-body integration.
local function makeWorld(surfaceName)
	local world = { Gravity = 35.04, rayCount = 0, core = nil, groundHeight = 0 }
	local surface = {
		Name = 'Asphalt', Material = rbx.Enum.Material.Asphalt,
		GetAttribute = function() return surfaceName end,
	}
	function world:Raycast(origin, direction)
		if self.rayCount % 4 == 0 and self.core and self.core.inStep then
			self.core:flush(T.FIXED_STEP)
		end
		self.rayCount += 1
		if self.core then self.core.inStep = true end
		if direction.Y >= -.0001 then return nil end
		local length = direction.Magnitude
		local unit = direction / length
		local height = self.groundHeight
		if self.kerb and origin.X > 0 then height += .32 end
		local distance = (origin.Y - height) / -unit.Y
		if distance < 0 or distance > length then return nil end
		return {
			Distance = distance,
			Position = origin + unit * distance,
			Normal = rbx.Vector3.yAxis,
			Instance = surface,
		}
	end
	return world, surface
end

local function makeCore(world)
	local core = {
		Anchored = false, AssemblyMass = 1000,
		AssemblyLinearVelocity = rbx.Vector3.zero,
		AssemblyAngularVelocity = rbx.Vector3.zero,
		CFrame = rbx.CFrame.new(0, 2.21, 0),
		pendingLinear = rbx.Vector3.zero, pendingAngular = rbx.Vector3.zero,
		inStep = false,
	}
	local inertia = rbx.Vector3.new(8000, 12000, 8000)
	function core:GetVelocityAtPosition(position)
		return self.AssemblyLinearVelocity + self.AssemblyAngularVelocity:Cross(position - self.CFrame.Position)
	end
	function core:ApplyImpulse(impulse)
		self.pendingLinear += impulse
	end
	function core:ApplyImpulseAtPosition(impulse, position)
		self.pendingLinear += impulse
		local torque = (position - self.CFrame.Position):Cross(impulse)
		self.pendingAngular += rbx.Vector3.new(torque.X / inertia.X, torque.Y / inertia.Y, torque.Z / inertia.Z)
	end
	function core:ApplyAngularImpulse(impulse)
		self.pendingAngular += rbx.Vector3.new(impulse.X / inertia.X, impulse.Y / inertia.Y, impulse.Z / inertia.Z)
	end
	function core:flush(dt)
		if not self.inStep then return end
		self.AssemblyLinearVelocity += self.pendingLinear / self.AssemblyMass
		self.AssemblyLinearVelocity += rbx.Vector3.new(0, -world.Gravity * dt, 0)
		self.AssemblyAngularVelocity += self.pendingAngular
		self.pendingLinear, self.pendingAngular = rbx.Vector3.zero, rbx.Vector3.zero
		self.CFrame = self.CFrame * rbx.CFrame.Angles(
			self.AssemblyAngularVelocity.X * dt,
			self.AssemblyAngularVelocity.Y * dt,
			self.AssemblyAngularVelocity.Z * dt)
		self.CFrame = self.CFrame + self.AssemblyLinearVelocity * dt
		self.inStep = false
	end
	function core:finish()
		self:flush(T.FIXED_STEP)
	end
	world.core = core
	return core
end

local function loadDrive(world)
	local shared = { Handling = H, Tuning = T }
	local rep = {
		Afterlight = shared,
		WaitForChild = function() return shared end,
	}
	local env = {
		game = { GetService = function(_, service)
			assert(service == 'ReplicatedStorage')
			return rep
		end },
		workspace = world,
		RaycastParams = { new = function() return {} end },
		Enum = rbx.Enum,
		Vector3 = rbx.Vector3,
		CFrame = rbx.CFrame,
		require = function(module)
			if module == H then return H end
			if module == T then return T end
			error('unexpected Drive dependency')
		end,
	}
	return luau.load(fs.readFile('src/client/Drive.luau'), { environment = env, debugName = 'Drive' })()
end

local function newCar(surfaceName)
	local world, surface = makeWorld(surfaceName or 'asphalt')
	local core = makeCore(world)
	local Drive = loadDrive(world)
	local car = Drive.new(core, surface)
	return Drive, car, core, world
end

-- Fixed-step accumulator: the same one second of input must produce the same
-- number of simulation steps and smoothed state at different render rates.
local function runAtRate(rate, seconds)
	local Drive, car, core, world = newCar()
	local frames = math.round(rate * seconds)
	for _ = 1, frames do Drive.update(car, 1 / rate, 1, 0, .4) end
	core:finish()
	return car, core
end
local reference, referenceCore = runAtRate(120, 1)
for _, rate in ipairs({ 20, 30, 60, 240 }) do
	local candidate, candidateCore = runAtRate(rate, 1)
	assert(close(candidate.steer, reference.steer, .0001), 'steering differs at ' .. rate .. ' FPS')
	assert(close(candidate.rpm, reference.rpm, .01), 'RPM differs at ' .. rate .. ' FPS')
	assert(close(candidateCore.AssemblyLinearVelocity.Z, referenceCore.AssemblyLinearVelocity.Z, .01),
		'velocity differs at ' .. rate .. ' FPS')
end
print('PASS: fixed-step Drive.update is consistent from 20 through 240 render FPS in the offline harness')

-- Straight-line acceleration and braking on the same flat contact patch.
local Drive, car, core, world = newCar()
local speedAt25
for step = 1, 120 * 30 do
	Drive.update(car, 1 / 120, 1, 0, 0)
	core:finish()
	if step == 120 * 25 then speedAt25 = core.AssemblyLinearVelocity.Magnitude end
end
local acceleratedSpeed = core.AssemblyLinearVelocity.Magnitude
assert(acceleratedSpeed > 100, 'car did not accelerate on the flat mock road')
assert(math.abs(acceleratedSpeed - speedAt25) < acceleratedSpeed * .05,
	'straight-line speed did not settle near its terminal value')
assert(core.CFrame.UpVector.Y > .98, 'straight-line mock car flipped')
assert(car.contacts == 4, 'straight-line mock car lost a contact patch')
for _, state in ipairs(car.wheelState) do
	assert(state.load >= 0 and state.load == state.load, 'invalid wheel load')
	assert(state.load <= core.AssemblyMass * .25 * world.Gravity * T.MAX_NORMAL_LOAD + 1e-3,
		'wheel load exceeded the safety bound')
end
for _ = 1, 120 * 3 do
	Drive.update(car, 1 / 120, 0, 1, 0)
	core:finish()
end
local brakedSpeed = core.AssemblyLinearVelocity.Magnitude
assert(brakedSpeed < acceleratedSpeed * .65, 'braking was not predictable/strong enough')
assert(brakedSpeed > 1, 'braking stopped the mock car unphysically in one step')
print(string.format('PASS: offline straight-line settling (%.1f studs/s) and braking (%.1f studs/s)', acceleratedSpeed, brakedSpeed))

-- A sliding chassis must respond to opposite steering. This checks the actual
-- lateral-force path, not just a scalar tyre-curve assertion.
local Drive, car, core, world = newCar()
core.AssemblyLinearVelocity = rbx.Vector3.new(18, 0, 55)
core.AssemblyAngularVelocity = rbx.Vector3.new(0, 3, 0)
local initialYaw = math.abs(core.AssemblyAngularVelocity.Y)
for _ = 1, 120 * .35 do
	Drive.update(car, 1 / 120, .25, 0, -.8)
	core:finish()
end
assert(math.abs(core.AssemblyAngularVelocity.Y) < initialYaw * .65, 'countersteer did not arrest the mock slide')
print('PASS: offline countersteer reduces the slide angular velocity')

-- Raised kerb contacts must remain bounded and must not invert the chassis in
-- this deterministic impact scenario.
local Drive, car, core, world = newCar('kerb')
world.kerb = true
core.AssemblyLinearVelocity = rbx.Vector3.new(0, 0, 45)
for _ = 1, 120 * 1.5 do
	Drive.update(car, 1 / 120, .2, 0, .15)
	core:finish()
end
assert(car.contacts > 0, 'kerb scenario had no ground contact')
assert(core.CFrame.UpVector.Y > .65, 'kerb impact inverted the mock chassis')
print('PASS: bounded kerb contact keeps the offline chassis upright')
