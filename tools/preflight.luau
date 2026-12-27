-- Pre-publish gate for the built place.
--
-- Run this before uploading Afterlight-Expressway.rbxl to Roblox. It checks the
-- things that actually break a live session: a module the client requires but the
-- build did not package, a script that no longer compiles, or lighting effects
-- the preset expects but the place does not contain.
--
-- It cannot check gameplay, graphics, replication or device performance. It only
-- proves the place is structurally complete.

local fs = require('@lune/fs')
local luau = require('@lune/luau')
local rbx = require('@lune/roblox')

local problems = {}
local function fail(message) table.insert(problems, message) end
local function check(condition, message)
    if not condition then fail(message) end
    return condition
end

local place = rbx.deserializePlace(fs.readFile('Afterlight-Expressway.rbxl'))

-- 1. Services and the shared module tree the client requires by name.
local replicated = place:GetService('ReplicatedStorage')
local shared = replicated:FindFirstChild('Afterlight')
check(shared ~= nil, 'ReplicatedStorage.Afterlight is missing')

local SHARED_MODULES = {
    'Road', 'Frames', 'Models', 'Packets', 'Handling', 'Tuning',
    'Assets', 'AudioAssets', 'Traffic', 'Sprint', 'BakedMeshes',
    'CameraFeel',
}
if shared then
    for _, name in ipairs(SHARED_MODULES) do
        local node = shared:FindFirstChild(name)
        check(node and node:IsA('ModuleScript'),
            ('ReplicatedStorage.Afterlight.%s is missing or not a ModuleScript'):format(name))
    end
end
-- Network is deliberately NOT in the static place: Main.server builds the folder and
-- its RemoteEvents at startup, and the client WaitForChilds it. Asserting it exists
-- here would fail on a correct build, so the server-source check below covers it.

-- 2. Client modules. Every one of these is required by Main.client at startup:
-- a missing one is a black screen, not a graceful degradation.
local starter = place:GetService('StarterPlayer')
local scripts = starter and starter:FindFirstChild('StarterPlayerScripts')
local client = scripts and scripts:FindFirstChild('Afterlight')
check(client ~= nil, 'StarterPlayer.StarterPlayerScripts.Afterlight is missing')
if client then
    for _, name in ipairs({ 'Main', 'Hud', 'Drive', 'Audio', 'Look', 'Camera', 'Headlights', 'DebugOverlay' }) do
        check(client:FindFirstChild(name) ~= nil, ('client module %s is missing'):format(name))
    end
    local main = client:FindFirstChild('Main')
    check(main and main:IsA('LocalScript'), 'client Main is not a LocalScript')
end

-- 3. Server entry point.
local serverService = place:GetService('ServerScriptService')
local server = serverService and serverService:FindFirstChild('Afterlight')
check(server ~= nil, 'ServerScriptService.Afterlight is missing')
if server then
    local main = server:FindFirstChild('Main')
    check(main and main:IsA('Script'), 'server Main is not a Script')
    if main then
        local ok, source = pcall(function() return main.Source end)
        if ok then
            check(source:find('Network', 1, true) ~= nil,
                'server Main does not create the Network folder the client waits for')
        end
    end
end

-- 4. Lighting effects the presets switch between.
local lighting = place:GetService('Lighting')
for _, class in ipairs({ 'Atmosphere', 'BloomEffect', 'ColorCorrectionEffect', 'SunRaysEffect' }) do
    check(lighting:FindFirstChildOfClass(class) ~= nil, ('Lighting is missing %s'):format(class))
end

-- 5. The world itself, and evidence the occlusion bake ran.
local parts, occluded, neon = 0, 0, 0
for _, descendant in ipairs(place:GetService('Workspace'):GetDescendants()) do
    if descendant:IsA('BasePart') then
        parts += 1
        local ok, value = pcall(function() return descendant:GetAttribute('Occlusion') end)
        if ok and type(value) == 'number' then occluded += 1 end
        if tostring(descendant.Material) == 'Enum.Material.Neon' then neon += 1 end
    end
end
check(parts > 4000, ('workspace has only %d parts, the world looks empty'):format(parts))
check(occluded > 1000, ('only %d parts carry a baked Occlusion attribute; run tools/build.sh'):format(occluded))
check(neon > 0, 'no Neon parts found: the lamp glow is missing')

-- 6. Every script in the place compiles.
local compiled, broken = 0, 0
for _, descendant in ipairs(place:GetDescendants()) do
    local isScript = descendant:IsA('Script') or descendant:IsA('ModuleScript')
        or descendant:IsA('LocalScript')
    if isScript then
        local ok = pcall(function()
            local source = descendant.Source
            assert(luau.compile(source))
        end)
        if ok then compiled += 1 else
            broken += 1
            fail(('script %s no longer compiles'):format(descendant:GetFullName()))
        end
    end
end
check(compiled > 20, ('only %d scripts compiled'):format(compiled))

-- 7. Reachable entry points must not be empty.
for _, node in ipairs({ client and client:FindFirstChild('Main'), server and server:FindFirstChild('Main') }) do
    if node then
        local ok, source = pcall(function() return node.Source end)
        if ok then check(#source > 200, ('%s has almost no source'):format(node:GetFullName())) end
    end
end

print(('preflight: %d parts (%d with baked occlusion, %d neon), %d scripts compiled')
    :format(parts, occluded, neon, compiled))

if #problems > 0 then
    print('')
    for _, message in ipairs(problems) do
        print('  FAIL ' .. message)
    end
    error(('preflight failed with %d problem(s): do not publish this place'):format(#problems))
end

print('PASS: place is structurally complete and ready to publish')
