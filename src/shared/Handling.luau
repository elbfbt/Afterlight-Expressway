--!strict
-- Pure handling maths shared by the controller and offline tests. Vehicle setup
-- lives in Tuning.luau; this module contains behaviour, not a second config file.
local Tuning = require(script.Parent.Tuning)
local H = {}
for key, value in pairs(Tuning) do
	H[key] = value
end

function H.steering(input: number, speed: number)
	return math.clamp(input, -1, 1) * H.MAX_STEER
		/ (1 + (math.abs(speed) / H.STEER_SPEED_FALLOFF) ^ H.STEER_ANGLE_FALLOFF)
end

-- Both keyboard and touch pass through this response curve. High speed has a
-- longer smoothing time and a smaller steering angle, without a separate input path.
function H.steeringResponse(speed: number)
	local speedRatio = math.abs(speed) / H.STEER_SPEED_FALLOFF
	return math.max(H.STEER_RESPONSE_MIN,
		H.STEER_RESPONSE / (1 + speedRatio ^ H.STEER_RESPONSE_EXPONENT))
end

function H.torque(rpm: number)
	local r = math.max(0, rpm) / H.REDLINE
	return math.clamp(.98 - 1.02 * (r - .63) ^ 2, .12, 1) * math.clamp((1.06 - r) * 22, 0, 1)
end

function H.rpmForGear(gear: number, speed: number, gas: number)
	local ratio = H.RATIOS[gear] or H.RATIOS[1]
	local v = math.max(0, speed)
	return math.clamp(v / H.WHEEL_RADIUS * 3.2 * ratio * 60 / (2 * math.pi) + gas * 170,
		H.IDLE, H.REDLINE)
end

function H.gear(gear: number, speed: number, gas: number, brake: number)
	local rpm = H.rpmForGear(gear, speed, gas)
	local upper = if gas > .55 then 6320 else 5100
	local lower = if brake > .15 then 3000 elseif gas > .48 then 3140 else 2300
	if gear < #H.RATIOS and rpm >= upper then return gear + 1, rpm end
	if gear > 1 and rpm < lower then
		local nextRPM = rpm * H.RATIOS[gear - 1] / H.RATIOS[gear]
		if nextRPM < upper - 650 then return gear - 1, rpm end
	end
	return gear, rpm
end

function H.spring(compression: number, normalVelocity: number, quarterMass: number)
	return math.clamp((H.SPRING * math.max(0, compression) - H.DAMP * normalVelocity) * quarterMass,
		0, quarterMass * H.MAX_CORNER_ACCEL)
end

-- Normalized combined slip: linear rise, peak at one, gentle post-peak falloff.
function H.slipCurve(slip: number)
	local s = math.abs(slip)
	if s <= H.SLIP_PEAK then return s / H.SLIP_PEAK end
	local over = math.min((s - H.SLIP_PEAK) / math.max(.0001, H.SLIP_PEAK), 1)
	return math.max(H.SLIP_MIN, 1 - H.SLIP_FALLOFF * over)
end

-- Longitudinal and lateral demands share one friction circle. The returned use
-- value is also the debug slip value; it is not two independent grip budgets.
function H.grip(longDemand: number, latDemand: number, normalLoad: number, mu: number)
	local limit = math.max(0, normalLoad * mu)
	local demand = math.sqrt(longDemand ^ 2 + latDemand ^ 2)
	if limit == 0 or demand == 0 then return 0, 0, 0 end
	local use = demand / limit
	local force = limit * H.slipCurve(use)
	local scale = force / demand
	return longDemand * scale, latDemand * scale, use
end

-- Approximate sprung-mass load transfer. The suspension still resolves the actual
-- contact forces; these bounded terms bias the front/rear and left/right loads.
function H.weightTransfer(longAccel: number, latAccel: number, quarterMass: number, gravity: number)
	gravity = gravity > 0 and gravity or 35.04
	local longRatio = math.clamp((-longAccel / gravity) * (4 * H.CG_HEIGHT / H.WHEELBASE), -.65, .65)
	local latRatio = math.clamp((latAccel / gravity) * (4 * H.CG_HEIGHT / H.TRACK), -.65, .65)
	return longRatio * quarterMass * gravity * H.WEIGHT_TRANSFER_LONG,
		latRatio * quarterMass * gravity * H.WEIGHT_TRANSFER_LAT
end

