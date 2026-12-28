-- Sample animated contacts independently of the upright locomotion hull.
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
    if len>(108*e.UFESize)^2 or len<(10*dt*e.UFESize)^2 then return end
    for prop,phys in pairs(props) do
        if not phys and prop==e.UFETarget and IsValid(prop) and prop:GetClass()=="npc_strider" then
            e:UFEPlantHit(b,r,nil,a)
        elseif IsValid(prop) then
            local center=prop:WorldSpaceCenter()
            local t=len>0 and math.Clamp((center-a):Dot(v)/len,0,1) or 1
            local p=a+v*t
            local nearest=prop:NearestPoint(p)
            if nearest:DistToSqr(p)<=r*r then
                -- NearestPoint only knows the box. Check the actual solid so
                -- the empty corners of barrels, ramps, etc. don't register.
                local tr=util.TraceLine({start=p,endpos=center,filter={prop},whitelist=true,mask=MASK_SOLID})
                if tr.Entity==prop and (tr.StartSolid or tr.HitPos:DistToSqr(p)<=r*r) then
                    if not phys then
                        e:UFEPlantHit(p,r,prop==e.UFEPropTarget and tr or nil)
                    else
                        touch(e,prop,phys,p,v,dt,now)
                    end
                    props[prop]=nil
                end
            end
        end
    end
end

return function(e,now)
    local s=e.UFESize
    local profile=soles[e.UFEId]
    local moving=e.UFEState=="walk" or e.UFEState=="run"
    local pose=e.UFEState=="intro" or e.UFEState=="taunt" or e.UFEState=="rest" or e.UFEState=="victory"
    if e.UFEViewing or e.UFEDead or e.UFEAway or e.UFECompact or e.UFEDrag or e.UFEStill or e.UFEStudioStill
        or e.UFEState=="preview" or e.UFEHullChange then
        e.UFEFootTrace=nil
        return
    end
    local prev=e.UFEFootTrace
    if prev and now-prev.time<(e.UFEState=="idle" and .095 or .032) then return end
    local base=e:GetPos()
    local props
    local foe=e.UFETarget
    if moving and IsValid(foe)
        and (foe:IsNPC() or foe:IsNextBot() or foe:IsPlayer())
        and now>=(e.UFENextCrush or 0) and base:DistToSqr(foe:GetPos())<(180*s)^2
        and (e:UFETowersOver(foe) or e:UFEStriderFoot(foe)) then
        props={[foe]=false}
    end
    if moving and e.UFEDriver and IsValid(e.UFEPropTarget) then props={[e.UFEPropTarget]=false} end
    local reach=math.max(208*s,e.UFEDef.front or 0)
    local extent=Vector(reach,reach,45*s)
    for _,b in ipairs(ents.FindInBox(base-extent,base+extent+up*e.UFEDef.h)) do
        local phys=movable(b,now)
        if phys and b~=e.UFEPropTarget then
            props=props or {}
            props[b]=phys
        end
    end
    local dt=prev and now-prev.time or .045
    local frame={time=now,profile=profile,scale=s,action=e.UFEGeneration}
    e.UFEFootTrace=frame
    if not props and not pose then return end
    if dt>.16 or prev and (prev.scale~=s or prev.profile~=profile or prev.action~=e.UFEGeneration) then prev=nil end
    local shift=e.UFEPoseOffset or vector_origin
    local i=0
    for side,leg in ipairs(profile or {}) do
        local ankle=leg[1]>=0 and e:UFEBone(leg[1])
        local offset=vector_origin
        if ankle and ankle.z>=base.z and ankle.z<base.z+35*s then
            local toe=leg[2]>=0 and e:UFEBone(leg[2]) or ankle
            offset=footing(e,ankle-shift,toe-ankle,base,s)*math.min(1,(35-(ankle.z-base.z)/s)/11)
        end
        local sole,low
        for _,pad in ipairs(leg[3]) do
            i=i+1
            local pos=pad[5]<0 and e:LocalToWorld(Vector(pad[1],pad[2],pad[3])*s) or e:UFEBone(pad[5],Vector(pad[1],pad[2],pad[3]))
            if pos then
                pos=pos+offset-shift
                frame[i]=pos
                local r=pad[4]*s
                if not low or pos.z-r<low then sole,low=pos,pos.z-r end
                if props and prev and prev[i] then sweep(e,props,prev[i],pos,r,dt,now) end
            end
        end
        -- An entrance or taunt can contain steps without a sound event.
        -- Arm on a lifted sole and fire only once on the downward crossing.
        if pose and sole then
            local lift=low-base.z
            frame[-side]=lift>9*s or lift>4*s and prev and prev[-side]
            if prev and prev[-side] and not frame[-side] and e.loco:IsOnGround()
                and not (e.UFEIntro and e.UFEIntro.land) and now>=(e.UFEPosePlant or 0) then
                local floor=util.TraceLine({start=sole+up*12*s,endpos=sole-up*52*s,mask=MASK_SOLID_BRUSHONLY})
                if floor.Hit and not floor.StartSolid and floor.HitNormal.z>.65 then
                    e.UFEPosePlant=now+.16
                    e:UFEGround(4,floor.HitPos,.74)
                    e:UFEQuake(floor.HitPos,.63,true)
                end
            end
        end
    end
    if not props then return end
    -- Use the character's own body spheres for arms, heads and non-legged rigs.
    -- Keep the aimed prop and combat target exclusively on their normal hit path.
    if IsValid(foe) then props[foe]=nil end
    if e.UFEPropTarget then props[e.UFEPropTarget]=nil end
    if not next(props) then return end
    for _,shape in ipairs(e.UFEDef.core or {}) do
        local p=shape[3]
        local at=shape[1]>=0 and e:UFEBone(shape[1],p and Vector(p[1],p[2],p[3])) or e:WorldSpaceCenter()
        i=i+1
        frame[i]=at-shift
        if prev and prev[i] then sweep(e,props,prev[i],frame[i],shape[2]*s*.88,dt,now) end
    end
end
