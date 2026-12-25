local UIS=game:GetService('UserInputService')
local GuiService=game:GetService('GuiService')
-- The offline HUD mock does not provide Roblox's Input Action System. Keep that
-- mock path, but use IAS in the game whenever the current engine supports it.
local InputActions=nil
pcall(function() InputActions=require(script.Parent.InputActions) end)
local Hud={}
local c={dark=Color3.fromRGB(11,20,29),ink=Color3.fromRGB(240,246,248),soft=Color3.fromRGB(176,198,208),
    mint=Color3.fromRGB(112,236,206),teal=Color3.fromRGB(64,196,214),red=Color3.fromRGB(255,132,108),
    amber=Color3.fromRGB(255,196,108),ash=Color3.fromRGB(32,50,64),line=Color3.fromRGB(58,84,100)}
local function rounded(o,r)
    local l=Instance.new('UICorner');l.CornerRadius=UDim.new(0,r or 10);l.Parent=o
end
local function stroke(o,a)
    local s=Instance.new('UIStroke');s.Color=c.line;s.Thickness=1;s.Transparency=a or .45;s.Parent=o
end
local function text(p,string,size,pos,fs,fg,align)
    local t=Instance.new('TextLabel');t.BackgroundTransparency=1;t.Size=size;t.Position=pos;t.Text=string;t.TextSize=fs
    t.TextColor3=fg;t.Font=Enum.Font.GothamBold;t.TextXAlignment=align or Enum.TextXAlignment.Left;t.Parent=p;return t
end
local function box(p,name,sz,at,col,trans)
    local f=Instance.new('Frame');f.Name=name;f.Size=sz;f.Position=at;f.BackgroundColor3=col;f.BackgroundTransparency=trans or 0
    f.BorderSizePixel=0;f.Parent=p;return f
end
local function button(p,name,sz,at,col,label)
    local b=Instance.new('TextButton');b.Name=name;b.Text=label or name;b.Size=sz;b.Position=at;b.BackgroundColor3=col or c.ash
    b.BackgroundTransparency=.12;b.BorderSizePixel=0;b.TextSize=12;b.Font=Enum.Font.GothamBold;b.TextColor3=c.ink;b.Parent=p
    rounded(b,8);stroke(b,.6);return b
