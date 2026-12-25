-- Put the baked world and the lighting preset into the built place.
-- Runs after `rojo build`, before the file is handed on. Verifies the parts are in the
-- file by reading the written place back, because that is the only proof that matters.
local fs=require('@lune/fs');local rbx=require('@lune/roblox')
local place=rbx.deserializePlace(fs.readFile('afterlight.rbxl'))
local ws=place:GetService('Workspace')
for _,c in ipairs(ws:GetChildren()) do c:Destroy() end
local world=rbx.deserializeModel(fs.readFile('baked/world.rbxm'))[1]
world.Parent=ws
local bakedLight=rbx.deserializeModel(fs.readFile('baked/lighting.rbxm'))[1]
local light=place:GetService('Lighting')
-- Technology is deliberately NOT copied: the baked Lighting is a fresh instance whose
-- default is Voxel, and the place file's Future lighting is what the reflections and
-- shadows are built on.
for _,name in ipairs({'ClockTime','Brightness','Ambient','OutdoorAmbient','EnvironmentDiffuseScale','EnvironmentSpecularScale','ExposureCompensation','GlobalShadows','FogEnd','FogStart','FogColor'}) do
    local ok,value=pcall(function() return bakedLight[name] end)
    if ok and value~=nil then pcall(function() light[name]=value end) end
end
for _,c in ipairs(bakedLight:GetChildren()) do c.Parent=light end
fs.writeFile('afterlight.rbxl',rbx.serializePlace(place))

-- Read the file back and count what a server would actually load.
local check=rbx.deserializePlace(fs.readFile('afterlight.rbxl'))
local cws=check:GetService('Workspace')
local parts=0
for _,d in ipairs(cws:GetDescendants()) do if d:IsA('BasePart') then parts+=1 end end
local scripts=0
for _,d in ipairs(check:GetDescendants()) do
    if d:IsA('Script') or d:IsA('ModuleScript') or d:IsA('LocalScript') then scripts+=1 end
end
local map=cws:FindFirstChild('Expressway')
local surfaces=map and map:FindFirstChild('Drive surfaces')
local slabs=0
if surfaces then for _,d in ipairs(surfaces:GetChildren()) do if d.Name=='Asphalt' then slabs+=1 end end end
print(string.format('read back: %d parts in Workspace, %d road slabs, Expressway=%s, %d scripts, %d lighting effects',
    parts, slabs, tostring(map~=nil), scripts, #check:GetService('Lighting'):GetChildren()))
assert(map,'the baked world is not in the file')
assert(slabs==184,'expected 184 asphalt slabs, found '..slabs)
assert(parts>3000,'only '..parts..' parts in the file')
