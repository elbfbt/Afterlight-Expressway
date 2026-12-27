local Rep = game:GetService('ReplicatedStorage')
local S = Rep:WaitForChild('Afterlight')
local H = require(S.Handling)
local T = require(S.Tuning)
local Drive = {}

-- The original chassis and hardpoints are retained. Each entry is an independent
-- suspension/contact ray: FL, FR, RL, RR.
local Hardpoints = {
	Vector3.new(-2.96, -.12, -4.55), Vector3.new(2.96, -.12, -4.55),
	Vector3.new(-2.96, -.12, 4.50), Vector3.new(2.96, -.12, 4.50),
}

local function smooth(a, b, k, dt)
	return a + (b - a) * (1 - math.exp(-k * dt))
end

local function resetMotion(d)
	d.gear, d.rpm, d.v = 1, H.IDLE, 0
	d.gas, d.brake, d.steer = 0, 0, 0
	d.bump, d.skid, d.actual, d.spin = 0, 0, 0, 0
	d.shift = 0
	d.prevV, d.longAccel, d.latAccel = 0, 0, 0
	d.contacts, d.frictionUse, d.downforce = 0, 0, 0
	for i = 1, 4 do
		d.wheels[i] = -.46
		d.wheelOmega[i] = 0
		d.wheelSlip[i] = 0
		d.wheelState[i] = {
			contact = false, load = 0, slip = 0, slipAngle = 0,
			compression = 0, compressionVelocity = 0, surface = 'air',
		}
	end
end

function Drive.new(core, surface)
	local rays = RaycastParams.new()
	rays.FilterType = Enum.RaycastFilterType.Include
	rays.FilterDescendantsInstances = {surface}
	rays.IgnoreWater = true
	rays.RespectCanCollide = true
	local d = {
		core = core, ray = rays,
		gas = 0, brake = 0, steer = 0, gear = 1, rpm = H.IDLE, shift = 0,
		skid = 0, v = 0, spin = 0, wheels = {-.46, -.46, -.46, -.46},
		actual = 0, bump = 0, prof = {top = 245, accel = 1, grip = 1, drag = 1},
		wheelState = {}, wheelOmega = {}, wheelSlip = {}, accumulator = 0,
		assists = {}, drivetrain = T.DRIVETRAIN, transmission = T.TRANSMISSION,
		surfaceOverride = T.SURFACE_OVERRIDE,
	}
	for name, enabled in pairs(T.ASSISTS) do d.assists[name] = enabled end
	resetMotion(d)
	return d
end

function Drive.setAssist(d, name, enabled)
	if d.assists[name] == nil then return false end
	d.assists[name] = not not enabled
	return d.assists[name]
end

function Drive.toggleAssist(d, name)
	if d.assists[name] == nil then return false end
	return Drive.setAssist(d, name, not d.assists[name])
end

function Drive.setDrivetrain(d, mode)
	if T.DRIVE_WEIGHTS[mode] then d.drivetrain = mode end
	return d.drivetrain
end

