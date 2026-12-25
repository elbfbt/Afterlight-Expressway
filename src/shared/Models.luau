local Models={}
local Pl={
    body=Color3.fromRGB(54,60,70), dark=Color3.fromRGB(14,20,26), glass=Color3.fromRGB(26,36,46),
    lamp=Color3.fromRGB(238,244,238), tail=Color3.fromRGB(196,26,34), stop=Color3.fromRGB(255,52,44),
    silver=Color3.fromRGB(158,166,172), rim=Color3.fromRGB(196,202,206), tire=Color3.fromRGB(22,24,27),
    orange=Color3.fromRGB(255,142,42), carbon=Color3.fromRGB(26,29,33), chrome=Color3.fromRGB(206,212,216),
    plate=Color3.fromRGB(236,238,232), plateInk=Color3.fromRGB(26,32,40),
}
Models.Colors=Pl
Models.Paints={
    Color3.fromRGB(224,227,229),Color3.fromRGB(30,36,44),Color3.fromRGB(158,30,40),
    Color3.fromRGB(44,72,148),Color3.fromRGB(120,124,128),Color3.fromRGB(96,72,44),
    Color3.fromRGB(214,206,190),Color3.fromRGB(24,72,88),
}
local F=Vector3.new
function Models.part(group,name,size,cf,color,mat,anchored,collide)
    local p=Instance.new('Part')
    p.Name,p.Size,p.CFrame,p.Material,p.Color=name,size,cf,mat,color
    p.Anchored,p.CanCollide,p.CanTouch=anchored,collide,false
    p.CanQuery=collide
    p.TopSurface,p.BottomSurface=Enum.SurfaceType.Smooth,Enum.SurfaceType.Smooth
    p.Parent=group
    return p
