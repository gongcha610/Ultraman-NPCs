return function(ENT)
local function mayView(ply, e)
    if not IsValid(e) or not e.IsUFE or not e.UFEData or e.UFEDead or e.UFEAway or e.UFEPair then return false end
    if e.UFEViewing and e.UFEViewing~=ply and IsValid(e.UFEViewing) then return false end
    if not game.SinglePlayer() and not ply:IsAdmin() and e:GetCreator()~=ply then return false end
    return ply:GetPos():DistToSqr(e:GetPos())<(2600*math.max(1,e.UFESize))^2
end

function ENT:UFEViewEnd()
    if IsValid(self.UFEViewing) and self.UFEViewing.UFEActor==self then self.UFEViewing.UFEActor=nil end
    self.UFEViewing=nil
    self.UFERepeat=false
    self.UFENextMove=CurTime()+.25
    self.UFENextSearch=0
    if not self.UFEDead then self:UFEPlay(self.UFEData.motion.idle,"idle") end
end

net.Receive("ufe_view",function(_,ply)
    local e=net.ReadEntity()
    if not mayView(ply,e) or (ply.UFEListTime or 0)>CurTime() then return end
    ply.UFEListTime=CurTime()+.28
    if IsValid(ply.UFEActor) and ply.UFEActor~=e then ply.UFEActor:UFEViewEnd() end
    ply.UFEActor=e
    e.UFEViewing=ply
    e.UFEViewLimit=CurTime()+600
    e.UFETarget=nil
    e.UFEPaused=nil
    e.UFEPush=nil
    e.UFERepeat=false
    e.loco:SetVelocity(vector_origin)
    local d=e.UFEData
    e:UFEPlay(d.motion.idle,"preview")
    local labels={}
    local m=d.motion
    for i,id in ipairs({m.idle,m.walk,m.run,m.guard,m.fall,m.up,m.win,m.taunt,m.rest,m.stun,m.tired}) do
        if not labels[id] then labels[id]=i end
    end
    net.Start("ufe_view")
    net.WriteEntity(e)
    net.WriteUInt(table.Count(d.clips),10)
    for j,c in pairs(d.clips) do
        local sound, effect, hit=0,0,0
        for _,v in ipairs(c[3]) do
            if v[2]==16 or v[2]==17 or v[2]==41 then sound=sound+1
            elseif v[2]==0 or v[2]==24 then hit=hit+1
            elseif v[2]==20 or v[2]==22 or v[2]==9 then effect=effect+1 end
        end
        local skill=d.skills[j]
        net.WriteUInt(j,10)
        net.WriteUInt(c[1],16)
        net.WriteUInt(c[2],4)
        net.WriteUInt(c[5],7)
        net.WriteUInt(c[6],10)
        net.WriteUInt(labels[j] or 0,4)
        net.WriteUInt(skill and skill[1] or 0,6)
        if skill then
            local meta=skill[7]
            net.WriteString(meta.title)
            net.WriteString(meta.kind)
            net.WriteString(meta.area)
            net.WriteUInt(meta.cost,12)
        end
        net.WriteUInt(math.min(sound,255),8)
        net.WriteUInt(math.min(effect+(skill and 1 or 0),255),8)
        net.WriteUInt(math.min(hit,255),8)
    end
    net.Send(ply)
end)

net.Receive("ufe_action",function(_,ply)
    local e=net.ReadEntity()
    if not IsValid(e) or e.UFEViewing~=ply then return end
    local play=net.ReadBool()
    if not play or not mayView(ply,e) then e:UFEViewEnd() return end
    local id,loop,slow=net.ReadUInt(10),net.ReadBool(),net.ReadBool()
    if not e.UFEData.clips[id] or (ply.UFEPlayTime or 0)>CurTime() then return end
    ply.UFEPlayTime=CurTime()+.075
    e.UFEViewLimit=CurTime()+600
    e.UFERepeat=loop
    e:UFEPlay(id,"preview",slow and .5 or 1)
end)
end