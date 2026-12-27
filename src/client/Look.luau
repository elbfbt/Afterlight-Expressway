-- Lighting presets. Applied locally, so a single player can switch without touching the server.
local Lighting=game:GetService('Lighting')
local Look={}
local C=Color3.fromRGB
local presets={
    dusk={ClockTime=18.35,Brightness=2.6,Ambient=C(96,104,126),OutdoorAmbient=C(122,132,158),ExposureCompensation=.18,
        FogColor=C(168,158,176),FogStart=900,FogEnd=3600,
        atmosphere={Density=.30,Offset=.15,Color=C(212,198,206),Decay=C(122,104,138),Glare=.18,Haze=1.5},
        bloom={Intensity=.85,Size=32,Threshold=1.14},
        grade={Brightness=.02,Contrast=.14,Saturation=.16,TintColor=C(255,244,238)},
        rays={Intensity=.32,Spread=.72},
        sky={StarCount=0},
        haze={Strength=.30,Amplitude=1.4,Frequency=2.2},
        shadowSoftness=.42,envDiffuse=.80,envSpecular=1.00},
    night={ClockTime=0.4,Brightness=1.15,Ambient=C(58,52,66),OutdoorAmbient=C(70,58,74),ExposureCompensation=.05,
        FogColor=C(96,58,74),FogStart=420,FogEnd=1900,
        atmosphere={Density=.44,Offset=.28,Color=C(168,132,150),Decay=C(74,34,58),Glare=.34,Haze=2.4},
        bloom={Intensity=1.5,Size=38,Threshold=1.02},
        grade={Brightness=-.02,Contrast=.22,Saturation=.26,TintColor=C(255,196,208)},
        rays={Intensity=.10,Spread=.62},
        sky={StarCount=0},
        haze={Strength=.22,Amplitude=1.1,Frequency=2.8},
        shadowSoftness=.55,envDiffuse=.68,envSpecular=1.00},
}
-- Every name below is a real, settable property of that class in this place's own
-- serialized Lighting (ShadowSoftness, EnvironmentDiffuseScale and EnvironmentSpecularScale
-- are all present in the file). Nothing is written to a name that is not on the list: the
-- old code probed the instance and a bad key still got through to the write, which is what
-- killed the client on "shadowSoftness is not a valid member of Lighting".
local LIGHTING={
    ClockTime=true,Brightness=true,Ambient=true,OutdoorAmbient=true,ExposureCompensation=true,
    FogColor=true,FogStart=true,FogEnd=true,GlobalShadows=true,
    ShadowSoftness=true,EnvironmentDiffuseScale=true,EnvironmentSpecularScale=true,
}
-- The preset's own keys, which are mapped onto real properties by hand and never written
-- to an instance under their own name.
local PRESET_ONLY={shadowSoftness=true,envDiffuse=true,envSpecular=true}
local CLASS={atmosphere='Atmosphere',bloom='BloomEffect',grade='ColorCorrectionEffect',rays='SunRaysEffect',sky='Sky',haze='HeatHazeEffect'}
local EFFECT={
    Atmosphere={Density=true,Offset=true,Color=true,Decay=true,Glare=true,Haze=true},
    BloomEffect={Intensity=true,Size=true,Threshold=true},
    ColorCorrectionEffect={Brightness=true,Contrast=true,Saturation=true,TintColor=true},
    SunRaysEffect={Intensity=true,Spread=true},
    Sky={StarCount=true,CelestialBodiesShown=true,SunAngularSize=true,MoonAngularSize=true},
    HeatHazeEffect={Strength=true,Frequency=true,Amplitude=true},
}
local function ensure(class)
    local found=Lighting:FindFirstChildOfClass(class)
    if found then return found end
    local ok,created=pcall(Instance.new,class)
    if not ok or not created then return nil end
    created.Parent=Lighting
    return created
end
-- Belt and braces on top of the allowlist: even a client whose class lags these names
-- cannot turn a preset into an error, only into one log line.
local function write(object,key,value)
    if not object then return end
    local ok=pcall(function() object[key]=value end)
    if not ok then warn(string.format('preset: could not set %s on %s, skipped',key,object.ClassName)) end
end
function Look.apply(name)
    local p=presets[name] or presets.dusk
    for k,v in pairs(p) do
        if type(v)~='table' and LIGHTING[k] then write(Lighting,k,v) end
    end
    for key,class in pairs(CLASS) do
        local values=p[key]
        if values then
            local object=ensure(class)
            local allowed=EFFECT[class]
            if object then
                for k,v in pairs(values) do
                    if allowed[k] then write(object,k,v)
                    else warn(string.format('preset: %s has no %s, skipped',class,k)) end
                end
            end
        end
    end
    -- Shadow softening and the reflection weights are real Lighting properties, but their
    -- preset keys are lower case, so they are mapped here by hand.
    if p.shadowSoftness then write(Lighting,'ShadowSoftness',p.shadowSoftness) end
    if p.envDiffuse then write(Lighting,'EnvironmentDiffuseScale',p.envDiffuse) end
    if p.envSpecular then write(Lighting,'EnvironmentSpecularScale',p.envSpecular) end
    return name
end
-- Every preset key checked against the allowlists. The startup test calls this, so a typo
-- in a preset fails the build instead of failing in a player's client.
function Look.audit()
    local bad={}
    for name,p in pairs(presets) do
        for k,v in pairs(p) do
            if type(v)=='table' then
                local class=CLASS[k]
                if not class then table.insert(bad,name..'.'..k..' (unknown effect)')
                else
                    for prop in pairs(v) do
                        if not EFFECT[class][prop] then table.insert(bad,name..'.'..k..'.'..prop) end
                    end
                end
            elseif not LIGHTING[k] and not PRESET_ONLY[k] then
                table.insert(bad,name..'.'..k)
            end
        end
    end
    table.sort(bad)
    return bad
end
function Look.rain(parent,on)
    local emitter=parent:FindFirstChild('Rain')
    if not on then if emitter then emitter:Destroy() end return end
    if emitter then return end
    emitter=Instance.new('ParticleEmitter');emitter.Name='Rain'
    emitter.Rate=900;emitter.Lifetime=NumberRange.new(.55,.9);emitter.Speed=NumberRange.new(150,190)
    emitter.SpreadAngle=Vector2.new(2,2);emitter.Size=NumberSequence.new(.42);emitter.Color=ColorSequence.new(C(206,214,224))
    emitter.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.62),NumberSequenceKeypoint.new(1,.92)})
    emitter.Acceleration=Vector3.new(0,-320,0);emitter.LightEmission=.2;emitter.LightInfluence=.2
    emitter.Rotation=NumberRange.new(0,0);emitter.EmissionDirection=Enum.NormalId.Bottom
    emitter.Parent=parent
end
return Look
