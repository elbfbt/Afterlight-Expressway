-- Orbit chase camera.
-- Drag anywhere that is not a HUD control to swing the view around the car; let go and it
-- eases back behind the car. Touch, mouse and the gamepad right stick all feed the same
-- yaw and pitch, so the view is never locked once the player is driving.
local UIS=game:GetService('UserInputService')
local Camera={}
local function wrap(a) return (a+math.pi)%(math.pi*2)-math.pi end
function Camera.new()
    local s={yaw=0,pitch=0,idle=99,drag=nil}
    UIS.InputBegan:Connect(function(input,processed)
        if processed or s.drag then return end
        local t=input.UserInputType
        if t~=Enum.UserInputType.Touch and t~=Enum.UserInputType.MouseButton1 then return end
        s.drag=input;s.idle=0
    end)
    UIS.InputChanged:Connect(function(input)
        if s.drag~=input then return end
        local d=input.Delta
        s.yaw=wrap(s.yaw-d.X*.0075)
        s.pitch=math.clamp(s.pitch+d.Y*.0055,-.30,.85)
        s.idle=0
    end)
    UIS.InputEnded:Connect(function(input)
        if s.drag==input then s.drag=nil;s.idle=0 end
    end)
    return s
end
-- Call once per frame: gamepad orbit, and the ease back behind the car after a drag.
function Camera.orbit(s,dt,stick)
    if stick and (math.abs(stick.X)>.12 or math.abs(stick.Y)>.12) then
        s.yaw=wrap(s.yaw-stick.X*dt*2.4)
        s.pitch=math.clamp(s.pitch-stick.Y*dt*1.6,-.30,.85)
        s.idle=0
    end
    if not s.drag then
        s.idle+=dt
        if s.idle>.85 then
            local k=1-math.exp(-dt*3.4)
            s.yaw=wrap(s.yaw*(1-k))
            s.pitch=s.pitch*(1-k)
        end
    end
end
-- eye, look, up for this frame. ratio is speed 0..1; chamber limits the road raycast.
function Camera.solve(s,cf,hood,ratio,chamber)
    local up=Vector3.yAxis
    local flat=Vector3.new(cf.LookVector.X,0,cf.LookVector.Z)
    if flat.Magnitude<.07 then flat=Vector3.new(0,0,-1) else flat=flat.Unit end
    local forward=CFrame.Angles(0,s.yaw,0)*flat
    local back=-forward
    local anchor=cf.Position+up*2.1
    if hood then
        local eye=(cf*CFrame.new(0,1.98,-2.5)).Position
        return eye,eye+forward*(40+ratio*24)+up*.85,(up*.55+cf.UpVector*.45).Unit
    end
    local dist=23.5+ratio*3.6
    local base=math.asin(math.clamp((5.9+ratio*1.0)/dist,-.99,.99))
    local pitch=math.clamp(base+s.pitch,-.35,1.15)
    local eye=anchor+back*(math.cos(pitch)*dist)+up*(math.sin(pitch)*dist)
    local hit=workspace:Raycast(anchor,eye-anchor,chamber)
    if hit then eye=hit.Position+hit.Normal*.55 end
    -- looking past the car keeps the road readable; as the view swings round, the look
    -- point comes back towards the car so it stays in frame
    local ahead=6+22*(1-math.min(1,math.abs(s.yaw)/1.4))
    return eye,anchor+flat*ahead+up*(.35+ratio*.5),(up*.62+cf.UpVector*.38).Unit
end
return Camera
