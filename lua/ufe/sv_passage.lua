return function(ENT,forms)
local small=.30

local function ultra(e)
    return e:UFEUltraBody() or e.UFEDef.hero and not e.UFEDef.allyBeast
end

local function hull(e,from,to,size,filter)
    local r,h=e:UFEHullAt(size)
    r=r+(filter==e and -.25 or 1)
    return util.TraceHull({start=from,endpos=to,mins=Vector(-r,-r,filter and 12 or 1),
        maxs=Vector(r,r,h+1),mask=MASK_NPCSOLID,filter=filter or e})
end

-- A crowd or a body in the doorway calls for normal avoidance, not a size change.
local function fixed(ent)
    if ent:IsNPC() or ent:IsNextBot() or ent:IsPlayer() then return false end
    local move=ent:GetMoveType()
    if move==MOVETYPE_NONE or move==MOVETYPE_PUSH then return true end
    if move~=MOVETYPE_VPHYSICS or ent:IsRagdoll() then return false end
    local phys=ent:GetPhysicsObject()
    return IsValid(phys) and not phys:IsMotionEnabled()
end

local function safePath(e,p,q,traffic,size)
    size=size or (e.UFECompact and e.UFESize or small)
    if math.abs(p.z-q.z)>18 or hull(e,p,q,size,traffic and e or fixed).Hit then return false end
    local steps=math.ceil((q-p):Length()/56)
    for i=1,steps do
        local at=p+(q-p)*(i/steps)
        local floor=util.TraceLine({start=at+Vector(0,0,13),endpos=at-Vector(0,0,21),filter=fixed,mask=MASK_NPCSOLID})
        if not floor.Hit or floor.HitNormal.z<.68 then return false end
    end
    return true
end

local function room(e,at,size)
    local tr=hull(e,at,at,size)
    return not tr.Hit and not tr.StartSolid
end

function ENT:UFEBlockedSize(size)
    -- Clearance probes include a safety margin. At a jamb that margin can
    -- already be inside the wall while the physical hull is still clear.
    local p=self:GetPos()
    local r,h=self:UFEHullAt(size)
    r=r-.5
    local inside=util.TraceHull({start=p,endpos=p,mins=Vector(-r,-r,12),
        maxs=Vector(r,r,h-.5),mask=MASK_NPCSOLID,filter=fixed})
    return inside.StartSolid
end

-- Only used before the first pose. Prefer space on the requested floor,
-- then check higher ground if the whole level is under a low ceiling.
local function spawnSpot(e,p)
    local size,r=e.UFESize,e.UFEDef.r
    local cameras=ents.FindByClass("sky_camera")
    local step=math.Clamp(size*12,24,96)
    local function floor(at,depth)
        local tr=util.TraceLine({start=at,endpos=at-Vector(0,0,depth),filter=fixed,mask=MASK_NPCSOLID})
        if tr.Hit and not tr.StartSolid and not tr.HitSky and tr.HitNormal.z>=.7 then return tr.HitPos end
    end
    local function supported(q)
        -- The scaled scenery of a 3D skybox can have solid floors too.
        local up=Vector(0,0,16)
        if not util.IsInWorld(q+up) then return false end
        for _,cam in ipairs(cameras) do
            if cam:TestPVS(q+up) and not cam:TestPVS(p+up) then return false end
        end
        for yaw=0,270,90 do
            if not floor(q+Angle(0,yaw,0):Forward()*(r*.65)+Vector(0,0,12),12+step) then return false end
        end
        return true
    end
    for _,lift in ipairs({12,96,math.Clamp(e.UFEDef.h,512,2048)}) do
        local radius=0
        while radius<16384 do
            local angle=radius==0 and 360 or radius<256 and r<256 and 45 or 15
            for yaw=0,359,angle do
                local at=p+Angle(0,yaw,0):Forward()*radius+Vector(0,0,lift)
                local q=floor(at,lift+512)
                -- The centre line can hit the road just below a curb caught
                -- by a giant's outer hull. Stand on the actual contact plane.
                if q and step>24 and radius<=r*3 then
                    local box=util.TraceHull({start=q+Vector(0,0,step),endpos=q,
                        mins=Vector(-r,-r,0),maxs=Vector(r,r,e.UFEDef.h),filter=fixed,mask=MASK_NPCSOLID})
                    if box.Hit and not box.StartSolid and box.HitNormal.z>=.7 then q=box.HitPos end
                end
                if q and room(e,q,size) and supported(q) then return q end
            end
            radius=radius==0 and math.Clamp(r*.25,12,64) or radius*1.5
        end
    end
