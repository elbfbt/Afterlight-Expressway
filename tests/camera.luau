-- The orbit camera, under a device mock: it must sit behind the car, orbit when dragged,
-- and ease back behind the car when the drag ends. No engine needed, just the maths.
local fs=require('@lune/fs');local luau=require('@lune/luau');local r=require('@lune/roblox')
local function signal()
    local c={}
    return {Connect=function(_,cb)table.insert(c,cb)end,emit=function(_,...)for _,cb in ipairs(c)do cb(...)end end}
end
local uis={InputBegan=signal(),InputChanged=signal(),InputEnded=signal()}
local env={game={GetService=function(_,a)assert(a=='UserInputService');return uis end},
    workspace={Raycast=function() return nil end},
    Vector3=r.Vector3,CFrame=r.CFrame,Vector2=r.Vector2,Enum=r.Enum}
local Camera=luau.load(fs.readFile('src/client/Camera.luau'),{environment=env,debugName='Camera'})()
local s=Camera.new()
local cf=r.CFrame.new(0,2,0)*r.CFrame.Angles(0,math.rad(30),0)
local chamber={}
local eye,look=Camera.solve(s,cf,false,0,chamber)
local behind=(eye-cf.Position):Dot(cf.LookVector)
local height=eye.Y-cf.Position.Y
assert(behind< -18 and behind> -30, 'camera is not behind the car: '..behind)
assert(height>4 and height<12, 'camera height wrong: '..height)
local ahead=(look-cf.Position):Dot(cf.LookVector)
assert(ahead>8 and ahead<40, 'look target is not ahead of the car: '..ahead)
local finger={UserInputType=r.Enum.UserInputType.Touch,Delta=r.Vector3.new(0,0,0)}
uis.InputBegan:emit(finger,false)
finger.Delta=r.Vector3.new(-120,0,0)
uis.InputChanged:emit(finger)
assert(math.abs(s.yaw)>0.6, 'drag did not orbit: '..s.yaw)
local sideEye=Camera.solve(s,cf,false,0,chamber)
assert((sideEye-cf.Position).Magnitude>10, 'camera collapsed onto the car')
local sideLook=Camera.solve(s,cf,false,0,chamber)
local sideAhead=(sideLook-cf.Position):Dot(cf.LookVector)
assert(math.abs(sideAhead)<24, 'look target did not come back towards the car while orbiting')
finger.Delta=r.Vector3.new(0,400,0)
uis.InputChanged:emit(finger)
assert(s.pitch<=0.85+1e-6 and s.pitch>0.2,'pitch clamp: '..s.pitch)
uis.InputEnded:emit(finger)
local t=0
while t<3.2 do Camera.orbit(s,1/60,nil);t+=1/60 end
assert(math.abs(s.yaw)<0.06,'view did not return behind the car: '..s.yaw)
assert(math.abs(s.pitch)<0.06,'view did not level off: '..s.pitch)
local hoodEye=Camera.solve(s,cf,true,0,chamber)
assert((hoodEye-cf.Position).Magnitude<4,'hood camera is not on the car')
env.workspace.Raycast=function() return {Position=r.Vector3.new(0,2,0),Normal=r.Vector3.new(0,0,1)} end
local pulled=Camera.solve(s,cf,false,0,chamber)
assert((pulled-cf.Position).Magnitude<26,'raycast hit did not pull the camera in')
print('PASS: chase camera behind the car, drag orbits, pitch clamps, release returns behind, hood view, wall pull-in')
