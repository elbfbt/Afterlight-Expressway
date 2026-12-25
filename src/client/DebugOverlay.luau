local Drive = require(script.Parent.Drive)
local T = require(game:GetService('ReplicatedStorage'):WaitForChild('Afterlight').Tuning)
local DebugOverlay = {}

local function corner(parent, radius)
	local item = Instance.new('UICorner')
	item.CornerRadius = UDim.new(0, radius)
	item.Parent = parent
end

local function label(parent, name, text, position, size, fontSize, color)
	local item = Instance.new('TextLabel')
	item.Name = name
	item.BackgroundTransparency = 1
	item.Position = position
	item.Size = size
	item.Text = text
	item.TextSize = fontSize
	item.Font = Enum.Font.GothamBold
	item.TextColor3 = color
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.Parent = parent
	return item
end

local function button(parent, name, text, position, size, callback)
	local item = Instance.new('TextButton')
	item.Name = name
	item.Text = text
	item.Position = position
	item.Size = size
	item.BackgroundColor3 = Color3.fromRGB(32, 50, 64)
	item.BackgroundTransparency = .12
	item.BorderSizePixel = 0
	item.TextSize = 10
	item.Font = Enum.Font.GothamBold
	item.TextColor3 = Color3.fromRGB(240, 246, 248)
	item.Parent = parent
	corner(item, 5)
	item.Activated:Connect(callback)
	return item
end

