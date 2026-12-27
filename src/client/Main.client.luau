local Players=game:GetService('Players');local Rep=game:GetService('ReplicatedStorage');local Run=game:GetService('RunService')
local UIS=game:GetService('UserInputService')
local S=Rep:WaitForChild('Afterlight');local Road=require(S.Road);local Frames=require(S.Frames);local Models=require(S.Models);local Pack=require(S.Packets);local H=require(S.Handling)
local Hud=require(script.Parent:WaitForChild('Hud'));local Drive=require(script.Parent:WaitForChild('Drive'))
local Audio=require(script.Parent:WaitForChild('Audio'));local Look=require(script.Parent:WaitForChild('Look'))
local Camera=require(script.Parent:WaitForChild('Camera'))
local CameraFeel=require(S.CameraFeel)
local Headlights=require(script.Parent:WaitForChild('Headlights'))
local DebugOverlay=require(script.Parent:WaitForChild('DebugOverlay'))
local net=S:WaitForChild('Network');local command=net:WaitForChild('Command');local notice=net:WaitForChild('Notice');local feed=net:WaitForChild('Traffic')
local player=Players.LocalPlayer
-- Fail-safe view first: aim the camera down the road before anything else runs, so a
-- later failure still leaves the player looking at the map instead of a void.
do
    local cam=workspace.CurrentCamera
    if cam then
        local ok,cf=pcall(function() return Frames.at(Road.START+40)*CFrame.new(0,7.5,0) end)
        cam.CameraType=Enum.CameraType.Scriptable
        cam.CFrame=if ok then cf else CFrame.new(0,60,0)
    end
end
-- The chassis is made by the server once it spawns the car. If it never lands, keep the
-- client alive on a stand-in core so the world, HUD and inputs still work.
local standIn=false
local chassisFolder=workspace:WaitForChild('PlayerChassis',20)
local chassisModel=chassisFolder and chassisFolder:WaitForChild('Coupe_'..player.UserId,20)
local body=chassisModel and chassisModel:WaitForChild('Chassis',20)
if not body then
    standIn=true
    warn('Afterlight: chassis never arrived; using a stand-in core so the view still works')
    body=Instance.new('Part')
    body.Name='Chassis';body.Size=Vector3.new(2,1,4.5);body.Transparency=1
    body.Anchored=true;body.CanCollide=false;body.CanQuery=false;body.CanTouch=false
    body.CFrame=Frames.at(Road.START)*CFrame.new(0,2.28,0)
    body.Parent=workspace
end
local surfaces=workspace:WaitForChild('Expressway'):WaitForChild('Drive surfaces')
local display=Instance.new('Folder');display.Name='Local vehicles';display.Parent=workspace
local carTemplates=S:WaitForChild('CarTemplates',12)
local function templateOf(name)
    if not carTemplates then return nil end
    local t=carTemplates:FindFirstChild(name)
    return if t and t:IsA('Model') and #t:GetChildren()>0 then t else nil
end
-- Uploaded packages keep whatever transform they were authored with, which can leave the
-- car thousands of studs from its chassis. Measure the clone, re-centre it on its own
-- bounding box, and reject anything that is not car sized.
local function normalise(m,name)
    local list={}
    for _,d in ipairs(m:GetDescendants()) do if d:IsA('BasePart') then table.insert(list,d) end end
    if #list==0 then m:Destroy();return nil,'no parts' end
    local lo=list[1].Position-list[1].Size/2
    local hi=list[1].Position+list[1].Size/2
    for _,d in ipairs(list) do
        local q,h=d.Position,d.Size/2
        lo=Vector3.new(math.min(lo.X,q.X-h.X),math.min(lo.Y,q.Y-h.Y),math.min(lo.Z,q.Z-h.Z))
        hi=Vector3.new(math.max(hi.X,q.X+h.X),math.max(hi.Y,q.Y+h.Y),math.max(hi.Z,q.Z+h.Z))
    end
    local size=hi-lo
    local length=math.max(size.X,size.Z)
    local width=math.min(size.X,size.Z)
    if length<8 or length>42 or width<2 or width>22 or size.Y<1 or size.Y>14 then
        m:Destroy()
        return nil,string.format('size %.1f x %.1f x %.1f is not a car',size.X,size.Y,size.Z)
    end
    local centre=(lo+hi)/2
    local pivot=CFrame.new(centre)
    local rec={model=m,body={},glass={},wheels={},localCF={},lift=centre.Y-lo.Y}
    for _,d in ipairs(list) do
        rec.localCF[d]=pivot:ToObjectSpace(d.CFrame)
        if d.Name:find('Wheel') then table.insert(rec.wheels,d)
        elseif d.Name:find('Glass') then table.insert(rec.glass,d);d.Reflectance=.18
        else table.insert(rec.body,d);d.Reflectance=.10 end
    end
    if #rec.body==0 then m:Destroy();return nil,'no body parts' end
    m.Name=name
    m.PrimaryPart=rec.body[1]
    m.Parent=display
    return rec
