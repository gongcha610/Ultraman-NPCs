-- Resolve the impact and its slower rebound in real time. Pick the
-- variation once on arrival, so a second view pass has the same pose.
local pulses={}
local function weight(p,now)
    local f=math.Clamp((now-p.start)/p.span,0,1)
    return p.peak*(1-f)^2
end

net.Receive("ufe_tremor",function()
    local at=net.ReadVector()
    local radius,power,frequency=net.ReadFloat(),net.ReadFloat(),net.ReadFloat()
    local ply=LocalPlayer()
    if not IsValid(ply) then return end
    local actor=ply:GetNWEntity("ufe_drive")
    local delta=at-(IsValid(actor) and actor:WorldSpaceCenter() or ply:EyePos())
    local strength=math.min(2.7,power*(1-delta:Length()/radius))
    if strength<.035 then return end
    local now=CurTime()
    -- Let a previous footstep settle instead of cutting to zero on the
    -- next hit. A crowd can contribute at most two overlapping impulses.
    local i=1
    if pulses[1] and (not pulses[2] or weight(pulses[2],now)<weight(pulses[1],now)) then i=2 end
    if pulses[i] and strength<weight(pulses[i],now) then return end
    local side=delta:GetNormalized():Dot(ply:EyeAngles():Right())
    pulses[i]={
        start=now,peak=strength,span=(.30+.1*strength)*(.85+.3*math.random()),
        rate=frequency*(2.04+.5*math.random()),delay=.055+.09*math.random(),
        roll=side*.38+.34*(math.random()-.5)
    }
end)

-- Modify only this view. Do not change the player's aim or claim the camera.
local function tremor(ply,pos,ang)
    if not pulses[1] and not pulses[2] then return end
    local now=CurTime()
    local pitch,roll=0,0
    for i=1,2 do
        local p=pulses[i]
        if p and now>=p.start+p.span then pulses[i]=nil
        elseif p and now>=p.start then
            local age=now-p.start
            local w=weight(p,now)
            local phase=p.rate*age*(1-.32*age/p.span)
            local rebound=math.max(0,age-p.delay)*p.rate*.61
            pitch=pitch+w*(math.sin(phase)+.35*math.sin(rebound))
            roll=roll+w*p.roll*math.sin(phase*.72)
        end
    end
    ang.p=ang.p+math.Clamp(pitch,-2.7,2.7)
    ang.r=ang.r+math.Clamp(roll,-1.2,1.2)
end
hook.Add("CalcView","UFE_GiantTremor",function(ply,pos,ang)
    if not IsValid(ply:GetNWEntity("ufe_drive")) then tremor(ply,pos,ang) end
end)
hook.Add("UFEDriveView","UFE_GiantTremor",tremor)
