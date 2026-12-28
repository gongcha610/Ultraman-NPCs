return function(roster,menu,tune)
local lang=menu and menu.lang
local fight=include("ufe/fight.lua")
local weapon="weapon_ufe_transform"
local function label(zh,en)
    return lang and lang.en and en or zh
end
local sw={Base="weapon_base",PrintName="奥特曼变身器 / Ultra Changer",Category="Ultraman NPCs",
    Spawnable=true,UseHands=true,ViewModel="models/ufe/gear/c_changer.mdl",WorldModel="models/ufe/gear/w_changer.mdl",
    Primary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo="none"},
    Secondary={ClipSize=-1,DefaultClip=-1,Automatic=false,Ammo="none"}}
local devices=include("ufe/device_map.lua")
local function device(w)
    local key=w:GetNWString("ufe_choice","fe3_man")
    local d=roster[key]
    local name=d and d.n:match("^[^_]+")
    local index=devices.forms[name] or 0
    local def=devices.gear[index]
    if def.open then
        local start=w:GetNWFloat("ufe_raise",0)
        if start>0 then
            local t=(CurTime()-start)/def.time
            if t>=.3 then index=def.open+math.min(2,math.floor((t-.3)*14)) end
        end
    end
    return index,def,name=="blu" and "ren" or def.move
end
function sw:Initialize()
    self:SetHoldType("normal")
    if SERVER then self:SetBodygroup(0,(device(self))) end
end
function sw:SecondaryAttack()
    self:SetNextSecondaryFire(CurTime()+.5)
    if SERVER and not self.changing and IsValid(self:GetOwner()) and not self:GetOwner().UFEDriver then
        net.Start("ufe_choose_form") net.Send(self:GetOwner())
    end
end
local function ready(w,p)
    return IsValid(p) and w:GetOwner()==p and p:GetActiveWeapon()==w and p:Alive() and not p.UFEDriver and not p:InVehicle()
end
function sw:PrimaryAttack()
    local _,def=device(self)
    local now=CurTime()
    self:SetNextPrimaryFire(now+def.time+.15)
    if CLIENT or self.changing then return end
    local p=self:GetOwner()
    if not ready(self,p) then return end
    self.changing={owner=p,key=self:GetNWString("ufe_choice","fe3_man"),finish=now+def.time,open=def.open}
    self:SetNWFloat("ufe_raise",now)
    self:EmitSound("ufe/contact/gather.wav",75,106,.48)
end
local function cancel(w)
    if SERVER and w.changing then
        w.changing=nil
        w:SetNWFloat("ufe_raise",0)
        w:SetBodygroup(0,(device(w)))
        w:SetNextPrimaryFire(CurTime()+.15)
    end
end
function sw:Holster() cancel(self) return true end
function sw:OnDrop() cancel(self) self:SetBodygroup(0,0) end
function sw:Equip() self:SetBodygroup(0,(device(self))) end
function sw:Think()
    local action=self.changing
    if not action then return end
    local p,key=action.owner,action.key
    if not ready(self,p) or p:KeyDown(IN_RELOAD) then cancel(self) return end
    if CurTime()<action.finish then
        if action.open then
            local index=device(self)
            if self:GetBodygroup(0)~=index then self:SetBodygroup(0,index) end
        end
        return
    end
    cancel(self)
    if not roster[key] or not hook.Run("PlayerSpawnNPC",p,"npc_ufe_"..key,"") then return end
    local e=ents.Create("npc_ufe_"..key)
    if not IsValid(e) then return end
    e:SetCreator(p)
    e:SetPos(p:GetPos()+Vector(0,0,5))
    e:SetAngles(Angle(0,p:EyeAngles().y,0))
    e:Spawn()
    if not IsValid(e) or e.UFEDead then return end
    e:Activate()
    if not hook.Run("UFEControl",p,e,self) then e:Remove() return end
    hook.Run("PlayerSpawnedNPC",p,e)
    p:AddCleanup("npcs",e)
end
if CLIENT then include("ufe/cl_changer.lua")(sw,weapon,device,devices.arms) end
weapons.Register(sw,weapon)

