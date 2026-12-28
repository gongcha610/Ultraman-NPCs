return function(ENT)
local up=Vector(0,0,1)
local reviveFloor,shareFloor,fullRevive,reserve=.50,.64,.76,.42
local blueLimit=.70
local free={idle=true,walk=true,run=true,rest=true,taunt=true,victory=true}
local function hero(e)
    return IsValid(e) and e.IsUFE and e.UFEDef and e.UFEDef.hero and not e.UFEDef.allyBeast and not e.UFEViewing and not e.UFEAway
end
local function ready(e)
    return hero(e) and not e.UFEDead and e:Health()>0 and free[e.UFEState] and not e.UFEPair
        and not e.UFELink and not e.UFEAirborne and e.loco:IsOnGround()
end

-- Charge in units of the giver's bar. Round only once before converting to
-- the other game's health scale. An overkill value is not a health debt.
function ENT:UFELifeCost(other,fallen,injured)
    local cap=self:GetMaxHealth()
    local hp=self:Health()
    local max=other:GetMaxHealth()
    local have=fallen and 0 or other:Health()
    if fallen and hp<cap*reviveFloor then
        -- In an emergency give a fraction of what is left, never the last HP.
        if hp<=1 then return end
        local loss=math.max(1,math.floor(hp*math.random(15,18)/100+.5))
        local gain=math.floor(max*loss/cap+.5)
        if gain>0 then return loss,gain end
        return
    end
    if not fallen then
        if hp<cap*shareFloor or have>=max*.31 then return end
        local loss=math.floor(cap/10)
        local gain=math.floor(max*loss/cap+.5)
        if gain>0 then return loss,gain end
        return
    end
    local spare=hp-math.ceil(cap*reserve)
    local share
    if hp<cap*fullRevive then
        share=math.floor(spare*math.random(850,1000)/1000+.5)
    else
        share=math.floor(spare*math.random(640,733)/1000+.5)
        share=math.max(share,math.ceil(cap*(.335-have/max)))
    end
    local loss=math.min(share,spare,math.floor(cap*(.66-have/max)))
    if injured then
        local budget=hp-math.ceil(cap*shareFloor)
        if budget>=math.ceil(cap*.335) then loss=math.min(loss,budget) end
    end
    local gain=math.floor(max*loss/cap+.5)
    if loss<1 or gain<1 then return end
    return loss,gain
end

-- The ten percent budget belongs to the whole round, including follow-ups.
function ENT:UFEGroupCost(other,count,group)
    local cap=self:GetMaxHealth()
    local max=other:GetMaxHealth()
    local spare=math.min(math.floor(cap/10)-group.spent,self:Health()-math.ceil(cap*.5))
    local need=max-other:Health()
    local loss=math.min(spare,math.floor(spare/count+.5),math.floor(need*cap/max+.5))
    local gain=math.min(need,math.floor(loss*max/cap+.5))
    if gain>0 then return loss,gain end
end

local function enemy(e)
    return IsValid(e) and e.IsUFE and e.UFEDef and not e.UFEDef.hero and not e.UFEDead and not e.UFEViewing and e:Health()>0
