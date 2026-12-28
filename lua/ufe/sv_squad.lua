-- Follow orders are session state. They never replace the owner's saved team.
local squad={}
local netName="ufe_squad"
util.AddNetworkString(netName)

local function eligible(e)
    if not IsValid(e) or not e.UFESquadChanged then return false end
    local d=e.UFEUnit
    return e.IsUFE or d and d.spawn and (not d.vehicle or not d.passive)
end

local function owner(e)
    if eligible(e) and IsValid(e:GetCreator()) then e:SetNWEntity("ufe_order_owner",e:GetCreator()) end
end
hook.Add("OnEntityCreated",netName,function(e)
    if e.IsUFE or e.UFEUnit then timer.Simple(0,function() owner(e) end) end
end)
hook.Add("PlayerSpawnedNPC",netName,function(_,e) owner(e) end)

local function detach(e)
    local a=e.UFEEscort
    if not a then return end
    a.team.members[a.slot],a.team.layout=nil,nil
    if IsValid(a.leader) and not next(a.team.members) then a.leader.UFESquad=nil end
    e.UFEEscort=nil
end
local function setOrder(p,e,id)
    local a=e.UFEEscort
    if id==0 then
        detach(e)
    else
        if not a then
            local team=p.UFESquad or {members={}}
            p.UFESquad=team
            local slot=1
            while team.members[slot] do slot=slot+1 end
            a={leader=p,team=team,slot=slot}
            team.members[slot],e.UFEEscort=e,a
            e:CallOnRemove(netName,detach)
        end
        a.team.layout=nil
        a.hold,a.returning,a.moving=id==2,nil,nil
    end
    e:SetNWInt(netName,id)
    if not e.UFEDead and e:Health()>0 then e:UFESquadChanged()
    elseif e.IsUFE and e.UFEDef then e:UFEAllegiance() end
end
local function clear(p)
    if not p.UFESquad then return end
    for _,e in pairs(p.UFESquad.members) do
        if IsValid(e) then setOrder(p,e,0) end
    end
    p.UFESquad=nil
end
hook.Add("PlayerDeath",netName,clear)
hook.Add("PlayerSilentDeath",netName,clear)
hook.Add("PlayerDisconnected",netName,clear)
hook.Add("UFESquadTransfer",netName,function(e,other)
    local a=e.UFEEscort
    if not a or not eligible(other) then return end
    e.UFEEscort,other.UFEEscort=nil,a
    a.team.members[a.slot],a.team.layout=other,nil
    other:CallOnRemove(netName,detach)
    other:SetNWInt(netName,a.hold and 2 or 1)
    other:UFESquadChanged()
end)

local function order(p,e,id)
    if not p:Alive() or p:InVehicle() or p.UFEDriver or p.UFEStudio or e.UFEStudioStill or not eligible(e) or e:GetCreator()~=p
        or e.UFEDriver or e.UFEDead or e.UFEViewing or e.UFEAway or e:Health()<=0
        or e.UFEEscort and e.UFEEscort.leader~=p or id>2 or id==0 and not e.UFEEscort
        or CurTime()<(p.UFEOrderAt or 0) then return end
    local eye=p:EyePos()
    if eye:DistToSqr(e:NearestPoint(eye))>4096^2 then return end
    p.UFEOrderAt=CurTime()+.16
    if e.UFEPair or e.UFESync or e.UFETeamWalk then id=3
    else setOrder(p,e,id) end
    net.Start(netName)
    net.WriteUInt(id,2)
    net.Send(p)
end
net.Receive(netName,function(_,p)
    local e=net.ReadEntity()
    if IsValid(e) and e:GetCreationID()==net.ReadUInt(32) then order(p,e,net.ReadUInt(2)) end
end)
hook.Add("KeyPress",netName,function(p,key)
    if key~=IN_USE or p.UFEDriver or p.UFEStudio or p:KeyDown(IN_ATTACK) then return end
    local e=p:GetEyeTrace().Entity
    if eligible(e) then order(p,e,e.UFEEscort and not e.UFEEscort.hold and 0 or 1) end
end)

-- Store the actual attacker, not the projectile. A defensive call takes
-- precedence over the leader's last hit even when both happen in one tick.
local function notify(p,foe,defend)
    local team=p.UFESquad
    if not team or not IsValid(foe) or foe.UFEEscort and foe.UFEEscort.team==team
        or not (foe.IsUFE or foe.UFEUnit or foe:IsNPC() or foe:IsNextBot()) then return end
    local key=defend and "danger" or "assist"
    local old=team[key]
    team[key]={foe=foe,untilTime=CurTime()+(defend and 4 or 6)}
    if old and old.foe==foe and old.untilTime>CurTime() then return end
    for _,e in pairs(team.members) do
        if IsValid(e) then e.UFENextSearch,e.UFEScan=0,0 end
    end
