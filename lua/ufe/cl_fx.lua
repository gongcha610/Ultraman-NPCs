return function(ENT, roster, colors)
local plantFeet=include("ufe/cl_feet.lua")
local scuffs=include("ufe/cl_soil.lua")
local rayClock=include("ufe/ray_clock.lua")
local helpers=include("ufe/helpers.lua")
local support=include("ufe/support.lua")
local models=include("ufe/fxmodels.lua")
models.fe0_nackle=true
helpers.fe3_kj[403]={403,false,true,{{"fe3_kj_bunri",408}}}
helpers.fe0_bk={
    [152]={152,false,false,{{"fe0_nackle",152,127/828}}},
    [153]={153,false,false,{{"fe0_nackle",153}}}
}
local timers=include("ufe/timers.lua")
local paths=include("ufe/paths.lua")
local traces, mats, events, powers={},{},{},{}
local originalPal={bal=true,cos=true,csev=true,gaia=true,gero=true,man=true,mefi=true,sev=true,taro=true,waro=true,cwaro=true}
local projectile={
    ace="ace", agul="agul", agul2="agul", ak="ak", bal="bal", bem="bem", cos="cos",
    dyna="dyna", eity="eity", evil="evil", gaia="gaia", gaia2="gaia", ganq="ganq", idyna="idyna",
    jack="jack", jus="jus", leo="reo", man="man", sev="sev", taro="taro", tiga="tiga",
    cman="evil", csev="sev", ctaro="taro", dsev="sev", robo="ace", zof="man", astra="reo"
}
local signature={
    man={135,208,255}, sev={100,255,163}, jack={148,216,255}, ace={114,212,255}, taro={84,188,255},
    leo={255,120,46},agul={66,143,255}, cos={239,193,93}, gaia={255,79,58}, tiga={163,171,255},
    dyna={73,183,255}, evil={191,76,255}, csev={255,44,110}, ctaro={255,87,61}, cman={205,82,255},
    bal={253,64,149}, zet={255,152,66}, ganq={217,83,255}, agul2={63,174,255}, gaia2={246,95,68},
    ele={253,224,110}, rele={245,191,83}, kj={254,208,114}, ncd={211,51,79}, ncd2={112,132,255},
    gomo={255,156,86}, rgomo={223,68,40}, rrk={255,81,31}, rk={255,182,112}, mag={245,109,58}
}
local function getmat(n)
    if not mats[n] then mats[n]=Material("ufe/fx/"..n) end
    return mats[n]
end
local function sprite(n,pos,w,h,color)
    render.SetMaterial(getmat(n))
    render.DrawSprite(pos,w,h,color)
end
local function beam(n,a,b,w,c)
    render.SetMaterial(getmat(n))
    render.DrawBeam(a,b,w,0,1,c)
end
local function light(origin,color,size,key,strength)
    local l=DynamicLight(key)
    if not l then return end
    l.pos=origin
    l.r=color.r l.g=color.g l.b=color.b
    l.brightness=strength or 1.75
    l.Decay=math.max(size*6,50)
    l.Size=size
    l.DieTime=CurTime()+.09
    return l
end
local function baseName(def)
    return string.match(def.n,"^[^_]+")
end
local function colorOf(def,alpha)
    local rgb=signature[baseName(def)] or (def.hero and {117,205,255} or {253,126,77})
    return Color(rgb[1],rgb[2],rgb[3],alpha or 255)
end
local function modelOf(key)
    if not models[key] then return end
    local m=ClientsideModel("models/ufe/subfx/"..key..".mdl",RENDERGROUP_TRANSLUCENT)
    if not IsValid(m) then return end
    m:SetNoDraw(true)
    return m
end
local function showModel(m,pos,ang,scale,alpha,material)
    if not IsValid(m) then return end
    if material and m.MaterialKey~=material then m:SetMaterial(material) m.MaterialKey=material end
    m:SetPos(pos)
    m:SetAngles(ang)
    m:SetModelScale(scale,0)
    m:SetupBones()
    render.SetBlend(alpha)
    m:DrawModel()
    render.SetBlend(1)
end
local function barrierModel(def)
    local name=baseName(def).."_baria"
    local key=def.g.."_"..name
    if not models[key] then key="fe3_"..name end
    local shape=models[key]
    if not istable(shape) then return end
    local m=modelOf(key)
    if IsValid(m) then
        m.UFECenter=Vector(shape[1],shape[2],shape[3])
        m.UFEHeightScale=shape[4]
        return m
    end
end
local function barrierPoint(e,d,s)
    return e:GetPos()+(e:GetForward()*math.max(d.r+21,d.h*.36)+Vector(0,0,d.h*.57))*s
end
local function drawBarrier(m,at,angle,scale,alpha)
    if not IsValid(m) then return end
    scale=scale*m.UFEHeightScale
    local offset=m.UFECenter*scale
    offset:Rotate(angle)
    showModel(m,at-offset,angle,scale,alpha)
end
local function remove(v)
    if v.parts then for _,p in ipairs(v.parts) do remove(p) end end
    if IsValid(v.model)then v.model:Remove() end
    if IsValid(v.ring)then v.ring:Remove() end
    if IsValid(v.shield)then v.shield:Remove() end
end
local function character(e)
    return IsValid(e) and roster[e.UFEId]
end
local function joint(e,raw,fallback,offset)
    local idx=e:LookupBone(type(raw)=="number" and string.format("track_%03d",raw) or raw)
    -- The compiler folds fixed DX effect bones into their parents. The
    -- named attachment still carries the full animated muzzle transform.
    if type(raw)=="number" and raw>=100 then
        local d=character(e)
        if d and d.g=="dx" then
            local id=e:LookupAttachment("muzzle"..(raw-100))
            local tip=id and id>0 and e:GetAttachment(id)
            if tip then return tip.Pos end
        end
    end
    if not idx then return fallback end
    local m=e:GetBoneMatrix(idx)
    return m and (offset and m*offset or m:GetTranslation()) or fallback
end
local flightWake,flightWash=include("ufe/cl_flight.lua")(getmat,beam,sprite,light,joint)
local function actorCenter(e,d)
    return e:GetPos()+Vector(0,0,d.h*.59*e:GetModelScale())+e:GetUFEDisplacement()
end
local function channel(ent,id)
    for k,mat in ipairs(ent:GetMaterials()) do
        if string.EndsWith(mat,id) then return k-1 end
    end
    return -1
end

local function clearParts(e)
    for _,m in pairs(e.UFEParts or {}) do if IsValid(m) then m:Remove() end end
    e.UFEParts=nil
end

-- Source sequences contain rigid transforms. Restore the scale curves on
-- the skinned vertices, keeping any translations already baked into SMD.
local scaleCache={}
local function readScale(keys,frame)
    local lo,hi=0,#keys/4-1
    while lo<hi do
        local mid=math.ceil((lo+hi)/2)
        if keys[mid*4+1]<=frame then lo=mid else hi=mid-1 end
    end
    local i=lo*4+1
    local v=Vector(keys[i+1],keys[i+2],keys[i+3])
    if not keys[i+4] or frame<=keys[i] then return v end
    return LerpVector((frame-keys[i])/(keys[i+4]-keys[i]),v,Vector(keys[i+5],keys[i+6],keys[i+7]))
end
local function restoreScale(e,count)
    local data=scaleCache[e.UFEId]
    local clip=data.clips[e:GetUFEMotion()]
    if not clip then return end
    local frame=math.Clamp(e:GetCycle(),0,1)*clip[1]
    local transforms={}
    for j=0,count-1 do
        local parent=transforms[e:GetBoneParent(j)]
        local key=clip[3][e:GetBoneName(j)]
        if parent or key then
            local m=e:GetBoneMatrix(j)
            if m then
                local result=parent and parent*m or m
                if key then
                    local inv=m:GetInverse()
                    result:Scale(readScale(data.keys[key],frame))
                    transforms[j]=result*inv
                else
                    transforms[j]=parent
                end
                if clip[2] and parent then result:SetTranslation(m:GetTranslation()) end
                e:SetBoneMatrix(j,result)
            end
        end
    end
end
local function changeForm(self,id)
    if self.UFEParts then clearParts(self) end
    self.UFEId=id
    self.PrintName=language.GetPhrase("npc_ufe_"..id)
    if self.UFEChannel and self.UFEChannel>=0 then self:SetSubMaterial(self.UFEChannel,nil) end
    self.UFEChannel,self.UFEColor=nil,nil
    if self.UFEGlitterSlot then
        self:SetSubMaterial(self.UFEGlitterSlot,nil)
        self.UFEGlitterSlot=nil
    end
    if scaleCache[id]==nil then
        local path="ufe/scales/"..id..".lua"
        scaleCache[id]=file.Exists(path,"LUA") and include(path) or false
    end
end
local poseShadow=include("ufe/cl_shadow.lua")
-- Source's low-detail blob ignores model scale. The local pose shadow
-- replaces it after a form/size change as well as at first spawn.
function ENT:Think()
    if not self:IsEffectActive(EF_NOSHADOW) then self:DrawShadow(false) end
end

-- During the orbit the two actors' network origins interpolate independently.
-- Keep the ankle on Dyna's palms in the rendered pose, easing out on release.
local function swingGrip(e,count)
    local lead=e.UFESwinger
    if not IsValid(lead) or lead:GetUFEMotion()~=459 then return end
    local v=powers[lead]
    if not v or v.target~=e or v.fx~="swing" then return end
    local time=lead:GetCycle()*551
    local t=math.min(1,(time-59)/26,(466-time)/20)
    if t<=0 then return end
    local l,r,foot=joint(lead,18),joint(lead,22),joint(e,5)
    if not l or not r or not foot then return end
    local delta=(l+r)*.5-foot
    if delta:LengthSqr()>(280*e:GetModelScale())^2 then return end
    delta=delta*(t*t*(3-2*t))
    for j=0,count-1 do
        local m=e:GetBoneMatrix(j)
        if m then
            m:SetTranslation(m:GetTranslation()+delta)
            e:SetBoneMatrix(j,m)
        end
    end
end

-- The DX model carries both blades as moving joints. The original track
-- only knows the arena distance, so guide the free part to the actual hit.
local function twinBlades(e,v)
    if not v.aim or e:GetUFEActionSerial()%65536~=v.serial then return end
    local age=e:GetCycle()*v.length-v.fire
    if age<=0 then return end
    local back=age>v.travel
    local t=back and (age-v.travel)/math.max(.01,v.length-v.fire-v.travel) or age/v.travel
    t=math.Clamp(t,0,1)
    local s=e:GetModelScale()
    local arc=math.sin(t*math.pi)*(back and 66 or 26)*s
    for i=0,1 do
        local id=e:LookupBone(i==0 and "track_109" or "track_113")
        local m=id and e:GetBoneMatrix(id)
        if m then
            local pos=LerpVector(back and 1-t or t,m:GetTranslation(),v.aim)
            local a=m:GetAngles()
            a:RotateAroundAxis(e:GetUp(),(i*2-1)*720*t)
            m:SetAngles(a)
            m:SetTranslation(pos+(e:GetRight()*(i*2-1)+e:GetUp()*.4)*arc)
            e:SetBoneMatrix(id,m)
        end
    end
end

function ENT:Initialize()
    self:UFEPlayerContact()
    self.UFEFirstPose=CurTime()+.09
    local id=self:GetUFEForm()
    changeForm(self,id~="" and id or self.UFEId)
    self:Think()
    self:NetworkVarNotify("UFEForm",function(e,_,old,new)
        if new~="" and new~=e.UFEId then changeForm(e,new) end
    end)
    self:AddCallback("BuildBonePositions",function(e,count)
        if scaleCache[e.UFEId] then restoreScale(e,count) end
        plantFeet(e,count)
        local v=powers[e]
        if v and v.fx=="twin_slugger" then twinBlades(e,v) end
        if e.UFESwinger and e:GetUFEMotion()==917 then swingGrip(e,count) end
    end)
end

function ENT:OnRemove()
    if self.UFEParts then clearParts(self) end
end

local function showParts(e,shift)
    local id=e:GetUFEMotion()
    local spec=helpers[e.UFEId][id]
    if e.UFEPartAction~=id then
        clearParts(e)
        e.UFEPartAction=id
    end
    if not spec then return end
    local cycle=e:GetCycle()
    if e.UFEId=="fe3_kj" and id==403 then
        -- The main rig holds the assembly pose between the two moving clips.
        -- Draw the opening of the split rig, then close it before the arms lift.
        local phase=(cycle*85-25)/36
        if phase<=0 or phase>=1 then
            if e.UFEParts then clearParts(e) end
            return
        end
        cycle=math.sin(phase*math.pi)*52/154
    end
    e.UFEParts=e.UFEParts or {}
    local origin=e:GetPos()+shift+e:GetUFEAnchor()
    if e.UFEId=="fer_rgomo" and id==5 then
        local v=powers[e]
        if v and IsValid(v.target) then
            if not v.spike or e:GetCycle()<.228 or v.target.GetUFEMotion and v.target:GetUFEMotion()==926 then
                v.spike=v.target:GetPos()
            end
            origin=v.spike
        end
    end
    for i,part in ipairs(spec[4])do
        local start=part[3] or 0
        if cycle<start then continue end
        local m=e.UFEParts[i]
        if not IsValid(m)then
            m=modelOf(part[1])
            if not IsValid(m)then
                if spec[3] then return end
                continue
            end
            m:ResetSequence(m:LookupSequence(string.format("a%03d",part[2])))
            m:SetPlaybackRate(0)
            e.UFEParts[i]=m
        end
        if m:GetModelScale()~=e:GetModelScale() then m:SetModelScale(e:GetModelScale(),0) end
        m:SetPos(origin)
        m:SetAngles(e:GetAngles())
        m:SetCycle((cycle-start)/(1-start))
        m:InvalidateBoneCache()
        m:SetupBones()
        if part[1]=="fer_rgomo_shippo" and part[2]==4 then
            -- Client animation blending also moves the socket on entry.
            local root,base=joint(m,92),joint(e,92)
            if root and base and root:DistToSqr(base)>.04 then
                m:SetPos(origin+base-root)
                m:InvalidateBoneCache()
                m:SetupBones()
            end
        end
        m:DrawModel()
    end
    return spec[3]
