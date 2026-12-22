return function(roster,menu,colors)
-- One local, non-solid stand-in. Never resize, teleport or spawn a real bot
-- while the player is experimenting with a number in the editor.
local current,rt,picture
local poses=include("ufe/preview.lua")
local function ground(point)
    local tr=util.TraceLine({start=point+Vector(0,0,12),endpos=point-Vector(0,0,32000),mask=MASK_SOLID_BRUSHONLY})
    return tr.Hit and not tr.HitSky and not tr.StartSolid and tr.HitPos
end
local function place(p,ent)
    local ply=LocalPlayer()
    if IsValid(ent) and ent.IsUFE and not ent:IsDormant() then
        p.base=ground(ent:GetPos()) or ent:GetPos()
    else
        local trace=ply:GetEyeTrace()
        local pos=trace.HitPos+trace.HitNormal*2
        if trace.HitSky or not trace.Hit or pos:Distance(ply:EyePos())>2400 or math.abs(trace.HitNormal.z)<.45 then
            pos=ply:EyePos()+Angle(0,ply:EyeAngles().y,0):Forward()*320
        end
        p.base=ground(pos) or ground(ply:GetPos()) or ply:GetPos()
    end
    p.yaw=(ply:EyePos()-p.base):Angle().y
    p.face=p.yaw+18
    p.zoom=1
    p.fixed=nil
end

local function angleFor(p,def)
    local h=p.height
    local focus=p.base+Vector(0,0,h*.51)
    local desired=math.max(h*1.73,def.r*p.scale*3.35)*p.zoom
    local best,span
    for _,delta in ipairs({0,45,-45,90,-90,135,-135,180}) do
        local pos=focus+Angle(-9,p.yaw+delta,0):Forward()*desired
        local tr=util.TraceHull({start=focus,endpos=pos,mins=Vector(-4,-4,-4),maxs=Vector(4,4,4),mask=MASK_SOLID_BRUSHONLY})
        local distance=tr.StartSolid and 0 or tr.Fraction
        if not span or distance>span then
            best=tr.HitPos
            span=distance
        end
        if distance>.97 then break end
    end
    if span<.1 then best=LocalPlayer():EyePos() end
    return best,(focus-best):Angle(),span<.7
end
local function removeModel(p)
    if IsValid(p.model) then p.model:Remove() end
end
hook.Add("PostDrawOpaqueRenderables","UFE_ScaleModel",function(depth,sky)
    local p=current
    if not colors.inPreview or depth or sky or not IsValid(p) or not IsValid(p.model) then return end
    local used=colors.bind(p.model,p.key,p.dye)
    local r,g,b=render.GetColorModulation()
    local q=colors.exposure(p.model,roster[p.key],vector_origin)
    render.SetColorModulation(r*q,g*q,b*q)
    local s=p.model:GetModelScale()
    if s<1 then colors.scaledLight(p.model,p.model:GetPos()+Vector(0,0,roster[p.key].h*s*.5)) end
    p.model:DrawModel()
    if s<1 then render.SuppressEngineLighting(false) end
    render.SetColorModulation(r,g,b)
    colors.clear(used)
    colors.groundShade(p.model)
end)
local function show(p)
    local def=roster[p.key]
    if not def then return end
    if not IsValid(p.model) or p.model:GetModel()~=def.model then
        removeModel(p)
        p.model=ClientsideModel(def.model,RENDERGROUP_OPAQUE)
        if not IsValid(p.model) then return end
        p.model.UFEId,p.model.UFEPreview=p.key,true
        p.model:SetNoDraw(true)
        p.model:DrawShadow(false)
        local pose=poses[p.key]
        for i=3,#pose,2 do p.model:SetBodygroup(pose[i],pose[i+1]) end
        local idx=p.model:LookupSequence(string.format("a%03d",pose[1]))
        p.model:ResetSequence(math.max(0,idx))
        p.model:SetPlaybackRate(0)
        p.model:SetCycle(0)
    end
    if not rt then
        rt=GetRenderTargetEx("ufe_scale_map",512,512,RT_SIZE_NO_CHANGE,MATERIAL_RT_DEPTH_SEPARATE,
            bit.bor(4,8,256,512),0,IMAGE_FORMAT_RGBA8888)
        picture=CreateMaterial("ufe_scale_picture","UnlitGeneric",{["$basetexture"]=rt:GetName(),["$ignorez"]="1"})
    end
    local pos,aim,tight=angleFor(p,def)
    if p.fixed then pos,aim=p.fixed[1],p.fixed[2] end
    p.last={pos,aim}
    local head=util.TraceLine({start=p.base+Vector(0,0,3),endpos=p.base+Vector(0,0,p.height),mask=MASK_SOLID_BRUSHONLY})
    p.notice=head.Hit and "上方空间不足" or tight and "镜头空间有限" or nil
    p.model:SetPos(p.base)
    p.model.UFELightAt,p.model.UFEExposure=nil,nil
    p.model:SetAngles(Angle(0,p.face,0))
    p.model:SetModelScale(p.scale,0)
    p.model:InvalidateBoneCache()
    p.model:SetupBones()
    colors.inPreview=true
    render.PushRenderTarget(rt)
    render.Clear(4,8,24,255,true,true)
    render.RenderView({origin=pos,angles=aim,x=0,y=0,w=512,h=512,fov=60,aspectratio=1,
        drawhud=false,drawviewmodel=false,drawmonitors=false,dopostprocess=false,znear=2,zfar=57000})
    render.PopRenderTarget()
    colors.inPreview=false
    p.visible=true