-- Positive bar force transfers load from the more compressed wheel to its partner.
function H.antiRoll(leftCompression: number, rightCompression: number,
	leftVelocity: number, rightVelocity: number, quarterMass: number, gravity: number)
	gravity = gravity > 0 and gravity or 35.04
	local delta = ((leftCompression - rightCompression) * H.ANTI_ROLL_STIFFNESS
		+ (leftVelocity - rightVelocity) * H.ANTI_ROLL_DAMP) * quarterMass
	local cap = quarterMass * gravity * H.ANTI_ROLL_MAX
	return math.clamp(delta, -cap, cap)
end

function H.engineBrake(rpm: number, gear: number, throttle: number)
	local ratio = H.RATIOS[gear] or H.RATIOS[1]
	local gearFactor = .35 + .65 * ratio / H.RATIOS[1]
	return H.ENGINE_BRAKE * math.max(0, 1 - throttle) * gearFactor
		* (.35 + .65 * math.clamp(rpm / H.REDLINE, 0, 1))
end

function H.surfaceFromName(text: string)
	text = string.lower(text)
	if text:find('wet', 1, true) then return 'wet' end
	if text:find('kerb', 1, true) or text:find('curb', 1, true) then return 'kerb' end
	if text:find('grass', 1, true) or text:find('leafy', 1, true) then return 'grass' end
	if text:find('gravel', 1, true) or text:find('sand', 1, true) then return 'gravel' end
	return 'asphalt'
end

function H.surface(name: string)
	return H.SURFACES[name] or H.SURFACES.asphalt
end

function H.absBrake(demand: number, use: number, enabled: boolean)
	if not enabled then return demand end
	local cut = math.clamp((use - H.ABS_THRESHOLD) / (1 - H.ABS_THRESHOLD), 0, 1)
	return demand * (1 - H.ABS_STRENGTH * cut)
end

function H.tractionDrive(demand: number, use: number, throttle: number, enabled: boolean)
	if not enabled then return demand end
	local cut = math.clamp((use - H.TC_THRESHOLD) / (1 - H.TC_THRESHOLD), 0, 1)
	return demand * (1 - H.TC_STRENGTH * cut * throttle)
end

-- Slip ratio: how fast the contact patch slides against the road surface.
-- Positive is wheelspin, negative is lockup, zero is rolling without slip.
-- The rolling-reference term keeps the value bounded near standstill, where a
-- plain (wheelSpeed - groundSpeed) / groundSpeed blows up.
function H.slipRatio(wheelSpeed: number, groundSpeed: number)
	local reference = math.max(math.abs(wheelSpeed), math.abs(groundSpeed), H.SPIN_IDLE)
	return (wheelSpeed - groundSpeed) / reference
end

-- Longitudinal force from slip ratio, reusing the same normalized curve as the
-- combined-slip budget so longitudinal and lateral peaks stay consistent.
-- Returns force (N) and the normalized slip use for the friction circle.
function H.longitudinal(load: number, mu: number, ratio: number)
	local limit = math.max(0, load * mu)
	if limit == 0 then return 0, 0 end
	local normalized = math.abs(ratio) / math.max(1e-4, H.SLIP_RATIO_PEAK)
	local use = normalized
	local force = limit * H.slipCurve(normalized)
	if ratio < 0 then force = -force end
	return force, use
end

-- Tyre transient: slip ratio builds up over a relaxation length instead of
-- jumping to its steady-state value. This is what a real carcass does, and it
-- also removes the stiff-spring ringing that an instantaneous slip produces at
-- low speed. Speed sets the time constant, so the lag is a distance, not a rate.
function H.relaxSlip(kappa: number, target: number, speed: number, dt: number)
	local tau = H.RELAX_LENGTH / math.max(H.RELAX_MIN_SPEED, math.abs(speed))
	return kappa + (target - kappa) * (1 - math.exp(-dt / math.max(1e-4, tau)))
end

-- One wheel's angular integration. Drive torque spins it up, tyre reaction and
-- brake torque spin it down. Brake torque is applied last and is not allowed to
-- reverse the wheel: it clamps at zero instead, which is the lockup boundary.
function H.wheelStep(omega: number, driveTorque: number, brakeTorque: number,
	tireForce: number, radius: number, inertia: number, dt: number)
	local alpha = (driveTorque - tireForce * radius) / math.max(.01, inertia)
	local next = omega + alpha * dt
	if brakeTorque > 0 then
		local dir = if next >= 0 then 1 else -1
		local drop = brakeTorque / math.max(.01, inertia) * dt
		-- A reversing wheel is dragged toward zero, never past it.
		if dir > 0 then
			next = math.max(0, next - drop)
		else
			next = math.min(0, next + drop)
		end
	end
	return next
end

return H
