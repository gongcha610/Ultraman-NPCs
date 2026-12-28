return function(ENT,route)
local up=Vector(0,0,1)
local aliens={mag=true,baba=true,bal=true,mefi=true,dada=true}
local free={idle=true,walk=true,run=true,rest=true,taunt=true}
local function alive(e)
    return IsValid(e) and not e.UFEDead and not e.UFEAway and not e.UFEViewing and e:Health()>0
end

local function screened(a,b)
    return util.TraceHull({start=a,endpos=b,mins=Vector(-1,-1,-1),maxs=Vector(1,1,1),filter=route.fixed,mask=MASK_SOLID}).Hit
end

function ENT:UFEAlien()
    return aliens[self.UFEDef.n]
end

function ENT:UFECanFlee(foe,count)
    local cap=self:GetMaxHealth()
    return not self.UFEDef.hero and self:Health()*4<cap
        and (count>=2 or self:Health()*math.max(1,foe:GetMaxHealth())<foe:Health()*cap)
end

function ENT:UFEHideHeal(w,now)
    local ticks=math.Clamp(math.floor(now-w.hidden)-4,0,8)
    local healed=math.Round(self:GetMaxHealth()*.01*ticks)
    if healed>w.healed then
        self:SetHealth(math.min(self:GetMaxHealth(),self:Health()+healed-w.healed))
        w.healed=healed
    end
end

local function run(e,at,walk)
    local state=walk and "walk" or "run"
    e.loco:FaceTowards(at)
    if (at-e:GetPos()):GetNormalized():Dot(e:GetForward())<.68 then
        e:UFEIdle()
        return
    end
    if e.UFEState~=state then e:UFEPlay(e.UFEData.motion[state],state) end
    e.loco:SetDesiredSpeed(e:UFEGroundSpeed(walk and 112 or 300))
    e.loco:Approach(at,1)
end

-- Look for a real roof and a continuous, traversable floor. A wall or a
-- crowd is not a hiding place, even when it blocks the opponent's view.
local function doorway(e,heading,size,threat)
    local p=e:GetPos()
    local _,h=e:UFEHullAt(size)
    for _,turn in ipairs({0,35,-35,70,-70,105,-105}) do
        local dir=Angle(0,heading+turn,0):Forward()
        for _,step in ipairs({415,245,650}) do
            local q=p+dir*step
            if screened(q+up*(h+2),q+up*e.UFEDef.h) and route.safe(e,p,q,false,size)
                and (not threat or route.room(e,q,size) and screened(threat:WorldSpaceCenter(),q+up*h*.5)) then
                return q
            end
        end
    end
end

local function partner(e,now)
    local best,dist
    for _,a in ipairs(ents.FindInSphere(e:GetPos(),820*math.max(1,e.UFESize))) do
        if a~=e and a.IsUFE and alive(a) and a:UFEAlien() and not a.UFEDef.hero and free[a.UFEState]
            and not a.UFEFlee and not a.UFEPair and not a.UFELink and a.loco:IsOnGround()
            and now>=(a.UFENextLend or 0) and not screened(a:WorldSpaceCenter(),e:WorldSpaceCenter()) then
            local d=e:GetPos():DistToSqr(a:GetPos())
            if not dist or d<dist then best,dist=a,d end
        end
    end
    return best
end

local function shelter(e,w,heading,now)
    if e.UFECompact or e.UFEDef.h<=112 then return end
    local a
    if not e:UFEAlien() then
        a=partner(e,now)
        if not a then return end
    end
    local size=math.min(.30,72*e.UFESize/e.UFEDef.h)
    if not a and e:UFECanResize() then size=.30 end
    local goal=doorway(e,heading,size,w.foe)
    if not goal then return end
    if a then
        local d=a.UFEData
        local id=a.UFEId=="fe0_baba" and 162 or d.motion.taunt or d.motion.guard
        a:SetAngles(Angle(0,(e:GetPos()-a:GetPos()):Angle().y,0))
        if not a:UFEPlay(id,"lend",(d.clips[id][1]-1)/(1.24*a.UFEDef.fps)) then return end
        a.loco:SetVelocity(vector_origin)
        a:SetNWEntity("UFEScaleAlly",e)
        a:SetNWFloat("UFEScaleTime",now)
        a.UFENextLend=now+8
    end
    w.goal,w.size,w.helper=goal,size,a
    return route.begin(e,false,w)
end

local function finish(e,now)
    e.UFEFlee=nil
    e.UFENextRetreat=now+20
    e.UFENextSearch,e.UFENextMove=0,0
    e:UFEIdle()
end

local function escape(e,yaw,foe)
    local p=e:GetPos()
    local freePath
    for _,turn in ipairs({0,-38,38,76,-76,110,-110}) do
        local dir=Angle(0,yaw+turn,0):Forward()
        for _,reach in ipairs({485,182}) do
            local q=p+dir*math.Clamp(reach*e.UFESize,112,1440)
            if route.safe(e,p,q,true,e.UFESize) then
                if screened(foe:WorldSpaceCenter(),q+up*e.UFEDef.h*.5) then return q,true end
                freePath=freePath or q
                break
            end
        end
    end
    return freePath,false
end

