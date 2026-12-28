return function(roster,menu)
local view,picker,openPicker
local L=menu.lang.text
local cameraMap=include("ufe/cameras.lua")
local function observe(e,def,keys,panel)
    local scale=e:GetModelScale()
    local h=def.h*scale
    local mid=e:GetPos()+Vector(0,0,h*.57)
    local from=mid+(e:GetForward()*.86+e:GetRight()*.8)*h*1.82+Vector(0,0,h*.16)
    local aim=mid
    local roll=0
    if keys then
        local t=math.Clamp(e:GetCycle(),0,.99999)*(#keys-1)
        local base=math.floor(t)
        local k=keys[base+1]
        local m=keys[base+2] or k
        local function at(i) return Lerp(t-base,k[i],m[i]) end
        local origin=e:LocalToWorld(Vector(at(1),at(2),at(3))*scale)
        local target=e:LocalToWorld(Vector(at(4),at(5),at(6))*scale)
        if origin:Distance(target)>15*scale and origin:Distance(mid)<1600*scale and math.abs(origin.z-mid.z)<960*scale then
            from,aim=origin,target
            roll=math.AngleDifference(at(7),0)
            if aim:Distance(mid)>h*1.08 then aim=LerpVector(.63,aim,mid) end
        end
    end
    local trace=util.TraceLine({start=mid,endpos=from,mask=MASK_SOLID_BRUSHONLY,filter=e})
    if trace.Hit then from=trace.HitPos+trace.HitNormal*5 end
    local angles=(aim-from):Angle()
    local lo,hi=0,ScrW()
    for _,p in ipairs({panel,picker}) do
        if IsValid(p) and p:IsVisible() and not p.folded then
            if p:GetX()+p:GetWide()*.5>ScrW()*.5 then hi=math.min(hi,p:GetX())
            else lo=math.max(lo,p:GetX()+p:GetWide()) end
        end
    end
    -- Aim at the center of the exposed area, including narrow 4:3 screens.
    local offset=math.deg(math.atan((ScrW()-hi-lo)*.75*math.tan(math.rad(28))/ScrH()))
    angles:RotateAroundAxis(angles:Forward(),roll)
    angles:RotateAroundAxis(angles:Up(),-offset)
    return {origin=from,angles=angles,fov=56,drawviewer=false,znear=1}
end
local function studio(mode)
    net.Start("ufe_studio")
    net.WriteUInt(mode,2)
    net.SendToServer()
end
local function showControls(visible)
    if not IsValid(picker) then return end
    if IsValid(view) then
        if not visible then view.lockPose() end
        view:SetVisible(visible)
        if visible then view:MakePopup() end
    end
    picker:SetVisible(visible)
    if visible then picker:MakePopup() end
    studio(visible and 2 or 1)
end
local function request(ent)
    if not IsValid(ent) or not ent.IsUFE then return end
    if IsValid(picker) and not picker:IsVisible() then showControls(true) end
    if IsValid(view) and view.actor==ent then return end
    net.Start("ufe_view")
    net.WriteEntity(ent)
    net.SendToServer()
end

properties.Add("ufe_actions", {
    MenuLabel="#ufe.actions", MenuIcon="icon16/film.png", Order=360,
    Filter=function(_,e,ply)
        return IsValid(e) and e.IsUFE and e:Health()>0 and not IsValid(ply:GetNWEntity("ufe_drive"))
            and (game.SinglePlayer() or (ply:IsAdmin() or e:GetCreator()==ply or e:GetNWEntity("ufe_order_owner")==ply)
                and ply:GetPos():DistToSqr(e:GetPos())<(2600*math.max(1,e:GetModelScale()))^2)
    end,
    Action=function(_,e) request(e) end
})

concommand.Add("ufe_actions",function()
    request(IsValid(view) and not view:IsVisible() and view.actor or LocalPlayer():GetEyeTrace().Entity)
end)

local sheet=Material("ufe/tuner/replay")
local parts=Material("ufe/tuner/parts")
local ink=Color(248,252,255)
local ice=Color(159,221,255)
local gold=Color(255,222,82)
local navy=Color(7,19,61)
local rim=Color(67,143,222)
local violet=Color(85,38,138)
local bright=Color(15,79,158)
local soft=Color(6,28,78,217)
local dark=Color(4,14,50,235)
surface.CreateFont("UFEPlayName",{font="Microsoft YaHei",size=20,weight=1000,italic=true,extended=true,antialias=true})
surface.CreateFont("UFEPlayRow",{font="Microsoft YaHei",size=16,weight=850,extended=true,antialias=true})
surface.CreateFont("UFEPlayNote",{font="Microsoft YaHei",size=15,weight=600,extended=true,antialias=true})
surface.CreateFont("UFEPlayID",{font="Arial",size=17,weight=900,italic=true,antialias=true})
local function tile(x,y,w,h,u,v,uw,vh,tint)
    surface.SetMaterial(sheet)
    surface.SetDrawColor(tint or color_white)
    surface.DrawTexturedRectUV(x,y,w,h,(u+.35)/1024,(v+.35)/512,(u+uw-.35)/1024,(v+vh-.35)/512)
end
local labels={}
for i,s in ipairs({"动作回放","编号","动作","声音","特效","时长","重播","循环","半速","镜头","返回战斗","全部动作"})do labels[s]=i-1 end
local function title(s,x,y,size,color)
    if menu.lang.en or not labels[s] then
        draw.SimpleText(L(s),menu.font(size==21 and 21 or 14,true),x,y,color or ink,1,1)
        return
    end
    local id=labels[s]
    local half=19*#s/3+10
    local w,h=math.Round(half*size/19),math.Round(64*size/38)
    tile(math.Round(x-w/2),math.Round(y-h/2),w,h,id%4*256+128-half,math.floor(id/4)*64,half*2,64,color)
end
local function plate(x,y,w,h,line,fill)
    local c=math.min(h*.25,7)
    draw.NoTexture()
    for n=0,1 do
        local a,b,l,r=y+n,y+h-n,x+n,x+w-n
        surface.SetDrawColor(n==0 and line or fill)
        surface.DrawPoly({{x=l+c,y=a},{x=r-c,y=a},{x=r,y=(a+b)*.5},{x=r-c,y=b},{x=l+c,y=b},{x=l,y=(a+b)*.5}})
    end
end
local function arrow(x,y,right)
    local u,v=right and 112 or 15,right and 98 or 58
    surface.SetMaterial(parts)
    surface.SetDrawColor(color_white)
    surface.DrawTexturedRectUV(x-5,y-6,10,12,u/256,v/512,(u+25)/256,(v+28)/512)
end
-- Use text-free slices from the FE3 character description window.
local function backdrop(w,h)
    tile(0,0,25,43,0,256,25,43)
    tile(25,0,w-50,43,303,256,135,43)
    tile(w-25,0,25,43,447,256,25,43)
    for y=43,h-23,31 do
        local tall=math.min(31,h-22-y)
        tile(0,y,w,tall,0,436,472,tall)
    end
    tile(0,h-22,w,22,0,473,472,22)
end
local function fit(s,font,w)
    surface.SetFont(font)
    if surface.GetTextSize(s)<=w then return s end
    for i=utf8.len(s)-1,1,-1 do
        local short=utf8.sub(s,1,i).."…"
        if surface.GetTextSize(short)<=w then return short end
    end
    return ""
end
local skills={attack="攻击",capsule="胶囊",quick="普通射击",follow="追击",air="空中攻击",heal="生命恢复",team="组合技",special="必杀技",extra="远程",defense="防御",upgrade="形态升级",bind="束缚",pacify="感化",trap="陷阱",other="其他形态",replay="辅助动作"}
local areas={line="沿途群攻",blast="落点群攻",trap="接触触发",one="单体",contact="接触",wave="波动",burst="周围",ally="队友",self="自身"}
local kinds={"基础","攻击","投技","技能","受击与起身","招式分段","配对动作","其他"}
local tags={"待机","行走","奔跑","防御","倒地","起身","胜利","挑衅 / 示威","警戒待机","重击眩晕","疲惫待机"}
local aerial={[901]="飞行突击",[904]="空中巡航",[941]="跳跃拳击",[942]="跳跃踢击",[943]="高空下击",
    [944]="空中踢击",[945]="俯冲拳",[946]="空中重击",[947]="空中突击",[948]="空中拳脚连击",[949]="空中三连击"}
local function caption(k,def)
    if k.tag>0 then return tags[k.tag] end
    if def and def.g=="nx" and aerial[k.id] then return aerial[k.id] end
    if def and def.g=="fe3" and def.n=="twin" and k.id>=123 and k.id<=126 then
        return L("蓄力甩尾").."  "..(k.id-122)
    end
    if k.sp>0 then return k.name end
    if k.kind==7 then return L("配对").."  "..k.group.." / "..(k.slot+1) end
    if k.kind==6 then return L("分段").."  "..k.group.." / "..(k.slot+1) end
    if k.kind==2 and k.hit>1 then return L("连击").."  × "..k.hit end
    return kinds[k.kind]
end
local function button(parent,x,y,w,label,lit)
    local b=vgui.Create("DButton",parent)
    b:SetPos(x,y) b:SetSize(w,31) b:SetText("") b:SetName(label)
    b.Paint=function(s,bw,bh)
        local on=lit and lit()
        local hot=on or s:IsHovered()
        plate(0,0,bw,bh,hot and gold or rim,on and violet or hot and bright or navy)
        if label=="×" then
            draw.SimpleText(label,"UFEPlayName",bw/2-1,bh/2-1,hot and gold or ink,1,1)
        else
            if on then arrow(9,16,true) arrow(bw-9,16,false) end
            title(s.caption and s.caption() or label,bw/2,15,15,hot and gold or color_white)
        end
    end
    b.OnCursorEntered=function()menu.play("move")end
    return b
end
-- Keep the cast separate from the active clip. Selecting another character
-- pins the previous one, so a group can be posed in a single session.
openPicker=function()
    if IsValid(picker) then showControls(true) return end
    local p=vgui.Create("DFrame")
    picker=p
    local w=math.Clamp(ScrW()-(menu.lang.en and 490 or 432)-56,212,268)
    local h=math.min(ScrH()-52,724)
    p:SetSize(w,h)
    p:SetPos(18,(ScrH()-h)/2)
    p:SetTitle("") p:ShowCloseButton(false) p:SetDeleteOnClose(true)
    p:SetScreenLock(true) p:MakePopup()
    p:SetName("UFEReplayCast")
    local cast=vgui.Create("DScrollPanel",p)
    cast:SetPos(14,88) cast:SetSize(w-28,h-181)
    local search=vgui.Create("DTextEntry",p)
    search:SetPos(18,47) search:SetSize(w-36,30)
    menu.field(search,false,"UFEPlayNote")
    search.hint="搜索名字、作品或编号"
    local count,stamp=0
    function p:Paint(pw,ph)
        if p.folded then
            plate(0,0,pw,ph,rim,navy)
            title("场上角色",pw/2-20,ph/2,16)
            draw.SimpleText(count,"UFEPlayID",pw-47,ph/2,gold,1,1)
            arrow(pw-17,ph/2,true)
            return
        end
        backdrop(pw,ph)
        title("场上角色",pw/2-13,22,21)
        draw.SimpleText(count,"UFEPlayID",pw/2+52,22,gold,1,1)
        if count==0 then title("没有可回放的角色",pw/2,ph/2,15,ice) end
        local base=ph-(IsValid(view) and 27 or 57)
        title(game.SinglePlayer() and "换人时保留姿势" or "只定格当前角色",pw/2,base-20,14,ice)
        title("隐藏后用物理枪摆位",pw/2,base,14,ink)
    end
    local function rebuild()
        local found,ids={},{}
        local word=string.Trim(search:GetValue()):lower()
        for _,e in ipairs(ents.FindByClass("npc_ufe_*")) do
            local d=roster[e.UFEId]
            if d and not e:IsDormant() and properties.List.ufe_actions:Filter(e,LocalPlayer()) then
                local name=L(d.label)
                local gameName=d.g:upper().."  #"..e:EntIndex()
                local key=(name.." "..gameName.." "..e.UFEId):lower()
                if key:find(word,1,true) then
                    found[#found+1]={e,name,gameName}
                    ids[#ids+1]=key
                end
            end
        end
        local signature=table.concat(ids,"|")
        if stamp==signature then return end
        stamp,count=signature,#found
        table.sort(found,function(a,b)return a[1]:EntIndex()<b[1]:EntIndex() end)
        local scroll=cast:GetVBar():GetScroll()
        p.rows={}
        cast:Clear()
        for _,row in ipairs(found) do
            local e,name,tag=row[1],row[2],row[3]
            local b=cast:Add("DButton")
            b:SetText("") b:SetName("UFEReplay_"..e:EntIndex())
            b:Dock(TOP) b:SetTall(55) b:DockMargin(0,0,2,3)
            local face=Material("entities/npc_ufe_"..e.UFEId..".png","smooth")
            local short=fit(name,"UFEPlayRow",w-120)
            b:SetTooltip(name.."  "..tag)
            function b:Paint(bw,bh)
                local active=IsValid(view) and view.actor==e
                plate(0,0,bw,bh,active and gold or rim,active and violet or self:IsHovered() and bright or soft)
                surface.SetMaterial(face) surface.SetDrawColor(color_white)
                surface.DrawTexturedRectUV(11,5,45,45,.10,0,.90,.79)
                draw.SimpleText(short,"UFEPlayRow",63,17,active and gold or ink,0,1)
                draw.SimpleText(tag,"UFEPlayNote",63,38,ice,0,1)
                if active then arrow(bw-15,28,true) end
            end
            p.rows[e]=b
            b.DoClick=function()
                if IsValid(view) and view.actor==e then p:Arrange(true) else request(e) end
            end
        end
        cast:GetVBar():SetScroll(scroll)
    end
    local function translate()
        stamp=nil rebuild()
    end
    hook.Add("UFELanguageChanged",p,translate)
    translate()
    search.OnValueChange=rebuild
    local close=button(p,w-48,7,28,"×")
    close.DoClick=function() p:Close() end
    local hide=button(p,15,h-42,(w-34)/2,"隐藏 [H]")
    hide.DoClick=function() showControls(false) end
    local finish=button(p,w/2+2,h-42,(w-34)/2,"返回战斗")
    finish.DoClick=close.DoClick
    local expand=vgui.Create("DButton",p)
    expand:SetText("") expand:SetName("UFEReplayExpand")
    expand:SetSize(162,36) expand:SetVisible(false)
    expand.Paint=function() end
    expand.DoClick=function() p:Arrange(false) p:MoveToFront() end
    function p:Arrange(auto)
        local active=IsValid(view)
        self.folded=auto and active and ScrW()-view:GetWide()-w<370
        self:SetSize(self.folded and 162 or w,self.folded and 36 or h)
        expand:SetVisible(self.folded)
        search:SetVisible(not self.folded)
        cast:SetVisible(not self.folded)
        close:SetVisible(not self.folded)
        hide:SetVisible(not active)
        finish:SetVisible(not active)
        cast:SetTall(h-(active and 151 or 181))
        if active and not self.folded and IsValid(self.rows[view.actor]) then cast:ScrollToChild(self.rows[view.actor]) end
    end
    function p:OnRemove()
        picker=nil
        if IsValid(view) then view:Remove() end
        studio(0)
    end
    local held,refresh,ping=input.IsKeyDown(KEY_H),0,RealTime()+30
    hook.Add("Think",p,function()
        if not LocalPlayer():Alive() then p:Close() return end
        if p:IsVisible() and RealTime()>refresh then refresh=RealTime()+.4 rebuild() end
        if RealTime()>ping then ping=RealTime()+30 studio(3) end
        local down=input.IsKeyDown(KEY_H)
        if down and not held and not gui.IsGameUIVisible() and not gui.IsConsoleVisible()
            and not LocalPlayer():IsTyping() and not IsValid(LocalPlayer():GetNWEntity("ufe_drive")) then
            local panel=vgui.GetKeyboardFocus()
            if not (p:IsVisible() and IsValid(panel) and panel:GetClassName()=="TextEntry") then
                showControls(not p:IsVisible())
            end
        end
        held=down
    end)
end
concommand.Add("ufe_studio",function() openPicker() end)

local function show(e,items,restore)
    local def=roster[e.UFEId]
    if not def then return end
    if IsValid(view) then view:Remove() end
    openPicker()
    local w,h=math.min(menu.lang.en and 490 or 432,ScrW()-32),math.min(ScrH()-52,724)
    local f=vgui.Create("DFrame")
    view=f
    f.actor=e
    f:SetSize(w,h)
    picker:Arrange(true)
    function f:OnRemove()
        if view==self then
            view=nil
            if IsValid(picker) then picker:Arrange(false) end
        end
    end
    f:SetPos(ScrW()-w-18,(ScrH()-h)/2)
    f:SetTitle("") f:ShowCloseButton(false) f:SetDeleteOnClose(true)
    f:SetScreenLock(true) f:MakePopup()
    menu.play("open")
    function f:OnClose()
        menu.play("back")
        if IsValid(picker) then picker:Remove() end
    end
    local selected,loop,slow,started=nil,false,false,0
    local paused,pending,nextSend=nil,false,0
    local function current()
        if not selected then return 0 end
        if paused then return paused end
        local last=math.max(1,selected.n-1)
        local frame=(CurTime()-started)*def.fps*(slow and .5 or 1)
        if frame>.15*def.fps and e:GetUFEMotion()==selected.id and e:GetPlaybackRate()>0 then
            frame=e:GetCycle()*last
        elseif loop then frame=frame%last end
        return math.Clamp(math.Round(frame),0,last)
    end
    local focus,lens=LocalPlayer():GetPos():DistToSqr(e:GetPos())>(2100*math.max(1,e:GetModelScale()))^2,nil
    local mapping=cameraMap[e.UFEId] or {}
    hook.Add("CalcView",f,function(frame)
        if not focus or not frame:IsVisible() or not IsValid(e) then return end
        local active=selected and e:GetUFEMotion()==selected.id
        return observe(e,def,active and lens,frame)
    end)
    hook.Add("PreDrawViewModel",f,function(frame)
        if focus and frame:IsVisible() and IsValid(e) then return true end
    end)
    -- Coalesce mouse moves, but always send the last frame on release.
    local function send(frame)
        if not IsValid(e) then return end
        if selected and RealTime()<nextSend then pending={frame} return end
        pending,nextSend=nil,RealTime()+.09
        net.Start("ufe_action")
        net.WriteEntity(e)
        net.WriteBool(selected~=nil)
        if selected then
            net.WriteUInt(selected.id,10)
            net.WriteBool(loop)
            net.WriteBool(slow)
            if frame then
                net.WriteUInt(frame,16)
                net.WriteBool(paused~=nil)
            end
            started=CurTime()-((frame or 0)/def.fps)*(slow and 2 or 1)
        end
        net.SendToServer()
    end
    hook.Add("Think",f,function()
        if not IsValid(e) then f:Remove() return end
        if pending and RealTime()>=nextSend then send(pending[1]) end
    end)
    local function action(k)
        menu.play("select")
        if selected~=k then
            local tag=mapping[k.id]
            lens=tag and include("ufe/cameras/"..tag..".lua")
        end
        selected,paused=k,nil
        send()
    end
    local function seek(frame)
        if not selected then return end
        frame=math.Clamp(math.Round(frame),0,selected.n-1)
        if paused==frame then return end
        paused=frame
        send(frame)
    end
    function f.lockPose()
        if selected then
            nextSend=0
            local frame=current()
            if paused~=frame or pending then paused=frame send(frame) end
        end
    end
    if restore then
        for _,k in ipairs(items) do
            if k.id==restore.id then
                selected,paused,loop,slow=k,restore.frame,restore.loop,restore.slow
                local tag=mapping[k.id]
                lens=tag and include("ufe/cameras/"..tag..".lua")
                break
            end
        end
    end
    local portrait=Material("entities/npc_ufe_"..e.UFEId..".png","smooth")
    local heading
    local count=#items
    local col,secs=w-135,w-60
    f.Paint=function(_,fw,fh)
        if not IsValid(e) then f:Remove() return end
        backdrop(fw,fh)
        title("动作回放",fw/2,22,21)
        arrow(fw/2-61,23,true) arrow(fw/2+61,23,false)
        plate(15,47,fw-30,52,rim,soft)
        surface.SetMaterial(portrait)
        surface.SetDrawColor(color_white)
        surface.DrawTexturedRectUV(26,48,51,50,.10,0,.90,.79)
        draw.SimpleTextOutlined(heading,"UFEPlayName",87,61,ink,0,1,1,navy)
        draw.SimpleText(L(def.cat),"UFEPlayNote",88,84,ice,0,1)
        draw.SimpleText(menu.lang.en and count==1 and "1 clip" or string.format(L("%d 段"),count),"UFEPlayRow",fw-28,78,gold,2,1)
        tile(14,144,fw-28,24,768,256,242,16)
        title("编号",50,156,13)
        title("动作",112,156,13)
        title("声音",col-22,156,13)
        draw.SimpleText("/","UFEPlayID",col,156,ice,1,1)
        title("特效",col+22,156,13)
        title("时长",secs,156,13)
        if count==0 then draw.SimpleText(L("没有匹配的动作"),"UFEPlayRow",fw/2,fh/2+42,ice,1,1) end
        if selected then
            local meta=(current()+1).." / "..(menu.lang.en and selected.n==1 and "1 frame" or string.format(L("%d 帧"),selected.n))..(focus and "   "..L(lens and "招式镜头" or "跟随镜头") or "")
            draw.SimpleText(selected.code,"UFEPlayID",21,fh-109,gold,0,1)
            surface.SetFont("UFEPlayNote")
            local remaining=fw-111-surface.GetTextSize(meta)-(focus and 28 or 0)
            draw.SimpleText(fit(selected.label,"UFEPlayRow",remaining),"UFEPlayRow",80,fh-109,ink,0,1)
            if focus then
                surface.SetFont("UFEPlayNote")
                tile(fw-44-surface.GetTextSize(meta),fh-120,21,21,549,284,66,66)
            end
            draw.SimpleText(meta,"UFEPlayNote",fw-19,fh-109,ice,2,1)
        else
            draw.SimpleText(L("选择动作播放，关闭后恢复战斗"),"UFEPlayNote",fw/2,fh-109,ice,1,1)
        end
    end
    local bar=vgui.Create("DPanel",f)
    bar:SetName("UFEPlayhead")
    bar:SetPos(14,h-101) bar:SetSize(w-28,22) bar:SetCursor("hand")
    bar.Paint=function(s,bw,bh)
        local frac=selected and current()/math.max(1,selected.n-1) or 0
        local span=bw-8
        surface.SetMaterial(parts)
        surface.SetDrawColor(color_white)
        surface.DrawTexturedRectUV(4,7,span,8,10/256,217/512,148/256,238/512)
        if not selected then return end
        local x=math.Round(span*frac)
        surface.DrawTexturedRectUV(4,7,x,8,10/256,248/512,(10+138*frac)/256,269/512)
        surface.DrawTexturedRectUV(x+1,3,7,16,159/256,249/512,166/256,269/512)
        if s:IsHovered() and not s.drag then
            surface.SetDrawColor(ink)
            surface.DrawRect(math.Clamp(s:CursorPos(),4,bw-4),4,1,14)
        end
    end
    bar.OnCursorMoved=function(s)
        if s.drag and selected then seek((s:CursorPos()-4)/(s:GetWide()-8)*(selected.n-1)) end
    end
    bar.OnMousePressed=function(s,key)
        if key~=MOUSE_LEFT or not selected then return end
        s.drag=true s:MouseCapture(true) s:OnCursorMoved()
    end
    bar.OnMouseReleased=function(s,key)
        if key~=MOUSE_LEFT or not s.drag then return end
        s:OnCursorMoved() s.drag=false s:MouseCapture(false)
    end
    bar.OnMouseWheeled=function(_,delta) seek(current()+delta) return true end
    button(f,w-53,7,33,"×").DoClick=function() f:Close() end
    local query=vgui.Create("DTextEntry",f)
    query:SetPos(17,105) query:SetSize(w-181,32)
    query:SetFont("UFEPlayRow") query:SetTextColor(ink) query:SetTextInset(9,0)
    query.Paint=function(s,bw,bh)
        plate(0,0,bw,bh,s:HasFocus() and gold or rim,dark)
        if s:GetText()=="" and not s:HasFocus() then
            draw.SimpleText(L("搜索编号或动作"),"UFEPlayNote",12,bh/2,ice,0,1)
        end
        s:DrawTextEntryText(ink,bright,ink)
    end
    local selectKind=vgui.Create("DComboBox",f)
    selectKind:SetPos(w-157,105) selectKind:SetSize(140,32)
    selectKind:SetSortItems(false) selectKind:SetFont("UFEPlayRow") selectKind:SetTextColor(ink)
    selectKind:SetTextInset(15,0)
    selectKind.Paint=function(s,bw,bh)
        plate(0,0,bw,bh,s:IsHovered() and gold or rim,bright)
        arrow(bw-16,bh/2,true)
    end
    selectKind.DropButton.Paint=function()end
    selectKind.OnMenuOpened=function(s,menu)
        menu.Paint=function(_,bw,bh) surface.SetDrawColor(navy) surface.DrawRect(0,0,bw,bh) end
        for _,row in ipairs(menu:GetCanvas():GetChildren()) do
            row:SetFont("UFEPlayRow") row:SetTextColor(ink)
            row.Paint=function(r,bw,bh)
                local hot=r:IsHovered() or s:GetValue()==r:GetText()
                plate(0,0,bw,bh,hot and gold or rim,hot and violet or navy)
            end
        end
    end
    local list=vgui.Create("DScrollPanel",f)
    list:SetPos(16,171) list:SetSize(w-32,h-295)
    local rowHeight=list:GetTall()/math.max(1,math.Round(list:GetTall()/31))
    local scroll=list:GetVBar()
    scroll:SetWide(11) scroll:SetHideButtons(true)
    scroll.Paint=function(_,bw,bh) surface.SetDrawColor(navy) surface.DrawRect(3,0,bw-6,bh) end
    scroll.btnGrip.Paint=function(s,bw,bh)
        surface.SetDrawColor(s:IsHovered() and ink or gold) surface.DrawRect(2,0,bw-4,bh)
    end
    local filter=0
    local function refresh()
        count=0
        list:Clear()
        list:GetVBar():SetScroll(0)
        local search=string.Trim(query:GetText()):lower()
        for _,k in ipairs(items) do
            if (filter==0 or k.kind==filter) and string.find((k.code..k.label..L(kinds[k.kind])..(k.detail or "")..(k.name or "")):lower(),search,1,true) then
                count=count+1
                local b=list:Add("DButton")
                local height=math.Round(count*rowHeight)-math.Round((count-1)*rowHeight)-1
                b:Dock(TOP) b:SetTall(height) b:DockMargin(0,0,2,1) b:SetText("")
                b.UFEIndex=k.id
                k.short=k.short or fit(k.label,"UFEPlayRow",col-130)
                k.duration=k.duration or string.format("%.2f s",(k.n-1)/def.fps)
                if k.detail or k.short~=k.label then b:SetTooltip(k.label..(k.detail and "\n"..k.detail or "")) end
                local stripe=count%2==0 and soft or dark
                b.Paint=function(s,bw,bh)
                    local active=k==selected
                    local over=s:IsHovered()
                    if active or over then
                        plate(0,0,bw,bh,active and gold or ice,active and violet or bright)
                        arrow(10,15,true)
                    else
                        surface.SetDrawColor(stripe) surface.DrawRect(1,0,bw-2,bh)
                    end
                    local c=active and gold or ink
                    draw.SimpleText(k.code,"UFEPlayID",36,bh/2,active and gold or ice,1,1)
                    draw.SimpleText(k.short,"UFEPlayRow",67,bh/2,c,0,1)
                    draw.SimpleText(k.sounds.." / "..k.fx,"UFEPlayNote",col-16,bh/2,c,1,1)
                    draw.SimpleText(k.duration,"UFEPlayNote",secs-16,bh/2,c,1,1)
                end
                b.DoClick=function() action(k) end
            end
        end
    end
    query.OnValueChange=refresh
    selectKind.OnSelect=function(s,idx,value,data) filter=data refresh() end
    local step=math.floor((w-27)/4)
    button(f,16,h-77,step-5,"上一帧").DoClick=function() seek(current()-1) end
    local pause=button(f,16+step,h-77,step-5,"暂停",function()return paused~=nil end)
    pause.caption=function() return paused and "继续" or "暂停" end
    pause.DoClick=function()
        if not selected then return end
        if not paused then seek(current()) return end
        local frame=paused
        paused=nil
        if frame==selected.n-1 then send() else send(frame) end
    end
    button(f,16+step*2,h-77,step-5,"下一帧").DoClick=function() seek(current()+1) end
    local hide=button(f,16+step*3,h-77,w-32-step*3,"隐藏菜单")
    hide.caption=function() return L("隐藏 [H]") end
    hide:SetTooltip(L("按 H 隐藏或恢复动作回放"))
    hide.DoClick=function() showControls(false) end
    local stride=math.floor((w-132)/4)
    local y=h-42
    button(f,16,y,stride-5,"重播").DoClick=function() if selected then action(selected)end end
    local function toggle(i,txt,read,cb)
        local b=button(f,16+stride*i,y,stride-5,txt,read)
        b.UFEToggle=txt
        b.DoClick=function()
            local frame=current()
            cb()
            if selected and i~=3 then send(frame) end
        end
    end
    toggle(1,"循环",function()return loop end,function()loop=not loop end)
    toggle(2,"半速",function()return slow end,function()slow=not slow end)
    toggle(3,"镜头",function()return focus end,function()focus=not focus end)
    button(f,w-116,y,100,"返回战斗").DoClick=function() f:Close() end
    local function translate()
        heading=fit(L(def.label),"UFEPlayName",w-118)
        bar:SetTooltip(L("拖动定位并暂停，滚轮逐帧调整"))
        hide:SetTooltip(L("按 H 隐藏或恢复动作回放"))
        for _,k in ipairs(items) do
            k.short=nil
            k.label=L(caption(k,def))
            if k.move then
                k.detail=L(skills[k.move] or "技能")
                if areas[k.area] then k.detail=k.detail.."   "..L(areas[k.area]) end
                if k.cost>0 then k.detail=k.detail.."   "..L("能量").." "..k.cost end
            end
        end
        selectKind:Clear()
        selectKind:AddChoice(L("全部动作"),0,filter==0)
        for i,v in ipairs(kinds) do selectKind:AddChoice(L(v),i,filter==i) end
        refresh()
    end
    hook.Add("UFELanguageChanged",f,translate)
    translate()
end

net.Receive("ufe_view",function()
    local e=net.ReadEntity()
    if not IsValid(e) then return end
    local items={}
    for i=1,net.ReadUInt(10) do
        local k={}
        k.id=net.ReadUInt(10)
        k.n=net.ReadUInt(16)
        k.kind=net.ReadUInt(4)
        k.group=net.ReadUInt(7)
        k.slot=net.ReadUInt(10)
        k.tag=net.ReadUInt(4)
        k.sp=net.ReadUInt(6)
        if k.sp>0 then
            k.name=net.ReadString()
            k.move=net.ReadString()
            k.area=net.ReadString()
            k.cost=net.ReadUInt(12)
        end
        k.sounds=net.ReadUInt(8)
        k.fx=net.ReadUInt(8)
        k.hit=net.ReadUInt(8)
        k.code=string.format("a%03d",k.id)
        items[i]=k
    end
    table.sort(items,function(a,b)return a.id<b.id end)
    local restore
    if net.BytesLeft()>0 and net.ReadBool() then
        restore={id=net.ReadUInt(10),frame=net.ReadUInt(16),loop=net.ReadBool(),slow=net.ReadBool()}
    end
    show(e,items,restore)
end)
end
