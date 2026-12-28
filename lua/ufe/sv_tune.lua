return function(ENT,roster)
local path="ufe_duel_tuning.txt"
local function limits(v)
    return {
        size=math.Clamp(math.Round(tonumber(v.size) or 100),10,5000),
        fixed=math.Clamp(math.Round(tonumber(v.fixed) or 0),0,9999999),
        hp=math.Clamp(math.Round(tonumber(v.hp) or 100),1,10000),
        damage=math.Clamp(math.Round(tonumber(v.damage) or 100),0,10000),
        toughness=math.Clamp(math.Round(tonumber(v.toughness) or 100),25,2000),
        incoming=math.Clamp(math.Round(tonumber(v.incoming) or 100),0,1000),
        smallMelee=v.smallMelee==true,
        immune=v.immune==true,
        keep=v.keep==true,
        intro=v.intro~=false,idle=v.idle~=false,autoHost=v.autoHost~=false,
        seconds=math.Clamp(math.Round(tonumber(v.seconds) or 120),10,3600),
        revive=math.Clamp(math.Round(tonumber(v.revive) or 0),0,100),
        friends=v.friends==true,enemies=v.enemies==true,
        reactions=math.Clamp(math.Round(tonumber(v.reactions) or 0),0,2)
    }
end
local defaults=limits(util.JSONToTable(file.Read(path,"DATA") or "{}") or {})

-- Use a named timer per body so changing the option can cancel an old expiry.
local function lifetime(body)
    local id="ufe_body_"..body:EntIndex()
    timer.Remove(id)
    local pause=body:GetNWFloat("UFEBodyPaused",0)
    body:SetNWFloat("UFEBodyUntil",defaults.keep and 1e9 or (pause>0 and pause or CurTime())+defaults.seconds)
    if not defaults.keep then
        timer.Create(id,defaults.seconds,1,function() if IsValid(body) then body:Remove() end end)
        if pause>0 then timer.Pause(id) end
    end
    body:CallOnRemove("ufe_expiry",function() timer.Remove(id) end)
end
hook.Add("UFEBodyLanded","ufe_expiry",lifetime)
hook.Add("UFEBodyPose","ufe_expiry",function(body,hold)
    local id="ufe_body_"..body:EntIndex()
    local pause=body:GetNWFloat("UFEBodyPaused",0)
    body:SetNWFloat("UFEBodyPaused",hold and CurTime() or 0)
    if hold then
        if timer.Exists(id) then timer.Pause(id) end
    elseif pause>0 then
        local dt=CurTime()-pause
        if timer.Exists(id) then
            body:SetNWFloat("UFEBodyUntil",body:GetNWFloat("UFEBodyUntil")+dt)
            timer.UnPause(id)
        end
        local start=body:GetNWFloat("UFERevive",0)
        if start>0 then body:SetNWFloat("UFERevive",start+dt) end
    end
end)

function ENT:UFEAutoHost(key)
    if defaults.autoHost then return defaults.size/100,roster[key] end
end

function ENT:UFEReviveHP(gain)
    if defaults.revive==0 then return gain end
    return math.max(1,math.Round(self:GetMaxHealth()*defaults.revive/100))
end

local otherForms={asc_mag=true,asc_dda=true,asc_pba=true,fe3_mag=true,fe0_baba=true,fe3_dada=true,fe3_evil=true,fe3_idyna=true,fe3_dsev=true,fer_cman=true,fer_csev=true,fer_ctaro=true}
local rivals={fe3_evil=true,fe3_idyna=true,fe3_dsev=true,fer_cman=true,fer_csev=true,fer_ctaro=true,
    nx_mst=true,nx_twi=true,nx_fst=true,nx_zag=true,asc_bla=true,asc_enp=true,asc_amb=true}
function ENT:UFEUltraBody()
    local k=self.UFENative or self.UFEId
    return rivals[k] or roster[k].hero and not roster[k].allyBeast
