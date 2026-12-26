return function(ENT,roster,tune)
local sheet=include("ufe/editor.lua")
util.AddNetworkString("ufe_list")
util.AddNetworkString("ufe_personal")

-- Entity indices are reused. A second number prevents a stale window
-- (including a window outside the PVS) editing the replacement NPC.
local function identity(e)
    net.WriteUInt(e:EntIndex(),16)
    net.WriteUInt(e:GetCreationID(),32)
    net.WriteString(e.UFEId)
end

local function available(ply,e)
    return IsValid(e) and tune.allowed(ply,e) and not e.UFEAway and not e.UFEViewing
end

local function rosterFor(ply,focus)
    local list={}
    for _,e in ipairs(ents.FindByClass("npc_ufe_*")) do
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
            net.WriteBool(e.UFEDef.hero)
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
    return "ufe_respawn_"..e.UFEId
end
local function skillSlots(e)
    local skills={}
    for id,sp in pairs(e.UFEData.skills) do skills[id]=damaging(sp) end
    return skills
end
hook.Add("PlayerSpawnedNPC","ufe_saved_character",function(ply,e)
    if not IsValid(e) or not e.IsUFE or e.UFEDead or not e.UFEData or e.UFEReinforcement then return end
    local raw=ply:GetPData(preference(e))
    if not raw then return end
    local v=util.JSONToTable(raw)
    if not istable(v) then return end
    e:UFEEdit(sheet.clean(v,skillSlots(e)))
end)

local function reply(ply,e,op)
    local own=e.UFEPersonal
    local v=sheet.clean(own or tune.defaults(),{})
    v.hp=e:GetMaxHealth()
    v.moves=e.UFEFormSkills and e.UFEFormSkills[e.UFEId] or {}
    local g=e.UFEDef.gauge
    local energy=g and e.UFEGauge/g[#g] or e.UFEReserve or 1
    net.Start("ufe_personal")
    net.WriteUInt(op,2)
    identity(e)
    net.WriteBool(own~=nil)
    net.WriteBool(e.UFEDef.hero)
    net.WriteUInt(e:Health(),24)
    net.WriteUInt(math.Clamp(math.Round(energy*100),0,100),7)
    net.WriteUInt(table.Count(e.UFEData.skills),6)
    for id,sp in pairs(e.UFEData.skills) do
        net.WriteUInt(id,12)
        net.WriteString(sp[7].title or "")
        net.WriteBool(damaging(sp))
        net.WriteString(sp[7].area or "one")
    end
    sheet.write(v)
    net.WriteBool(ply:GetPData(preference(e))~=nil)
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
net.Receive("ufe_list",function(_,ply)
    if allowRequest(ply) then rosterFor(ply) end
end)
net.Receive("ufe_personal",function(bits,ply)
    if bits>4096 or not allowRequest(ply) then return end
    local op=net.ReadUInt(2)
    local e=Entity(net.ReadUInt(16))
    local uid,key=net.ReadUInt(32),net.ReadString()
    if not available(ply,e) or uid~=e:GetCreationID() or key~=e.UFEId then
        net.Start("ufe_personal") net.WriteUInt(3,2) net.Send(ply)
        return
    end
    if op==1 then
        local current,energy=net.ReadUInt(24),net.ReadUInt(7)
        local v=sheet.read(skillSlots(e))
        if net.ReadBool() then ply:SetPData(preference(e),util.TableToJSON(v))
        else ply:RemovePData(preference(e)) end
        e:UFEEdit(v,current>0 and current or nil,energy<=100 and energy or nil)
    elseif op==2 then ply:RemovePData(preference(e)) e:UFEEdit()
    elseif op~=0 then return end
    reply(ply,e,op)
end)
end