end
hook.Add("PostEntityTakeDamage",netName,function(victim,dmg,took)
    if not took or dmg:GetDamage()<=0 then return end
    local attacker=dmg:GetAttacker()
    if not IsValid(attacker) then return end
    notify(victim.UFEDriver and victim.UFEDriver.pilot or victim,attacker,true)
    notify(attacker.UFEDriver and attacker.UFEDriver.pilot or attacker,victim,false)
end)

local function anchor(a)
    local d=a.leader.UFEDriver
    return d and IsValid(d.actor) and d.actor or a.leader
end
local function radius(e)
    return e.IsUFE and e.UFEDef.r or e.UFER or 20
end
-- Four places per row. Use the largest hull in each row so small crew
-- members never stand inside the fighter beside or ahead of them.
local columns={-1,1,-3,3}
local function place(a,leader)
    local team=a.team
    if not team.layout or team.layout<=CurTime() then
        local rows,last={},0
        for slot,e in pairs(team.members) do
            local row=math.ceil(slot/4)
            rows[row]=math.max(rows[row] or 0,radius(e))
            last=math.max(row,last)
        end
        local back=radius(leader)
        for i=1,last do
            if rows[i] then
                local r=rows[i]
                back=back+math.max(72,r+44)
                for j=1,4 do
                    local e=team.members[(i-1)*4+j]
                    if e then
                        local m=e.UFEEscort
                        m.back=back
                        m.side=math.max(88,r+45)*columns[j]
                        m.up=e.UFEUnit and e.UFEUnit.flying and 650+i*105 or 0
                        m.reach=math.sqrt(back*back+m.side*m.side+m.up*m.up)
                    end
                end
                back=back+r
            end
        end
        team.layout=CurTime()+.5
    end
end
function squad.focus(e,normal,now,enemy)
    local a=e.UFEEscort
    if not IsValid(a.leader) or e:GetCreator()~=a.leader then setOrder(nil,e,0) return end
    if a.hold then return end
    local leader=anchor(a)
    local pos=leader:GetPos()
    local flying=e.UFEUnit and e.UFEUnit.flying
    local range=(flying and 3500 or 1700)+radius(e)*3+radius(leader)
    local dist=e:GetPos():DistToSqr(pos)
    place(a,leader)
    if dist>math.max(range,a.reach+360)^2 then a.returning=true end
    if a.returning and dist>math.max(range*.56,a.reach+150)^2 then return end
    a.returning=nil
    local function nearby(b)
        return IsValid(b) and b~=leader and b~=a.leader and b~=e and not b.UFEDead
            and not b.UFEViewing and not b.UFEAway and b:Health()>0 and b:GetPos():DistToSqr(pos)<=range^2
    end
    local function response(call)
        if not call or now>call.untilTime or not nearby(call.foe) then return end
        local b=call.foe
        if e.IsUFE then
            if not e:UFEHostile(b,true) or e:UFEHidden(b) then return end
        elseif not enemy(e,b,true) then return end
        if not b.IsUFE and not b.UFEUnit then e.UFERival,e.UFERivalUntil=b,call.untilTime end
        return b
    end
    return response(a.team.danger) or response(a.team.assist) or (nearby(normal) and normal or nil)
end

-- Alternate sides and leave clearance for the leader and large hulls.
function squad.goal(e)
    local a=e.UFEEscort
    if not IsValid(a.leader) or a.hold then return end
    local leader=anchor(a)
    local axis=Angle(0,leader:GetAngles().y,0)
    place(a,leader)
    local r=radius(e)
    local goal=leader:GetPos()-axis:Forward()*a.back+axis:Right()*a.side
    local delta=goal-e:GetPos()
    delta.z=a.up>0 and delta.z+a.up or 0
    local dist=delta:Length()
    a.moving=dist>(a.moving and 34 or math.max(86,r))
    if a.moving then return leader,delta,dist end
end
function squad.unit(e)
    local _,delta,dist=squad.goal(e)
    if not delta then return Vector(),Angle(0,e:GetAngles().y,0) end
    local dir=delta:GetNormalized()
    if e.UFEUnit.flying then dir=dir*math.min(1,dist/540) end
    return dir,dir:Angle(),dist>720
end
return squad
