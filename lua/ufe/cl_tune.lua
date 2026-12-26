return function(roster,menu)
local view
local c,L=menu.colors,menu.lang.text
local function request(e)
    net.Start("ufe_tune")
    net.WriteUInt(e and 1 or 0,3)
    if e then net.WriteEntity(e) end
    net.SendToServer()
end
concommand.Add("ufe_tune_all",function() request() end)
concommand.Add("ufe_tune",function()
    local e=LocalPlayer():GetEyeTrace().Entity
    if IsValid(e) and e.IsUFE then request(e) end
end)
properties.Add("ufe_tune",{
    MenuLabel="#tool.ufe_tuner.name",MenuIcon="icon16/cog.png",Order=359,
    Filter=function(_,e,ply)
        return IsValid(e) and e.IsUFE and (game.SinglePlayer() or ply:IsAdmin() or e:GetCreator()==ply)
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
    body:SetTall(338)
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
        local b=row("DCheckBox",name,4,29)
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
    menu.languageButton(row("DButton","UFELanguage",5,27),label)
    function body:Paint(w,h)
        menu.rect(4,100,w-8,1,c.line)
        menu.rect(w/2-43,90,86,20,c.base)
        draw.SimpleText(L("仅自己生效"),note,w/2,100,c.muted,1,1)
        menu.rect(4,278,w-8,1,c.line)
        draw.SimpleText(L("左键全体   右键个人"),note,w/2,294,c.ink,1,1)
        draw.SimpleText(L("按住 C 右键选人"),note,w/2,315,c.muted,1,1)
    end
end)

local function buildMenu(f,size,hp,damage,immune,reactions,friends,enemies)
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
    local scale=ui.slider(f,220,136,316,"大小倍率",v,"size",10,5000,100,3)
    local health=ui.slider(f,220,173,316,"生命",v,"hp",1,10000,100,3)
    local power=ui.slider(f,220,210,316,"伤害倍率",v,"damage",0,10000,100,3)
    local shake=ui.slider(f,220,298,316,"屏幕震动",v,"shake",0,100,1,1)
    for i,opt in ipairs({{"人类",30},{"原版",100},{"城市巨型",667}}) do
        button(f,220+(i-1)*108,83,100,28,opt[1],function()scale:set(opt[2])end,function()return v.size==opt[2]end)
    end
    button(f,220,326,153,25,"正方始终友好",function()friends=not friends end,function()return friends end)
    button(f,383,326,153,25,"反派主动攻击",function()enemies=not enemies end,function()return enemies end)
    local modes={"原版","按伤害","关闭"}
    local react=button(f,405,248,131,27,"受击动作",function()reactions=(reactions+1)%3 end)
    function react:Paint(w,h)
        local col=menu.button(w,h,reactions~=0,self:IsHovered())
        draw.SimpleText(L(modes[reactions+1]),ui.note,w/2,h/2,col,1,1)
    end
    menu.tip(react,"按伤害时，单次低于生命上限的 1.5% 不触发硬直。关闭仍会扣血。")
    local toggle=button(f,199,248,81,27,"无伤",function()immune=not immune end)
    function toggle:Paint(w,h)
        local col=menu.button(w,h,immune,self:IsHovered())
        draw.SimpleText(L(immune and "开启" or "关闭"),ui.note,w/2,h/2,col,1,1)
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
        rect(82,65,476,291,c.panel)
        rect(82,364,476,61,c.panel)
        text("体型预设",104,97,ui.label)
        text("0.10 – 50.00 ×",104,122,ui.tiny,c.muted)
        text(string.format(L("初代直立约 %d 单位，保留身高差"),math.Round(2.4*v.size)),536,122,ui.tiny,c.muted,2)
        text("大小倍率",104,149)
        text("生命倍率",104,186)
        text("伤害倍率",104,223)
        text("无伤",104,261)
        text("受击动作",296,261,ui.note)
        rect(104,286,432,1,c.line)
        text("屏幕震动",104,311)
        text("对玩家",104,338,ui.note)
        text("个人设置优先",104,394,ui.tiny,c.muted)
    end
    button(f,221,378,143,33,"重置为原版",function()
        scale:set(100) health:set(100) power:set(100) shake:set(100) immune=false reactions=0 friends=false enemies=false
    end)
    local apply=button(f,377,378,159,33,"应用到全体",function()
        RunConsoleCommand("ufe_screen_shake",tostring(v.shake))
        net.Start("ufe_tune")
        net.WriteUInt(2,3)
        net.WriteUInt(v.size,13)
        net.WriteUInt(v.hp,20)
        net.WriteUInt(v.damage,14)
        net.WriteBool(immune)
        net.WriteUInt(reactions,2)
        net.WriteBool(friends) net.WriteBool(enemies)
        net.SendToServer()
    end,nil,"apply")
    menu.tip(apply,"设置场上和之后生成的角色，个人设置优先。")
end

net.Receive("ufe_tune",function()
    local saved=net.ReadBool()
    local size,hp,damage,immune=net.ReadUInt(13),net.ReadUInt(20),net.ReadUInt(14),net.ReadBool()
    if saved then
        if IsValid(view) then view.applied=true view:Close() end
        notification.AddLegacy(L("已应用全体调节，保留单独设置的人物"),NOTIFY_GENERIC,3)
        menu.play("apply")
        return
    end
    local f=vgui.Create("DFrame")
    view=f
    buildMenu(f,size,hp,damage,immune,net.ReadUInt(2),net.ReadBool(),net.ReadBool())
end)
end
