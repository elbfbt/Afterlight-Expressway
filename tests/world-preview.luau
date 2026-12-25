-- Evaluate the .rbxl's packaged procedural geometry with Roblox datatypes.
-- This tests/export geometry, not a live engine, character, graphics or network session.
local fs=require('@lune/fs');local luau=require('@lune/luau');local rbx=require('@lune/roblox');local serde=require('@lune/serde')
local game=rbx.deserializePlace(fs.readFile('afterlight.rbxl'))
local shared=game:GetService('ReplicatedStorage').Afterlight
local serv=game:GetService('ServerScriptService').Afterlight
local Road=require('../src/shared/Road')
local Traffic=luau.load(shared.Traffic.Source,{environment={script={Parent={Road='Road'}},require=function()return Road end}})()
local list={}
local function instance(class)
    local m={ClassName=class}
    function m:IsA(what) return what=='BasePart' end
    function m:SetAttribute(k,v) self[k]=v end
    function m:PivotTo(cf) self.PrimaryPart.CFrame=cf end
    table.insert(list,m);return m
end
local env={Instance={new=instance},Enum=rbx.Enum,Color3=rbx.Color3,CFrame=rbx.CFrame,Vector3=rbx.Vector3,Vector2=rbx.Vector2,UDim2=rbx.UDim2,PhysicalProperties=rbx.PhysicalProperties,workspace={FindFirstChildOfClass=function()return nil end,GetDescendants=function()return list end,SetAttribute=function()end}}
local function module(data,name,extra)
    local e=table.clone(env);for k,v in pairs(extra or {}) do e[k]=v end
    return luau.load(data.Source,{environment=e,debugName=name})()
end
local Frames=module(shared.Frames,'Frames',{script={Parent={Road='Road'}},require=function()return Road end})
local Models=module(shared.Models,'Models')
local light={}
local modules={Road=Road,Frames=Frames,Models=Models}
local fakeGame={GetService=function(_,str)
    if str=='Lighting' then return light end
    if str=='ReplicatedStorage' then return {WaitForChild=function()return {Road='Road',Frames='Frames',Models='Models'} end} end
    error(str)
end}
local rbxRandom={new=function(seed)
    local s=seed
    local function rnd() s=s*48271%2147483647;return s/2147483647 end
    return {NextNumber=function(_,a,b)return a+rnd()*(b-a) end,NextInteger=function(_,a,b)return a+math.floor(rnd()*(b-a+1))end}
end}
local Highway=module(serv.Highway,'Highway',{game=fakeGame,Random=rbxRandom,require=function(name)return modules[name] end})
local started=os.clock()
local surface=Highway.generate()
print(string.format('build took %.1f ms, %d instances', (os.clock()-started)*1000, #list))
local slabs={}
for _,p in ipairs(list) do if p.Parent==surface and p.Name=='Asphalt' then table.insert(slabs,p) end end
assert(#slabs==184)
local function hasSurface(s,x)
    local at=Frames.at(s,x).Position
    local i=math.floor(s/(Road.LENGTH/#slabs))+1
    for _,j in ipairs({i-1,i,i+1}) do
        local slab=slabs[(j-1)%#slabs+1]
        local localPos=slab.CFrame:PointToObjectSpace(at)
        local dir=slab.CFrame:VectorToObjectSpace(rbx.Vector3.yAxis)
        local delta=(slab.Size.Y/2-localPos.Y)/dir.Y
        local hit=localPos+dir*delta
        if math.abs(hit.X)<=slab.Size.X/2 and math.abs(hit.Z)<=slab.Size.Z/2 and math.abs(delta)<.40 then return true end
    end
    return false
end
local tested=0
for i=0,3300 do
    local s=Road.LENGTH*i/3301
    for _,x in ipairs({-20,-12,0,12,20}) do tested+=1;assert(hasSurface(s,x),string.format('Road gap at %.2f, %.1f',s,x)) end
end
print('PASS: constructed all '..#slabs..' asphalt slabs; '..tested..' surface probes across the closed road, including shoulders')
if table.find(require('@lune/process').args,'export') then
    local p=Frames.at(Road.START+38,.2)*rbx.CFrame.new(0,1.72,0)
    Models.visual({},'Afterlight',p,Models.Colors.body,1)
    local traffic=Traffic.seed(Road.START,34,1831)
    for _,c in ipairs(traffic) do Models.visual({},'AI',Frames.at(c.s,c.x)*rbx.CFrame.new(0,1.72,0),Models.Paints[c.paint],c.kind) end
    local out={}
    for _,o in ipairs(list) do
        if o.ClassName=='Part' and o.Transparency~=1 then
            table.insert(out,{name=o.Name,size={o.Size.X,o.Size.Y,o.Size.Z},cf={o.CFrame:GetComponents()},col={o.Color.R,o.Color.G,o.Color.B},em=o.Material==rbx.Enum.Material.Neon,mat=o.Material.Name,shape=(if o.Shape then o.Shape.Name else 'Block')})
        end
    end
    local cams={}
    -- chase camera matching the in-game spec: 15.5 studs back, 5.35 up, look 22 ahead
    for _,s in ipairs({Road.START+38,3140}) do
        local cf=Frames.at(s)
        local at=cf.Position+rbx.Vector3.new(0,2.1,0)
        local look=cf.Position+cf.LookVector*28+rbx.Vector3.new(0,2.45,0)
        local eye=at-cf.LookVector*23.5+rbx.Vector3.new(0,3.9,0)
        table.insert(cams,{eye={eye.X,eye.Y,eye.Z},look={look.X,look.Y,look.Z}})
    end
    do
        local cf=Frames.at(Road.START+150)
        local at=cf.Position
        local eye=at-cf.LookVector*62+rbx.Vector3.new(0,34,0)+cf.RightVector*30
        table.insert(cams,{eye={eye.X,eye.Y,eye.Z},look={at.X,at.Y+2,at.Z}})
    end
    fs.writeFile('/tmp/afterlight-scene.json',serde.encode('json',{objects=out,cameras=cams}))
    print('Exported '..#out..' parts from packaged world and vehicle modules')
end