end
hook.Add("RenderScene","UFE_ScaleView",function()
    local p=current
    if colors.inPreview or not IsValid(p) or not p:IsVisible() or not p.key then return end
    if p.update and SysTime()>=(p.nextPaint or 0) then
        p.update=p.update-1
        if p.update<=0 then p.update=nil end
        p.nextPaint=SysTime()+.032
        show(p)
    end
end)

function menu.mapPanel(parent,x,y,w)
    local p=vgui.Create("DPanel",parent)
    p:SetPos(x,y) p:SetSize(w,w) p:SetCursor("sizewe")
    p:SetName("场景预览")
    function p:set(key,percent,look,ent)
        local dye=look or ""
        colors.prepare(key,dye)
        if self.key==key and self.target==ent and self.scale==percent/100 and self.dye==dye then return end
        if self.key~=key or self.target~=ent then place(self,ent) self.visible=false end
        self.key,self.scale,self.dye,self.target=key,percent/100,dye,ent
        self.height=poses[key][2]*self.scale
        self.update=3
        current=self
    end
    function p:OnMousePressed()
        self.drag,self.fixed=self:CursorPos(),nil
        self:MouseCapture(true)
    end
    function p:OnMouseReleased()
        self.drag=nil
        self:MouseCapture(false)
    end
    function p:OnCursorMoved(u)
        if not self.drag then return end
        self.yaw,self.drag=self.yaw+(u-self.drag)*180/w,u
        self.update=2
    end
    function p:OnMouseWheeled(delta)
        self.zoom=math.Clamp(self.zoom*.86^delta,.32,4.5)
        self.fixed=nil self.update=2
        return true
    end
    function p:lock()
        self.fixed=not self.fixed and self.last or nil
        self.update=2
    end
    function p:OnRemove()
        removeModel(self)
        if current==self then current=nil end
    end
    function p:Paint(pw,ph)
        if self.visible then
            surface.SetDrawColor(color_white)
            surface.SetMaterial(picture)
            surface.DrawTexturedRect(0,0,pw,ph)
        end
        if self.notice then
            draw.SimpleTextOutlined(menu.lang.text(self.notice),"DermaDefaultBold",pw/2,ph-14,Color(255,210,78),1,1,1,color_black)
        end
        menu.trim(0,0,pw,ph,true)
    end
    return p
end
end
