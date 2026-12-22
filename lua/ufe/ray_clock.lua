-- The network message can arrive before the corresponding rendered pose.
local clock={}
-- Frames at the helmet, measured from the hand and head tracks. These
-- five casts have no explicit show/hide commands for the detachable crest.
clock.crest={
    [448]={78,150}, [203]={75,168}, [205]={46,120},
    [7]={180,372}, [9]={190,466}
}
function clock.time(v,elapsed,cycle)
    if v.style=="rush" then
        if cycle<.999 then return math.min(elapsed,cycle*v.length) end
        return elapsed
    end
    if v.style=="upgrade" or v.style=="trap" or v.count then return elapsed end
    if not v.launch then
        local pose=cycle*v.length
        local ready=math.min(v.fire,v.length)
        if elapsed<v.fire or (pose<ready and cycle<.999) then
            return math.min(elapsed,pose,v.fire-.0001)
        end
        v.launch=elapsed
        -- Keep the original contact time when interpolation permits it.
        v.flight=math.max(math.min(.042,v.travel),v.fire+v.travel-elapsed)
    end
    local age=elapsed-v.launch
    local t=age<v.flight and v.fire+v.travel*age/v.flight or v.fire+v.travel+age-v.flight
    if v.volley and cycle<.999 then
        local pose=cycle*v.length
        for i=2,#v.volley do
            local release=v.fire+v.volley[i]
            if t<release then break end
            if pose<release then return release-.0001 end
        end
    end
    return t
end

-- A pulse detaches from the muzzle as soon as the firing pose is reached.
function clock.source(v,origin)
    if v.fx=="cannon" or v.fx=="pulse" or v.fx=="double" or v.fx=="invasion" then return v.ignite end
    return origin
end

-- A long arm can already reach through a close opponent. Show contact at
-- the locked impact point instead of firing backwards from the far side.
function clock.launchPoint(v,origin,goal)
    if (goal-origin):Dot(v.ent:GetForward())>=0 then return origin,goal end
    if not v.shieldT and IsValid(v.target) then
        local tr=util.TraceLine({start=v.ent:WorldSpaceCenter(),endpos=goal,filter=v.ent,mask=MASK_SOLID})
        if tr.Entity==v.target and not tr.StartSolid then goal=tr.HitPos end
    end
    return goal,goal
end

function clock.endpoint(v,origin,goal,contact,reach)
    if not v.axis then
        v.axis=(goal-origin):GetNormalized()
        v.goal=goal
        if v.ent and v.axis:Dot(v.ent:GetForward())<0 then
            v.castOrigin=goal
            v.axis=v.ent:GetForward()
        elseif v.def and v.def.psp then v.castOrigin=origin end
    end
    -- PSP poses can swing the muzzle a full body width while firing.
    -- Measure recoil along the original shot; drawing still starts at the live bone.
    origin=v.castOrigin or origin
    -- Only extend along the locked ray for knockback. A sidestep is a miss.
    if contact then
        local depth=(contact-origin):Dot(v.axis)
        local projected=origin+v.axis*depth
        if depth>0 and projected:DistToSqr(contact)<reach*reach and projected:DistToSqr(v.goal)<4*reach*reach then
            return projected
        end
    end
    return origin+v.axis*math.max(0,(v.goal-origin):Dot(v.axis))
end
function clock.volleyGoal(origin,aim,target,scale)
    local axis=(aim-origin):GetNormalized()
    return aim+axis*math.Clamp((target-aim):Dot(axis),0,125*scale)
end
-- Align the primary hit with its rendered beam or projectile. Splash
-- damage, interrupted casts and physical strikes keep their own contact.
function clock.place(hit,cast,now)
    if not hit.hit or hit.placed or not cast or cast.serial~=hit.serial
        or cast.num~=hit.slot or cast.style=="rush" then return false end
    local i=hit.hit
    local flash=cast.flashes and cast.flashes[i]
    local delay=flash and flash.fire-cast.fire or cast.volley and cast.volley[i] or 0
    if (cast.age or -1)<cast.travel+delay then
        hit.deadline=hit.deadline or now+.2
        if now<hit.deadline then
            hit.start=now
            return true
        end
    else
        local endpoint=cast.ends and (cast.ends[i] or not cast.volley and cast.ends[1])
        hit.origin=flash and flash.goal or endpoint or cast.contact or hit.origin
    end
    hit.placed=true
    return false
end
return clock
