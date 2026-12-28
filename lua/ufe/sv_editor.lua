return function(ENT,roster,tune,units)
local sheet=include("ufe/editor.lua")
local clash=include("ufe/sv_clash.lua")
local helpers=include("ufe/helpers.lua")
util.AddNetworkString("ufe_list")
util.AddNetworkString("ufe_personal")
util.AddNetworkString("ufe_variant")

-- Entity indices are reused. A second number prevents a stale window
-- (including a window outside the PVS) editing the replacement NPC.
local function entryKey(e)
    return e.UFEUnit and e.UFEUnit.key or e.UFEId
end
local function identity(e)
    net.WriteUInt(e:EntIndex(),16)
    net.WriteUInt(e:GetCreationID(),32)
    net.WriteString(entryKey(e))
    net.WriteString(e.UFEVariant or "")
end

local function available(ply,e)
    return IsValid(e) and tune.allowed(ply,e) and not e.UFEAway and not e.UFEViewing
end

local function rosterFor(ply,focus)
    local list={}
    local candidates=ents.FindByClass("npc_ufe_*")
    table.Add(candidates,ents.FindByClass("npc_ufes_*"))
    for _,e in ipairs(candidates) do
        if available(ply,e) then list[#list+1]=e end
    end
    -- At most 400 records per message, even on very large sandboxes.
    for start=1,math.max(1,#list),400 do
        local last=math.min(start+399,#list)
        net.Start("ufe_list")
        net.WriteBool(start==1)
        net.WriteBool(last==#list)
        net.WriteUInt(IsValid(focus) and focus:EntIndex() or 0,16)
        net.WriteUInt(last-start+1,9)
        for i=start,last do
            local e=list[i]
            identity(e)
            net.WriteBool((e.UFEUnit or e.UFEDef).hero)
            net.WriteUInt(e:Health(),24)
            net.WriteUInt(e:GetMaxHealth(),24)
            net.WriteUInt(math.min(65535,math.Round(ply:GetPos():Distance(e:GetPos()))),16)
            net.WriteBool(e.UFEPersonal~=nil)
        end
        net.Send(ply)
    end
end
tune.open=rosterFor

local function damaging(sp)
    return sp[4]>0 and sp[7].kind~="pacify"
end
local function preference(e)
    -- Use the spawn icon even when a fighter changed form mid-match.
    return "ufe_respawn_"..e:GetClass():sub(9)
end
local function skillSlots(e)
    local skills={}
    if e.UFEUnit then return skills end
    for id,sp in pairs(e.UFEData.skills) do
        if sp[7].kind~="other" then skills[id]=damaging(sp) end
    end
    return skills
end
local function filterPreset(e,v,skills)
    if e.UFEUnit then v.preset=nil return v end
    if v.preset and sheet.unsupported(v.preset.id,#e.UFEData.strikes>0,skills) then
        v.preset=sheet.quick(v,nil,v.preset)
    end
    return v
end
-- The normal Sandbox spawner calls both hooks synchronously. Carry the
-- private card only through that call, even if the spawn is refused.
local spawning
local function saved(ply,e)
    if spawning and spawning.ply==ply and spawning.key==entryKey(e) and (not spawning.actor or spawning.actor==e) then
        spawning.actor=e
        local slots=skillSlots(e)
        return filterPreset(e,sheet.clean(spawning.v,slots),slots)
    end
    local raw=ply:GetPData(preference(e))
    if not raw or raw=="off" then return end
    local v=util.JSONToTable(raw)
    if not istable(v) then return end
    if not e.UFEUnit and istable(v.forms) then
        v.moves=v.forms[e.UFEId]
        e.UFEFormSkills=v.forms
    end
    local skills=skillSlots(e)
    return filterPreset(e,sheet.clean(v,skills),skills)
end

-- Sandbox sets the creator after Initialize. Use the requested size for the
-- first clearance check, before a small character is moved out of a room.
local pending
hook.Add("PlayerSpawnNPC","ufe_spawn_size",function(ply,class)
    if type(class)=="string" and roster[class:sub(9)] then
        pending={ply=ply,class=class,tick=engine.TickCount()}
    end
end)
function ENT:UFESpawnPreset()
    if self.UFEReinforcement or not pending or pending.class~=self:GetClass() then return end
    local request=pending
    pending=nil
    if request.tick~=engine.TickCount() or not IsValid(request.ply) then return end
    if self.SpawnFlags or self:GetCreator()==request.ply then return saved(request.ply,self) end
end
hook.Add("PlayerSpawnedNPC","ufe_saved_character",function(ply,e)
    if not IsValid(e) or e.UFEDead or e.UFEReinforcement then return end
    if not (e.IsUFE and e.UFEData or e.UFEUnit and not e.UFEUnit.passive) then return end
    local v=saved(ply,e)
    if spawning and spawning.actor==e then
        e.UFEVariant=spawning.name
        e:SetNWString("UFEVariant",e.UFEVariant)
    end
    if v then e:UFEEdit(v) end
end)

local function reply(ply,e,op)
    local own=e.UFEPersonal
    local v=sheet.clean(own or e.UFEUnit and {} or tune.defaults(),{})
    v.hp=e:GetMaxHealth()
    v.moves=e.UFEFormSkills and e.UFEFormSkills[e.UFEId] or {}
    local g=e.UFEDef and e.UFEDef.gauge
    local energy=g and e.UFEGauge/g[#g] or e.UFEReserve or 1
    net.Start("ufe_personal")
    net.WriteUInt(op,2)
    identity(e)
    net.WriteBool(own~=nil)
    net.WriteBool((e.UFEUnit or e.UFEDef).hero)
    net.WriteUInt(e:Health(),24)
    net.WriteUInt(math.Clamp(math.Round(energy*100),0,100),7)
    local slots,beam=skillSlots(e),0
    net.WriteUInt(table.Count(slots),6)
    for id,damage in pairs(slots) do
        local sp=e.UFEData.skills[id]
        if damage and (sp[2]=="ray" or sp[2]=="arc") and sp[7].kind~="team" and sp[7].kind~="defense" then
            beam=clash.beam(e,id) and 2 or math.max(beam,1)
        end
        net.WriteUInt(id,12)
        net.WriteString(sp[7].title or "")
        net.WriteBool(damage)
        net.WriteString(sp[7].area or "one")
    end
    sheet.write(v)
    net.WriteBool(not e.UFEUnit and #e.UFEData.strikes>0)
    net.WriteBool(not e.UFEVariant and ply:GetPData(preference(e))~="off")
    net.WriteUInt(beam,2)
    if op==0 and e.UFEUnit then
        for _,name in ipairs(sheet.supportActions) do
            local id=e:LookupSequence(name)
            net.WriteUInt(id>=0 and math.Round(e:SequenceDuration(id)*30)+1 or 0,16)
        end
    elseif op==0 then
        local d=e.UFEData
        local poses=sheet.poses(d,helpers[e.UFEId])
        net.WriteUInt(table.Count(poses),10)
        for j,kind in pairs(poses) do
            local clip=d.clips[j]
            net.WriteUInt(j,12)
            net.WriteUInt(kind,4)
            net.WriteUInt(clip[1],16)
            local hands={}
            if d.groups.prop then hands[1]={0,18,d.groups.prop,d.props[j] or 0} end
            for _,cmd in ipairs(clip[3]) do
                if cmd[2]==18 and not (e.UFEId=="fe3_mag" and cmd[3]==d.groups.hand1) then hands[#hands+1]=cmd end
            end
            net.WriteUInt(#hands,8)
            for _,cmd in ipairs(hands) do
                net.WriteUInt(math.max(0,cmd[1]),16)
                net.WriteUInt(cmd[3],8)
                net.WriteUInt(cmd[4],8)
            end
        end
    end
    net.Send(ply)
end

local reactions={hurt=true,fall=true,up=true,thrown=true,caught=true,stun=true,captured=true}
local function reset(e)
    e.UFERival,e.UFEWideTarget,e.UFEWideSight,e.UFEClashReply=nil,nil,nil,nil
    e.UFENextSearch,e.UFENextWide,e.UFENextMove=0,0,0
    e.UFEChance,e.UFEMate,e.UFEPatient,e.UFELanes,e.UFEPath=nil,nil,nil,nil,nil
    e.UFEHunt,e.UFEFlee,e.UFELeaveAt,e.UFETraps=nil,nil,nil,nil
    if e.UFELink then e:UFECancelLife() end
    e.UFETarget=nil
    if not e.UFEAway and not e.UFEViewing and not e.UFEDrop and not e.UFEResize and e.UFEState~="intro" then
        e:UFEIdle()
    end
end
local function changeSide(e)
    reset(e)
    for _,a in ipairs(ents.FindByClass("npc_ufe_*")) do
        if a~=e and a.IsUFE and a.UFEDef and not a.UFEDead then
            a.UFENextSearch,a.UFENextWide=0,0
            if a.UFETarget==e or a.UFEMate==e or a.UFEPatient==e or a.UFERival==e or a.UFEPair==e
                or a.UFEHunt and a.UFEHunt.foe==e then reset(a) end
        end
    end
    for _,a in ipairs(ents.FindByClass("npc_*")) do
        if not a.IsUFE and a:IsNPC() then e:UFEHostile(a,false,true) end
    end
end

function ENT:UFESquadChanged()
    local before=self.UFEDef.hero
    self:UFEAllegiance()
    if before~=self.UFEDef.hero then changeSide(self) else reset(self) end
end

function ENT:UFEEdit(v,current,energy)
    local before=self.UFEDef.hero
    local previous=self.UFEPersonal
    if v then
        self.UFEFormSkills=self.UFEFormSkills or {}
        self.UFEFormSkills[self.UFEId]=v.moves
    end
    self:UFEApplyTuning(v,current)
    self:SetUFEColorway(v and sheet.pack(v.look) or "")
    self:SetUFESide(v and v.side or 0)
    if before~=self.UFEDef.hero then changeSide(self) end
    if self.UFEGod and reactions[self.UFEState] then
        local attacker=self.UFEPair
        if IsValid(attacker) then attacker:UFEIdle() end
        self:UFEIdle()
    end
    if previous and previous.instant and not (v and v.instant) then
        self.UFECloseUntil=nil
    end
    if energy then
        local g=self.UFEDef.gauge
        if g then self.UFEGauge=g[#g]*energy/100
        else self.UFEReserve,self.UFERestAt=energy/100,CurTime()+6 end
    end
    self:UFETuneTick(CurTime())
end

local function allowRequest(ply)
    local now=SysTime()
    local tokens=math.min(12,(ply.UFEEditTokens or 12)+(now-(ply.UFEEditStamp or now))*12)
    ply.UFEEditStamp=now
    ply.UFEEditTokens=math.max(0,tokens-1)
    return tokens>=1
end
net.Receive("ufe_variant",function(bits,ply)
    if bits>4096 or spawning or not Spawn_NPC or not allowRequest(ply) then return end
    local key,name=net.ReadString(),sheet.cardName(net.ReadString())
    local unit=units and units[key]
    if not (roster[key] or unit and unit.spawn and not unit.passive) or not name then return end
    spawning={ply=ply,key=key,name=name,v=sheet.read()}
    local ok,err=pcall(Spawn_NPC,ply,(unit and "npc_ufes_" or "npc_ufe_")..key,"")
    spawning,pending=nil,nil
    if not ok then ErrorNoHaltWithStack(err) end
end)
net.Receive("ufe_list",function(_,ply)
    if allowRequest(ply) then rosterFor(ply) end
end)
net.Receive("ufe_personal",function(bits,ply)
    if bits>4096 or not allowRequest(ply) then return end
    local op=net.ReadUInt(2)
    local e=Entity(net.ReadUInt(16))
    local uid,key=net.ReadUInt(32),net.ReadString()
    if not available(ply,e) or uid~=e:GetCreationID() or key~=entryKey(e) then
        net.Start("ufe_personal") net.WriteUInt(3,2) net.Send(ply)
        return
    end
    if op==1 then
        local current,energy=net.ReadUInt(24),net.ReadUInt(7)
        local skills=skillSlots(e)
        local v=filterPreset(e,sheet.read(skills),skills)
        local remember,quick=net.ReadBool(),net.ReadUInt(2)
        if quick>0 and not e.UFEUnit and not sheet.unsupported(quick,#e.UFEData.strikes>0,skills) then
            v.preset=sheet.quick(v,quick,v.preset)
        end
        e:UFEEdit(v,current>0 and current or nil,energy<=100 and energy or nil)
        if e.UFEVariant then reply(ply,e,op) return end
        if remember then
            local copy=table.Copy(v)
            copy.forms=e.UFEFormSkills
            copy.moves=nil
            ply:SetPData(preference(e),util.TableToJSON(copy))
        else
            ply:SetPData(preference(e),"off")
        end
    elseif op==2 then
        if not e.UFEVariant then ply:RemovePData(preference(e)) end
        e:UFEEdit()
    elseif op~=0 then return end
    reply(ply,e,op)
end)
end
