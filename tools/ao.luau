-- Offline ambient-occlusion / one-bounce tracer, run at build time.
--
-- Roblox has no runtime ray tracing, so the trick is to trace where it is cheap:
-- in the build tool, against the generated world, once. Each part gets an
-- occlusion factor and a bounce colour that are multiplied into its own colour,
-- which is what makes corners darken and white walls pick up the road's tint.
--
-- Everything here is deterministic: fixed direction tables, no RNG, ordered
-- iteration. The same world always bakes to the same colours.

local rbx = require('@lune/roblox')
local V = rbx.Vector3.new

local A = {}

A.RADIUS = 30        -- how far occlusion is sampled, in studs
A.SAMPLES = 24       -- rays per part
A.STRENGTH = .50     -- how far full occlusion drives a part toward A.FLOOR
A.FLOOR = .50        -- darkest a fully enclosed surface may go
A.BOUNCE = .18       -- how much of the hit colour bleeds into the surface
-- Hits closer than this are coplanar decoration, not shadow casters. Road paint
-- sits 0.03 studs off the asphalt; without this it occludes itself and the
-- markings come out as dark smears instead of bright paint.
A.CONTACT_EPSILON = .75

-- Fibonacci sphere: evenly spread, stable across runs, no random seed.
local sphereCache = {}
function A.directions(count)
    if sphereCache[count] then return sphereCache[count] end
    local out = {}
    local golden = math.pi * (3 - math.sqrt(5))
    for i = 1, count do
        local y = 1 - 2 * (i - .5) / count
        local r = math.sqrt(math.max(0, 1 - y * y))
        local theta = golden * (i - 1)
        table.insert(out, V(math.cos(theta) * r, y, math.sin(theta) * r))
    end
    sphereCache[count] = out
    return out
end

-- Ray vs oriented box, in the box's own space so rotation costs nothing extra.
-- Returns the entry distance, or nil on a miss.
function A.rayBox(origin, dir, cf, size)
    local o = cf:PointToObjectSpace(origin)
    local d = cf:VectorToObjectSpace(dir)
    local hx, hy, hz = size.X * .5, size.Y * .5, size.Z * .5
    local tmin, tmax = 0, math.huge
    local function slab(origin, dir, half)
        if math.abs(dir) < 1e-9 then
            if math.abs(origin) > half then return false end
            return true
        end
        local inv = 1 / dir
        local t1, t2 = (-half - origin) * inv, (half - origin) * inv
        if t1 > t2 then t1, t2 = t2, t1 end
        if t1 > tmin then tmin = t1 end
        if t2 < tmax then tmax = t2 end
        return tmax >= tmin
    end
    if not slab(o.X, d.X, hx) then return nil end
    if not slab(o.Y, d.Y, hy) then return nil end
    if not slab(o.Z, d.Z, hz) then return nil end
    if tmax < 0 then return nil end
    return tmin > 0 and tmin or nil
end

-- Parts that should not receive baked occlusion, or should not occlude.
local function materialName(material)
    if material == nil then return '' end
    local ok, name = pcall(function() return material.Name end)
    if ok and type(name) == 'string' then return name end
    -- Enum items stringify as "Enum.Material.Neon", so take the last segment.
    return tostring(material):match('([%w_]+)$') or ''
end

function A.participates(part)
    if part.transparency and part.transparency > .5 then return false end
    local material = materialName(part.material)
    if material == 'Water' then return false end
    if material == 'Neon' then return false end
    return true
end

-- Bounding-sphere prefilter. Tracing every part against every other part is
-- 400M box tests; a radius check first cuts the inner loop by two orders of
-- magnitude and changes no result, because anything outside the sample radius
-- could never have been hit.
function A.prepare(parts, radius)
    radius = radius or A.RADIUS
    local centers, bounds = {}, {}
    for i, part in ipairs(parts) do
        centers[i] = part.cf.Position
        bounds[i] = part.size.Magnitude * .5
    end
    local solid = {}
    for i, part in ipairs(parts) do solid[i] = A.participates(part) end
    local candidates = {}
    for i = 1, #parts do
        local list = {}
        local ci = centers[i]
        for j = 1, #parts do
            -- A part that receives no occlusion must not cast any either.
            if j ~= i and solid[j] then
                local reach = bounds[i] + bounds[j] + radius
                if (ci - centers[j]).Magnitude <= reach then
                    table.insert(list, j)
                end
            end
        end
        candidates[i] = list
    end
    return candidates
end

-- Trace one part. `parts` is an array of {cf, size, color, material, transparency},
-- `candidates` the prefiltered indices from A.prepare.
-- Returns factor (multiplier for the part's own colour) and bounce (colour bleed).
function A.trace(index, parts, candidates, opts)
    opts = opts or {}
    local radius = opts.radius or A.RADIUS
    local samples = opts.samples or A.SAMPLES
    local self = parts[index]
    local origin = self.cf.Position
    local dirs = A.directions(samples)
    local occluded, hitWeight = 0, 0
    local bounceR, bounceG, bounceB = 0, 0, 0
    local list = candidates[index]
    for _, dir in ipairs(dirs) do
        local nearest, nearestPart = radius, nil
        for _, other in ipairs(list) do
            local candidate = parts[other]
            local t = A.rayBox(origin, dir, candidate.cf, candidate.size)
            if t and t < nearest and t > A.CONTACT_EPSILON then
                nearest, nearestPart = t, candidate
            end
        end
        if nearestPart then
            -- Near hits occlude much more than distant ones: this is what makes
            -- the darkening read as contact shadow rather than a flat tint.
            local closeness = 1 - (nearest / radius)
            occluded += closeness * closeness
            local tint = nearestPart.color or self.color
            bounceR += tint.R * closeness
            bounceG += tint.G * closeness
            bounceB += tint.B * closeness
            hitWeight += closeness
        end
    end
    local occlusion = math.clamp(occluded / math.max(1, samples), 0, 1)
    local factor = 1 - A.STRENGTH * occlusion
    factor = math.max(A.FLOOR, factor)
    local bounce = self.color
    if hitWeight > 0 then
        local nr = bounceR / hitWeight
        local ng = bounceG / hitWeight
        local nb = bounceB / hitWeight
        bounce = rbx.Color3.new(nr, ng, nb)
    end
    return factor, bounce, occlusion
end

-- Bake every participating part. Returns an array of {index, factor, color}.
function A.bake(parts, opts)
    opts = opts or {}
    local candidates = A.prepare(parts, opts.radius or A.RADIUS)
    local out = {}
    for index = 1, #parts do
        local part = parts[index]
        if A.participates(part) then
            local factor, bounce, occlusion = A.trace(index, parts, candidates, opts)
            local base = part.color
            local blend = opts.bounce or A.BOUNCE
            local color = rbx.Color3.new(
                math.clamp((base.R * (1 - blend) + bounce.R * blend) * factor, 0, 1),
                math.clamp((base.G * (1 - blend) + bounce.G * blend) * factor, 0, 1),
                math.clamp((base.B * (1 - blend) + bounce.B * blend) * factor, 0, 1)
            )
            table.insert(out, {
                index = index, factor = factor, color = color, occlusion = occlusion,
                name = part.name, base = base,
            })
        end
    end
    return out
end

return A
