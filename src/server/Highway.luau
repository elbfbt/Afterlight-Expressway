local RS=game:GetService('ReplicatedStorage')
local S=RS:WaitForChild('Afterlight'); local Road=require(S.Road); local Frames=require(S.Frames); local Models=require(S.Models)
local Highway={}
local V=Vector3.new;local C=Color3.fromRGB
local segments=184
local spacing=Road.LENGTH/segments
local col={
    road=C(118,120,121), roadAlt=C(124,126,126), paint=C(248,248,240), green=C(21,116,86), greenDark=C(15,84,63),
    wall=C(146,148,145), wallSeam=C(96,99,97), barrier=C(202,201,193), steel=C(118,127,137),
    tunnel=C(86,87,97), asphaltDark=C(52,57,62),
}
local wallX,barrierX=26.4,-23.8
-- Offline only: builds the whole static world and returns the folder tree. The bake
-- tool (tools/bake_world.luau) runs this with Lune and serializes the result into the
-- place file, so the world exists the moment the file loads. Nothing calls it at runtime.
function Highway.generate()
    local t0=os.clock()
    local map=Instance.new('Folder');map.Name='Expressway'
    local surface=Instance.new('Folder');surface.Name='Drive surfaces';surface.Parent=map
    local paint=Instance.new('Folder');paint.Name='Traffic markings';paint.Parent=map
    local decor=Instance.new('Folder');decor.Name='Structures and scenery';decor.Parent=map
    local mat=Enum.Material
    -- The loader only exists on the server; the offline preview runs this file without
    -- one, so the require is optional and every mesh call degrades to its box part.
    local Uploaded=nil
    do
        local ok,mod=pcall(function() return require(game:GetService('ServerScriptService').Afterlight.UploadedAssets) end)
        if ok then Uploaded=mod end
    end
    local okA,AssetsMod=pcall(function() return require(S.Assets) end)
    local Assets=if okA and AssetsMod then AssetsMod else {Images={},Models={}}
    if not okA then warn('Afterlight: asset table missing, world meshes stay as box parts') end
    local function p(parent,name,sz,cf,color,material,hit)
        return Models.part(parent,name,sz,cf,color,material,true,hit)
    end
    -- Uploaded mesh with a SurfaceAppearance; the box part is the fallback and stays
    -- until the mesh is actually in, so a failed load leaves no hole.
    -- Never yield inside the world build: a slow asset fetch used to stall server
    -- startup past the join timeout. Jobs are queued and drained once the world exists.
    local queue={}
    local function mesh(part,name,id,color,normal,rough,emissive,key)
        local baked=if key then bakedMesh(key,part,color,normal,rough,emissive) else nil
        if baked then return baked end
        if not Uploaded or not id then return part end
        table.insert(queue,{part=part,name=name,id=id,color=color,normal=normal,rough=rough,emissive=emissive})
        return part
    end
    local function drain()
        for _,job in ipairs(queue) do
            if job.part.Parent then
                Uploaded.swap(job.part,job.id,function(m)
                    m.Name=job.name
                    m.Material=mat.SmoothPlastic
                    Uploaded.surfaceAppearance(m,job.color,job.normal,job.rough,job.emissive)
                end)
            end
        end
    end
    local CONC={Assets.Images.ConcreteAlbedo,Assets.Images.ConcreteNormal}
    local light=game:GetService('Lighting')
    light.ClockTime=18.35;light.Brightness=2.6;light.Ambient=C(112,120,142);light.OutdoorAmbient=C(122,132,158)
    light.EnvironmentDiffuseScale=.72;light.EnvironmentSpecularScale=.62;light.ExposureCompensation=.18
    light.GlobalShadows=true;light.FogEnd=3600;light.FogStart=900
    light.FogColor=C(168,158,176)
    local atm=Instance.new('Atmosphere');atm.Density=.30;atm.Offset=.15;atm.Color=C(212,198,206);atm.Decay=C(122,104,138);atm.Glare=.18;atm.Haze=1.5;atm.Parent=light
    local bloom=Instance.new('BloomEffect');bloom.Intensity=.85;bloom.Size=32;bloom.Threshold=1.05;bloom.Parent=light
    local grade=Instance.new('ColorCorrectionEffect');grade.Brightness=.02;grade.Contrast=.14;grade.Saturation=.16;grade.TintColor=C(255,244,238);grade.Parent=light
    local rays=Instance.new('SunRaysEffect');rays.Intensity=.10;rays.Spread=.55;rays.Parent=light
    -- Harbour: one flat water part, permanently. No runtime terrain generation. A
    -- FillBlock of any size here costs the server its first seconds and leaves a
    -- joining player staring at water, so terrain is not used at all.
    local ground=p(decor,'Harbour water plane',V(3900,3,5050),CFrame.new(0,-25,0),C(38,58,74),mat.Water,false)
    ground.CastShadow=false
    local rnd=Random.new(4712)
    for i=0,segments-1 do
        local s=(i+.5)*spacing
        local cf=Frames.at(s)
        local slab=p(surface,'Asphalt',V(Road.WIDTH,1.32,spacing+3.25),cf*CFrame.new(0,-.66,0),if i%5==0 then col.roadAlt else col.road,mat.Concrete,true)
        slab=mesh(slab,'Asphalt',Assets.Models.RoadSlab,Assets.Images.AsphaltAlbedo,Assets.Images.AsphaltNormal,Assets.Images.AsphaltRoughness,'road_slab')
        slab.CustomPhysicalProperties=PhysicalProperties.new(1,1,.03,1,1)
        -- edge lines both sides, dashed lane dividers, green safety stripe on the right shoulder
        for _,x in ipairs({-17.3,17.3}) do
            p(paint,'Edge line',V(.42,.05,spacing+2.2),cf*CFrame.new(x,.032,0),col.paint,mat.SmoothPlastic,false).CastShadow=false
        end
        p(paint,'Safety stripe',V(1.5,.06,spacing+2.2),cf*CFrame.new(21.4,.034,0),col.green,mat.SmoothPlastic,false).CastShadow=false
        p(paint,'Safety stripe edge',V(.22,.06,spacing+2.2),cf*CFrame.new(20.55,.035,0),col.greenDark,mat.SmoothPlastic,false).CastShadow=false
        for _,x in ipairs({-6,6}) do
            p(paint,'Lane dash',V(.40,.05,spacing*.44),cf*CFrame.new(x,.031,2),col.paint,mat.SmoothPlastic,false).CastShadow=false
        end
        -- right: stepped concrete noise wall with dark seams
        mesh(p(decor,'Noise wall lower',V(1.5,7.4,spacing+3.3),cf*CFrame.new(wallX,1.9,0),col.wall,mat.Concrete,true),'Noise wall lower',Assets.Models.NoiseWallLower,CONC[1],CONC[2],nil,'noise_wall_lower')
        mesh(p(decor,'Noise wall upper',V(1.1,9.6,spacing+3.3),cf*CFrame.new(wallX+.42,10.2,0),col.wall,mat.Concrete,true),'Noise wall upper',Assets.Models.NoiseWallUpper,CONC[1],CONC[2],nil,'noise_wall_upper')
        mesh(p(decor,'Noise wall cap',V(1.7,.55,spacing+3.3),cf*CFrame.new(wallX+.30,15.2,0),col.wallSeam,mat.Concrete,false),'Noise wall cap',Assets.Models.NoiseWallCap,CONC[1],CONC[2],nil,'noise_wall_cap')
        p(decor,'Wall seam',V(.14,15.4,.62),cf*CFrame.new(wallX-.76,7.5,-spacing*.5),col.wallSeam,mat.Concrete,false)
        p(decor,'Wall shadow line',V(.10,.34,spacing+3.2),cf*CFrame.new(wallX-.77,5.5,0),col.wallSeam,mat.Concrete,false).CastShadow=false
        -- left: low jersey barrier with a green base band
        local jersey=p(decor,'Jersey barrier',V(1.9,2.64,spacing+3.3),cf*CFrame.new(barrierX,1.32,0),col.barrier,mat.Concrete,true)
        mesh(jersey,'Jersey barrier',Assets.Models.JerseyBarrier,CONC[1],CONC[2],nil,'jersey_barrier')
        p(decor,'Barrier green band',V(.10,.62,spacing+3.2),cf*CFrame.new(barrierX+.97,.32,0),col.green,mat.SmoothPlastic,false).CastShadow=false
        if i%4==0 then
            p(decor,'Marker post',V(.16,.9,.16),cf*CFrame.new(wallX-.85,1.9,0),col.paint,mat.SmoothPlastic,false).CastShadow=false
        end
        if i%5==2 then
            local pole=p(decor,'Lamp post',V(.46,19,.46),cf*CFrame.new(-25.2,8.6,0),col.steel,mat.Metal,false)
            p(decor,'Lamp arm',V(4.6,.32,.42),cf*CFrame.new(-23.2,18.1,0),col.steel,mat.Metal,false)
            local head=p(decor,'Lamp head',V(2.0,.30,.70),cf*CFrame.new(-21.2,17.95,0),C(255,214,150),mat.Neon,false)
            head.CastShadow=false
            if i%10==2 then
                local lamp=Instance.new('SpotLight');lamp.Color=C(255,205,150);lamp.Range=95;lamp.Angle=95;lamp.Brightness=1.9
                lamp.Shadows=false;lamp.Face=Enum.NormalId.Bottom;lamp.Parent=head
            end
            pole.CastShadow=false
        end
        if i%3==1 then
            local side=if i%2==0 then -1 else 1
            local base=cf*CFrame.new(side*(if side>0 then 31.5 else -29),-2,0)
            local trunk=p(decor,'Tree trunk',V(1.1,9,1.1),base*CFrame.new(0,4.5,0),C(74,58,44),mat.Wood,false)
            trunk.Shape=Enum.PartType.Cylinder
            trunk.CFrame=trunk.CFrame*CFrame.Angles(0,0,math.rad(90))
            trunk.Size=V(9,1.1,1.1)
            for k=1,3 do
                local ball=p(decor,'Foliage',V(7.5-k*1.3,6.4-k*.9,7.5-k*1.3),base*CFrame.new(rnd:NextNumber(-1.4,1.4),10+k*2.1,rnd:NextNumber(-1.4,1.4)),C(46+k*4,78+k*5,50+k*3),mat.LeafyGrass,false)
                ball.Shape=Enum.PartType.Ball
                -- leaf translucency: a thin shell that catches the sun from behind
                ball.Transparency=.06
                local glow=p(decor,'Leaf glow',V(7.0-k*1.3,5.9-k*.9,7.0-k*1.3),ball.CFrame,C(96+k*6,132+k*8,84+k*6),mat.Neon,false)
                glow.Shape=Enum.PartType.Ball
                glow.Transparency=.86
                glow.CastShadow=false
            end
        end
        if s>3100 and s<3540 then
            for _,side in ipairs({-1,1}) do
                mesh(p(decor,'Tunnel wall',V(.94,15,spacing+3.45),cf*CFrame.new(side*24.45,7.1,0),col.tunnel,mat.Concrete,false),'Tunnel wall',Assets.Models.TunnelWall,CONC[1],CONC[2],nil,'tunnel_wall')
                p(decor,'Tunnel luminaire',V(.66,.14,spacing*.6),cf*CFrame.new(side*17.5,14.1,0),C(255,216,155),mat.Neon,false).CastShadow=false
            end
            p(decor,'Tunnel roof',V(50,.8,spacing+3.42),cf*CFrame.new(0,14.6,0),C(53,61,73),mat.Concrete,false)
            if i%3==0 then
                local fixture=p(decor,'Tunnel fixture',V(1.9,.22,.62),cf*CFrame.new(0,13.95,0),C(255,193,124),mat.Neon,false)
                fixture.CastShadow=false
                -- light shaft: a cone of transparent geometry under each fixture, the
                -- cheapest honest stand-in for volumetric light in a tunnel
                local shaft=p(decor,'Light shaft',V(9.5,13,.9),cf*CFrame.new(0,7.4,0),C(255,208,150),mat.Neon,false)
                shaft.Transparency=.93
                shaft.CastShadow=false
                shaft.CanQuery=false
                local lamp=Instance.new('PointLight');lamp.Color=C(255,208,150);lamp.Range=28;lamp.Brightness=1.4;lamp.Shadows=false;lamp.Parent=fixture
            end
        end
    end
    -- skyline: box towers with window rows and mullions
    for i=1,84 do
        local side=if i%2==0 then -1 else 1
        local x=side*rnd:NextNumber(700,1520);local z=rnd:NextNumber(-1400,1420)
        local h=rnd:NextNumber(26,150);local w=rnd:NextNumber(20,72);local depth=rnd:NextNumber(26,66)
        local tone=rnd:NextInteger(46,96)
        local pick=if h>100 then Assets.Models.TowerB elseif w>44 then Assets.Models.TowerC else Assets.Models.TowerA
        local body=mesh(p(decor,'Skyline tower',V(w,h,depth),CFrame.new(x,h/2-23,z),C(tone,tone+8,tone+22),mat.Concrete,false),'Skyline tower',pick,Assets.Images.WindowGrid,nil,nil,Assets.Images.WindowGridEmissive)
        body.CastShadow=false
        if typeof(body)=='Instance' and body:IsA('MeshPart') then
            body.Size=V(w,h,depth)
            body.CFrame=CFrame.new(x,h/2-23,z)
        end
        local rows=math.max(2,math.floor(h/11))
        for j=1,rows do
            local y=-20+j*11
            local lit=if (i+j)%4==0 then C(236,190,126) elseif (i+j)%3==0 then C(150,206,222) else C(96,132,158)
            p(decor,'Window row',V(.12,.62,depth*.62),CFrame.new(x-side*(w/2+.10),y,z),lit,mat.Neon,false).CastShadow=false
        end
        for m=1,3 do
            p(decor,'Mullion',V(.16,h*.82,.42),CFrame.new(x-side*(w/2+.08),h*.30,z-depth*.32+(m-1)*depth*.32),C(28,34,44),mat.SmoothPlastic,false).CastShadow=false
        end
    end
    local function gate(index,s,txt,greenSign)
        local cf=Frames.at(s);local tint=if index==0 then C(87,230,199) else C(150,214,238)
        for _,a in ipairs({-1,1}) do
            p(decor,'Gantry pole',V(.72,13,.63),cf*CFrame.new(a*25,6.5,0),col.steel,mat.Metal,false)
            p(decor,'Gantry brace',V(.34,4.2,.34),cf*CFrame.new(a*25,12.6,0),col.steel,mat.Metal,false)
        end
        p(decor,'Gantry rail',V(51,.55,.67),cf*CFrame.new(0,12.9,0),col.steel,mat.Metal,false)
        p(decor,'Gantry lattice',V(51,.16,.16),cf*CFrame.new(0,12.2,0),col.steel,mat.Metal,false)
        local sign=p(decor,txt,V(13.4,3.0,.4),cf*CFrame.new(0,11.2,.5),if greenSign then C(19,112,74) else C(18,32,44),mat.SmoothPlastic,false)
        local g=Instance.new('SurfaceGui');g.Face=Enum.NormalId.Back;g.CanvasSize=Vector2.new(512,116);g.LightInfluence=0;g.Parent=sign
        -- Bold via rich text rather than Font/FontFace: the offline bake tool has no Font
        -- type, and the legacy Font property no longer serializes.
        local l=Instance.new('TextLabel');l.Size=UDim2.fromScale(1,1);l.BackgroundTransparency=1;l.RichText=true;l.TextColor3=if greenSign then C(246,250,246) else tint;l.TextScaled=true;l.Text='<b>'..txt..'</b>';l.Parent=g
    end
    gate(0,Road.START,'AFTERLIGHT EXPRESSWAY   /   START',true)
    for i,s in ipairs(Road.CHECKPOINTS) do gate(i,s,'CHECKPOINT  '..i,i%2==0) end
    print(string.format('Afterlight: world generated in %.2fs', os.clock()-t0))
    return surface
