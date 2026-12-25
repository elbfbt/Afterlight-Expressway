--!strict
local Road=require(script.Parent.Road)
local T={}
export type Car={id:number,s:number,x:number,lane:number,target:number,v:number,cruise:number,signal:number,brake:boolean,wait:number,paint:number,kind:number}

local function random(seed: number)
    local state=seed%2147483647
    return function()
        state=(state*48271)%2147483647
        return state/2147483647
    end
end
function T.seed(origin: number, count: number, seed: number): {Car}
    local rnd=random(seed)
    local out={}
    for i=1,count do
        local lane=1+((i-1)%3)
        local offset=if i<=14 then 90+(i-1)*62 else 1010+(i-15)*(Road.LENGTH-1080)/math.max(1,count-14)
        local s=(origin+offset+rnd()*39)%Road.LENGTH
        local speed=65+lane*9+rnd()*29
        out[i]={id=i,s=s,x=Road.laneX(lane),lane=lane,target=lane,v=speed,cruise=speed,signal=0,brake=false,wait=.3+rnd()*3,paint=math.floor(rnd()*6)+1,kind=if i%7==0 then 3 elseif i%4==0 then 2 else 1}
    end
    return out
end
local function neighbour(c: Car, cars: {Car}, lane: number, playerS: number?, playerX: number?, playerV: number?)
    local front,back,leadV=math.huge,math.huge,math.huge
    local center=Road.laneX(lane)
    for _, b in ipairs(cars) do
        if c~=b and (math.abs(b.x-center)<6.2 or (b.target==lane and b.signal~=0)) then
            local d=Road.delta(b.s,c.s)
            if d>=0 and d<front then front,leadV=d,b.v elseif d<0 then back=math.min(back,-d) end
        end
    end
    if playerS and playerX and playerV and math.abs(playerX-center)<6.9 then
        local d=Road.delta(playerS,c.s)
        if d>=0 and d<front then front,leadV=d,playerV elseif d<0 then back=math.min(back,-d) end
    end
    return front,back,leadV
end
function T.step(cars: {Car},dt: number,playerS: number?,playerX: number?,playerV: number?)
    for _, c in ipairs(cars) do
        local front,_,leadV=neighbour(c,cars,c.lane,playerS,playerX,playerV)
        if c.target ~= c.lane then
            local movingFront,_,movingV=neighbour(c,cars,c.target,playerS,playerX,playerV)
            if movingFront<front then front,leadV=movingFront,movingV end
        end
        local headway=23+c.v*.74
        local desire=c.cruise
        if front<headway then desire=math.max(0,math.min(desire,leadV+(front-headway)*.77)) end
        if front<23 then desire=math.max(0,math.min(desire,(front-11)*.9)) end
        local accel=math.clamp((desire-c.v)*1.7,-26,9)
        c.brake=accel < -2.3
        c.v=math.max(0,c.v+accel*dt)
        c.wait=math.max(-4,c.wait-dt)
        if c.target==c.lane and c.wait<=0 and front<headway*1.18 and leadV<c.cruise-5 then
            for _,sign in ipairs(if c.lane==1 then {1} else {-1,1}) do
                local test=c.lane+sign
                if test>=1 and test<=3 then
                    local f,b=neighbour(c,cars,test,playerS,playerX,playerV)
                    if f>math.max(38,headway*.88) and b>40+c.v*.20 then
                        c.target,c.signal,c.wait=test,sign,.78
                        break
                    end
                end
            end
            if c.target==c.lane then c.wait=1.1 end
        end
        if c.target~=c.lane and c.wait<=0 then
            local goal=Road.laneX(c.target)
            local _,rear=neighbour(c,cars,c.target,playerS,playerX,playerV)
            if rear<14 and math.abs(c.x-Road.laneX(c.lane))<2 then
                c.target,c.signal,c.wait=c.lane,0,2.2
            else
                c.x+=math.clamp((goal-c.x)*1.7,-6.3,6.3)*dt
                if math.abs(goal-c.x)<.16 then c.lane,c.x,c.signal,c.wait=c.target,goal,0,3.1 end
            end
        elseif c.target==c.lane then
            c.x+=math.clamp((Road.laneX(c.lane)-c.x)*2,-5,5)*dt
        end
    end
    for _,c in ipairs(cars) do c.s=(c.s+c.v*dt)%Road.LENGTH end
end
-- Relative movement in circular longitudinal coordinates and lateral space.
function T.contact(previousS:number,previousX:number,s:number,x:number, otherPrevS:number,otherPrevX:number,otherS:number,otherX:number,halfLength:number,halfWidth:number)
    local rz=Road.delta(s,otherS)
    local az=rz-(Road.delta(s,previousS)-Road.delta(otherS,otherPrevS))
    local ax,bx=previousX-otherPrevX,x-otherX
    local lo,hi=0,1
    for _,v in ipairs({{az,rz,halfLength},{ax,bx,halfWidth}}) do
        local a,b,r=v[1],v[2],v[3]
        if math.abs(b-a)<1e-6 then
            if math.abs(a)>r then return false end
        else
            local t1,t2=(-r-a)/(b-a),(r-a)/(b-a)
            lo,hi=math.max(lo,math.min(t1,t2)),math.min(hi,math.max(t1,t2))
            if lo>hi then return false end
        end
    end
    return true
end
return T
