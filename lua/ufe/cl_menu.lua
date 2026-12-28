local menu={}
CreateClientConVar("ufe_screen_shake","100",true,true,"格斗进化屏幕震动强度",0,100)
local soundOn=CreateClientConVar("ufe_menu_sound","1",true,false,"格斗进化菜单音效",0,1)
local last=0
function menu.play(tone)
    if not soundOn:GetBool() then return end
    if tone=="move" and SysTime()<last then return end
    last=SysTime()+.088
    surface.PlaySound("ufe/menu/"..tone..".wav")
end

-- A local session can pause the actual simulation. In multiplayer never
-- issue a server pause. Capture one clean frame before drawing the editor.
local frame,freeze,still,pausedHere
local function release(f)
    if f~=frame then return end
    frame=nil
    freeze=false
    if pausedHere then
        RunConsoleCommand("unpause")
        pausedHere=false
    end
end
hook.Add("PreDrawHUD","UFE_Still",function()
    if not freeze or not IsValid(frame) then return end
    local rt=GetRenderTargetEx("ufe_menu_still",ScrW(),ScrH(),RT_SIZE_FULL_FRAME_BUFFER,
        MATERIAL_RT_DEPTH_NONE,bit.bor(4,8,256,512),0,IMAGE_FORMAT_RGBA8888)
    -- Soften only the captured world, once per open. The 3D preview has its own target.
    local blur=Material("pp/blurscreen")
    for i=1,3 do
        blur:SetFloat("$blur",i*ScrH()/660)
        blur:Recompute()
        render.UpdateScreenEffectTexture()
        render.SetMaterial(blur)
        render.DrawScreenQuad()
    end
    render.CopyRenderTargetToTexture(rt)
    still=CreateMaterial("ufe_menu_still_image","UnlitGeneric",{["$basetexture"]=rt:GetName(),["$ignorez"]="1"})
    freeze=false
end)

function menu.backdrop(f)
    local x,y=f:LocalToScreen(0,0)
    local clipped=DisableClipping(true)
    if still and not freeze then
        surface.SetMaterial(still)
        surface.SetDrawColor(255,255,255)
        surface.DrawTexturedRect(-x,-y,ScrW(),ScrH())
    end
    surface.SetDrawColor(1,4,21,115)
    surface.DrawRect(-x,-y,ScrW(),ScrH())
    DisableClipping(clipped)
end
function menu.open(f)
    if IsValid(frame) then
        local old=frame
        frame=f
        old:Remove()
    else
        frame=f
        still=nil
        freeze=true
        pausedHere=game.SinglePlayer() and FrameTime()>0
        if pausedHere then RunConsoleCommand("setpause") end
    end
    f:MakePopup()
    f:SetScreenLock(true)
    local think=f.Think
    function f:Think()
        if input.IsKeyDown(KEY_ESCAPE) then self:Close() return end
        think(self)
    end
    function f:OnClose()
        if not self.applied then menu.play("back") end
        release(self)
    end
    function f:OnRemove() release(self) end
    menu.play("open")
end
hook.Add("OnReloaded","UFE_CloseSettings",function()
    if IsValid(frame) then frame:Remove() end
end)
-- Keep the three tuning views on one type scale and one set of controls.
local c={
    ink=Color(242,244,255),muted=Color(182,192,220),gold=Color(255,225,134),
    cyan=Color(124,215,247),danger=Color(255,143,128),base=Color(8,10,32),
    panel=Color(9,13,40,228),well=Color(6,9,29,205),line=Color(65,73,116),
    button=Color(28,37,75,232),hover=Color(55,56,115),on=Color(78,39,134),
    row=Color(40,46,93,135),violet=Color(175,137,255),shine=Color(171,170,255,35)
}
menu.colors=c
local fonts={}
function menu.font(size,bold)
    local name="UFEUI"..size..(bold and "B" or "")
    if not fonts[name] then
        surface.CreateFont(name,{font="DengXian",size=size,weight=bold and 700 or 500,extended=true,antialias=true})
        fonts[name]=true
    end
    return name
end
local function rect(x,y,w,h,color)
    surface.SetDrawColor(color)
    surface.DrawRect(x,y,w,h)
end
menu.rect=rect

