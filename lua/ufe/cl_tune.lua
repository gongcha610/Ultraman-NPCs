return function(roster,menu)
local view
local c,L=menu.colors,menu.lang.text
include("ufe/cl_bars.lua")(roster,menu)
local function request(e)
    net.Start("ufe_tune")
    net.WriteUInt(e and 1 or 0,3)
    if e then net.WriteEntity(e) end
    net.SendToServer()
end
concommand.Add("ufe_tune_all",function() request() end)
local function editable(e)
    return IsValid(e) and (e.IsUFE or e.UFEUnit and not e.UFEUnit.passive)
end
concommand.Add("ufe_tune",function()
    local e=LocalPlayer():GetEyeTrace().Entity
    if editable(e) then request(e) end
end)
properties.Add("ufe_tune",{
    MenuLabel="#tool.ufe_tuner.name",MenuIcon="icon16/cog.png",Order=359,
    Filter=function(_,e,ply)
        return editable(e) and (game.SinglePlayer() or ply:IsAdmin() or e:GetCreator()==ply)
    end,
    Action=function(_,e) request(e) end
})


hook.Add("UFEBuildTunerPanel","UFE_Tuner",function(panel)
    local title,label,note=menu.font(20,true),menu.font(15,true),menu.font(14)
    local banner=Material("ufe/tuner/gallery/fe3_team.png","smooth mips")
    local fade=Material("vgui/gradient-d")
    panel:SetHeaderHeight(68)
    function panel:Paint(w,h)
        menu.rect(0,0,w,h,c.base)
        local wide=math.max(1,w-8)
        local tall=math.min(math.floor(wide*.7),103)
        surface.SetMaterial(banner)
        surface.SetDrawColor(235,240,255)
        surface.DrawTexturedRectUV(4,6,wide,tall,0,0,1,tall/(wide*.7))
        surface.SetMaterial(fade)
        surface.SetDrawColor(c.base)
        surface.DrawTexturedRect(4,16,wide,tall-10)
        menu.trim(0,0,w,h)
    end
    panel.Header:SetText("")
    function panel.Header:Paint(w,h)
        draw.SimpleText(L("奥特曼 NPC 调节"),w<220 and label or title,w/2,47,self:IsHovered() and c.gold or c.ink,1,1)
    end
    local body=vgui.Create("Panel",panel)
    body:SetName("UFEToolSidebar")
    body:SetTall(481)
    panel:AddItem(body)
    local function row(class,name,top,height)
        local p=vgui.Create(class,body)
        p:SetName(name)
        p:Dock(TOP) p:DockMargin(4,top,4,0) p:SetTall(height)
        p.OnCursorEntered=function()menu.play("move")end
        return p
    end
    local function launch(name,command,sub,primary)
        local b=row("DButton",name,primary and 0 or 6,38)
        b:SetText("")
        b:SetConsoleCommand(command)
        menu.tip(b,sub)
        function b:Paint(w,h)
            local color=menu.button(w,h,false,self:IsHovered(),primary and "apply")
            draw.SimpleText(L(name),label,w*.5,h*.5,color,1,1)
        end
        return b
    end
    launch("打开个人设置","ufe_tune_personal","从场上选择一名角色，单独设置会保留到恢复跟随全体。",true)
    local all=launch("打开全体设置","ufe_tune_all","设置场上和之后生成的角色，个人设置优先。")
    if not game.SinglePlayer() and not LocalPlayer():IsAdmin() then
        all:SetEnabled(false) all:SetAlpha(95) menu.tip(all,"全体设置仅限管理员")
    end
    launch("动作回放","ufe_studio","选择场上角色，逐帧回放或定格摆拍。")
    local shake=row("DNumSlider","屏幕震动",35,52)
    shake:SetText(L("屏幕震动")) shake:SetMinMax(0,100)
    hook.Add("UFELanguageChanged",shake,function(self) self:SetText(L("屏幕震动")) end) shake:SetDecimals(0)
    shake:SetDefaultValue(100) shake:SetConVar("ufe_screen_shake")
    shake.Label:SetFont(note) shake.Label:SetTextColor(c.ink)
    shake.Slider:Dock(NODOCK) shake.TextArea:Dock(NODOCK) shake.Label:Dock(NODOCK)
    function shake:PerformLayout(w,h)
        self.Label:SetPos(0,0) self.Label:SetSize(w-50,24)
        self.TextArea:SetPos(w-45,0) self.TextArea:SetSize(45,24)
        self.Slider:SetPos(0,25) self.Slider:SetSize(w,26)
    end
    menu.track(shake.Slider,1)
    menu.field(shake.TextArea,true,note)
    local function toggle(name,cv)
        local b=row("DCheckBox",name,3,25)
        b:SetConVar(cv)
        function b:Paint(w,h)
            local on=self:GetChecked()
            draw.SimpleText(L(w<155 and name=="战斗背景音乐" and "战斗音乐" or name),note,0,h/2,c.ink,0,1)
            local x=w-54
            menu.rect(x,2,54,h-4,self:IsHovered() and c.hover or on and c.on or c.button)
            draw.SimpleText(L(on and "开启" or "关闭"),note,x+27,h/2,on and c.gold or c.muted,1,1)
        end
        function b:DoClick() self:Toggle() menu.play("select") end
    end
    toggle("菜单音效","ufe_menu_sound")
    toggle("战斗背景音乐","ufe_battle_music")
    toggle("对战血条","ufe_health_bars")
    toggle("按键提示","ufe_control_hints")
    local mode=GetConVar("ufe_input_mode")
    local choose=row("DButton","UFEInputMode",3,25)
    choose:SetText("")
    function choose:Paint(w,h)
        local index=mode:GetInt()
        draw.SimpleText(L("操控方式"),note,0,h/2,c.ink,0,1)
        menu.rect(w-86,2,86,h-4,self:IsHovered() and c.hover or c.button)
        draw.SimpleText(L(index==0 and "自动" or index==1 and "键鼠" or "手柄"),note,w-43,h/2,c.gold,1,1)
    end
    function choose:DoClick() mode:SetInt((mode:GetInt()+1)%3) menu.play("select") end
    local preference=GetConVar("ufe_fight_style")
    local styles={"自动","FE3","FER","FE0"}
    local style=row("DButton","UFEFightStyle",3,25)
    style:SetText("")
    function style:Paint(w,h)
        draw.SimpleText(L("对战风格"),note,0,h/2,c.ink,0,1)
        menu.rect(w-86,2,86,h-4,self:IsHovered() and c.hover or c.button)
        draw.SimpleText(L(styles[preference:GetInt()+1]),note,w-43,h/2,c.gold,1,1)
    end
    function style:DoClick() preference:SetInt((preference:GetInt()+1)%4) menu.play("select") end
    menu.tip(style,"切换血条和操控。自动跟随角色，其他作品用 FE3。")
    menu.languageButton(row("DButton","UFELanguage",5,27),label)
    local cancel=row("DButton","UFERelease",12,42)
    cancel:SetText("")
    function cancel:Paint(w,h)
        local col=menu.button(w,h,false,self:IsHovered(),"apply")
        draw.SimpleText(L("取消操控"),label,w/2,h/2,col,1,1)
    end
    function cancel:DoClick() menu.cancelControl(LocalPlayer():GetNWEntity("ufe_drive")) end
    function body:Think()
        local active=IsValid(LocalPlayer():GetNWEntity("ufe_drive"))
        if cancel:IsVisible()~=active then cancel:SetVisible(active) end
    end
    function body:Paint(w,h)
        menu.rect(4,144,w-8,1,c.line)
        menu.rect(w/2-43,134,86,20,c.base)
        draw.SimpleText(L("仅自己生效"),note,w/2,144,c.muted,1,1)
        menu.rect(4,421,w-8,1,c.line)
        if cancel:IsVisible() then return end
        draw.SimpleText(L("左键全体   右键菜单"),note,w/2,437,c.ink,1,1)
        draw.SimpleText(L("按住 C 右键选人"),note,w/2,458,c.muted,1,1)
    end
end)