end

-- Runtime: the world is already in Workspace in the place file. This only checks it is
-- there, reports the count, and starts the optional mesh upgrade in the background.
function Highway.build()
    local t0=os.clock()
    local map=workspace:FindFirstChild('Expressway')
    local built=0
    for _,d in ipairs(workspace:GetDescendants()) do
        if d:IsA('BasePart') then built=built+1 end
    end
    pcall(function() workspace:SetAttribute('WorldBuilt',built>100) end)
    print(string.format('Afterlight: baked world in place, %d parts (%.2fs)', built, os.clock()-t0))
    if not map then
        warn('Afterlight: the baked world is missing from the place file')
    end
    if task and task.spawn then task.spawn(Highway.upgrade) end
    return map and map:FindFirstChild('Drive surfaces')
end

-- The uploads cannot be baked into the file (InsertService loads them per server), so
-- the baked world is box parts. Once it is on screen we swap the structural parts for
-- the uploaded meshes. Every swap is guarded and a failure leaves the box in place,
-- so the world is never left with a hole.
function Highway.upgrade()
    local ok,Uploaded=pcall(function()
        return require(game:GetService('ServerScriptService').Afterlight.UploadedAssets)
    end)
    if not ok or not Uploaded then return end
    local okA,Assets=pcall(function() return require(RS:WaitForChild('Afterlight').Assets) end)
    if not okA or not Assets then return end
    local M=Assets.Models
    local SPEC={
        ['Asphalt']={M.RoadSlab,'road_slab'},
        ['Noise wall lower']={M.NoiseWallLower,'noise_wall_lower'},
        ['Noise wall upper']={M.NoiseWallUpper,'noise_wall_upper'},
        ['Noise wall cap']={M.NoiseWallCap,'noise_wall_cap'},
        ['Jersey barrier']={M.JerseyBarrier,'jersey_barrier'},
        ['Tunnel wall']={M.TunnelWall,'tunnel_wall'},
    }
    local map=workspace:FindFirstChild('Expressway')
    if not map then return end
    local swapped=0
    for _,d in ipairs(map:GetDescendants()) do
        local spec=SPEC[d.Name]
        if spec and spec[1] and d:IsA('Part') and not d:IsA('MeshPart') then
            local okSwap=pcall(function() Uploaded.swap(d,spec[1]) end)
            if okSwap then swapped=swapped+1 end
        end
    end
    print(string.format('Afterlight: %d structural parts upgraded to uploaded meshes', swapped))
end

return Highway
