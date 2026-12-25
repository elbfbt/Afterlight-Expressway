local Players=game:GetService('Players');local Rep=game:GetService('ReplicatedStorage');local Run=game:GetService('RunService');local Ph=game:GetService('PhysicsService')
local S=Rep:WaitForChild('Afterlight');local Road=require(S.Road);local Frames=require(S.Frames);local Traffic=require(S.Traffic);local Pack=require(S.Packets);local Sprint=require(S.Sprint);local Models=require(S.Models)
local Highway=require(script.Parent.Highway)
Players.CharacterAutoLoads=false
local Uploaded=require(script.Parent.UploadedAssets)
Highway.build()
-- Car templates and the asset check run after the world exists, in the background, so a
-- slow fetch can never hold up the join. Clients wait for the folder and fall back.
task.spawn(function()
do
    local Assets=require(S.Assets)
    local folder=Instance.new('Folder');folder.Name='CarTemplates';folder.Parent=S
    local function merge(name,ids)
        local out=Instance.new('Model');out.Name=name;out.Parent=folder
        for _,entry in ipairs(ids) do
            local part=Uploaded.model(entry[2],entry[1])
            if part then
                -- Keep the complete imported Model intact. Reparenting only BaseParts
                -- loses nested transforms and destroys SurfaceAppearance children.
                local transforms={}
                for _,d in ipairs(part:GetDescendants()) do
                    if d:IsA('BasePart') then
                        table.insert(transforms,{part=d,cframe=d.CFrame})
                    end
                end
                part.Parent=out
                for _,transform in ipairs(transforms) do
                    transform.part.CFrame=transform.cframe
                end
            else
                warn('Afterlight FALLBACK: '..name..' '..entry[1]..' asset '..entry[2]..' did not load; the template is incomplete and may use the Part-built car')
            end
        end
        return out
    end
    for _,name in ipairs(Assets.CarOrder) do
        local body,glass,wheels=Assets.carParts(name)
        if body and glass and wheels then
            merge(name,{{'Body',body[1]},{'Glass',glass[1]},{'Wheel',wheels[1]}})
        else
            warn('Afterlight FALLBACK: '..name..' is missing one or more mesh asset IDs; the Part-built car will be used')
        end
    end
end
local okAssets,failedAssets=Uploaded.verifyAll()
if #failedAssets>0 then
    warn('Afterlight: '..#failedAssets..' uploaded assets did not resolve: '..table.concat(failedAssets,', '))
else
    print('Afterlight: all '..okAssets..' uploaded assets resolved')
end
end)
local cars=Instance.new('Folder');cars.Name='PlayerChassis';cars.Parent=workspace
pcall(Ph.RegisterCollisionGroup,Ph,'DriverCars')
Ph:CollisionGroupSetCollidable('DriverCars','DriverCars',false)
local net=Instance.new('Folder');net.Name='Network'
local command=Instance.new('RemoteEvent');command.Name='Command';command.Parent=net
local event=Instance.new('RemoteEvent');event.Name='Notice';event.Parent=net
local snapshots=Instance.new('UnreliableRemoteEvent');snapshots.Name='Traffic';snapshots.Parent=net
net.Parent=S
local sessions={}
local checkpoints=#Road.CHECKPOINTS
local function publish(p,q)
    local r=q.run
    p:SetAttribute('DriveSerial',r.serial);p:SetAttribute('Mode',r.mode)
    p:SetAttribute('Checkpoints',math.min(r.next-1,checkpoints));p:SetAttribute('StartedAt',r.started)
    p:SetAttribute('Best',r.best);p:SetAttribute('LastTime',r.elapsed)
    p:SetAttribute('Penalty',r.penalty);p:SetAttribute('RunNote',r.reason)
    -- Reward state is owned here, never read back from a client-writable attribute.
    p:SetAttribute('Points',q.points or 0);p:SetAttribute('Combo',q.combo or 1)
end
local function stopPhysics(q)
    local core=q.core
    core.Anchored=true
    core.CFrame=Frames.at(Road.START)*CFrame.new(0,2.28,0)
    core.AssemblyLinearVelocity=Vector3.zero;core.AssemblyAngularVelocity=Vector3.zero
end
local function newrun(p,q,mode)
    stopPhysics(q)
    local serverNow=workspace:GetServerTimeNow()
    local r=Sprint.new(q.run.best,q.run.serial+1)
    q.run=r;q.lastS=Road.START;q.lastX=0;q.lastBump=-100;q.lastReset=serverNow;q.gap={};q.lastNear=serverNow-100;q.ownerAt=nil
    q.blockUntil=serverNow + (if mode=='sprint' then 3 else .55)
    q.startQueued=mode=='sprint'
    q.traffic=Traffic.seed(Road.START,48,1831) -- equal traffic start for solo time trials
    p:SetAttribute('LaunchAt',q.blockUntil)
    publish(p,q)
end
local function add(p)
    if sessions[p] then return end
    local ok,m,b=pcall(function()
        local model,core=Models.physics(cars,p,Frames.at(Road.START)*CFrame.new(0,2.28,0))
        core.CollisionGroup='DriverCars'
        return model,core
    end)
    if not ok or not m or not b then
        warn('Afterlight: could not build a chassis for '..p.Name..': '..tostring(m))
        return
    end
    print(string.format('Afterlight: chassis %s ready for %s',m.Name,p.Name))
    local q={model=m,core=b,run=Sprint.new(0,0),lastCmd=-math.huge,gap={},lastNear=-100,points=0,combo=1}
    p:SetAttribute('Points',0);p:SetAttribute('Combo',1)
    sessions[p]=q
    newrun(p,q,'free')
end
Players.PlayerAdded:Connect(add)
for _,p in ipairs(Players:GetPlayers()) do add(p) end
Players.PlayerRemoving:Connect(function(p)
    local q=sessions[p]; sessions[p]=nil
    if q then q.model:Destroy() end
end)
command.OnServerEvent:Connect(function(p,choice)
    local q=sessions[p];local now=workspace:GetServerTimeNow()
    if not q or now-q.lastCmd<.85 or type(choice)~='string' then return end
    if choice~='free' and choice~='sprint' and choice~='reset' then return end
    q.lastCmd=now
    local mode= if choice=='reset' then (if q.run.mode=='sprint' or q.startQueued then 'sprint' else 'free') else choice
    newrun(p,q,mode)
end)
local acc,snapshotStep=0,0
Run.Heartbeat:Connect(function(dt)
    acc+=math.min(dt,.20)
    while acc>=.05 do
        acc-=.05;snapshotStep+=1
        local now=workspace:GetServerTimeNow()
        for p,q in pairs(sessions) do
            local core=q.core
            if core.Anchored and now>=q.blockUntil then
                core.Anchored=false
                -- SetNetworkOwner errors on a part that was anchored a moment ago, and a
                -- car with no network owner ignores every input the client applies, so the
                -- handover is retried on later passes until it takes.
                q.ownerAt=now+.12
                if q.startQueued then q.startQueued=false;Sprint.go(q.run,now);publish(p,q) end
            end
            if q.ownerAt and now>=q.ownerAt then
                q.ownerAt=nil
                local owned,why=pcall(function() core:SetNetworkOwner(p) end)
                if owned then
                    q.ownerTries=0
                else
                    q.ownerTries=(q.ownerTries or 0)+1
                    if q.ownerTries<=6 then
                        q.ownerAt=now+.20
                    elseif q.ownerTries==7 then
                        warn('Afterlight: could not hand the car to '..p.Name..': '..tostring(why))
                    end
                end
            end
            local pos=core.Position
            local s,x=Road.project(pos.X,pos.Z)
            local _,roadY=Road.sample(s)
            local beforeS,beforeX=q.lastS,q.lastX
            local step=Road.delta(s,beforeS)
            local onRoad=math.abs(x)<24.4 and math.abs(pos.Y-roadY)<11
            local last={}
            for i,b in ipairs(q.traffic) do last[i]={b.s,b.x} end
            local frame=Frames.at(s)
            local along=math.max(0,core.AssemblyLinearVelocity:Dot(frame.LookVector))
            Traffic.step(q.traffic,.05,onRoad and s or nil,onRoad and x or nil,along)
            -- near misses: the closing speed past a car is the reward
            if not core.Anchored then
                local combo=q.combo or 1
                if now-q.lastNear>6.5 and combo>1 then combo=1;q.combo=1;p:SetAttribute('Combo',1) end
                for _,b in ipairs(q.traffic) do
                    local ahead=Road.delta(b.s,s)
                    local previous=q.gap[b.id]
                    if previous and previous<0 and ahead>=0 and math.abs(x-b.x)<6.6 and math.abs(along-b.v)>13 then
                        combo=math.min(8,combo+1)
                        q.combo=combo
                        q.points=(q.points or 0)+5*combo
                        p:SetAttribute('Combo',combo)
                        p:SetAttribute('Points',q.points)
                        q.lastNear=now
                        event:FireClient(p,'nearmiss',combo)
                    end
                    q.gap[b.id]=ahead
                end
            end
            if snapshotStep%2==0 then
                local near={}
                for _,v in ipairs(q.traffic) do if math.abs(Road.delta(v.s,s))<1200 then table.insert(near,v) end end
                snapshots:FireClient(p,Pack.encode(near),now,q.run.serial)
            end
            if not core.Anchored then
                if not onRoad and (pos.Y<roadY-12 or math.abs(x)>32) then
                    event:FireClient(p,'reset')
                    newrun(p,q,if q.run.mode=='sprint' then 'sprint' else 'free')
                    continue
                end
                if math.abs(step)<125 and onRoad then
                    if now-q.lastBump>1.15 then
                        for i,b in ipairs(q.traffic) do
                            local rad=if b.kind==3 then 18.3 else 15.1
                            if Traffic.contact(beforeS,beforeX,s,x,last[i][1],last[i][2],b.s,b.x,rad,6.15) then
                                local closing=math.abs(along-b.v)
                                q.lastBump=now
                                if q.run.mode=='sprint' then q.run.penalty+=2.0;publish(p,q) end
                                q.combo=1;p:SetAttribute('Combo',1)
                                event:FireClient(p,'bump',closing,if Road.delta(b.s,s)>0 then 'front' else 'rear')
                                break
                            end
                        end
                    end
                    -- now is workspace server time; step/onRoad were derived above from
                    -- the server's Road.project/traffic state. No client lap time or reward
                    -- value is accepted by this update.
                    if Sprint.update(q.run,now,step,onRoad) then
                        publish(p,q)
                        event:FireClient(p,if q.run.mode=='finish' then 'finish' else 'checkpoint')
                    end
                end
            end
            q.lastS,q.lastX=s,x
        end
    end
end)