end
-- A mesh that fails to fetch renders as nothing at all, which looks exactly like a missing
-- car, so the uploaded car is only trusted once its parts report a successful fetch.
local function meshLoads(model)
    local ok=true
    local called,err=pcall(function()
        ContentProvider:PreloadAsync(model:GetDescendants(),function(_,status)
            if status~=Enum.AssetFetchStatus.Success then ok=false end
        end)
    end)
    if not called then
        warn('Afterlight FALLBACK: mesh preload failed for '..model.Name..'; using the built model: '..tostring(err))
        return false
    end
    return ok
end
-- One clone of an uploaded car model, split so the wheels can spin and steer. A package
-- whose meshes do not fetch is invisible but the server still collides with it, which is
-- how a player ends up hitting "an invisible something": so a name is only ever served
-- from its mesh once that mesh has proved it loads, and the built model covers the rest.
local meshOk={}
local function spawnCar(name)
    local tpl=templateOf(name)
    if not tpl then
        warn('Afterlight FALLBACK: no uploaded template for '..name..'; trying the built traffic model')
        return nil
    end
    if meshOk[name]==nil then
        local probe=tpl:Clone()
        meshOk[name]=meshLoads(probe)
        probe:Destroy()
        if not meshOk[name] then
            warn('Afterlight FALLBACK: '..name..' mesh did not load; traffic will use the built model')
        end
    end
    if not meshOk[name] then return nil end
    local rec,why=normalise(tpl:Clone(),name)
    if not rec then
        warn('Afterlight FALLBACK: uploaded template for '..name..' was unusable ('..tostring(why)..'); trying the built traffic model')
    end
    return rec
end
local function placeCar(rec,root)
    for _,d in ipairs(rec.body) do d.CFrame=root*rec.localCF[d] end
    for _,d in ipairs(rec.glass) do d.CFrame=root*rec.localCF[d] end
    for _,d in ipairs(rec.wheels) do d.CFrame=root*rec.localCF[d] end
end
local Assets=require(S.Assets)
local garageList=Assets.CarOrder
local carIndex=1
local playerCar=nil
local playerVisual,parts
local h,d,debugOverlay
local carSerial=0
local function wearCar(name)
    carSerial+=1
    local serial=carSerial
    if playerCar then playerCar.model:Destroy();playerCar=nil end
    if playerVisual then playerVisual:Destroy();playerVisual=nil end
    local prof=Assets.profile(name)
    if d and prof then d.prof=prof end
    -- Something on screen this frame, always: our own coupe needs no assets at all.
    playerVisual,parts=Models.visual(display,'Afterlight coupe',body.CFrame,Models.Colors.body,1,2.28)
    local tpl=templateOf(name)
    if tpl then
        local rec,why=normalise(tpl:Clone(),name)
        if rec then
            local loads=meshLoads(rec.model)
            if serial~=carSerial then rec.model:Destroy();return end
            if loads then
                if playerVisual then playerVisual:Destroy() end
                playerVisual=nil
                playerCar=rec
                parts={tail={},signals={},wheels={},wheelBases={}}
                print(string.format('Afterlight client: car %s on the uploaded mesh (%d body parts)',name,#rec.body))
            else
                rec.model:Destroy()
                warn('Afterlight FALLBACK: the car mesh for '..name..' did not load; showing the built coupe')
            end
        else
            warn('Afterlight FALLBACK: car template unusable ('..tostring(why)..'); showing the built coupe')
        end
    else
        warn('Afterlight FALLBACK: no usable uploaded template for '..name..'; showing the built coupe')
    end
    local prof2=prof
    if playerCar and playerCar.body[1] then
        local smoke=Instance.new('ParticleEmitter')
        smoke.Name='Tyre smoke'
        smoke.Enabled=false
        smoke.Rate=90
        smoke.Lifetime=NumberRange.new(.55,1.1)
        smoke.Speed=NumberRange.new(3,7)
        smoke.SpreadAngle=Vector2.new(28,28)
        smoke.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,1.2),NumberSequenceKeypoint.new(1,4.6)})
        smoke.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.55),NumberSequenceKeypoint.new(1,1)})
        smoke.Color=ColorSequence.new(Color3.fromRGB(196,196,200))
        smoke.LightEmission=.05
        smoke.LightInfluence=.6
        smoke.Acceleration=Vector3.new(0,6,0)
        smoke.Rotation=NumberRange.new(0,360)
        smoke.RotSpeed=NumberRange.new(-40,40)
        smoke.Parent=playerCar.body[1]
        if h then h.smoke=smoke end
    end
    if h and prof2 then
        -- the milestone box is a Frame; its text lives in the label inside it
        Hud.show(h,string.format('%s   %d KM/H',string.upper(name),prof2.top),1.6,false)
    end
