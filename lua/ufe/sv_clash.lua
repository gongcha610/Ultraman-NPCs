local duel={}

-- Only sustained, damaging finishers can meet. A "ray" can also be a
-- status effect, a series of separate projectiles, or a flash.
local detached={wave=true,triple=true,pulse=true,mind=true,flash=true,shrink=true,
    ice=true,water=true,mist=true,one_fire=true,asc_333=true,asc_144=true}
local function finisher(e,id)
    for _,i in ipairs(e.UFEData.finishers) do if id==i then return true end end
    return false
end
function duel.beam(e,id)
    local sp=e.UFEData.skills[id]
    if not sp or sp[4]<=0 or not finisher(e,id) then return false end
    local info=sp[7]
    return (sp[2]=="ray" or info.fx=="zray") and info.area=="line"
        and (info.kind=="special" or info.kind=="attack") and #info.hits>0
        and not (info.airCast or info.flashes or info.launches or detached[info.fx])
end

-- FE0 stores the peak per hit. The actual list of hits is consistent
-- across games, even where the catalog already supplies the full total.
local function total(sp)
    if #sp[7].hits<2 then return sp[4] end
    local sum=0
    for _,hit in ipairs(sp[7].hits) do sum=sum+hit[2] end
    return sum
end

local function power(e,sp)
    -- Within NX / ASC the same damage table is used even by high-HP bosses.
    local d=e.UFEDef
    local unit=d.g=="asc" and 3000 or d.g=="nx" and 800 or d.unit
    return math.min(1,total(sp)/unit)
end

function duel.spend(e,now)
    if e.UFEDef.gauge or e.UFESpent==e.UFEGeneration or e.UFEPersonal and e.UFEPersonal.mana then return end
    local sp=e.UFEActiveSkill
    if e.UFEState~="special" or sp[4]<=0 then return end
    local cost=finisher(e,e.UFEIndex) and .17+.2*power(e,sp) or .05
    e.UFEReserve=math.max(0,(e.UFEReserve or 1)-cost)
    e.UFESpent,e.UFERestAt=e.UFEGeneration,now+6
end

function duel.rest(e,now)
    if not e.UFEReserve then return end
    local state=e.UFEState
    -- A pilot using the Rebirth layout can hold charge on a reserve-only fighter.
    local gather=e.UFEDriver and e.UFEDriver.gather and state=="idle" and not e.UFEClash
    local dt=now-(gather and e.UFEGaugeTime or e.UFERestAt)
    if dt<=0 then return end
    if now>e.UFERestAt then e.UFERestAt=now end
    if state=="idle" or state=="walk" or state=="rest" or state=="calm" then
        e.UFEReserve=e.UFEReserve+math.min(dt,.12)*(gather and .2 or .05)
        if e.UFEReserve>=1 then e.UFEReserve,e.UFERestAt=nil,nil end
    end
end

