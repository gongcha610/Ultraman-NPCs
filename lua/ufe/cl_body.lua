-- Ragdolls use unlit eyes and timers baked into the model. The last part
-- of a successful revival blends only those materials back to their lit state.
return function(joint,sprite,beam,light,bodyFade,colors)
local visible={}
local function fit(skin,num)
    local b=skin.UFEProxy
    if not IsValid(b) then return end
    local links=skin.UFELinks
    if not links then
        links={}
        for j=0,num-1 do
            local parent=skin:GetBoneParent(j)
            local bind=parent>=0 and skin:GetBoneMatrix(parent)
            local m=skin:GetBoneMatrix(j)
            if bind and m then links[j]=bind:GetInverse()*m end
        end
        skin.UFELinks=links
    end
    local pose={}
    for j=0,num-1 do
        local parent=skin:GetBoneParent(j)
        if links[j] and pose[parent] then pose[j]=pose[parent]*links[j] end
        local id=skin.UFEMap[j]
        if id then
            local p=b:GetBoneMatrix(id)
            if p then
                -- Follow the proxy's joint angles, keeping this mesh's own
                -- link lengths even when physics pulls the wrist out of place.
                if pose[j] then p:SetTranslation(pose[j]:GetTranslation()) end
                p:SetScale(skin.UFEFactor)
                pose[j]=p
            end
        end
    end
    for j,m in pairs(pose) do skin:SetBoneMatrix(j,m) end
end

local function custom(b,key,s)
    local model=b.UFESkin
    if not IsValid(model) then
        model=ClientsideModel("models/ufe/bodies/"..key.."_100.mdl",RENDERGROUP_OPAQUE)
        if not IsValid(model) then return end
        model:SetNoDraw(true)
        model:SetModelScale(s,0)
        model:SetupBones()
        model.UFEFactor=Vector(s,s,s)
        model.UFEMap={}
        for _,q in ipairs({0,10,14,2,7,8,3,4,5,16,17,18,20,21,22}) do
            local name=string.format("track_%03d",q)
            local id=model:LookupBone(name)
            if id then model.UFEMap[id]=b:LookupBone(name) end
        end
        model.UFEProxy=b
        model:AddCallback("BuildBonePositions",fit)
        b.UFESkin=model
        b:CallOnRemove("ufe_skin",function() if IsValid(model) then model:Remove() end end)
    end
    b:SetupBones()
    model:SetPos(b:GetPos())
    model:InvalidateBoneCache()
    model:SetupBones()
    return model
end

local function poseTime(b,now)
    local pause=b:GetNWFloat("UFEBodyPaused",0)
    return pause>0 and pause or now
end

local function draw(b,flags)
    local id=b:GetNWString("UFEBody","")
    if id=="" then b:DrawModel(flags) return end
    local now=poseTime(b,CurTime())
    local left=b:GetNWFloat("UFEBodyUntil",0)-now
    local flash=b:GetNWFloat("UFERevive",0)
    local s=b:GetNWFloat("UFEBodyScale",1)
    local model=custom(b,id,s)
    if not IsValid(model) then return end
    local alpha=render.GetBlend()
    if left>0 and left<1.35 then render.SetBlend(alpha*math.min(1,left/1.12)) end
    local relight=s<1
    if relight then colors.scaledLight(model,joint(model,10,b:WorldSpaceCenter())) end
    local painted=colors.bind(model,id,b:GetNWString("UFESkin",""),true)
    model:DrawModel(flags)
    if flash>0 then
        if not b.UFELit then
            b.UFELit={}
            for slot,path in ipairs(model:GetMaterials()) do
                if path:sub(-4)=="_off" then b.UFELit[slot-1]=Material(path:sub(1,-5)) end
            end
        end
        for slot,mat in pairs(b.UFELit) do render.MaterialOverrideByIndex(slot,mat) end
        render.SetBlend(alpha*math.Clamp((now-flash)/1.04,0,1))
        model:DrawModel(flags)
        for slot in pairs(b.UFELit) do render.MaterialOverrideByIndex(slot,nil) end
    end
    colors.clear(painted)
    if relight then render.SuppressEngineLighting(false) end
    render.SetBlend(alpha)
    if flash>0 or left>0 and left<1.35 then visible[b]=model end
