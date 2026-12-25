-- The lighting preset must never write a property name that does not exist: that error
-- killed the client once already. Every key is checked against an allowlist, the allowlist
-- is checked against the presets themselves, then both presets are applied to a mock
-- Lighting to prove the writes land and nothing warns.
local fs=require('@lune/fs');local luau=require('@lune/luau');local r=require('@lune/roblox')
local place=r.deserializePlace(fs.readFile('afterlight.rbxl'))
local src=place:GetService('StarterPlayer').StarterPlayerScripts.Afterlight.Look.Source
local warnings={}
local function effect(class) return {ClassName=class} end
local lighting={ClassName='Lighting'}
local children={Atmosphere=effect('Atmosphere'),BloomEffect=effect('BloomEffect'),ColorCorrectionEffect=effect('ColorCorrectionEffect'),SunRaysEffect=effect('SunRaysEffect'),Sky=effect('Sky')}
function lighting:FindFirstChildOfClass(class) return children[class] end
local env={game={GetService=function(_,name) assert(name=='Lighting');return lighting end},
    Instance={new=function(class) local e=effect(class);children[class]=e;return e end},
    Enum=r.Enum,Color3=r.Color3,Vector2=r.Vector2,NumberRange={new=function(a,b) return {a,b} end},
    NumberSequence={new=function(a) return a end},NumberSequenceKeypoint={new=function(t,v) return {t,v} end},
    ColorSequence={new=function(a) return a end},ColorSequenceKeypoint={new=function(t,v) return {t,v} end},
    warn=function(message) table.insert(warnings,message) end}
local Look=luau.load(src,{environment=env,debugName='Look'})()
local bad=Look.audit()
assert(#bad==0,'preset writes properties that do not exist: '..table.concat(bad,', '))
Look.apply('dusk')
assert(#warnings==0,'the dusk preset warned: '..table.concat(warnings,' | '))
assert(math.abs(lighting.ShadowSoftness-.42)<1e-6,'shadow softening did not land')
assert(math.abs(lighting.ClockTime-18.35)<1e-6,'ClockTime did not land')
assert(math.abs(children.Atmosphere.Density-.30)<1e-6,'atmosphere density did not land')
Look.apply('night')
assert(#warnings==0,'the night preset warned: '..table.concat(warnings,' | '))
assert(math.abs(lighting.ShadowSoftness-.55)<1e-6,'night shadow softening did not land')
assert(children.Sky.StarCount==0,'the sky stars were not turned off')
print('PASS: every preset key is a real property; dusk and night apply with no warnings and ShadowSoftness lands on Lighting')