local parts=Material("ufe/tuner/parts")
local gradient=Material("vgui/gradient-u")
local function part(x,y,w,h,u,v,uw,vh)
    surface.SetMaterial(parts)
    surface.SetDrawColor(color_white)
    surface.DrawTexturedRectUV(x,y,w,h,(u+.2)/256,(v+.2)/512,(u+uw-.2)/256,(v+vh-.2)/512)
end

local metal={Color(227,235,254),Color(148,158,201),Color(73,78,113),Color(164,177,202)}
local function cap(x,dir,h,cut)
    local rim=math.max(2,math.floor(cut*.35))
    local mid=math.floor(h/2)
    for i=0,h-1 do
        local t=math.abs(i-mid)/mid
        local u=x+dir*math.floor((cut-rim)*t)
        local edge=x+dir*(cut-rim)
        rect(math.min(u,edge),i,math.abs(u-edge),1,c.on)
        rect(dir==1 and u or u-rim,i,rim,1,metal[i<mid and (t>.4 and 1 or 2) or (t>.45 and 4 or 3)])
    end
end
function menu.button(w,h,on,over,style)
    if style=="close" then return over and c.gold or c.ink end
    local primary=style=="apply"
    local tab=style=="tab"
    if tab and not (on or over) then return c.muted end
    local active=primary or on
    local cut=primary and math.floor(h*.48) or 0
    local x=cut-math.floor(cut*.35)
    local fill=active and c.on or over and c.hover or c.button
    rect(x,0,w-2*x,h,fill)
    if active or over then
        surface.SetMaterial(gradient)
        surface.SetDrawColor(178,136,255,over and 100 or 60)
        surface.DrawTexturedRect(x,0,w-2*x,h)
        rect(x,0,w-2*x,1,c.violet)
        rect(x,h-2,w-2*x,2,on and tab and c.gold or c.shine)
    end
    if primary then
        cap(0,1,h,cut)
        cap(w,-1,h,cut)
    end
    return active and c.gold or c.ink
end

function menu.track(bar,k)
    local knob=math.max(10,math.Round(k*12))
    local thick=math.max(6,math.Round(k*8))
    bar.Knob:SetSize(knob,math.Round(20*k))
    bar.Knob:SetCursor("hand") bar:SetCursor("hand")
    function bar:Paint(w,h)
        local span=w-knob
        local x,y=math.floor(knob/2),math.floor((h-thick)/2)
        local fill=self:GetSlideX()
        part(x,y,span,thick,10,217,140,22)
        if fill>.004 then part(x,y,math.Round(span*fill),thick,10,249,140*fill,22) end
    end
    function bar.Knob:Paint(w,h)
        part(2,1,w-4,h-2,160,249,7,22)
    end
end
function menu.field(t,numeric,face)
    t:SetNumeric(numeric)
    t:SetAllowNonAsciiCharacters(not numeric)
    t:SetFont(face)
    function t:Paint(w,h)
        local active=self:HasFocus()
        rect(0,0,w,h,c.well)
        rect(0,h-1,w,1,active and c.gold or self:IsHovered() and c.cyan or c.line)
        if not active and (self:GetText()=="" or numeric) then
            local empty=self:GetText()==""
            draw.SimpleText(empty and menu.lang.text(self.hint or "") or self:GetText(),face,numeric and w/2 or 7,h/2,
                empty and c.muted or c.ink,numeric and 1 or 0,1)
        else
            self:DrawTextEntryText(c.ink,c.hover,c.ink)
        end
    end
end

function menu.tip(p,s)
    p:SetTooltip(menu.lang.text(s))
    local entered=p.OnCursorEntered
    function p:OnCursorEntered()
        if entered then entered(self) end
        self:SetTooltip(menu.lang.text(s))
    end
end
function menu.languageButton(b,face)
    b:SetName("UFELanguage")
    b:SetText("") b:SetTooltip("English / 简体中文")
    function b:Paint(w,h)
        local col=menu.button(w,h,false,self:IsHovered())
        surface.SetFont(face)
        local label=menu.lang.en and "中文" or w<surface.GetTextSize("English")+10 and "EN" or "English"
        draw.SimpleText(label,face,w/2,h/2,col,1,1)
    end
    function b:DoClick() menu.play("select") menu.lang.switch() end
end

