--!strict
local Road = {}
Road.RADIUS = 510
Road.STRAIGHT = 2050
Road.WIDTH = 48
Road.LANE = 12
Road.GRAVITY = 35.04
Road.KMH = 1.008
Road.START = 140
Road.CHECKPOINTS = { 800, 1520, 2330, 3220, 4190, 5290, 6350 }
local pi = math.pi
local R, S = Road.RADIUS, Road.STRAIGHT
local A,H = pi * R, S/2
Road.LENGTH = S*2+A*2
Road.FINISH = Road.LENGTH+Road.START

function Road.delta(a: number, b: number): number
    return (a-b+Road.LENGTH/2)%Road.LENGTH-Road.LENGTH/2
end
function Road.forward(a: number,b: number): number
    return (a-b)%Road.LENGTH
end
function Road.laneX(i: number): number
    return (i-2)*Road.LANE
end
local function smooth(x: number): number
    local t=math.clamp(x,0,1)
    return t*t*(3-2*t)
end
function Road.sample(distance: number)
    local s=distance%Road.LENGTH
    local x,z,dx,dz,bank = 0,0,0,0,0
    if s<S then
        x,z,dx,dz=-R,H-s,0,-1
    elseif s<S+A then
        local v=s-S; local a=v/R
        x,z,dx,dz=-R*math.cos(a),-H-R*math.sin(a),math.sin(a),-math.cos(a)
        bank=.115*smooth(math.min(v,A-v)/170)
    elseif s<2*S+A then
        x,z,dx,dz=R,-H+s-S-A,0,1
    else
        local v=s-2*S-A; local a=v/R
        x,z,dx,dz=R*math.cos(a),H+R*math.sin(a),-math.sin(a),math.cos(a)
        bank=.115*smooth(math.min(v,A-v)/170)
    end
    local phase=2*pi*s/Road.LENGTH
    local y=20+math.sin(phase)*9+math.sin(phase*2)*3
    local grade=(math.cos(phase)*9+math.cos(phase*2)*6)*2*pi/Road.LENGTH
    return x,y,z,dx,dz,bank,grade
end
function Road.project(x: number,z: number)
    local s: number
    if z < -H then
        local a=math.atan2(-z-H,-x)
        s=S+a*R
    elseif z > H then
        local a=math.atan2(z-H,x)
        s=2*S+A+a*R
    elseif x < 0 then
        s=H-z
    else
        s=S+A+H+z
    end
    local px,_,pz,dx,dz=Road.sample(s)
    return s%Road.LENGTH,(x-px)*(-dz)+(z-pz)*dx
end
return Road
