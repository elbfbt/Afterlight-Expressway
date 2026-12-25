-- Bake the static world offline.
-- Runs the real world generator (src/server/Highway.luau, Highway.generate) against
-- Lune's Roblox datatypes, then writes the resulting folder tree as a model file and
-- the lighting preset as a second one. tools/inject_world.luau puts both into the
-- built place, so the geometry is in the .rbxl and no script has to create it.
local fs=require('@lune/fs');local luau=require('@lune/luau');local rbx=require('@lune/roblox')
local Road=require('../src/shared/Road')

local light=rbx.Instance.new('Lighting')
local function sandbox(extra)
    local e={
        Instance=rbx.Instance, Enum=rbx.Enum, Color3=rbx.Color3, CFrame=rbx.CFrame,
        Vector3=rbx.Vector3, Vector2=rbx.Vector2, UDim2=rbx.UDim2, UDim=rbx.UDim,
        PhysicalProperties=rbx.PhysicalProperties, NumberRange=rbx.NumberRange,
        NumberSequence=rbx.NumberSequence, ColorSequence=rbx.ColorSequence,
        ColorSequenceKeypoint=rbx.ColorSequenceKeypoint, NumberSequenceKeypoint=rbx.NumberSequenceKeypoint,
        typeof=typeof, print=print, warn=warn, os=os,
    }
    for k,v in pairs(extra or {}) do e[k]=v end
    return e
end
-- Same generator as Roblox's Random so the scenery lands where the tests expect it.
local Random={new=function(seed)
    local s=seed
    local function rnd() s=s*48271%2147483647;return s/2147483647 end
    return {
        NextNumber=function(_,a,b) if a==nil then return rnd() end if b==nil then return a*rnd() end return a+rnd()*(b-a) end,
        NextInteger=function(_,a,b) return a+math.floor(rnd()*(b-a+1)) end,
    }
end}
local modules={Road=Road}
local function req(name) local m=modules[name];assert(m,'unknown module '..tostring(name));return m end
modules.Frames=luau.load(fs.readFile('src/shared/Frames.luau'),{debugName='Frames',environment=sandbox({script={Parent={Road='Road'}},require=req})})()
modules.Models=luau.load(fs.readFile('src/shared/Models.luau'),{debugName='Models',environment=sandbox({})})()
local game={GetService=function(_,str)
    if str=='Lighting' then return light end
    if str=='ReplicatedStorage' then return {WaitForChild=function() return {Road='Road',Frames='Frames',Models='Models'} end} end
    return {}
end}
local Highway=luau.load(fs.readFile('src/server/Highway.luau'),{debugName='Highway',environment=sandbox({game=game,Random=Random,require=req})})()
local surface=Highway.generate()
local map=surface.Parent
local count=#map:GetDescendants()
fs.writeDir('baked')
fs.writeFile('baked/world.rbxm',rbx.serializeModel({map}))
fs.writeFile('baked/lighting.rbxm',rbx.serializeModel({light}))
print(string.format('baked %d instances into baked/world.rbxm, %d lighting effects',count,#light:GetChildren()))