if CLIENT then
    local pad=include("ufe/cl_input.lua")(weapon)
    local style=CreateClientConVar("ufe_fight_style","0",true,true,"0 auto, 1 FE3, 2 FER, 3 FE0",0,3)
    function menu.fightStyle(game) return fight.mode(style:GetInt(),game) end
    function menu.finishOptions(p)
        local options=p:GetNWString("ufe_finish","")
        if options~="" and CurTime()<p:GetNWFloat("ufe_deadline",0) then return options end
    end
    local function drive(e,action,order)
        if not IsValid(e) then return end
        net.Start(action or "ufe_control")
        net.WriteEntity(e)
        net.WriteUInt(e:GetCreationID(),32)
        if order then net.WriteUInt(order,2) end
        net.SendToServer()
    end
    local orders={
        {"follow","跟随我","icon16/user_go.png",1},
        {"hold","原地待命","icon16/control_pause.png",2},
        {"dismiss","解除跟随","icon16/user_delete.png",0}
    }
    local function canOrder(e,p,id)
        return IsValid(e) and e:GetNWEntity("ufe_order_owner")==p and e:Health()>0
            and p:Alive() and not p:InVehicle() and not IsValid(p:GetNWEntity("ufe_drive"))
            and e:GetNWInt("ufe_squad",0)~=id
    end
    for n,item in ipairs(orders) do
        local id=item[4]
        properties.Add("ufe_"..item[1],{
            MenuLabel="#ufe."..item[1],MenuIcon=item[3],Order=360+n,
            Filter=function(_,e,p) return canOrder(e,p,id) end,
            Action=function(_,e) drive(e,"ufe_squad",id) end
        })
    end
    net.Receive("ufe_squad",function()
        local msg={
            [0]=label("已解除跟随","Dismissed"),label("正在跟随你","Following you"),
            label("已原地待命","Holding position"),label("动作结束后再下令","Wait for the move to finish")
        }
        notification.AddLegacy(msg[net.ReadUInt(2)],NOTIFY_HINT,2)
    end)
    properties.Add("ufe_control",{
        MenuLabel="#ufe.control",MenuIcon="icon16/controller.png",Order=358,
        Filter=function(_,e,p)
            return IsValid(e) and (e.IsUFE or e.UFEUnit) and e:Health()>0 and p:Alive() and not p:InVehicle()
                and not IsValid(p:GetNWEntity("ufe_drive")) and (game.SinglePlayer() or p:IsAdmin() or e:GetCreator()==p)
        end,
        Action=function(_,e) drive(e) end
    })
    function menu.cancelControl(e)
        if e==LocalPlayer():GetNWEntity("ufe_drive") then drive(e,"ufe_release") end
    end
    properties.Add("ufe_release",{
        MenuLabel="#ufe.release",MenuIcon="icon16/controller_delete.png",Order=358,
        Filter=function(_,e,p) return IsValid(e) and p:GetNWEntity("ufe_drive")==e end,
        Action=function(_,e) menu.cancelControl(e) end
    })
    -- Sandbox only picks entities within 1024 units. A giant's camera can be farther away.
    hook.Add("GUIMousePressed","ufe_release",function(code,dir)
        if code~=MOUSE_RIGHT or input.IsButtonDown(MOUSE_LEFT) then return end
        local p=LocalPlayer()
        local e=p:GetNWEntity("ufe_drive")
        local panel=vgui.GetHoveredPanel()
        if not IsValid(e) or not IsValid(panel) or not panel:IsWorldClicker() then return end
        local eye=MainEyePos()
        if IsValid(properties.GetHovered(eye,dir)) then return end
        local tr=util.TraceLine({start=eye,endpos=eye+dir*32768,filter=p,mask=MASK_ALL})
        if tr.Entity==e then properties.OpenEntityMenu(e,tr) end
    end)
    net.Receive("ufe_control",function()
        local e=net.ReadEntity()
        if not IsValid(e) then
            notification.AddLegacy(label("暂时无法接管该角色","Can't take control right now"),NOTIFY_HINT,2)
            return
        end
        local list=DermaMenu()
        if e==LocalPlayer():GetNWEntity("ufe_drive") then
            list:AddOption(lang.text("取消操控"),function()menu.cancelControl(e)end):SetIcon("icon16/controller_delete.png")
        else
            list:AddOption(lang.text("操控奥特曼 / 怪兽"),function()drive(e)end):SetIcon("icon16/controller.png")
            local replay=properties.List.ufe_actions
            if replay and replay:Filter(e,LocalPlayer()) then
                list:AddOption(lang.text("动作回放"),function() replay:Action(e) end):SetIcon(replay.MenuIcon)
            end
        end
        for _,item in ipairs(orders) do
            local id=item[4]
            if canOrder(e,LocalPlayer(),id) then
                list:AddOption(lang.text(item[2]),function() drive(e,"ufe_squad",id) end):SetIcon(item[3])
            end
        end
        if e.IsUFE or e.UFEUnit and not e.UFEUnit.passive then
            list:AddOption(lang.text("打开个人设置"),function()
                if not IsValid(e) then return end
                net.Start("ufe_tune") net.WriteUInt(1,3) net.WriteEntity(e) net.SendToServer()
            end):SetIcon("icon16/cog.png")
        end
        list:Open(ScrW()/2,ScrH()/2)
    end)
    net.Receive("ufe_choose_form",function()
        local w=LocalPlayer():GetActiveWeapon()
        if not IsValid(w) or w:GetClass()~=weapon then return end
        local key=w:GetNWString("ufe_choice","fe3_man")
        local ui,c=menu.controls(1),menu.colors
        local wide,tall=math.min(500,ScrW()-24),math.min(600,ScrH()-24)
        local f=vgui.Create("DFrame")
        f:SetSize(wide,tall) f:Center() f:SetTitle("") f:ShowCloseButton(false)
        local title=menu.font(21,true)
        function f:Paint(width,h)
            menu.backdrop(self)
            menu.rect(1,1,width-2,h-2,c.base)
            menu.trim(0,0,width,h)
            draw.SimpleText(label("选择变身角色","Choose a form"),title,19,25,c.gold,0,1)
        end
        ui.button(f,wide-53,12,36,27,"×",function() f:Close() end,nil,"close")
        local list=ui.create("DScrollPanel",f,16,86,wide-32,tall-103)
        local search=ui.entry(f,16,48,wide-32,"查找人物","",false,function(t)
            local q=string.lower(string.Trim(t:GetText()))
            for _,b in ipairs(list:GetCanvas():GetChildren()) do
                b:SetVisible(string.find(b.filter,q,1,true)~=nil)
            end
            list:GetVBar():SetScroll(0)
            list:InvalidateLayout()
        end)
        search.hint="搜索名字、作品或编号"
        for id,d in SortedPairs(roster) do
            local b=ui.button(list,0,0,wide-50,42,id,function()
                net.Start("ufe_choose_form") net.WriteString(id) net.SendToServer()
                f.applied=true f:Close()
            end)
            b:Dock(TOP) b:DockMargin(0,0,2,3)
            b.filter=string.lower(d.label.." "..d.en.." "..id)
            local icon
            function b:Paint(width,h)
                local col=menu.button(width,h,id==key,self.padFocus or self:IsHovered())
                icon=icon or Material("entities/npc_ufe_"..id..".png","smooth")
                surface.SetMaterial(icon) surface.SetDrawColor(color_white)
                surface.DrawTexturedRect(6,3,36,36)
                ui.fit(lang.text(d.label),52,h/2,width-115,col)
                draw.SimpleText(string.upper(d.g),ui.note,width-12,h/2,c.cyan,2,1)
            end
        end
        menu.open(f)
        pad.navigate(f,list)
    end)
    -- Tool help covers the combat view. Leave the player's global help setting alone.
    local gun,original
    local function hidden() end
    hook.Add("Think","ufe_driver",function()
        local p=LocalPlayer()
        local w=IsValid(p) and IsValid(p:GetNWEntity("ufe_drive")) and p:GetActiveWeapon()
        if not IsValid(w) or w:GetClass()~="gmod_tool" or w.Mode~="ufe_tuner" then w=nil end
        if gun==w then return end
        if IsValid(gun) and gun.DrawHUD==hidden then gun.DrawHUD=original end
        gun=w
        if gun then original=gun:GetTable().DrawHUD gun.DrawHUD=hidden end
    end)
    local camera
    hook.Add("CalcView","ufe_driver",function(p,_,ang,fov)
        local e=p:GetNWEntity("ufe_drive")
        if not IsValid(e) then camera=nil return end
        local h=e:OBBMaxs().z
        local at=e:GetPos()+Vector(0,0,h*.64)
        if e.UFEUnit and e.UFEUnit.vehicle then
            local b=e.UFEUnit.bounds[2]
            h=math.max(h,b[1]*1.38,b[2]*1.38)
        end
        local foe=p:GetNWEntity("ufe_duel")
        local side=p:GetNWInt("ufe_side",0)
        local box={start=at,mins=Vector(-5,-5,-5),maxs=Vector(5,5,5),filter={p,e},mask=MASK_SOLID}
        local eye,look
        local intro=e:GetNWInt("UFETransformIntro",-1)
        local opening=intro>=0 and intro==e:GetUFEActionSerial()
        if opening then
            -- Follow the animated body during the descent, not the ground hull.
            local root=e:GetBoneMatrix(e:LookupBone("track_000") or 0)
            local mid=e:GetPos()+Vector(0,0,h*.51)
            if root then mid.z=math.max(mid.z,root:GetTranslation().z+h*.07) end
            box.start=mid
            box.endpos=mid+(e:GetForward()*1.32+e:GetRight()*1.27)*h-Vector(0,0,h*.19)
            local tr=util.TraceHull(box)
            if not tr.StartSolid and tr.Fraction>.72 then
                at,eye,look=mid,tr.HitPos,mid
            end
        elseif side~=0 and IsValid(foe) and foe:Health()>0 and not p:GetNWBool("ufe_free") then
            local a,b=e:GetPos(),foe:GetPos()
            local other=foe:OBBMaxs().z
            local floor,top=math.min(a.z,b.z),math.max(a.z+h,b.z+other)
            local height=top-floor
            local line=Vector(b.x-a.x,b.y-a.y,0)
            local wide=line:Length()*.56+math.max(h,other)*.48
            -- Source FOV uses a 4:3 reference. Room for feet, raised hands and the HUD.
            local angle=math.Clamp(fov,65,82)
            local span=math.max(height*.97,wide*math.max(1,ScrH()*4/(ScrW()*3)))
            local dist=span/math.tan(math.rad(angle*.5))+math.max(h,other)*.16
            local mid=(a+b)*.5
            mid.z=floor+height*.51
            box.start=mid
            box.filter={p,e,foe}
            box.endpos=mid+line:Angle():Right()*(dist*side)+Vector(0,0,height*.11)
            local tr=util.TraceHull(box)
            if line:Length2D()>1 and not tr.StartSolid and tr.Fraction>.7 then
                eye,look=tr.HitPos,mid
                fov=math.min(108,math.deg(2*math.atan(math.tan(math.rad(angle*.5))/tr.Fraction)))
            end
        end
        if not eye then
            local forward=ang:Forward()*h
            box.start=at
            box.endpos=at-forward*1.55+Vector(0,0,h*.47)
            box.start=util.TraceHull(box).HitPos
            box.endpos=box.start+ang:Right()*(h*.53)
            eye,look=util.TraceHull(box).HitPos,at+forward*1.36
        end
        if camera and camera.actor==e and not opening and eye:DistToSqr(camera.eye)<(h*8)^2 then
            local t=1-math.exp(-14*RealFrameTime())
            eye=LerpVector(t,camera.eye,eye)
            look=LerpVector(t,camera.look,look)
            box.start,box.endpos=at,eye
            local path=util.TraceHull(box)
            if path.Hit and not path.StartSolid then eye=path.HitPos end
            fov=Lerp(t,camera.fov,fov)
        end
        camera={actor=e,eye=eye,look=look,fov=fov}
        local view=(look-eye):Angle()
        hook.Run("UFEDriveView",p,eye,view)
        local age=CurTime()-p:GetNWFloat("ufe_impact",-1)
        if age>=0 and age<.28 then
            local stroke=p:GetNWFloat("ufe_kick")*GetConVar("ufe_screen_shake"):GetFloat()*.01
            local pulse=math.sin(math.min(1,age/.04)*1.57)*(1-age/.28)^2
            fov=fov-19*stroke*pulse
            view.p=view.p+stroke*math.sin(age*52)*pulse*4
        end
        return {origin=eye,angles=view,fov=fov,drawviewer=true}
    end)
    local hints=CreateClientConVar("ufe_control_hints","1",true,false,"Show controls while driving a character",0,1)
    local function driveHUD(p,e)
        local size=math.Clamp(math.floor(ScrH()*.022),14,22)
        local font=menu.font(size,true)
        local w,h=ScrW()*.5,ScrH()*.888
        local free=p:GetNWBool("ufe_free")
        local mode=free and label("自由","Free") or label("自动","Auto")
        local hint=label("WASD 移动   Shift 冲刺/侧闪   Ctrl 切目标   Alt 镜头","WASD Move   Shift Run/Dodge   Ctrl Target   Alt View")
        local move=label("左键 轻击    E 重击    F 防御    右键 技能    R 退出",
            "LMB Light    E Heavy    F Guard    RMB Skill    R Exit")
        local cue=p:GetNWInt("ufe_cue",0)
        local gamepad=pad.active()
        if gamepad then
            move=label("X 轻击    Y 重击    A 防御    B 技能    长按 L3 退出",
                "X Light    Y Heavy    A Guard    B Skill    Hold L3 Exit")
            hint=label("左摇杆 移动   RB 冲刺/侧闪   LB 切目标   R3 镜头","LS Move   RB Run/Dodge   LB Target   R3 View")
        end
        if p:GetNWBool("ufe_throw") then
            move=move..(gamepad and label("    X+Y 投技","    X+Y Throw") or label("    G 投技","    G Throw"))
        end
        if e.UFEUnit then
            local u=e.UFEUnit
            local help=gamepad and label("左摇杆 移动    RB 加速    长按 L3 退出","LS Move    RB Boost    Hold L3 Exit")
                or label("WASD 移动    Shift 加速    R 退出","WASD Move    Shift Boost    R Exit")
            if u.flying then help=help..(gamepad and label("    A 升    LB 降","    A Up    LB Down")
                or label("    空格 升    Ctrl 降","    Space Up    Ctrl Down")) end
            local attack=(not hints:GetBool() or u.passive) and "" or gamepad and label("    X 攻击    B 强攻","    X Attack    B Heavy")
                or label("    左键 攻击    右键 强攻","    LMB Attack    RMB Heavy")
            draw.SimpleTextOutlined(lang.text(u.zh).."    "..e:Health().." / "..e:GetMaxHealth()..attack,font,w,h,color_white,1,1,1,color_black)
            if not hints:GetBool() then return end
            draw.SimpleTextOutlined(help,menu.font(size-1,false),w,h+size*1.42,menu.colors.cyan,1,1,1,color_black)
            return
        end
        local style=menu.fightStyle(roster[e.UFEId].g)
        local boost=p:GetNWInt("ufe_boost",0)
        local options=menu.finishOptions(p)
        if options then
            menu.finishHUD(p,string.Explode("\n",options),gamepad)
            return
        end
        local panel=p:GetNWString("ufe_panel","")
        if panel~="" and tonumber(panel:sub(1,1))==style then
            menu.chargeHUD(p,style,panel:sub(2),gamepad)
            return
        end
        local jump=gamepad and label("View 跳跃","View Jump") or label("空格/H 跳跃","Space/H Jump")
        local detail=style==1 and label("击晕后按亮起的键选招","Stun, then press a lit button")
            or style==2 and (gamepad and label("原地按住 RB 集气   X / Y / B 选招   长按 Y 蓄力重击","Stand still and hold RB   X / Y / B Special   Hold Y for Heavy")
                or label("原地按住 Shift 集气   J / K / L 选招   长按重击蓄力","Stand still and hold Shift   J / K / L Special   Hold Heavy to charge"))
            or p:GetNWInt("ufe_side",0)~=0 and label("方向 + 技能   前 小招   下 中招   后 大招","Direction + Skill    Toward 1    Down 2    Away 3")
            or label("方向 + 技能   前 小招   左右 中招   后 大招","Direction + Skill    Forward 1    Side 2    Back 3")
        local status=cue==7 and label("反击窗口","Counter now") or boost>0 and label("蓄力 +","Power +")..math.Round(boost).."%"
            or cue==1 and label("防御","Guard") or cue==2 and (label("连段   ","Link   ")..(gamepad and "X / Y" or label("左键 / E","LMB / E")))
            or cue==3 and (label("眩晕追击   ","Follow-up   ")..(gamepad and "B" or label("右键","RMB")))
            or cue==4 and label("重击","Heavy") or cue==5 and label("轻击","Light")
            or cue==6 and (gamepad and label("Y + B  搭档合击","Y + B  Team attack") or label("E + 右键  搭档合击","E + RMB  Team attack"))
        local full=GetConVar("ufe_health_bars"):GetBool()
        if full and style~=1 then h=ScrH()*(style==3 and .724 or .79) end
        local hp=full and "" or e:Health().." / "..e:GetMaxHealth().."    "
        if not full then
            local energy=e:GetUFEChargeLevel()
            local width=math.floor(math.min(w*.46,280))
            menu.rect(w-width*.5-1,h-size-1,width+2,6,menu.colors.base)
            menu.rect(w-width*.5,h-size,width*energy*.01,4,energy>=100 and menu.colors.gold or menu.colors.cyan)
        end
        if not hints:GetBool() then
            if not full then draw.SimpleTextOutlined(hp,font,w,h,color_white,1,1,1,color_black) end
            if status then draw.SimpleTextOutlined(status,font,w,h+(full and 0 or size*1.36),menu.colors.gold,1,1,1,color_black) end
            return
        end
        local note=menu.font(size-1,false)
        local info=hp..hint.."   "..jump.."   ["..mode.."]"
        surface.SetFont(note)
        local bw=math.max(surface.GetTextSize(info),(surface.GetTextSize(detail)))
        surface.SetFont(font)
        bw=math.max(bw,(surface.GetTextSize(move)))+size*2
        menu.rect(w-bw/2,h-size*.72,bw,size*4.28,menu.colors.well)
        draw.SimpleText(move,font,w,h,color_white,1,1)
        draw.SimpleText(info,note,w,h+size*1.36,menu.colors.muted,1,1)
        draw.SimpleText(status or detail,note,w,h+size*2.72,status and menu.colors.gold or menu.colors.cyan,1,1)
    end
    hook.Add("HUDShouldDraw","ufe_driver",function(name)
        if name~="CHudHealth" and name~="CHudBattery" and name~="CHudAmmo" and name~="CHudSecondaryAmmo" and name~="CHudCrosshair" then return end
        local p=LocalPlayer()
        if IsValid(p) and IsValid(p:GetNWEntity("ufe_drive")) then return false end
    end)
    hook.Add("HUDPaint","ufe_driver",function()
        local p=LocalPlayer()
        local e=p:GetNWEntity("ufe_drive")
        local w=p:GetActiveWeapon()
        local text
        if IsValid(e) then
            return driveHUD(p,e)
        end
        if IsValid(w) and w:GetClass()==weapon then
            local d=roster[w:GetNWString("ufe_choice","fe3_man")]
            if not d then return end
            if w:GetNWFloat("ufe_raise",0)>0 then
                text=lang.text(d.label)..(pad.active() and label("    B 取消","    B Cancel") or label("    R 取消","    R Cancel"))
            else
                text=lang.text(d.label)..(pad.active() and label("    A 变身   B 选择","    A Transform   B Select")
                    or label("    左键变身   右键选择","    LMB Transform   RMB Select"))
            end
        end
        if text then draw.SimpleTextOutlined(text,"DermaDefaultBold",ScrW()/2,ScrH()*.86,color_white,1,1,1,color_black) end
    end)
    return
