--!strict
-- Speed sensation maths, kept pure so it can be checked without an engine.
-- Everything here is deterministic: the same speed, bump and time always produce
-- the same number, so the offline tests can pin the behaviour down.
local F = {}

-- Speed mapped to 0..1 with a soft shoulder. A linear ramp reads as "the game sped
-- up", a curved one reads as acceleration.
function F.ratio(speed: number, top: number?): number
	local reference = top or 250
	if reference <= 0 then return 0 end
	return math.clamp((math.abs(speed) / reference) ^ .85, 0, 1)
end

-- Field of view widens with speed. The exponent keeps it still at a crawl and
-- only opens up once the car is actually moving.
function F.fieldOfView(base: number, ratio: number, ramp: number?): number
	return base + (ramp or 13) * math.clamp(ratio, 0, 1) ^ 1.35
end

-- Two detuned sine pairs per axis: cheap, deterministic, and it never repeats
-- obviously the way a single sine does.
function F.shake(time: number, speed: number, bump: number?): Vector3
	local speedTerm = math.clamp(math.abs(speed) / 260, 0, 1) ^ 2 * .16
	local bumpTerm = math.clamp(bump or 0, 0, 1) * .55
	local amplitude = speedTerm + bumpTerm
	if amplitude <= 0 then return Vector3.zero end
	local x = math.sin(time * 37.1) * .6 + math.sin(time * 61.7) * .4
	local y = math.sin(time * 43.3 + 1.7) * .6 + math.sin(time * 71.9) * .4
	return Vector3.new(x * amplitude, y * amplitude, 0)
end

-- Look further down the road the faster you go, and a little into the corner.
function F.lookAhead(speed: number, steer: number, base: number?): number
	return (base or 22) + math.clamp(math.abs(speed) / 9, 0, 26) + math.clamp(steer or 0, -1, 1) * 8
end

return F
