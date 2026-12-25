-- Geometry and event wiring for the actual packaged HUD, under a minimal device mock.
-- The HUD is drawn in a 760-tall reference space and scaled by viewport height, so every
-- check below converts the reference rects through that scale before comparing.
local fs=require('@lune/fs');local luau=require('@lune/luau');local r=require('@lune/roblox')
local root=r.deserializePlace(fs.readFile('afterlight.rbxl')):GetService('StarterPlayer').StarterPlayerScripts.Afterlight
local function signal()
    local callbacks={}
    return {Connect=function(_,cb)table.insert(callbacks,cb)end,emit=function(_,...)for _,cb in ipairs(callbacks)do cb(...)end end}
end
local nodes={}
local function new(class)
    local item={ClassName=class,InputBegan=signal(),Activated=signal()};table.insert(nodes,item);return item
end
local u={TouchEnabled=true,GamepadEnabled=false,InputChanged=signal(),InputEnded=signal(),InputBegan=signal(),WindowFocusReleased=signal(),IsKeyDown=function()return false end}
local inset={top=36,bottom=21}
local gui={GetGuiInset=function() return r.Vector2.new(0,inset.top),r.Vector2.new(0,inset.bottom) end}
local viewport={ViewportSize=r.Vector2.new(1240,936),changed=signal()}
local cam={CurrentCamera={ViewportSize=viewport.ViewportSize,GetPropertyChangedSignal=function() return viewport.changed end}}
local env={game={GetService=function(_,a)
        if a=='GuiService' then return gui end
        assert(a=='UserInputService');return u
    end},workspace=cam,Instance={new=new},UDim2=r.UDim2,UDim=r.UDim,Vector2=r.Vector2,Vector3=r.Vector3,Color3=r.Color3,Enum=r.Enum,
    NumberSequence={new=function(a)return a end},NumberSequenceKeypoint={new=function(t,v)return {t,v} end},NumberRange={new=function(a,b)return {a,b} end}}
local Hud=luau.load(root.Hud.Source,{environment=env,debugName='Hud'})()
local p={WaitForChild=function()return {ClassName='PlayerGui'}end}
local events={}
local h=Hud.new(p,{FireServer=function(_,e)table.insert(events,e)end})
local function named(name)
    for _,node in ipairs(nodes)do if node.Name==name then return node end end
    error(name)
end
local steer=named('◀         STEER         ▶');local brake=named('BRAKE');local gas=named('THROTTLE')
-- Reference space: the root is sized so that after the UIScale it lands on the screen.
local function setViewport(w,hgt)
    cam.CurrentCamera.ViewportSize=r.Vector2.new(w,hgt)
    viewport.changed:emit()
    local s=h.scale.Scale
    local area=math.max(240,hgt-inset.top-inset.bottom)
    return s,w/s,area/s
end
local function rect(a,w,hgt,scale)
    local pos=a.Position;local s=a.Size
    return {x=(pos.X.Scale*w+pos.X.Offset)*scale, y=(pos.Y.Scale*hgt+pos.Y.Offset)*scale,
        w=(s.X.Scale*w+s.X.Offset)*scale, h=(s.Y.Scale*hgt+s.Y.Offset)*scale}
end
local function overlaps(a,b)
    return a.x < b.x+b.w and b.x < a.x+a.w and a.y < b.y+b.h and b.y<a.y+a.h
