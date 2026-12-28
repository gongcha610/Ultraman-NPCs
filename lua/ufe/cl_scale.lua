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
    if IsValid(ent) and (ent.IsUFE or ent.UFEUnit) and not ent:IsDormant() then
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
    if menu.units[p.key] then p.model:DrawModel() return end
    local used,aura=colors.bind(p.model,p.key,p.dye)
    local r,g,b=render.GetColorModulation()
    local q=colors.exposure(p.model,roster[p.key],vector_origin)
    render.SetColorModulation(r*q,g*q,b*q)
    local s=p.model:GetModelScale()
    local relight=s<1 or aura and aura>0
    if relight then colors.scaledLight(p.model,p.model:GetPos()+Vector(0,0,roster[p.key].h*s*.5),aura) end
    p.model:DrawModel()
    if relight then render.SuppressEngineLighting(false) end
    render.SetColorModulation(r,g,b)
    colors.clear(used)
    colors.groundShade(p.model)
end)
-- Fit the posed body to the square. Each box follows its own bone, so
-- lunges and jumps stay in shot without moving the NPC or its hitboxes.
local function framing(m,aim)
    local right,up,eye=aim:Right(),aim:Up(),-aim:Forward()
    local slope=math.tan(math.rad(18.5))*.9
    local r,l,t,b,zmin,zmax=-math.huge,-math.huge,-math.huge,-math.huge,math.huge,-math.huge
    for i=0,m:GetHitBoxCount(0)-1 do
        local mat=m:GetBoneMatrix(m:GetHitBoxBone(i,0))
        if mat then
            local low,high=m:GetHitBoxBounds(i,0)
            for j=0,7 do
                local v=mat*Vector(bit.band(j,1)==0 and low.x or high.x,
                    bit.band(j,2)==0 and low.y or high.y,bit.band(j,4)==0 and low.z or high.z)
                local x,y,z=right:Dot(v)/slope,up:Dot(v)/slope,eye:Dot(v)
                r,l=math.max(r,z+x),math.max(l,z-x)
                t,b=math.max(t,z+y),math.max(b,z-y)
                zmin,zmax=math.min(zmin,z),math.max(zmax,z)
            end
        end
    end
    if zmin>zmax then return m:OBBCenter(),m:BoundingRadius()*3 end
    local depth=(zmin+zmax)*.5
    return (right*(r-l)+up*(t-b))*slope*.5+eye*depth,math.max(r+l,t+b)*.5-depth
end

local gradient=Material("vgui/gradient-u")
local function portrait(p)
    local a,m=p.photo,p.model
    local clip=a.clip
    local seq=m:LookupSequence(clip.seq or string.format("a%03d",clip.id))
    if seq<0 then
        p.visible=false
        if p.capture then p.capture() p.capture=nil end
        return
    end
    local pose=poses[p.key] or {}
    m:SetPos(vector_origin)
    m:SetAngles(angle_zero)
    if m:GetSequence()~=seq then m:ResetSequence(seq) end
    m:SetPlaybackRate(0)
    m:SetCycle(math.min(.99999,(a.frame-1)/math.max(1,clip.frames-1)))
    for _,e in ipairs(clip.hands) do m:SetBodygroup(e[2],0) end
    for i=3,#pose,2 do m:SetBodygroup(pose[i],pose[i+1]) end
    for _,e in ipairs(clip.hands) do
        if e[1]<a.frame then m:SetBodygroup(e[2],e[3]) end
    end
    m:InvalidateBoneCache()
    m:SetupBones()
    local aim=Angle(a.pitch,a.yaw+180,0)
    local focus,distance=framing(m,aim)
    focus=focus+(aim:Right()*a.x+aim:Up()*a.y)*(distance/1.85)
    local pos=focus-aim:Forward()*distance*a.zoom
    render.PushRenderTarget(rt)
    render.Clear(9,14,39,255,true,true)
    cam.Start2D()
    surface.SetDrawColor(38,74,116,255)
    surface.SetMaterial(gradient)
    surface.DrawTexturedRect(0,0,512,512)
    cam.End2D()
    cam.Start3D(pos,aim,37,0,0,512,512,1,math.max(12000,distance*7))
    local used,aura=colors.bind(m,p.key,p.dye)
    render.SuppressEngineLighting(true)
    local ambient=.54+(aura or 0)*.0046
    render.ResetModelLighting(ambient,ambient,ambient+.06)
    render.SetModelLighting(4,1.12,1.08,1.05)
    render.SetModelLighting(0,1,.96,.91)
    m:DrawModel()
    render.SuppressEngineLighting(false)
    colors.clear(used)
    cam.End3D()
    local done=p.capture
    local jpg=done and render.Capture({format="jpg",quality=95,x=0,y=0,w=512,h=512,alpha=false})
    render.PopRenderTarget()
    p.visible,p.capture=true,nil
    -- The single-player editor pauses CurTime, so game timers cannot deliver the photo.
    if done then done(jpg) end
