-- Plant the two articulated legs independently. Source keeps a NextBot's
-- collision hull level even when only its uphill edge touches the floor.
local up=Vector(0,0,1)
local footing=include("ufe/sole.lua")
local function rotation(from,to,origin,goal)
    local axis=from:Cross(to)
    local a=Angle()
    if axis:LengthSqr()>1e-12 then
        a:RotateAroundAxis(axis:GetNormalized(),math.deg(math.atan2(axis:Length(),from:Dot(to))))
    end
    local m=Matrix()
    m:SetAngles(a)
    m:SetTranslation(goal-m*origin)
    return m
end

-- Filter the world-space floor height, never the character's own stride.
-- Bone setup can run several times for shadows and the main view.
local function levelAt(e,key,z,s)
    local now=CurTime()
    e.UFEFloor=e.UFEFloor or {}
    local prev=e.UFEFloor[key]
    if not prev then
        prev={}
        e.UFEFloor[key]=prev
    elseif now-prev.time<.18 and math.abs(z-prev.z)<58*s then
        local t=math.max(0,now-prev.time)
        local delta=(z-prev.z)*(1-math.exp(-t*24))
        z=prev.z+math.Clamp(delta,-275*s*t,275*s*t)
    end
    prev.time,prev.z=now,z
    return z
end

local function contact(e,foot,toe,base,s)
    local ankle=e:GetBoneMatrix(foot)
    if not ankle then return end
    local p=ankle:GetTranslation()
    local h=(p.z-base.z)/s
    if h<0 or h>=35 then return end
    local pos=Vector(p.x,p.y,base.z)
    local probe={start=pos+up*(40*s),endpos=pos-up*(60*s),mask=MASK_SOLID,filter=e}
    local tip=toe and e:GetBoneMatrix(toe)
    local t=tip and tip:GetTranslation()-p or vector_origin
    local shift=vector_origin
    if s>1 then
        local now=CurTime()
        local target=footing(e,pos,t,base,s)
        e.UFESoleShift=e.UFESoleShift or {}
        local prev=e.UFESoleShift[foot]
        if prev and now-prev.time<.16 then
            target=LerpVector(1-math.exp(-28*(now-prev.time)),prev.pos,target)
        end
        e.UFESoleShift[foot]={time=now,pos=target}
        shift=target*math.min(1,(35-h)/11)
        probe.start,probe.endpos=probe.start+shift,probe.endpos+shift
        probe.mask=MASK_SOLID_BRUSHONLY
    end
    local margin=11*s
    probe.mins=Vector(math.min(0,t.x)-margin,math.min(0,t.y)-margin,0)
    probe.maxs=Vector(math.max(0,t.x)+margin,math.max(0,t.y)+margin,1)
    local tr=util.TraceHull(probe)
    if tr.Hit and tr.HitNormal.z<.999 then tr=util.TraceLine(probe) end
    if tr.StartSolid or not tr.Hit or tr.HitNormal.z<.72 then return end
    local obj=tr.Entity
    if IsValid(obj) and (obj:IsPlayer() or obj:IsNPC() or obj:IsNextBot()) then return end
    local weight=math.min(1,(35-h)/11)
    local height=levelAt(e,foot,tr.HitPos.z,s)-base.z+h*s*(1/tr.HitNormal.z-1)
    return {foot=foot,p=p,goal=p+shift+up*(math.Clamp(height,-56*s,30*s)*weight),moved=shift:LengthSqr()>.01*s*s,
        normal=LerpVector(weight,up,tr.HitNormal),offset=height}
end

local function limb(e,v)
    if not v then return end
    local knee=e:GetBoneParent(v.foot)
    local hip=knee>=0 and e:GetBoneParent(knee)
    if not hip or hip<0 then return end
    local mk,ma=e:GetBoneMatrix(knee),e:GetBoneMatrix(hip)
    if not mk or not ma then return end
    local k,a,p=mk:GetTranslation(),ma:GetTranslation(),v.p
    if a.z<=p.z then return end
    local l,r=a:Distance(k),k:Distance(p)
    local reach=math.sqrt(math.max(0,(l+r)^2-(a.x-v.goal.x)^2-(a.y-v.goal.y)^2))
    v.hip,v.knee,v.a,v.k,v.l,v.r=hip,knee,a,k,l,r
    v.drop=v.goal.z+reach-a.z
    return v