end

function ENT:UFEFitRoom(spawning)
    if self.UFECompact or self.UFEDef.h<=112 then return end
    local p=self:GetPos()
    -- A non-resizing monster embedded in a wall cannot even take its first step.
    if ultra(self) or not self:UFECanResize() then
        if not spawning or room(self,p,self.UFESize) then return end
        local q=spawnSpot(self,p)
        if not q then return false end
        self:SetPos(q)
        return
    end
    if not spawning then return end
    if not self:UFEBlockedSize(self.UFESize) or hull(self,p,p,small,fixed).Hit then return end
    self.UFECompact={entry=p,size=self.UFESize}
    self.UFESize,self.UFEDoorShot=small,nil
    self:UFEApplySize()
    return true
end

-- At an oblique entrance the next waypoint can be clear at human height
-- even when a straight line to the enemy cuts through the doorpost.
local function lowPassage(e,p,q,size)
    local _,height=e:UFEHullAt(size)
    local function low(at)
        if p:DistToSqr(at)>1000^2 then at=p+(at-p):GetNormalized()*320 end
        local tr=hull(e,p,at,size,fixed)
        return tr.Hit and tr.HitPos:DistToSqr(p)<math.max(200,height)^2 and safePath(e,p,at,false,small)
    end
    if low(q) then return true end
    local path=e.UFEPath
    local step=path and path:IsValid() and path:GetCurrentGoal()
    return step and low(step.pos)
end

local function living(helper)
    return IsValid(helper) and not helper.UFEDead and helper:Health()>0
end

-- These aliens can be set to human size without having the ability to
-- shrink another monster. Keep the rescue ability list independent.
local otherAliens={fe0_hipo=true,fe0_temp=true,asc_gut=true,asc_hip=true,asc_nac=true,asc_tnp=true}
local function smallTarget(e,foe)
    if not living(foe) or foe.IsUFE and ((foe.UFESize or 1)>=1 or foe.UFEHullChange) then return false end
    if not e:UFEHumanHeight(foe) then return false end
    if not ultra(e) then return true end
    if not foe.IsUFE then return false end
    return foe.UFENative=="fe0_baba"
        or not foe.UFEDef.hero and (foe:UFEAlien() or otherAliens[foe.UFEId])
end

-- Two small opponents must not keep each other small after leaving the doorway.
local function pursuingSmall(e,foe,c)
    return not c.manual and smallTarget(e,foe)
        and (not foe.IsUFE or lowPassage(e,e:GetPos(),foe:GetPos(),c.size))
end

local function canGrow(e,p,c,foe)
    if not room(e,p,c.size) then return false end
    if not foe then return true end
    if pursuingSmall(e,foe,c) then return false end
    -- Leave room for the chaser to keep moving during the wind-up and growth.
    if foe.IsUFE and foe.UFETarget==e and foe.UFEDef.h<=112 and not foe.UFECompact then
        local nextPos=foe:GetPos()+foe:GetVelocity()*(e.UFEResize and .49 or .92)-p
        local r,h=e:UFEHullAt(c.size)
        local gap=r+foe.UFEDef.r+1
        if math.abs(nextPos.x)<gap and math.abs(nextPos.y)<gap and nextPos.z<h and nextPos.z> -foe.UFEDef.h then return false end
    end
    return ultra(e) or not lowPassage(e,p,foe:GetPos(),c.size)
end