end
local function U(x,y) return UDim2.fromOffset(x,y) end
local touch=UIS.TouchEnabled
function Hud.new(player,command)
    local actions=nil
    if InputActions then
        local ok,result=pcall(InputActions.new,player)
        if ok then actions=result else warn('Afterlight: Input Action System unavailable; using the legacy input fallback') end
    end
    local sg=Instance.new('ScreenGui');sg.Name='Afterlight Instruments';sg.ResetOnSpawn=false;sg.DisplayOrder=50
    sg.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
    -- Roblox's own topbar sits above the screen. With the inset respected every control
    -- starts below it instead of underneath the menu, chat and mic buttons.
    sg.IgnoreGuiInset=false
    sg.Parent=player:WaitForChild('PlayerGui')
    local insetTL,insetBR=Vector2.new(),Vector2.new()
    pcall(function() insetTL,insetBR=GuiService:GetGuiInset() end)
    -- The whole HUD lives inside one scaled root, so a phone in landscape and an iPad get
    -- the same relative sizes: everything below is written in a 760-tall reference space.
    local root=Instance.new('Frame');root.Name='Hud root';root.BackgroundTransparency=1
    root.Size=UDim2.fromScale(1,1);root.ClipsDescendants=false;root.Parent=sg
    local scale=Instance.new('UIScale');scale.Name='Hud scale';scale.Parent=root
    -- One number drives the whole HUD: the scale is the usable height over a 760 reference,
    -- and the root is then sized in reference units so it lands exactly on the screen after
    -- scaling. Right and bottom anchors stay on the real edges at any aspect ratio.
    local function resize()
        local cam=workspace.CurrentCamera
        local tall=if cam then cam.ViewportSize.Y else 760
        local wide=if cam then cam.ViewportSize.X else 1600
        local area=math.max(240,tall-insetTL.Y-insetBR.Y)
        local s=math.clamp(area/760,.6,1.4)
        scale.Scale=s
        root.Size=UDim2.fromOffset(wide/s,area/s)
    end
    resize()
    local cam=workspace.CurrentCamera
    if cam then cam:GetPropertyChangedSignal('ViewportSize'):Connect(resize) end
    local topPad=8
    local bottomPad=insetBR.Y+(if touch then 14 else 8)

    local lines=box(root,'Speed lines',UDim2.fromScale(1,1),UDim2.fromScale(0,0),Color3.new(1,1,1),1)
    lines.BackgroundTransparency=1
    local list={}
    for i=1,60 do
        local a=(i-1)/60*math.pi*2
        local line=box(lines,'Line',U(2,58),UDim2.fromScale(.5+math.cos(a)*.42,.5+math.sin(a)*.42),c.mint,1)
        line.AnchorPoint=Vector2.new(.5,.5);line.Rotation=math.deg(a)+90
        local grad=Instance.new('UIGradient');grad.Rotation=90
        grad.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(1,0)})
        grad.Parent=line
        list[i]={frame=line,phase=(i*37)%100/100,scale=.55+((i*13)%40)/60}
    end

    local rank=box(root,'Rank',U(220,46),UDim2.new(1,-10-220,0,topPad),c.dark,.22);rounded(rank,10);stroke(rank,.5)
    local rankName=text(rank,'ROOKIE',U(120,18),U(10,6),14,c.ink)
    local nextName=text(rank,'NEXT: STREET RACER',U(160,16),U(10,25),9,c.soft)
    local rankBack=box(rank,'Rank track',U(200,5),U(10,37),c.ash,0);rounded(rankBack,3)
    local rankFill=box(rankBack,'Rank fill',UDim2.new(0,0,1,0),U(0,0),c.teal,0);rounded(rankFill,3)

    local menu=button(root,'Menu',U(56,56),U(10,topPad),c.dark,'MENU')
    menu.TextSize=11
    local panel=box(root,'Run controls',U(160,232),U(10,topPad+62),c.dark,.12);rounded(panel,10);stroke(panel,.6)
    panel.Visible=false
    local free=button(panel,'Free',U(144,34),U(8,8),c.ash)
    local sprint=button(panel,'Sprint',U(144,34),U(8,46),c.ash)
    local camera=button(panel,'Hood',U(144,34),U(8,84),c.ash)
    local reset=button(panel,'Reset',U(144,34),U(8,122),c.ash)
    local night=button(panel,'Night',U(144,34),U(8,160),c.ash)
    local garage=button(panel,'Car',U(144,34),U(8,198),c.ash)

    local cluster=box(root,'Speed cluster',U(200,104),UDim2.new(1,-10-200,1,-(bottomPad+108+8+104)),c.dark,.18);rounded(cluster,12);stroke(cluster,.5)
    local kph=text(cluster,'0',U(110,48),U(10,4),42,c.ink)
    local unit=text(cluster,'KM/H',U(60,18),U(12,52),11,c.soft)
    local gear=text(cluster,'D1',U(64,36),U(126,10),26,c.mint,Enum.TextXAlignment.Right)
    local bar2=box(cluster,'RPM background',U(180,12),U(10,74),c.ash,0);rounded(bar2,3)
    local segments={}
    for i=1,20 do
        local seg=box(bar2,'Seg',U(6,8),U(2+(i-1)*8.9,2),if i>16 then c.red else c.teal,0)
        seg.Visible=false;segments[i]=seg
    end
    local speedNote=text(cluster,'FREE DRIVE',U(180,16),U(10,88),10,c.soft)

    local score=box(root,'Score',U(170,54),UDim2.new(0,10,1,-(bottomPad+84+8+54)),c.dark,.24);rounded(score,10);stroke(score,.5)
    local points=text(score,'0',U(90,24),U(10,4),18,c.amber)
    local pointsLabel=text(score,'PTS',U(36,14),U(10,28),9,c.soft)
    local combo=text(score,'x1',U(60,24),U(100,4),18,c.mint,Enum.TextXAlignment.Right)
    local comboLabel=text(score,'COMBO',U(60,12),U(100,28),9,c.soft,Enum.TextXAlignment.Right)
    local milestone=text(score,'BEST --',U(150,14),U(10,40),10,c.soft)

    local notice=box(root,'Milestone',U(340,36),UDim2.new(.5,-170,.08,0),c.dark,.1);rounded(notice,10)
    notice.Visible=false
    local cap=Instance.new('UISizeConstraint');cap.MaxSize=Vector2.new(390,36);cap.Parent=notice
    local note=text(notice,'',UDim2.fromScale(1,1),U(0,0),14,c.ink,Enum.TextXAlignment.Center)
    local banner=box(root,'Banner',U(360,26),UDim2.new(.5,-180,.08,42),c.dark,.12);rounded(banner,8);banner.Visible=false
    local bannerText=text(banner,'',UDim2.fromScale(1,1),U(0,0),12,c.red,Enum.TextXAlignment.Center)

    local lower=text(root,'W/S pedals   A/D steer   C camera   drag to look',U(400,18),UDim2.new(.5,-200,1,-(bottomPad+20)),10,c.soft,Enum.TextXAlignment.Center)
    lower.Visible=not touch

    local h={lines=list,segments=segments,kph=kph,gear=gear,points=points,combo=combo,milestone=milestone,
        rankName=rankName,rankFill=rankFill,nextName=nextName,speedNote=speedNote,notice=notice,note=note,banner=banner,bannerText=bannerText,
        panel=panel,menu=menu,scale=scale,expires=0,camera='chase',
        motion=true,touches={},p=player,gas=0,brake=0,steer=0,tumble=0,night=false,lineLevel=0,
        garage=garage,onCar=nil,actions=actions,input=nil}
    local function swap()
        h.camera=if h.camera=='chase' then 'hood' else 'chase'
        camera.Text=if h.camera=='chase' then 'Hood' else 'Chase'
    end
    menu.Activated:Connect(function()
        panel.Visible=not panel.Visible
        menu.Text=if panel.Visible then 'CLOSE' else 'MENU'
    end)
    free.Activated:Connect(function() command:FireServer('free') end)
    sprint.Activated:Connect(function() command:FireServer('sprint') end)
    reset.Activated:Connect(function() command:FireServer('reset') end)
    camera.Activated:Connect(swap)
    garage.Activated:Connect(function() if h.onCar then h.onCar() end end)
    night.Activated:Connect(function()
        h.night=not h.night
        night.Text=if h.night then 'Dusk' else 'Night'
    end)
    UIS.InputBegan:Connect(function(input,processed)
        if not processed and (input.KeyCode==Enum.KeyCode.C or input.KeyCode==Enum.KeyCode.ButtonY) then swap() end
        if not processed and input.KeyCode==Enum.KeyCode.N then night:Activate() end
        if not processed and input.KeyCode==Enum.KeyCode.G then garage:Activate() end
    end)
    if touch then
        local pad=button(root,'◀         STEER         ▶',U(200,84),UDim2.new(0,10,1,-(bottomPad+84)),c.ash);pad.AutoButtonColor=false;pad.Active=true
        local brake=button(root,'BRAKE',U(92,92),UDim2.new(1,-10-108-8-92,1,-(bottomPad+92)),c.ash);brake.AutoButtonColor=false;brake.Active=true
        local gas=button(root,'THROTTLE',U(108,108),UDim2.new(1,-10-108,1,-(bottomPad+108)),Color3.fromRGB(34,86,88));gas.AutoButtonColor=false;gas.Active=true
        local function steer(input)
        local ratio=(input.Position.X-pad.AbsolutePosition.X)/math.max(1,pad.AbsoluteSize.X)
        h.steer=math.clamp((ratio-.5)*2.45,-1,1)
        if actions then actions:setTouch('steer',h.steer) end
    end
    local function bind(widget,key,update)
        widget.InputBegan:Connect(function(input)
            if input.UserInputType~=Enum.UserInputType.Touch then return end
            h.touches[key]=input;h[key]=1;if actions then actions:setTouch(key,1) end;if update then update(input) end
        end)
    end
        bind(pad,'steer',steer);bind(brake,'brake');bind(gas,'gas')
        UIS.InputChanged:Connect(function(input) if h.touches.steer==input then steer(input) end end)
        UIS.InputEnded:Connect(function(input)
            for key,value in pairs(h.touches) do
                if value==input then
                    h.touches[key]=nil;h[key]=0
                    if actions then actions:setTouch(key,0) end
                end
            end
        end)
    end
    UIS.WindowFocusReleased:Connect(function()
        h.touches={};h.gas,h.brake,h.steer=0,0,0
        if actions then
            actions:setTouch('gas',0);actions:setTouch('brake',0);actions:setTouch('steer',0)
        end
    end)
    return h