end

local function solve(e,leg,shift,changes)
    local start=leg.a+shift
    local delta=leg.goal-start
    local dist=delta:Length()
    if dist<math.max(.001,math.abs(leg.l-leg.r)) then return end
    local dir=delta/dist
    local along=(leg.l^2-leg.r^2+dist^2)/(2*dist)
    local bend=math.sqrt(math.max(0,leg.l^2-along^2))
    local thigh=leg.k-leg.a
    local line=(leg.p-leg.a):GetNormalized()
    local pole=thigh-line*line:Dot(thigh)
    if pole:LengthSqr()<.01 then pole=e:GetForward() end
    local joint=start+dir*along+(pole-dir*dir:Dot(pole)):GetNormalized()*bend
    changes[leg.hip]=rotation(thigh,joint-start,leg.a,start)
    changes[leg.knee]=rotation(leg.p-leg.k,leg.goal-joint,leg.k,joint)
    changes[leg.foot]=rotation(up,leg.normal,leg.p,leg.goal)
end

-- Some stationary clips advance a full stride inside the model. Keep the
-- natural sway and height, including while Source blends back to idle.
local function holdRoot(e,count)
    local held=e:GetUFEHoldRoot()
    if not held and (e.UFEHoldUntil or 0)<=CurTime() then return end
    local root=e:LookupBone("track_000")
    local m=root and e:GetBoneMatrix(root)
    if not m then return end
    local offset=m:GetTranslation()-e:GetPos()-e:GetUFEDisplacement()
    offset.z=0
    local distance,limit=offset:Length(),5*e:GetModelScale()
    if distance<=limit then e.UFEHoldUntil=nil return end
    if held then e.UFEHoldUntil=CurTime()+.21 end
    local shift=offset*(1-limit/distance)
    for i=0,count-1 do
        if e:GetBoneName(i)~="__INVALIDBONE__" then
            local bone=e:GetBoneMatrix(i)
            if bone then
                bone:SetTranslation(bone:GetTranslation()-shift)
                e:SetBoneMatrix(i,bone)
            end
        end
    end
end

return function(e,count)
    holdRoot(e,count)
    if e:WaterLevel()>0 then return end
    local s=e:GetModelScale()
    local base=e:GetPos()+e:GetUFEDisplacement()
    if EyePos():DistToSqr(base)>(2400*s)^2 then return end
    local left,right=e:LookupBone("track_005"),e:LookupBone("track_008")
    if not left or not right or not e:LookupBone("track_004") then return end
    local a=contact(e,left,e:LookupBone("track_006"),base,s)
    local b=contact(e,right,e:LookupBone("track_009"),base,s)
    if not a and not b then return end
    local function level(v)
        return not v or (not v.moved and math.abs(v.offset)<2.1*s and v.normal.z>.998)
    end
    if level(a) and level(b) and math.abs(levelAt(e,-1,base.z,s)-base.z)<.22*s then return end
    a,b=limb(e,a),limb(e,b)
    if not a and not b then return end
    local reach=base.z+math.min(a and a.drop or math.huge,b and b.drop or math.huge)
    local z=levelAt(e,-1,math.min(base.z,reach),s)
    local shift=up*(math.min(z,reach)-base.z)
    local changes={}
    if a then solve(e,a,shift,changes) end
    if b then solve(e,b,shift,changes) end
    -- Carry each change to toes and any other bones bound to that limb.
    for i=0,count-1 do
        local change=changes[i] or changes[e:GetBoneParent(i)]
        changes[i]=change
        if e:GetBoneName(i)~="__INVALIDBONE__" then
            local m=e:GetBoneMatrix(i)
            if m then
                if change then m=change*m else m:SetTranslation(m:GetTranslation()+shift) end
                e:SetBoneMatrix(i,m)
            end
        end
    end
end
