-- Read the built place back and check the baked world is real geometry in the right
-- places, not just a pile of parts at the origin.
local fs=require('@lune/fs');local rbx=require('@lune/roblox')
local Road=require('../src/shared/Road')
local place=rbx.deserializePlace(fs.readFile('afterlight.rbxl'))
local ws=place:GetService('Workspace')
local map=assert(ws:FindFirstChild('Expressway'),'no Expressway in Workspace')
local parts={}
for _,d in ipairs(ws:GetDescendants()) do if d:IsA('BasePart') then table.insert(parts,d) end end
local lo={math.huge,math.huge,math.huge};local hi={-math.huge,-math.huge,-math.huge}
local function pos(p)
    local ok,v=pcall(function() return p.CFrame.Position end)
    return if ok then v else nil
end
for _,p in ipairs(parts) do
    local v=pos(p)
    if v then
        lo[1]=math.min(lo[1],v.X);lo[2]=math.min(lo[2],v.Y);lo[3]=math.min(lo[3],v.Z)
        hi[1]=math.max(hi[1],v.X);hi[2]=math.max(hi[2],v.Y);hi[3]=math.max(hi[3],v.Z)
    end
end
print(string.format('bounds x %.0f..%.0f  y %.0f..%.0f  z %.0f..%.0f',lo[1],hi[1],lo[2],hi[2],lo[3],hi[3]))
local byName={}
for _,p in ipairs(parts) do byName[p.Name]=(byName[p.Name] or 0)+1 end
for _,n in ipairs({'Asphalt','Edge line','Lane dash','Noise wall lower','Jersey barrier','Lamp post','Skyline tower','Tunnel wall','Gantry rail','AFTERLIGHT EXPRESSWAY   /   START'}) do
    print(string.format('  %-34s %d',n,byName[n] or 0))
end
-- Slab 0 and slab 90 must sit on the road centreline at their own distance.
local surfaces=map:FindFirstChild('Drive surfaces')
local slabs={}
for _,d in ipairs(surfaces:GetChildren()) do if d.Name=='Asphalt' then table.insert(slabs,d) end end
local spacing=Road.LENGTH/184
local worst=0
for i=0,183,7 do
    local want=Road.sample((i+.5)*spacing)
    local got=slabs[i+1].CFrame.Position
    local wy=select(2,Road.sample((i+.5)*spacing))
    local wz=select(3,Road.sample((i+.5)*spacing))
    local d=rbx.Vector3.new(want,0,wz)-rbx.Vector3.new(got.X,0,got.Z)
    worst=math.max(worst,d.Magnitude)
end
print(string.format('  slab centreline drift vs Road.sample: %.2f studs',worst))
local light=place:GetService('Lighting')
print(string.format('  Lighting ClockTime %.2f Brightness %.2f FogEnd %d children %d',light.ClockTime,light.Brightness,light.FogEnd,#light:GetChildren()))
for _,c in ipairs(light:GetChildren()) do print('   - '..c.ClassName..' '..c.Name) end
assert(#parts>3000 and worst<1.5,'baked world looks wrong')
print('PASS: the place file contains the world')