end

util.AddNetworkString("ufe_choose_form")
util.AddNetworkString("ufe_control")
net.Receive("ufe_control",function(_,p)
    if CurTime()<(p.UFEControlAt or 0) then return end
    p.UFEControlAt=CurTime()+.2
    local e=net.ReadEntity()
    if not IsValid(e) or e:GetCreationID()~=net.ReadUInt(32) or not tune.allowed(p,e,true)
        or not properties.CanBeTargeted(e,p) or not gamemode.Call("CanProperty",p,"ufe_control",e)
        or not hook.Run("UFEControl",p,e) then
        net.Start("ufe_control") net.WriteEntity(NULL) net.Send(p)
    end
end)
net.Receive("ufe_choose_form",function(_,p)
    local w=p:GetActiveWeapon()
    if not IsValid(w) or w:GetClass()~=weapon or p.UFEDriver then return end
    local key=net.ReadString()
    if roster[key] and not w.changing then
        w:SetNWString("ufe_choice",key)
        w:SetBodygroup(0,(device(w)))
    end
end)

local function release(p)
    local d=p.UFEDriver
    if not d then return end
    p.UFEDriver=nil
    p:SetNWEntity("ufe_drive",NULL)
    p:SetNWEntity("ufe_duel",NULL)
    p:SetNWInt("ufe_side",0)
    p:SetNWInt("ufe_cue",0)
    p:SetNWString("ufe_finish","")
    p:SetNWString("ufe_panel","")
    p:SetNWInt("ufe_boost",0)
    p:SetNWFloat("ufe_impact",-1)
    p:SetNWBool("ufe_free",false)
    p:SetNoDraw(d.hidden) p:SetNotSolid(d.ghost)
    local e=d.actor
    if not IsValid(e) then return end
    e:RemoveCallOnRemove("ufe_driver")
    e.UFEDriver=nil
    e.UFENextSearch=0
    if e.UFEUnit then
        e.UFEEnemy,e.UFEScan,e.UFEPassAt=nil,nil,nil
    else
        e.UFEHome,e.UFEPath,e.UFEPatrol=nil,nil,nil
    end
    if d.weapon and not e.UFEDead then e:Remove() end
