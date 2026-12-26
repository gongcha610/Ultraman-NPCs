return function(ENT)
-- 100 ordinary NPC rifle hits (3 damage each) cost 1% of the original bar.
-- Keep the remainder on this victim, including rounds from different shooters.
function ENT:UFERifleDamage(raw)
    local weight=math.min(raw/3,math.sqrt(raw/3))
    local amount=math.min(raw*.95,self.UFEDef.hp*.0001*weight)
    local total=amount+(self.UFERifleCarry or 0)
    local whole=math.floor(total+.5)
    self.UFERifleCarry=total-whole
    return whole
end

function ENT:UFENPCWeapon(dmg)
    if self.UFEImpact then return end
    local attacker=dmg:GetAttacker()
    if not IsValid(attacker) or attacker.IsUFE or attacker:IsPlayer() then return end
    if not attacker:IsNPC() and not attacker:IsNextBot() then
        attacker=attacker:GetOwner()
        if not IsValid(attacker) or attacker.IsUFE or attacker:IsPlayer()
            or not (attacker:IsNPC() or attacker:IsNextBot()) then return end
    end
    if dmg:IsDamageType(DMG_BLAST) then return "blast",attacker end
    if dmg:IsBulletDamage() or dmg:IsDamageType(DMG_BUCKSHOT) or dmg:IsDamageType(DMG_SNIPER) then
        return "bullet",attacker
    end
end

-- Match the five different damage scales against Source NPCs. Count a
-- multi-hit skill as one attack, paying only for the frames that connected.
local jab={fe3=14,fer=12,fe0=12,nx=35,asc=320}

function ENT:UFEPlantHit(foot)
    local foe=self.UFETarget
    if self.UFESize<=1 or self.UFEViewing or self.UFEDead or self.UFEPaused
        or self.UFEState~="walk" and self.UFEState~="run" or CurTime()<(self.UFENextCrush or 0)
        or not IsValid(foe) or foe.IsUFE or foe:IsPlayer() or not self:UFETowersOver(foe) then return end
    local sole=Vector(foot.x,foot.y,self:GetPos().z+3)
    local point=foe:NearestPoint(sole)
    if math.abs(point.z-sole.z)>18 or (point-sole):Length2D()>17*self.UFESize then return end
    if util.TraceLine({start=sole,endpos=point,filter={self,foe},mask=MASK_SOLID}).Hit then return end
    self.UFENextCrush=CurTime()+.55
    self:UFEHit(foe,point,jab[self.UFEDef.g],5,36,false)
end
local armor={npc_strider=true,npc_helicopter=true,npc_combinegunship=true}
function ENT:UFEArmored(e)
    return not e.IsUFE and e.GetClass and armor[e:GetClass()]
end

function ENT:UFEExternalDamage(e,power,heavy,multiplier,beam,sp)
    if power<=0 or multiplier==0 then return 0 end
    local def=self.UFEDef
    local total=0
    if sp then
        for _,hit in ipairs(sp[7].hits) do total=total+hit[2] end
    end
    total=math.max(total,power)
    local strength=math.sqrt(math.Clamp(total/jab[def.g],.1,9))
    local factor=multiplier*power/total
    if self:UFEArmored(e) then
        local amount
        if beam then
            amount=1.07
        elseif e:GetClass()=="npc_combinegunship" then
            amount=heavy and .68 or .34
            if sp then amount=math.Clamp(.22*strength,.34,.68) end
            amount=amount*math.Clamp(def.h/180,.3,1.4)
        else
            amount=(.04+.05*strength)*math.Clamp(def.h/200,.3,1.6)
            if sp or heavy then amount=amount*1.85 end
        end
        return e:GetMaxHealth()*amount*factor
    end
    local size=math.Clamp((def.h/75)^1.5,.38,14)
    local base=(7+9*strength)*size*(beam and 4 or (sp or heavy) and 1.65 or 1)
    return math.floor(base*factor+.5)
end

-- These three NPCs discard normal club / energy damage. Gunships count
-- individual explosive impacts. Accrue fractions so an eight-frame beam
-- never grants eight rockets on the first frame, or on partial contact.
function ENT:UFEHitArmor(e,d,damage)
    local class=e:GetClass()
    if class=="npc_combinegunship" then
        local amount=(e.UFERocketCredit or 0)+3*damage/e:GetMaxHealth()
        local count=math.floor(amount)
        e.UFERocketCredit=amount-count
        for i=1,math.min(count,3) do
            if not IsValid(e) or e:Health()<=0 then break end
            d:SetDamageType(DMG_BLAST)
            d:SetDamage(100)
            e:TakeDamageInfo(d)
        end
    elseif damage>0 then
        d:SetDamageType(class=="npc_strider" and DMG_GENERIC or DMG_AIRBOAT)
        e:TakeDamageInfo(d)
    end
end