end

local function attach(b)
    if IsValid(b) and b:GetClass()=="prop_ragdoll" and string.StartWith(b:GetModel() or "","models/ufe/bodies/") then
        b.RenderOverride=draw
    end
end
hook.Add("NetworkEntityCreated","ufe_body",attach)
for _,b in ipairs(ents.FindByClass("prop_ragdoll")) do attach(b) end

local function surface(e,s)
    local p=e:WorldSpaceCenter()
    local chest=LerpVector(.28,joint(e,11,p),joint(e,10,p))
    local dir=(joint(e,16,p)-joint(e,20,p)):Cross(joint(e,11,p)-joint(e,10,p))
    return chest+dir:GetNormalized()*(24*s)
end
local function glow(now)
    for b,model in pairs(visible) do
        if IsValid(b) and IsValid(model) then
            local at=poseTime(b,now)
            local left=b:GetNWFloat("UFEBodyUntil",0)-at
            local start=b:GetNWFloat("UFERevive",0)
            local s=b:GetNWFloat("UFEBodyScale",1)
            if left>0 and left<1.35 then bodyFade(model,left,s) end
            if start>0 then
                local f=math.Clamp(at-start,0,1)
                local p=surface(model,s)
                local head=joint(model,14,p)
                local eye=head+(EyePos()-head):GetNormalized()*(18*s)
                sprite("glow",p,95*s*f,95*s*f,Color(113,218,255,205*f))
                sprite("glow",eye,64*s*f,44*s*f,Color(255,228,158,145*f*f))
                light(p,Color(103,211,255),138*s,30600+b:EntIndex(),1.7*f)
            end
        end
        visible[b]=nil
    end
end

local function sharing(e,now)
    local small=e:GetNWEntity("UFEScaleAlly")
    if IsValid(small) then
        local t=math.Clamp((now-e:GetNWFloat("UFEScaleTime"))/1.18,0,1)
        local p=joint(e,22,e:WorldSpaceCenter(),Vector(0,-12,0))
        local q=LerpVector(math.min(t*3.2,1),p,small:WorldSpaceCenter())
        local alpha=math.sin(t*math.pi)
        local width=e:GetModelScale()*alpha
        local c=Color(165,120,255,210*alpha)
        beam("ray",p,q,12*width,c)
        beam("ray",p,q,3*width,Color(215,247,255,240*alpha))
        sprite("glow",q,110*width,110*width,c)
    end
    local ally=e:GetNWEntity("UFEGiving")
    if not IsValid(ally) then return end
    local id=e:GetUFEMotion()
    if id~=907 and id~=909 and id~=950 then return end
    local n=id==909 and 358 or 198
    local frame=e:GetCycle()*n
    if frame<39 then return end
    local s=e:GetModelScale()
    local to=ally:GetNWFloat("UFEBodyScale",ally:GetModelScale())
    local factor=math.Clamp((frame-39)/24,0,1)*math.Clamp((n-30-frame)/24,0,1)
    local p=joint(e,22,e:WorldSpaceCenter(),Vector(0,-18,0))
    local target=surface(IsValid(ally.UFESkin) and ally.UFESkin or ally,to)
    local t=math.Clamp((frame-64)/24,0,1)
    local hit=LerpVector(t,p,target)
    local c=Color(90,220,252,194*factor)
    local gold=Color(255,241,163,210*factor)
    local w=(63+8*math.cos(now*13))*s*factor
    sprite("glow",p,w,w,c)
    sprite("stars",p,w*.82,w*.82,gold)
    if t>0 then
        local width=math.sqrt(s*to)
        beam("ray",p,hit,19*width,c)
        beam("ray",p,hit,4*width,gold)
        for i=0,5 do
            local f=(now*1.15+i/6)%1
            local at=LerpVector(f,p,hit)
            sprite("stars",at,19*width,19*width,gold)
        end
        sprite("glow",hit,84*to,84*to,c)
        light(hit,c,117*to,31800+e:EntIndex(),1.4*factor)
    end
end
return glow,sharing
end
