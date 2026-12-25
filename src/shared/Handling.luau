--!strict
local H = {}
H.REDLINE = 6800
H.IDLE = 850
H.RATIOS = {5.67,3.70,2.71,2.08,1.65,1.37,1.13}   -- seven speeds; top gear hits redline at about 245 km/h
H.WHEEL_RADIUS = 1.27
H.MAX_STEER = math.rad(31)
H.SPRING = 100 -- per unit mass; carries the car at about 0.35 stud of sag, so it rides on
                -- its springs instead of bottoming out and dragging the chassis on the road
H.DAMP = 18
H.MAX_CORNER_ACCEL = 105 -- force ceiling per corner, in studs/s^2 of sprung mass
H.FRICTION = 1.11
H.LAUNCH = 23.6
H.BRAKE = 30
H.AIR_DRAG = .000328
H.ROLL_DRAG = .52
function H.steering(input: number,speed: number)
    return math.clamp(input,-1,1)*H.MAX_STEER/(1+(math.abs(speed)/58)^1.56)
end
function H.torque(rpm: number)
    local r=math.max(0,rpm)/H.REDLINE
    return math.clamp(.98 - 1.02*(r-.63)^2,.12,1) * math.clamp((1.06-r)*22,0,1)
end
function H.gear(gear: number, speed: number, gas: number, brake: number)
    local v=math.max(0,speed)
    local c=H.RATIOS[gear]
    local rpm=math.clamp(v/H.WHEEL_RADIUS*3.2*c*60/(2*math.pi)+gas*170,H.IDLE,H.REDLINE)
    local upper=if gas>.55 then 6320 else 5100
    local lower=if brake>.15 then 3000 elseif gas>.48 then 3140 else 2300
    if gear<#H.RATIOS and rpm>=upper then return gear+1,rpm end
    if gear>1 and rpm<lower then
        local nextRPM=rpm*H.RATIOS[gear-1]/c
        if nextRPM<upper-650 then return gear-1,rpm end
    end
    return gear,rpm
end
function H.spring(compression: number, normalVelocity: number, quarterMass: number)
    return math.clamp((H.SPRING*math.max(0,compression) - H.DAMP*normalVelocity)*quarterMass,0,quarterMass*H.MAX_CORNER_ACCEL)
end
function H.grip(longDemand: number,latDemand: number,normalLoad: number,mu: number)
    local limit=math.max(0,normalLoad*mu)
    if limit==0 then return 0,0,0 end
    local demand=math.sqrt(longDemand^2+latDemand^2)
    local use=demand/limit
    if demand<=limit then return longDemand,latDemand,use end
    -- Once the tyre saturates, a little post-peak falloff makes slides legible.
    local cap=limit*(1-.12*math.clamp(use-1,0,1))
    return longDemand*cap/demand,latDemand*cap/demand,use
end
return H