-- Source exposes a 76-unit box high above the ground on a Strider.
-- Sample its moving legs, or the aircraft fuselage, once per server tick.
local legs={{"left foot","kneeL","Left"},{"right foot","kneeR","Right"},{"back foot","kneeB","Hind"}}
local function bone(e,name)
    local i=e:LookupBone(name)
    local m=i and e:GetBoneMatrix(i)
    return m and m:GetTranslation()
end
local function attachment(e,name)
    local a=e:GetAttachment(e:LookupAttachment(name))
    return a and a.Pos
end
local function parts(e)
    local tick=engine.TickCount()
    if e.UFEPartTick==tick then return e.UFEParts end
    local center=e:WorldSpaceCenter()
    local list={}
    local function add(a,b,r)
        if a and b then list[#list+1]={a,b-a,r} end
    end
    add(center,center,38)
    local class=e:GetClass()
    if class=="npc_strider" then
        for _,leg in ipairs(legs) do
            local knee=attachment(e,leg[2])
            add(attachment(e,leg[1]),knee,9)
            add(knee,bone(e,"Combine_Strider.Leg_"..leg[3].."_Bone") or center,13)
        end
    elseif class=="npc_helicopter" then
        add(bone(e,"Chopper.Gun_Pivot"),center,40)
        add(center,bone(e,"Chopper.Tail"),23)
    else
        local spine=bone(e,"Gunship.Spine")
        add(bone(e,"Gunship.Nose"),spine,38)
        add(spine,bone(e,"Gunship.Body") or center,46)
    end
    e.UFEPartTick,e.UFEParts=tick,list
    return list
end

-- Closest points of the attack segment and a limb segment, clamped
-- at both ends. A sphere or a single contact sample has zero length.
function ENT:UFEArmorContact(e,a,b,radius)
    local u=(b or a)-a
    local uu=u:LengthSqr()
    local best,point,piece
    for _,part in ipairs(parts(e)) do
        local m,v,r=part[1],part[2],part[3]
        local w=a-m
        local uv,vv,uw,vw=u:Dot(v),v:LengthSqr(),u:Dot(w),v:Dot(w)
        local t=math.Clamp((uu*vw-uv*uw)/math.max(uu*vv-uv*uv,.001),0,1)
        local s=math.Clamp((t*uv-uw)/math.max(uu,.001),0,1)
        local at=m+v*math.Clamp((vw+s*uv)/math.max(vv,.001),0,1)
        local gap=(a+u*s-at):Length()-r
        if (not radius or gap<=radius) and (not best or gap<best) then best,point,piece=gap,at,part end
    end
    if radius and point then
        local to=a-point
        if to:LengthSqr()>0 then point=point+to:GetNormalized()*math.min(piece[3],to:Length()) end
    end
    return point,piece
end

-- Aim at a human-sized collision hull rather than the centre of a giant.
function ENT:UFEHumanHeight(foe)
    if foe:IsPlayer() or self:UFEArmored(foe) then return end
    local height
    if foe.IsUFE then height=foe.UFEDef.h
    else
        local mins,maxs=foe:GetCollisionBounds()
        height=maxs.z-mins.z
    end
    if height>0 and height<=112 then return height end
end

function ENT:UFETowersOver(foe)
    local height=self:UFEHumanHeight(foe)
    return height~=nil and self.UFEDef.h>=height*2.25
end

-- Only consider low swings. Measure the actual contact samples, including
-- lateral kicks and reverse-facing tail strikes, before choosing a stance.
function ENT:UFELowStrike(foe,dist,focus,piece)
    local s=self.UFESize
    if self.UFEId=="fe3_sb" and dist<244*s then return 25,0 end
    local lo,hi=foe:WorldSpaceAABB()
    local origin=self:GetPos()
    local bottom=(lo.z-origin.z)/s
    local top=(hi.z-origin.z)/s
    local best,angle,id,stand,aim
    for _,move in ipairs(self.UFEData.strikes) do
        local j=move[1]
        local sign=self.UFEData.reverse and self.UFEData.reverse[j] and -1 or 1
        for _,hit in ipairs(self.UFEData.clips[j][3]) do
            if (hit[2]==0 or hit[2]==24) and hit[4]>0 and not hit[12] then
                for _,p in ipairs(hit[8]) do
                    for t=2,p[5] and 5 or 2,3 do
                        local x,y,z=sign*p[t],sign*p[t+1],p[t+2]
                        local vertical=math.max(0,z-top,bottom-z)
                        local radius=hit[7]+8
                        local at,range=focus,dist
                        if piece then
                            -- The shin is slanted. Aim a kick and a punch at different heights.
                            local m,v=piece[1],piece[2]
                            if math.abs(v.z)>60 then
                                at=m+v*math.Clamp((origin.z+z*s-m.z)/v.z,0,1)
                                range=(at-origin):Length2D()
                            end
                            vertical=math.abs(z-(at.z-origin.z)/s)
                            radius=(hit[7]+piece[3]/s)*.78
                        end
                        if x>0 and math.abs(y)<x*1.4 and vertical<radius then
                            local reach=math.sqrt(x*x+y*y)
                            local miss=math.max(0,math.abs(reach-range/s)-math.sqrt(radius^2-vertical^2)+3)
                            local score=miss*4+math.abs(y)*.15+vertical*.2+move.windup*.12
                                +(self.UFELastAttack==j and 8 or 0)
                            if not best or score<best then
                                best,id,aim=score,j,at
                                angle=math.deg(math.atan2(y,x))
                                stand=miss>0 and reach*s or nil
                            end
                        end
                    end
                end
            end
        end
    end
    return id,angle,stand,aim
end

-- Use the spawner as the reference when a server gives players different
-- allies. Never change an NPC's relationships with players or other NPCs.
function ENT:UFEHostile(e,hitBack,meet)
    if not IsValid(e) or e==self or e:Health()<=0 then return false end
    if e.IsUFE then
        return e.UFEDef and not e.UFEDead and not e.UFEViewing and not e.UFEAway
            and self.UFEDef.hero~=e.UFEDef.hero
    end
    if e:IsPlayer() or not (e:IsNPC() or e:IsNextBot()) or e:IsFlagSet(FL_NOTARGET) or e:GetClass()=="npc_bullseye" then return false end
    local relation=D_HT
    if self.UFEDef.hero then
        local owner=self:GetCreator()
        if not IsValid(owner) or not owner:IsPlayer() then owner=player.GetAll()[1] end
        local d=IsValid(owner) and e.Disposition and e:Disposition(owner)
        if d==D_LI then relation=D_LI
        elseif d~=D_HT then relation=D_NU end
    end
    if meet and e:IsNPC() and e:Disposition(self)~=relation then
        e:AddEntityRelationship(self,relation,80)
    end
    return relation==D_HT or relation==D_NU and (hitBack or self.UFERival==e and CurTime()<(self.UFERivalUntil or 0))
end

function ENT:UFEPathTo(goal,gap)
    if not navmesh.IsLoaded() then return end
    local path=Path("Follow")
    path:SetMinLookAheadDistance(94*self.UFESize)
    path:SetGoalTolerance(gap)
    local complete=path:Compute(self,goal)
    if path:IsValid() then return path,complete end
end

-- Only search beyond the local fight when it has no target. Share the
-- population scan between actors, but check hostility and cover per observer.
local population,refresh={},0
function ENT:UFEFindRemote(now)
    if self.UFEData.motion.walk==self.UFEData.motion.idle or self.UFEHunt and now-self.UFEHunt.start<=19 then return end
    if now<(self.UFENextWide or 0) then
        local e=self.UFEWideTarget
        if IsValid(e) and not e.UFEPair and self:UFEHostile(e) and not self:UFEHidden(e) then return e end
        return
    end
    self.UFENextWide=now+1.1
    if now>=refresh then
        population,refresh={},now+.8
        for _,e in ipairs(ents.GetAll()) do
            if e:IsNPC() or e:IsNextBot() then population[#population+1]=e end
        end
    end
    local candidates,p={},self:GetPos()
    for _,e in ipairs(population) do
        if IsValid(e) and not e.UFEPair and self:UFEHostile(e) and not self:UFEHidden(e) then
            candidates[#candidates+1]={entity=e,dist=p:DistToSqr(e:GetPos())}
        end
    end
    table.sort(candidates,function(a,b)return a.dist<b.dist end)
    local last=self.UFEWideSight
    self.UFEWideTarget=nil
    for _,candidate in ipairs(candidates) do
        local e=candidate.entity
        local sight={start=self:WorldSpaceCenter(),endpos=e:WorldSpaceCenter(),filter={self,e},mask=MASK_SOLID}
        local tr=util.TraceLine(sight)
        local clear=not tr.Hit or tr.Entity==e
        -- A railing can hide the waist of a giant on a lower street.
        -- This second sight line only acquires a target, never a hit.
        if not clear and e.IsUFE then
            sight.start=p+Vector(0,0,self.UFEDef.h*.82)
            sight.endpos=e:GetPos()+Vector(0,0,e.UFEDef.h*.82)
            clear=not util.TraceLine(sight).Hit
        end
        local path,complete
        if not clear then path,complete=self:UFEPathTo(e:GetPos(),40*self.UFESize) end
        if clear or complete then
            if clear then self.UFEWideSight={foe=e,at=e:GetPos(),untilTime=now+5} end
            self.UFEWideTarget=e
            return e,path
        end
        -- Keep rounding a short obstruction only while the last sighting
        -- still matches. A fresh sighting or a complete route takes priority.
        if last and e==self.UFETarget and e==last.foe and now<last.untilTime
            and e:GetPos():DistToSqr(last.at)<64^2 then self.UFEWideTarget=e end
    end
    return self.UFEWideTarget
end
end