end

-- Sample the level around the torso. Leave the native lights, specular
-- response and surface colour intact, including flashes from a nearby hit.
local visibleActors={}
local radiant={}
hook.Add("PreDrawHalos","UFE_SelfLight",function()
    if colors.inPreview or not next(radiant) then return end
    -- Batch the visible silhouettes. Do not reveal actors behind walls.
    local levels={}
    for e,power in pairs(radiant) do
        radiant[e]=nil
        if IsValid(e) and e:Health()>0 and e:GetUFEDisplacement():IsZero() then
            local i=math.ceil(power*.03)
            levels[i]=levels[i] or {}
            table.insert(levels[i],e)
        end
    end
    for i,group in pairs(levels) do
        local blur=(3+2*i)*ScrH()/720
        halo.Add(group,Color(255,185,70,i*68),blur,blur,1,true,false)
    end
end)
local up=Vector(0,0,1)
local function exposure(e,def,shift)
    local now=CurTime()
    if now>=(e.UFELightAt or 0) then
        local h=def.h*e:GetModelScale()
        local p=e:GetPos()+shift
        local a=render.ComputeLighting(p+up*(h*.66),up)
        local b=render.ComputeLighting(p+up*(h*.36),-up)
        local v=(a+b)*.5
        local luminance=.21*v.x+.72*v.y+.07*v.z
        local q=math.Clamp((.4/math.max(.016,luminance))^.24,.75,2.2)
        e.UFEExposure=Lerp(.37,e.UFEExposure or q,q)
        e.UFELightAt=now+.13
    end
    return e.UFEExposure
end
colors.exposure=exposure

-- The model in the preview and the custom ragdoll skin only exist here.
-- Sample directional light at their real height in the world.
local sides={Vector(1,0,0),Vector(-1,0,0),Vector(0,1,0),Vector(0,-1,0),up,-up}
function colors.scaledLight(model,point,aura)
    local now=CurTime()
    if now>=(model.UFERefreshLight or 0) then
        model.UFERefreshLight=now+.12
        model.UFELightCube={}
        for i,dir in ipairs(sides) do model.UFELightCube[i]=render.ComputeLighting(point,dir) end
    end
    render.SuppressEngineLighting(true)
    local power=(aura or 0)*.01
    for i,c in ipairs(model.UFELightCube) do
        render.SetModelLighting(i-1,c.x+1.35*power,c.y+.82*power,c.z+.28*power)
    end
end

local function contactShade(e,point,size,scale,alpha,angle)
    local tr=util.TraceLine({start=point+up*14*scale,endpos=point-up*68*scale,mask=colors.inPreview and MASK_SOLID_BRUSHONLY or MASK_SOLID,filter=e})
    if not tr.Hit or tr.StartSolid or tr.HitNormal.z<.57 then return end
    local height=math.max(0,(point.z-tr.HitPos.z)/scale-16)
    local fade=math.max(0,1-height/52)
    local w=(size+height*.56)*scale
    render.DrawQuadEasy(tr.HitPos+tr.HitNormal*math.Clamp(.43*scale,.19,2.8),tr.HitNormal,
        w,w*.85,Color(8,10,13,alpha*fade*fade),angle)
end

local function groundShade(e)
    local d=character(e)
    if not d or e:WaterLevel()>0 then return end
    local s=e:GetModelScale()
    if EyePos():DistToSqr(e:GetPos())>(3600*s)^2 then return end
    local a,b=joint(e,5),joint(e,8)
    local yaw=e:GetAngles().y
    render.SetMaterial(getmat("contact"))
    if e:GetNWBool("UFECorpse") then
        for _,id in ipairs({0,10,14,5,8}) do
            local point=joint(e,id)
            if point then contactShade(e,point,d.r*(id==10 and 3.9 or 2.6),s,144,yaw) end
        end
        return
    end
    poseShadow(e,d,s,joint(e,0))
    render.SetMaterial(getmat("contact"))
    if a and b then
        local toe=e:GetForward()*6*s
        contactShade(e,a+toe,d.r*1.34,s,138,yaw)
        contactShade(e,b+toe,d.r*1.34,s,138,yaw)
    end
end
colors.groundShade=groundShade

-- These opaque frames change the eye / abdomen on a small section of the
-- original skin. Each actor selects a frame independently, including in replay.
local movingSkin={
    fe3_ganq={[410]={229,18,58,137,190,12}},
    fe3_tyrant={[391]={190,71,100,153,180,18}},
    fer_tyrant={[3]={607,303,349,443,489,18}},
    fer_rtai1={[3]={607,303,349,443,489,18}},
    fer_rtai2={[3]={335,144,191,268,313,10},[5]={902,635,687,785,841,10}}
}
local skinMaterials={}
local function updateSkin(e)
    local k=e.UFEId
    if k=="asc_tga" then
        local gold=e:GetUFEMotion()==51 and e:Health()>0
        if gold and not e.UFEGlitterSlot then
            local idx=channel(e,k.."_skin0")
            if idx>=0 then
                e:SetSubMaterial(idx,"ufe/asc_tga/asc_tga_glitter")
                e.UFEGlitterSlot=idx
            end
        elseif not gold and e.UFEGlitterSlot then
            e:SetSubMaterial(e.UFEGlitterSlot,nil)
            e.UFEGlitterSlot=nil
        end
        return
    end
    local set=movingSkin[k]
    if not set then return end
    local row=set[e:GetUFEMotion()]
    local frame=0
    if row and e:Health()>0 then
        local at=e:GetCycle()*row[1]
        local openness=math.min((at-row[2])/(row[3]-row[2]),(row[5]-at)/(row[5]-row[4]))
        frame=math.floor(math.Clamp(openness,0,1)*row[6]+.5)
    end
    if e.UFESkinFrame==frame and e.UFESkinActor==k then return end
    if e.UFESkinActor~=k then
        e.UFESkinIndex=channel(e,k.."_action")
        e.UFESkinActor=k
    end
    e.UFESkinFrame=frame
    if e.UFESkinIndex<0 then return end
    local name
    if frame>0 then
        local id="ufe_skin_"..k.."_"..frame
        if not skinMaterials[id] then
            local vars={["$basetexture"]="ufe/"..k.."/"..k.."_action",["$frame"]=tostring(frame),
                ["$model"]="1",["$halflambert"]="1",["$nocull"]="1"}
            if k=="fer_tyrant" or k=="fe3_tyrant" then vars["$alphatest"]="1" end
            skinMaterials[id]=CreateMaterial(id,"VertexLitGeneric",vars)
        end
        name="!"..id
    end
    e:SetSubMaterial(e.UFESkinIndex,name)
end

local function bodyFade(e,left,s)
    local t=1-left/1.35
    local a=math.sin(math.pi*t)
    local tint=Color(151,218,255,185*a)
    for _,id in ipairs({0,4,7,10,14,17,21}) do
        local p=joint(e,id)
        if p then
            sprite("glow",p,69*s*a,51*s*a,tint)
            for i=1,4 do
                local phase=id*7+i*2.4
                local f=(t+i*.25+id*.1)%1
                local at=p+Vector(math.cos(phase)*22,math.sin(phase)*22,105*f)*s
                local w=(10+5*math.cos(phase))*s*a
                sprite("stars",at,w,w,Color(225,245,255,252*a*(1-f)))
            end
        end
    end
end

local glowBodies,sharing=include("ufe/cl_body.lua")(joint,sprite,beam,light,bodyFade,colors)
local bronze=Material("models/debug/debugwhite")
-- A giant's bounds can reach the map's miniature 3D skybox.
local inSkybox
hook.Add("PreDrawOpaqueRenderables","ufe_duel_sky",function(_,_,sky)
    inSkybox=sky
end)
function ENT:Draw(flags)
    if inSkybox or colors.inPreview then return end
    -- The initial network update may precede the first AI tick.
    if self.UFEFirstPose and CurTime()<self.UFEFirstPose and self:GetUFEActionSerial()<2 then return end
    -- A damage hook can replace the networked pose after the server's last
    -- Think. Recover just the visible sequence, without replaying the action.
    local model,id=self:GetModel(),self:GetUFEMotion()
    if model~=self.UFESequenceModel or id~=self.UFESequenceMotion then
        local helper=helpers[self.UFEId] and helpers[self.UFEId][id]
        self.UFESequenceModel,self.UFESequenceMotion=model,id
        self.UFEExpectedSequence=self:LookupSequence(string.format("a%03d",helper and helper[1] or id))
    end
    local body=self.UFEExpectedSequence
    if body<0 then return end
    if self:GetSequence()~=body then
        local cycle,rate=self:GetCycle(),self:GetPlaybackRate()
        self:ResetSequence(body)
        self:SetCycle(cycle)
        self:SetPlaybackRate(rate)
        self:InvalidateBoneCache()
    end
    if self:GetUFEMotion()==917 and IsValid(self.UFESwinger) then
        self.UFESwinger:SetupBones()
        self:InvalidateBoneCache()
    end
    local shift=self:GetUFEDisplacement()
    if not shift:IsZero() then self:SetRenderOrigin(self:GetPos()+shift) end
    local name=timers[self.UFEId] or roster[self.UFEId].timer
    if name and not self:GetNWBool("UFECorpse") then
        local low=self:UFERedTimer()
        local mode=low and (CurTime()% .58 < .32 and "_low" or "_dim") or ""
        if self.UFEColor~=mode then
            self.UFEChannel=self.UFEChannel or channel(self,name)
            if self.UFEChannel>=0 then
                self:SetSubMaterial(self.UFEChannel,mode~="" and "ufe/"..self.UFEId.."/"..name..mode or nil)
            end
            self.UFEColor=mode
        end
    end
    local r,g,b=render.GetColorModulation()
    local q=exposure(self,roster[self.UFEId],shift)
    local capture=self:GetNWFloat("UFECapsuleEnd",0)-CurTime()
    if capture>0 and capture<.95 then
        render.MaterialOverride(bronze)
        render.SetColorModulation(.62*q,.38*q,.18*q)
    else render.SetColorModulation(r*q,g*q,b*q) end
    updateSkin(self)
    local hide=helpers[self.UFEId] and showParts(self,shift)
    local blend=render.GetBlend()
    local age=self:GetUFEActionSerial()==2 and CurTime()-self:GetNWFloat("UFEArrival",-10)
    self.UFEArrivalPhase=age and age>=0 and age<1 and age or nil
    if self.UFEArrivalPhase then render.SetBlend(blend*math.Clamp((age-.12)/.31,0,1))
    elseif self.UFEBlowout then render.SetBlend(blend*math.Clamp((self.UFEBlowout-CurTime())/.31,0,1)) end
    if not hide then
        local used,aura
        if capture<=0 then used,aura=colors.bind(self,self.UFEId,self:GetUFEColorway(),self:GetNWBool("UFECorpse")) end
        if aura and aura>0 then
            local h=roster[self.UFEId].h*self:GetModelScale()
            local center=self:GetPos()+shift+up*(h*.52)
            colors.scaledLight(self,center,aura)
            if aura>=10 then radiant[self]=aura end
            if not colors.inPreview and center:DistToSqr(EyePos())<math.max(2400,h*8)^2 then
                -- The model already has the emission term above. Do not
                -- light it again from the previous interpolated position.
                local lamp=light(center,Color(255,181,75),math.min(h*1.45,1600),35000+self:EntIndex(),aura*.024)
                if lamp then lamp.nomodel=true end
            end
        end
        self:DrawModel(flags)
        if aura and aura>0 then render.SuppressEngineLighting(false) end
        colors.clear(used)
        visibleActors[self]=true
    end
    if self.UFEBlowout or self.UFEArrivalPhase then render.SetBlend(blend) end
    if capture>0 and capture<.95 then render.MaterialOverride(nil) end
    render.SetColorModulation(r,g,b)
    if not hide and capture<=0 and not self.UFEBlowout then scuffs(self,roster[self.UFEId]) end
    if capture>0 then
        local s=self:GetModelScale()
        local base=self:GetPos()
        local height=roster[self.UFEId].h*s
        local radius=roster[self.UFEId].r*1.7*s
        local tint=Color(126,221,193,185)
        for i=0,11 do
            local offset=Angle(0,30*i+CurTime()*34,0):Forward()*radius
            beam("ray",base+offset,base+offset+up*height,2*s,tint)
        end
        render.SetMaterial(getmat("shock"))
        for _,z in ipairs({.015,.97,CurTime()*1.7%1}) do
            render.DrawQuadEasy(base+up*(height*z),up,radius*2.8,radius*2.8,tint,0)
        end
    end
    if not shift:IsZero() then self:SetRenderOrigin() end
