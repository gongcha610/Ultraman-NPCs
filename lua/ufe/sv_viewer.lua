return function(ENT)
local scene=include("ufe/sv_studio.lua")
-- Scene tracks with only a moving root leave the visible actor in its bind pose.
local scenery={
    fe0_baba={[10]=true,[12]=true,[14]=true,[17]=true,[18]=true,[19]=true},
    fe0_hipo={[9]=true,[13]=true},
    fe0_bk={[10]=true,[11]=true},
    fer_rtai1={[6]=true,[100]=true,[101]=true,[102]=true,[147]=true,[148]=true,[149]=true,
        [177]=true,[178]=true,[179]=true,[184]=true,[185]=true},
    fer_rtai2={[57]=true,[58]=true,[107]=true,[161]=true,[180]=true,[194]=true,[246]=true},
}

local function mayView(ply, e)
    if not IsValid(e) or not e.IsUFE or not e.UFEData or e.UFEDead or e.UFEDriver or e.UFEAway or e.UFEPair then return false end
    if e.UFEViewing and e.UFEViewing~=ply and IsValid(e.UFEViewing) then return false end
    if ply.UFEDriver or not ply:Alive() then return false end
    if game.SinglePlayer() then return true end
    if not ply:IsAdmin() and e:GetCreator()~=ply then return false end
    return ply:GetPos():DistToSqr(e:GetPos())<(2600*math.max(1,e.UFESize))^2
end

-- Restore only persistent pose changes. Skipping across a hit must never
-- replay its sounds, impacts or projectiles.
function ENT:UFEViewPose(frame)
    local clip=self.UFEClip
    local last=math.max(1,clip[1]-1)
    self.UFEFrame=frame
    self.UFEStart=CurTime()-frame/(60*self.UFERate)
    self:SetCycle(math.min(.99999,frame/last))
    if self.UFEViewFrozen then self:SetPlaybackRate(0) end
    if self.UFECallFrame and self.UFECallFrame<=frame then self.UFECallFrame=nil end
    for i,v in ipairs(clip[3]) do
        if v[1]>frame then break end
        if v[2]==18 or v[2]==9 then self:UFECommand(v,true) end
        self.UFECursor=i+1
    end
    if self.UFEPreviewJump then self:UFEViewJump(frame) end
end

function ENT:UFEViewJump(frame)
    local jump=self.UFEPreviewJump
    local u=math.Clamp((frame-jump[2])/(jump[3]-jump[2]),0,1)
    self:SetUFEDisplacement(Vector(0,0,4*u*(1-u)*(jump[6]<119 and 103 or 43)*self.UFESize))
end

function ENT:UFEViewEnd()
    scene.leave(self)
    if IsValid(self.UFEViewing) and self.UFEViewing.UFEActor==self then self.UFEViewing.UFEActor=nil end
    self.UFEViewing,self.UFEViewFrozen=nil,nil
    self.UFERepeat=false
    self.UFENextMove=CurTime()+.25
    self.UFENextSearch=0
    if not self.UFEDead then self:UFEPlay(self.UFEData.motion.idle,"idle") end
end

net.Receive("ufe_view",function(_,ply)
    local e=net.ReadEntity()
    if not mayView(ply,e) or (ply.UFEListTime or 0)>CurTime() then return end
    ply.UFEListTime=CurTime()+.28
    local d=e.UFEData
    if not scene.select(ply,e) then
        e.UFEViewing,e.UFEViewFrozen=ply,nil
        e.UFETarget,e.UFEPaused,e.UFEPush=nil,nil,nil
        e.UFERepeat=false
        -- Leaving a jump or flight restores normal gravity inside UFEPlay.
        e:UFEPlay(d.motion.idle,"preview")
        e.UFEViewGravity=e.loco:GetGravity()
        e.loco:SetGravity(0)
        e.loco:SetDesiredSpeed(0)
        e.loco:SetVelocity(vector_origin)
    end
    e.UFEViewLimit=CurTime()+600
    local labels={}
    local m=d.motion
    for i,id in ipairs({m.idle,m.walk,m.run,m.guard,m.fall,m.up,m.win,m.taunt,m.rest,m.stun,m.tired}) do
        if not labels[id] then labels[id]=i end
    end
    net.Start("ufe_view")
    net.WriteEntity(e)
    local clips,skip=d.clips,scenery[e.UFEId]
    if skip then
        clips={}
        for id,c in pairs(d.clips) do if not skip[id] then clips[id]=c end end
    end
    net.WriteUInt(table.Count(clips),10)
    for j,c in pairs(clips) do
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
    net.WriteBool(e.UFEViewFrozen==true)
    if e.UFEViewFrozen then
        net.WriteUInt(e.UFEIndex,10)
        net.WriteUInt(e.UFEFrame,16)
        net.WriteBool(e.UFERepeat)
        net.WriteBool(e.UFEInputRate==.5)
    end
    net.Send(ply)
end)

net.Receive("ufe_action",function(_,ply)
    local e=net.ReadEntity()
    if not IsValid(e) or e.UFEViewing~=ply or ply.UFEActor~=e then return end
    local play=net.ReadBool()
    if not play or not mayView(ply,e) then e:UFEViewEnd() return end
    local id,loop,slow=net.ReadUInt(10),net.ReadBool(),net.ReadBool()
    local skip=scenery[e.UFEId]
    if not e.UFEData.clips[id] or skip and skip[id] or (ply.UFEPlayTime or 0)>CurTime() then return end
    local frame,frozen
    if net.BytesLeft()>=2 then
        frame=math.min(e.UFEData.clips[id][1]-1,net.ReadUInt(16))
        frozen=net.ReadBool()
    end
    ply.UFEPlayTime=CurTime()+.04
    e.UFEViewLimit=CurTime()+600
    e.UFERepeat,e.UFEViewFrozen=loop,frozen
    if not e:UFEPlay(id,"preview",slow and .5 or 1,nil,frame) then e:UFEViewEnd() end
end)
end
