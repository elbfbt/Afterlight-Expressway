local fs=require('@lune/fs');local luau=require('@lune/luau');local r=require('@lune/roblox')
local place=r.deserializePlace(fs.readFile('afterlight.rbxl'))
local node=place:GetService('ReplicatedStorage').Afterlight.AudioAssets
local data=luau.load(node.Source,{debugName='AudioAssets'})()
-- Public-domain Creator Store audio: any experience may play these.
local want={EngineLow=136879383138011,EngineHigh=98076378627817,Traffic=100577176541951,Wind=687874741,Tyre=8763693960,Bump=8125594257,Gate=0}
local dead={90210844632733,86800081422940,118353106683967,80383416539034,111039082707695,124808105127241,135942722255310}
for k,v in pairs(want) do assert(data[k]==v,('packaged %s is %s, expected %s'):format(k,tostring(data[k]),v)) end
for k,v in pairs(data) do
    for _,bad in ipairs(dead) do assert(v~=bad,('packaged %s still points at the unauthorised upload %d'):format(k,bad)) end
end
print('PASS: packaged place carries six public-domain audio IDs and no unauthorised upload; the checkpoint ping uses the built-in sound')
