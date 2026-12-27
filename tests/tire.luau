-- Per-wheel slip-ratio model checks. This is the pure maths, not a Roblox
-- solver: it proves wheelspin and lockup emerge from wheel speed and torque
-- rather than being asserted by a throttle multiplier.
local fs=require('@lune/fs');local luau=require('@lune/luau')
local Tuning=luau.load(fs.readFile('src/shared/Tuning.luau'),{debugName='Tuning'})()
local H=luau.load(fs.readFile('src/shared/Handling.luau'),{
    debugName='Handling',
    environment={script={Parent={Tuning=Tuning}},require=function(module)
        assert(module==Tuning)
        return Tuning
    end},
})()

-- 1. Rolling without slip is exactly zero, in both directions.
assert(H.slipRatio(50,50)==0)
assert(H.slipRatio(-30,-30)==0, 'reverse rolling must also read zero')

-- 2. Sign convention: wheel faster than ground is wheelspin, slower is lockup.
assert(H.slipRatio(70,50)>0, 'overspeeding wheel must read positive')
assert(H.slipRatio(10,50)<0, 'underspeeding wheel must read negative')

-- 3. Bounded at standstill, where a naive (w-v)/v would divide by zero.
local standstill=H.slipRatio(0,0)
assert(standstill==0 and standstill==standstill)
for _,pair in ipairs({{0,.5},{-2,.2},{.1,0},{0,60}}) do
    local k=H.slipRatio(pair[1],pair[2])
    assert(k==k and math.abs(k)<=1.0001, ('standstill slip %s/%s escaped [-1,1]: %s')
        :format(tostring(pair[1]),tostring(pair[2]),tostring(k)))
end

-- 4. The force curve peaks at the design slip ratio and then falls away, so a
--    spinning wheel loses grip instead of gaining it.
local load,mu=2000,H.FRICTION
local peakForce,peakAt=0,0
for i=0,400 do
    local ratio=i/1000
    local f=H.longitudinal(load,mu,ratio)
    if f>peakForce then peakForce,peakAt=f,ratio end
end
assert(math.abs(peakAt-H.SLIP_RATIO_PEAK)<.03,
    ('peak grip sits at slip %.3f, expected near %.3f'):format(peakAt,H.SLIP_RATIO_PEAK))
assert(math.abs(peakForce-load*mu)<load*mu*.02,
    ('peak force %.0f should approach the friction limit %.0f'):format(peakForce,load*mu))
local beyond=H.longitudinal(load,mu,H.SLIP_RATIO_PEAK*4)
assert(beyond<peakForce and beyond>=peakForce*H.SLIP_MIN*.98,
    ('past-peak force %.0f should decay toward %.0f%% of peak'):format(beyond,H.SLIP_MIN*100))
local negative=H.longitudinal(load,mu,-H.SLIP_RATIO_PEAK)
assert(math.abs(negative+peakForce)<peakForce*.01, 'lockup must mirror wheelspin')
print(('PASS: slip ratio peaks at %.3f and decays to %.0f%% of peak, sign symmetric')
    :format(peakAt,H.SLIP_MIN*100))

-- 5. A driven wheel with no tyre reaction spins up; that is the wheelspin path.
local radius,inertia=Tuning.WHEEL_RADIUS,Tuning.WHEEL_INERTIA
local omega=0
for _=1,120 do omega=H.wheelStep(omega,400,0,0,radius,inertia,1/120) end
assert(omega>0 and omega==omega, 'driven wheel did not spin up',omega)

-- 6. Brake torque brings a wheel to rest and never reverses it.
for _=1,600 do omega=H.wheelStep(omega,0,900,0,radius,inertia,1/120) end
assert(omega==0, ('braking reversed the wheel to %.3f instead of clamping at zero'):format(omega))

-- 7. Coupled wheel + vehicle: a grip-limited launch must produce real wheelspin
--    (slip settling above the peak) while a gentle launch stays near rolling.
local function launch(torque,mu,grip)
    local v,spin,kappa=0,0,0
    local dt=1/120
    local mass=2000
    for _=1,120*5 do
        local target=H.slipRatio(spin*radius,v)
        kappa=H.relaxSlip(kappa,target,v,dt)
        local force=H.longitudinal(load*grip,mu,kappa)
        spin=H.wheelStep(spin,torque,0,force,radius,inertia,dt)
        v=v+force/mass*dt
        v=math.max(0,v)
    end
    return kappa, v, spin*radius
end
local hardSlip,hardV=launch(12000,H.FRICTION,1.0)
local easySlip,easyV=launch(1500,H.FRICTION,1.0)
assert(easyV>0 and hardV>0, 'neither launch moved the car')
assert(hardSlip>H.SLIP_RATIO_PEAK*1.05,
    ('a hard launch should spin past peak slip, got %.4f vs peak %.4f'):format(hardSlip,H.SLIP_RATIO_PEAK))
assert(easySlip>0 and easySlip<H.SLIP_RATIO_PEAK,
    ('a gentle launch should stay inside peak slip, got %.4f'):format(easySlip))
assert(hardV>easyV, 'wheelspin should still out-accelerate the gentle launch once it hooks up')
print(('PASS: hard launch slips %.3f (past peak %.3f), gentle launch holds %.3f')
    :format(hardSlip,H.SLIP_RATIO_PEAK,easySlip))

-- 8. Relaxation is a distance, not a rate: below the speed floor the lag is
--    constant, so standstill does not stall the transient.
local near=H.relaxSlip(0,1,0,1/120)
local fast=H.relaxSlip(0,1,200,1/120)
assert(near>0 and fast>near, 'relaxation should build faster at speed, not slower')
assert(H.relaxSlip(1,1,50,1/120)==1, 'a relaxed slip must be a fixed point')

-- 9. Determinism: the same inputs must produce bit-identical state.
local function replay()
    local spin,v,kappa=0,0,0
    for _=1,240 do
        local target=H.slipRatio(spin*radius,v)
        kappa=H.relaxSlip(kappa,target,v,1/120)
        local force=H.longitudinal(load,H.FRICTION,kappa)
        spin=H.wheelStep(spin,500,0,force,radius,inertia,1/120)
        v=v+force/2000*1/120
    end
    return spin,v,kappa
end
local a,b,e=replay()
local c,d,f=replay()
assert(a==c and b==d and e==f, 'wheel integration is not deterministic')
print(('PASS: wheel model is deterministic (%.3f rad/s, %.3f studs/s, slip %.4f)'):format(a,b,e))
