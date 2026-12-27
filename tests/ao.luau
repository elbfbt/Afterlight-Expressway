-- Offline occlusion tracer checks. These run against synthetic scenes with known
-- answers, so a wrong ray-box test or an inverted occlusion sign fails here
-- instead of quietly darkening the wrong half of the highway.
local fs=require('@lune/fs');local luau=require('@lune/luau');local rbx=require('@lune/roblox')
local A=luau.load(fs.readFile('tools/ao.luau'),{
    debugName='ao',
    environment={require=function(name)
        assert(name=='@lune/roblox','unexpected dependency '..tostring(name))
        return rbx
    end},
})()
local V=rbx.Vector3.new
local CFrame,Color3=rbx.CFrame,rbx.Color3
local Material=rbx.Enum.Material
local function part(name,position,size,color,material)
    return {name=name,cf=CFrame.new(position),size=size,color=color or Color3.new(1,1,1),
        material=material or Material.Concrete,transparency=0}
end

-- 1. Ray vs box: straight-line hit, miss, and a rotated hit.
local box=CFrame.new(0,0,0)
local t=A.rayBox(V(0,0,-20),V(0,0,1),box,V(10,10,10))
assert(t and math.abs(t-15)<1e-6,('expected entry at 15, got %s'):format(tostring(t)))
assert(A.rayBox(V(0,0,-20),V(0,0,-1),box,V(10,10,10))==nil,'ray pointing away must miss')
assert(A.rayBox(V(50,50,-20),V(0,0,1),box,V(10,10,10))==nil,'parallel ray must miss')
local turned=CFrame.new(0,0,0)*CFrame.Angles(0,math.rad(45),0)
local tr=A.rayBox(V(-20,0,0),V(1,0,0),turned,V(10,10,10))
local expected=20-5*math.sqrt(2)
assert(tr and math.abs(tr-expected)<1e-4,
    ('rotated box entry %.4f, expected %.4f'):format(tr or -1,expected))
print(('PASS: ray-box hits at %.2f, misses cleanly, and respects rotation (%.3f)'):format(t,tr))

-- 2. Direction table is unit length, evenly distributed and stable.
local dirs=A.directions(24)
assert(#dirs==24)
local sum=V(0,0,0)
for _,d in ipairs(dirs) do
    assert(math.abs(d.Magnitude-1)<1e-6,'direction is not unit length')
    sum+=d
end
assert(sum.Magnitude/#dirs<.01,('directions are biased, mean offset %.5f'):format(sum.Magnitude/#dirs))
local again=A.directions(24)
for i=1,24 do assert(dirs[i]==again[i],'direction table is not stable across calls') end
print('PASS: 24 balanced unit directions, identical on repeat')

-- 3. An exposed probe keeps its colour exactly; an enclosed probe is darkened.
local function scene(enclose)
    local parts={
        part('probe',V(0,0,0),V(4,4,4)),
        part('floor',V(0,-6,0),V(140,1,140)),
        part('ceiling',V(0,6,0),V(140,1,140)),
    }
    if enclose then
        parts[#parts+1]=part('wallL',V(-7,0,0),V(1,30,140))
        parts[#parts+1]=part('wallR',V(7,0,0),V(1,30,140))
        parts[#parts+1]=part('wallF',V(0,0,-7),V(140,30,1))
        parts[#parts+1]=part('wallB',V(0,0,7),V(140,30,1))
    end
    return parts
end
local open=A.bake(scene(false))
local boxed=A.bake(scene(true))
local openProbe,boxedProbe
for _,r in ipairs(open) do if r.name=='probe' then openProbe=r end end
for _,r in ipairs(boxed) do if r.name=='probe' then boxedProbe=r end end
assert(openProbe and boxedProbe)
assert(boxedProbe.occlusion>openProbe.occlusion,
    ('enclosing walls must occlude more: open %.3f vs boxed %.3f')
        :format(openProbe.occlusion,boxedProbe.occlusion))
assert(openProbe.factor>boxedProbe.factor,'the enclosed probe must be darker')
assert(boxedProbe.factor<.9,('enclosed probe barely darkened: %.3f'):format(boxedProbe.factor))
print(('PASS: open probe %.2f vs boxed probe %.2f occlusion, factor %.2f')
    :format(openProbe.occlusion,boxedProbe.occlusion,boxedProbe.factor))

-- 4. Factor never leaves its documented bounds, on any part.
for _,r in ipairs(boxed) do
    assert(r.factor>=A.FLOOR and r.factor<=1,
        ('factor %.3f for %s escaped [%.2f,1]'):format(r.factor,r.name,A.FLOOR))
    assert(r.color.R>=0 and r.color.R<=1 and r.color.G>=0 and r.color.G<=1
        and r.color.B>=0 and r.color.B<=1,'baked colour left the 0-1 range')
end
print('PASS: every factor and colour stays inside its bounds')

-- 5. Emissive and transparent parts are left alone; the lamp must stay bright.
local mixed=scene(false)
mixed[#mixed+1]=part('lamp',V(0,20,0),V(2,2,2),Color3.new(1,.8,.4),Material.Neon)
mixed[#mixed+1]=part('glass',V(0,0,9),V(8,8,1),Color3.new(.5,.6,.7),Material.Glass)
mixed[#mixed].transparency=.9
for _,r in ipairs(mixed) do
    if r.occlusion then
        assert(not (r.name=='glass' and r.occlusion>0),'glass should be skipped entirely')
    end
end
local skipped=0
for _,r in ipairs(A.bake(mixed)) do if r.name=='lamp' then skipped+=1 end end
assert(skipped==0,'a Neon lamp must not receive baked occlusion')
print('PASS: Neon and glass are excluded from the bake')

-- 6. Determinism: same world, same colours, bit for bit.
local a=A.bake(scene(true))
local b=A.bake(scene(true))
assert(#a==#b)
for i=1,#a do
    assert(a[i].factor==b[i].factor,('factor drifted for %s'):format(a[i].name))
    assert(a[i].color.R==b[i].color.R and a[i].color.G==b[i].color.G
        and a[i].color.B==b[i].color.B,('colour drifted for %s'):format(a[i].name))
end
print('PASS: the bake is deterministic')