function menu.controls(k)
    local function px(n) return math.Round(n*k) end
    local function create(class,parent,x,y,w,h)
        local p=vgui.Create(class,parent)
        p:SetPos(px(x),px(y)) p:SetSize(px(w),px(h))
        return p
    end
    local title,label=menu.font(px(23),true),menu.font(px(16),true)
    local note,tiny=menu.font(math.max(px(15),13)),menu.font(math.max(px(13),12))
    local function text(s,x,y,face,col,align)
        draw.SimpleText(menu.lang.text(s),face or note,px(x),px(y),col or c.ink,align or 0,1)
    end
    local function fit(s,x,y,w,col,face)
        face=face or label
        surface.SetFont(face)
        if surface.GetTextSize(s)>px(w) then
            face=tiny
            surface.SetFont(face)
            if surface.GetTextSize(s)>px(w) then
                local n=utf8.len(s)
                repeat n=n-1 until n<2 or surface.GetTextSize(utf8.sub(s,1,n).."…")<=px(w)
                s=utf8.sub(s,1,n).."…"
            end
        end
        draw.SimpleText(s,face,px(x),px(y),col or c.ink,0,1)
    end
    local function rect(x,y,w,h,col)
        menu.rect(px(x),px(y),px(w),px(h),col)
    end
    local function button(parent,x,y,w,h,name,action,lit,style)
        local b=create("DButton",parent,x,y,w,h)
        b:SetText("") b:SetName(name)
        function b:Paint(width,height)
            local col=menu.button(width,height,lit and lit(),self:IsHovered(),style)
            local face=(style=="tab" or style=="apply") and label or style=="close" and title or note
            local s=menu.lang.text(b.UFELabel or name)
            surface.SetFont(face)
            if surface.GetTextSize(s)>width-(style=="apply" and height or 6) then face=tiny end
            draw.SimpleText(s,face,width/2,height/2,col,1,1)
        end
        b.OnCursorEntered=function() menu.play("move") end
        b.DoClick=function()
            if name~="×" then menu.play("select") end
            action()
        end
        return b
    end
    local function entry(parent,x,y,w,name,value,numeric,change)
        local t=create("DTextEntry",parent,x,y,w,26)
        t:SetName(name)
        menu.field(t,numeric,note)
        t:SetText(value)
        function t:OnGetFocus() self:SelectAllText() end
        t.OnChange=change
        function t:OnEnter() self:KillFocus() end
        return t
    end
    local function number(parent,x,y,w,name,obj,key,low,high,unit,optional,changed)
        local function shown()
            local n=obj[key]
            if not n then return "" end
            return unit==1 and tostring(n) or string.format(unit==10 and "%.1f" or "%.2f",n/unit)
        end
        local t=entry(parent,x,y,w,name,shown(),true,function(self)
            local val=tonumber(self:GetText())
            if val then obj[key]=math.Clamp(math.Round(val*unit),low,high)
            elseif optional then obj[key]=nil end
            if changed then changed() end
        end)
        function t:OnLoseFocus() self:SetText(shown()) end
        function t:set(n)
            obj[key]=n
            self:SetText(shown())
            if changed then changed() end
        end
        return t
    end
    local function slider(parent,x,y,w,name,obj,key,low,high,unit,power,changed)
        local bar=create("DSlider",parent,x,y,w-80,26)
        bar:SetTrapInside(true) bar:SetSlideY(.5)
        menu.track(bar,k)
        local function refresh()
            bar:SetSlideX(((obj[key]-low)/(high-low))^(1/power))
            bar:InvalidateLayout()
        end
        local t=number(parent,x+w-72,y,72,name,obj,key,low,high,unit,false,function()
            refresh()
            if changed then changed() end
        end)
        function bar:TranslateValues(u)
            t:set(math.Round(low+(high-low)*math.Clamp(u,0,1)^power))
            menu.play("move")
            return self:GetSlideX(),.5
        end
        refresh()
        return t
    end
    return {px=px,label=label,note=note,tiny=tiny,text=text,fit=fit,rect=rect,button=button,
        create=create,entry=entry,number=number,slider=slider}
end