end
function Hud.read(h)
    if h.actions and not h.actions.failed then
        local input=h.actions:read()
        h.input=input
        return input.gas,input.brake,input.steer
    end
    -- Offline/mock fallback; the game normally takes the IAS branch above.
    h.input=nil
    local function key(a,b) return (UIS:IsKeyDown(a) or UIS:IsKeyDown(b)) and 1 or 0 end
    local ch=key(Enum.KeyCode.D,Enum.KeyCode.Right)-key(Enum.KeyCode.A,Enum.KeyCode.Left)
    local g,b=h.gas,h.brake
    g=math.max(g,key(Enum.KeyCode.W,Enum.KeyCode.Up));b=math.max(b,key(Enum.KeyCode.S,Enum.KeyCode.Down))
    local steering=if h.touches.steer then h.steer else ch
    if UIS.GamepadEnabled then
        for _,obj in ipairs(UIS:GetGamepadState(Enum.UserInputType.Gamepad1)) do
            if obj.KeyCode==Enum.KeyCode.Thumbstick1 and math.abs(obj.Position.X)>.09 then steering=obj.Position.X
            elseif obj.KeyCode==Enum.KeyCode.ButtonR2 then g=math.max(g,obj.Position.Z)
            elseif obj.KeyCode==Enum.KeyCode.ButtonL2 then b=math.max(b,obj.Position.Z) end
        end
    end
    return g,b,steering