function duel.strength(e,id)
    local limits=e.UFEDef.gauge
    local energy=limits and e.UFEGauge/limits[#limits] or e.UFEReserve or 1
    return math.sqrt(power(e,e.UFEData.skills[id]))*(.55+.45*energy)
end

function duel.outcome(a,b,roll)
    local edge=(a-b)/(a+b)
    local push=edge+(roll-.5)*.14
    if math.abs(push)<.04 then return 0 end
    return push>0 and 1 or -1
end

local function opposed(a,b)
    if not IsValid(b) or not b.IsUFE or b.UFEDead or b.UFEAway or b.UFEViewing
        or a.UFEDead or a.UFEAway or a.UFEViewing
        or a.UFETarget~=b or b.UFETarget~=a or a.UFEDef.hero==b.UFEDef.hero
        or a.UFEPair or b.UFEPair then return false end
    local span=a:GetPos():Distance(b:GetPos())
    local s=math.max(a.UFESize,b.UFESize)
    return span>a.UFEDef.r+b.UFEDef.r+159*s and span<1390*s
        and not util.TraceLine({start=a:WorldSpaceCenter(),endpos=b:WorldSpaceCenter(),filter={a,b},mask=MASK_SOLID}).Hit
end

local function fireAt(e)
    return e.UFEStart+e.UFEActiveSkill[3]/(60*e.UFERate)
end

-- The slower attack starts first. Reserve only the next available counter,
-- leave the original cast rates and the rest of each move queue intact.
function duel.plan(a,b,id,now,nextMove,castRate,cast)
    if not duel.beam(a,id) or not opposed(a,b) or b.UFEDriver and b.UFEDriver.pilot
        or b.UFEClashReply or b.UFEHullChange
        or now<b.UFENextSpecial or math.random()>.74
        or b.UFEState~="idle" and b.UFEState~="walk" and b.UFEState~="run" then return end
    nextMove(b,"finishers")
    local q=b.UFEQueues and b.UFEQueues.finishers
    if not q then return end
    local reply
    for i=#q,1,-1 do
        local k=q[i]
        if duel.beam(b,k) and b.UFEData.skills[k][7].cost<=b.UFEGauge then
            reply=k
            q[i],q[#q]=q[#q],k
            break
        end
    end
    if not reply then return end
    local t=a.UFEData.skills[id][3]/(a.UFEDef.fps*castRate(a,id))
    local u=b.UFEData.skills[reply][3]/(b.UFEDef.fps*castRate(b,reply))
    if u>t then a,b,id,reply,t,u=b,a,reply,id,u,t end
    cast(a,b,id,"finishers",now,true)
    b.loco:SetVelocity(vector_origin)
    b:SetAngles(Angle(0,(a:GetPos()-b:GetPos()):Angle().y,0))
    if t-u<.015 then
        cast(b,a,reply,"finishers",now,true)
    else
        if t-u>.82 and b.UFEData.motion.guard then
            b:UFEPlay(b.UFEData.motion.guard,"guard")
            b.UFEGuardEnd=now+t-u
            b.UFEHold=math.max(0,t-u-(b.UFEClip[1]-1)/(60*b.UFERate))
        else b:UFEIdle() end
        b.UFEClashReply={lead=a,serial=a.UFEGeneration,id=reply,windup=u}
    end
    return true
end

function duel.reply(b,now,cast)
    local r=b.UFEClashReply
    local a=r.lead
    local q=b.UFEQueues and b.UFEQueues.finishers
    if b.UFEDriver and b.UFEDriver.pilot or not opposed(b,a) or a.UFEGeneration~=r.serial or a.UFEState~="special"
        or b.UFEState~="guard" and b.UFEState~="idle" or not q or q[#q]~=r.id
        or b.UFEData.skills[r.id][7].cost>b.UFEGauge then
        b.UFEClashReply=nil
        if b.UFEState=="guard" then b:UFEFinish() end
        return
    end
    if now+r.windup<fireAt(a) then return end
    b.UFEClashReply=nil
    cast(b,a,r.id,"finishers",now,true)
end

-- This also catches two independently started attacks whose fire frames align.
function duel.join(a,b)
    if not IsValid(b) or b.UFEState~="special" or not b.UFEActiveSkill
        or b.UFEReleased or a.UFEFollow or b.UFEFollow or b.UFEClash
        or not opposed(a,b) or not duel.beam(a,a.UFEIndex) or not duel.beam(b,b.UFEIndex)
        or math.abs(fireAt(a)-fireAt(b))>.09 then return end
    local c={a=a,b=b,sa=a.UFESize,sb=b.UFESize}
    a.UFEClash,b.UFEClash=c,c
end

local function meet(c,now)
    local a,b=c.a,c.b
    -- Tell clients before either shot leaves its emitter. Animation
    -- frames still gate release, energy spending and the first impact.
    local left,right=duel.strength(a,a.UFEIndex),duel.strength(b,b.UFEIndex)
    local edge=(left-right)/(left+right)
    c.win=duel.outcome(left,right,math.random())
    local span=math.Rand(2.35,3.05)-math.min(.55,math.abs(edge))
    c.fire,c.finish=now,now+span
    a.UFEBeamEnd,b.UFEBeamEnd=c.finish,c.finish
    net.Start("ufe_clash")
    net.WriteEntity(a)
    net.WriteEntity(b)
    net.WriteUInt(a.UFEGeneration%65536,16)
    net.WriteUInt(b.UFEGeneration%65536,16)
    net.WriteFloat(now)
    net.WriteFloat(span)
    net.WriteFloat(edge)
    net.WriteInt(c.win,3)
    net.Broadcast()
end

local function finish(e,c)
    if not IsValid(e) or e.UFEClash~=c then return end
    e.UFEClash,e.UFEBeamEnd=nil,nil
    e:UFEFinish()
end

local function resolve(c)
    local a,b=c.a,c.b
    if c.win<0 then a,b=b,a end
    a.UFEReleased,b.UFEReleased=true,true
    a.UFEBeamEnd,b.UFEBeamEnd=nil,nil
    a:UFECue("contact/break",.9,c.win==0 and 112 or 88)
    if c.win==0 then
        local pos=(a:WorldSpaceCenter()+b:WorldSpaceCenter())*.5
        a:UFEEffect(3,pos,1.45)
        a:UFEQuake(pos,1.95,true)
    else
        -- The original damage, area, armor and invulnerability rules apply once.
        local sp=table.Copy(a.UFEActiveSkill)
        sp[7].hits={{0,total(sp),1}}
        a:SetUFEAim(b:GetPos()+Vector(0,0,b.UFEDef.h*.57))
        a:UFERelease(sp)
    end
    finish(a,c)
    finish(b,c)
end

function duel.step(e,now,frame,last)
    local c=e.UFEClash
    local a,b=c.a,c.b
    if not IsValid(a) or not IsValid(b) or a.UFEClash~=c or b.UFEClash~=c
        or a.UFESize~=c.sa or b.UFESize~=c.sb or not opposed(a,b) then
        finish(a,c)
        finish(b,c)
        return
    end
    if not c.finish then
        local fire=math.max(fireAt(a),fireAt(b))
        if now>=fire-.16 then meet(c,fire) end
    elseif not c.surge and now>=c.fire+.16 then
        c.surge=true
        a:UFECue("contact/surge",.78,94,true)
        b:UFECue("contact/surge",.64,112,true)
        a:UFEQuake((a:WorldSpaceCenter()+b:WorldSpaceCenter())*.5,1.4,true)
    end
    if c.finish and now>=c.finish then resolve(c) return end
    local hold=math.min(last,e.UFEActiveSkill[3]+3)
    if frame<hold then return frame end
    e:SetPlaybackRate(0)
    e:SetCycle(math.min(.9999,hold/last))
    return hold
end

return duel