end

-- Map surface response. The hit position and normal come from the server trace.
local function contact(v)
    local p,n,m=v.origin,v.axis,v.mat
    local step=v.code==4
    local metal=m==MAT_METAL or m==MAT_VENT or m==MAT_GRATE
    local grass=m==MAT_GRASS or m==MAT_FOLIAGE
    local soft=grass or m==MAT_DIRT or m==MAT_SAND or m==MAT_SNOW
    local wood=m==MAT_WOOD
    local glass=m==MAT_GLASS
    local foot=grass and "grass" or soft and "dirt" or metal and "metal" or wood and "wood" or "concrete"
    local hard=metal and "metal/metal_box" or wood and "wood/wood_solid" or glass and "glass/glass" or "concrete/concrete"
    local path=(step or soft) and "player/footsteps/"..foot or "physics/"..hard.."_impact_hard"
    local scale=v.scale
    local at=p+n*math.Clamp(3*scale,1,16)
    if LocalPlayer():EyePos():DistToSqr(at)>(3600*math.max(1,scale))^2 then return end
    local pitch=math.Clamp((step and 88 or 83)-11*math.log(scale),62,118)
    sound.Play(path..math.random(3)..".wav",at,math.Clamp((step and 74 or 88)+20*math.log(scale)/math.log(10),64,125),pitch,step and .36 or .84)
    if v.slam then
        sound.Play("ufe/contact/smash.wav",at,math.Clamp(87+20*math.log(scale)/math.log(10),66,121),
            math.Clamp(pitch*.82+math.random(-4,4),56,104),.72)
    end
    local c=grass and Color(124,133,70) or m==MAT_SNOW and Color(235,245,255) or soft and Color(187,139,87)
        or wood and Color(196,141,88) or glass and Color(137,217,240) or Color(215,209,191)
    local lit=render.ComputeLighting(at,n)
    local shade=math.Clamp(math.sqrt(math.max(0,(lit.x+lit.y+lit.z)/3)),.19,1.2)
    v.tint=Color(math.min(255,c.r*shade),math.min(255,c.g*shade),math.min(255,c.b*shade))
    v.metal=metal
    v.dust=(metal or glass) and .15 or soft and 1 or .86
    if (step or v.code==5) and not v.flight then
        local velocity=IsValid(v.ent) and v.ent:GetVelocity() or vector_origin
        v.drift=(n*velocity:Dot(n)-velocity):GetNormalized()
        local ash=grass and Color(211,192,152) or c
        v.ash=Color(math.min(255,ash.r*shade),math.min(255,ash.g*shade),math.min(255,ash.b*shade))
        if step then v.time=.61 end
    end
    if step and not soft then return end
    local parts=ParticleEmitter(at)
    if not parts then return end
    local kind=wood and "wood" or glass and "glass" or m==MAT_TILE and "tile" or "cement"
    local s=math.min(9,v.size)
    local tangent=n:Angle():Right()
    local bitangent=n:Cross(tangent)
    for i=1,(step and 5 or v.slam and 31 or 19) do
        local a=v.jitter+i*2.4
        local d=tangent*math.sin(a)+bitangent*math.cos(a)
        local particle=parts:Add(metal and "effects/spark" or "effects/fleck_"..kind..(1+i%2),at+d*(3*s))
        if particle then
            local speed=math.Rand(62,190)*s
            particle:SetVelocity((d+n*math.Rand(.45,1.22))*speed)
            particle:SetGravity(Vector(0,0,-528*s))
            particle:SetCollide(true)
            particle:SetBounce(.21)
            particle:SetDieTime(math.Rand(.44,.87))
            particle:SetStartAlpha(245)
            particle:SetEndAlpha(0)
            particle:SetStartSize(math.Rand(1.6,5.1)*s)
            particle:SetEndSize(.78*s)
            particle:SetRollDelta(math.Rand(-8,8))
            particle:SetLighting(not metal)
            particle:SetColor(c.r,c.g,c.b)
        end
    end
    if v.slam and not metal and not glass then
        -- Low plumes spread along the surface, then billow and settle.
        for i=1,17 do
            local a=v.jitter+i*2.4
            local dir=tangent*math.sin(a)+bitangent*math.cos(a)
            local puff=parts:Add("particle/particle_smokegrenade",at+dir*23*s)
            if puff then
                puff:SetVelocity((dir*math.Rand(180,372)+n*math.Rand(27,109))*s)
                puff:SetGravity(-n*55*s)
                puff:SetAirResistance(49)
                puff:SetDieTime(math.Rand(.72,1.48))
                puff:SetStartAlpha(math.random(137,209))
                puff:SetEndAlpha(0)
                puff:SetStartSize(26*s)
                puff:SetEndSize(math.Rand(39,79)*s)
                puff:SetRoll(a)
                puff:SetRollDelta(math.Rand(-1.85,1.85))
                puff:SetColor(v.ash.r,v.ash.g,v.ash.b)
            end
        end
    end
    parts:Finish()
end

local finisher,finishImpact=include("ufe/cl_finishers.lua")(getmat,beam,sprite,light,joint,showModel)
local phases=include("ufe/effect_phases.lua")
local function sourceFlash(row,pos,fraction,s,opacity)
    local mat=getmat(row[1])
    mat:SetInt("$frame",math.Clamp(math.floor(fraction*row[2]),0,row[2]-1))
    local d=row[3]*s
    render.SetMaterial(mat)
    render.DrawSprite(pos,d,d,Color(255,255,255,255*opacity))
end
local function chargeFlash(v,origin,left,s)
    local row=v.charge
    if not row or left*60>=row[4] then return false end
    local t=1-left*60/row[4]
    sourceFlash(row,origin,t,s,math.min(1,t*7))
    return true
end