function ENT:UFERetreat(now,foe)
    local w=self.UFEFlee
    if not w then
        if not foe or self.UFEDef.hero or self:Health()*4>=self:GetMaxHealth()
            or now<(self.UFENextRetreat or 0) or self.UFEData.motion.run==self.UFEData.motion.idle
            or self.UFEPair or not self.loco:IsOnGround() then return end
        local count=0
        for _,a in ipairs(ents.FindInSphere(self:GetPos(),1150*math.max(self.UFESize,1))) do
            if alive(a) and (a.IsUFE and a.UFETarget==self or a:IsNPC() and a:GetEnemy()==self)
                and self:UFEHostile(a) then count=count+1 end
        end
        if not self:UFECanFlee(foe,count) then self.UFENextRetreat=now+.45 return end
        w={foe=foe,limit=now+5.5,healed=0}
        self.UFEFlee=w
        if self:UFEUltraBody() or self.UFEData.clips[904] then
            if self:UFEFlyAway(foe,now) then self.UFEFlee=nil return true end
        elseif shelter(self,w,(self:GetPos()-foe:GetPos()):Angle().y,now) then return true end
    end
    local p=self:GetPos()
    if w.hidden then
        if w.hit or now-w.hidden>=12.5 then finish(self,now) return end
        if now>=w.check then
            w.check=now+.2
            for _,a in ipairs(ents.FindInSphere(p,1150*math.max(self.UFESize,1))) do
                if self:UFEHostile(a) and not screened(a:WorldSpaceCenter(),self:WorldSpaceCenter()) then
                    finish(self,now)
                    return
                end
            end
            self:UFEHideHeal(w,now)
        end
        self:UFEIdle()
        return true
    end
    if not alive(w.foe) or now>w.limit or w.size and not self.UFECompact then finish(self,now) return end
    if w.hit and now-w.hit<.75 and p:DistToSqr(w.foe:GetPos())<(self.UFEDef.r+w.foe:BoundingRadius())^2 then
        finish(self,now)
        return
    end
    if w.goal and p:DistToSqr(w.goal)<math.max(22,self.UFESize*47)^2 then
        if (w.size or w.cover) and screened(w.foe:WorldSpaceCenter(),self:WorldSpaceCenter()) then
            w.hidden,w.check,w.hit=now,now,nil
            self:UFEIdle()
            return true
        end
        w.goal=nil
    end
    if self.loco:IsStuck() then self.loco:ClearStuck() w.goal=nil end
    if not w.goal then
        local yaw=(p-w.foe:GetPos()):Angle().y
        w.goal,w.cover=escape(self,yaw,w.foe)
        if not w.goal then finish(self,now) return end
    end
    run(self,w.goal)
    return true
end

-- Only the observer's last visible position and heading guide a search.
function ENT:UFEHidden(e)
    return self.UFEDef.hero and IsValid(e) and e.IsUFE and (e.UFEFlee or self.UFEHunt and self.UFEHunt.foe==e)
        and screened(self:WorldSpaceCenter(),e:WorldSpaceCenter())
end

function ENT:UFETrack(foe,now)
    if not self.UFEDef.hero then return end
    local seen=self.UFESeen
    if foe then
        self.UFEHunt=nil
        if foe.IsUFE then
            local p=foe:GetPos()
            local delta=seen and seen.foe==foe and p-seen.at
            local yaw=delta and delta:LengthSqr()>16 and delta:Angle().y or seen and seen.foe==foe and seen.yaw
            self.UFESeen={at=p,foe=foe,yaw=yaw}
        else self.UFESeen=nil end
    elseif seen then
        self.UFESeen=nil
        if alive(seen.foe) and seen.foe.UFEFlee then
            seen.start,seen.check=now,now
            self.UFEHunt=seen
            self.UFEHome,self.UFEPatrol=nil,nil
        end
    end
end

function ENT:UFEHuntStep(now)
    local w=self.UFEHunt
    if not w then return end
    if not alive(w.foe) then self.UFEHunt=nil return end
    if self.UFECompact and not route.smallTarget(self,w.foe) then
        w.goal,w.size=nil,nil
        return
    end
    -- Resume patrol without letting the close-range rule see through cover.
    if now-w.start>19 then return end
    local p=self:GetPos()
    local yaw=w.yaw or (w.at-p):Angle().y
    if now>=w.check then
        w.check=now+.4
        local small=route.smallTarget(self,w.foe)
        if w.size and not small then w.goal,w.size=nil,nil end
        if small and self:UFECanResize() and not self.UFECompact and self.UFEDef.h>112 and p:DistToSqr(w.at)<1000^2 then
            local q=doorway(self,yaw,.30)
            if q then
                w.goal,w.size=q,.30
                return route.begin(self,false,w)
            end
        end
        if not w.size and not w.flew and now-w.start>4 then
            w.flew=self:UFETryFlight(nil,now,Angle(0,yaw,0):Forward())
            if w.flew then return true end
        end
        if not w.visited then
            local q=w.at
            local tr=route.hull(self,p,q,self.UFESize,self)
            if tr.Hit then q=tr.HitPos-(q-p):GetNormalized()*8 end
            if p:DistToSqr(q)<68^2 or not route.safe(self,p,q,true,self.UFESize) then w.visited=true
            else w.goal=q end
        end
        if self.loco:IsStuck() then self.loco:ClearStuck() w.goal=nil end
        if not w.goal or p:DistToSqr(w.goal)<42^2 or not route.safe(self,p,w.goal,true,self.UFESize) then
            w.goal=nil
            for i=1,6 do
                local dir=Angle(0,yaw+math.Rand(-155,155),0):Forward()
                local q=p+dir*math.Clamp(288*self.UFESize,148,720)
                if route.safe(self,p,q,true,self.UFESize) then w.goal=q break end
            end
        end
    end
    if w.goal then run(self,w.goal,w.visited and not w.size) else self:UFEIdle() end
    return true
end
end