end
local function shell(m,cf,paint,kind,groundOffset)
    local out={tail={},signals={},wheels={},wheelBases={}}
    local mat=Enum.Material
    local function p(name,size,offset,color,material,shape,transparency)
        if type(offset)=='table' then offset=offset[1] end
        local part=Models.part(m,name,F(size[1],size[2],size[3]),cf*offset,color,material or mat.Metal,true,false)
        part.Massless=true
        if shape then part.Shape=shape end
        if transparency then part.Transparency=transparency end
        part.CastShadow=name~='Glass' and name~='Side glass'
        return part
    end
    local A=CFrame.Angles
    local bus=kind==3
    local van=kind==2
    local L=if bus then 20.0 elseif van then 15.8 else 15.4
    local W=if bus then 7.5 elseif van then 6.8 else 6.6
    local H=if bus then 3.9 elseif van then 3.1 else 1.62
    p('Body',{W,H,L-1.1},{CFrame.new(0,H/2-.42,0)},paint,mat.Metal)
    p('Sill',{W+.08,.44,L*.62},{CFrame.new(0,-.30,.1)},Pl.dark,mat.SmoothPlastic)
    p('Shoulder',{W-.14,.46,L*.74},{CFrame.new(0,H-.34,-.1)},paint,mat.Metal)
    if bus or van then
        p('Windscreen',{W-.7,1.1,.14},{CFrame.new(0,H-.55,-L/2+.42)},Pl.glass,mat.Glass,nil,.15)
        for j=-1,1 do
            p('Side glass',{.09,1.0,2.5},{CFrame.new(W/2+.02,H-.62,j*3.2)},Pl.glass,mat.Glass,nil,.2)
            p('Side glass',{.09,1.0,2.5},{CFrame.new(-W/2-.02,H-.62,j*3.2)},Pl.glass,mat.Glass,nil,.2)
        end
        p('Rear door',{W-.5,H-.9,.12},{CFrame.new(0,H/2-.1,L/2-.06)},paint,mat.Metal)
    else
        p('Nose',{W-.34,.86,1.9},{CFrame.new(0,.30,-L/2+.9)*A(math.rad(6),0,0)},paint,mat.Metal)
        p('Hood',{W-.52,.30,4.5},{CFrame.new(0,1.0,-4.35)*A(math.rad(-3.4),0,0)},paint,mat.Metal)
        p('Cowl',{W-.5,.26,.7},{CFrame.new(0,1.12,-2.05)},Pl.dark,mat.SmoothPlastic)
        p('Windscreen',{W-1.0,.11,3.05},{CFrame.new(0,1.72,-.95)*A(math.rad(-33),0,0)},Pl.glass,mat.Glass,nil,.18)
        p('Roof',{W-1.86,.22,3.4},{CFrame.new(0,2.30,.60)},paint,mat.Metal)
        for _,s in ipairs({-1,1}) do
            p('C pillar',{.30,.20,1.5},{CFrame.new(s*(W/2-.98),2.12,2.55)*A(math.rad(18),0,s*math.rad(-6))},paint,mat.Metal)
        end
        p('Rear glass',{W-1.9,.11,2.5},{CFrame.new(0,1.88,3.05)*A(math.rad(35),0,0)},Pl.glass,mat.Glass,nil,.18)
        for _,s in ipairs({-1,1}) do
            p('Side glass',{.10,.86,2.9},{CFrame.new(s*(W/2-.52),1.86,.85)*A(0,0,s*math.rad(7))},Pl.glass,mat.Glass,nil,.2)
            p('A pillar',{.14,1.2,.16},{CFrame.new(s*(W/2-.62),1.86,-1.85)*A(math.rad(-33),0,0)},Pl.dark,mat.SmoothPlastic)
            p('B pillar',{.13,1.0,.18},{CFrame.new(s*(W/2-.56),1.82,.70)},Pl.dark,mat.SmoothPlastic)
            p('Door gap',{.07,1.05,.10},{CFrame.new(s*(W/2+.005),.85,2.42)},Pl.dark,mat.SmoothPlastic)
            p('Door handle',{.14,.16,.62},{CFrame.new(s*(W/2+.06),.72,.55)},Pl.chrome,mat.Metal)
            p('Mirror arm',{.30,.14,.14},{CFrame.new(s*(W/2+.12),1.52,-1.55)},Pl.dark,mat.SmoothPlastic)
            p('Mirror',{.52,.30,.72},{CFrame.new(s*(W/2+.36),1.55,-1.62)},paint,mat.Metal)
            p('Rear arch',{.30,.66,3.5},{CFrame.new(s*(W/2-.02),.44,4.45)},paint,mat.Metal)
            p('Front arch',{.28,.56,3.4},{CFrame.new(s*(W/2-.03),.40,-4.5)},paint,mat.Metal)
            p('Side skirt',{.22,.30,5.6},{CFrame.new(s*(W/2+.02),-.42,.15)},Pl.carbon,mat.SmoothPlastic)
        end
        p('Trunk',{W-.42,.34,2.9},{CFrame.new(0,1.06,5.55)},paint,mat.Metal)
        p('Trunk lip',{W-.62,.16,.55},{CFrame.new(0,1.26,L/2-.55)},Pl.carbon,mat.SmoothPlastic)
        p('Rear bumper',{W-.16,.72,1.3},{CFrame.new(0,.10,L/2-.42)},paint,mat.Metal)
        p('Diffuser',{W-1.5,.40,.7},{CFrame.new(0,-.36,L/2-.14)},Pl.carbon,mat.SmoothPlastic)
        for _,dx in ipairs({-1.75,-1.05,1.05,1.75}) do
            local tip=p('Exhaust',{.44,.34,.34},{CFrame.new(dx,-.34,L/2+.10)*A(0,math.rad(90),0)},Pl.chrome,mat.Metal,Enum.PartType.Cylinder)
            tip.CastShadow=false
        end
        p('Wing blade',{W-1.8,.12,1.05},{CFrame.new(0,2.22,L/2-.28)*A(math.rad(-7),0,0)},Pl.carbon,mat.SmoothPlastic)
        for _,s in ipairs({-1,1}) do
            p('Wing support',{.14,.70,.26},{CFrame.new(s*(W/2-1.35),1.83,L/2-.40)},Pl.carbon,mat.SmoothPlastic)
        end
        p('Front bumper',{W-.2,.62,1.05},{CFrame.new(0,.10,-L/2+.30)},paint,mat.Metal)
        p('Grille',{2.9,.40,.12},{CFrame.new(0,.34,-L/2+.02)},Pl.carbon,mat.SmoothPlastic)
        p('Splitter',{W-1.2,.12,.72},{CFrame.new(0,-.40,-L/2+.30)},Pl.carbon,mat.SmoothPlastic)
    end
    for i,s in ipairs({-1,1}) do
        local tail=p('Tail lamp',{2.30,.24,.10},{CFrame.new(s*(W/2-1.36),.60,L/2+.005)},Pl.tail,mat.Neon)
        tail.CastShadow=false;out.tail[i]=tail
        local signal=p('Turn signal',{.34,.16,.09},{CFrame.new(s*(W/2-.30),.52,L/2+.010)},Pl.dark,mat.SmoothPlastic)
        out.signals[i]=signal
        local head=p('Head lamp',{1.25,.24,.10},{CFrame.new(s*(W/2-.86),.62,-L/2-.005)},Pl.lamp,mat.Neon)
        head.CastShadow=false
    end
    p('Rear valance',{W-.9,.30,.16},{CFrame.new(0,-.24,L/2+.02)},Pl.carbon,mat.SmoothPlastic)
    p('Plate',{1.32,.30,.06},{CFrame.new(0,.06,L/2+.03)},Pl.plate,mat.SmoothPlastic)
    p('Plate text',{1.02,.17,.02},{CFrame.new(0,.06,L/2+.065)},Pl.plateInk,mat.SmoothPlastic)
    p('Front plate',{1.24,.28,.06},{CFrame.new(0,.02,-L/2-.02)},Pl.plate,mat.SmoothPlastic)
    p('Light bar',{W-2.9,.09,.08},{CFrame.new(0,.60,L/2+.012)},Pl.tail,mat.Neon)
    local zF=if bus then -6.6 else -4.55
    local zR=if bus then 6.2 else 4.5
    -- Wheels come from the bodywork's own bounding box, not fixed offsets: the track is
    -- measured off the flanks so the tyres sit proud of the panels instead of inside them,
    -- and the tyre bottom is placed on the ground line the caller passes in.
    local blx,bly,blz,bhx,bhy,bhz=math.huge,math.huge,math.huge,-math.huge,-math.huge,-math.huge
    for _,d in ipairs(m:GetChildren()) do
        if d:IsA('BasePart') then
            local q,h=d.CFrame.Position,d.Size/2
            blx=math.min(blx,q.X-h.X);bly=math.min(bly,q.Y-h.Y);blz=math.min(blz,q.Z-h.Z)
            bhx=math.max(bhx,q.X+h.X);bhy=math.max(bhy,q.Y+h.Y);bhz=math.max(bhz,q.Z+h.Z)
        end
    end
    local radius=if bus then 1.42 else math.min(1.30,(bhy-bly)*0.43)
    local tyreW=if bus then 0.72 else 0.62
    local track=bhx-tyreW*0.5+0.10 -- tyre outer face just proud of the flank, inner tucked under it
    local centreY=-groundOffset+radius
    local bases={F(-track,centreY,zF),F(track,centreY,zF),F(-track,centreY,zR),F(track,centreY,zR)}
    for i,at in ipairs(bases) do
        local tyre=p('Tyre',{tyreW,radius*2,radius*2},{CFrame.new(at.X,at.Y,at.Z)},Pl.tire,mat.SmoothPlastic,Enum.PartType.Cylinder)
        local face=p('Rim',{tyreW+.03,radius*1.52,radius*1.52},{CFrame.new(at.X,at.Y,at.Z)},Pl.rim,mat.Metal,Enum.PartType.Cylinder)
        local hub=p('Hub',{tyreW+.07,radius*.42,radius*.42},{CFrame.new(at.X,at.Y,at.Z)},Pl.dark,mat.SmoothPlastic,Enum.PartType.Cylinder)
        local group={tyre,face,hub}
        for k=0,4 do
            local a=k*math.tau/5
            table.insert(group,p('Spoke',{tyreW+.05,radius*1.34,.20},{CFrame.new(at.X,at.Y,at.Z)*A(a,0,0)},Pl.rim,mat.Metal))
        end
        table.insert(group,p('Caliper',{.30,.46,.34},{CFrame.new(at.X,at.Y+.62,at.Z)},Pl.orange,mat.SmoothPlastic))
        out.wheels[i]=group
        out.wheelBases[i]=at
    end
    return out
end
-- groundOffset is how far the model's origin sits above the road: the player's car hangs
-- off the chassis (2.28), traffic sits on its own frame (1.72). The wheels use it so they
-- always land on the road rather than floating or sinking.
function Models.visual(parent,name,cf,paint,kind,groundOffset)
    local m=Instance.new('Model');m.Name=name
    local anchor=Models.part(m,'VisualOrigin',F(.1,.1,.1),cf,Pl.dark,Enum.Material.SmoothPlastic,true,false)
    anchor.Transparency=1;anchor.CastShadow=false;m.PrimaryPart=anchor
    local props=shell(m,cf,paint,kind,groundOffset or 1.72)
    m.Parent=parent
    return m,props
end
function Models.physics(parent,owner,cf)
    local m=Instance.new('Model');m.Name='Coupe_'..owner.UserId
    local core=Models.part(m,'Chassis',F(5.95,1.18,13.1),cf,Pl.dark,Enum.Material.Metal,true,true)
    core.Transparency=1;core.CastShadow=false
    core.CustomPhysicalProperties=PhysicalProperties.new(1.20,.9,.04,1,1)
    m.PrimaryPart=core;m.Parent=parent
    return m,core
end
return Models
