-- Bake ambient occlusion and one-bounce colour bleed into the generated world.
--
-- Runs between bake_world and inject_world, so the place that ships already has
-- the traced result in its part colours. Roblox cannot ray trace at runtime; this
-- is where the tracing happens instead, once, offline.
local fs = require('@lune/fs')
local rbx = require('@lune/roblox')
local A = require('./ao')

local started = os.clock()

local model = rbx.deserializeModel(fs.readFile('baked/world.rbxm'))[1]
assert(model, 'baked/world.rbxm did not contain a world')

-- Collect every part once, keeping the instance so the result can be written back.
local instances, parts = {}, {}
for _, descendant in ipairs(model:GetDescendants()) do
    if descendant:IsA('BasePart') then
        table.insert(instances, descendant)
        table.insert(parts, {
            name = descendant.Name,
            cf = descendant.CFrame,
            size = descendant.Size,
            color = descendant.Color,
            material = descendant.Material,
            transparency = descendant.Transparency,
        })
    end
end
assert(#parts > 0, 'no parts found to bake')

local baked = A.bake(parts)

local sum, min, max, darkened = 0, 1, 0, 0
for _, result in ipairs(baked) do
    local instance = instances[result.index]
    instance.Color = result.color
    pcall(function() instance:SetAttribute('Occlusion', result.factor) end)
    sum += result.factor
    if result.factor < min then min = result.factor end
    if result.factor > max then max = result.factor end
    if result.factor < .999 then darkened += 1 end
end

fs.writeFile('baked/world.rbxm', rbx.serializeModel({ model }))

local elapsed = os.clock() - started
print(string.format(
    'traced occlusion: %d parts, %d darkened, factor avg %.3f min %.3f max %.3f, %.1fs',
    #parts, darkened, sum / #baked, min, max, elapsed))
