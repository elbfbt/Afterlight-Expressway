-- Longitudinal and vertical model checks against the shipped constants.
-- A one-dimensional model, not a Roblox solver: it catches wrong constants, not feel.
local fs=require('@lune/fs');local luau=require('@lune/luau')
local Tuning=luau.load(fs.readFile('src/shared/Tuning.luau'),{debugName='Tuning'})()
local H=luau.load(fs.readFile('src/shared/Handling.luau'),{
    debugName='Handling',
    environment={script={Parent={Tuning=Tuning}},require=function(module)
        assert(module==Tuning)
        return Tuning
    end},
})()
local Road=luau.load(fs.readFile('src/shared/Road.luau'),{debugName='Road'})()
local REST,RAD,STROKE=1.17,1.27,1.19
local FULL=REST+RAD
local function corner(load,dt,tEnd)
    dt=dt or 1/480;tEnd=tEnd or 6;local x=FULL+.6;local vx=0;local peak=0;local hist={}
    for step=0,math.floor(tEnd/dt) do
        local comp=FULL-x
        local accel=-Road.GRAVITY*load
        if comp>0 then accel+=H.spring(math.min(comp,STROKE),vx,1) end
        vx+=accel*dt;x+=vx*dt
        peak=math.max(peak,comp)
        hist[#hist+1]={step*dt,FULL-x,vx}
    end
    return FULL-x,peak,hist
end
local sag,peak,hist=corner(1)
assert(sag>.30 and sag<.70,('static sag %.3f studs is not a visible but sane ride height'):format(sag))
local settled
for _,h in ipairs(hist) do
    if math.abs(h[2]-sag)<sag*.03 and math.abs(h[3])<.06 then settled=h[1];break end
end
assert(settled and settled<2.0,('suspension took %s s to settle'):format(tostring(settled)))
local cornering,cornerPeak=corner(1.9)
assert(cornerPeak<STROKE,('outer corner bottoms out: %.3f studs'):format(cornerPeak))
local braking,brakePeak=corner(1.55)
assert(brakePeak<STROKE)
print(('PASS: quarter-car static sag %.2f studs, settles in %.2f s, no bottoming at %.1fx static load'):format(sag,settled,1.9))
local function drive(seconds,dt)
    dt=dt or 1/240;local v=0;local gear=1;local shift=0;local t100
    for step=0,math.floor(seconds/dt) do
        local rpm=math.clamp(v/H.WHEEL_RADIUS*3.2*H.RATIOS[gear]*60/(2*math.pi)+170,H.IDLE,H.REDLINE)
        local nextGear=H.gear(gear,v,1,0)
        if shift>0 then shift=math.max(0,shift-dt) elseif nextGear~=gear then gear=nextGear;shift=.23 end
        local power=H.LAUNCH*H.torque(rpm)*(0.82+0.14*H.RATIOS[gear])*(if shift>0 then .44 else 1)
        v=math.max(0,v+(power-H.AIR_DRAG*v*v-0)*dt)
        if not t100 and v>=100 then t100=step*dt end
    end
    return v,t100
end
local top,t100=drive(90)
assert(t100 and t100>2.5 and t100<9,('0-100 km/h in %s s'):format(tostring(t100)))
assert(top>232 and top<262,('top speed %.0f km/h'):format(top*Road.KMH))
print(('PASS: flat-out model reaches 100 km/h in %.1f s and tops out near %.0f km/h in %d gears'):format(t100,top*Road.KMH,#H.RATIOS))
assert(#H.RATIOS==7,'expected seven gears, got '..#H.RATIOS)
-- top gear should be pulling redline at top speed, so the RPM bar sweeps to the red zone
local topRPM=top/H.WHEEL_RADIUS*3.2*H.RATIOS[#H.RATIOS]*60/(2*math.pi)+170
assert(topRPM>H.REDLINE*.92 and topRPM<H.REDLINE*1.02,('top gear sits at %.0f rpm at top speed'):format(topRPM))
print(('PASS: top gear sits at %.0f rpm at %.0f km/h, redline %d'):format(topRPM,top*Road.KMH,H.REDLINE))
local bank=math.tan(.115)
local cornerSpeed=math.sqrt(Road.GRAVITY*(H.FRICTION+bank)/(1-H.FRICTION*bank)*Road.RADIUS)
assert(cornerSpeed>top*.45 and cornerSpeed<top,('banked corner limit %.0f km/h against %.0f top'):format(cornerSpeed*Road.KMH,top*Road.KMH))
print(('PASS: banked corner grip limit is %.0f km/h, so the bends demand braking from %.0f km/h'):format(cornerSpeed*Road.KMH,top*Road.KMH))