-- A navmesh edge can touch a jamb. Source can keep requesting forward
-- movement with zero actual velocity and still report IsStuck() == false.
-- Some indoor workshop maps have no navmesh. Expand a few walkable
-- neighbours each tick, then keep the farthest reachable corner.
local function corridor(e,w,p,goal,now)
    if now<(w.retry or 0) or math.abs(p.z-goal.z)>18 then return end
    local scan=w.scan
    if not scan or goal:DistToSqr(scan.goal)>64^2 then
        scan={open={{at=p,x=0,y=0,cost=0,score=0}},seen={[0]=true},goal=goal,count=0}
        w.scan=scan
    end
    local pitch=math.max(32,2*e.UFEDef.r+4)
    for _=1,6 do
        local open=scan.open
        if #open==0 or scan.count>=120 then
            w.scan,w.retry=nil,now+.85
            return
        end
        local best=1
        for i=2,#open do if open[i].score<open[best].score then best=i end end
        local node=table.remove(open,best)
        scan.count=scan.count+1
        if safePath(e,node.at,goal,false,e.UFESize) then
            w.scan=nil
            while node.parent and not safePath(e,p,node.at,true,e.UFESize) do node=node.parent end
            if node.parent then return node.at end
            return
        end
        for x=-1,1 do for y=-1,1 do
            local i,j=node.x+x,node.y+y
            local key=i*256+j
            if not scan.seen[key] then
                local q=node.at+Vector(x*pitch,y*pitch,0)
                if safePath(e,node.at,q,true,e.UFESize) then
                    scan.seen[key]=true
                    local cost=node.cost+(node.at-q):Length()
                    open[#open+1]={x=i,y=j,at=q,parent=node,cost=cost,score=cost+1.4*(q-goal):Length()}
                end
            end
        end end
    end
end

function ENT:UFEDoorSide(goal,now,blocked)
    if self.UFEDef.h>112 then return end
    local p,w=self:GetPos(),self.UFEDoorProgress
    if not w or now-w.last>.32 then
        w={pos=p,since=now}
        self.UFEDoorProgress=w
    end
    w.last=now
    if w.step then
        if now<w.untilTime and p:DistToSqr(w.step)>12^2 then return w.step end
        self.UFEDoorProgress,self.UFEPath,self.UFERepath=nil,nil,0
        local c=self.UFECompact
        if c then c.path,c.check=nil,0 end
        return
    end
    local path=self.UFEPath or self.UFECompact and self.UFECompact.path
    if (blocked or path) and now>=(w.use or 0) then
        w.use=now+.25
        local step=path and path:IsValid() and path:GetCurrentGoal()
        local dir=(step and step.pos or goal)-p
        dir.z=0
        local start=p+Vector(0,0,38)
        local door=util.TraceLine({start=start,endpos=start+dir:GetNormalized()*64,filter=self,mask=MASK_NPCSOLID}).Entity
        if IsValid(door) and door:GetClass()=="prop_door_rotating" and door:GetInternalVariable("m_eDoorState")==0
            and not door:GetInternalVariable("m_bLocked") then
            door:Use(self,self,USE_ON,1)
            w.use=now+1
        end
    end
    -- Some nav edges cut across a projecting wall. Follow its face until
    -- the whole body can turn, with a floor under the alternate segment.
    if blocked and path and path:IsValid() and now>=(w.check or 0) then
        w.check=now+.12
        local step=path:GetCurrentGoal()
        if step and math.abs(step.pos.z-p.z)<=18 then
            local d=step.pos-p
            d.z=0
            local tr=hull(self,p,step.pos,self.UFESize,self)
            if tr.HitWorld and not tr.StartSolid and math.abs(tr.HitNormal.z)<.1 then
                local n=tr.HitNormal
                local turn=p+d+n*(3-d:Dot(n))
                if p:DistToSqr(turn)>32^2 and safePath(self,p,turn,true,self.UFESize) then
                    w.step,w.untilTime=turn,now+.45+(turn-p):Length()/150
                    return turn
                end
            end
        end
    end
    -- Without a navmesh, check both legs of a short turn before walking
    -- into the inside corner. Keep the waypoint until the hull clears it.
    if blocked and now>=(w.check or 0) and p:DistToSqr(goal)<700^2 and not navmesh.IsLoaded() then
        w.check=now+.48
        local d=goal-p
        local mid,side=p+d*.5,Vector(-d.y,d.x,0)*.5
        for _,turn in ipairs({Vector(goal.x,p.y,p.z),Vector(p.x,goal.y,p.z),mid+side,mid-side}) do
            if p:DistToSqr(turn)>22^2 and safePath(self,p,turn,true,self.UFESize)
                and safePath(self,turn,goal,false,self.UFESize) then
                w.step,w.untilTime=turn,now+.5+(turn-p):Length()/150
                return turn
            end
        end
    end
    if blocked and p:DistToSqr(goal)<1500^2 and not navmesh.IsLoaded() then
        local turn=corridor(self,w,p,goal,now)
        if turn then
            w.step,w.untilTime=turn,now+.55+(p-turn):Length()/150
            return turn
        end
    end
    if p:DistToSqr(w.pos)>9^2 then w.pos,w.since=p,now end
    if now-w.since<.45 then return end
    w.since=now
    local dir=goal-p
    dir.z=0
    dir=dir:GetNormalized()
    local side=Vector(-dir.y,dir.x,0)
    for _,width in ipairs({52,-52,82,-82}) do
        local step=p+side*width-dir*10
        if safePath(self,p,step,true) and safePath(self,step,step+dir*88,false) then
            w.step,w.untilTime=step,now+.78
            return step
        end
    end
end

-- Normalized whole-body scale from PSP Seven's entrance, every five frames.
local growth={0,0,0,0,0,.009,.032,.069,.117,.174,.241,.313,.389,.468,.547,.627,.701,.772,.838,.893,.939,.974,.995,1}
local seven={fe3_sev=4,fer_sev=2,fe0_sev=6,asc_sev=2}

function ENT:UFESevenStart()
    if not seven[self.UFEId] or self.UFENative or self.UFEReinforcement or self.UFESize<=small then return end
    self.UFECompact={entry=self:GetPos(),size=self.UFESize}
    self.UFESize=small
    self:UFEApplySize()
    return seven[self.UFEId]
end

function ENT:UFESevenRise(now)
    local id=seven[self.UFEId]
    if not id or self.UFENative then return end
    if self.UFEGeneration==1 and not self.UFECompact then self:UFESevenStart() end
    local c=self.UFECompact
    local seconds=(self.UFEData.clips[id][1]-1)/self.UFEDef.fps
    local rate=math.min(1.08,seconds/1.62)
    if not self:UFEPlay(id,"intro",rate) then return end
    self.UFEIntro={limit=seconds/rate+.15}
    if c and room(self,self:GetPos(),c.size) then
        self.UFESize,self.UFECompact=c.size,nil
        self.loco:SetVelocity(vector_origin)
        local duration=1.56*math.min(2.2,1+.37*math.log(math.max(c.size,1)))
        self:UFEApplySize(duration,growth)
        self:UFEFreeze(duration)
        self:SetNWFloat("UFESevenRise",now+duration*5/#growth)
        self:SetNWFloat("UFESevenLight",duration*.9)
    end
    return true
end

local function exitPoint(e,p,c,foe)
    local away=foe and foe.IsUFE and foe.UFETarget==e and (p-foe:GetPos())
    if (not away or away:Dot(c.entry-p)>0) and room(e,c.entry,c.size) and safePath(e,p,c.entry) then
        -- A pursuer beyond the first few steps can still block the way back.
        if not hull(e,p,c.entry,e.UFESize,e).Hit then return c.entry end
        local dir=(c.entry-p):GetNormalized()
        local side=Vector(-dir.y,dir.x,0)
        for _,step in ipairs({1,-1}) do
            local q=p+side*(step*45)
            if safePath(e,p,q,true) and safePath(e,q,c.entry,true) then return q end
        end
    end
    -- The original body can be wider than the entire local search.
    local reach=e:UFEHullAt(c.size)
    local rings={110,225,430,740}
    if reach+110>740 then rings[5]=reach+110 end
    if reach*2+110>740 then rings[#rings+1]=reach*2+110 end
    local yaw=away and away:Angle().y or 0
    for _,radius in ipairs(rings) do
        for angle=0,315,45 do
            local q=p+Angle(0,yaw+angle,0):Forward()*radius
            if room(e,q,c.size) and safePath(e,p,q,true) then return q end
        end
    end
    -- A corner can hide the original entry. Actors spawned indoors may
    -- have no usable entry at all, so look for a reachable open area.
    if not navmesh.IsLoaded() then return end
    local goal=c.entry
    if not room(e,goal,c.size) then
        goal=nil
        local nearest=2400^2
        for _,area in ipairs(navmesh.Find(p,2400,18,36)) do
            local q=area:GetCenter()
            local dist=p:DistToSqr(q)
            if dist<nearest and room(e,q,c.size) then goal,nearest=q,dist end
        end
    end
    if goal then
        local path,complete=e:UFEPathTo(goal,16)
        if complete then return goal,path end
    end
end

local function begin(e,grow,plan)
    local m=e.UFEData.motion
    local form=forms[e.UFEId]
    local id=e.UFEId=="fe0_baba" and 162 or form and form.id or m.taunt or m.guard
    local frames=e.UFEData.clips[id][1]-1
    local speed=math.min(2.5,frames/(1.24*e.UFEDef.fps))
    if not e:UFEPlay(id,"resize",speed) then return false end
    e.loco:SetVelocity(vector_origin)
    e.UFEResize={grow=grow,foe=e.UFETarget,plan=plan}
    return true
end

function ENT:UFERestoreAllowed()
    local helper=self.UFECompact.helper
    return helper==nil or living(helper)
end

function ENT:UFEResizeStep(elapsed)
    local w=self.UFEResize
    if elapsed>=1.24 then self:UFEIdle() return true end
    if w.done or elapsed<.43 then return end
    local p=self:GetPos()
    local c=self.UFECompact
    if w.grow then
        if not c or not self:UFERestoreAllowed() or not canGrow(self,p,c,living(w.foe) and w.foe) then self:UFEIdle() return true end
        self.UFESize,self.UFECompact=c.size,nil
    else
        local foe,plan=w.foe,w.plan
        if plan then
            if plan~=self.UFEFlee and (self.UFEHunt~=plan or not smallTarget(self,plan.foe)) then self:UFEIdle() return true end
            local a=plan.helper
            if a and (not living(a) or a.UFEState~="lend" or a:GetNWEntity("UFEScaleAlly")~=self)
                or not safePath(self,p,plan.goal,false,plan.size)
                or not hull(self,p,plan.goal,self.UFESize,fixed).Hit then self:UFEIdle() return true end
        elseif self.UFEDef.h<=112 or foe~=self.UFETarget or not smallTarget(self,foe) or not lowPassage(self,p,foe:GetPos(),self.UFESize)
            or not foe.IsUFE and self:UFEDoorCanShoot(foe) then self:UFEIdle() return true end
        self.UFEDoorShot=nil
        self.UFECompact={entry=p,size=self.UFESize,helper=plan and plan.helper}
        self.UFESize=plan and plan.size or small
    end
    w.done=true
    self:UFEEffect(17,p+Vector(0,0,self.UFEDef.h*.5),w.grow and -1 or 0)
    self:UFEApplySize(.49)
end

function ENT:UFEPassage(now,foe)
    local c=self.UFECompact
    if self.UFEDoorShot and (self.UFEDoorShot.foe~=foe or not self:UFEHumanHeight(foe)) then self.UFEDoorShot=nil end
    if not c then
        if self.UFEDef.h<=112 or now<(self.UFENextDoor or 0) or not self:UFECanResize() then return end
        self.UFENextDoor=now+.28
        if self:UFEFitRoom() then return true end
        if not smallTarget(self,foe) or not self.loco:IsOnGround() then return end
        local p,q=self:GetPos(),foe:GetPos()
        if lowPassage(self,p,q,self.UFESize) then
            if foe.IsUFE or not self:UFEDoorCanShoot(foe) then return begin(self,false) end
        else
            self.UFEDoorShot=nil
        end
        return
    end
    local pursuing=foe and pursuingSmall(self,foe,c)
    -- A pilot can recover on clear ground, but controls every step out of cover.
    if pursuing or self.UFEDriver then c.exit,c.path=nil,nil end
    if pursuing or not self.loco:IsOnGround() or not self:UFERestoreAllowed() then return end
    local p=self:GetPos()
    if now>=(c.check or 0) then
        if canGrow(self,p,c,foe) then
            return self:UFESevenRise(now) or begin(self,true)
        end
        if self.UFEDriver or foe and not ultra(self) and (self:UFEBlockedSize(c.size) or lowPassage(self,p,foe:GetPos(),c.size)) then
            c.check=now+.25
            return
        end
        if self.loco:IsStuck() then self.loco:ClearStuck() c.path=nil end
        if not c.path or not c.path:IsValid() then c.exit,c.path=exitPoint(self,p,c,foe) end
        c.check=now+(c.exit and .25 or .9)
    end
    if not c.exit then return end
    local detour=self:UFEDoorSide(c.exit,now)
    local path=c.path and c.path:IsValid() and c.path
    local step=path and path:GetCurrentGoal()
    self.loco:FaceTowards(detour or step and step.pos or c.exit)
    if self.UFEState~="run" then self:UFEPlay(self.UFEData.motion.run,"run") end
    self.loco:SetDesiredSpeed(self:UFEGroundSpeed(300))
    if path and not detour then path:Update(self) else self.loco:Approach(detour or c.exit,1) end
    return true
end

return {hull=hull,fixed=fixed,room=room,safe=safePath,begin=begin,smallTarget=smallTarget}
end