end
function ENT:UFECanResize()
    local k=self.UFENative or self.UFEId
    return roster[k].hero and not roster[k].allyBeast or roster[k].n=="bal" or otherForms[k]
end

-- Report the world hull for both the doorway probe and the actual NextBot.
function ENT:UFEHullAt(scale)
    local d=roster[self.UFEId]
    if scale==.30 then
        if self:UFECanResize() then return 13,72 end
        return math.max(13,d.r*scale),d.h*scale
    end
    return d.r*scale,d.h*scale
end

local function humanPace(e)
    return e.UFESize==.30 or e.UFECompact and e.UFEDef.h<=73
end

-- A pursuer at the same running speed would otherwise keep the full hull blocked.
local function clearingRoom(e)
    return e.UFECompact and e.UFECompact.exit and IsValid(e.UFETarget) and e.UFETarget.UFETarget==e
end

function ENT:UFEGroundSpeed(base)
    local speed=base*self.UFESize
    if humanPace(self) then
        if self.UFEState=="run" then speed=clearingRoom(self) and 300 or 210
        elseif self.UFEIndex==self.UFEData.motion.walk then speed=76
        else speed=58 end
    end
    return speed*(self.UFEWaterPace or 1)*((self.UFEPersonal and self.UFEPersonal.speed or 100)/100)
end

function ENT:UFETravelRate(id,state,rate)
    if state~="walk" and state~="run" then return rate end
    local d=self.UFEData
    local adjust=math.sqrt((self.UFEPersonal and self.UFEPersonal.speed or 100)/100)
    rate=rate*adjust
    if self.UFESize>1 and self.UFEState==state then
        if id~=d.motion[state] and (state~="walk" or id~=d.motion.back) then return rate end
        if (self.UFEEvadeUntil or 0)>0 and CurTime()<self.UFEEvadeUntil then return rate end
        local pace=self.loco:GetVelocity():Length2D()/self:UFEGroundSpeed(state=="run" and 300 or 135)
        -- Share speed changes between longer strides and quicker steps.
        return rate*math.Clamp(math.sqrt(pace),.8,1.15)
    end
    if not humanPace(self) or id~=d.motion.walk and id~=d.motion.run then return rate end
    local seconds=state=="run" and (clearingRoom(self) and .50 or .60) or 1
    return math.Clamp((d.clips[id][1]-1)/(self.UFEDef.fps*seconds),.55,1.75)*(self.UFEWaterPace or 1)*adjust
end

-- Preserve the current pose and the clip's own speed cues across acceleration.
function ENT:UFEStridePace(now,frame)
    local rate=self:UFETravelRate(self.UFEIndex,self.UFEState,self.UFEInputRate)*self.UFEDef.fps/60
    if math.abs(rate-self.UFEBaseRate)<.012*rate then return end
    local speed=self.UFESourceRate*rate/self.UFEBaseRate
    self.UFEStart=now-frame/(60*speed)
    self.UFEBaseRate,self.UFESourceRate,self.UFERate=rate,speed,speed
    self.UFEBodyRate=speed*self.UFEBodyRatio
    self:SetPlaybackRate(self.UFEBodyRate)
end

