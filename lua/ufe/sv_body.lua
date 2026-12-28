return function(ENT,fixed)
local up=Vector(0,0,1)
local sizes=include("ufe/body_sizes.lua")
local rigs=include("ufe/body_rigs.lua")
-- A ragdoll's hands can be lower than the locomotor's step height. Check
-- the footprint of a whole approach and keep its flank until we get there.
local function corpse(e)
    return IsValid(e) and (e.UFEActor or e:GetClass()=="prop_ragdoll")
end

local function route(e,foe,p,goal,dir,reach,first,under)
    local s,r=e.UFESize,e.UFEDef.r
    local side=Vector(-dir.y,dir.x,0)
    local avoid={e,foe}
    local start=avoid
    if under then
        start={e,foe}
        for _,ent in ipairs(ents.FindInBox(p-Vector(r,r,64*s),p+Vector(r,r,25*s))) do
            if corpse(ent) then
                -- Ignoring a whole pile yields a walk straight into the next body.
                if #start>2 then return end
                start[#start+1]=ent
            end
        end
    end
    local margin=r+9*s
    local mins,maxs=Vector(-margin,-margin,1.5*s),Vector(margin,margin,e.UFEDef.h)
    -- A nearby ragdoll can overlap the clearance margin on both sides.
    -- Leave the starting position at the same width as the initial probe.
    local fromMin,fromMax=Vector(-r,-r,1.5*s),Vector(r,r,e.UFEDef.h)
    local function leg(a,b,filter)
        local floor=util.TraceLine({start=b+up*36*s,endpos=b-up*74*s,filter=avoid,mask=MASK_NPCSOLID})
        if floor.StartSolid or not floor.Hit or floor.HitNormal.z<.72 or corpse(floor.Entity) then return end
        b=floor.HitPos
        if util.TraceHull({start=a,endpos=b,mins=a==p and fromMin or mins,maxs=a==p and fromMax or maxs,
            filter=filter,mask=MASK_NPCSOLID}).Hit then return end
        local mid=(a+b)*.5
        if not util.TraceLine({start=mid+up*31*s,endpos=mid-up*68*s,filter=avoid,mask=MASK_NPCSOLID}).Hit then return end
        return b
    end
    for _,extra in ipairs({0,94,205,355,510}) do
        for _,sign in ipairs({first,-first}) do
            local swing=side*sign*(reach+extra*s)
            local a=leg(p,p+swing-dir*(under and r+84*s or 18*s),start)
            if a then
                for _,back in ipairs({0,.76}) do
                    local offset=dir*back*reach
                    local b=leg(a,goal+offset+swing,avoid)
                    if b then
                        local c=leg(b,goal+offset+side*sign*(reach*math.sqrt(1-back^2)),avoid)
                        if c then return {side=sign,a,b,c} end
                    end
                end
            end
        end
    end
end

function ENT:UFEAroundBody(foe,now,gap,close,lane)
    local m,s=self.UFEData.motion,self.UFESize
    if m.walk==m.idle then return end
    local p,goal=self:GetPos(),foe:GetPos()
    local dir=goal-p
    if math.abs(dir.z)>80*s then return end
    dir.z=0
    local dist=dir:Length()
    if dist>close+750*s or dist<1 then return end
    dir:Normalize()
    local q=self.UFEBodyRoute
    if q and (q.foe~=foe or not IsValid(q.body) or q.body:GetPos():DistToSqr(q.pos)>(68*s)^2
        or q.goal:DistToSqr(goal)>(94*s)^2 or now>q.untilTime or self.loco:IsStuck()) then
        self.UFEBodyRoute,self.UFEProbeAt=nil,nil
        if self.loco:IsStuck() then self.loco:ClearStuck() end
        q=nil
    end
    if not q then
        if now<(self.UFEProbeAt or 0) then return q end
        self.UFEBodyRoute=nil
        self.UFEProbeAt=now+.13
        local r=self.UFEDef.r
        local scan={start=p,endpos=p+dir*math.max(0,dist-gap*.62),
            mins=Vector(-r,-r,1.5*s),maxs=Vector(r,r,self.UFEDef.h*.94),filter={self,foe},mask=MASK_NPCSOLID}
        local tr=util.TraceHull(scan)
        local body=tr.Entity
        scan.start,scan.endpos=p+up*5*s,p-up*62*s
        local ground=util.TraceHull(scan).Entity
        local under=corpse(ground) or tr.StartSolid and corpse(body)
        if corpse(ground) then body=ground end
        if not corpse(body) then return end
        local first=lane and (dir.x*lane.y-dir.y*lane.x>0 and 1 or -1) or self.UFEDetour or 1
        q=route(self,foe,p,goal,dir,gap+(close-gap)*.48,first,under)
        if not q then
            -- Keep approaching until the obstruction is inside the vault probe.
            if not under and tr.HitPos:DistToSqr(p)>(160*s)^2 then return end
            self.UFEBodyRoute=false
            return false
        end
        q.foe,q.goal,q.body,q.pos,q.untilTime=foe,goal,body,body:GetPos(),now+8
        self.UFEBodyRoute=q
        self.UFEBypass,self.UFEPath,self.UFEOrbit=nil,nil,nil
    end
    while q[1] and p:DistToSqr(q[1])<(21*s)^2 do table.remove(q,1) end
    if not q[1] then
        self.UFEBodyRoute=nil
        self.UFEFlankedUntil=now+1.4
        self.UFEProbeAt=now+.18
        return
    end
    local run=(q[1]-p):Dot(dir)>90*s
    local id=run and m.run or (q.side==1 and m.left or m.right) or m.walk
    local state=run and "run" or "walk"
    if self.UFEIndex~=id or self.UFEState~=state then self:UFEPlay(id,state,1.05) end
    self.loco:SetDesiredSpeed(self:UFEGroundSpeed(run and 278 or 216))
    self.loco:Approach(q[1],1)
    return true
end

local function bind(body,e)
    e.UFEBody=body
    body.UFEActor=e
    body:AddCallback("PhysicsCollide",function(_,hit)
        if not IsValid(e) or e.UFESize<=1 or not e.UFESettled or e.UFEBody~=body or not hit.HitEntity
            or hit.OurOldVelocity.z>-360 or CurTime()<(e.UFEBodyImpact or 0) then return end
        if not hit.HitEntity:IsWorld() and not (IsValid(hit.HitEntity) and fixed(hit.HitEntity)) then return end
        -- A trailing limb can slap the floor while the pelvis is being lifted
        -- or lying still. For a direct pelvis hit use its pre-impact speed above.
        local pelvis=body:GetPhysicsObjectNum(0)
        if hit.PhysObject~=pelvis and pelvis:GetVelocity().z>-360 then return end
        local tr=util.TraceLine({start=hit.HitPos+up*8,endpos=hit.HitPos-up*12,mask=MASK_SOLID,filter=fixed})
        if tr.Hit and tr.HitNormal.z>.55 then
            e.UFEBodyImpact=CurTime()+.65
            timer.Simple(0,function()
                if IsValid(e) and IsValid(body) and e.UFEBody==body then e:UFESlam(tr,1.5) end
            end)
        end
    end)
    body:SetNWString("UFEBody",e.UFEId)
    body:SetNWString("UFESkin",e:GetUFEColorway())
    body:SetNWFloat("UFEBodyScale",e.UFESize)
    local owner=e:GetCreator()
    if not IsValid(owner) and game.SinglePlayer() then owner=player.GetAll()[1] end
    if IsValid(owner) and owner:IsPlayer() then
        body:SetCreator(owner)
        cleanup.Add(owner,"ufe_bodies",body)
    end
    e:DeleteOnRemove(body)
    body:CallOnRemove("ufe_body",function()
        if IsValid(e) and e.UFEBody==body and not e:IsMarkedForDeletion() then e:Remove() end
    end)
end

local function landed(e,body,limit)
    if not IsValid(e) or not IsValid(body) or e.UFEBody~=body then return end
    local p=body:GetPos()
    local tr=util.TraceLine({start=p,endpos=p-up*43*e.UFESize,filter={e,body},mask=MASK_SOLID})
    if not tr.Hit and CurTime()<limit then
        timer.Simple(.07,function() landed(e,body,limit) end)
        return
    end
    e.UFESettled=true
    hook.Run("UFEBodyLanded",body)
    if tr.Hit then e:UFESlam(tr,1.45) end
end

function ENT:UFEDropBody(velocity)
    local size=math.Round(self.UFESize*100)
    local key=self.UFEId
    if size~=30 and size~=100 and size~=667 then
        local best=sizes[1]
        for _,step in ipairs(sizes) do
            if math.abs(step-size)<math.abs(best-size) then best=step end
        end
        key,size=rigs[key] or "size",best
    end
    local model="models/ufe/bodies/"..key.."_"..size..".mdl"
    local body=ents.Create("prop_ragdoll")
    if not IsValid(body) then self:Remove() return end
    body:SetModel(model)
    body:SetPos(self:GetPos())
    body:SetAngles(self:GetAngles())
    body:Spawn()
    body:Activate()
    body:SetCollisionGroup(COLLISION_GROUP_NONE)
    bind(body,self)
    -- Copy the frame that is being displayed, then let the joints yield to gravity.
    for j=0,body:GetPhysicsObjectCount()-1 do
        local obj=body:GetPhysicsObjectNum(j)
        local name=body:GetBoneName(body:TranslatePhysBoneToBone(j))
        local bone=self:LookupBone(name)
        local m=bone and self:GetBoneMatrix(bone)
        if m then
            obj:SetAngles(m:GetAngles())
            obj:SetPos(m:GetTranslation())
            obj:SetVelocity(velocity)
            obj:Wake()
        end
    end
    self:SetPlaybackRate(0)
    self.UFELanding=nil
    self.UFEBodyMove=self:GetMoveType()
    self:SetMoveType(MOVETYPE_NONE)
    self:SetNoDraw(true)
    timer.Simple(.12,function() landed(self,body,CurTime()+12) end)
end

function ENT:UFEBedside()
    local b=self.UFEBody
    local s=self.UFESize
    local r=self.UFEDef.r
    local at=b:GetPos()
    local filter={self,b}
    local function ground(ent) return ent~=self and not corpse(ent) end
    local function spot(q)
        local tr=util.TraceLine({start=q+up*8*s,endpos=q-up*210*s,filter=ground,mask=MASK_NPCSOLID})
        if tr.StartSolid or not tr.Hit or tr.HitNormal.z<.64 or tr.HitSky then return end
        local p=tr.HitPos+up*2
        local check=util.TraceHull({start=p,endpos=p+up,mins=Vector(-r,-r,0),maxs=Vector(r,r,self.UFEDef.h),
            filter=filter,mask=MASK_NPCSOLID})
        if not check.Hit and not check.StartSolid then return p end
    end
    local direct=spot(at)
    if direct then return direct end
    -- Trace to solid ground under the pile, but require an empty standing hull.
    for ring=1,3 do
        for i=0,7 do
            local q=at+Angle(0,45*i+ring%2*22.5,0):Forward()*(2*r+10*s)*ring
            if not util.TraceLine({start=at,endpos=q,mask=MASK_NPCSOLID,filter=ground}).Hit then
                local p=spot(q)
                if p then return p end
            end
        end
    end
end

function ENT:UFEWakeBody(pos,hp)
    local body=self.UFEBody
    local head=body:GetPhysicsObjectNum(body:TranslateBoneToPhysBone(body:LookupBone("track_014")))
    local yaw=(pos-head:GetPos()):Angle().y
    self.UFEBody,self.UFESettled,self.UFEDead=nil,nil,nil
    self:DontDeleteOnRemove(body)
    body:Remove()
    self:SetAngles(Angle(0,yaw,0))
    self:SetPos(pos)
    self:SetMoveType(self.UFEBodyMove)
    self:SetCollisionGroup(COLLISION_GROUP_NPC_ACTOR)
    self:SetSolid(SOLID_BBOX)
    self:SetSaveValue("m_lifeState",0)
    self:RemoveFlags(FL_NOTARGET)
    self:SetHealth(self:UFEReviveHP(hp))
    self:SetNWBool("UFECorpse",false)
    for i,material in ipairs(self:GetMaterials()) do
        if material:match("_1_%d$") then self:SetSubMaterial(i-1,nil) end
    end
    self:SetNoDraw(false)
    self.UFEStagger,self.UFENextSearch,self.UFENextMove=0,0,0
    self.UFEPatrol,self.UFEHome,self.UFEWon,self.UFERival=nil,nil,nil,nil
    self.UFELeaveAt,self.UFEPush,self.UFEBypass,self.UFEPath=nil,nil,nil,nil
    self.UFENextRest=CurTime()+5
    self.loco:ClearStuck()
    local id=self.UFEData.motion.up
    self:UFEPlay(id,"up",math.Clamp((self.UFEData.clips[id][1]-1)/(1.45*self.UFEDef.fps),.62,2))
    self:NextThink(CurTime())
end
end