end
h=Hud.new(player,command)
-- Each setup step is isolated: one failure must never take the view down with it.
local function stage(name,fn)
    local ok,err=pcall(fn)
    if not ok then warn('Afterlight client: '..name..' failed: '..tostring(err)) end
    return ok
end
stage('drive',function() d=Drive.new(body,surfaces) end)
stage('car',function() wearCar(garageList[1]) end)
stage('debug',function() debugOverlay=DebugOverlay.new(player,function() return d end) end)
h.onCar=function()
    carIndex=carIndex%#garageList+1
    stage('car',function() wearCar(garageList[carIndex]) end)
end
if standIn then
    -- Never leave the player staring at a still frame without saying why.
    Hud.banner(h,'CAR FAILED TO LOAD - WAITING FOR THE SERVER')
    task.spawn(function()
        for _=1,120 do
            local folder=workspace:FindFirstChild('PlayerChassis')
            local model=folder and folder:FindFirstChild('Coupe_'..player.UserId)
            local real=model and model:FindFirstChild('Chassis')
            if real then
                body=real;standIn=false
                if d then d.core=body;d.accumulator=0 end
                Hud.banner(h,nil)
                stage('car',function() wearCar(garageList[carIndex]) end)
                print('Afterlight client: the real chassis arrived, view handed over')
                return
            end
            task.wait(.5)
        end
    end)
end
-- Audio and the lighting preset are built AFTER the car and the view are running: if
-- either of them ever throws, the result is a log line, never a client without a car.
local audio=nil
local camPos,lastLook,currentComfort=nil,nil,0
local camOrbit=Camera.new()
-- Volumetric-looking beams: a Beam for the cone, a SpotLight for real illumination.
local headlights=nil
pcall(function() headlights=Headlights.new(playerVisual and playerVisual.PrimaryPart or body) end)
local lastMode=nil
local playerSerial=-1
local ai={}
local packetTime=0
local frameDt=1/60
local chamber=RaycastParams.new();chamber.FilterType=Enum.RaycastFilterType.Include;chamber.FilterDescendantsInstances={surfaces};chamber.RespectCanCollide=true
local weather=Instance.new('Part');weather.Name='Weather';weather.Size=Vector3.new(220,1,220);weather.Transparency=1
weather.CanCollide=false;weather.CanQuery=false;weather.CanTouch=false;weather.Anchored=true;weather.Parent=workspace
local preset='dusk'
local function clamp255(v) return math.clamp(v,0,1) end
local damage={front=0,rear=0}
local function crumple(side,force)
    if damage[side]>=3 then return end
    damage[side]+=1
    local front=side=='front'
    local names=if front then {['Front bumper']=1,Splitter=1,['Front plate']=1,Grille=1} else {['Rear bumper']=1,Diffuser=1,['Rear valance']=1}
    if not playerVisual then return end
    for _,part in ipairs(playerVisual:GetDescendants()) do
        if part:IsA('BasePart') and names[part.Name] then
            local squash=math.clamp(force/140,.25,1)
            part.Size=part.Size*Vector3.new(1-.06*squash,1-.14*squash,1-.10*squash)
            part.CFrame=part.CFrame*CFrame.new(0,-.05*squash,(if front then .10 else -.10)*squash)*CFrame.Angles((if front then .10 else -.10)*squash,0,0)
        end
    end
end
local function wipe()
    for _,q in pairs(ai) do q.model:Destroy() end
    ai={};packetTime=0
    camPos,lastLook,currentComfort=nil,nil,0
