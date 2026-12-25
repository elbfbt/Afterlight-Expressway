-- Roblox Input Action System adapter for the driving context.
-- The context is local to the player in this client-predicted build. A future
-- Server Authority migration must clone the same context per player on the server.
local InputActions = {}
local CONTEXT_NAME = 'AfterlightInputs'

local function contextFor(player)
	-- PlayerScripts is a descendant of Player, so this hierarchy works for the
	-- current local build and can be cloned per player for a future SA migration.
	local parent = player:FindFirstChild('PlayerScripts') or player
	local context = parent:FindFirstChild(CONTEXT_NAME)
	local created = not context
	if created then
		context = Instance.new('InputContext')
		context.Name = CONTEXT_NAME
	end
	context.Enabled = true
	context.Priority = 2000
	context.Sink = false
	if created then context.Parent = parent end
	return context
end

local function action(context, name, kind)
	local result = context:FindFirstChild(name)
	local created = not result
	if created then
		result = Instance.new('InputAction')
		result.Name = name
	end
	result.Type = kind
	result.Enabled = true
	if created then result.Parent = context end
	return result
end

local function binding(parent, name, key, slot, scriptable)
	local result = parent:FindFirstChild(name)
	local created = not result
	if created then
		result = Instance.new('InputBinding')
		result.Name = name
	end
	result.Type = if scriptable then Enum.InputBindingType.Scriptable else Enum.InputBindingType.Automatic
	if key then
		if slot then result[slot] = key else result.KeyCode = key end
	end
	if created then result.Parent = parent end
	return result
end

local function number(action)
	local ok, value = pcall(function() return action:GetState() end)
	if ok and type(value) == 'number' then return value end
	return 0
end

local function boolean(action)
	local ok, value = pcall(function() return action:GetState() end)
	return ok and value == true
end

local function vector2(action)
	local ok, value = pcall(function() return action:GetState() end)
	if ok and typeof(value) == 'Vector2' then return value end
	return Vector2.zero
end

