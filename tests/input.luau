-- Offline adapter lifecycle check. The mock implements only the Input Action
-- properties used by InputActions.luau; it is not a Roblox hardware test.
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local rbx = require('@lune/roblox')

local function makeNode(className)
	local node = { ClassName = className, children = {}, _parent = nil, state = nil }
	local methods = {}
	function methods:FindFirstChild(name)
		for _, child in ipairs(self.children) do
			if child.Name == name then return child end
		end
		return nil
	end
	function methods:GetState()
		local state = rawget(self, 'state')
		if state ~= nil then return state end
		if self.Type == rbx.Enum.InputActionType.Bool then return false end
		if self.Type == rbx.Enum.InputActionType.Direction2D then return rbx.Vector2.zero end
		if self.Type == rbx.Enum.InputActionType.Direction1D then return 0 end
		return nil
	end
	function methods:Fire(value)
		if self.ClassName == 'InputBinding' and self.Parent then
			self.Parent.state = value
		else
			self.state = value
		end
	end
	setmetatable(node, {
		__index = function(self, key)
			if key == 'Parent' then return rawget(self, '_parent') end
			local value = rawget(self, key)
			if value ~= nil then return value end
			return methods[key]
		end,
		__newindex = function(self, key, value)
			if key ~= 'Parent' then
				rawset(self, key, value)
				return
			end
			local old = rawget(self, '_parent')
			if old then
				for i, child in ipairs(old.children) do
					if child == self then table.remove(old.children, i); break end
				end
			end
			rawset(self, '_parent', value)
			if value then value.children[#value.children + 1] = self end
		end,
	})
	return node
end

local player = makeNode('Player')
local scripts = makeNode('PlayerScripts')
scripts.Parent = player
local environment = {
	Instance = { new = makeNode },
	Enum = rbx.Enum,
	Vector2 = rbx.Vector2,
	typeof = typeof,
	type = type,
	pcall = pcall,
	math = math,
	pairs = pairs,
	ipairs = ipairs,
	warn = warn,
}
local InputActions = luau.load(fs.readFile('src/client/InputActions.luau'), {
	environment = environment,
	debugName = 'InputActions',
})()

local first = InputActions.new(player)
first:setTouch('steer', -1)
first:setTouch('gas', 1)
local input = first:read()
assert(input.steer == -1 and input.gas == 1, 'touch input did not reach the adapter')

-- A new HUD/adapter over the same PlayerScripts context must start neutral even
-- if the previous touch release was missed during a restart.
local second = InputActions.new(player)
input = second:read()
assert(input.steer == 0 and input.gas == 0 and input.brake == 0,
	'stale touch state survived adapter reinitialization')
second:setTouch('steer', .75)
second:setTouch('brake', .5)
input = second:read()
assert(input.steer == .75 and input.brake == .5, 'touch input failed after reset')
second:setTouch('steer', 0)
second:setTouch('brake', 0)
input = second:read()
assert(input.steer == 0 and input.brake == 0, 'touch release did not clear the axes')
print('PASS: touch axes reset on adapter reinitialization and still respond to new input')
