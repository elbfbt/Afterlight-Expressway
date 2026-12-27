-- Camera feel and headlight shaping. Both are pure maths on purpose: the parts
-- that sell speed and the parts that sell a light cone are checked here, without
-- needing an engine or an eye.
local fs=require('@lune/fs');local luau=require('@lune/luau');local rbx=require('@lune/roblox')
local F=luau.load(fs.readFile('src/shared/CameraFeel.luau'),{
    debugName='CameraFeel',environment={Vector3=rbx.Vector3}})()
local H=luau.load(fs.readFile('src/client/Headlights.luau'),{debugName='Headlights',environment={}})()

-- 1. Speed ratio is a curve, not a straight line, and it saturates.
assert(F.ratio(0)==0,'ratio at rest must be zero')
assert(math.abs(F.ratio(250)-1)<1e-6,('ratio at top speed should reach 1, got %.4f'):format(F.ratio(250)))
assert(F.ratio(-120)==F.ratio(120),'ratio must ignore direction')
assert(F.ratio(4000)<=1,'ratio must saturate, not run away')
local prev=-1
for speed=0,260,20 do
    local r=F.ratio(speed)
    assert(r>=prev,('ratio must be monotonic, dropped at %d studs/s'):format(speed))
    prev=r
end
-- The shoulder: a linear ramp would put half speed at exactly .5. The curve must
-- sit away from that, in whichever direction it was tuned (here it rises early
-- and flattens, so it reads above .5 rather than below it).
assert(math.abs(F.ratio(125)-.5)>.03,
    ('ratio at half speed %.3f is too close to linear'):format(F.ratio(125)))
print(('PASS: speed ratio is curved and saturating (half speed -> %.3f)'):format(F.ratio(125)))

-- 2. FOV opens with speed and lands exactly on base+ramp at the top.
local base=50
assert(F.fieldOfView(base,0)==base,'FOV at rest must equal the base')
assert(math.abs(F.fieldOfView(base,1,13)-(base+13))<1e-6,'FOV at full ratio must be base+ramp')
assert(F.fieldOfView(base,.5,13)>base,'FOV must widen before top speed')
print(('PASS: FOV widens %.0f -> %.0f across the speed range'):format(base,F.fieldOfView(base,1,13)))

-- 3. Shake is zero at rest, grows with speed, and stays bounded by its amplitude.
local rest=F.shake(1.23,0,0)
assert(rest.Magnitude==0,'a parked car must not shake')
local gentle=F.shake(2.5,60,0)
local fast=F.shake(2.5,240,0)
assert(fast.Magnitude>gentle.Magnitude,'shake must grow with speed')
for _,sample in ipairs({{0,0},{1,240},{9.7,120},{.05,0}}) do
    local v=F.shake(sample[1],sample[2],0)
    assert(v.Magnitude<=.16*1.001,('speed shake %.4f exceeded its ceiling'):format(v.Magnitude))
end
local bumpy=F.shake(2.5,0,.8)
assert(bumpy.Magnitude<=.55*1.001,('impact shake %.4f exceeded its ceiling'):format(bumpy.Magnitude))
assert(bumpy.Magnitude>rest.Magnitude,'an impact must shake even at low speed')
print(('PASS: shake is %s at rest, %.3f fast, %.3f on impact, all bounded')
    :format('zero',fast.Magnitude,bumpy.Magnitude))

-- 4. Determinism: the same frame must not twitch between calls.
local a,b=F.shake(3.333,180,.2),F.shake(3.333,180,.2)
assert(a==b,'shake is not deterministic')
print('PASS: shake is deterministic')

-- 5. Look-ahead reaches further at speed and leans into the corner.
assert(F.lookAhead(0,0)<F.lookAhead(200,0),'look-ahead must grow with speed')
assert(F.lookAhead(100,0)>F.lookAhead(100,-1),'steering right must not look further left')
assert(math.abs(F.lookAhead(0,1)-F.lookAhead(0,-1))>0,'look-ahead must react to steer sign')
local jumped=F.lookAhead(100000,5)
assert(jumped<22+26+9,('look-ahead %.1f is unbounded'):format(jumped))
print(('PASS: look-ahead reaches %.1f studs at speed, clamped'):format(F.lookAhead(200,0)))

-- 6. Headlights: brighter and narrower with speed, dark when night is zero.
local slow=H.config(0,1)
local quick=H.config(240,1)
assert(quick.brightness>slow.brightness,'headlights should brighten with speed')
assert(quick.angle<slow.angle,'the cone should tighten with speed, not widen')
assert(quick.range>slow.range,'range should reach further with speed')
assert(quick.width1>quick.width0,'the far end must be wider than the near end')
local dark=H.config(120,0)
assert(dark.brightness==0,('night 0 must mean no light, got %.3f'):format(dark.brightness))
assert(dark.innerTransparency==1 and dark.outerTransparency==1,'night 0 must be fully transparent')
print(('PASS: beam tightens %.0f -> %.0f deg and brightens %.2f -> %.2f with speed')
    :format(slow.angle,quick.angle,slow.brightness,quick.brightness))

-- 7. Beam transparency stays inside 0..1 and fades outward, never inward.
for _,night in ipairs({.35,.6,1}) do
    local c=H.config(150,night)
    for _,key in ipairs({'innerTransparency','outerTransparency'}) do
        local v=c[key]
        assert(v>=0 and v<=1,('%s %.3f left 0..1'):format(key,v))
    end
    -- Transparency 0 is opaque, so fading outward means the source end is the
    -- less transparent of the two.
    assert(c.innerTransparency<c.outerTransparency,'the beam must fade outward')
end
print('PASS: beam transparency fades outward and stays in range')