function DebugOverlay.new(player, getDrive)
	local sg = Instance.new('ScreenGui')
	sg.Name = 'Phase2 Handling Debug'
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 60
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.Parent = player:WaitForChild('PlayerGui')
	local root = Instance.new('Frame')
	root.Name = 'Debug root'
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = sg
	local panel = Instance.new('Frame')
	panel.Name = 'Handling debug'
	panel.Position = UDim2.new(0, 10, .5, -122)
	panel.Size = UDim2.fromOffset(260, 244)
	panel.BackgroundColor3 = Color3.fromRGB(11, 20, 29)
	panel.BackgroundTransparency = .12
	panel.BorderSizePixel = 0
	panel.Parent = root
	corner(panel, 9)
	local stroke = Instance.new('UIStroke')
	stroke.Color = Color3.fromRGB(58, 84, 100)
	stroke.Thickness = 1
	stroke.Parent = panel
	label(panel, 'Title', 'PHASE 2  /  HANDLING', UDim2.fromOffset(8, 7), UDim2.fromOffset(230, 18), 12,
		Color3.fromRGB(112, 236, 206))
	local status = label(panel, 'Status', '', UDim2.fromOffset(8, 29), UDim2.fromOffset(244, 32), 10,
		Color3.fromRGB(240, 246, 248))
	status.TextWrapped = true
	local wheels = {}
	for i, name in ipairs({'FL', 'FR', 'RL', 'RR'}) do
		wheels[i] = label(panel, name, name .. '  air', UDim2.fromOffset(8, 64 + (i - 1) * 18),
			UDim2.fromOffset(244, 16), 10, Color3.fromRGB(176, 198, 208))
	end
	local settings = label(panel, 'Settings', '', UDim2.fromOffset(8, 139), UDim2.fromOffset(244, 18), 10,
		Color3.fromRGB(176, 198, 208))
	local api = {gui = sg, panel = panel, visible = true, last = -1, getDrive = getDrive}
	local function drive()
		return getDrive and getDrive() or nil
	end
	local function refresh()
		local d = drive()
		if not d then return end
		for name, item in pairs(api.buttons or {}) do
			if name == 'abs' then item.Text = 'ABS ' .. (d.assists.abs and 'ON' or 'OFF')
			elseif name == 'tc' then item.Text = 'TC ' .. (d.assists.tc and 'ON' or 'OFF')
			elseif name == 'stability' then item.Text = 'SC ' .. (d.assists.stability and 'ON' or 'OFF')
			elseif name == 'steering' then item.Text = 'SA ' .. (d.assists.steering and 'ON' or 'OFF')
			elseif name == 'drivetrain' then item.Text = d.drivetrain
			elseif name == 'transmission' then item.Text = d.transmission
			elseif name == 'surface' then item.Text = string.upper(d.surfaceOverride) end
		end
	end
	api.buttons = {}
	local function assistButton(name, text, x)
		api.buttons[name] = button(panel, name, text, UDim2.fromOffset(x, 164), UDim2.fromOffset(58, 22), function()
			local d = drive()
			if d then Drive.toggleAssist(d, name); refresh() end
		end)
	end
	assistButton('abs', 'ABS ON', 8)
	assistButton('tc', 'TC ON', 70)
	assistButton('stability', 'SC ON', 132)
	assistButton('steering', 'SA ON', 194)
	api.buttons.drivetrain = button(panel, 'Drivetrain', 'AWD', UDim2.fromOffset(8, 192), UDim2.fromOffset(76, 22), function()
		local d = drive()
		if d then Drive.cycleDrivetrain(d); refresh() end
	end)
	api.buttons.transmission = button(panel, 'Transmission', 'AUTO', UDim2.fromOffset(92, 192), UDim2.fromOffset(76, 22), function()
		local d = drive()
		if d then Drive.toggleTransmission(d); refresh() end
	end)
	api.buttons.surface = button(panel, 'Surface', 'AUTO', UDim2.fromOffset(176, 192), UDim2.fromOffset(76, 22), function()
		local d = drive()
		if d then Drive.cycleSurface(d); refresh() end
	end)
	button(panel, 'ShiftDown', '-', UDim2.fromOffset(8, 218), UDim2.fromOffset(36, 20), function()
		local d = drive()
		if d then Drive.shiftDown(d); refresh() end
	end)
	button(panel, 'ShiftUp', '+', UDim2.fromOffset(50, 218), UDim2.fromOffset(36, 20), function()
		local d = drive()
		if d then Drive.shiftUp(d); refresh() end
	end)
	label(panel, 'Shift hint', 'MANUAL: Q / E', UDim2.fromOffset(96, 220), UDim2.fromOffset(156, 16), 9,
		Color3.fromRGB(176, 198, 208))
	local toggle = button(root, 'Toggle debug', 'HIDE', UDim2.new(0, 214, .5, -116), UDim2.fromOffset(36, 20), function()
		api:toggle()
	end)
	function api:toggle()
		self.visible = not self.visible
		self.panel.Visible = self.visible
		toggle.Text = if self.visible then 'HIDE' else 'SHOW'
		if self.visible then refresh() end
	end
	function api:update(d)
		d = d or drive()
		if not d or not self.visible then return end
		local now = os.clock()
		if now - self.last < T.DEBUG_RATE then return end
		self.last = now
		status.Text = string.format('RPM %d   GEAR %s %s\nSLIP %.0f%%   DOWNFORCE %.1f',
			math.floor(d.rpm or 0), tostring(d.gear or 1), tostring(d.transmission or 'AUTO'),
			(d.frictionUse or 0) * 100, d.downforce or 0)
		for i, item in ipairs(wheels) do
			local state = d.wheelState and d.wheelState[i]
			if state and state.contact then
				item.Text = string.format('%s  load %d  slip %d%%', ({'FL', 'FR', 'RL', 'RR'})[i],
					math.floor(state.load or 0), math.floor((state.use or 0) * 100))
			else
				item.Text = ({'FL', 'FR', 'RL', 'RR'})[i] .. '  air'
			end
		end
		settings.Text = string.format('%s  %s  %s', d.drivetrain or 'AWD', d.transmission or 'AUTO',
			string.upper(d.surfaceOverride or 'AUTO'))
		refresh()
	end
	refresh()
	return api
end

return DebugOverlay
