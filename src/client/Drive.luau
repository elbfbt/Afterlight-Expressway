local Rep=game:GetService('ReplicatedStorage');local S=Rep:WaitForChild('Afterlight');local H=require(S.Handling)
local Drive={}
local Hardpoints={Vector3.new(-2.96,-.12,-4.55),Vector3.new(2.96,-.12,-4.55),Vector3.new(-2.96,-.12,4.50),Vector3.new(2.96,-.12,4.50)}
local stroke=1.19
local rest=1.17
local function smooth(a,b,k,dt) return a+(b-a)*(1-math.exp(-k*dt)) end
function Drive.new(core,surface)
    local rays=RaycastParams.new();rays.FilterType=Enum.RaycastFilterType.Include;rays.FilterDescendantsInstances={surface};rays.IgnoreWater=true;rays.RespectCanCollide=true
    return {core=core,ray=rays,gas=0,brake=0,steer=0,gear=1,rpm=H.IDLE,shift=0,skid=0,v=0,spin=0,wheels={-.46,-.46,-.46,-.46},actual=0,bump=0,prof={top=245,accel=1,grip=1,drag=1}}
end
function Drive.update(d,dt,gas,brake,steer)
    local core=d.core
    if core.Anchored then
        d.gear,d.rpm,d.v,d.gas,d.brake,d.steer,d.bump,d.skid=1,H.IDLE,0,0,0,0,0,0
        return
    end
    local cf=core.CFrame;local up,forward=cf.UpVector,cf.LookVector
    local mass=core.AssemblyMass; if mass<=.01 then return end
    local vel=core.AssemblyLinearVelocity
    local v=vel:Dot(forward)
    d.v=v;d.gas=smooth(d.gas,gas,7,dt);d.brake=smooth(d.brake,brake,11,dt);d.steer=smooth(d.steer,steer,7.5,dt)
    local angle=H.steering(d.steer,v);d.actual=angle
    local gear,engine=H.gear(d.gear,v,d.gas,d.brake)
    if d.shift>0 then d.shift=math.max(0,d.shift-dt)
    elseif gear~=d.gear then d.gear,d.shift=gear,.23 end
    d.rpm=smooth(d.rpm,engine,12,dt)
    local power=d.gas*H.LAUNCH*d.prof.accel*H.torque(d.rpm)*(0.82+0.14*H.RATIOS[d.gear])*(if d.shift>0 then .44 else 1)
    local commandedBrake=math.max(d.brake, math.min(d.bump,1))
    d.bump=math.max(0,d.bump-dt*1.85)
    local frictionUse,contacts=0,0
    for i,hard in ipairs(Hardpoints) do
        local origin=cf:PointToWorldSpace(hard)
        local hit=workspace:Raycast(origin,-up*(rest+H.WHEEL_RADIUS),d.ray)
        local wheel=-1.40
        if hit and hit.Normal:Dot(up)>.50 then
            contacts+=1
            local radius=H.WHEEL_RADIUS
            wheel=-(hit.Distance-radius)-.12
            local n=hit.Normal
            local wheelDir=(cf*CFrame.Angles(0, if i<3 then -angle else 0,0)).LookVector
            wheelDir-=n*wheelDir:Dot(n)
            if wheelDir.Magnitude>.01 then
                local long=wheelDir.Unit
                local side=long:Cross(n).Unit
                local chassisV=core:GetVelocityAtPosition(hit.Position)
                local lv,sv=chassisV:Dot(long),chassisV:Dot(side)
                local compression=math.clamp(rest-(hit.Distance-radius),0,stroke)
                local load=H.spring(compression,chassisV:Dot(n),mass*.25)
                local drive=power*mass*(if i<3 then .215 else .285)
                local brakeDemand=commandedBrake*H.BRAKE*mass*(if i<3 then .29 else .21)
                local absCap=if math.abs(lv)>9 then load*.92 else math.abs(lv)*mass*.25/math.max(dt,.001)
                local fwd=drive-math.sign(lv)*math.min(absCap,brakeDemand)
                if math.abs(lv)<2 and commandedBrake>.18 then fwd-=lv*mass*2 end
                fwd-=math.clamp(lv*2,-mass*.37,mass*.37)*(1-d.gas)
                local slip=math.atan2(sv,math.max(math.abs(lv),8))
                local lateral=-load*7.1*slip
                local fl,ft,use=H.grip(fwd,lateral,load,H.FRICTION*d.prof.grip)
                frictionUse=math.max(frictionUse,use)
                local worldForce=n*load+long*fl+side*ft
                core:ApplyImpulseAtPosition(worldForce*dt,hit.Position)
            end
        end
        d.wheels[i]=smooth(d.wheels[i],wheel,19,dt)
    end
    if vel.Magnitude>1 then
        local drag=-vel.Unit*(H.AIR_DRAG*d.prof.drag*vel.Magnitude^2+H.ROLL_DRAG*(if contacts>0 then 1 else 0))*mass
        core:ApplyImpulse(drag*dt)
    end
    if contacts>1 then
        local yaw=core.AssemblyAngularVelocity.Y
        local extra=math.max(0,math.abs(yaw)-.16-1.1*math.abs(d.steer))
        if extra>.01 then core:ApplyAngularImpulse(Vector3.yAxis*(-math.sign(yaw)*extra*mass*dt*14)) end
    end
    d.skid=smooth(d.skid,math.clamp((frictionUse-.84)*.85,0,1),9,dt)
    d.spin=(d.spin-v/H.WHEEL_RADIUS*dt)%(math.pi*2)
end
return Drive
