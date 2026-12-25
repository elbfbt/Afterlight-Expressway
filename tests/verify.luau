local fs = require('@lune/fs')
local luau = require('@lune/luau')
local rbx = require('@lune/roblox')
local Road=require('../src/shared/Road')
local Pack = require('../src/shared/Packets')
local function loadHandling()
    local tuning=luau.load(fs.readFile('src/shared/Tuning.luau'),{debugName='Tuning'})()
    return luau.load(fs.readFile('src/shared/Handling.luau'),{
        debugName='Handling',
        environment={script={Parent={Tuning=tuning}},require=function(module)
            assert(module==tuning)
            return tuning
        end},
    })()
end
local H=loadHandling()
local function pure(name)
    return luau.load(fs.readFile('src/shared/'..name..'.luau'),{debugName=name,environment={script={Parent={Road='Road'}},require=function(a) assert(a=='Road');return Road end}})()
end
local T=pure('Traffic');local S=pure('Sprint')
local function close(a,b,e) return math.abs(a-b)<(e or 1e-6) end
for i=0,5000 do
    local s=Road.LENGTH*i/5001
    local x,y,z,dx,dz,bank,grade=Road.sample(s)
    assert(close(dx^2+dz^2,1) and bank>=0 and bank<=.116 and math.abs(grade)<.022)
    for l=-1,1 do
        local want=l*Road.LANE
        local p,offset=Road.project(x-dz*want,z+dx*want)
        assert(close(Road.delta(p,s),0,.001) and close(offset,want,.001),string.format('Projection error %.1f %.1f',p,s))
    end
end
for _,s in ipairs({0,Road.STRAIGHT,Road.STRAIGHT+math.pi*Road.RADIUS,2*Road.STRAIGHT+math.pi*Road.RADIUS}) do
    local x1,y1,z1=Road.sample(s-.001);local x2,y2,z2=Road.sample(s+.001)
    assert(math.sqrt((x2-x1)^2+(y2-y1)^2+(z2-z1)^2)<.0022)
end
print('PASS: 5,001 road samples, left/centre/right projection, and closed-lap seam continuity')
local load=H.spring(35.04/H.SPRING,0,1)
assert(close(load,35.04));assert(H.spring(.25,4,1)==0);assert(H.spring(8,-80,1)==105)
assert(math.abs(H.steering(1,205))<math.abs(H.steering(1,20))*.20)
local fl,ft,use=H.grip(70,70,45,1.11)
assert(use>1 and fl<70 and ft<70 and math.sqrt(fl^2+ft^2)<=45*1.11)
for _,a in ipairs({-120,-20,0,20,120}) do
    for _,b in ipairs({-120,-20,0,20,120}) do
        local x,y=H.grip(a,b,25,1.11)
        assert(x*a>=0 and y*b>=0 and math.sqrt(x^2+y^2)<=27.75+1e-6)
    end
end
local gear,rpm=H.gear(1,103,1,0);assert(gear==2 and rpm<6900)
gear,rpm=H.gear(4,27,0,.9);assert(gear==3)
print('PASS: suspension, steering fade, automatic gear changes and combined-grip force limits')
local cars=T.seed(Road.START,34,1831)
local second=T.seed(Road.START,34,1831)
assert(#cars==34 and cars[1].s==second[1].s and cars[34].v==second[34].v)
local braking,moving=false,false
for i=1,1600 do
    T.step(cars,.05,(Road.START+i*4.25)%Road.LENGTH,0,54)
    for _,c in ipairs(cars) do
        assert(c.s>=0 and c.s<Road.LENGTH and c.x>=-12.01 and c.x<=12.01 and c.v>=0 and c.lane>=1 and c.target<=3)
        braking=braking or c.brake;moving=moving or c.signal~=0
    end
end
assert(braking and moving)
assert(T.contact(100,0,145,0,130,0,133,0,7,5))
assert(not T.contact(100,7,145,7,130,0,133,0,7,5))
assert(T.contact(Road.LENGTH-10,0,7,0,2,1,3,1,4,5))
local p=Pack.encode(cars);assert(buffer.len(p)==34*9);local q=Pack.decode(p)
for i,c in ipairs(q) do assert(c.id==cars[i].id and math.abs(c.s-cars[i].s)<=.063 and c.brake==cars[i].brake and c.signal==cars[i].signal) end
print('PASS: seeded traffic, following/braking, lane shifts, swept contact/wraparound, compact packet round-trip')
local run=S.new(0,1);S.go(run,0)
assert(not S.update(run,2,2000,true))
assert(not S.update(run,3,60,false) and run.progress==Road.START)
for step=1,136 do S.update(run,step*.55,55,true) end
assert(run.mode=='finish' and run.best>0 and run.reason=='New personal best')
print('PASS: checkpoint order, rejected large jumps and off-road increments, finish and personal best')
local count=0
local function inspect(root)
    for _,n in ipairs(fs.readDir(root)) do
        local f=root..'/'..n
        if fs.isDir(f) then inspect(f)
        elseif n:match('%.luau$') then assert(#luau.compile(fs.readFile(f))>0,f);count+=1 end
    end
end
inspect('src');assert(count==22,count)
local place=rbx.deserializePlace(fs.readFile('afterlight.rbxl'))
local sh=place:GetService('ReplicatedStorage').Afterlight;assert(sh.Handling and sh.Packets and sh.AudioAssets and sh.Tuning)
local client=place:GetService('StarterPlayer').StarterPlayerScripts.Afterlight
assert(client.InputActions and client.DebugOverlay)
assert(place:GetService('ServerScriptService').Afterlight.Main:IsA('Script'))
assert(client.Main:IsA('LocalScript'))
assert(close(place:GetService('Workspace').Gravity,35.04,1e-4))
assert(place:GetService('Workspace').PlayerScriptsUseInputActionSystem.Name=='Enabled')
print('PASS: all source scripts compile; packaged place deserializes with correct services, gravity and IAS opt-in')