end
local function name(a,b) return string.format('%s/%s',a,b) end
-- his phone screenshot, the two sizes he named, iPad portrait and landscape, and 16:9 + 4:3
local sizes={{1600,713},{1024,768},{1600,760},{1240,936},{1180,820},{1280,720},{1024,768},{1600,900},{768,1024},{1366,1024},{834,1194}}
local layout={}
for _,d in ipairs(sizes)do
    local W,H=d[1],d[2]
    local scale,refW,refH=setViewport(W,H)
    local guiW,guiH=refW,refH
    local function box(n) local v=rect(named(n),guiW,guiH,scale);v.y=v.y+inset.top;return v end
    local rects={steer=box('◀         STEER         ▶'),brake=box('BRAKE'),gas=box('THROTTLE'),
        cluster=box('Speed cluster'),score=box('Score'),rank=box('Rank'),menu=box('Menu'),
        notice=box('Milestone'),banner=box('Banner')}
    local panel=box('Run controls')
    -- the six run buttons must not be on screen while driving
    assert(named('Run controls').Visible==false,string.format('run controls visible while driving at %dx%d',W,H))
    assert(not overlaps(rects.notice,rects.banner))
    for label,v in pairs(rects)do
        if label~='notice' and label~='banner' then
            assert(v.x>=0 and v.y>=inset.top-.5 and v.x+v.w<=W+.5 and v.y+v.h<=H-inset.bottom+.5,
                string.format('%s off the safe area at %dx%d',label,W,H))
        end
    end
    for _,k in ipairs({'steer','brake','gas'})do assert(rects[k].w>=44 and rects[k].h>=44,'touch target too small') end
    local order={'steer','brake','gas','cluster','score','rank','menu'}
    for i=1,#order do
        for j=i+1,#order do
            assert(not overlaps(rects[order[i]],rects[order[j]]),string.format('%s overlaps %s at %dx%d',order[i],order[j],W,H))
        end
    end
    for _,k in ipairs({'steer','brake','gas','cluster','score','rank','menu'})do
        assert(not overlaps(rects[k],rects.notice),string.format('%s in the milestone strip at %dx%d',k,W,H))
        assert(not overlaps(rects[k],rects.banner),string.format('%s in the banner strip at %dx%d',k,W,H))
    end
    -- opened menu must not cover a control the player needs while driving
    for _,k in ipairs({'steer','brake','gas','cluster','score','rank'})do
        assert(not overlaps(panel,rects[k]),string.format('open menu covers %s at %dx%d',k,W,H))
    end
    assert(panel.x>=0 and panel.y>=inset.top and panel.x+panel.w<=W and panel.y+panel.h<=H-inset.bottom,
        string.format('menu panel off the safe area at %dx%d',W,H))
    layout[#layout+1]=string.format('{"w":%d,"h":%d,"top":%d,"bottom":%d,"scale":%.4f,"rects":{"steer":[%.1f,%.1f,%.1f,%.1f],"brake":[%.1f,%.1f,%.1f,%.1f],"gas":[%.1f,%.1f,%.1f,%.1f],"cluster":[%.1f,%.1f,%.1f,%.1f],"score":[%.1f,%.1f,%.1f,%.1f],"rank":[%.1f,%.1f,%.1f,%.1f],"menu":[%.1f,%.1f,%.1f,%.1f],"notice":[%.1f,%.1f,%.1f,%.1f],"banner":[%.1f,%.1f,%.1f,%.1f],"panel":[%.1f,%.1f,%.1f,%.1f]}}',
        W,H,inset.top,inset.bottom,scale,
        rects.steer.x,rects.steer.y,rects.steer.w,rects.steer.h,rects.brake.x,rects.brake.y,rects.brake.w,rects.brake.h,
        rects.gas.x,rects.gas.y,rects.gas.w,rects.gas.h,rects.cluster.x,rects.cluster.y,rects.cluster.w,rects.cluster.h,
        rects.score.x,rects.score.y,rects.score.w,rects.score.h,rects.rank.x,rects.rank.y,rects.rank.w,rects.rank.h,
        rects.menu.x,rects.menu.y,rects.menu.w,rects.menu.h,rects.notice.x,rects.notice.y,rects.notice.w,rects.notice.h,
        rects.banner.x,rects.banner.y,rects.banner.w,rects.banner.h,panel.x,panel.y,panel.w,panel.h)
end
fs.writeFile('/tmp/hud-layout.json','['..table.concat(layout,',')..']')
-- one scale for the whole HUD: the same relative size on a phone and on an iPad
local function hudFraction(W,H)
    local scale,refW,refH=setViewport(W,H)
    return rect(named('Rank'),refW,refH,scale).h/(H-inset.top-inset.bottom),scale
end
local phoneFrac,phone=hudFraction(1600,760)
local ipadFrac,ipad=hudFraction(1240,936)
local smallFrac=hudFraction(1024,768)
assert(math.abs(phoneFrac-ipadFrac)<.01 and math.abs(phoneFrac-smallFrac)<.01,
    'HUD is not the same relative size on every device')
setViewport(1240,936)
steer.AbsolutePosition=r.Vector2.new(12,620);steer.AbsoluteSize=r.Vector2.new(180,70)
local finger={UserInputType=r.Enum.UserInputType.Touch,Position=r.Vector3.new(44,644,0)}
local foot={UserInputType=r.Enum.UserInputType.Touch,Position=r.Vector3.new(700,660,0)}
steer.InputBegan:emit(finger);gas.InputBegan:emit(foot)
local g,b,t=Hud.read(h);assert(g==1 and b==0 and t<-.5)
finger.Position=r.Vector3.new(170,644,0);u.InputChanged:emit(finger)
g,b,t=Hud.read(h);assert(g==1 and t>.7)
u.InputEnded:emit(foot);g,b,t=Hud.read(h);assert(g==0 and t>.7)
u.InputEnded:emit(finger);g,b,t=Hud.read(h);assert(g==0 and b==0 and t==0)
named('Sprint').Activated:emit();named('Free').Activated:emit();named('Reset').Activated:emit();assert(table.concat(events,',')=='sprint,free,reset')
named('Hood').Activated:emit();assert(h.camera=='hood');named('Hood').Activated:emit();assert(h.camera=='chase')
named('Menu').Activated:emit();assert(named('Run controls').Visible==true,'menu button does not open the run controls')
named('Menu').Activated:emit();assert(named('Run controls').Visible==false,'menu button does not close the run controls')
print(string.format('PASS: no overlaps and nothing off the safe area at %d device sizes (1600x760 phone through iPad), HUD scale %.2f on a phone and %.2f on an iPad, collapsible run controls, multitouch release, camera toggle',#sizes,phone,ipad))