function InputActions.new(player)
	local context = contextFor(player)
	local throttle = action(context, 'Throttle', Enum.InputActionType.Direction1D)
	local brake = action(context, 'Brake', Enum.InputActionType.Direction1D)
	local throttleKey = action(context, 'ThrottleKey', Enum.InputActionType.Bool)
	local brakeKey = action(context, 'BrakeKey', Enum.InputActionType.Bool)
	local touchThrottle = action(context, 'TouchThrottle', Enum.InputActionType.Direction1D)
	local touchBrake = action(context, 'TouchBrake', Enum.InputActionType.Direction1D)
	local steerLeft = action(context, 'SteerLeft', Enum.InputActionType.Bool)
	local steerRight = action(context, 'SteerRight', Enum.InputActionType.Bool)
	local steerAxis = action(context, 'SteerAxis', Enum.InputActionType.Direction2D)
	local steerTouch = action(context, 'SteerTouch', Enum.InputActionType.Direction1D)
	local shiftUp = action(context, 'ShiftUp', Enum.InputActionType.Bool)
	local shiftDown = action(context, 'ShiftDown', Enum.InputActionType.Bool)
	local toggleABS = action(context, 'ToggleABS', Enum.InputActionType.Bool)
	local toggleTC = action(context, 'ToggleTC', Enum.InputActionType.Bool)
	local toggleStability = action(context, 'ToggleStability', Enum.InputActionType.Bool)
	local toggleSteering = action(context, 'ToggleSteeringAssist', Enum.InputActionType.Bool)
	local toggleDebug = action(context, 'ToggleDebug', Enum.InputActionType.Bool)

	-- Keyboard pedals are Bool actions; analog triggers and touch axes are Direction1D.
	-- This avoids Direction1D Down's negative value being clamped away by the pedal reader.
	binding(throttleKey, 'KeyboardW', Enum.KeyCode.W)
	binding(throttleKey, 'KeyboardUp', Enum.KeyCode.Up)
	binding(throttle, 'GamepadR2', Enum.KeyCode.ButtonR2)
	binding(brakeKey, 'KeyboardS', Enum.KeyCode.S)
	binding(brakeKey, 'KeyboardDown', Enum.KeyCode.Down)
	binding(brake, 'GamepadL2', Enum.KeyCode.ButtonL2)
	binding(steerLeft, 'KeyboardA', Enum.KeyCode.A)
	binding(steerLeft, 'KeyboardLeft', Enum.KeyCode.Left)
	binding(steerLeft, 'GamepadLeft', Enum.KeyCode.DPadLeft)
	binding(steerRight, 'KeyboardD', Enum.KeyCode.D)
	binding(steerRight, 'KeyboardRight', Enum.KeyCode.Right)
	binding(steerRight, 'GamepadRight', Enum.KeyCode.DPadRight)
	binding(steerAxis, 'GamepadSteer', Enum.KeyCode.Thumbstick1)
	binding(shiftUp, 'KeyboardE', Enum.KeyCode.E)
	binding(shiftUp, 'GamepadX', Enum.KeyCode.ButtonX)
	binding(shiftDown, 'KeyboardQ', Enum.KeyCode.Q)
	binding(shiftDown, 'GamepadB', Enum.KeyCode.ButtonB)
	binding(toggleABS, 'KeyboardF1', Enum.KeyCode.F1)
	binding(toggleTC, 'KeyboardF2', Enum.KeyCode.F2)
	binding(toggleStability, 'KeyboardF3', Enum.KeyCode.F3)
	binding(toggleSteering, 'KeyboardF4', Enum.KeyCode.F4)
	binding(toggleDebug, 'KeyboardF5', Enum.KeyCode.F5)

	local touchBindings = {
		gas = binding(touchThrottle, 'TouchThrottleAxis', nil, nil, true),
		brake = binding(touchBrake, 'TouchBrakeAxis', nil, nil, true),
		steer = binding(steerTouch, 'TouchSteerAxis', nil, nil, true),
	}
	local discrete = {
		shiftUp = shiftUp, shiftDown = shiftDown,
		abs = toggleABS, tc = toggleTC, stability = toggleStability,
		steering = toggleSteering, debug = toggleDebug,
	}
	local api = {context = context, previous = {}, failed = false}

	function api:setTouch(name, value)
		local bind = touchBindings[name]
		if not bind or api.failed then return end
		value = math.clamp(value, -1, 1)
		local ok = pcall(function() bind:Fire(value) end)
		if not ok then
			api.failed = true
			warn('Afterlight: touch InputBinding could not be fired; using HUD touch fallback')
		end
	end

	-- Input contexts and their scriptable bindings survive a client restart. Clear
	-- only the HUD-owned axes here so a missed release cannot leave a stale steer or
	-- pedal applied when the driving context is created again.
	for _, name in ipairs({'gas', 'brake', 'steer'}) do
		api:setTouch(name, 0)
	end

	function api:read()
		local gas = math.max(math.clamp(number(throttle), 0, 1),
			math.clamp(number(touchThrottle), 0, 1), boolean(throttleKey) and 1 or 0)
		local brakeValue = math.max(math.clamp(number(brake), 0, 1),
			math.clamp(number(touchBrake), 0, 1), boolean(brakeKey) and 1 or 0)
		local touchSteer = number(steerTouch)
		local axis = vector2(steerAxis).X
		local left, right = boolean(steerLeft), boolean(steerRight)
		local steering = touchSteer
		if math.abs(steering) < .001 then
			steering = axis
			if left ~= right then steering = if right then 1 else -1 end
		end
		local pressed = {}
		for name, item in pairs(discrete) do
			local down = boolean(item)
			pressed[name] = down and not self.previous[name]
			self.previous[name] = down
		end
		return {
			gas = gas, brake = brakeValue, steer = math.clamp(steering, -1, 1),
			pressed = pressed,
		}
	end

	return api
end

return InputActions