end
local function show(p)
    local def=roster[p.key] or menu.units[p.key]
    if not def then return end
    -- A frozen client model blends from its previous sequence indefinitely
    -- when the sandbox is paused. Start each new pose on a clean model.
    local clip=p.photo and p.photo.clip
    if not IsValid(p.model) or p.model:GetModel()~=def.model or clip~=p.lastClip then
        p.lastClip=clip
        removeModel(p)
        p.model=ClientsideModel(def.model,RENDERGROUP_OPAQUE)
        if not IsValid(p.model) then return end
        p.model.UFEId,p.model.UFEPreview=p.key,true
        p.model:SetNoDraw(true)
        p.model:DrawShadow(false)
        local pose=poses[p.key] or {}
        for i=3,#pose,2 do p.model:SetBodygroup(pose[i],pose[i+1]) end
        local id=clip and clip.id or pose[1]
        local idx=p.model:LookupSequence(clip and clip.seq or id and string.format("a%03d",id) or "idle")
        p.model:ResetSequence(math.max(0,idx))
        p.model:SetPlaybackRate(0)
        p.model:SetCycle(0)
    end
    if not rt then
        rt=GetRenderTargetEx("ufe_scale_map",512,512,RT_SIZE_NO_CHANGE,MATERIAL_RT_DEPTH_SEPARATE,
            bit.bor(4,8,256,512),0,IMAGE_FORMAT_RGBA8888)
        picture=CreateMaterial("ufe_scale_picture","UnlitGeneric",{["$basetexture"]=rt:GetName(),["$ignorez"]="1"})
    end
    if p.photo then portrait(p) return end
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
        if not menu.units[key] then
            local _,_,cycle=colors.prepare(key,dye)
            if cycle and not self.update then self.update=1 end
        end
        if self.key==key and self.target==ent and self.scale==percent/100 and self.dye==dye then return end
        if self.key~=key or self.target~=ent then place(self,ent) self.visible=false end
        self.key,self.scale,self.dye,self.target=key,percent/100,dye,ent
        self.height=(poses[key] and poses[key][2] or menu.units[key].h)*self.scale
        self.update=3
        current=self
    end
    function p:studio(a)
        if self.photo==a then return end
        removeModel(self)
        self.photo,self.notice,self.capture,self.visible=a,nil,nil,false
        self:SetCursor(a and "sizeall" or "sizewe")
        self.update=2
    end
    function p:shot(fn)
        self.capture=fn
        self.update=2
    end
    function p:OnMousePressed(key)
        self.drag,self.dragY=self:CursorPos()
        self.pan=key==MOUSE_RIGHT
        if not self.photo then self.fixed=nil end
        self:MouseCapture(true)
    end
    function p:OnMouseReleased()
        self.drag=nil
        self:MouseCapture(false)
    end
    function p:OnCursorMoved(u,v)
        if not self.drag then return end
        local a=self.photo
        local dx,dy=(u-self.drag)/w,(v-self.dragY)/w
        self.drag,self.dragY=u,v
        if not a then self.yaw=self.yaw+180*dx
        elseif self.pan then
            a.x=math.Clamp(a.x-dx*a.zoom*1.25,-3,3)
            a.y=math.Clamp(a.y+dy*a.zoom*1.25,-3,3)
        else
            a.yaw=(a.yaw+dx*180)%360
            a.pitch=math.Clamp(a.pitch+dy*130,-85,85)
        end
        self.update=2
    end
    function p:OnMouseWheeled(delta)
        local a=self.photo or self
        a.zoom=math.Clamp(a.zoom*.86^delta,self.photo and .18 or .32,4.5)
        if not self.photo then self.fixed=nil end
        self.update=2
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
