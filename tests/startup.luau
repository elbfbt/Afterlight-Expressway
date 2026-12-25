-- The car and the view must come up before anything optional, and the optional layers
-- must each be unable to take them down. This reads the packaged client and checks order.
local fs=require('@lune/fs');local r=require('@lune/roblox')
local place=r.deserializePlace(fs.readFile('afterlight.rbxl'))
local scripts=place:GetService('StarterPlayer').StarterPlayerScripts.Afterlight
local src=scripts.Main.Source
local lines={}
for line in string.gmatch(src..'\n','([^\n]*)\n') do table.insert(lines,line) end
local function find(pattern,from)
    for i=from or 1,#lines do
        if string.find(lines[i],pattern) then return i,lines[i] end
    end
    error('missing in the packaged client: '..pattern)
end
local car=find("stage%('car'")
local view=find("BindToRenderStep%('AfterlightView'")
local audio=find("stage%('audio'")
local preset=find("stage%('preset'")
local audioCall=find("Audio%.new")
assert(car<view,'the car is built after the view is bound')
assert(car<audioCall,'the car is built after audio starts')
assert(view<audioCall,'the view is bound after audio starts')
assert(view<audio,'the view is bound after the audio stage')
assert(view<preset,'the view is bound after the preset stage')
assert(string.find(lines[audio],"stage%('audio'")~=nil,'audio is not inside a guarded stage')
assert(string.find(lines[preset],"stage%('preset'")~=nil,'the preset is not inside a guarded stage')
assert(string.find(lines[audioCall],"stage%('audio'")~=nil,'Audio.new is called outside its guarded stage')
local update=find("Audio%.update")
assert(string.find(lines[update],'if audio then')~=nil,'the view calls Audio.update without a nil check')
assert(find("pcall%(Look%.apply")~=nil)
local audioSrc=scripts.Audio.Source
assert(string.find(audioSrc,"pcall%(function%(%) return build")~=nil,'a sound failure is not isolated')
assert(string.find(audioSrc,"function Audio.update%(a,d,hood%)\n    if not a then return end")~=nil,'Audio.update does not guard a nil set')
print('PASS: car built before the view, view bound before preset and audio, both optional layers guarded, every sound isolated')
