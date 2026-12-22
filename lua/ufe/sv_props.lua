-- Sample the moving soles independently of the NPC's upright locomotion hull.
local soles=include("ufe/soles.lua")
local footing=include("ufe/sole.lua")
local types={prop_physics=true,prop_physics_multiplayer=true,prop_physics_override=true,gmod_dynamite=true}
local up=Vector(0,0,1)
local function movable(prop,now)
    if not types[prop:GetClass()] or now<(prop.UFEKicked or 0) or not prop:IsSolid()
        or IsValid(prop:GetParent()) or prop:IsPlayerHolding() then return end
    local phys=prop:GetPhysicsObject()
    if IsValid(phys) and phys:IsMotionEnabled() and not phys:HasGameFlag(FVPHYSICS_PLAYER_HELD)
        and not constraint.HasConstraints(prop) then return phys end
end

local function touch(e,b,phys,at,travel,dt,now)
    local point=b:WorldSpaceCenter()
    if util.TraceLine({start=at,endpos=point,mask=MASK_SOLID_BRUSHONLY}).Hit then return end
    b.UFEKicked=now+.55
    b.UFENextRattle=now+.46
    if b:GetClass()=="gmod_dynamite" then
        b:Explode(0,e)
        return
    end
    local s=e.UFESize
    local mass=math.max(1,phys:GetMass())
    local speed=math.min(900,100*math.sqrt(s)+travel:Length()/dt*.21)*math.min(1,(55/mass)^.63)
    local dir=Vector(travel.x,travel.y,0)
    if dir:LengthSqr()<s*s then dir=point-e:GetPos() dir.z=0 end
    local impulse=(dir:GetNormalized()+up*.43)*(mass*speed)
    if b:Health()>0 then
        -- Let breakable props handle their own damage and explosion settings.
        local dmg=DamageInfo()
        dmg:SetAttacker(e)
        dmg:SetInflictor(e)
        dmg:SetDamageType(DMG_CRUSH)
        dmg:SetDamage(math.min(320,24*s+speed*.08))
        dmg:SetDamagePosition(at)
        dmg:SetDamageForce(impulse)
        b:TakeDamageInfo(dmg)
    end
    if IsValid(b) and IsValid(phys) and phys:IsMotionEnabled() then
        phys:Wake()
        phys:ApplyForceOffset(impulse,point+(b:NearestPoint(at)-point)*.28)
    end
end

local function sweep(e,props,a,b,r,dt,now)
    local v=b-a
    local len=v:LengthSqr()
    if len>(108*e.UFESize)^2 then return end
    for prop,phys in pairs(props) do
        if IsValid(prop) then
            local center=prop:WorldSpaceCenter()
            local t=len>0 and math.Clamp((center-a):Dot(v)/len,0,1) or 1
            local p=a+v*t
            local nearest=prop:NearestPoint(p)
            if nearest:DistToSqr(p)<=r*r then
                -- NearestPoint only knows the box. Check the actual solid so
                -- the empty corners of barrels, ramps, etc. don't register.
                local tr=util.TraceLine({start=p,endpos=center,filter={prop},whitelist=true,mask=MASK_SOLID})
                if tr.Entity==prop and (tr.StartSolid or tr.HitPos:DistToSqr(p)<=r*r) then
                    touch(e,prop,phys,p,v,dt,now)
                    props[prop]=nil
                end
            end
        end
    end
end

return function(e,now)
    local s=e.UFESize
    local profile=soles[e.UFEId]
    if not profile or s<=1 or e.UFEViewing or e.UFEDead or e.UFEAway or e.UFECompact
        or e.UFEState=="idle" or e.UFEState=="rest" or e.UFEState=="preview" then
        e.UFEFootTrace=nil
        return
    end
    local prev=e.UFEFootTrace
    if prev and now-prev.time<.032 then return end
    local base=e:GetPos()
    local extent=Vector(208,208,45)*s
    local props
    for _,b in ipairs(ents.FindInBox(base-extent,base+extent+up*e.UFEDef.h)) do
        local phys=movable(b,now)
        if phys then
            props=props or {}
            props[b]=phys
        end
    end
    local dt=prev and now-prev.time or .045
    local frame={time=now,profile=profile,scale=s}
    e.UFEFootTrace=frame
    if not props then return end
    if dt>.12 or prev and (prev.scale~=s or prev.profile~=profile) then prev=nil end
    local i=0
    for _,leg in ipairs(profile) do
        local ankle=leg[1]>=0 and e:UFEBone(leg[1])
        local offset=vector_origin
        if ankle and ankle.z>=base.z and ankle.z<base.z+35*s then
            local toe=leg[2]>=0 and e:UFEBone(leg[2]) or ankle
            offset=footing(e,ankle,toe-ankle,base,s)*math.min(1,(35-(ankle.z-base.z)/s)/11)
        end
        for _,pad in ipairs(leg[3]) do
            i=i+1
            local pos=pad[5]<0 and base+up*(pad[3]*s) or e:UFEBone(pad[5],Vector(pad[1],pad[2],pad[3]))
            if pos then
                pos=pos+offset
                frame[i]=pos
                sweep(e,props,prev and prev[i] or pos,pos,pad[4]*s,dt,now)
            end
        end
    end
end