end
-- A hard cap on concurrent traffic meshes keeps the draw cost bounded on an iPad:
-- 14 licensed cars at about 20k triangles each is roughly 280k triangles of traffic.
local MAX_VISIBLE=14
local function trafficCar(car)
    -- spread the whole garage across the road, deterministic per car
    local name=garageList[1+((car.id*7+(car.paint or 1)*3) % #garageList)]
    return spawnCar(name) or spawnCar(garageList[1])
end
local function modelAt(car)
    local p=Frames.at(car.s,car.x)*CFrame.new(0,1.72,0)
    local rec=trafficCar(car)
    if rec then
        for _,part in ipairs(rec.body) do part.Color=Models.Paints[car.paint] or Models.Paints[1] end
        placeCar(rec,p)
        return {model=rec.model,rec=rec,props={tail={},signals={}},audio=nil,mesh=true,s=car.s,x=car.x,xSpeed=0,last=0,desired=car,seen=os.clock(),state=0}
    end
    warn('Afterlight FALLBACK: uploaded traffic mesh unavailable; using the Part-built model for traffic '..car.id)
    local visual,cols=Models.visual(display,'Traffic '..car.id,p,Models.Paints[car.paint] or Models.Paints[1],car.kind)
    return {model=visual,props=cols,audio=nil,s=car.s,x=car.x,xSpeed=0,last=0,desired=car,seen=os.clock(),state=0}
end
feed.OnClientEvent:Connect(function(packet,stamp,serial)
    if serial<playerSerial or (serial==playerSerial and stamp<=packetTime) then return end
    if serial~=playerSerial then playerSerial=serial;wipe() end
    packetTime=stamp
    local ownS=Road.project(body.Position.X,body.Position.Z)
    local visible=0
    for _ in pairs(ai) do visible+=1 end
    for _,car in ipairs(Pack.decode(packet)) do
        local q=ai[car.id]
        if not q and math.abs(Road.delta(car.s,ownS))<560 and visible<MAX_VISIBLE then
            q=modelAt(car);ai[car.id]=q;visible+=1
        end
        if q then
            if q.last>0 then q.xSpeed=math.clamp((car.x-q.desired.x)/math.max(.06,stamp-q.last),-8,8) end
            q.desired,q.last,q.seen=car,stamp,os.clock()
        end
    end
end)
notice.OnClientEvent:Connect(function(kind,value,side)
    if kind=='bump' then
        local speed=math.max(0,value or 0)
        d.bump=math.max(d.bump,.68+clamp255(speed/110)*.45)
        currentComfort=math.min(1.3,.3+speed/70)
        h.tumble=math.min(1,.45+speed/120)
        if not body.Anchored then
            local fast=math.max(0,body.AssemblyLinearVelocity:Dot(body.CFrame.LookVector))
            local loss=math.min(fast*.42, 9+speed*.5)
            body:ApplyImpulse(-body.CFrame.LookVector*(loss*body.AssemblyMass))
        end
        crumple(side or 'front',speed*3)
        local sprint=player:GetAttribute('Mode')=='sprint'
        Hud.show(h,if sprint then 'CONTACT   +2.0 s' else 'CONTACT',1.35,true)
        Audio.one(audio.bump,.28+clamp255(speed/110)*.65,.87)
    elseif kind=='nearmiss' then
        local combo=value or 1
        Hud.show(h,'NEAR MISS  x'..combo,1.0,false)
    elseif kind=='reset' then
        Hud.show(h,'Back to the start',1.5,true)
    elseif kind=='checkpoint' then
        Hud.show(h,'CHECKPOINT  '..(player:GetAttribute('Checkpoints') or ''),.94,false)
        Audio.one(audio.gate,.45,1)
    elseif kind=='finish' then
        Hud.show(h,player:GetAttribute('RunNote') or 'Run complete',3.2,false)
        Audio.one(audio.gate,.64,1.16)
    end
end)
-- Prototype fallback: PreSimulation is frame-based. A production fixed-physics
-- build should move this callback to BindToSimulation with UseFixedSimulation enabled.
Run.PreSimulation:Connect(function(dt)
    local g,b,t=Hud.read(h)
    if h.input then
        local pressed=h.input.pressed
        if d then
            if pressed.shiftUp then Drive.shiftUp(d) end
            if pressed.shiftDown then Drive.shiftDown(d) end
            if pressed.abs then Drive.toggleAssist(d,'abs') end
            if pressed.tc then Drive.toggleAssist(d,'tc') end
            if pressed.stability then Drive.toggleAssist(d,'stability') end
            if pressed.steering then Drive.toggleAssist(d,'steering') end
        end
        if pressed.debug and debugOverlay then debugOverlay:toggle() end
    end
    if body.CFrame.UpVector.Y < .32 and not body.Anchored then b=1;g=0 end
    if d then Drive.update(d,dt,g,b,t) end
end)
local function smooth(a,b,tau,dt) return a+(b-a)*(1-math.exp(-dt*tau)) end
local function updateTraffic(dt,now)
    local ownS=Road.project(body.Position.X,body.Position.Z)
    for id,q in pairs(ai) do
        local v=q.desired
        local gap=math.abs(Road.delta(q.s,ownS))
        if os.clock()-q.seen>1.4 or gap>800 then
            q.model:Destroy();ai[id]=nil
        else
            local since=math.clamp(now-q.last,0,.36)
            local target=(v.s+v.v*since)%Road.LENGTH
            q.s=(q.s+v.v*dt + Road.delta(target,q.s)*(1-math.exp(-dt*7)))%Road.LENGTH
            q.x=smooth(q.x,v.x+q.xSpeed*since,9,dt)
            local turn=-math.atan2(q.xSpeed,math.max(v.v,20))
            local root=Frames.at(q.s,q.x)*CFrame.new(0,1.72,0)*CFrame.Angles(0,turn,0)
            if q.rec then
                root=Frames.at(q.s,q.x)*CFrame.new(0,q.rec.lift,0)*CFrame.Angles(0,turn,0)
                placeCar(q.rec,root)
                -- LOD: far cars drop glass and wheels, invisible at that range
                local far=gap>260
                for _,part in ipairs(q.rec.glass) do part.Transparency=(if far then 1 else 0) end
                for _,part in ipairs(q.rec.wheels) do part.Transparency=(if far then 1 else 0) end
            else
                q.model:PivotTo(root)
            end
            local blink=v.signal~=0 and math.floor(now*2.2)%2==0
            local state=(if v.brake then 4 else 0)+(if blink then (if v.signal<0 then 1 else 2) else 0)
            if state~=q.state then
                q.state=state
                for _,p in ipairs(q.props.tail) do p.Color=if v.brake then Models.Colors.stop else Models.Colors.tail end
                for i,p in ipairs(q.props.signals) do
                    local active=blink and ((i==1 and v.signal<0) or (i==2 and v.signal>0))
                    p.Color=if active then Models.Colors.orange else Models.Colors.dark
                    p.Material=if active then Enum.Material.Neon else Enum.Material.SmoothPlastic
                end
            end
            if gap<170 and not q.audio then q.audio=Audio.pass(q.model.PrimaryPart or q.model) end
            if q.audio then q.audio.Volume=if gap<190 then .30 else 0;q.audio.PlaybackSpeed=.7+v.v/170 end
        end
    end
end
local function viewFrame(rawDt)
    local dt=math.min(rawDt,.05)
    frameDt+=dt
    if h.night~=(preset=='night') then
        local ok,name=pcall(Look.apply,if h.night then 'night' else 'dusk')
        if ok then preset=name end
        pcall(Look.rain,weather,h.night)
    end
    weather.CFrame=CFrame.new(workspace.CurrentCamera.CFrame.Position+Vector3.new(0,52,0))
    local hood=h.camera=='hood'
    local cf=body.CFrame
    if h.smoke then
        local slip=math.abs(d.skid)
        h.smoke.Enabled=slip>0.35
        if h.smoke.Enabled then h.smoke.Rate=40+slip*140 end
    end
    if playerCar then
        local root=cf*CFrame.new(0,playerCar.lift-2.28,0)
        for _,part in ipairs(playerCar.body) do part.CFrame=root*playerCar.localCF[part] end
        for _,part in ipairs(playerCar.glass) do part.CFrame=root*playerCar.localCF[part] end
        for _,wheel in ipairs(playerCar.wheels) do
            local base=playerCar.localCF[wheel]
            local front=base.Position.Z<0
            wheel.CFrame=root*base*CFrame.Angles(0,if front then -d.actual else 0,0)*CFrame.Angles(d.spin,0,0)
        end
    elseif playerVisual and parts then
        playerVisual:PivotTo(cf)
        for i,cluster in ipairs(parts.wheels) do
            local offset=parts.wheelBases[i]
            local wc=cf*CFrame.new(offset.X,d.wheels[i],offset.Z)*CFrame.Angles(0,if i<3 then -d.actual else 0,0)*CFrame.Angles(d.spin,0,0)
            for _,wheel in ipairs(cluster) do wheel.CFrame=wc end
        end
    end
    if parts then
        for _,lamp in ipairs(parts.tail) do lamp.Color=if d.brake>.12 or d.bump>.3 then Models.Colors.stop else Models.Colors.tail end
    end
    local cam=workspace.CurrentCamera
    if cam then
        cam.CameraType=Enum.CameraType.Scriptable
        local ratio=clamp255(math.abs(d.v)/228)
        local stick=nil
        if UIS.GamepadEnabled then
            for _,obj in ipairs(UIS:GetGamepadState(Enum.UserInputType.Gamepad1)) do
                if obj.KeyCode==Enum.KeyCode.Thumbstick2 then stick=obj.Position end
            end
        end
        Camera.orbit(camOrbit,dt,stick)
        local worldUp=Vector3.yAxis
        local camTarget,lookTarget,upVector=Camera.solve(camOrbit,cf,hood,ratio,chamber)
        if lastMode~=h.camera or not camPos or (camTarget-camPos).Magnitude>42 then
            camPos,lastLook,lastMode=camTarget,lookTarget,h.camera
        else
            camPos=smooth(camPos,camTarget,if hood then 26 else 13,dt)
            lastLook=smooth(lastLook,lookTarget,if hood then 23 else 12,dt)
        end
        currentComfort=math.max(0,currentComfort-dt*3.1)
        h.tumble=math.max(0,(h.tumble or 0)-dt*1.35)
        local shake=currentComfort*.9+h.tumble
        local offset=Vector3.zero
        if h.motion and shake>0 then
            offset=cf.RightVector*(math.sin(os.clock()*61)*.20*shake)+worldUp*(math.sin(os.clock()*47)*.13*shake)
        end
        -- Speed and kerb impact shake: what actually sells velocity is the frame
        -- moving slightly at 200 studs/s, not the FOV alone.
        if h.motion then
            local vibe=CameraFeel.shake(os.clock(),math.abs(d.v),d.bump)
            offset=offset+cf.RightVector*vibe.X+worldUp*vibe.Y
        end
        local base=CFrame.lookAt(camPos+offset,lastLook,upVector)
        if h.tumble>0 then
            base=base*CFrame.Angles(math.sin(os.clock()*37)*.07*h.tumble,0,math.sin(os.clock()*29)*.11*h.tumble)
        end
        cam.CFrame=base
        cam.Focus=CFrame.new(lastLook)
        if headlights then
            pcall(function()
                Headlights.apply(headlights,Headlights.config(math.abs(d.v),if h.night then 1 else .35))
            end)
        end
        cam.FieldOfView=smooth(cam.FieldOfView,
            CameraFeel.fieldOfView(if hood then 60 else 50,CameraFeel.ratio(math.abs(d.v),228),if hood then 9 else 13),6,dt)
    end
    updateTraffic(dt,workspace:GetServerTimeNow())
    if debugOverlay then debugOverlay:update(d) end
    Hud.speedLines(h,clamp255((math.abs(d.v)-95)/130),dt)
    if frameDt>.05 then
        frameDt=0;Hud.update(h,d,Road,H,dt)
        if audio then Audio.update(audio,d,hood) end
    end
end
-- Bound after everything it needs is in place, and wrapped so one bad frame can never
-- stop the view from running: the camera is the one thing that must never die.
local viewFails,viewNextWarn=0,0
Run:BindToRenderStep('AfterlightView',Enum.RenderPriority.Camera.Value+1,function(rawDt)
    local ok,err=pcall(viewFrame,rawDt)
    if ok then return end
    viewFails+=1
    local now=os.clock()
    -- A bad frame must not warn every frame: the first failure is reported at once, then at
    -- most one line every ten seconds, each carrying the running count.
    if viewFails==1 or now>=viewNextWarn then
        viewNextWarn=now+10
        warn(string.format('Afterlight client: view step failed (%d so far): %s',viewFails,tostring(err)))
    end
end)
print('Afterlight client: view running')
-- Only now, with the car built and the camera bound, do the optional layers start. Each
-- one is isolated: a sound or a lighting effect can fail without taking anything with it.
stage('preset',function() preset=Look.apply('dusk') end)
stage('audio',function() audio=Audio.new((playerVisual and playerVisual.PrimaryPart) or body) end)
print('Afterlight client: boot complete - car, view, preset, audio')