local function buildMenu(f,size,hp,damage,immune,reactions,friends,enemies,fixed,keep,seconds,revive,intro,idle,autoHost,toughness,incoming,smallMelee)
    local k=math.min((ScrW()-18)/956,(ScrH()-20)/448,.65+ScrH()/1440,2.15)
    local ui=menu.controls(k)
    local px,button,text,rect=ui.px,ui.button,ui.text,ui.rect
    local v={size=size,hp=hp,damage=damage,shake=GetConVar("ufe_screen_shake"):GetInt()}
    f:SetSize(px(956),px(448))
    f:Center() f:SetName("UFETuner") f:SetTitle("")
    f:ShowCloseButton(false) f:SetDeleteOnClose(true)
    f.background,f.artWidth=menu.pick(),px(640)
    menu.open(f)
    local close=button(f,899,16,36,32,"×",function()f:Close()end,nil,"close")
    local language=ui.create("DButton",f,510,17,101,30)
    menu.languageButton(language,ui.note)
    -- All pages share the same row centres and the same control column.
    local pages,active={},1
    for i,name in ipairs({"基本属性","战斗设置","外部攻击","其他设置"}) do
        local page=ui.create("Panel",f,56,97,528,272)
        pages[i]=page
        page:SetVisible(i==active)
        button(f,68+(i-1)*127,62,122,34,name,function()
            pages[active]:SetVisible(false)
            active=i
            page:SetVisible(true)
        end,function()return i==active end,"tab")
    end
    local stats,battle,external,other=unpack(pages)
    local function middle(pos,compact)
        if compact then return 25+(pos-1)*43 end
        return 32+(pos-1)*52
    end
    local function row(pos,name,note,compact)
        local y=middle(pos,compact)
        if pos>1 then rect(22,y-(compact and 22 or 26),484,1,c.line) end
        ui.fit(L(name),22,y,134,c.ink,ui.note)
        if note then ui.fit(L(note),165,y,222,c.muted,ui.tiny) end
    end
    local function option(page,pos,name,key,tip)
        local b=button(page,405,middle(pos,page==other or page==external)-13,101,26,name,function()v[key]=not v[key]end)
        function b:Paint(w,h)
            local on=v[key]
            local col=on and c.gold or c.muted
            draw.SimpleText(L(on and "开启" or "关闭"),ui.note,w-px(58),h/2,col,2,1)
            rect(53,3,48,20,self:IsHovered() and c.hover or on and c.on or c.button)
            rect(53,3,48,1,on and c.violet or c.line)
            rect(on and 80 or 56,6,18,14,col)
        end
        if tip then menu.tip(b,tip) end
    end

    local uniform=fixed>0
    v.fixed=uniform and fixed or 10000
    v.immune,v.friends,v.enemies=immune,friends,enemies
    v.seconds,v.revive,v.keep=seconds,revive,keep
    v.intro,v.idle,v.autoHost=intro,idle,autoHost
    v.toughness,v.incoming,v.smallMelee=toughness,incoming,smallMelee
    function stats:Paint()
        row(1,"体型预设")
        row(2,"大小倍率")
        row(3,"生命模式")
        row(4,uniform and "生命上限" or "生命倍率")
        row(5,"伤害倍率")
    end
    local scale=ui.slider(stats,165,71,341,"大小倍率",v,"size",10,5000,100,3)
    for i,opt in ipairs({{"人类",30},{"原版",100},{"城市巨型",667}}) do
        local b=button(stats,165+(i-1)*116,18,109,28,opt[1],function()
            scale:set(opt[2])
            net.Start("ufe_tune")
            net.WriteUInt(3,3)
            net.WriteUInt(v.size,13)
            net.SendToServer()
        end,function()return v.size==opt[2]end)
        menu.tip(b,"立即保存全体体型，保留个人设置和其他未应用的调整。")
    end
    local field=ui.create("Panel",stats,165,175,341,26)
    local function healthMode()
        field:Clear()
        if uniform then ui.slider(field,0,0,341,"统一血量",v,"fixed",1,9999999,1,4)
        else ui.slider(field,0,0,341,"生命",v,"hp",1,10000,100,3) end
    end
    healthMode()
    for i,name in ipairs({"按原血量缩放","统一血量"}) do
        button(stats,165+(i-1)*174,122,167,28,name,function()
            uniform=i==2
            healthMode()
        end,function()return uniform==(i==2)end)
    end
    local power=ui.slider(stats,165,227,341,"伤害倍率",v,"damage",0,10000,100,3)

    function battle:Paint()
        row(1,"无伤","保留受击表现")
        row(2,"受击动作")
        row(3,"正方始终友好","正方不会攻击玩家")
        row(4,"反派主动攻击","反派将玩家视为敌人")
        row(5,"屏幕震动")
    end
    option(battle,1,"无伤","immune")
    for i,name in ipairs({"原版","按伤害","关闭"}) do
        local b=button(battle,165+(i-1)*116,middle(2)-14,109,28,name,function()reactions=i-1 end,
            function()return reactions==i-1 end)
        menu.tip(b,"按伤害时，单次低于生命上限的 1.5% 不触发硬直。关闭仍会扣血。")
    end
    option(battle,3,"正方始终友好","friends")
    option(battle,4,"反派主动攻击","enemies")
    local shake=ui.slider(battle,165,middle(5)-13,341,"屏幕震动",v,"shake",0,100,1,1)
    menu.tip(shake,"屏幕震动只对自己生效，设为 0 关闭。")

    function external:Paint()
        local function line(pos,name,note)
            local y=middle(pos,true)
            if pos>1 then rect(22,y-28,484,1,c.line) end
            ui.fit(L(name),22,y,134,c.ink,ui.note)
            ui.fit(L(note),22,y+31,484,c.muted,ui.tiny)
        end
        line(1,"外部伤害倍率","玩家和外部 NPC 造成的伤害。0 不扣血，1 为正常值。")
        line(3,"外部韧性","越高越难被打出硬直或击倒，扣血量不变。")
        line(5,"小体型近战碰撞","关闭时，小人近战无法伤害或推倒巨人。巨人仍能踩中小人。")
    end
    local taken=ui.slider(external,165,middle(1,true)-13,341,"外部伤害倍率",v,"incoming",0,1000,100,2)
    local poise=ui.slider(external,165,middle(3,true)-13,341,"外部韧性",v,"toughness",25,2000,100,2)
    menu.tip(poise,"只影响玩家和其他模组或原版 NPC 的攻击。倍率越高，越难被打出硬直或击倒，扣血不变。")
    option(external,5,"小体型近战碰撞","smallMelee")

    option(other,1,"出场动作","intro","关闭后，新生成的角色直接就位。")
    option(other,2,"待机动作","idle","关闭后，空闲角色原地站定，发现敌人仍会战斗。")
    option(other,3,"人间体变身","autoHost","连续命中同一只怪兽、伤害很低时自动变身。玩家操控时不触发。")
    option(other,4,"保留尸体","keep")
    local expiry=ui.create("Panel",other,165,middle(5,true)-13,341,26)
    local duration=ui.slider(expiry,0,0,341,"尸体时长（秒）",v,"seconds",10,3600,1,3)
    local restore=ui.slider(other,165,middle(6,true)-13,341,"复活血量 %",v,"revive",0,100,1,1)
    function other:Paint()
        row(1,"出场动作","生成时播放登场动作",true)
        row(2,"待机动作","空闲时走动或做动作",true)
        row(3,"人间体变身","射击对怪兽无效时变身",true)
        row(4,"保留尸体","保留到手动清理",true)
        row(5,"尸体时长（秒）",v.keep and "已停用自动清理",true)
        row(6,"复活血量 %",nil,true)
        if expiry:IsVisible()==v.keep then expiry:SetVisible(not v.keep) end
        if v.keep then text("不限",506,middle(5,true),ui.note,c.gold,2) end
    end
    local map=menu.mapPanel(f,px(658),px(66),px(278))
    local lock=button(f,658,391,135,31,"锁定机位",function()map:lock()end,function()return map.fixed end)
    local back
    back=button(f,802,391,134,31,"收起预览",function()
        local state=not map:IsVisible()
        map:SetVisible(state) lock:SetVisible(state)
        if state then map.update=3 end
        back:SetPos(px(state and 802 or 520),px(state and 391 or 17))
        back:SetWide(px(state and 134 or 78))
        language:SetPos(px(state and 510 or 470),px(17))
        language:SetWide(px(state and 101 or 46))
        close:SetPos(px(state and 899 or 600),px(16))
        f:SetWide(px(state and 956 or 640)) f:Center()
    end)
    function back:Paint(w,h)
        local col=menu.button(w,h,false,self:IsHovered())
        draw.SimpleText(L(map:IsVisible() and "收起预览" or "实景预览"),ui.note,w/2,h/2,col,1,1)
    end
    local tr=LocalPlayer():GetEyeTrace().Entity
    local ref=IsValid(tr) and tr.IsUFE and tr or nil
    local key=ref and (ref:GetUFEForm()~="" and ref:GetUFEForm() or ref.UFEId) or "fe3_man"
    function f:Paint(w,h)
        menu.backdrop(self)
        menu.card(self,0,px(640),h)
        if map:IsVisible() then
            menu.card(self,px(640),w-px(640),h,true)
            map:set(key,v.size,IsValid(ref) and ref:GetUFEColorway() or "",ref)
            ui.fit(L(roster[key].label),658,34,237,c.ink)
            text(string.format(L("待机约 %d 单位"),math.Round(map.height)),658,366,ui.note,c.cyan)
            text(map.fixed and "已锁定机位" or "拖动旋转   滚轮缩放",936,366,ui.tiny,c.muted,2)
        end
        menu.heading("全体调节",k)
        rect(56,60,528,309,c.panel)
        rect(56,96,528,1,c.line)
        rect(56,370,528,58,c.panel)
        local hint=active==1 and "个人设置优先" or active==2 and "屏幕震动只对自己生效"
            or active==3 and "不影响模组内角色对战" or "复活血量设为 0 时按原规则分配"
        ui.fit(L(hint),78,399,210,c.muted,ui.tiny)
    end
    button(f,294,382,104,33,"重置为原版",function()
        v.keep,v.intro,v.idle,v.autoHost=false,true,true,true
        duration:set(120) restore:set(0)
        taken:set(100) v.smallMelee=false
        uniform=false v.fixed=10000 v.hp=100 healthMode()
        scale:set(100) power:set(100) poise:set(100) shake:set(100)
        v.immune,v.friends,v.enemies=false,false,false
        reactions=0
    end)
    local apply=button(f,410,382,152,33,"应用到全体",function()
        RunConsoleCommand("ufe_screen_shake",tostring(v.shake))
        net.Start("ufe_tune")
        net.WriteUInt(2,3)
        net.WriteUInt(v.size,13)
        net.WriteUInt(v.hp,20)
        net.WriteUInt(v.damage,14)
        net.WriteBool(v.immune)
        net.WriteUInt(reactions,2)
        net.WriteBool(v.friends) net.WriteBool(v.enemies)
        net.WriteUInt(uniform and v.fixed or 0,24)
        net.WriteBool(v.keep) net.WriteUInt(v.seconds,12) net.WriteUInt(v.revive,7)
        net.WriteBool(v.intro) net.WriteBool(v.idle) net.WriteBool(v.autoHost)
        net.WriteUInt(v.toughness,11)
        net.WriteUInt(v.incoming,10) net.WriteBool(v.smallMelee)
        net.SendToServer()
    end,nil,"apply")
    menu.tip(apply,"设置场上和之后生成的角色，个人设置优先。")
end

net.Receive("ufe_tune",function(length)
    local saved=net.ReadBool()
    local size,hp,damage,immune=net.ReadUInt(13),net.ReadUInt(20),net.ReadUInt(14),net.ReadBool()
    if saved then
        if net.ReadBool() then
            notification.AddLegacy(L("全体体型已保存，个人设置优先。"),NOTIFY_GENERIC,2)
            menu.play("apply")
            return
        end
        if IsValid(view) then view.applied=true view:Close() end
        notification.AddLegacy(L("已应用全体调节，保留单独设置的人物"),NOTIFY_GENERIC,3)
        menu.play("apply")
        return
    end
    local f=vgui.Create("DFrame")
    view=f
    buildMenu(f,size,hp,damage,immune,net.ReadUInt(2),net.ReadBool(),net.ReadBool(),net.ReadUInt(24),
        net.ReadBool(),net.ReadUInt(12),net.ReadUInt(7),net.ReadBool(),net.ReadBool(),length<100 or net.ReadBool(),length>=111 and net.ReadUInt(11) or 100,
        length>=122 and net.ReadUInt(10) or 100,length>=122 and net.ReadBool())
end)
end
