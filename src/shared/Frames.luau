local Road=require(script.Parent.Road)
local Frames={}
function Frames.at(s,lateral)
    local x,y,z,dx,dz,bank,grade=Road.sample(s)
    local p=Vector3.new(x,y,z)
    local cf=CFrame.lookAt(p,p+Vector3.new(dx,grade,dz))*CFrame.Angles(0,0,-bank)
    return cf*CFrame.new(lateral or 0,0,0)
end
return Frames