local plates={
    {key="fe3_team",aspect=640/448},
    {key="fe3_one",aspect=640/448},
    {key="fer",aspect=512/448},
    {key="fe0",aspect=480/272},
    {key="asc",aspect=480/272}
}
local bag,previous={}
function menu.pick()
    if #bag==0 then
        for i,p in ipairs(plates) do bag[i]=p end
    end
    local i=math.random(#bag)
    if bag[i]==previous then i=i%#bag+1 end
    previous=table.remove(bag,i)
    return previous
end
function menu.fit(p,w,h)
    local a,b=math.min(w,h*p.aspect),math.min(h,w/p.aspect)
    return (w-a)/2,(h-b)/2,a,b
end
local function texture(p)
    p.mat=p.mat or Material("ufe/tuner/gallery/"..p.key..".png","smooth mips")
    return p.mat
end

-- Compose once per window. Only the blurred extension fills the unused space.
local picture,paper,soft
local taps={{-1,-1,255},{1,-1,128},{1,1,85},{-1,1,64},{0,0,85}}
hook.Add("PreRender","UFE_MenuIllustration",function()
    if not IsValid(frame) or frame.artReady or not frame.background then return end
    local p=frame.background
    local w,h=frame.artWidth or frame:GetWide(),frame:GetTall()
    local x,y,a,b=menu.fit(p,w,h)
    local src=texture(p)
    local blur=GetRenderTargetEx("ufe_menu_fill",128,64,RT_SIZE_NO_CHANGE,MATERIAL_RT_DEPTH_NONE,
        bit.bor(4,8,256,512),0,IMAGE_FORMAT_RGBA8888)
    if not paper then
        paper=GetRenderTargetEx("ufe_menu_art",2048,1024,RT_SIZE_NO_CHANGE,MATERIAL_RT_DEPTH_NONE,
            bit.bor(4,8,256,512),0,IMAGE_FORMAT_RGBA8888)
        local function image(name,rt)
            return CreateMaterial(name,"UnlitGeneric",{["$basetexture"]=rt:GetName(),["$ignorez"]="1",
                ["$vertexalpha"]="1",["$vertexcolor"]="1"})
        end
        soft=image("ufe_menu_soft",blur)
        picture=image("ufe_menu_paper",paper)
    end
    -- Keep the soft copy in the original's coordinates so the colours match at the join.
    render.PushRenderTarget(blur)
    cam.Start2D()
    surface.SetMaterial(src)
    local total=0
    for i=-4,4 do
        for j=-4,4 do
            local weight=(5-math.abs(i))*(5-math.abs(j))
            total=total+weight
            local u,v=i*.016/p.aspect,j*.016
            surface.SetDrawColor(255,255,255,math.Round(255*weight/total))
            surface.DrawTexturedRectUV(0,0,blur:Width(),blur:Height(),u,v,1+u,1+v)
        end
    end
    cam.End2D()
    render.PopRenderTarget()

    render.PushRenderTarget(paper)
    cam.Start2D()
    local W,H=paper:Width(),paper:Height()
    local left,top=math.Round(x*W/w),math.Round(y*H/h)
    local width,height=W-2*left,H-2*top
    surface.SetMaterial(src)
    local r=h/(w/h>1.6 and 528 or 448)
    for _,tap in ipairs(taps) do
        local i,j=tap[1]*r/a,tap[2]*r/b
        surface.SetDrawColor(255,255,255,tap[3])
        surface.DrawTexturedRectUV(left,top,width,height,i,j,1+i,1+j)
    end
    if left>0 or top>0 then
        -- Mirror just the soft outer edge. Sample the same texel on both sides,
        -- then fade inward with zero slope at both ends, one target pixel at a time.
        local side=left>0
        local pad=side and left or top
        local span=side and width or height
        local function pair(offset,length,u,v)
            if side then
                surface.DrawTexturedRectUV(offset,0,length,H,u,0,v,1)
                surface.DrawTexturedRectUV(W-offset-length,0,length,H,1-v,0,1-u,1)
            else
                surface.DrawTexturedRectUV(0,offset,W,length,0,u,1,v)
                surface.DrawTexturedRectUV(0,H-offset-length,W,length,0,1-v,1,1-u)
            end
        end
        surface.SetMaterial(soft)
        surface.SetDrawColor(239,243,255)
        pair(0,pad,math.min(.13,pad*.55/span),0)
        local n=math.Round(span*.115)
        for i=0,n-1 do
            local t=i/(n-1)
            local alpha=math.Round(255*(1-t)*(1-t)*(1+2*t))
            surface.SetDrawColor(239,243,255,alpha)
            pair(pad+i,1,i/span,(i+1)/span)
        end
    end
    cam.End2D()
    render.PopRenderTarget()
    frame.artReady=true
end)

local shade=Material("vgui/gradient-l")
function menu.heading(name,k)
    local x,y=math.Round(29*k),math.Round(34*k)
    local height=math.Round(40*k)
    local w=math.Round((menu.lang.en and 138 or 121)*k)
    local top=y-math.Round(20*k)
    rect(5,top,w,height,c.panel)
    surface.SetMaterial(shade)
    surface.SetDrawColor(c.panel)
    surface.DrawTexturedRect(5+w,top,math.Round(66*k),height)
    rect(x-8,y-math.Round(11*k),3,math.Round(22*k),c.gold)
    draw.SimpleText(menu.lang.text(name),menu.font(math.Round(23*k),true),x,y,c.ink,0,1)
end

local function option(x,w,h)
    local scale=h/448
    local function pt(a,b)
        return {x=x+w*.5+(a-320)*scale,y=b*scale,u=a/640,v=b/448}
    end
    surface.SetMaterial(texture(plates[1]))
    surface.SetDrawColor(color_white)
    surface.DrawPoly({pt(176,32),pt(191,16),pt(449,16),pt(464,32),pt(449,48),pt(191,48)})
end
function menu.card(f,x,w,h,preview)
    local function at(a,b) return {x=x+a,y=b,u=a/w,v=b/h} end
    local l,r=preview and 0 or 13,x+w==f:GetWide() and 13 or 0
    local corners={at(l,0),at(w-r,0),at(w,r),at(w,h-r),at(w-r,h),at(l,h),at(0,h-l),at(0,l)}
    if f.artReady and not preview then
        surface.SetMaterial(picture)
        surface.SetDrawColor(211,215,235)
    else
        draw.NoTexture()
        surface.SetDrawColor(c.base)
    end
    surface.DrawPoly(corners)
    if not preview then option(x,w,h) end
    if x+w==f:GetWide() then menu.trim(0,0,f:GetWide(),h) end
end

-- A small faceted timer sits between the two tapered metal strips.
local gem={Color(4,9,42),Color(233,177,58),Color(255,243,158),Color(21,33,118),Color(17,136,238),Color(97,246,255),color_white}
local bevel={Color(4,8,38),Color(113,83,167),Color(57,46,116),Color(48,44,131),Color(82,92,165),Color(166,196,241)}
local bands={1,2,6,5,4,3,2,5,1}
local function crest(x,y,w,sy)
    local length=math.min(112,math.floor(w*.19))
    for i=0,8 do
        local t=y+sy*i
        local arm=length-i*5
        surface.SetDrawColor(bevel[bands[i+1]])
        surface.DrawLine(x-arm,t,x+arm,t)
        if i>=3 and i<=6 then
            surface.SetDrawColor(i==4 and gem[6] or gem[5])
            surface.DrawLine(x-arm+11,t,x+arm-11,t)
        end
    end
    for j,col in ipairs(gem) do
        surface.SetDrawColor(col)
        local r=7-j
        for i=-r,r do
            local width=1+math.floor((r-math.abs(i)*.73)*1.78)
            local t=y+sy*(6+i)
            surface.DrawLine(x-width,t,x+width,t)
        end
    end
end
local steel={Color(37,37,77),Color(161,171,215),Color(81,88,143)}
function menu.trim(x,y,w,h,small)
    if small then
        surface.SetDrawColor(c.line)
        surface.DrawOutlinedRect(x,y,w,h)
        return
    end
    local mid=x+math.floor(w/2)
    local cut=math.min(13,math.floor(w/16))
    for _,sx in ipairs({-1,1}) do
        for _,sy in ipairs({-1,1}) do
            local a,b=x+(sx==-1 and w-1 or 0),y+(sy==-1 and h-1 or 0)
            for j,col in ipairs(steel) do
                surface.SetDrawColor(col)
                local l,t=a+sx*(j-1),b+sy*(j-1)
                surface.DrawLine(l+sx*cut,t,mid,t)
                surface.DrawLine(l,t+sy*cut,l,y+math.floor(h/2))
                surface.DrawLine(l+sx*cut,t,l,t+sy*cut)
            end
            surface.SetDrawColor(c.gold)
            surface.DrawLine(a+sx*3,b+sy*(cut+3),a+sx*3,b+sy*(cut+12))
            surface.DrawLine(a+sx*3,b+sy*(cut+3),a+sx*(cut+3),b+sy*3)
            surface.DrawLine(a+sx*(cut+3),b+sy*3,a+sx*(cut+30),b+sy*3)
        end
    end
    if w>=380 then
        crest(mid,y,w,1)
        crest(mid,y+h-1,w,-1)
    end
end
return menu
