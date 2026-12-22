return function(roster,menu)
local view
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
    local free=panel:GetX()>ScrW()/2 and (ScrW()-panel:GetX()) or -(panel:GetX()+panel:GetWide())
    local offset=math.deg(math.atan(free/ScrH()*.39))
    angles:RotateAroundAxis(angles:Forward(),roll)
    angles:RotateAroundAxis(angles:Up(),-offset)
    return {origin=from,angles=angles,fov=56,drawviewer=false,znear=1}
end
local function request(ent)
    if not IsValid(ent) or not ent.IsUFE then return end
    if IsValid(view) then view:Close() end
    net.Start("ufe_view")
    net.WriteEntity(ent)
    net.SendToServer()
end

properties.Add("ufe_actions", {
    MenuLabel="#ufe.actions", MenuIcon="icon16/film.png", Order=360,
    Filter=function(_,e,ply)
        return IsValid(e) and e.IsUFE and (game.SinglePlayer() or ply:IsAdmin() or e:GetCreator()==ply)
    end,
    Action=function(_,e) request(e) end
})

concommand.Add("ufe_actions",function() request(LocalPlayer():GetEyeTrace().Entity) end)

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
    if menu.lang.en then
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
local aerial={[901]="飞行突击",[904]="空中巡航",[941]="跳跃拳击",[942]="跳跃踢击",[943]="高空下击"}
local function caption(k,def)
    if k.tag>0 then return tags[k.tag] end
    if def and def.g=="nx" and aerial[k.id] then return aerial[k.id] end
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
            title(label,bw/2,15,15,hot and gold or color_white)
        end
    end
    b.OnCursorEntered=function()menu.play("move")end
    return b
end
local function show(e,items)
    local def=roster[e.UFEId]
    if not def then return end
    local w,h=math.min(menu.lang.en and 490 or 432,ScrW()-32),math.min(ScrH()-52,724)
    local f=vgui.Create("DFrame")
    view=f
    f:SetSize(w,h)
    f:SetPos(ScrW()-w-18,(ScrH()-h)/2)
    f:SetTitle("") f:ShowCloseButton(false) f:SetDeleteOnClose(true)
    f:SetScreenLock(true) f:MakePopup()
    menu.play("open")
    function f:OnClose() menu.play("back") end
    local selected,loop,slow,started=nil,false,false,0
    local focus,lens=false,nil
    local mapping=cameraMap[e.UFEId] or {}
    hook.Add("CalcView",f,function(frame)
        if not focus or not frame:IsVisible() or not IsValid(e) then return end
        local active=selected and e:GetUFEMotion()==selected.id
        return observe(e,def,active and lens,frame)
    end)
    hook.Add("PreDrawViewModel",f,function(frame)
        if focus and frame:IsVisible() and IsValid(e) then return true end
    end)
    local function action(k)
        if k then menu.play("select") end
        if not IsValid(e) then f:Close() return end
        if selected~=k then
            local tag=k and mapping[k.id]
            lens=tag and include("ufe/cameras/"..tag..".lua")
        end
        selected=k
        started=CurTime()
        net.Start("ufe_action")
        net.WriteEntity(e)
        net.WriteBool(k~=nil)
        if k then
            net.WriteUInt(k.id,10)
            net.WriteBool(loop)
            net.WriteBool(slow)
        end
        net.SendToServer()
    end
    f.OnRemove=function() if IsValid(e) then action(nil) end end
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
        local frac=0
        if selected then
            local duration=math.max(.016,(selected.n-1)/def.fps)*(slow and 2 or 1)
            local t=(CurTime()-started)/duration
            frac=loop and t%1 or math.Clamp(t,0,1)
            local meta=(menu.lang.en and selected.n==1 and "1 frame" or string.format(L("%d 帧"),selected.n))..(focus and "   "..L(lens and "招式镜头" or "跟随镜头") or "")
            draw.SimpleText(selected.code,"UFEPlayID",21,fh-68,gold,0,1)
            surface.SetFont("UFEPlayNote")
            local remaining=fw-111-surface.GetTextSize(meta)-(focus and 28 or 0)
            draw.SimpleText(fit(selected.label,"UFEPlayRow",remaining),"UFEPlayRow",80,fh-68,ink,0,1)
            if focus then
                surface.SetFont("UFEPlayNote")
                tile(fw-44-surface.GetTextSize(meta),fh-79,21,21,549,284,66,66)
            end
            draw.SimpleText(meta,"UFEPlayNote",fw-19,fh-68,ice,2,1)
        else
            draw.SimpleText(L("选择动作播放，关闭后恢复战斗"),"UFEPlayNote",fw/2,fh-68,ice,1,1)
        end
        surface.SetMaterial(parts)
        surface.SetDrawColor(color_white)
        surface.DrawTexturedRectUV(18,fh-56,fw-36,8,10/256,217/512,148/256,238/512)
        if frac>0 then
            local x=(fw-36)*frac
            surface.DrawTexturedRectUV(18,fh-56,x,8,10/256,248/512,(10+138*frac)/256,269/512)
            surface.DrawTexturedRectUV(16+x,fh-58,5,12,159/256,249/512,166/256,269/512)
        end
    end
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
    list:SetPos(16,171) list:SetSize(w-32,h-254)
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
    local stride=math.floor((w-132)/4)
    local y=h-42
    button(f,16,y,stride-5,"重播").DoClick=function() if selected then action(selected)end end
    local function toggle(i,txt,read,cb)
        local b=button(f,16+stride*i,y,stride-5,txt,read)
        b.UFEToggle=txt
        b.DoClick=function() cb() if selected then action(selected)end end
    end
    toggle(1,"循环",function()return loop end,function()loop=not loop end)
    toggle(2,"半速",function()return slow end,function()slow=not slow end)
    toggle(3,"镜头",function()return focus end,function()focus=not focus end)
    button(f,w-116,y,100,"返回战斗").DoClick=function() f:Close() end
    local function translate()
        heading=fit(L(def.label),"UFEPlayName",w-118)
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
    show(e,items)
end)
end
