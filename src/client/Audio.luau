local Rep=game:GetService('ReplicatedStorage'); local Shared=Rep:WaitForChild('Afterlight');local IDs=require(Shared.AudioAssets)
local Audio={}
-- Sounds that ship inside the Roblox client itself, used when an uploaded id does not
-- resolve: a loop that always plays beats a silent engine.
local BUILTIN={
    EngineLow='rbxasset://sounds/bass.wav',
    EngineHigh='rbxasset://sounds/bass.wav',
    Wind='rbxasset://sounds/swoosh.wav',
    Tyre='rbxasset://sounds/impact_water.mp3',
    Bump='rbxasset://sounds/hit.wav',
    Gate='rbxasset://sounds/electronicpingshort.wav',
    Traffic='rbxasset://sounds/bass.wav',
}
local build
local function make(parent,name,looped)
    local ok,s=pcall(function() return build(parent,name,looped) end)
    if not ok then
        warn('Afterlight audio: '..name..' could not be created: '..tostring(s))
        return nil
    end
    return s
end
function build(parent,name,looped)
    local id=Shared:GetAttribute(name) or IDs[name]
    local s=Instance.new('Sound')
    s.Name=name;s.Looped=looped;s.Volume=0
    s.RollOffMinDistance=14;s.RollOffMaxDistance=140
    local uploaded=id and id~=0
    s.SoundId=if uploaded then 'rbxassetid://'..id else (BUILTIN[name] or '')
    s.Parent=parent
    if looped then s:Play() end
    if uploaded and BUILTIN[name] then
        -- If the upload does not resolve, swap in the built-in rather than stay silent.
        task.delay(2.5,function()
            if s.Parent and not s.IsLoaded then
                s.SoundId=BUILTIN[name]
                if looped then s:Play() end
                warn('Afterlight audio: '..name..' id '..tostring(id)..' did not resolve, using the built-in sound')
            end
        end)
    end
    return s
end
function Audio.new(anchor)
    local set={low=make(anchor,'EngineLow',true),high=make(anchor,'EngineHigh',true),wind=make(anchor,'Wind',true),tyre=make(anchor,'Tyre',true),bump=make(anchor,'Bump',false),gate=make(anchor,'Gate',false)}
    -- One line in the log says whether the ids resolved in this place, instead of leaving
    -- it to guesswork: the count is the check.
    task.delay(4,function()
        -- only the loops: a one-shot is not loaded until the first time it plays
        pcall(function()
            local loaded,total=0,0
            for _,sound in pairs(set) do
                if sound and sound.Looped then
                    total+=1
                    if sound.IsLoaded then loaded+=1 end
                end
            end
            print(string.format('Afterlight audio: %d/%d sounds loaded',loaded,total))
        end)
    end)
    return set
end
function Audio.pass(anchor) return make(anchor,'Traffic',true) end
local function set(s,volume,pitch)
    if s then s.Volume=volume;s.PlaybackSpeed=pitch end
end
function Audio.update(a,d,hood)
    if not a then return end
    local mix=math.clamp((d.rpm-2200)/3000,0,1)
    local load=.62+.38*d.gas
    local speed=math.abs(d.v)
    -- The engine note has to climb with speed: the sample pitch is driven by the rev range
    -- the physics already produces, idle to redline, so it rises through every gear.
    local rev=math.clamp(d.rpm/6800,0,1)
    set(a.low,(1-mix)*load*(if hood then .51 else .62),.52+rev*1.05)
    set(a.high,mix*load*(if hood then .43 else .54),.62+rev*1.15)
    set(a.wind,math.clamp((speed-18)/190,0,.9)*(if hood then .41 else .53),.66+speed/162)
    -- Tyre scrub is driven by the worst per-wheel slip ratio the physics produced,
    -- so the squeal starts when a wheel actually breaks traction.
    local slip=math.clamp(d.slip or 0,0,1)
    local scrub=math.clamp(slip*1.6,0,1)
    set(a.tyre,scrub*(.35+.65*math.clamp(speed/210,0,1))*.82,.80+math.min(speed/330,.42)+slip*.18)
end
function Audio.one(s,volume,pitch)
    if s then s.Volume=volume;s.PlaybackSpeed=pitch;s:Play() end
end
return Audio