end
util.AddNetworkString("ufe_release")
net.Receive("ufe_release",function(_,p)
    local e=net.ReadEntity()
    if p.UFEDriver and IsValid(e) and p.UFEDriver.actor==e and e:GetCreationID()==net.ReadUInt(32) then release(p) end
end)
hook.Add("UFEControl","ufe_driver",function(p,e,w)
    if not tune.allowed(p,e,true) or p.UFEStudio or e.UFEStudioStill or not p:Alive() or p:InVehicle() or p.UFEDriver or e.UFEDriver
        or e.UFEViewing or e.UFEAway or e.UFEPair or e.UFETeamWalk or e.UFESync or IsValid(p:GetDrivingEntity()) then return false end
    local d={actor=e,pilot=p,weapon=w,ready=CurTime()+.35,buttons=0,yaw=e:GetAngles().y}
    if e.UFEDef then d.style=fight.mode(p:GetInfoNum("ufe_fight_style",0),e.UFEDef.g) end
    d.hidden,d.ghost=p:GetNoDraw(),not p:IsSolid()
    p:SetNoDraw(true) p:SetNotSolid(true)
    e.UFEDriver,p.UFEDriver=d,d
    p:SetNWEntity("ufe_drive",e)
    p:SetNWBool("ufe_throw",e.IsUFE==true and #e.UFEData.throws>0)
    e:CallOnRemove("ufe_driver",function()
        if IsValid(p) and p.UFEDriver==d then d.actor=NULL release(p) end
    end)
    return true
end)
hook.Add("SetupPlayerVisibility","ufe_driver",function(p)
    if p.UFEDriver and IsValid(p.UFEDriver.actor) then AddOriginToPVS(p.UFEDriver.actor:GetPos()) end
end)
hook.Add("StartCommand","ufe_driver",function(p,cmd)
    local d=p.UFEDriver
    if not d then return end
    local e=d.actor
    local stop=not IsValid(e) or e.UFEDead or e.UFEViewing or not p:Alive() or p:InVehicle()
        or d.weapon and (not IsValid(d.weapon) or p:GetActiveWeapon()~=d.weapon)
        or cmd:KeyDown(IN_RELOAD)
    local now=CurTime()
    if not stop and e.UFEState=="intro" then
        d.buttons=cmd:GetButtons()
    elseif not stop and now>=d.ready then
        local pressed=bit.band(cmd:GetButtons(),bit.bnot(d.buttons))
        d.buttons=cmd:GetButtons()
        local view=cmd:GetViewAngles()
        d.yaw,d.pitch=view.y,view.p
        if not e.UFEUnit and bit.band(pressed,IN_WALK)~=0 then
            d.free=not d.free
            d.scan=0
            p:SetNWBool("ufe_free",d.free)
        end
        local cycle=bit.band(pressed,IN_DUCK)~=0
        -- A tap during hit stop must survive until the first legal link frame.
        local key=bit.band(pressed,IN_ATTACK2)~=0 and IN_ATTACK2 or bit.band(pressed,IN_USE)~=0 and IN_USE
            or bit.band(pressed,IN_ATTACK)~=0 and IN_ATTACK
        if e.UFEDef then
            -- Keep all four buttons bound to the visible page until the pick resolves.
            if not d.picking and now>=(d.nextStyle or 0) then
                d.style=fight.mode(p:GetInfoNum("ufe_fight_style",0),e.UFEDef.g)
                d.nextStyle=now+.25
            end
            if bit.band(pressed,IN_ZOOM)~=0 then d.jump=now+.18 end
            d.gather=d.style==2 and fight.gather(d.buttons) and #e.UFEData.finishers>0
            if d.gather then
                if d.chargeData~=e.UFEData then
                    d.chargeData,d.chargePage=e.UFEData,0
                    d.chargeSlots,d.chargePages=fight.chargeSlots(e.UFEData,e.UFEDef.gauge)
                end
                if cycle and d.chargePages>1 then
                    d.chargePage=(d.chargePage+1)%d.chargePages
                    cycle=false
                end
            else
                d.chargeData,d.chargeSlots,d.chargePage,d.chargePages=nil,nil,nil,nil
            end
            if not d.picking and not d.gather and bit.band(pressed,IN_ATTACK+IN_USE)==IN_ATTACK+IN_USE then
                key=IN_ATTACK+IN_USE
            end
        if key and d.gather then
                d.tier=3*d.chargePage+(key==IN_ATTACK and 1 or key==IN_USE and 2 or 3)
                key=IN_ATTACK2
            elseif key then
                d.tier=d.style==3 and key==IN_ATTACK2 and fight.tier(d.buttons,d.side) or nil
            end
            if key==IN_ATTACK2 and d.style==3 and d.tier then
                d.showTier,d.showEnd=d.tier,now+.86
            end
            if e.UFEState=="prepare" and e.UFEChance and e.UFEChance.slots then
                local pick=key==IN_ATTACK and 1 or key==IN_USE and 2 or key==IN_ATTACK2 and 3
                    or bit.band(pressed,IN_JUMP)~=0 and 4
                local w=e.UFEChance
                if w.names and #w.names>4 and w.pick==0 and now<w.after and bit.band(pressed,IN_DUCK)~=0 then
                    w.page=(w.page+1)%math.ceil(#w.names/4)
                    local page,mark=fight.page(w.names,w.page)
                    p:SetNWString("ufe_page",mark)
                    p:SetNWString("ufe_finish",page)
                end
                local index=pick and pick+4*(w.page or 0)
                if index and w.slots[index] and w.pick==0 and now<w.after then
                    w.pick=index
                    e.UFEChance.after=math.min(e.UFEChance.after,now+.12)
                    p:SetNWInt("ufe_pick",pick)
                    p:SetNWFloat("ufe_deadline",e.UFEChance.after)
                end
                key=nil
            end
            local boost=math.floor((e.UFEWindPower or 0)*40)
            if d.boost~=boost then p:SetNWInt("ufe_boost",boost) d.boost=boost end
        end
        if cycle and not d.free and not d.picking then d.cycle,d.scan=true,0 end
        if key then
            d.key,d.expires=key,now+.22
            if key==IN_ATTACK2 and e.UFEChance then d.expires=math.max(d.expires,e.UFEChance.after+.09) end
        end
        local foe=e.UFETarget
        local stun=IsValid(foe) and foe.UFEStun
        local cue=e.UFEManualGuard and d.style==2 and (d.riposte or 0)>now and 7 or e.UFEState=="guard" and 1
            or stun and stun.source==e and stun.ends>now and e.UFEState~="prepare" and now>=e.UFENextSpecial and 3
            or e.UFEState=="attack" and not e.UFEBlocked and e.UFEChainHit and e.UFECombo<3 and e.UFEData.chains[e.UFEIndex] and 2
            or e.UFEState=="attack" and (e.UFECharged and 4 or 5)
            or d.teamReady and d.rival==foe and IsValid(foe) and 6 or 0
        if cue~=d.cue then p:SetNWInt("ufe_cue",cue) d.cue=cue end
    end
    cmd:ClearButtons() cmd:ClearMovement()
    if stop then release(p) end
end)
hook.Add("PlayerDeath","ufe_driver",release)
hook.Add("PlayerSilentDeath","ufe_driver",release)
hook.Add("PlayerDisconnected","ufe_driver",release)
end