-- Interpolate in world units. Applying the new unscaled hull on the first
-- frame can briefly make a shrinking actor wider than it was at full size.
function ENT:UFEHullStep()
    local d,s,w=self.UFEDef,self.UFESize,self.UFEHullChange
    local r,h=d.r,d.h
    if w then
        if w.curve then
            local elapsed=CurTime()-w.start
            local i=math.min(#w.curve,math.floor(elapsed/w.step)+1)
            if i~=w.index then
                w.index=i
                self:SetModelScale(Lerp(w.curve[i],w.s,s),math.max(0,i*w.step-elapsed))
            end
        end
        local current=self:GetModelScale()
        if math.abs(current-s)<.0001 then self.UFEHullChange=nil
        else
            local u=math.Clamp((current-w.s)/(s-w.s),0,1)
            r,h,s=w.r+(r-w.r)*u,w.h+(h-w.h)*u,current
        end
    end
    self:SetCollisionBounds(Vector(-r/s,-r/s,0),Vector(r/s,r/s,h/s))
end

-- Allegiance is per actor. Never put it in a shared roster or clip table.
function ENT:UFEAllegiance()
    local native=roster[self.UFENative or self.UFEId]
    local side=self.UFEPersonal and self.UFEPersonal.side
    local friendly=self.UFEEscort~=nil or side==1 or side~=2 and native.hero
    self.UFEDef.hero=friendly
    self.UFEDef.allyBeast=friendly and (native.allyBeast or not native.hero) or false
end

-- Count combatants currently engaging this actor, not the whole map.
local function surrounded(self,now)
    if now<(self.UFENextCount or 0) then return end
    self.UFENextCount=now+.25
    local count=0
    local here=self:GetPos()+Vector(0,0,self.UFEDef.h*.57)
    for _,e in ipairs(ents.FindInSphere(here,1450*math.max(1,self.UFESize))) do
        local attacking=e.IsUFE and e.UFETarget==self or not e.IsUFE and e:IsNPC() and e:GetEnemy()==self
        if attacking and self:UFEHostile(e) and not e.UFEFlee and not e.UFEStun then
            local p=e.IsUFE and (e:GetPos()+Vector(0,0,e.UFEDef.h*.57)) or e:WorldSpaceCenter()
            if not util.TraceLine({start=here,endpos=p,mask=MASK_SOLID_BRUSHONLY,filter=self}).Hit then
                count=count+1
                if count==8 then break end
            end
        end
    end
    self.UFEPressure=count>1 and count-1 or nil
end

function ENT:UFETuneTick(now)
    local v=self.UFEPersonal
    if not v then return end
    if v.solo then surrounded(self,now) end
    if v.instant then
        self.UFENextSpecial,self.UFENextRanged,self.UFENextMove,self.UFENextThrow=0,0,0,0
        self.UFECloseUntil=0
    end
    if v.mana then
        local g=self.UFEDef.gauge
        if g then self.UFEGauge=g[#g] end
        self.UFEReserve,self.UFERestAt=nil,nil
    end
    if self.UFEGod then
        if self:Health()~=self:GetMaxHealth() then self:SetHealth(self:GetMaxHealth()) end
    elseif (v.regen or 0)>0 then
        local dt=math.Clamp(now-(self.UFERegenTime or now),0,.25)
        self.UFERegenTime=now
        local hp,cap=self:Health(),self:GetMaxHealth()
        if hp>=cap or self.UFELink then self.UFERegenCarry=0 return end
        local amount=(self.UFERegenCarry or 0)+dt*cap*v.regen/1000
        local n=math.floor(amount)
        self.UFERegenCarry=amount-n
        if n>0 then self:SetHealth(math.min(cap,hp+n)) end
    end
end

function ENT:UFEApplySize(duration,curve)
    local d=roster[self.UFEId]
    local s=self.UFESize
    -- Source scales the bounding box and bone matrices internally.
    -- The first shadow pass can precede client initialization.
    local a,b=self:GetModelRenderBounds()
    self:DrawShadow(math.max(b.x-a.x,b.y-a.y,b.z-a.z)*s<=4096)
    -- The compiled light sample stays at full height inside low ceilings.
    if s<1 then
        -- Activate resets the lighting origin after Initialize.
        timer.Simple(0,function()
            if IsValid(self) and self.UFESize<1 then self:SetLightingOriginEntity(self) end
        end)
    elseif self:GetLightingOriginEntity()==self then self:SetLightingOriginEntity(NULL) end
    self.UFEHullChange=duration and {s=self:GetModelScale(),r=self.UFEDef.r,h=self.UFEDef.h} or nil
    if curve then
        local w=self.UFEHullChange
        w.curve,w.start,w.step=curve,CurTime(),duration/#curve
    else self:SetModelScale(s,duration or 0) end
    local r,h=self:UFEHullAt(s)
    self.UFEDef=setmetatable({h=h,r=r,front=d.front*s},{__index=d})
    self:UFEHullStep()
    self:UFEAllegiance()
    if self.UFEPersonal and self.UFEPersonal.mana and d.gauge then self.UFEGauge=d.gauge[#d.gauge] end
    local human=humanPace(self)
    self.UFEHumanStep=human and 18 or nil
    self.loco:SetStepHeight(self.UFEHumanStep or math.max(12,29*s))
    self.loco:SetJumpHeight(human and 18 or 60*s)
    self.loco:SetAcceleration(human and 810 or 815*s)
    self.loco:SetDeceleration(human and 1190 or 1190*s)
    self.UFENearTime,self.UFENextSearch,self.UFEOpenUntil,self.UFESteerTime=0,0,0,0
    -- A route through a low opening is still usable by the smaller hull.
    if not self.UFECompact or s~=.30 then self.UFEPath=nil end
    self.UFEBypass,self.UFEPush=nil,nil
    self.UFEHome,self.UFEPatrol,self.UFENextRest=nil,nil,nil
end

function ENT:UFEApplyTuning(custom,current)
    local v=custom or defaults
    self.UFEFriends,self.UFEEnemies=defaults.friends,defaults.enemies
    self.UFEReactions=defaults.reactions
    self.UFEToughness=(v.toughness or defaults.toughness)/100
    self.UFEIntroActs,self.UFEIdleActs=defaults.intro,defaults.idle
    self.UFEPersonal=custom
    self.UFEChipTarget=nil
    self.UFEPressure,self.UFENextCount,self.UFERiseGuard=nil,nil,nil
    self.UFEGod=custom and v.god or false
    self.UFEImmune=self.UFEGod or v.immune
    self.UFERegenCarry,self.UFERegenTime=0,nil
    if not custom then self.UFEFormSkills=nil end
    if self.UFESize then self:UFEAllegiance() end
    if self.UFEGod then self.UFEStagger,self.UFEPush,self.UFEHeldBy=0,nil,nil end
    self.UFEDamageScale=v.damage/100
    local base=roster[self.UFENative or self.UFEId].hp
    local maximum=custom and v.hp or v.fixed>0 and v.fixed or math.max(1,math.Round(base*v.hp/100))
    local old=self:GetMaxHealth()
    local hp=maximum
    if self.UFESize and old>0 then hp=math.Round(maximum*self:Health()/old) end
    self:SetMaxHealth(maximum)
    self:SetHealth(self.UFEGod and maximum or math.Clamp(current or hp,1,maximum))
    self.UFEHealthFactor=maximum/base
    local s=v.size/100
    if self.UFECompact then
        local c=self.UFECompact
        if s>self.UFESize then
            if c.size~=s then c.size,c.check=s,nil end
            return
        end
        self.UFECompact=nil
    elseif self.UFEGeneration and not self.UFENative and s>.30 and s>self.UFESize
        and (roster[self.UFEId].n=="sev" or self.UFEDef.hero and self:UFEBlockedSize(s)) then
        self.UFECompact={entry=self:GetPos(),size=s,manual=true}
        return
    end
    if self.UFESize~=s then
        self.UFESize=s
        self:UFEApplySize()
        if self.UFEGeneration then self:UFEFitRoom() end
    end
end

util.AddNetworkString("ufe_tune")
local function allowed(ply,e,driving)
    if not IsValid(ply) then return false end
    if e~=nil and (not IsValid(e) or not (e.IsUFE and e.UFEData or e.UFEUnit and (driving or not e.UFEUnit.passive))
        or e.UFEDead or e:Health()<=0) then return false end
    return game.SinglePlayer() or ply:IsAdmin() or (e~=nil and e:GetCreator()==ply)
end

local editor={allowed=allowed,defaults=function() return defaults end}
local function open(ply,e,saved,sizeOnly)
    if not allowed(ply,e) then return end
    if e then editor.open(ply,e) return end
    net.Start("ufe_tune")
    net.WriteBool(saved==true)
    net.WriteUInt(defaults.size,13)
    net.WriteUInt(defaults.hp,20)
    net.WriteUInt(defaults.damage,14)
    net.WriteBool(defaults.immune)
    if saved then net.WriteBool(sizeOnly==true) end
    net.WriteUInt(defaults.reactions,2)
    net.WriteBool(defaults.friends) net.WriteBool(defaults.enemies)
    net.WriteUInt(defaults.fixed,24)
    net.WriteBool(defaults.keep)
    net.WriteUInt(defaults.seconds,12)
    net.WriteUInt(defaults.revive,7)
    net.WriteBool(defaults.intro) net.WriteBool(defaults.idle) net.WriteBool(defaults.autoHost)
    net.WriteUInt(defaults.toughness,11)
    net.WriteUInt(defaults.incoming,10) net.WriteBool(defaults.smallMelee)
    net.Send(ply)
end
hook.Add("UFEOpenTuner","ufe_tune_menu",open)

net.Receive("ufe_tune",function(length,ply)
    local op=net.ReadUInt(3)
    if op>3 or SysTime()<(ply.UFETuneNext or 0) then return end
    local e
    if op==1 then e=net.ReadEntity() end
    if not allowed(ply,e) then return end
    ply.UFETuneNext=SysTime()+.08
    if op<2 then open(ply,e) return end
    local before=defaults
    if op==3 then
        -- A size shortcut must not commit the other sliders in an open editor.
        local size=net.ReadUInt(13)
        if size~=30 and size~=100 and size~=667 then return end
        defaults.size=size
    else
        local settings={size=net.ReadUInt(13),hp=net.ReadUInt(20),damage=net.ReadUInt(14),immune=net.ReadBool(),reactions=net.ReadUInt(2),
            friends=net.ReadBool(),enemies=net.ReadBool(),fixed=net.ReadUInt(24),
            keep=before.keep,seconds=before.seconds,revive=before.revive,intro=before.intro,idle=before.idle,autoHost=before.autoHost,
            toughness=before.toughness,incoming=before.incoming,smallMelee=before.smallMelee}
        if net.BytesLeft()>=3 then
            settings.keep,settings.seconds,settings.revive=net.ReadBool(),net.ReadUInt(12),net.ReadUInt(7)
            if length>=101 then settings.intro,settings.idle=net.ReadBool(),net.ReadBool() end
            if length>=102 then settings.autoHost=net.ReadBool() end
            if length>=113 then settings.toughness=net.ReadUInt(11) end
            if length>=124 then settings.incoming,settings.smallMelee=net.ReadUInt(10),net.ReadBool() end
        end
        defaults=limits(settings)
        if defaults.keep~=before.keep or defaults.seconds~=before.seconds then
            for _,body in ipairs(ents.FindByClass("prop_ragdoll")) do
                if body:GetNWFloat("UFEBodyUntil",0)>0 then lifetime(body) end
            end
        end
    end
    file.Write(path,util.TableToJSON(defaults))
    for _,npc in ipairs(ents.FindByClass("npc_ufe_*")) do
        if npc.IsUFE then
            npc.UFEReactions=defaults.reactions
            npc.UFEIntroActs,npc.UFEIdleActs=defaults.intro,defaults.idle
            npc.UFEFriends,npc.UFEEnemies=defaults.friends,defaults.enemies
            npc.UFENextSearch=0
        end
        if npc.IsUFE and npc.UFEData and not npc.UFEPersonal and not npc.UFEDead and npc:Health()>0 then npc:UFEApplyTuning() end
    end
    open(ply,nil,true,op==3)
end)
return editor
end