function Drive.cycleDrivetrain(d)
	local order = {'AWD', 'RWD', 'FWD'}
	for i, mode in ipairs(order) do
		if d.drivetrain == mode then return Drive.setDrivetrain(d, order[i % #order + 1]) end
	end
	return Drive.setDrivetrain(d, 'AWD')
end

function Drive.setTransmission(d, mode)
	if mode == 'AUTO' or mode == 'MANUAL' then d.transmission = mode end
	return d.transmission
end

function Drive.toggleTransmission(d)
	return Drive.setTransmission(d, d.transmission == 'AUTO' and 'MANUAL' or 'AUTO')
end

function Drive.shiftUp(d)
	if d.transmission ~= 'MANUAL' then return d.gear end
	d.gear = math.min(#H.RATIOS, d.gear + 1)
	d.shift = .23
	return d.gear
end

function Drive.shiftDown(d)
	if d.transmission ~= 'MANUAL' then return d.gear end
	d.gear = math.max(1, d.gear - 1)
	d.shift = .23
	return d.gear
end

function Drive.setSurfaceOverride(d, mode)
	if mode == 'AUTO' or T.SURFACES[mode] then d.surfaceOverride = mode end
	return d.surfaceOverride
end

function Drive.cycleSurface(d)
	local order = {'AUTO', 'asphalt', 'wet', 'kerb', 'grass', 'gravel'}
	for i, mode in ipairs(order) do
		if d.surfaceOverride == mode then return Drive.setSurfaceOverride(d, order[i % #order + 1]) end
	end
	return Drive.setSurfaceOverride(d, 'AUTO')
end

local function surfaceFor(d, hit)
	if d.surfaceOverride ~= 'AUTO' then return d.surfaceOverride end
	local instance = hit.Instance
	local tag = instance and instance:GetAttribute('Surface') or ''
	local material = instance and tostring(instance.Material) or ''
	return H.surfaceFromName(tostring(tag) .. ' ' .. tostring(instance and instance.Name or '') .. ' ' .. material)
end

local function senseWheels(d, cf, up, mass, gravity, power, weights, dt)
	local contacts = 0
	for i, hard in ipairs(Hardpoints) do
		local state = {
			contact = false, load = 0, slip = 0, slipAngle = 0,
			compression = 0, compressionVelocity = 0, use = 0,
			surface = 'air', surfaceName = 'air', wheel = -1.40,
		}
		d.wheelState[i] = state
		local origin = cf:PointToWorldSpace(hard)
		local hit = workspace:Raycast(origin, -up * (T.REST + H.WHEEL_RADIUS), d.ray)
		if hit and hit.Normal:Dot(up) > .50 then
			contacts += 1
			local radius = H.WHEEL_RADIUS
			local n = hit.Normal
			local wheelDir = (cf * CFrame.Angles(0, if i <= 2 then -d.actual else 0, 0)).LookVector
			wheelDir -= n * wheelDir:Dot(n)
			if wheelDir.Magnitude > .01 then
				local long = wheelDir.Unit
				local side = long:Cross(n).Unit
				local chassisV = d.core:GetVelocityAtPosition(hit.Position)
				local lv, sv = chassisV:Dot(long), chassisV:Dot(side)
				local compression = math.clamp(T.REST - (hit.Distance - radius), 0, T.STROKE)
				local surfaceName = surfaceFor(d, hit)
				local surface = H.surface(surfaceName)
				-- Surface bump changes damping, not the normal-force budget. Multiplying
				-- spring load by a kerb/grass bump factor could launch the chassis.
				local load = H.spring(compression, chassisV:Dot(n) * surface.bump, mass * .25)
				load = math.min(load, mass * .25 * gravity * T.MAX_NORMAL_LOAD)
				state.contact = true
				state.load = load
				state.compression = compression
				state.compressionVelocity = -chassisV:Dot(n)
				state.surface = surfaceName
				state.surfaceName = surfaceName
				state.position = hit.Position
				state.normal = n
				state.long = long
				state.side = side
				state.lv, state.sv = lv, sv
				state.wheel = -(hit.Distance - radius) - .12
			end
		end
		d.wheels[i] = smooth(d.wheels[i], state.wheel, T.WHEEL_RESPONSE, dt)
	end
	return contacts
end

local function applyWeightAndAntiRoll(d, mass, gravity)
	local quarter = mass * .25
	local longTransfer, latTransfer = H.weightTransfer(d.longAccel, d.latAccel, quarter, gravity)
	for i, state in ipairs(d.wheelState) do
		if state.contact then
			local axle = if i <= 2 then 1 else -1
			local side = if i == 1 or i == 3 then -1 else 1
			state.load = math.max(0, state.load + axle * longTransfer - side * latTransfer)
		end
	end
	local function bar(a, b)
		if not a.contact or not b.contact then return end
		local force = H.antiRoll(a.compression, b.compression,
			a.compressionVelocity, b.compressionVelocity, quarter, gravity)
		a.load = math.max(0, a.load - force)
		b.load = math.max(0, b.load + force)
	end
	bar(d.wheelState[1], d.wheelState[2])
	bar(d.wheelState[3], d.wheelState[4])
	for _, state in ipairs(d.wheelState) do
		state.load = math.clamp(state.load, 0, quarter * gravity * T.MAX_NORMAL_LOAD)
	end
end

local function step(d, dt, gas, brake, steer)
	local core = d.core
	if core.Anchored then resetMotion(d) return end
	local cf = core.CFrame
	local up, forward = cf.UpVector, cf.LookVector
	local mass = core.AssemblyMass
	if mass <= .01 then return end
	local vel = core.AssemblyLinearVelocity
	local v = vel:Dot(forward)
	d.v = v
	d.gas = smooth(d.gas, gas, T.GAS_RESPONSE, dt)
	d.brake = smooth(d.brake, brake, T.BRAKE_RESPONSE, dt)
	d.steer = smooth(d.steer, steer, H.steeringResponse(v), dt)
	local rawLongAccel = (v - d.prevV) / dt
	d.longAccel = smooth(d.longAccel, rawLongAccel, 8, dt)
	d.prevV = v
	local angle = H.steering(d.steer, v)
	if d.assists.steering then
		angle *= 1 - T.STEERING_ASSIST_SLIP * math.clamp(d.skid, 0, 1)
	end
	d.actual = angle
	d.latAccel = smooth(d.latAccel, v * angle * 4, 5, dt)

	local engine
	if d.transmission == 'MANUAL' then
		d.gear = math.clamp(d.gear, 1, #H.RATIOS)
		engine = H.rpmForGear(d.gear, v, d.gas)
		if d.shift > 0 then d.shift = math.max(0, d.shift - dt) end
	else
		local nextGear, nextRPM = H.gear(d.gear, v, d.gas, d.brake)
		engine = nextRPM
		if d.shift > 0 then
			d.shift = math.max(0, d.shift - dt)
		elseif nextGear ~= d.gear then
			d.gear, d.shift = nextGear, .23
		end
	end
	d.rpm = smooth(d.rpm, engine, T.RPM_RESPONSE, dt)
	local power = d.gas * H.LAUNCH * d.prof.accel * H.torque(d.rpm)
		* (.82 + .14 * H.RATIOS[d.gear]) * (if d.shift > 0 then .44 else 1)
	local commandedBrake = math.max(d.brake, math.min(d.bump, 1))
	d.bump = math.max(0, d.bump - dt * 1.85)
	local weights = T.DRIVE_WEIGHTS[d.drivetrain] or T.DRIVE_WEIGHTS.AWD
	local gravity = workspace.Gravity
	local contacts = senseWheels(d, cf, up, mass, gravity, power, weights, dt)
	applyWeightAndAntiRoll(d, mass, gravity)
	local frictionUse = 0
	local slipMax = 0
	for i, state in ipairs(d.wheelState) do
		if state.contact then
			local surface = H.surface(state.surfaceName)
			local load = state.load
			local lv, sv = state.lv, state.sv
			local slip = math.atan2(sv, math.max(math.abs(lv), 8))
			local mu = H.FRICTION * d.prof.grip * surface.grip
			local limit = math.max(0, load * mu)
			-- Drive and brake now act on the wheel, not on the chassis. Each wheel
			-- carries angular velocity, so longitudinal force comes from slip ratio.
			local driveForce = power * mass * weights[i]
			if d.gas < .25 and math.abs(lv) > 1 then
				driveForce -= math.sign(lv) * H.engineBrake(d.rpm, d.gear, d.gas) * H.BRAKE * mass * weights[i]
			end
			if d.assists.tc and limit > 0 and driveForce > 0 then
				driveForce = H.tractionDrive(driveForce, math.abs(driveForce) / limit, d.gas, true)
			end
			local brakeDemand = commandedBrake * H.BRAKE * mass
				* (if i <= 2 then T.BRAKE_FRONT else T.BRAKE_REAR)
			if d.assists.abs and limit > 0 then
				brakeDemand = H.absBrake(brakeDemand, math.abs(brakeDemand) / limit, true)
			end
			local brakeForce = math.min(brakeDemand, math.abs(lv) * mass * .25 / math.max(dt, .001))
			if d.assists.abs and math.abs(lv) > 9 then
				brakeForce = math.min(brakeForce, load * T.ABS_CAP)
			end
			-- Rolling resistance and low-speed stiction oppose rotation, so they join
			-- the brake torque rather than being applied straight to the chassis.
			local resist = math.clamp(lv * 2, -mass * T.ROLLING_RESISTANCE, mass * T.ROLLING_RESISTANCE)
				* (1 - d.gas) * surface.roll
			local stiction = if math.abs(lv) < 2 and commandedBrake > .18
				then math.abs(lv) * mass * T.LOW_SPEED_BRAKE else 0
			local radius = H.WHEEL_RADIUS
			local omega = d.wheelOmega[i]
			local kappa = H.relaxSlip(d.wheelSlip[i], H.slipRatio(omega * radius, lv), lv, dt)
			d.wheelSlip[i] = kappa
			local fwd = H.longitudinal(load, mu, kappa)
			local lateral = -load * T.LATERAL_GRIP * slip
			local fl, ft, use = H.grip(fwd, lateral, load, mu)
			omega = H.wheelStep(omega, driveForce * radius, (brakeForce + resist + stiction) * radius,
				fl, radius, T.WHEEL_INERTIA, dt)
			d.wheelOmega[i] = omega
			state.slip, state.slipAngle, state.use = use, slip, use
			state.kappa, state.omega = kappa, omega
			frictionUse = math.max(frictionUse, use)
			slipMax = math.max(slipMax, math.abs(kappa))
			local worldForce = state.normal * load + state.long * fl + state.side * ft
			core:ApplyImpulseAtPosition(worldForce * dt, state.position)
		end
	end

	-- Speed-sensitive aerodynamic drag and downforce. Downforce is an impulse on
	-- the existing chassis, so it increases suspension load without a new model.
	local speed = vel.Magnitude
	local downforce = T.DOWNFORCE * speed ^ 2 * mass
	if downforce > 0 then core:ApplyImpulse(-up * downforce * dt) end
	d.downforce = downforce
	if speed > 1 then
		local roll = 1
		if contacts > 0 then
			roll = 0
			for _, state in ipairs(d.wheelState) do
				if state.contact then roll += H.surface(state.surfaceName).roll end
			end
			roll /= contacts
		end
		local drag = -vel.Unit * (H.AIR_DRAG * d.prof.drag * speed ^ 2
			+ H.ROLL_DRAG * (if contacts > 0 then roll else 0)) * mass
		core:ApplyImpulse(drag * dt)
	end

	if contacts > 1 and d.assists.stability then
		local yaw = core.AssemblyAngularVelocity.Y
		local extra = math.max(0, math.abs(yaw) - T.YAW_DEADZONE - T.YAW_STEER_GAIN * math.abs(d.steer))
		if extra > .01 then
			core:ApplyAngularImpulse(Vector3.yAxis * (-math.sign(yaw) * extra * mass * dt * T.YAW_DAMP))
		end
		local correction = math.clamp((d.skid - T.STABILITY_THRESHOLD) / (1 - T.STABILITY_THRESHOLD), 0, 1)
			* mass * dt * T.STABILITY_STRENGTH
		if correction > .01 and math.abs(yaw) > .01 then
			core:ApplyAngularImpulse(Vector3.yAxis * (-math.sign(yaw) * correction))
		end
	end
	d.contacts = contacts
	d.frictionUse = frictionUse
	d.slip = slipMax
	d.skid = smooth(d.skid, math.clamp((frictionUse - .84) * .85, 0, 1), 9, dt)
	local rollOmega = ((d.wheelOmega[1] or 0) + (d.wheelOmega[2] or 0)) * .5
	d.spin = (d.spin - rollOmega * dt) % (math.pi * 2)
end

function Drive.update(d, dt, gas, brake, steer)
	if d.core.Anchored then
		resetMotion(d)
		d.accumulator = 0
		return
	end
	dt = math.clamp(dt or 0, 0, T.MAX_FRAME_STEP)
	d.accumulator += dt
	local steps = 0
	while d.accumulator >= T.FIXED_STEP and steps < T.MAX_SUBSTEPS do
		step(d, T.FIXED_STEP, gas, brake, steer)
		d.accumulator -= T.FIXED_STEP
		steps += 1
	end
	-- Do not build an unbounded backlog after a suspended or very slow frame.
	if steps == T.MAX_SUBSTEPS and d.accumulator > T.FIXED_STEP then d.accumulator = 0 end
end

return Drive
