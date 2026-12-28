-- A pose session only owns the actors its player selected. In single player
-- hiding the controls also holds the surrounding scene until the session ends.
local scene={}
local world
local function hold(studio,e)
    if not IsValid(e) or e:IsPlayer() or e:IsWorld() or e:IsWeapon() or e.UFEViewing
        or e.UFEDriver or studio.still[e] or IsValid(e:GetParent()) then return end
    local move=e:GetMoveType()
    local a={time=CurTime()}
    if e.IsUFE or e.UFEUnit then
        a.rate=e:GetPlaybackRate()
        e:SetPlaybackRate(0)
        a.velocity=e.loco:GetVelocity()
        a.gravity=e.loco:GetGravity()
        e.loco:SetVelocity(vector_origin)
        e.loco:SetDesiredSpeed(0)
        e.loco:SetGravity(0)
        e.UFEStudioStill=true
        e:SetNWBool("ufe_still",true)
    elseif move==MOVETYPE_VPHYSICS then
        a.objects={}
        for i=0,e:GetPhysicsObjectCount()-1 do
            local obj=e:GetPhysicsObjectNum(i)
            if IsValid(obj) and obj:IsMotionEnabled() then
                a.objects[obj]={obj:GetVelocity(),obj:GetAngleVelocity(),obj:IsAsleep()}
                obj:EnableMotion(false)
            end
        end
        a.body=e.UFEActor or e:GetNWFloat("UFEBodyUntil",0)>0
        if a.body then hook.Run("UFEBodyPose",e,true)
        elseif not next(a.objects) then return end
    elseif e:IsNPC() or e:IsNextBot() or move==MOVETYPE_FLY or move==MOVETYPE_FLYGRAVITY or move==MOVETYPE_PUSH then
        a.move,a.velocity=move,e:GetVelocity()
        if e.GetPlaybackRate then a.rate=e:GetPlaybackRate() e:SetPlaybackRate(0) end
        a.think=not e:IsEFlagSet(EFL_NO_THINK_FUNCTION)
        if a.think then e:AddEFlags(EFL_NO_THINK_FUNCTION) end
        e:SetMoveType(MOVETYPE_NONE)
    else return end
    studio.still[e]=a
end

-- Only future combat and recovery deadlines lose time during a scene hold.
local deadlines={
    "UFEStop","UFEReady","UFEBeamEnd","UFEGuardEnd","UFEFollowDeadline",
    "UFENextMove","UFENextSpecial","UFENextRanged","UFENextStun","UFERecoverAt",
    "UFELeaveAt","UFELeaveRetry","UFENextRest","UFENextShare","UFENextReceive","UFENextRescue",
    "UFERestUntil","UFENextRecover",
}

local function resume(studio,e)
    local a=studio.still[e]
    if not a or not IsValid(e) then return end
    studio.still[e]=nil
    if a.objects then
        if a.body then hook.Run("UFEBodyPose",e,false) end
        for obj,v in pairs(a.objects) do
            if IsValid(obj) then
                obj:EnableMotion(true)
                if v[3] then obj:Sleep() else
                    obj:Wake()
                    obj:SetVelocity(v[1])
                    obj:AddAngleVelocity(v[2]-obj:GetAngleVelocity())
                end
            end
        end
        return
    end
    if a.rate then e:SetPlaybackRate(a.rate) end
    if a.move then
        if a.think then e:RemoveEFlags(EFL_NO_THINK_FUNCTION) end
        e:SetMoveType(a.move)
        e:SetLocalVelocity(a.velocity)
        return
    end
    e.UFEStudioStill=nil
    e:SetNWBool("ufe_still",false)
    e.loco:SetGravity(a.gravity)
    if not a.moved then e.loco:SetVelocity(a.velocity) end
    local elapsed=CurTime()-a.time
    if e.UFEStart and not e.UFEPaused then e.UFEStart=e.UFEStart+elapsed end
    for _,name in ipairs(deadlines) do
        if e[name] and e[name]>a.time then e[name]=e[name]+elapsed end
    end
    -- Shift the shared duel once, not once per fighter.
    local duel=e.UFEClash
    if duel and duel.a==e and duel.finish then
        duel.fire,duel.finish=duel.fire+elapsed,duel.finish+elapsed
    end
    if e.UFEStun then
        local w=e.UFEStun
        w.ends=w.ends+elapsed
        if w.after then w.after=w.after+elapsed end
    end
    if e.UFEImitateEnd and not e.UFEPaused then e.UFEImitateEnd=e.UFEImitateEnd+elapsed end
    if e.UFEAway then e.UFEAway.last=e.UFEAway.last+elapsed end
    if e.UFEDrop and not e.UFEPaused then
        e.UFEDrop.launch=e.UFEDrop.launch+elapsed
        if e.UFEDrop.landed then e.UFEDrop.landed=e.UFEDrop.landed+elapsed end
    end
    if e.UFEShell then e.UFEShell.start=e.UFEShell.start+elapsed end
    if e.UFEKick then e.UFEKick=e.UFEKick+elapsed end
    if e.UFEChanging then e.UFEChanging.ready=e.UFEChanging.ready+elapsed end
    if e.UFEWeak then e.UFEWeak.time=e.UFEWeak.time+elapsed end
    if e.UFEHost then
        e.UFEHost.last=e.UFEHost.last+elapsed
        if e.UFEHost.since then e.UFEHost.since=e.UFEHost.since+elapsed end
    end
    if e.UFEWind then
        e.UFEWind.fire=e.UFEWind.fire+elapsed
        e.UFEWind.recover=e.UFEWind.recover+elapsed
    end