end
-- Standing message on the HUD. Pass nil to clear it.
-- The containers are Frames; only their TextLabel children take text. Writing .Text on the
-- Frame is what raised "Text is not a valid member of Frame" from every notice path.
local function isLabel(object)
    return object~=nil and object.IsA~=nil and object:IsA('TextLabel')
end
function Hud.banner(h,message)
    if not h.banner or not isLabel(h.bannerText) then return end
    h.banner.Visible=message~=nil
    if message then h.bannerText.Text=message end
end
function Hud.show(h,notice,len,bad)
    if not h.notice or not isLabel(h.note) then return end
    h.note.Text=notice;h.note.TextColor3=if bad then c.red else c.mint;h.notice.Visible=true
    h.expires=os.clock()+len
end
local function stamp(time)
    return string.format('%d:%05.2f',math.floor(time/60),time%60)
end
function Hud.speedLines(h,intensity,dt)
    h.lineLevel=h.lineLevel+((intensity or 0)-h.lineLevel)*math.min(1,dt*6)
    local level=h.lineLevel
    for _,item in ipairs(h.lines) do
        local wave=.62+.38*math.sin((os.clock()*1.7+item.phase)*6.283)
        item.frame.BackgroundTransparency=1-math.clamp(level*item.scale*wave,0,.72)
    end
end
local ranks={{0,'ROOKIE'},{250,'STREET RACER'},{700,'RUNNER'},{1500,'OUTLAW'},{3000,'GHOST'},{6000,'LEGEND'}}
function Hud.update(h,d,road,handling,dt)
    local p=h.p;local now=workspace:GetServerTimeNow();local launch=p:GetAttribute('LaunchAt') or 0
    h.kph.Text=tostring(math.floor(math.abs(d.v)*road.KMH+.5))
    h.gear.Text='D'..d.gear
    local fill=math.clamp(d.rpm/handling.REDLINE,0,1)
    local lit=math.floor(fill*#h.segments+.5)
    for i,seg in ipairs(h.segments) do seg.Visible=i<=lit end
    local pts=p:GetAttribute('Points') or 0
    h.points.Text=tostring(pts)
    local combo=p:GetAttribute('Combo') or 1
    h.combo.Text='x'..combo
    h.combo.TextColor3=if combo>3 then c.amber elseif combo>1 then c.mint else c.soft
    local rankIndex=1
    for i,r in ipairs(ranks) do if pts>=r[1] then rankIndex=i end end
    local current=ranks[rankIndex];local following=ranks[rankIndex+1]
    h.rankName.Text=current[2]
    if following then
        h.nextName.Text='NEXT: '..following[2]
        h.rankFill.Size=UDim2.new(math.clamp((pts-current[1])/(following[1]-current[1]),0,1),0,1,0)
    else
        h.nextName.Text='MAX RANK'
        h.rankFill.Size=UDim2.new(1,0,1,0)
    end
    local best=p:GetAttribute('Best') or 0
    h.milestone.Text=if best>0 then 'BEST '..stamp(best) else 'BEST --'
    local mode=p:GetAttribute('Mode') or 'free'
    if launch-now>.05 then h.speedNote.Text='START IN  '..math.ceil(launch-now)
    elseif mode=='sprint' then
        local elapsed=math.max(0,now-(p:GetAttribute('StartedAt') or now))+(p:GetAttribute('Penalty') or 0)
        h.speedNote.Text=string.format('CP %d/%d   %s',p:GetAttribute('Checkpoints') or 0,#road.CHECKPOINTS,stamp(elapsed))
    elseif mode=='finish' then h.speedNote.Text='FINISH  '..stamp(p:GetAttribute('LastTime') or 0)
    else h.speedNote.Text='FREE DRIVE' end
    if h.notice.Visible and os.clock()>h.expires then h.notice.Visible=false end
end
return Hud
