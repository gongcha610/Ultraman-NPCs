-- The network message can arrive before the corresponding rendered pose.
local clock={}
-- Frames at the helmet, measured from the hand and head tracks. These
-- five casts have no explicit show/hide commands for the detachable crest.
clock.crest={
    [448]={78,150}, [203]={75,168}, [205]={46,120},
    [7]={180,372}, [9]={190,466}
}
function clock.time(v,elapsed,cycle)
    -- A volley needs a fresh muzzle departure on every round. Catching up
    -- to server time can otherwise skip most of a short projectile flight.
    if v.volley or v.style=="rush" or v.style=="upgrade" or v.style=="trap" or v.count then
        if cycle<.999 then return math.min(elapsed,cycle*v.length) end
        return elapsed
    end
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
    return age<v.flight and v.fire+v.travel*age/v.flight or v.fire+v.travel+age-v.flight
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
-- Rushes keep the server contact point but wait for the visible swing.
function clock.place(hit,cast,now)
    if not hit.hit or hit.placed or not cast or cast.serial~=hit.serial
        or cast.num~=hit.slot then return false end
    local i=hit.hit
    local rush=cast.style=="rush"
    local strike=rush and cast.contacts and cast.contacts[i]
    if rush and not strike then return false end
    local flash=cast.flashes and cast.flashes[i]
    local delay=flash and flash.fire-cast.fire or cast.volley and cast.volley[i] or 0
    if (cast.age or -1)<(strike or cast.travel+delay) then
        hit.deadline=hit.deadline or now+.2
        if now<hit.deadline then
            hit.start=now
            return true
        end
    elseif not rush then
        local endpoint=cast.ends and (cast.ends[i] or not cast.volley and cast.ends[1])
        hit.origin=flash and flash.goal or endpoint or cast.contact or hit.origin
    end
    hit.placed=true
    return false
end
-- Near-static ranges measured from the compiled models, in source frames.
-- Each record holds the first still frame, last still frame and clip length.
local holds={
    asc_ack={[52]={238,292,306}},
    asc_amb={[51]={402,470,480}},
    asc_bul={[51]={271,290,290}},
    asc_enp={[51]={402,470,480}},
    asc_hip={[52]={197,238,260}},
    asc_kjo={[50]={282,302,302}},
    asc_max={[50]={788,840,850},[51]={564,660,660}},
    asc_nac={[51]={282,340,350}},
    asc_pba={[51]={180,200,200}},
    dx_cos_l={[311]={253,274,290}},
    dx_df={[311]={245,264,274}},
    dx_enp={[311]={275,318,328}},
    dx_gb={[311]={158,180,180}},
    dx_mbal={[311]={205,270,280}},
    dx_nack={[311]={274,298,308}},
    dx_nero={[311]={268,290,302}},
    dx_reim={[311]={183,214,226}},
    dx_shad={[311]={177,198,208}},
    dx_zara={[311]={253,276,290}},
    fe3_gata={[80]={612,687,687}},
    fer_agul={[7]={561,589,607}},
    fer_cman={[13]={363,409,451}},
    fer_cos={[10]={836,865,956}},
    fer_cos_c={[10]={836,865,956}},
    fer_cos_e={[10]={836,865,956}},
    fer_ctaro={[7]={612,631,713}},
    fer_gaia={[8]={460,517,557}},
    fer_gaia_s={[8]={460,517,557}},
    fer_mefi={[3]={498,525,543}},
    fer_rtai1={[3]={439,607,607}},
    fer_rtai2={[4]={498,511,511}},
    fer_taro={[6]={612,631,707}},
    fer_tiga={[6]={386,443,481}},
    fer_tiga_p={[6]={386,443,481}},
    fer_tiga_s={[6]={386,443,481}},
    fer_tyrant={[3]={439,607,607}},
    nx_aps={[87]={351,398,452}},
    nx_jns={[91]={431,480,534},[92]={623,656,752}},
    nx_mst={[87]={515,550,596}},
    nx_twi={[86]={515,550,596}},
}
function clock.recover(key,id,frame,last,rate)
    local span=holds[key] and holds[key][id]
    if not span or span[3]~=last or frame<span[1] or frame>=span[2] then return end
    -- Compress the hold to 0.13 s, then rejoin the original hand movement
    -- at normal speed. The caller still dispatches every crossed cue.
    local short=rate*60*.13
    local length=span[2]-span[1]
    if length<=short then return end
    local elapsed=frame-span[1]
    if elapsed<short then return span[1]+elapsed*length/short,false end
    return span[2]+elapsed-short,true
end
return clock