end
-- A rescue only needs a safe pocket around the two participants.
-- Keep the stricter ceasefire rule for sharing HP with a living ally.
local function rescueWindow(e,body,now)
    local a,b=e:GetPos(),body:GetPos()
    local s=math.max(e.UFESize,body.UFEActor.UFESize)
    local ends,windows=math.huge
    for _,other in ipairs(ents.FindInSphere((a+b)*.5,a:Distance(b)*.5+530*s)) do
        if e:UFEHostile(other) or other==e.UFETarget and other:IsPlayer() and other:Alive() then
            local pos=other:GetPos()
            local near=math.max(215*s,e.UFEDef.r+90*s)+(other.IsUFE and other.UFEDef.r or 20)
            local victim=pos:DistToSqr(a)<pos:DistToSqr(b) and e or body
            if pos:DistToSqr(victim:GetPos())<=near^2 and not util.TraceLine({
                start=other:WorldSpaceCenter(),endpos=victim:WorldSpaceCenter(),mask=MASK_SOLID_BRUSHONLY}).Hit then
                local w=other.UFEStun
                if not w or w.ends<=now or w.after and now<w.after then return end
                ends=math.min(ends,w.ends)
                windows=windows or {}
                windows[#windows+1]=w
            end
        end
    end
    return ends,windows
end
function ENT:UFEReviveWindow(body,now)
    if body.UFEActor then return rescueWindow(self,body,now) end
    local ends,otherBattle,windows=math.huge,false,nil
    local a,b=self:GetPos(),body:GetPos()
    for _,actor in ipairs(ents.FindByClass("npc_ufe_*")) do
        if enemy(actor) then
            local at=actor:GetPos()
            local near=3200*math.max(1,self.UFESize,actor.UFESize)
            if at:DistToSqr(a)<near^2 or at:DistToSqr(b)<near^2 or actor.UFETarget==self then
                local w=actor.UFEStun
                if not w or w.ends<=now or w.after and now<w.after then return end
                ends=math.min(ends,w.ends)
                windows=windows or {}
                windows[#windows+1]=w
            elseif hero(actor.UFETarget) and not actor.UFETarget.UFEDead then otherBattle=true end
        elseif hero(actor) and not actor.UFEDead and enemy(actor.UFETarget) then otherBattle=true end
    end
    if not windows and otherBattle then return end
    local range=3200*math.max(1,self.UFESize)
    for _,e in ipairs(ents.FindInSphere(a,range+(a-b):Length())) do
        if not e.IsUFE and self:UFEHostile(e) and
            (e:GetPos():DistToSqr(a)<range^2 or e:GetPos():DistToSqr(b)<range^2) then return end
    end
    return ends,windows
end

function ENT:UFEAidWindow(other,now)
    local red=other:UFERedTimer()
    if not red and other:Health()>other:GetMaxHealth()*blueLimit then return end
    local ends,windows=self:UFEReviveWindow(other,now)
    if not ends or windows and not red then return end
    if not windows and (self:UFEHostile(self.UFETarget) or self:UFEHostile(other.UFETarget)) then return end
    return ends,windows
end

local function clear(a,b)
    return not util.TraceLine({start=a:WorldSpaceCenter(),endpos=b:WorldSpaceCenter(),
        mask=MASK_SOLID,filter=function(e)
            return e~=a and e~=b and not hero(e.UFEActor or e) and not (b.UFEActor and e:GetClass()=="prop_ragdoll")
        end}).Hit
end

local function eligible(patient,now,group)
    if not hero(patient) or patient.UFELink or not patient.UFEDead and (patient.UFENextReceive or 0)>now then return end
    if patient.UFEDead then
        local b=patient.UFEBody
        if IsValid(b) and patient.UFESettled and b:GetNWFloat("UFEBodyUntil",0)>now+5.6
            and not b:IsPlayerHolding() and b:GetVelocity():Length()<math.max(42,60*patient.UFESize) then return b,true end
    elseif ready(patient) and (patient:UFERedTimer() or group and patient:Health()<=patient:GetMaxHealth()*blueLimit
        and patient:Health()~=patient.UFEDonatedHP and not group[patient]) then
        return patient,false
    end
end

-- At 2 HP a rescue can leave both fighters on 1 HP. Let the patient go first.
local function firstOnTie(a,b,now)
    local recentA,recentB=now<(a.UFENextReceive or 0),now<(b.UFENextReceive or 0)
    if recentA~=recentB then return recentA end
    return a:EntIndex()<b:EntIndex()
end

-- Compare actual bars. A fighter in transit belongs to the team at the
-- takeoff/landing point even when its model has already left the search sphere.
function ENT:UFERecoveryTurn(now)
    if not self:UFERedTimer() or not ready(self) then return false end
    local p=self:GetPos()
    local ratio=self:Health()/self:GetMaxHealth()
    for _,ally in ipairs(ents.FindByClass("npc_ufe_*")) do
        if ally~=self and ally.UFEDef and ally.UFEDef.hero and not ally.UFEDef.allyBeast and not ally.UFEDead and not ally.UFEViewing then
            local air=ally.UFEAirborne
            local home=ally.UFEAway and ally.UFEAway.home or air and (air.leaving and air.start or air.arriving and air.tip)
            local dist=p:DistToSqr(home or ally:GetPos())
            if dist<=(3200*math.max(1,self.UFESize,ally.UFESize))^2 then
                if home or ally:UFEHostile(ally.UFETarget) then return false end
                local fraction=ally:Health()/ally:GetMaxHealth()
                if ally.UFELeaveAt and ally:UFERedTimer() and now>=(ally.UFELeaveRetry or 0)
                    and (fraction<ratio or fraction==ratio and firstOnTie(ally,self,now)) then return false end
                if fraction>=shareFloor and dist<=(1950*math.max(1,ally.UFESize))^2
                    and now>=(self.UFENextReceive or 0) and clear(ally,self) then
                    local link=ally.UFELink
                    if link and link.fallen and link.giver==ally and (ally:Health()-link.loss)>=shareFloor*ally:GetMaxHealth() then return false end
                    if (ally.UFENextShare or 0)<=now+2.5 and (ready(ally) or ally.UFEState=="give") then return false end
                end
            end
        end
    end
    return true
end

local function canRescue(e,now)
    return e:Health()>1 and now>=(e.UFENextRescue or 0)
        and (e:Health()>=e:GetMaxHealth()*reviveFloor or now>=(e.UFENextReceive or 0))
end

-- Prefer a heavy strike if a teammate can be reached during the opening.
function ENT:UFEFallenNearby(now)
    if not hero(self) or not canRescue(self,now) then return end
    for _,b in ipairs(ents.FindInSphere(self:GetPos(),680*self.UFESize)) do
        local ally=b.UFEActor
        if ally and eligible(ally,now)==b and clear(self,b) then return true end
    end
end

local function canStart(e,now)
    return e:Health()>=e:GetMaxHealth()*.9 and now>=(e.UFENextReceive or 0)
        and now>=(e.UFENextShare or 0) and e:Health()~=e.UFEReceivedHP
end

local function leading(a,b,now)
    if b.UFELink and b.UFELink.group or b.UFEGroup and b.UFEGroup.expires>now then return true end
    if not ready(b) or not canStart(b,now) then return false end
    return b:Health()>a:Health() or b:Health()==a:Health() and b:EntIndex()<a:EntIndex()
end

function ENT:UFEAssistLife(now,chance)
    if (not chance and not ready(self)) or not hero(self) or not canRescue(self,now) then return end
    local foe=self.UFETarget
    local p=self:GetPos()
    local fighting=self:UFEHostile(foe)
    if fighting and not foe.UFEStun and p:DistToSqr(foe:GetPos())<(210*self.UFESize+(foe.IsUFE and foe.UFEDef.r or 23))^2 then return end
    local group=self.UFEGroup
    if group and (now>group.expires or self:Health()<=math.ceil(self:GetMaxHealth()*.5)) then
        self.UFEGroup,group=nil,nil
    end
    if not group and not chance and canStart(self,now) then
        group={expires=now+8,spent=0}
    end
    if chance or now>=(self.UFELifeSearch or 0) then
        self.UFELifeSearch=now+.32
        local fit=self:Health()>=self:GetMaxHealth()*fullRevive
        local emergency=self:Health()<self:GetMaxHealth()*reviveFloor
        local body,wounded,nearest,best,settling,nearWound
        local nearby=ents.FindInSphere(p,1950*math.max(1,self.UFESize))
        local defer=false
        if group and not self.UFEGroup then
            for _,a in ipairs(nearby) do
                if a~=self and hero(a) and not a.UFEDead and leading(self,a,now) and clear(self,a) then
                    defer=true
                    break
                end
            end
        end
        local recipients=0
        for _,ent in ipairs(nearby) do
            local ally=ent.UFEActor or ent
            if ally~=self and hero(ally) then
                local target,fallen=eligible(ally,now,group)
                if target==ent and clear(self,target) then
                    local dist=target:GetPos():Distance(p)
                    if fallen then
                        local untilTime,windows=self:UFEReviveWindow(target,now)
                        if untilTime and untilTime-now>=2.28
                            and (not windows or dist<=680*math.max(self.UFESize,ally.UFESize))
                            and (not nearest or dist<nearest) and ally:UFEBedside() then body,nearest=ally,dist end
                    elseif not defer and now>=(self.UFENextShare or 0) and (group or self:Health()>=self:GetMaxHealth()*shareFloor) then
                        local ends,windows=self:UFEAidWindow(ally,now)
                        if ends and ends-now>=2.45 and (not windows or dist<=680*math.max(self.UFESize,ally.UFESize)) then
                            local score=ally:Health()/ally:GetMaxHealth()
                            recipients=recipients+1
                            if not best or score<best or score==best and dist<nearWound then
                                wounded,best,nearWound=ally,score,dist
                            end
                        end
                    end
                elseif not fighting and ally.UFEDead and (fit or emergency) and not ally.UFELink
                    and now<(ally.UFEFellAt or 0)+3 and clear(self,ent) and self:UFEReviveWindow(ent,now) then
                    settling=true
                    if self.UFELeaveAt then self.UFELeaveAt=now+.45 end
                end
            end
        end
        if emergency and body then
            -- Give a healthy, available rescuer the first chance at this body.
            local b=body.UFEBody
            for _,a in ipairs(nearby) do
                if a~=self and ready(a) and canRescue(a,now) and a:Health()>=a:GetMaxHealth()*reviveFloor
                    and (not a.UFESeeking or a.UFESeeking==body)
                    and a:GetPos():DistToSqr(b:GetPos())<=((fighting and 680 or 1950)*math.max(1,a.UFESize))^2
                    and clear(a,b) and a:UFEReviveWindow(b,now) then body=nil break end
            end
        end
        local patient=fit and body or not settling and wounded or body
        self.UFEAlsoWounded=body and wounded
        self.UFEGroupCount=group and wounded and recipients or nil
        if self.UFESeeking~=patient then self.UFEApproachUntil=now+5 end
        self.UFESeeking=patient
    end
    local other=self.UFESeeking
    if not IsValid(other) then return end
    local target,fallen=eligible(other,now,group)
    if not target then self.UFESeeking=nil return end
    local s=math.max(self.UFESize,other.UFESize)
    local pos=target:GetPos()
    local deadline,windows
    if fallen then
        deadline,windows=self:UFEReviveWindow(target,now)
        if not deadline or deadline-now<2.28 then self.UFESeeking=nil return end
    else
        deadline,windows=self:UFEAidWindow(other,now)
        if not deadline or deadline-now<2.45 then return end
    end
    if pos:DistToSqr(p)>((fallen and not windows and 335 or 680)*s)^2 then
        -- A follower can help from formation, but must not leave its leader to chase a body.
        if windows or self.UFEEscort then return end
        local delta=pos-p
        delta.z=0
        local step=p+delta:GetNormalized()*math.min(90*s,delta:Length())
        local floor=util.TraceLine({start=step+up*29*s,endpos=step-up*57*s,filter=function(ent)
            return ent~=self and ent:GetClass()~="prop_ragdoll"
        end,mask=MASK_NPCSOLID})
        if now>self.UFEApproachUntil or delta:Length()<self.UFEDef.r or not floor.Hit or floor.StartSolid
            or floor.HitNormal.z<.68 or self.loco:IsStuck() then
            self.UFESeeking=nil
            self.UFENextShare,self.UFENextRescue=now+3,now+1
            return
        end
        self.loco:FaceTowards(pos)
        if self.UFEState~="run" then self:UFEPlay(self.UFEData.motion.run,"run") end
        self.loco:SetDesiredSpeed(self:UFEGroundSpeed(285))
        self.loco:Approach(pos,1)
        return true
    end
    if not clear(self,target) then return end
    -- The approach itself may have occupied the last free standing spot.
    if fallen and not other:UFEBedside() then self.UFESeeking=nil return end
    local injured=fallen and eligible(self.UFEAlsoWounded,now)
    local loss,gain
    local count=not fallen and group and self.UFEGroupCount
    if count then loss,gain=self:UFEGroupCost(other,count,group)
    else loss,gain=self:UFELifeCost(other,fallen,injured) end
    if not loss then return end
    local yaw=(pos-p):Angle().y
    self.UFEPatrol,self.UFESeeking=nil,nil
    self.loco:SetVelocity(vector_origin)
    local finish=not fallen and 137 or windows and 164 or 327
    local speed=windows and math.max(1,finish/(60*(deadline-now-.15))) or 1
    if not self:UFEPlay(not fallen and 907 or windows and 950 or 909,"give",60*speed/self.UFEDef.fps) then return end
    if not fallen and not other:UFEPlay(908,"receive",60/other.UFEDef.fps) then
        self:UFEIdle()
        return
    end
    self:SetAngles(Angle(0,yaw,0))
    if not fallen then
        other:SetAngles(Angle(0,yaw+180,0))
        other.UFEPatrol=nil
        other.loco:SetVelocity(vector_origin)
    end
    local link={giver=self,other=other,target=target,fallen=fallen,loss=loss,gain=gain,finish=finish,
        hp=self:Health(),cap=self:GetMaxHealth(),max=other:GetMaxHealth(),check=now+.14,combat=windows~=nil}
    if not fallen then link.otherHP=other:Health() end
    if count then link.group,link.more=group,count>1 end
    if windows then for _,w in ipairs(windows) do w.rescue=link end end
    self.UFELink,other.UFELink=link,link
    self:SetNWEntity("UFEGiving",target)
    self:UFEEffect(7,self:WorldSpaceCenter(),.7)
    return true
end

local function unbind(link)
    for _,e in ipairs({link.giver,link.other}) do
        if IsValid(e) and e.UFELink==link then e.UFELink=nil end
    end
    if IsValid(link.giver) then
        link.giver:SetNWEntity("UFEGiving",NULL)
        link.giver.UFENextShare=CurTime()+3
        link.giver.UFENextRescue=CurTime()+1.5
    end
    if link.fallen and IsValid(link.target) then link.target:SetNWFloat("UFERevive",0) end
end

function ENT:UFECancelLife()
    local link=self.UFELink
    if not link then return end
    unbind(link)
    for _,e in ipairs({link.giver,link.other}) do
        if IsValid(e) and e~=self and not e.UFEDead and (e.UFEState=="give" or e.UFEState=="receive") then e:UFEIdle() end
    end
end

function ENT:UFELifeTick(now)
    local l=self.UFELink
    if l.giver~=self then return end
    local ally,b=l.other,l.target
    local frame=(now-self.UFEStart)*60*self.UFERate
    local finish=frame>=l.finish
    if not l.fallen and now<l.check and not finish and not l.combat then return end
    l.check=now+.13
    local emergency=l.fallen and l.hp<l.cap*reviveFloor
    if not hero(ally) or not IsValid(b) or ally:GetMaxHealth()~=l.max or not l.fallen and self:Health()~=l.hp
        or self:GetMaxHealth()~=l.cap or self:Health()-l.loss<(emergency and 1 or l.cap*reserve) or not clear(self,b)
        or self:GetPos():DistToSqr(b:GetPos())>(790*math.max(self.UFESize,ally.UFESize))^2
        or l.fallen and (not ally.UFEDead or ally.UFEBody~=b or b:IsPlayerHolding())
        or not l.fallen and (ally.UFEDead or ally:Health()~=l.otherHP or not self:UFEAidWindow(ally,now)) then
        self:UFECancelLife()
        self:UFEIdle()
        return true
    end
    if l.fallen and not l.lit and frame>=l.finish-68*self.UFERate then
        l.lit=true
        b:SetNWFloat("UFERevive",now)
    end
    if not finish then return end
    local at=l.fallen and ally:UFEBedside()
    if l.fallen and not at then self:UFECancelLife() self:UFEIdle() return true end
    unbind(l)
    local follow=l.fallen and self:Health()-l.loss>=self:GetMaxHealth()*shareFloor
        and eligible(self.UFEAlsoWounded,now)
    if l.group then l.group.spent=l.group.spent+l.loss end
    local more=l.more and l.group.spent<math.floor(l.cap/10) and self:Health()-l.loss>math.ceil(l.cap*.5)
    if more then
        l.group[ally]=true
        l.group.expires=now+8
    end
    self.UFEGroup=more and l.group or nil
    self.UFENextShare=now+(more and 1.2 or follow and 2.5 or math.Rand(22,30))
    -- Both actors still have the recovery portion of the transfer to play.
    self.UFENextRest=math.max(self.UFENextRest or 0,now+(follow and 4 or 2.4))
    if not l.fallen then ally.UFENextRest=math.max(ally.UFENextRest or 0,now+2.4) end
    self.UFEAlsoWounded=nil
    ally.UFENextReceive=now+15
    if l.fallen then ally:UFEWakeBody(at,l.gain)
    else ally:SetHealth(math.min(l.max,ally:Health()+l.gain)) end
    if l.group then ally.UFEReceivedHP=ally:Health() end
    if not ally:UFERedTimer() then ally.UFELeaveAt=nil
    elseif l.fallen then ally.UFELeaveAt=now+2 end
    ally:UFEEffect(6,ally:WorldSpaceCenter(),1.03)
    if l.fallen and not emergency and not self.UFEImmune and math.random(100)==1 then
        local cause=DamageInfo()
        cause:SetAttacker(game.GetWorld())
        cause:SetInflictor(game.GetWorld())
        cause:SetDamage(self:Health())
        self:TakeDamageInfo(cause)
        return true
    end
    if not self.UFEGod then self:SetHealth(self:Health()-l.loss) end
    self.UFEDonatedHP=self:Health()
    if emergency and self:UFERedTimer() then self.UFELeaveAt=now+2 end
end
end