local durations={[0]=1.86,.19,.35,.48,.56,.92,.64,.32,1.94,.29,8,.87,1.14,.76,.68,1,2.45,.59,[20]=1.18,[21]=1.28,[22]=1.94,[24]=.2}
net.Receive("ufe_effect",function()
    local e=net.ReadEntity()
    local code=net.ReadUInt(5)
    local air=code==18 or code==19
    local slam=code==23
    if air then code=code-14 elseif slam then code=5 end
    local pos=net.ReadVector()
    local size=net.ReadFloat()
    if not durations[code] then return end
    if code==10 and size==0 then
        for i=#events,1,-1 do
            local v=events[i]
            if v.code==10 and v.ent==e and v.origin:DistToSqr(pos)<1 then table.remove(events,i) break end
        end
        return
    end
    local def=character(e) or roster.fe3_man
    local n=baseName(def)
    local scale=IsValid(e) and e:GetModelScale() or 1
    local v={ent=e,def=def,code=code,origin=pos,start=CurTime(),size=size*scale,scale=scale,
        pal=originalPal[n] and n or "any",jitter=math.Rand(0,6.28),time=durations[code]}
    if code<=3 or code==9 then v.axis=net.ReadNormal() end
    if code==3 or code==6 then
        local slot=net.ReadUInt(6)
        v.slot=slot
        if net.BytesLeft()>=2 then
            v.serial=net.ReadUInt(16)
            v.hit=net.ReadUInt(6)
        end
        local phase=slot>0 and phases[(def.template or def.g.."_"..def.n).."_"..slot]
        v.impact=phase and phase.impact
        local cast=powers[e]
        if cast and cast.serial==v.serial and cast.num==slot and cast.fx=="ice" then
            v.ice=true
            v.hitColor={117,222,255}
        end
    end
    if code==0 then
        if not IsValid(e) then return end
        v.start=net.ReadFloat()
        v.air=support(def)
        if not v.air then return end
        if v.air.model then v.model=modelOf(v.air.model) end
    end
    if code==24 then
        v.target=net.ReadEntity()
        if IsValid(v.target) then v.initial=v.target:GetPos() end
        v.goal=net.ReadVector()
        v.serial=net.ReadUInt(16)
        v.travel,v.time=size,size+.035
    end
    if code==15 then
        v.serial=net.ReadUInt(16)
        v.start=net.ReadFloat()
        v.time=size
    end
    if code==4 or code==5 or code==13 or code==14 then
        v.axis=net.ReadNormal()
        v.mat=net.ReadUInt(8)
        v.flight,v.slam=air,slam
        if slam then v.time=1.18 end
        contact(v)
    end
    if code==2 and IsValid(e) then
        v.plane=barrierPoint(e,def,scale)
        v.direction=e:GetAngles()
        v.model=barrierModel(def)
    end
    if code==8 then
        if IsValid(e) then e.UFEBlowout=CurTime()+.35 end
        v.foot=IsValid(e) and e:GetPos() or pos
    end
    if #events>=110 then remove(table.remove(events,1)) end
    events[#events+1]=v
end)

local function airSupport(v,t)
    local aid=v.air
    local aim,dir,s=v.origin,v.axis,v.size
    local side,up=dir:Angle():Right(),Vector(0,0,1)
    local c=colorOf(v.def)
    local white=Color(255,248,217)
    local age=t*v.time
    local alpha=math.min(1,age*6,(1-t)*6)
    local high=aim+up*214*s
    local name=v.def.n
    for j=1,aid.count do
        local lane=math.floor(j/2)*(j%2==0 and -1 or 1)
        local pos,ang=high,dir:Angle()
        if name=="leo" then
            local start=high-dir*125*s
            pos=LerpVector(math.min(age/.84,1),start,aim)
            ang=(aim-start):Angle()
            if age>=.84 then alpha=0 end
        elseif aid.count>1 then
            pos=high+(dir*((t*880-380)-42*math.abs(lane))+side*lane*62+up*math.sin(t*6+j)*9)*s
            ang.r=lane*4+math.sin(t*5)*6
        elseif aid.model then
            pos=high+(dir*(t-.5)*190+up*math.sin(t*7)*11)*s
            if name=="ganq" then ang=(aim-pos):Angle() else ang.y=ang.y+age*112 end
        end
        if aid.model and alpha>0 then
            showModel(v.model,pos,ang,1.35*s,alpha)
            if aid.count>1 and name~="bal" and name~="dada" then
                local tail=pos-dir*21*s
                beam("ray",tail,tail-dir*42*s,7*s,Color(110,191,255,152*alpha))
                sprite("glow",tail,20*s,20*s,Color(146,214,255,216*alpha))
            end
        end
        for i,at in ipairs(aid.times) do
            local dt=age-at
            if name=="mag" then
                if dt>-.09 and dt<.13 then
                    beam("lightning",high,aim,85*s,Color(130,178,255))
                    local last=high
                    for step=1,10 do
                        local point=LerpVector(step/10,high,aim)+side*(math.sin(step*5.4+math.floor(age*29))*23*s*math.sin(step*.31416))
                        beam("ray",last,point,12*s,Color(65,132,255))
                        beam("ray",last,point,4*s,white)
                        last=point
                    end
                end
            elseif name=="rei" then
                if dt>-.42 and dt<0 then
                    local head=LerpVector(1+dt/.42,high+side*(i-2)*81*s,aim)
                    local from=high+side*(i-2)*81*s
                    beam("ray",head,head+(from-aim)*.28,29*s,Color(255,117,48))
                    sprite("glow",head,56*s,56*s,Color(255,165,50))
                    sprite("flash",head,35*s,35*s,white)
                    sprite("blaze_"..math.floor((dt+.42)*36),head,63*s,63*s,white)
                end
            elseif name~="leo" and dt>-.14 and dt<.035 then
                local tip=math.min(1,1+dt/.14)
                local a=LerpVector(math.max(0,tip-.29+math.max(0,dt)*8),pos,aim)
                local b=LerpVector(tip,pos,aim)
                beam("ray",a,b,9*s,c)
                beam("ray",a,b,2.5*s,white)
                sprite("glow",b,14*s,14*s,c)
            end
            if j==1 and dt>=0 and dt<.26 then
                local r=(name=="leo" and 142 or 92)*s
                sprite("feimpact_"..math.floor(dt/.26*16),aim,r,r,white)
                sprite("flash",aim,r*.8,r*.8,Color(255,226,169,218*(1-dt/.26)))
                if name=="leo" then sprite("boom_"..math.floor(dt/.26*9),aim,r,r,white) end
                light(aim,c,131*s,28730+v.ent:EntIndex(),1.5*(1-dt/.26))
            end
        end
    end
end

local function impact(v,t)
    if v.code==0 then
        if IsValid(v.ent) and v.ent:Health()>0 then airSupport(v,t) end
        return
    end
    local fade=1-t
    local s=v.size
    local code=v.code
    if v.hit and rayClock.place(v,powers[v.ent],CurTime()) then return end
    if v.def.drawImpact and v.def.drawImpact(v,t) then return end
    local p=v.origin
    if code==21 or code==22 then return finishImpact(v,t) end
    if code==24 then
        if not IsValid(v.ent) or v.ent:GetUFEActionSerial()%65536~=v.serial then return end
        local age=t*v.time/v.travel
        local c=v.def.n=="vaki" and Color(255,153,50) or Color(102,204,255)
        local goal=v.initial and IsValid(v.target) and v.goal+v.target:GetPos()-v.initial or v.goal
        local tip=LerpVector(math.min(1,age),p,goal)
        local trail=LerpVector(math.Clamp(age-.55,0,1),p,tip)
        local w=v.scale*math.min(1,(1-t)*4)
        beam("ray",trail,tip,12*w,c)
        beam("ray",trail,tip,3*w,color_white)
        sprite("glow",tip,35*w,35*w,c)
        sprite("flash",tip,17*w,17*w,color_white)
        return
    end
    local bright=Color(255,255,255,255*fade)
    local color=colorOf(v.def,232*fade)
    if v.ice then
        color=Color(117,222,255,230*fade)
        local w=(66+143*math.sqrt(t))*s
        for j=0,3 do
            local a=j*1.57+v.jitter
            local drift=Vector(math.sin(a),math.cos(a),j*.3-.78)*t*w*.43
            sprite("beam_mist_"..j,p+drift,w,w,Color(187,230,255,227*fade))
        end
    end
    if v.impact then
        sourceFlash(v.impact,p,t,v.scale,math.min(1,fade*3))
    end
    if code==20 then
        if not IsValid(v.ent) then return end
        local e=v.ent
        local chest=LerpVector(.29,joint(e,11,p),joint(e,10,p))
        local front=(joint(e,16,p)-joint(e,20,p)):Cross(joint(e,11,p)-joint(e,10,p)):GetNormalized()
        chest=chest+front*(28*s)
        local c=Color(126,216,255,220*fade)
        if t<.36 then
            local a=1-t/.36
            sprite("flash",chest,182*s*a,103*s*a,Color(236,250,255,230*a))
            sprite("glow",chest,137*s*a,137*s*a,c)
            light(chest,c,178*s,28500+v.ent:EntIndex(),2*a)
        end
        for i=1,19 do
            local k=t-.015*i
            if k>0 then
                v[i]=v[i] or chest
                local angle=v.jitter+i*2.4
                local d=Vector(math.sin(angle)*67,math.cos(angle)*67,37+i*5)
                local at=v[i]+(d*k+up*49*k*k)*s
                local w=(12+i%7)*s*math.sqrt(fade)
                beam("ray",at-d*(.066*s*fade),at,2.2*s*fade,c)
                sprite("stars",at,w,w,bright)
            end
        end
        return
    end
    if code==17 then
        local id=IsValid(v.ent) and v.ent.UFEId or ""
        local blue=id=="fe3_dyna_m" or id=="fer_cos_c" or id:find("tiga_s",1,true) or id=="fe3_agul2"
        local tint=blue and Color(105,205,255,218*fade) or Color(255,143,68,218*fade)
        local h=v.def.h*v.scale
        local sweep=t-.02
        if v.size<=0 and IsValid(v.ent) then
            s=v.ent:GetModelScale()
            h=v.def.h*s
            p=v.ent:GetPos()+up*(h*.5)
            sweep=v.size<0 and t or 1-t
            local a=math.sin(t*math.pi)
            tint=v.def.hero and Color(103,222,255,235*a) or Color(255,141,78,235*a)
            local front=p+(EyePos()-p):GetNormalized()*(h*.2)
            sprite("glow",front,h*.76,h*1.2,tint)
            sprite("flash",front,h*.91,h*1.28,Color(255,250,223,190*a^2))
        end
        local at=p+up*h*(sweep-.5)
        local w=h*(.56+.37*t)
        sprite("flash",p,w*1.24,h*1.95,Color(255,248,226,176*fade^2))
        sprite("glow",at,w,h*.64,tint)
        render.SetMaterial(getmat("shock"))
        render.DrawQuadEasy(at,up,w,w,tint,200*t)
        for i=0,5 do
            local angle=i*math.pi/3+t*4
            local tip=at+Vector(math.cos(angle),math.sin(angle),0)*w*.31
            beam("ray",tip-up*h*.23,tip,5*s,tint)
        end
        if IsValid(v.ent) then light(at,tint,185*s,28200+v.ent:EntIndex(),1.6*fade) end
        return
    end
    if code==16 then
        if not v.tip then
            if IsValid(v.ent) and v.ent:GetCycle()<.67 and t<.07 then return end
            v.tip=IsValid(v.ent) and joint(v.ent,22,p,Vector(0,-24,0)) or p
        end
        p=v.tip
        local lift=math.min(1,t/.32)
        local a=math.min(1,fade*4)
        local tip=p+up*(293*s*lift*(2-lift))
        local gold=Color(255,237,133,244*a)
        if t<.42 then
            local tail=p+(tip-p)*math.Clamp((t-.16)/.26,0,1)
            beam("ray",tail,tip,s*5,gold)
            sprite("sign",tip,57*s,57*s,Color(255,228,137,184*math.Clamp((.42-t)*12,0,1)))
            light(tip,gold,162*s,27500+(IsValid(v.ent) and v.ent:EntIndex() or 0),1.2)
        end
        if lift>=1 then
            local w=276*s*math.Clamp(.68+(t-.32)*3.2,0,1)
            local shine=math.min(1,(t-.32)*8)*a
            sprite("sign2",tip,w,w*.5,Color(255,255,255,255*shine))
            sprite("sign2",tip,w*1.02,w*.51,Color(255,238,160,125*shine))
        end
        return
    end
    if code==15 then
        local e=v.ent
        if not IsValid(e) or e:GetUFEActionSerial()%65536~=v.serial then return end
        local scale=e:GetModelScale()
        local head=e:GetPos()+Vector(0,0,v.def.h*.83*scale)
        if v.def.n=="gb" then head=joint(e,78,head)
        elseif v.def.core[3] and v.def.n~="gata" then head=joint(e,14,head) end
        local r=math.Clamp(v.def.r*.68,24,67)*scale
        local a=math.min(1,t*13,fade*8)
        for i=1,3 do
            local phase=CurTime()*4.6+i*2.094
            local at=head+Vector(math.cos(phase),math.sin(phase),1.31+.21*math.sin(phase*2))*r
            local k=(.76+.21*math.sin(phase*3.6))*a
            sprite("glow",at,1.02*r,1.02*r,Color(255,169,52,200*k))
            sprite("flash",at,.68*r,.68*r,Color(255,245,191,251*k))
        end
        return
    end
    if code<=3 or code==9 then
        local big=code==3
        local solid=code==9
        local native=v.impact or v.hitColor
        if v.hitColor then color=Color(v.hitColor[1],v.hitColor[2],v.hitColor[3],fade*220)
        elseif code==2 then color=Color(95,205,255,fade*220)
        elseif solid then color=Color(255,171,72,fade*245) end
        if big then s=s*1.55 end
        local r=(30+(solid and 173 or 122)*math.sqrt(t))*s
        sprite("wave_"..v.pal,p,r,r,color)
        if not native then sprite("hit_"..math.min(11,math.floor(12*t)),p,135*s,135*s,bright) end
        sprite("spark_"..v.pal,p,88*s,88*s,bright)
        sprite("glow",p,56*s*fade,56*s*fade,bright)
        if big and not native then sprite("expl_"..v.pal.."_"..math.floor(t*15.99),p,96*s,96*s,bright) end
        if code==2 then
            if v.plane then drawBarrier(v.model,v.plane,v.direction,v.scale,.65*fade) end
            render.SetMaterial(getmat("shock"))
            render.DrawQuadEasy(p,v.direction and v.direction:Forward() or Vector(0,0,1),144*s,144*s,color,t*60)
        end
        if solid then
            render.SetMaterial(getmat("shock"))
            render.DrawQuadEasy(p,-v.axis,r,r,color,t*70)
            render.DrawQuadEasy(p,v.axis,r,r,color,-t*70)
        end
        local view=EyeAngles()
        local right,up=view:Right(),view:Up()
        for i=1,(big and 15 or solid and 12 or 7) do
            local a=i*2.4+v.jitter
            local d=right*math.cos(a)+up*math.sin(a)
            local bias=solid and .8 or big and .12 or .42
            local delta=(d+v.axis*bias)*(.45+i%4*.16)*s
            local offset=Vector(0,0,-29*t*t*v.scale)
            local head=p+delta*(t*117+15)+offset
            local tail=p+delta*(t*92+2)+offset
            beam("ray",tail,head,3.7*s*fade,solid and color or bright)
            if solid then beam("ray",tail,head,1.6*s*fade,bright) end
        end
        if t<.3 then light(p,color,(solid and 180 or 136)*s,61000+(IsValid(v.ent) and v.ent:EntIndex()%4096 or 0),1.3*fade) end
    elseif code==11 then
        local h=Vector(0,0,1)
        local w=(26+198*t^.7)*s
        render.SetMaterial(getmat("shock"))
        render.DrawQuadEasy(p+h*1.7,h,w,w,Color(151,215,245,184*fade),v.jitter*57)
        local frame=math.floor(t*21)
        if frame<15 then
            local at=p+h*(40*s)
            sprite("wake_"..frame,at,120*s,80*s,Color(239,250,255,255*math.min(1,2*fade)))
            sprite("splash_0",at,88*s,75*s,Color(169,220,248,180*fade*fade))
        end
        for i=1,9 do
            local a=i*2.4+v.jitter
            local x=t*(1.3+(i%4)*.24)
            if x<1 then
                local height=(112+i*11)*x*(1-x)
                local drop=p+Vector(math.sin(a)*67*x,math.cos(a)*67*x,height)*s
                sprite("splash_3",drop,18*s,15*s,Color(211,243,255,255*(1-x)))
            end
        end
    elseif code==12 then
        for i=1,12 do
            local a=i*2.4+v.jitter+t*3
            local at=p+Vector(math.sin(a)*(9+i*1.6),math.cos(a)*(9+i*1.6),t*(44+i*6)+i)*s
            local w=(4+i%4*1.7)*s
            sprite("shock",at,w,w,Color(154,228,255,198*fade))
        end
    elseif code==4 or code==5 or code==13 or code==14 then
        if not v.tint then return end
        if v.flight then flightWash(v,t) end
        local big=code~=4
        local wall=code==13 or code==14
        local n=v.axis
        local w=(big and (wall and 106 or 155) or 78)*s*(.42+.92*t)
        local lift=n*(big and 56 or 21)*t*s
        local c=v.tint
        local right=n:Angle():Right()
        local up=n:Cross(right)
        if v.slam then
            -- A fast pressure front leads the slower, broken skirt of dust.
            if t<.36 then
                local u=t/.36
                local width=(55+469*(1-(1-u)^2))*s
                render.SetMaterial(getmat("shock"))
                render.DrawQuadEasy(p+n*math.Clamp(2*s,1,12),n,width,width,Color(243,230,202,211*(1-u)^1.5),v.jitter*57)
            end
            local spread=1-fade^4
            local roll=v.ash
            roll.a=197*v.dust*fade^1.45
            for i=1,13 do
                local a=v.jitter+i*2.4
                local dir=right*math.cos(a)+up*math.sin(a)
                local r=(34+spread*(116+53*math.sin(i*4.7)))*s
                local width=(73+148*t)*(1+.23*math.cos(i*1.61))*s
                local at=p+dir*r+n*((7+(28+9*(i%3))*t)*s)
                sprite("dust_"..(i%2),at,width*1.4,width*.72,roll)
            end
        end
        c.a=(big and 224 or 166)*fade*v.dust
        for i=1,(big and 6 or 2) do
            local a=v.jitter+i*2.4
            local at=p+(right*math.cos(a)+up*math.sin(a))*w*.49+lift
            sprite("dust_"..(i%2),at,w,w,c)
        end
        -- FE3's soft smoke rises from the contact while the darker FER
        -- puffs stay close to the surface. Leave it behind the moving foot.
        if v.ash and not v.slam then
            local spread=1-fade^3
            local base=p+v.drift*(spread*33*s)+n*((11+(big and 53 or 42)*t)*s)
            local diameter=(big and 122 or 96)*s*(.64+spread*.76)
            v.ash.a=255*math.min(1,t*16)*fade^.7*v.dust
            for i=1,3 do
                local a=v.jitter+2.094*i+t*.38
                local pos=base+(right*math.cos(a)+up*math.sin(a))*diameter*(.08+.23*t)
                local width=diameter*(.72+.09*i)
                sprite("kemuri",pos,width*1.24,width,v.ash)
            end
        end
        if big and not wall and not v.metal and not v.slam then
            sprite("landing",p+lift,w*.75,w*1.3,c)
            sprite("rubble",p+n*27*math.sin(math.pi*t)*s,w,w*.7,Color(255,255,255,208*fade))
        end
        if wall or (big and v.metal) then
            local col=code==14 and color or Color(255,186,99,216*fade)
            local proj=p+n*math.Clamp(3*s,1,26)
            if t<.63 then
                local f=1-t/.63
                sprite("spark_"..v.pal,proj+n*12*s,169*s*f,169*s*f,col)
                sprite("glow",proj+n*13*s,154*s*f,154*s*f,col)
                sprite("hit_"..math.floor(16*t),proj+n*16*s,124*s,124*s,bright)
                if code==14 then sprite("glow",proj+n*12*s,210*s*f,210*s*f,bright) end
                light(proj+n*25*s,col,212*s,61000+(IsValid(v.ent) and v.ent:EntIndex()%4096 or 0),2.4*f)
            end
            for i=1,9 do
                local a=v.jitter+i*2.4
                local dir=right*math.sin(a)+up*math.cos(a)+n*(.31+(i%3)*.18)
                local tip=proj+(dir*((14+150*t)*(.72+i%4*.16))-Vector(0,0,140*t*t))*s
                beam("ray",tip,tip-dir*34*fade*s,3.6*s*fade,col)
            end
        end
    elseif code==10 then
        if not IsValid(v.ent) or v.ent:Health()<=0 then return end
        local w=(39+math.sin(t*42+v.jitter)*6)*math.min(1,fade*8)*v.scale
        sprite("glow",p,w,w,Color(175,96,255))
        sprite("stars",p,w*.58,w*.58,Color(241,228,255))
        render.SetMaterial(getmat("shock"))
        render.DrawQuadEasy(p-Vector(0,0,23*v.scale),Vector(0,0,1),w*1.6,w*1.6,Color(185,111,255),t*700)
    elseif code==6 or code==7 then
        local w=(code==7 and 96 or 230)*math.sin(t*math.pi)*v.scale
        if not v.impact then sprite("stars",p,w,w,color) end
        sprite("glow",p,w*.45,w*.45,bright)
    elseif code==8 then
        local x=math.min(1,t*1.74)
        for i=1,7 do
            local q=math.Clamp(t*1.8-i*.073,0,.999)
            if q>0 and q<.999 then
                local a=i*2.4+v.jitter
                local at=p+Vector(math.cos(a)*58,math.sin(a)*58,(i-4)*22+q*88)*v.scale
                local w=122*s*(1+.33*q)
                sprite("expl_"..v.pal.."_"..math.floor(q*16),at,w,w,Color(255,255,255,255))
                sprite("dust_0",at,w*1.2,w*1.2,Color(125,121,131,q*210))
            end
        end
        if t<.33 then
            local w=(91+698*t^.61)*v.scale
            render.SetMaterial(getmat("shock"))
            render.DrawQuadEasy(v.foot+up*(13*v.scale),up,w,w,Color(255,190,107,231*(1-t/.33)),v.jitter*57)
        end
        for i=1,17 do
            local a=i*2.4+v.jitter
            local d=Vector(math.cos(a),math.sin(a),.5+i%5*.28)
            local u=t*(1.1+i%4*.24)
            if u<1 then
                local at=p+(d*248*u-up*412*u*u)*v.scale
                if at.z>v.foot.z then
                    local c=Color(255,146+15*(i%5),75,250*(1-u))
                    beam("ray",at-(d*248-up*824*u)*(.11*v.scale),at,3*v.scale*(1-u),c)
                    sprite("glow",at,19*v.scale,19*v.scale,c)
                end
            end
            if i<=6 and t>.17 then
                local at=p+(d*98+up*172)*t*v.scale
                local w=(80+t*191)*v.scale
                sprite("dust_"..(i%2),at,w,w,Color(64,59,57,187*math.min((t-.17)*6,1)*fade))
            end
        end
        sprite("flash",p,487*(1-x)*v.scale,487*(1-x)*v.scale,bright)
        light(p,Color(255,139,73),410*fade*v.scale,67000+math.floor(v.jitter*100),3*(1-x))
    end
end

local function interpolate(track,f)
    if not track or #track==0 then return end
    local lo,hi=1,#track
    while lo<hi do
        local mid=math.floor((lo+hi)/2)
        if track[mid][1]<f then lo=mid+1 else hi=mid end
    end
    local a,b=track[math.max(1,lo-1)],track[lo]
    local t=math.Clamp((f-a[1])/math.max(.001,b[1]-a[1]),0,1)
    return Vector(Lerp(t,a[4],b[4]),Lerp(t,a[2],b[2]),Lerp(t,a[3],b[3]))
end

-- LED color and light size keys use the same frame clock as the motion path.
local function led(v,frame)
    local c=colorOf(v.def)
    local rad=120
    if not v.path then return c,rad end
    for _,ev in ipairs(v.path.led) do
        if frame<ev[1] then break end
        if ev[2]==2 then
            local f=math.Clamp((frame-ev[1])/math.max(.01,ev[6]),0,1)
            c=Color(Lerp(f,c.r,ev[3]),Lerp(f,c.g,ev[4]),Lerp(f,c.b,ev[5]))
        elseif ev[2]==3 then
            rad=Lerp(math.Clamp((frame-ev[1])/math.max(.01,ev[4]),0,1),rad,ev[3])
        end
    end
    return c,math.Clamp(rad*.68,0,335)
end

local castModels={
    spark="fe3_jack_spa",lance="fe3_jack_cro",spear="fer_taro_lan",
    key="fer_ultra_key",ultrakey="fer_ultra_key",bell="fer_ultra_bell",army="fer_mefi_haika",
    feather="fer_gero_hane",clone="fe3_bal_bunshin",hornshot="fe3_vaki_tuno",
    missile="fe3_bal_missile",salvo="fe3_bal_missile",
    blade="fe3_ace_bread",illusion="fe3_bal_bunshin",hook="fe3_tyrant_yari",
    rock="fe3_ganseki",rubble="fe3_ganseki",fragments="fer_rk_ganseki2",
    boulder="fer_rk_ooiwa",magma="fer_rk_ganseki",meteor="fer_rtai1_inseki",
    wraith="fer_rtai2_tekkyu",levitate="fer_bul_isi",debris="fer_bul_tumeawase"
}
local beamLayers=include("ufe/beam_layers.lua")
net.Receive("ufe_power",function()
    local e=net.ReadEntity()
    local target=net.ReadEntity()
    local serial=net.ReadUInt(16)
    local num=net.ReadUInt(6)
    local style=net.ReadString()
    local tag=net.ReadString()
    local length=net.ReadFloat()
    local fire=net.ReadFloat()
    local rate=net.ReadFloat()
    local travel=net.ReadFloat()
    local span=net.ReadFloat()
    local start=net.ReadFloat()
    local def=character(e)
    if not def then return end
    if paths[tag] and not traces[tag] then traces[tag]=include(paths[tag]) end
    local n=baseName(def)
    local previous=powers[e]
    if previous then remove(previous) end
    local v={received=CurTime(),ent=e,target=target,serial=serial,num=num,def=def,style=style,path=traces[tag],start=start,length=length,fire=fire,rate=rate,
        travel=travel,duration=fire+span,shot=projectile[n] or "man",pal=originalPal[n] and n or "any"}
    v.emitter,v.fx=net.ReadString(),net.ReadString()
    if v.fx=="spear" then v.duration=length end
    local slot=(def.template or def.g.."_"..def.n).."_"..num
    local phase=phases[slot]
    v.charge=phase and phase.charge
    local layer=beamLayers[slot]
    if layer and layer[7]==v.fx then v.layer=layer end
    v.unblockable=net.ReadBool()
    if style=="rush" then
        local run=net.ReadUInt(10)
        if run>0 then v.rushStart=run/(60*rate) end
    end
    local flashes=net.ReadUInt(5)
    if flashes>0 then
        v.flashes={}
        for i=1,flashes do
            v.flashes[i]={fire=fire+net.ReadUInt(8)/(60*rate),joint=net.ReadUInt(5)}
        end
    end
    local count=net.ReadUInt(6)
    if count>0 then
        v.volley={}
        for i=1,count do v.volley[i]=net.ReadFloat() end
    end
    if style=="rush" then
        v.contacts,v.volley=v.volley,nil
        if v.fx~="dynamite" then v.duration=math.max(v.duration,length) end
    end
    if style=="heal" or style=="absorb" then
        v.count,v.interval=net.ReadUInt(4),net.ReadUInt(8)
    end
    if net.ReadBool() then
        v.partner,v.partnerId=net.ReadEntity(),net.ReadString()
    end
    if net.BytesLeft()>0 and net.ReadBool() then
        v.preview=true
        local frame=net.ReadInt(17)
        if frame>=0 then v.frozen=frame/(60*rate) end
    end
    if def.g=="ps04" and v.fx=="rock" then
        v.model=ClientsideModel("models/ufe/support/ps04_rock.mdl",RENDERGROUP_TRANSLUCENT)
        if IsValid(v.model) then v.model:SetNoDraw(true) end
    elseif castModels[v.fx] then
        v.model=modelOf(castModels[v.fx])
    elseif v.fx=="slugger" then
        v.model=modelOf(def.g.."_sev_ef1") or modelOf("fe3_sev_ef1")
        if def.g=="fe0" and num==5 and previous and previous.fx=="slugger" then
            v.rebound=previous.impact or previous.aim
        end
    end
    if num==4 and (n=="rtai1" or n=="rtai2") then
        v.model=modelOf(n=="rtai1" and "fer_rtai1_inseki" or "fer_rtai2_tekkyu")
    elseif style=="burst" and not v.model then
        local id=({rk="fer_rk_ooiwa",rrk="fer_rk_ooiwa",bul="fer_bul_isi",gomo="fe3_ganseki",rgomo="fe3_ganseki"})[n]
        if id then v.model=modelOf(id) end
    end
    if style=="ring" and IsValid(target) and character(target) then
        v.ring=modelOf("fer_"..baseName(character(target)).."_ring")
    end
    if v.fx=="swing" and IsValid(target) then target.UFESwinger=e end
    powers[e]=v
end)

local rays=include("ufe/cl_rays.lua")(getmat,beam,sprite,light,joint,rayClock)
-- On the PS2 film models the fingertips point down local +X.
local function handShift(def,reach)
    return def.g=="ps04" and Vector(reach,0,0) or Vector(0,-reach,0)
end
local function muzzle(v)
    local e,d=v.ent,v.def
    local scale=e:GetModelScale()
    local cen=actorCenter(e,d)
    if d.muzzle then return d.muzzle(v,cen,joint) end
    local tips=d.castPoints and d.castPoints[v.num]
    if tips then
        if v.emitter=="barrels" then return joint(e,tips[2][1],cen) end
        local left=rays.nozzle(v,-1,cen)
        return tips[2] and (left+rays.nozzle(v,1,cen))*.5 or left
    end
    local head=cen+Vector(0,0,d.h*.23*scale)
    local n=baseName(d)
    local socket=v.emitter
    local forward=e:GetForward()
    local function palm(bone,reach)
        return joint(e,bone,cen,handShift(d,reach))
    end
    if v.fx=="cannon" or d.g=="fe3" and n=="vaki" and (socket=="left" or socket=="right") then
        if socket=="right" or socket=="left" then return rays.nozzle(v,socket=="left" and -1 or 1,cen) end
        return (rays.nozzle(v,-1,cen)+rays.nozzle(v,1,cen))*.5
    end
    if v.fx=="saw" and d.g=="ps04" then return palm(22,17) end
    if v.fx=="spear" or v.fx=="spark" or v.fx=="lance" then return palm(22,14) end
    if socket=="foot" then return joint(e,5,cen) end
    if tonumber(socket) then return joint(e,tonumber(socket),cen) end
    if n=="bem" and v.fx=="rubble" then return joint(e,0,cen)+(forward*55+Vector(0,0,13))*scale end
    if n=="ganq" then return joint(e,10,cen)+(forward*45+Vector(0,0,28))*scale end
    if n=="gata" then return joint(e,0,cen,v.fx=="haze" and Vector(0,158.25,181.11) or Vector(0,155,215)) end
    if n=="bul" then return cen+forward*d.r*scale end
    if v.fx=="ice" and (n=="tyrant" or n=="rtai1") then
        return joint(e,0,cen)+(forward*(n=="rtai1" and 63 or 42)+Vector(0,0,8))*scale
    end
    if v.fx=="vulcan" then return palm(socket:sub(1,1)=="L" and 18 or 22,23) end
    if socket=="cross" or socket=="reverse" then
        local hand=socket=="cross" and 22 or 18
        return LerpVector(.55,joint(e,hand-1,cen),palm(hand,18))+forward*7*scale
    elseif socket=="right" or socket=="left" then
        return palm(socket=="right" and 22 or 18,v.fx=="m87" and 26 or 19)
    elseif socket=="palms" or socket=="nostrils" or socket=="claws" or socket=="eyes" then
        return (rays.nozzle(v,-1,head)+rays.nozzle(v,1,head))*.5
    elseif socket=="hands" then
        return (palm(18,14)+palm(22,14))*.5+forward*5*scale
    elseif socket=="brow" then
        if n=="kj" then return joint(e,13,head)+forward*36*scale end
        if n=="zet" then return joint(e,14,head,Vector(0,13,22)) end
        return joint(e,14,head,Vector(0,22.4,15.8))+forward*3*scale
    elseif socket=="chest" then
        if v.fx=="timer" then return joint(e,10,cen,Vector(0,18.2,17.4)) end
        return joint(e,10,cen)+(forward*29+Vector(0,0,18))*scale
    elseif socket=="belt" then
        return joint(e,0,cen)+(forward*20+Vector(0,0,6))*scale
    elseif socket=="body" then
        if e.UFEId=="fe3_kj" and e.UFEParts and e:GetUFEMotion()==403 and IsValid(e.UFEParts[1]) then
            return joint(e.UFEParts[1],10,cen)+forward*24*scale
        end
        if v.fx=="feed" then return (joint(e,134,cen)+joint(e,139,cen))*.5 end
        if n=="rele" then return joint(e,79,cen,Vector(5.69,18.63,32.07)) end
        return joint(e,10,cen)+forward*math.min(d.r,60)*scale
    elseif socket=="spike" then
        if d.g=="fe3" then return joint(e,"extra_037",head,Vector(0,0,33)) end
        return joint(e,30,head,Vector(0,51.2,17.3))
    elseif socket=="mouth" then
        if n=="vaki" then return joint(e,30,head,Vector(0,-10,51)) end
        if n=="gb" then return (palm(18,22)+palm(22,22))*.5 end
        local jaw=joint(e,n=="rei" and 12 or 14,head)
        return jaw+forward*math.min(d.r*.68,49)*scale
    elseif socket=="saber" then
        return joint(e,"extra_025",palm(22,100),Vector(0,-100.4,0))
    elseif socket=="gun" then
        return joint(e,"extra_025",palm(22,19),Vector(0,0,44.2))
    end
    if d.g=="fe3" and n=="zof" then
        if v.num==3 then
            return LerpVector(.63,joint(e,21,cen),joint(e,22,cen))+e:GetForward()*5*scale
        end
        return joint(e,22,cen,Vector(0,-28,0))
    end
    if n=="zol" then
        local upper=joint(e,30,cen,Vector(0,-54.4,611.8))
        local lower=joint(e,31,cen,Vector(0,-25.6,303.5))
        return (upper+lower)*.5
    end
    if n=="bem" and v.num==2 then return joint(e,30,head,Vector(0,46.8,12.2)) end
    if n=="golz" and v.num==1 then return joint(e,14,head,Vector(0,22.85,26.36)) end
    if n=="rtai1" and v.num==4 then return cen+(Vector(0,0,520)-e:GetForward()*195)*scale end
    if n=="ganq" or n=="bem" or n=="bul" then return cen+e:GetForward()*d.r*scale end
    if d.hero or projectile[n] then
        local a,b=joint(e,18,cen),joint(e,22,cen)
        if a:Distance(b)<82*scale then return (a+b)*.5+e:GetForward()*6*scale end
        if (a-cen):Dot(e:GetForward())>(b-cen):Dot(e:GetForward()) then return a end
        return b
    end
    return joint(e,14,head)+e:GetForward()*math.min(55,d.r)*scale
end

local objects=include("ufe/cl_objects.lua")(getmat,beam,sprite,light,joint,showModel)
local strikes=include("ufe/cl_strikes.lua")(getmat,beam,sprite,light,joint,showModel,objects.wheel)
local clash=include("ufe/cl_clash.lua")(powers,muzzle,sprite,beam,light,getmat)
local function zoffy(v,origin,dest,seconds,key)
    local e=v.ent
    local s=e:GetModelScale()
    local a,b=v.fx=="m87" and (v.num==1 or v.def.g=="fe0" or v.def.template=="fe0_zof"),v.fx=="m87" and v.num==3 and v.def.g=="fe3"
    local white=Color(244,252,255)
    local blue=v.layer and rays.color(v) or Color(73,155,255)
    local elapsed=seconds-v.fire
    local f=elapsed*60*v.rate
    local arm=e:GetRight()
    local up=Vector(0,0,1)
    if elapsed<0 then
        local q=math.Clamp(1+f/(a and 128 or b and 13 or 38),0,1)
        if q<=0 then return end
        local size=(17+28*q+3*math.sin(3*f))*s*q^.36
        if a and f< -51 then
            local k=math.Clamp((-51-f)/16,0,1)
            local left=joint(e,18,origin,handShift(v.def,23))
            sprite("glow",left,size*k,size*k,blue)
            sprite("stars",left,size*.55*k,size*.55*k,white)
        elseif not a and not b then
            blue=Color(255,171,68)
            sprite("glow",joint(e,18,origin,handShift(v.def,24)),size,size,blue)
        end
        if not chargeFlash(v,origin,-f/60,s) then
            sprite("glow",origin,size*1.45,size*1.45,blue)
            sprite("stars",origin,size*.8,size*.8,white)
        end
        light(origin,blue,size*2,key,1.2)
        return
    end
    local fade=math.Clamp((v.duration-seconds)*v.rate*8,0,1)
    local travel=math.Clamp(elapsed/v.travel,0,1)
    local front=LerpVector(travel,origin,dest)
    if not a and not b then
        blue=Color(255,169,69)
        local left=joint(e,18,origin,handShift(v.def,27))
        for _,start in ipairs({left,origin}) do
            local tip=v.clash and front or start+(front-origin)
            if not rays.original(v,start,tip,f/60,blue,fade,s) then
                beam("fe3_zof_3_ef",start,tip,32*s*fade,white)
                beam("ray",start,tip,7*s*fade,blue)
            end
        end
    elseif not rays.original(v,origin,front,f/60,blue,fade,s) then
        local wide=(a and 32 or 21)*s*fade
        beam("ray",origin,front,wide*2.25,Color(47,103,255,125*fade))
        beam("ray",origin,front,wide,Color(76,178,255,205*fade))
        beam("ray",origin,front,wide*(a and .38 or .27),white)
        for i=-4,4 do
            local u=(i*1.75+f*.13)
            local offset=b and up*i*3.7*s or (up*math.sin(u)+arm*math.cos(u))*wide*.33
            local from=origin+offset*(b and 1 or .2)
            local tip=front+offset
            beam("ray",from,tip,(b and 3 or 1.9)*s*fade,Color(157,220,255,192*fade))
            local pos=(f*.041+i*.23)%1
            beam("ray",LerpVector(pos,from,tip),LerpVector(math.min(1,pos+.11),from,tip),2.2*s*fade,white)
        end
    end
    local size=(48+math.max(0,1-f/8)*32)*s*fade
    sprite("glow",origin,size*1.6,size*1.6,blue)
    sprite("stars",origin,size,size,white)
    sprite("glow",front,size*2.2,size*2.2,blue)
    sprite("spark_man",front,size*1.6,size*1.6,white)
    light(origin,blue,125*s*fade,key,1.55)
    light(front,blue,170*s*fade,key+4096)
end

-- The second emitter always belongs to the assisting NPC.
local function joinRay(v,time,goal)
    local e,m=v.ent,v.partner
    local scale=e:GetModelScale()
    local f=time*60*v.rate
    local cross=v.partnerId=="fe3_cos_f" or v.partnerId=="fe3_jus_c"
    if not IsValid(m) then return end
    local function emitter(actor,id)
        local p=actor:GetPos()+Vector(0,0,140*actor:GetModelScale())
        local l,r=joint(actor,18,p),joint(actor,22,p)
        if cross then
            local from,to=l,r
            if id=="fe3_cos_f" then from,to=r,l end
            return LerpVector(math.Clamp((f-328)/16,0,1),from,to)
        end
        return (l+r)*.5
    end
    local a,b=emitter(e,e.UFEId),emitter(m,v.partnerId)
    local since=(time-v.fire)*v.rate
    local w=math.Clamp(1+since*.86,0,1)*math.Clamp((v.duration-time)*v.rate*6,0,1)
    local first=Color(255,182,76,230*w)
    local second=cross and Color(103,196,255,237*w) or Color(255,74,38,230*w)
    if e.UFEId=="fe3_jus_c" then first,second=second,first end
    sprite("glow",b,95*w*scale,95*w*scale,second)
    sprite("stars",b,61*w*scale,61*w*scale,color_white)
    if since<0 then return a end
    local mid=(a+b)*.5
    local merge=mid+(goal-mid):GetNormalized()*math.min(mid:Distance(goal)*.65,math.max(86*scale,a:Distance(b)*.61))
    if (goal-a):Dot(goal-b)<0 then merge=goal end
    local function branch(p,col)
        local tip=LerpVector(math.Clamp(since*18,0,1),p,merge)
        beam("ray",p,tip,38*scale*w,col)
        beam("ray",p,tip,9*scale*w,Color(255,255,240,231*w))
    end
    branch(a,first)
    branch(b,second)
    return merge
end

local function recovery(v,time,goal)
    local e=v.ent
    local s=e:GetModelScale()
    local frame=time*60*v.rate
    local chest=actorCenter(e,v.def)
    local key=53000+e:EntIndex()%4096
    if v.style=="absorb" then
        local cold=Color(87,117,255)
        for i=1,v.count do
            local left=(v.fire-time)*60*v.rate+(i-1)*v.interval
            local radius=math.Clamp(left/31,0,1)
            if left>0 then
                local t=frame*.038+i*math.pi*2/v.count
                local p=chest+Vector(130*math.cos(t),130*math.sin(t),36+42*math.sin(2*t))*s*radius
                sprite("glow",p,85*s,101*s,cold)
                sprite("blaze_"..(math.floor(frame*.6+i)%16),p+Vector(0,0,10*s),52*s,76*s,Color(114,219,255,211))
                sprite("glow",p,21*s,26*s,color_white)
            elseif left>-11 then
                local w=(1+left/11)*175*s
                sprite("glow",chest,w,w,cold)
                light(chest,cold,w,key,1.4)
            end
        end
        return
    end
    local p=joint(e,22,chest)
    if character(v.target) then
        goal=joint(v.target,10,goal)
        goal=goal+(p-goal):GetNormalized()*(15*v.target:GetModelScale())
    end
    local t=math.Clamp(1+(time-v.fire)*v.rate/.93,0,1)
    local amp=math.Clamp(frame/37,0,1)*math.Clamp((v.length-time)*v.rate*2.7,0,1)
    local hit=LerpVector(t,p,goal)
    local c=Color(104,247,214,210*amp)
    sprite("glow",p,84*s,84*s,c)
    sprite("spark_cos",p,59*s,59*s,Color(255,236,158,211*amp))
    if t>0 then
        beam("ray",p,hit,23*s,c)
        beam("ray",p,hit,5*s,Color(255,245,198,211*amp))
        local scale=IsValid(v.target) and v.target:GetModelScale() or s
        local size=(t==1 and 159*scale or 69*s)*amp
        sprite("glow",hit,size,size,c)
        for i=1,9 do
            local a=frame*.09+2.4*i
            local pos=hit+Vector(math.cos(a),math.sin(a),((i*.27+frame*.012)%1-.5)*2.5)*size*.34
            sprite("stars",pos,16*scale,16*scale,Color(246,255,218,222*amp))
        end
        light(hit,c,135*scale,key,1.3*amp)
    end
end

-- The detachable mesh has a different pivot and axis order from track_014.
-- Keep its centre on the hand, then on the outgoing and returning paths.
local function slugger(v,origin,dest,seconds,c,key)
    local e=v.ent
    local window=rayClock.crest[e:GetUFEMotion()]
    if not window then return end
    v.slot=v.slot or e:FindBodygroupByName("crest")
    if v.slot<0 or e:GetBodygroup(v.slot)~=1 then return end
    local m=e:GetBoneMatrix(e:LookupBone("track_014"))
    if not m then return end
    local head=m*Vector(0,22,-7)
    local home=m:GetAngles()
    home:RotateAroundAxis(home:Right(),90)
    home:RotateAroundAxis(home:Forward(),-90)
    local s=e:GetModelScale()
    local frame=seconds*60*v.rate
    local age=seconds-v.fire
    local at,spin,blend
    if age<0 then
        if v.rebound and frame<window[1] then
            local t=frame/window[1]
            at,spin,blend=LerpVector(t,v.rebound,origin),720*t,1
        else
            blend=math.Clamp((frame-window[1])/5,0,1)
            at,spin=LerpVector(blend,head,origin),0
        end
    elseif age<v.travel then
        v.impact=v.impact or dest
        v.contact=v.impact
        local t=age/v.travel
        at,spin,blend=LerpVector(t,v.ignite,v.impact),900*t,1
    else
        local t=math.Clamp((age-v.travel)/(v.duration-v.fire-v.travel),0,1)
        -- Slow the last few frames so a late update cannot snap to the helmet.
        t=t+t*t*(1-t)
        local hit=v.impact or dest
        local arc=math.sin(t*math.pi)*math.min(145*s,hit:Distance(head)*.32)
        at=LerpVector(t,hit,head)+(e:GetRight()+Vector(0,0,.45))*arc
        spin,blend=900+1080*t,math.min(1,(1-t)*6)
        local q=(age-v.travel)*v.rate/.34
        if q<1 then
            sprite("expl_"..v.pal.."_"..math.floor(q*16),hit,135*s,135*s,Color(255,255,255,(1-q)*195))
        end
    end
    local angle=e:GetAngles()
    angle.y=angle.y+spin
    angle.r=90
    angle=LerpAngle(blend,home,angle)
    local size=1.35*s
    showModel(v.model,at+(angle:Forward()*1.15+angle:Up()*8.695)*size,angle,size,1)
    if age>=0 then
        sprite("glow",at,52*s,52*s,c)
        light(at,c,94*s,key,.6)
    end
end

local weaponScale={spark=2,spear=1.35,lance=1.15}
local function castObject(v,at,axis,progress,fade)
    local e,fx=v.ent,v.fx
    local s=e:GetModelScale()
    local up,right=Vector(0,0,1),e:GetRight()
    local angle=axis:Angle()
    if fx=="clone" then
        for i=-1,1,2 do
            local offset=right*i*math.sin(progress*math.pi)*112*s
            showModel(v.model,at+offset-up*(v.def.h*.57*s),angle,1.25*s,fade*.8)
        end
    elseif fx=="feather" and v.emitter=="22" then
        angle.p=angle.p+90
        showModel(v.model,at,angle,s,fade)
    elseif fx=="army" or fx=="feather" then
        for i=-2,2 do
            local side=math.sin(progress*math.pi)
            local offset=(right*46*i+up*(math.abs(i)%2*52-18))*s*side
            local face=Angle(angle.p,angle.y,i*22)
            if fx=="feather" then face.p=angle.p+90 end
            showModel(v.model,at+offset,face,s,fade)
        end
    elseif weaponScale[fx] then
        if fx=="spark" then angle.r=progress*720 end
        showModel(v.model,at,angle,s*weaponScale[fx],fade)
    elseif fx=="missile" or fx=="salvo" or fx=="hornshot" then
        showModel(v.model,at,angle,(fx=="hornshot" and 1.95 or 1.4)*s,fade)
    else
        local n=baseName(v.def)
        local size=n=="rtai1" and .14 or n=="rtai2" and 1.6 or n=="bul" and 3.2 or .72
        showModel(v.model,at,Angle(progress*210,progress*130,progress*65),size*s,fade)
    end
end

local function projectileFx(v,origin,dest,seconds,point,main,c,key)
    local e,fx=v.ent,v.fx
    local scale=e:GetModelScale()
    local since=seconds-v.fire
    local disc=v.style=="disc"
    local slash=objects.ultraSlash(v)
    local missile=fx=="missile" or fx=="salvo" or fx=="hornshot"
    local size=(slash and slash.width or fx=="zolbig" and 164 or fx=="zolsmall" and 82 or fx=="gatling" and 16 or fx=="barrage" and 22 or v.volley and 41 or disc and 96 or 87)*scale
    local up,right=Vector(0,0,1),e:GetRight()
    local claws=v.emitter=="claws" and v.style=="shot"
    local fullSalvo=fx=="salvo" and v.def.g=="fe3" and not v.volley
    local count=v.volley and #v.volley or fullSalvo and 4 or (claws or fx=="salvo") and 2 or 1
    if claws then size=size*.68 end
    local brightest
    for i=1,count do
        local age=since-(v.volley and v.volley[i] or 0)
        if age<0 then break end
        if age<v.travel then
            v.starts=v.starts or {}
            v.ends=v.ends or {}
            local start=v.starts[i]
            if not start then
                start=i==1 and v.ignite or origin
                if v.def.g=="fe3" and (fx=="salvo" or v.emitter=="nostrils") then
                    start=rays.nozzle(v,i%2==1 and -1 or 1,origin,fullSalvo and i>2)
                elseif fx=="salvo" then start=joint(e,i%2==1 and 22 or 18,origin,Vector(0,-23,0))
                elseif claws or v.emitter=="palms" then start=rays.nozzle(v,i%2==1 and 1 or -1,origin) end
                if fx=="vulcan" then start=joint(e,v.emitter:sub(i,i)=="L" and 18 or 22,origin,Vector(0,-23,0)) end
                if fx=="shell" or fx=="barrage" then start=joint(e,v.def.castPoints[v.num][i][1],origin) end
                local d=v.volley and character(v.target)
                v.ends[i]=d and rayClock.volleyGoal(actorCenter(e,v.def),dest,actorCenter(v.target,d),scale) or dest
                start,v.ends[i]=rayClock.launchPoint(v,start,v.ends[i])
                v.starts[i]=start
                if fx=="shell" then
                    local shell=EffectData()
                    shell:SetEntity(e)
                    shell:SetOrigin(start)
                    shell:SetStart(v.ends[i])
                    shell:SetScale(scale)
                    shell:SetMagnitude(v.travel*100)
                    util.Effect("ufe_cannon",shell)
                end
            end
            if fx=="shell" then return end
            local axis=(v.ends[i]-start):GetNormalized()
            local t=age/v.travel
            local at=LerpVector(t,start,v.ends[i])
            if point and fx=="" and start~=v.ends[i] then
                at=at+math.sin(t*math.pi)*(up*math.Clamp(point.z-110,-34,90)-right*math.Clamp(point.y,-70,70))*scale
            end
            if start==v.ends[i] then
                sprite("stars",at,size,size,main)
            elseif fx=="gatling" then
                local fade=math.max(0,1-t*1.7)
                if fade>0 then
                    local w=size*(1.3+2.4*t)
                    local ring=start+axis*size*(.4+t)
                    local flash=Color(255,228,162,255*fade)
                    render.SetMaterial(getmat("shock"))
                    render.DrawQuadEasy(ring,axis,w,w,flash,0)
                    render.DrawQuadEasy(ring,-axis,w,w,flash,0)
                    sprite("stars",start,w,w,flash)
                end
                sprite("glow",at,size*.85,size*.85,color_white)
            elseif missile then
                castObject(v,at,axis,t,1)
                local exhaust=at-axis*17*scale
                sprite("blaze_"..math.floor(t*12),exhaust,63*scale,59*scale,color_white)
                beam("beam_tail",exhaust,exhaust-axis*math.min(at:Distance(start),88*scale),15*scale,Color(255,180,92))
            elseif slash then
                objects.wheel(at,axis,size,seconds*v.rate*690,slash.tint,slash.texture)
            elseif disc and not v.model then
                local normal=fx=="vertical" and right or (up+right*(fx=="guillotine" and .65 or .27)):GetNormalized()
                local radius=size*1.23
                render.SetMaterial(getmat("beam_saw"))
                render.DrawQuadEasy(at,normal,radius,radius,main,seconds*810)
                render.DrawQuadEasy(at,-normal,radius,radius,main,-seconds*810)
                beam("beam_field",at-axis*size*.5,at+axis*size*.5,size*.115,color_white)
            elseif fx=="cannon" or fx=="zolbig" or fx=="zolsmall" then
                rays.orb(fx,at,size*1.18,age*v.rate,1)
            elseif objects.shot(v,at,axis,t,scale,main) then
                brightest=at
            elseif v.model then
                castObject(v,at,axis,t,1)
            elseif fx=="fireball" and v.def.n=="zet" then
                sprite("zet_orb",at,size*.9,size*.9,color_white)
                sprite("zet_orb",at,size*.52,size*.52,color_white)
            elseif fx=="fireball" or fx=="garnate" or fx=="delacium" or fx=="sun" then
                sprite("blaze_"..math.floor(t*9),at,size*1.25,size*1.25,color_white)
                sprite("stars",at,size*.8,size*.8,main)
            else
                sprite("shot_"..v.shot,at,size*1.18,size*.68,color_white)
            end
            if not missile and not slash then
                sprite("glow",at,size*1.3,size*1.3,main)
                local tail=math.min(at:Distance(start),size)
                beam("beam_tail",at,at-axis*tail,size*(disc and .21 or .4),main)
            end
            brightest=at
        elseif age-v.travel<.34/v.rate then
            local q=math.Clamp((age-v.travel)*v.rate/.34,0,.999)
            local w=(1.6+q)*size
            brightest=v.ends and v.ends[i] or dest
            sprite("expl_"..v.pal.."_"..math.floor(q*16),brightest,w,w,Color(255,255,255,(1-q)*210))
        end
    end
    if brightest then light(brightest,slash and slash.tint or c,size*1.8,key+4096) end
end

local function power(v,seconds)
    local e=v.ent
    if v.frozen then
        -- Keep the cast in the actor's local space while the physgun poses it.
        v.aim,v.ignite,v.axis,v.goal=nil,nil,nil,nil
    end
    if v.fx=="triple" then
        if not v.parts then
            v.parts={}
            for i,stage in ipairs({{"brow","emerium",48,beamLayers.fe3_sev_1},{"cross","spec",54,beamLayers.fe3_man_3},{"right","m87",53,beamLayers.fe3_zof_1}}) do
                local fire=v.fire+v.volley[i]
                v.parts[i]={ent=e,target=v.target,def=v.def,style="ray",num=1,emitter=stage[1],
                    fx=stage[2],layer=stage[4],rate=v.rate,length=v.length,fire=fire,travel=v.travel,
                    duration=fire+stage[3]/(60*v.rate),pal=v.pal,frozen=v.frozen}
            end
        end
        for _,p in ipairs(v.parts) do
            if seconds<=p.duration then
                if seconds>=p.fire-.92/v.rate then power(p,seconds) end
                break
            end
        end
        return
    end
    if v.fx=="bodyshock" then return rays.bodySpark(v,seconds,53000+e:EntIndex()%4096) end
    local scale=e:GetModelScale()
    local origin=muzzle(v)
    if v.fx=="saw" and v.def.g=="ps04" then
        -- Rest the rim on the hand and keep that same center at release.
        local disc=objects.ultraSlash(v)
        local grow=math.Clamp((seconds*v.rate*60-disc.frame)/disc.grow,0,1)
        origin=origin+Vector(0,0,disc.width*.4*grow*scale)
    end
    local n=baseName(v.def)
    local dir,right,up=e:GetForward(),e:GetRight(),Vector(0,0,1)
    local dest=actorCenter(e,v.def)+dir*460*scale
    if v.aim then dest=v.aim
    elseif not e:GetUFEAim():IsZero() then
        dest=e:GetUFEAim()
    elseif IsValid(v.target) then
        local df=character(v.target)
        dest=df and actorCenter(v.target,df) or v.target:WorldSpaceCenter()
    end
    if v.count then return recovery(v,seconds,dest) end
    local target=v.target
    if not v.unblockable and IsValid(target) and target.GetUFEBlockSource and target:GetUFEBlockSource()==e then
        local d=character(target)
        local shield=target:GetModelScale()
        dest=barrierPoint(target,d,shield)
        if not v.shieldT then
            v.shieldT=seconds
            v.shield=barrierModel(d)
        end
        local a=math.Clamp((seconds-v.shieldT)*5,0,1)*math.Clamp((v.duration-seconds)*9,0,1)
        local normal,side=target:GetForward(),target:GetRight()
        drawBarrier(v.shield,dest,target:GetAngles(),shield,.44*a)
        local blue=Color(76,191,255,160*a)
        render.SetMaterial(getmat("shock"))
        render.DrawQuadEasy(dest,normal,162*shield,162*shield,blue,seconds*35)
        render.DrawQuadEasy(dest,-normal,162*shield,162*shield,blue,-seconds*35)
        -- A luminous rim keeps the barrier readable from the side.
        render.SetMaterial(getmat("ray"))
        render.StartBeam(33)
        for j=0,32 do
            local t=j*math.pi/16
            render.AddBeam(dest+(side*math.cos(t)*76+up*math.sin(t)*92)*a*shield,5*shield,j/32,blue)
        end
        render.EndBeam()
        sprite("glow",dest,66*shield,158*shield,Color(59,164,255,98*a))
    elseif v.shieldT then
        if IsValid(v.shield) then v.shield:Remove() end
        v.shieldT=nil
    end
    if v.partnerId then origin=joinRay(v,seconds,dest) or origin end
    if v.fx=="key" and seconds>v.fire-.9/v.rate then
        local facing=(dest-origin):Angle()
        local alpha=math.Clamp((seconds-v.fire)*v.rate*6+5,0,1)*math.Clamp((v.duration-seconds)*v.rate*6,0,1)
        showModel(v.model,origin+facing:Forward()*49*scale,facing,scale,alpha)
        origin=origin+facing:Forward()*94*scale
    end
    if seconds>=v.fire then
        if v.rushStart and not v.aim then
            -- Only a confirmed collision sets the blast point. Never fire at a
            -- target that dodged or was behind a wall.
            dest=e:GetUFEAim()
            if dest:IsZero() then return end
        end
        if not v.aim then v.aim=dest v.ignite=origin end
        if v.clash then
            dest=clash.endpoint(v,origin,seconds)
        elseif not v.flashes and (v.style=="ray" or v.style=="arc") then
            if v.fx=="double" and v.volley and v.volley[2] and not v.second and seconds>=v.fire+v.volley[2] then
                v.second=true
                v.ignite=joint(e,18,origin,Vector(0,-19,0))
                v.axis=nil
            end
            origin=rayClock.source(v,origin)
            local contact,reach
            if not v.shieldT and seconds>=v.fire+v.travel and IsValid(target) then
                local d=character(target)
                if d then
                    contact=joint(target,10,actorCenter(target,d))
                    reach=math.max(d.r*1.5,d.h*.35)*target:GetModelScale()
                end
            end
            if not v.shieldT then dest=rayClock.endpoint(v,origin,dest,contact,reach) end
            local wall=util.TraceLine({start=origin,endpos=dest,filter={e,v.target,v.partner},mask=MASK_SOLID})
            if wall.Hit then dest=wall.HitPos end
            origin,dest=rayClock.launchPoint(v,origin,dest)
            v.contact=dest
        end
    end
    if v.def.drawPower then return v.def.drawPower(v,origin,dest,seconds,53000+e:EntIndex()%4096,light,joint,objects.wheel) end
    if v.fx=="m87" or v.fx=="zray" then
        return zoffy(v,origin,dest,seconds,53000+e:EntIndex()%4096)
    end
    local unit=math.Clamp(seconds/math.max(.01,v.length),0,1)
    local frame=v.path and math.min(seconds*60*v.rate,unit*v.path.length) or 0
    local rgb,rad=led(v,frame)
    rad=rad*scale
    local point=v.path and interpolate(v.path.trace,frame)
    local source=v.path and interpolate(v.path.light,frame)
    local main=rays.color(v,colorOf(v.def))
    local white=Color(255,255,255)
    local c=Color(math.max(main.r*.65,rgb.r),math.max(main.g*.65,rgb.g),math.max(main.b*.65,rgb.b))
    local key=53000+e:EntIndex()%4096
    if v.fx=="twin_slugger" then
        if seconds>=v.fire then
            local tint=Color(94,206,255,190)
            for id=109,113,4 do
                local pt=joint(e,id)
                if pt then
                    sprite("glow",pt,43*scale,43*scale,tint)
                    if v[id] and pt:Distance(v[id])<210*scale then beam("beam_tail",pt,v[id],9*scale,tint) end
                    v[id]=pt
                end
            end
        end
        return
    end
    if v.fx=="slugger" and IsValid(v.model) then return slugger(v,origin,dest,seconds,main,key) end
    if v.fx=="legend" or v.fx=="ultrakey" then return finisher(v,origin,seconds,key) end
    if v.flashes and seconds>=v.fire then
        local d=not v.shieldT and character(target)
        if d then dest=rayClock.volleyGoal(actorCenter(e,v.def),dest,actorCenter(target,d),scale) end
        return rays.flashes(v,origin,dest,seconds,main,key)
    end
    if v.fx=="wind" then
        -- The hurricane is aimed at the body lifted by this duet. Feet and
        -- the entity origin remain on the floor during the aerial clip.
        if not IsValid(target) or not target.GetUFEMotion or target:GetUFEMotion()~=932 then return end
        local f=seconds*60*v.rate
        if f<351 or f>=456 then return end
        local glow=math.Clamp((f-351)/21,0,1)*math.Clamp((456-f)/12,0,1)
        sprite("glow",origin,84*scale*glow,84*scale*glow,Color(129,208,255))
        light(origin,main,143*scale,key,glow)
        if seconds>=v.fire then
            local hit=joint(target,0,dest)
            local tip=LerpVector(math.min(1,(seconds-v.fire)/v.travel),origin,hit)
            v.axis=(hit-origin):GetNormalized()
            v.contact=hit
            rays.draw(v,origin,tip,seconds,glow,main,key)
        end
        return
    end
    if v.style=="rush" and v.fx~="dynamite" then
        return strikes(v,seconds,origin,dest,main,key)
    end
    if not v.rushStart and objects.special(v,origin,dest,seconds,main,key) then return end
    local lightAt=origin
    if v.emitter=="" and source and source:LengthSqr()>30 then
        lightAt=e:LocalToWorld(Vector(math.Clamp(source.x,-140,530),math.Clamp(source.y,-130,130),math.Clamp(source.z,22,280))*1.25*scale)
    end
    if seconds<v.fire then
        local pct=math.max(0,seconds/math.max(v.fire,.01))
        local left=(v.fire-seconds)*v.rate
        if v.fx=="zolbig" or v.fx=="zolsmall" then
            local t=math.Clamp((seconds*60*v.rate-12)/57,0,1)
            if v.fx=="zolbig" and t>0 then
                rays.orb(v.fx,origin,(61+116*t)*scale,seconds*v.rate,t)
                light(origin,main,277*scale,key,1.75*t)
            end
            return
        end
        if v.fx=="vulcan" or v.fx=="finger" or v.fx=="shell" or v.fx=="gatling" then return end
        local charging=v.fx~=""
        if charging and left>2.3 and (not v.rushStart or seconds<v.rushStart) then return end
        if charging then
            origin=rays.charge(v,origin,left,main)
            lightAt=origin
        end
        local amp=charging and math.Clamp(1-left/2.3,0,1)^1.65 or math.max(.06,pct^1.5)
        local s=(10+amp*((charging and 57 or 92)+7*math.sin(seconds*29)))*scale
        if v.style=="rush" and n~="gomo" and not v.rushStart then origin=actorCenter(e,v.def) end
        if (v.style=="ray" or v.style=="arc" or v.style=="shot") and rays.paired(v.emitter) then
            if v.emitter=="eyes" then s=s*.55 end
            for side=-1,1,2 do
                local tip=rays.nozzle(v,side,origin)
                if not chargeFlash(v,tip,left,scale*.7) then
                    sprite("glow",tip,s,s,main)
                    sprite("stars",tip,s*.68,s*.68,c)
                end
            end
            light(lightAt,main,rad*amp,key,1.7)
            return
        end
        local own=chargeFlash(v,origin,left,scale)
        if not own then
            sprite("glow",origin,s*1.6,s*1.6,main)
            sprite("stars",origin,s,s,c)
            sprite("spark_"..v.pal,origin,s*.64,s*.64,white)
        end
        if not own and pct>.18 then
            for j=1,10 do
                local a=j*2.4+seconds*3.2
                local frac=(seconds*1.8+j*.26)%1
                local offset=(up*math.sin(a)+right*math.cos(a)+dir*.27)*((1-frac)*98*scale)
                local w=(6+frac*12)*math.sin(frac*math.pi)*scale
                sprite("glow",origin+offset,w,w,c)
            end
        end
        light(lightAt,charging and main or rgb,rad*amp,key,1.7)
        return
    end
    local since=seconds-v.fire
    local span=math.max(.25,v.duration-v.fire)
    local t=math.Clamp(since/span,0,1)
    local intensity=math.Clamp((1-t)*7.5,0,1)
    local delta=dest-origin
    if v.second then since=since-v.volley[2] end
    local speed=v.travel==0 and 1 or math.Clamp(since/v.travel,0,1)
    local endpos=origin+delta*speed
    local opacity=255*intensity
    main.a=opacity c.a=opacity white.a=opacity
    if v.style=="ray" or v.style=="arc" then
        if speed>0 then rays.draw(v,origin,endpos,seconds,intensity,main,key) end
    elseif v.style=="capsule" then
        local at=LerpVector(speed,v.ignite,e:GetPos()+Vector(0,0,27*scale))
        sprite("glow",at,82*scale,82*scale,Color(100,245,184))
    elseif v.style=="ring" then
        local at=LerpVector(speed,v.ignite,dest)
        if v.fx=="chainring" then
            render.SetMaterial(getmat("beam_chain"))
            render.DrawBeam(origin,at,11*scale,0,origin:Distance(at)/(29*scale),white)
        end
        local df=IsValid(v.target) and character(v.target)
        local ringScale=df and v.target:GetModelScale() or scale
        local size=(df and df.r+30 or 66)*ringScale
        local lift=math.sin(speed*math.pi)*24
        if speed>=1 and IsValid(v.ring) and df then
            showModel(v.ring,v.target:GetPos(),v.target:GetAngles(),1.35*ringScale,.9*intensity,"ufe/fx/ring"..(1+math.floor(seconds*18)%6))
        end
        for i=-1,1 do
            local z=lift+i*math.min(32,8+speed*28)
            local last
            for k=0,24 do
                local angle=k*math.pi/12
                local pt=at+Vector(math.cos(angle)*size,math.sin(angle)*size,(z+math.sin(angle*2+seconds*8)*6)*ringScale)
                if last then beam("ray",last,pt,5*intensity*ringScale,c) end
                last=pt
            end
        end
        light(at,c,139*intensity*ringScale,key+4096)
    elseif v.style=="upgrade" then
        local at=actorCenter(e,v.def)
        for i=0,3 do
            local phase=(i*.25+t*2)%1
            local pos=at+up*(phase-.5)*v.def.h*scale
            local size=(142+36*math.sin(phase*math.pi))*scale
            render.SetMaterial(getmat(v.fx=="mimic" and "beam_saw" or "shock"))
            for sign=-1,1,2 do render.DrawQuadEasy(pos,up*sign,size,size,c,seconds*135) end
        end
        sprite("glow",at,295*intensity*scale,295*intensity*scale,c)
        light(at,white,240*intensity*scale,key)
    elseif v.fx=="chain" then
        local tip=LerpVector(speed,v.ignite,dest)
        render.SetMaterial(getmat("beam_chain"))
        render.DrawBeam(origin,tip,13*scale,0,origin:Distance(tip)/(34*scale),white)
        sprite("stars",tip,38*scale,38*scale,c)
    elseif rays.area(v,origin,dest,since,intensity,main,key) then
        light(origin,main,rad*intensity,key,1.6)
        return
    else
        projectileFx(v,origin,dest,seconds,point,main,c,key)
    end
    light(lightAt,main,rad*intensity,key,1.9)
end

local function appear(e,t,growing)
    local h=roster[e.UFEId].h*e:GetModelScale()
    local base=e:GetPos()
    local center=base+up*(h*.51)
    local fade=math.min(1,(1-t)*1.75)
    local hot=math.max(0,1-math.abs(t-.26)*2.1)
    local c=growing and Color(255,162,76,180*fade) or Color(105,206,255,223*fade)
    local white=Color(255,249,208,250*hot)
    local front=center+(EyePos()-center):GetNormalized()*h*.18
    sprite("glow",front,h*1.06,h*1.66,c)
    sprite("flash",front,h*(.25+hot),h*1.92,white)
    local radius=h*(.14+.36*t)
    for i=1,8 do
        local a=t*3.6+i*math.pi*.25
        local ray=base+Vector(math.cos(a),math.sin(a),0)*radius
        local z=h*((i*.29+t*.98)%1)
        beam("beam_core",ray+up*z,ray+up*(z+h*.24),h*.016,c)
        sprite("stars",ray+up*z,h*.07,h*.07,white)
    end
    render.SetMaterial(getmat("shock"))
    render.DrawQuadEasy(base+up*h*.012,up,radius*3,radius*3,c,t*155)
    light(center,c,h*1.41,32000+e:EntIndex(),3.1*fade)
end

hook.Add("PostDrawTranslucentRenderables","ufe_duel_fx",function(depth, sky)
    if depth or sky or colors.inPreview then return end
    local now=CurTime()
    glowBodies(now)
    for e in pairs(visibleActors) do
        if IsValid(e) then
            if e.UFEArrivalPhase then appear(e,e.UFEArrivalPhase)
            elseif roster[e.UFEId].n=="sev" then
                local age=now-e:GetNWFloat("UFESevenRise",-10)
                local duration=e:GetNWFloat("UFESevenLight",1.4)
                if age>=0 and age<duration then appear(e,age/duration,true) end
            end
            if not e.UFEArrivalPhase or e.UFEArrivalPhase>.22 then groundShade(e) end
            sharing(e,now)
            local id=e:GetUFEMotion()
            if id==901 or id==904 or id==905 or id==906 or e.UFEWake then flightWake(e,now,colorOf(roster[e.UFEId])) end
            -- Slice Hand switches to a throw sequence on PSP. Track the hand
            -- by pose so both variants also pause during the impact.
            if e.UFEId=="fe3_jack" and id==466 or e.UFEId=="fe0_jack" and id==192 then
                local delta=id==466 and e:GetCycle()*503-318 or e:GetCycle()*433-250
                local a=math.Clamp(1-math.abs(delta)/19,0,1)
                if a>0 then
                    local s=e:GetModelScale()
                    local hand=joint(e,22,nil,Vector(0,-21,0))
                    local wrist=joint(e,22)
                    if hand and wrist then
                        beam("beam_core",wrist,hand,12*s,Color(224,248,255,240*a))
                        sprite("glow",hand,63*s,56*s,Color(109,206,255,205*a))
                        sprite("stars",hand,31*s,39*s,Color(250,255,255,255*a*a))
                    end
                end
            end
            if (e.UFEId=="fe0_ace" or e.UFEId=="fe3_ace") and e:Health()>0 and
                (e:GetNWFloat("UFEFlashEnd",0)>now or e.UFEId=="fe0_ace" and id==70 and e:GetCycle()>=66/136
                 or e.UFEId=="fe3_ace" and id==460 and e:GetCycle()>=66/122) then
                local width=(51+7*math.sin(now*25))*e:GetModelScale()
                local c=Color(255,193,75,203)
                for bone=18,22,4 do
                    local at=joint(e,bone,nil,Vector(0,-13,0))
                    if at then
                        sprite("glow",at,width*1.45,width*1.45,c)
                        sprite("stars",at,width,width,color_white)
                    end
                end
            end
        end
        visibleActors[e]=nil
    end
    for e,v in pairs(powers) do
        if IsValid(e) and not v.frozen then
            if e:GetNWBool("ufe_still") then
                v.still=v.still or now
            elseif v.still then
                local dt=now-v.still
                v.start,v.still=v.start+dt,nil
            end
        end
        local t=v.frozen or (v.still or now)-v.start
        local changed=IsValid(e) and e:GetUFEActionSerial()%65536~=v.serial
        if IsValid(e) and not changed then
            v.seen=true
            if not v.frozen then t=rayClock.time(v,t,e:GetCycle()) end
            if v.clash then t=clash.time(v,now,t) end
            v.age=t-v.fire
            -- Keep drawing at the socket until the replicated bodygroup returns.
            if v.fx=="slugger" and v.slot and v.slot>=0 and e:GetBodygroup(v.slot)==1 then
                t=math.min(t,v.duration)
            end
        end
        if not IsValid(e) or t>v.duration or (changed and (v.seen or now-v.received>.5)) then
            remove(v)
            powers[e]=nil
        elseif not changed and t>=0 and EyePos():DistToSqr(e:GetPos())<(4500*math.max(1,e:GetModelScale()))^2 then power(v,t) end
    end
    -- Resolve the current frame's beam endpoint before placing hit flashes.
    for i=#events,1,-1 do
        local v=events[i]
        local t=(now-v.start)/v.time
        if t>=1 then remove(v) table.remove(events,i)
        elseif t>=0 and EyePos():DistToSqr(v.origin)<(4500*math.max(1,v.scale))^2 then impact(v,t) end
    end
end)

hook.Add("PostCleanupMap","ufe_duel_clean",function()
    for _,q in pairs(events)do remove(q)end
    for _,q in pairs(powers)do remove(q)end
    events,powers={},{}
end)
end
