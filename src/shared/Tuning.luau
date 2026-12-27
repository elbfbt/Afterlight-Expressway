-- Phase 2 handling tuning. This is the only file for vehicle setup values.
-- The original constants are retained as the baseline; additions are grouped below.
local T = {}

-- Original powertrain and suspension baseline (unchanged).
T.REDLINE = 6800
T.IDLE = 850
T.RATIOS = {5.67, 3.70, 2.71, 2.08, 1.65, 1.37, 1.13}
T.WHEEL_RADIUS = 1.27
T.MAX_STEER = math.rad(31)
T.SPRING = 100
T.DAMP = 18
T.MAX_CORNER_ACCEL = 105
T.FRICTION = 1.11
T.LAUNCH = 23.6
T.BRAKE = 30
T.AIR_DRAG = .000328
T.ROLL_DRAG = .52

-- Controller integration and input smoothing. The host must use fixed simulation
-- for true engine stepping; PreSimulation alone is frame-based in this prototype.
T.FIXED_STEP = 1 / 120
T.MAX_FRAME_STEP = .1
T.MAX_SUBSTEPS = 16
T.GAS_RESPONSE = 7
T.BRAKE_RESPONSE = 11
T.STEER_RESPONSE = 7.5
T.STEER_RESPONSE_MIN = 3.2
T.STEER_SPEED_FALLOFF = 58
T.STEER_ANGLE_FALLOFF = 1.56
T.STEER_RESPONSE_EXPONENT = 1.3
T.WHEEL_RESPONSE = 19
T.RPM_RESPONSE = 12

-- Existing raycast geometry, plus weight-transfer/anti-roll setup.
T.STROKE = 1.19
T.REST = 1.17
T.WHEELBASE = 9.05
T.TRACK = 5.92
T.CG_HEIGHT = 1.15
T.WEIGHT_TRANSFER_LONG = .55
T.WEIGHT_TRANSFER_LAT = .35
T.ANTI_ROLL_STIFFNESS = 35
T.ANTI_ROLL_DAMP = 4
T.ANTI_ROLL_MAX = .28
-- Cap each contact patch at 2.5 times its static weight. This is a safety bound,
-- not a target spring rate; it prevents a kerb impact from becoming a rollover.
T.MAX_NORMAL_LOAD = 2.5

-- Combined tyre curve. At normalized slip 1 the force peaks; beyond it,
-- force gently falls to 88% instead of disappearing.
T.SLIP_PEAK = 1
T.SLIP_FALLOFF = .12
T.SLIP_MIN = .88
T.LATERAL_GRIP = 7.1
T.ABS_CAP = .92
T.LOW_SPEED_BRAKE = 2
T.ROLLING_RESISTANCE = .37
T.BRAKE_FRONT = .29
T.BRAKE_REAR = .21
T.YAW_DEADZONE = .16
T.YAW_STEER_GAIN = 1.1
T.YAW_DAMP = 14

-- Per-wheel rotational state. Each wheel carries its own angular velocity, so
-- longitudinal force comes from slip ratio (wheel speed vs ground speed) rather
-- than from a throttle demand. This is what makes wheelspin, lockup and a real
-- wheel-speed signal possible; the tyre curve itself is unchanged.
T.WHEEL_INERTIA = 2.4
T.SLIP_RATIO_PEAK = .14
-- Braking cannot spin a wheel backwards: torque stops at zero and holds there.
T.SPIN_IDLE = 6
-- Tyre relaxation length (studs). A real carcass builds slip over distance
-- rather than instantaneously; without this the wheel/tyre pair is an undamped
-- stiff spring and rings at the sample rate instead of settling.
T.RELAX_LENGTH = .55
T.RELAX_MIN_SPEED = 3

-- Drivetrain choices. AWD preserves the old axle totals (.43 front/.50 rear)
-- and old total drive weight (.93), while removing the old left/right imbalance.
T.DRIVETRAIN = 'AWD'
T.TRANSMISSION = 'AUTO'
T.DRIVE_WEIGHTS = {
	AWD = {.215, .215, .25, .25},
	FWD = {.465, .465, 0, 0},
	RWD = {0, 0, .465, .465},
}
T.ENGINE_BRAKE = .16
T.DOWNFORCE = .000008

-- Surface multipliers. The current baked road exposes asphalt; other surfaces
-- are selected by a Surface attribute/name or by the debug override.
T.SURFACE_OVERRIDE = 'AUTO'
T.SURFACES = {
	asphalt = {grip = 1, roll = 1, bump = 1},
	wet = {grip = .78, roll = .92, bump = .8},
	kerb = {grip = .92, roll = 1.15, bump = 1.8},
	grass = {grip = .55, roll = 3.2, bump = 2.4},
	gravel = {grip = .68, roll = 2, bump = 2.8},
}

-- All assists start on and can be toggled from the debug overlay or F1-F4.
T.ASSISTS = {abs = true, tc = true, stability = true, steering = true}
T.ABS_THRESHOLD = .82
T.ABS_STRENGTH = .65
T.TC_THRESHOLD = .78
T.TC_STRENGTH = .55
T.STABILITY_THRESHOLD = .20
T.STABILITY_STRENGTH = 8
T.STEERING_ASSIST_SLIP = .18
T.DEBUG_RATE = .1

return T