end

function scene.pin(e)
    if not IsValid(e) or e.UFEViewFrozen or not e.UFEClip then return end
    local frame=math.Clamp(math.Round(e.UFEFrame or 0),0,e.UFEClip[1]-1)
    e.UFEViewFrozen=true
    e:UFEPlay(e.UFEIndex,"preview",e.UFEInputRate,nil,frame)
end
local function close(p)
    local s=p.UFEStudio
    if not s then return end
    p.UFEStudio,p.UFEActor=nil,nil
    if s==world then
        world=nil
        -- A shared call belongs to the leader, regardless of the squad size.
        if p.UFESquad then
            local elapsed=CurTime()-s.heldAt
            for _,key in ipairs({"assist","danger"}) do
                local order=p.UFESquad[key]
                if order and order.untilTime>s.heldAt then order.untilTime=order.untilTime+elapsed end
            end
        end
        for e in pairs(s.still) do resume(s,e) end
    end
    for e in pairs(s.members) do
        if IsValid(e) and e.UFEViewing==p then e:UFEViewEnd() end
    end
end
function scene.select(p,e)
    local s=p.UFEStudio or {members={},still={}}
    p.UFEStudio=s
    s.hidden,s.expires=false,CurTime()+600
    if IsValid(p.UFEActor) and p.UFEActor~=e then
        if game.SinglePlayer() then scene.pin(p.UFEActor)
        else p.UFEActor:UFEViewEnd() end
    end
    resume(s,e)
    s.members[e]=true
    p.UFEActor=e
    return e.UFEViewing==p
end
function scene.leave(e)
    local p=e.UFEViewing
    if IsValid(p) and p.UFEStudio then p.UFEStudio.members[e]=nil end
    if e.UFEViewGravity then e.loco:SetGravity(e.UFEViewGravity) e.UFEViewGravity=nil end
end
local tag="ufe_studio"
util.AddNetworkString(tag)
net.Receive(tag,function(_,p)
    local mode=net.ReadUInt(2)
    local s=p.UFEStudio
    if not s and mode==1 and game.SinglePlayer() and p:Alive() and not p.UFEDriver then
        s={members={},still={}}
        p.UFEStudio=s
    end
    if not s then return end
    if mode==0 then close(p) return end
    s.expires=CurTime()+600
    if mode==3 then return end
    s.hidden=mode==1
    if not s.hidden then return end
    scene.pin(p.UFEActor)
    if game.SinglePlayer() and not world then
        world=s
        s.heldAt=CurTime()
        for _,e in ipairs(ents.GetAll()) do hold(s,e) end
    end
end)
hook.Add("OnEntityCreated",tag,function(e)
    if world then timer.Simple(0,function() if world then hold(world,e) end end) end
end)
hook.Add("EntityRemoved",tag,function(e)
    if world then world.still[e]=nil end
    if IsValid(e.UFEViewing) and e.UFEViewing.UFEStudio then e.UFEViewing.UFEStudio.members[e]=nil end
end)
hook.Add("PlayerDeath",tag,close)
hook.Add("PlayerSilentDeath",tag,close)
hook.Add("PlayerDisconnected",tag,close)
hook.Add("PreCleanupMap",tag,function()
    for _,p in ipairs(player.GetAll()) do close(p) end
end)
local nextCheck=0
hook.Add("Think",tag,function()
    if world then
        for e,a in pairs(world.still) do
            if IsValid(e) and a.move and a.rate then e:SetPlaybackRate(0) end
        end
    end
    if CurTime()<nextCheck then return end
    nextCheck=CurTime()+2
    for _,p in ipairs(player.GetAll()) do
        if p.UFEStudio and CurTime()>p.UFEStudio.expires then close(p) end
    end
end)
hook.Add("StartCommand",tag,function(p,cmd)
    if not p.UFEStudio or not p.UFEStudio.hidden then return end
    local w=p:GetActiveWeapon()
    if not IsValid(w) or w:GetClass()=="weapon_physgun" then return end
    cmd:RemoveKey(IN_ATTACK)
    if w:GetClass()~="gmod_tool" or w:GetMode()~="ufe_tuner" then cmd:RemoveKey(IN_ATTACK2) end
end)
hook.Add("PhysgunPickup",tag,function(p,e)
    if IsValid(e.UFEViewing) and e.UFEViewing~=p then return false end
    if world and world.still[e] then
        if not (e.IsUFE or e.UFEUnit) then return false end
        world.still[e].moved=true
    end
end)
hook.Add("PhysgunDrop",tag,function(p,e)
    if not (e.IsUFE or e.UFEUnit) or not (e.UFEStudioStill or e.UFEViewing==p) then return end
    -- The physgun releases the locomotor with its last drag velocity.
    local pos,ang=e:GetPos(),e:GetAngles()
    e.loco:SetVelocity(vector_origin)
    timer.Simple(0,function()
        if not IsValid(e) or not (e.UFEStudioStill or e.UFEViewing==p) or e:IsPlayerHolding() then return end
        e:SetGroundEntity(NULL)
        e.loco:SetVelocity(vector_origin)
        e:SetPos(pos)
        e:SetAngles(ang)
    end)
end)
hook.Add("EntityTakeDamage",tag,function(e)
    if world and (world.still[e] or e:IsPlayer()) then return true end
end)
return scene
