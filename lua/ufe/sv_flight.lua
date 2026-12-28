local flight={}
local source=include("ufe/flight.lua")
local up=Vector(0,0,1)

-- These command tracks lift the body in model space. Only carry the
-- actor horizontally between the measured takeoff and touchdown frames.
local flips={
    nx_nxj={271,28,270,225},nx_one={11,28,198,243},nx_twi={272,60,368,252},
    asc_man={51,108,160,326},asc_leo={52,38,198,337},
    asc_nex={52,96,410,308},asc_max={52,26,230,208},
    fe3_eity={443,26,107,141},fer_csev={9,96,315,159},fer_ncd={11,25,235,212}
}

function flight.setup(key,d,hero)
    local window=flips[key]
    if window then d.skills[window[1]][7].flightWindow=window end
    if key=="nx_one" then d.skills[221][7].approach=214 end
    if key=="asc_dnm" then d.skills[52][7].approach=26 end
    if hero then
        d.clips[905]={121,1,{},0,0,0}
        d.clips[906]={121,1,{},0,0,0}
    end
    if d.fly then
        d.flight,d.airPower="glide",d.fly[1]
        return
    end
    local row=source[key]
    if not row then return end
    local id,frames,kind=row[1],row[2],row[3]
    d.flight=kind
    local events={}
    if kind=="shot" then
        -- Preserve the attack's original timing within a jump and landing.
        local sp=table.Copy(d.skills[id])
        sp[3]=sp[3]+34
        for _,hit in ipairs(sp[7].hits) do hit[1]=hit[1]+34 end
        for j,f in ipairs(sp[7].launches or {}) do sp[7].launches[j]=f+34 end
        d.skills[901]=sp
        for _,v in ipairs(d.clips[id][3]) do
            local e=table.Copy(v)
            e[1]=e[1]+34
            events[#events+1]=e
        end
    else
        local target=key:sub(1,3)=="fe3" and 25 or 40
        local best=math.huge
        for _,move in ipairs(d.strikes) do
            for _,v in ipairs(d.clips[move[1]][3]) do
                if v[2]==0 or v[2]==24 then
                    local delta=math.abs(v[4]-target)
                    if delta<best then best,d.airPower=delta,v[4] end
                end
            end
        end
    end
    if key=="fe3_bem" then
        for _,ev in ipairs(d.clips[60][3]) do
            if ev[2]==16 then events[#events+1]=ev end
        end
        for _,ev in ipairs(d.clips[62][3]) do
            if ev[2]==0 then d.airPower=ev[4] end
        end
    end
    if kind~="shot" then
        local cruise={}
        if key=="fe3_bem" or key=="fer_ncd" then
            local flap=key=="fe3_bem" and 446 or 568
            for t=84,755,85 do cruise[#cruise+1]={t,16,flap,35} end
        end
        d.clips[904]={841,1,cruise,0,0,0}
    end
    d.clips[901]={frames,kind=="shot" and 4 or 1,events,0,0,0}
end

local function ramp(t,lo,hi)
    t=math.Clamp((t-lo)/(hi-lo),0,1)
    return t*t*(3-2*t)
end
local function path(a,t)
    if a.leap then
        local u=math.Clamp((t-a.launch)/(a.land-a.launch),0,1)
        return LerpVector(ramp(t,a.launch-.04,a.contact+.025),a.start,a.tip)+up*(4*a.height*u*(1-u))
    end
    if a.crossing then
        local lift=ramp(t,.015,.19)-ramp(t,.81,.984)
        return LerpVector(ramp(t,.16,.84),a.start,a.tip)+up*(a.height*lift)
    end
    local h=a.height*(ramp(t,.055,.34)-ramp(t,a.pass and .43 or .59,a.pass and .76 or .95))
    if a.pass then h=h+a.pass*(ramp(t,.43,.76)-ramp(t,.76,.95)) end
    return LerpVector(ramp(t,.12,a.pass and .70 or .87),a.start,a.tip)+up*h
end
local function strikeGap(e,foe,dir)
    local s=e.UFESize
    local r=foe.IsUFE and foe.UFEDef.r or 23
    local gap=(e.UFEDef.r+r+6*s)/math.max(.71,math.abs(dir.x),math.abs(dir.y))
    local reach=e.UFEId=="nx_one" and 166 or e.UFEData.flight=="hover" and 83 or 96
    return math.max(gap,r+reach*s)
end
local function clear(e,a,p,q)
    local tr=util.TraceHull({start=p,endpos=q,mins=a.mins,maxs=a.maxs,mask=MASK_NPCSOLID,filter=e})
    return not tr.StartSolid and not tr.Hit
end

-- Zero enters the combination on the ground, then flips back to fire.
-- Only withdraw the distance actually travelled. A wall or a sidestep
-- must not drag either fighter back to the original camera mark.
function flight.opening(e,foe,previous,frame,advance)
    if previous>=346 or e.UFEViewing or e.UFEPair then return end
    local s=e.UFESize
    local a=e.UFECastMove
    local aimed=IsValid(foe) and not foe.UFEDead
    if not a then
        if not aimed and not e.UFEFreeAim then return end
        local dir=e:GetForward()
        local gap=aimed and (foe:GetPos()-e:GetPos()):Dot(dir) or 512*s
        local reach=aimed and (foe.IsUFE and foe.UFEDef.front or 15)+76*s or 0
        a={axis=dir,start=e:GetPos(),run=math.Clamp(gap-reach,0,512*s),moved=0}
        e.UFECastMove=a
    end
    if frame>270 then
        local travelled=math.max(0,(e:GetPos()-a.start):Dot(a.axis))
        a.returning=a.returning or math.min(a.moved,travelled)
        local back=math.min(travelled,a.returning*(ramp(frame,270,346)-ramp(previous,270,346)),930*s*engine.TickInterval())
        if back>0 then advance(e,-a.axis,back) end
    elseif previous<230 and (aimed or e.UFEFreeAim) then
        local step=math.min(a.run*ramp(frame,18,94)-a.moved,930*s*engine.TickInterval())
        if aimed then
            local gap=(foe:GetPos()-e:GetPos()):Dot(a.axis)
            local left=gap-(foe.IsUFE and foe.UFEDef.front or 15)-76*s
            if frame>94 then step=math.min(left,105*s*engine.TickInterval()) end
            step=math.min(step,left)
            if step>0 and foe.IsUFE then step=-e:UFEOverlap(foe,a.axis,step) end
        end
        if step>0 then a.moved=a.moved+advance(e,a.axis,step) end
    end
end

function flight.castStep(e,foe,window,previous,frame)
    local from,to=window[2],window[3]
    if frame<=from or previous>=to then return end
    local s,r=e.UFESize,e.UFEDef.r
    local a=e.UFECastMove
    if not a then
        if not IsValid(foe) or foe.UFEDead then return end
        local dir=foe:GetPos()-e:GetPos()
        dir.z=0
        local free=dir:Length()-e.UFEDef.front-(foe.IsUFE and foe.UFEDef.front or 23)-45*s
        dir:Normalize()
        local length=window[4]*s
        local reach=math.Clamp(free,0,length)
        local side=up:Cross(dir)*(math.min(length*.76,length-reach*.81)*(math.random(2)==1 and 1 or -1))
        a={axis=dir*reach,side=side,mins=Vector(-r,-r,3*s),maxs=Vector(r,r,e.UFEDef.h+95*s)}
        e.UFECastMove=a
    end
    if a.blocked then return end
    local t,u=ramp(frame,from,to),ramp(previous,from,to)
    local p=e:GetPos()
    local step=a.axis*(t-u)+a.side*((t-u)*(1.6-.6*(t+u)))
    local q=p+step
    local trace=util.TraceLine({start=q+up*12*s,endpos=q-up*18*s,filter=e,mask=MASK_NPCSOLID})
    if trace.StartSolid or not trace.Hit or trace.HitNormal.z<.78 or not clear(e,a,p,q)
        or step:Length()>s*960*engine.TickInterval() then
        a.blocked=true
        return
    end
    e:SetPos(q)
end

local function groundAt(e,goal)
    local s,r=e.UFESize,e.UFEDef.r
    local ground=util.TraceHull({start=goal+up*35*s,endpos=goal-up*46*s,
        mins=Vector(-r,-r,0),maxs=Vector(r,r,4*s),mask=MASK_NPCSOLID,filter=e})
    if ground.StartSolid or not ground.Hit or ground.HitSky or ground.HitNormal.z<.78
        or IsValid(ground.Entity) and (ground.Entity:IsNextBot() or ground.Entity:IsNPC() or ground.Entity:IsPlayer())
        or bit.band(util.PointContents(ground.HitPos+up*4*s),MASK_WATER)~=0 then return end
    return ground.HitPos
end

-- Sample a broad turn at cruise speed. Height is independent of the turn.
local function patrol(e,a,heading)
    local s=e.UFESize
    local side=math.random(2)==1 and 1 or -1
    local bend=math.Rand(151,181)*side
    local stride=math.min(4210*s,9200)/64
    local high=math.min(540*s,2800)
    for attempt=1,4 do
        local curve=attempt%2==1 and bend or -bend
        local scale=attempt<=2 and 1 or .58
        local pts={a.start}
        local p=a.start
        for i=1,64 do
            local t=(i-.5)/64
            local dir=Angle(0,heading+curve*ramp(t,.28,.72),0):Forward()
            p=p+dir*(stride*scale*ramp(t,.023,.15)*ramp(1-t,.043,.175))
            pts[i+1]=p
        end
        local tip=groundAt(e,p)
        if tip then
            local ok=true
            for i=1,64 do
                local t=i/64
                local land=ramp(t,.805,.984)
                local z=high*scale*(ramp(t,.015,.155)-land)+(tip.z-a.start.z)*land
                local q=pts[i+1]+up*z
                if not clear(e,a,pts[i],q) or not util.IsInWorld(q+a.maxs) then ok=false break end
                pts[i+1]=q
            end
            if ok then
                a.route,a.heading,a.curve,a.tip=pts,heading,curve,tip
                return true
            end
        end
    end
end

local function seek(e,t,last)
    e.UFEStart=CurTime()-t*last/(60*e.UFERate)
    e.UFEFrame=t*last
    local cues=e.UFEClip[3]
    while cues[e.UFECursor] and cues[e.UFECursor][1]<e.UFEFrame do e.UFECursor=e.UFECursor+1 end
    e:SetCycle(t)
end

-- Begin at the horizontal portion of the normal air attack. Keep the
-- incoming tangent, then level out for the same swept contact as a low pass.
local function divePath(a,t)
    local u=math.Clamp((t-.34)/.36,0,1)
    local turn=ramp(u,0,1)
    local q=LerpVector(turn,a.start,a.tip+up*a.pass)+a.tangent*(u*(1-u)^2)
    return q-up*(a.pass*ramp(t,.76,.95))
end

local function intercept(e,a,foe,yaw)
    if not foe.IsUFE or foe.UFEDead or foe.UFEPair or foe.UFEAirborne or e.UFEId=="fe3_cos" then return end
    local p,s=e:GetPos(),e.UFESize
    local delta=foe:GetPos()-p
    local drop=-delta.z
    delta.z=0
    local dir=delta:GetNormalized()
    local turn=math.AngleDifference(dir:Angle().y,yaw)
    if math.abs(turn)>74 or drop<90*s or drop>780*s then return end
    local length=delta:Length()-strikeGap(e,foe,dir)
    if length<math.max(drop*.53,174*s) or length>math.min(1640*s,4950) then return end
    local tip=groundAt(e,foe:GetPos()-dir*(delta:Length()-length))
    if not tip then return end
    local dive={start=p,tip=tip,heading=yaw,curve=turn,foe=foe,dive=true,axis=dir,gap=delta:Length()-length,
        pass=math.Clamp(foe.UFEDef.h*.68-e.UFEDef.h*.48,28*s,112*s),
        tangent=Angle(0,yaw,0):Forward()*math.min(length*.7,398*s)}
    local prev=p
    for i=1,18 do
        local q=divePath(dive,.34+i*.61/18)
        if not clear(e,a,prev,q) or not util.IsInWorld(q+a.maxs) then return end
        prev=q
    end
    -- Transfer gravity and the wind handle without a landing or a second launch.
    local rate=math.Clamp(934*s/math.sqrt(length^2+drop^2),.63,1.29)
    e.UFEAirborne=nil
    if not e:UFEPlay(901,"flight",60*rate/e.UFEDef.fps) then e.UFEAirborne=a return end
    dive.mins,dive.maxs,dive.gravity=a.mins,a.maxs,a.gravity
    dive.wind,dive.soundAt,dive.soundPos,dive.lifted=a.wind,CurTime(),p,true
    e.UFEAirborne=dive
    seek(e,.34,e.UFEClip[1]-1)
    return true
end

local function approach(e,a,t,last)
    local yaw=a.heading+a.curve*ramp(t,.28,.72)
    if not a.descend and t>.155 and t<.79 and CurTime()>=e.UFENextSearch then
        e:UFESearch()
        if IsValid(e.UFETarget) then
            local p=e:GetPos()
            if intercept(e,a,e.UFETarget,yaw) then return end
            local ahead=Angle(0,yaw,0):Forward()*math.min(e.UFESize*360,890)
            local tip=groundAt(e,Vector(p.x,p.y,a.start.z)+ahead)
            if tip and clear(e,a,p,tip) then
                a.descend,a.tip,a.landingYaw=p,tip,yaw
                t=.805
                seek(e,t,last)
            end
        end
    end
    if a.descend then
        e:SetAngles(Angle(0,a.landingYaw,0))
        return LerpVector(ramp(t,.805,.984),a.descend,a.tip)
    end
    local bank=ramp(t,.26,.46)*ramp(1-t,.26,.46)*a.curve*.027
    e:SetAngles(Angle(0,yaw,bank))
    local i=math.min(63,math.floor(t*64))
    return LerpVector(t*64-i,a.route[1+i],a.route[2+i])
end

local function takeoff(e,a,now)
    local p,s=e:GetPos(),e.UFESize
    e.UFEAirborne=a
    a.gravity=e.loco:GetGravity()
    if a.leap then a.step=e.loco:GetStepHeight() end
    e.loco:SetGravity(0)
    e.loco:SetVelocity(vector_origin)
    a.wind=CreateSound(e,"ufe/contact/air.wav")
    a.wind:SetSoundLevel(math.min(121,79+20*math.log(math.max(1,s))/math.log(10)))
    a.wind:PlayEx(.01,93)
    a.soundPos,a.soundAt=p,now
end

-- Move the hull with a jump attack. Contact and damage still come from the
-- authored fist/foot samples in UFECheckHit, never a timed area hit.
function flight.jump(e,foe,now,move)
    if not e.loco:IsOnGround() or e.UFEAirborne or foe.UFEAirborne or foe.UFEDrop or foe.UFEPair
        or (e.UFEWaterDepth or 0)>0 then return end
    local s,r,h=e.UFESize,e.UFEDef.r,e.UFEDef.h
    local start=e:GetPos()
    local dir=foe:GetPos()-start
    if math.abs(dir.z)>36*s then return end
    dir.z=0
    local length=dir:Length()
    if length<1 then return end
    dir:Normalize()
    local id,launch,land,contact,reach,z=unpack(move)
    local endFrame=e.UFEData.clips[id][1]-1
    local gap=math.max((r+foe.UFEDef.r+5*s)/math.max(math.abs(dir.x),math.abs(dir.y)),
        reach*.8*s+foe.UFEDef.r*.37)
    if length-gap<60*s or length-gap>335*s then return end
    local tip=groundAt(e,foe:GetPos()-dir*gap)
    if not tip or math.abs(tip.z-start.z)>36*s then return end
    local high=z<119
    local height=math.Clamp((foe.UFEDef.h*.74-z*s)*1.15,(high and 92 or 35)*s,(high and 143 or 82)*s)
    local a={leap=true,foe=foe,start=start,tip=tip,height=height,axis=dir,gap=gap,launch=launch/endFrame,
        contact=contact/endFrame,land=land/endFrame,mins=Vector(-r,-r,2*s),maxs=Vector(r,r,h+4*s)}
    local prev=start
    for i=1,12 do
        local q=path(a,a.launch+(a.land-a.launch)*i/12)
        if not clear(e,a,prev,q) or not util.IsInWorld(q+up*h) then return end
        prev=q
    end
    e:SetAngles(Angle(0,dir:Angle().y,0))
    if not e:UFEPlay(id,"attack",1.08) then return end
    e.UFENextJump=now+math.Rand(5.5,9)
    e.UFEBypass,e.UFEObstacle,e.UFEPath=nil,nil,nil
    takeoff(e,a,now)
    e.loco:SetStepHeight(1)
    return true
end

-- Reserve the original entity, its tuning and form. It stops taking part
-- in targeting, collision and damage only while it is outside the arena.
local function enemyNear(e,home,range)
    local enemy,best
    for _,b in ipairs(ents.FindInSphere(home,range or 3200*math.max(1,e.UFESize))) do
        if e:UFEHostile(b) and not e:UFEHidden(b) then
            local dist=b:GetPos():DistToSqr(home)
            if not best or dist<best then enemy,best=b,dist end
        end
    end
    return enemy
end

-- A long gap between streets can leave ground steering circling a railing.
-- Use the existing cruise animation and a fixed, checked landing on the far bank.
function flight.cross(e,foe,now,dist)
    local s,h,r=e.UFESize,e.UFEDef.h,e.UFEDef.r
    if not e.UFEData.flight or e.UFEData.flight=="shot" or dist<math.max(1100*s,h*4.5)
        or dist>math.min(3100*s,6200) or now<(e.UFENextFlight or 0) or now<(e.UFECrossCheck or 0)
        or not e.loco:IsOnGround() or (e.UFEWaterDepth or 0)>0 or foe.UFEAirborne then return end
    e.UFECrossCheck=now+.8
    local p,q=e:GetPos(),foe:GetPos()
    if math.abs(p.z-q.z)>240*s then return end
    local route=e.UFEPath
    if route and route:IsValid() then
        if route:GetLength()<2.5*dist then return end
    else
        for _,f in ipairs({.38,.58}) do
            local at=LerpVector(f,p,q)
            if util.TraceLine({start=at+up*(18*s),endpos=at-up*(114*s),filter={e,foe},mask=MASK_NPCSOLID}).Hit then return end
        end
    end
    if enemyNear(e,p,3.5*h+r) then return end
    local a={start=p,crossing=true,height=math.min(540*s,2800),mins=Vector(-r,-r,3*s),maxs=Vector(r,r,h+8*s)}
    local gap=r+(foe.IsUFE and foe.UFEDef.r or 23)+95*s
    local front=Vector(p.x-q.x,p.y-q.y,0):GetNormalized()
    for _,dir in ipairs({front,Vector(0,1,0),Vector(0,-1,0),Vector(1,0,0),Vector(-1,0,0)}) do
        a.tip=groundAt(e,q+dir*gap)
        if a.tip then
            local prev=p
            for i=1,24 do
                local point=path(a,i/24)
                if not clear(e,a,prev,point) or not util.IsInWorld(point+a.maxs) then a.tip=nil break end
                prev=point
            end
            if a.tip then break end
        end
    end
    if not a.tip then return end
    local rate=14/math.Clamp(2+dist/(520*s),5,9)
    if not e:UFEPlay(904,"flight",60*rate/e.UFEDef.fps) then return end
    e:SetAngles(Angle(0,(a.tip-p):Angle().y,0))
    e.UFENextFlight=now+14
    takeoff(e,a,now)
    return true
end

function flight.escape(e,foe,now)
    -- A recent dive or patrol must not block the low-health retreat.
    if not e.UFEData.clips[904] or e.UFEData.flight=="shot"
        or now<(e.UFENextRetreat or 0) or (e.UFEWaterDepth or 0)>0 then return end
    local p,s,r=e:GetPos(),e.UFESize,e.UFEDef.r
    local heading=(p-foe:GetPos()):Angle().y
    local a={start=p,crossing=true,height=math.min(420*s,2200),mins=Vector(-r,-r,3*s),maxs=Vector(r,r,e.UFEDef.h+8*s)}
    for _,turn in ipairs({0,42,-42,72,-72}) do
        local dir=Angle(0,heading+turn,0)
        a.tip=groundAt(e,p+dir:Forward()*math.min(1350*s,4400))
        if a.tip and math.abs(a.tip.z-p.z)<200*s then
            local prev=p
            for j=1,24 do
                local q=path(a,j/24)
                if not clear(e,a,prev,q) or not util.IsInWorld(q+a.maxs) then a.tip=nil break end
                prev=q
            end
            if a.tip and e:UFEPlay(904,"flight",60*2.8/e.UFEDef.fps) then
                e:SetAngles(dir)
                e.UFENextFlight,e.UFENextRetreat=math.max(e.UFENextFlight or 0,now+14),now+17
                takeoff(e,a,now)
                return true
            end
        end
    end
end

local function corridor(e,base,dir)
    local s=e.UFESize
    local r,h=e.UFEDef.r,e.UFEDef.h
    local route={mins=Vector(-r,-r,3*s),maxs=Vector(r,r,h+8*s)}
    local lift=math.min(1960*s,5600)
    local delta=(up+dir*.56)*lift
    local hit=util.TraceHull({start=base,endpos=base+delta,mins=route.mins,maxs=route.maxs,
        mask=MASK_NPCSOLID,filter=e})
    local top=base+delta*(hit.Hit and hit.Fraction*.91 or 1)
    if hit.StartSolid or top.z-base.z<math.min(380*s,1650)
        or not util.IsInWorld(top+route.maxs) or not util.IsInWorld(top+route.mins) then return end
    return route,top
end

function flight.arrive(e,now)
    local base=groundAt(e,e:GetPos())
    if not base then return end
    local a,top=corridor(e,base,-e:GetForward())
    if not a or not e:UFEPlay(906,"intro",74/e.UFEDef.fps) then return end
    local lift=math.min(770*e.UFESize,2400)
    if top.z-base.z>lift then top=LerpVector(lift/(top.z-base.z),base,top) end
    a.start,a.tip,a.arriving,a.lifted=top,base,true,true
    e:SetPos(top)
    e.UFENextFlight=now+12
    takeoff(e,a,now)
    return true
end

function flight.depart(e)
    if not e.UFEDef.hero or e.UFEDef.allyBeast or not e.UFEHost and not e:UFERedTimer()
        or not e.loco:IsOnGround() or e.UFEPair or e.UFEAirborne then return end
    -- A blocked route permits changing back in place. A live threat does not.
    if enemyNear(e,e:GetPos()) then return false end
    local start=e:GetPos()
    for i=0,3 do
        local dir=Angle(0,e:GetAngles().y+90*i,0):Forward()
        local a,top=corridor(e,start,dir)
        if a and e:UFEPlay(905,"flight",60/e.UFEDef.fps) then
            e:SetAngles(dir:Angle())
            e.UFETarget,e.UFEPatrol,e.UFEHome=nil,nil,nil
            e:SetNWEntity("UFEFighting",NULL)
            e:SetNWFloat("UFEBattleUntil",0)
            a.start,a.tip,a.leaving=start,top,true
            takeoff(e,a,CurTime())
            return true
        end
    end
end

local function shelter(e,a)
    local now=CurTime()
    e.UFEAway={home=a.start,solid=e:GetSolid(),gravity=a.gravity,last=now,fraction=0}
    e.UFEState="away"
    e:SetPlaybackRate(0)
    e:SetSolid(SOLID_NONE)
    e:AddFlags(FL_NOTARGET)
    e:SetNoDraw(true)
    e.loco:SetGravity(0)
    e.loco:SetVelocity(vector_origin)
end

local function returnFrom(e,away,foe,now)
    local s=e.UFESize
    local pos=foe and foe:GetPos() or away.home
    local gap=(foe and foe.IsUFE and foe.UFEDef.r or 23)+e.UFEDef.r+math.min(285*s,1370)
    local yaw=foe and (away.home-pos):Angle().y or e:GetAngles().y
    for i=0,8 do
        local dir=Angle(0,yaw+i*45,0):Forward()
        local home=foe and i==8 or not foe and i==0
        local base=groundAt(e,home and away.home or pos+dir*gap)
        if base then
            local a,top=corridor(e,base,dir)
            if a then
                e.UFETarget=foe
                if not e:UFEPlay(906,"flight",60/e.UFEDef.fps) then return end
                a.start,a.tip,a.arriving,a.lifted=top,base,true,true
                e:SetAngles(Angle(0,home and not foe and yaw+180 or (pos-base):Angle().y,0))
                e:SetPos(top)
                e:SetSolid(away.solid)
                e:RemoveFlags(FL_NOTARGET)
                e:SetNoDraw(false)
                e.loco:SetGravity(away.gravity)
                e.UFEAway=nil
                e.UFENextSearch,e.UFENextMove,e.UFENextFlight=0,0,now+12
                takeoff(e,a,now)
                return true
            end
        end
    end
end

function flight.rest(e,now,paused)
    local away=e.UFEAway
    local dt=now-away.last
    away.last=now
    if paused then return end
    local foe=enemyNear(e,away.home)
    if foe then returnFrom(e,away,foe,now) return end
    local maximum=e:GetMaxHealth()
    if e:Health()>=maximum then
        returnFrom(e,away,nil,now)
        return
    end
    local gain=away.fraction+maximum*dt/30
    away.fraction=gain-math.floor(gain)
    if gain>=1 then e:SetHealth(math.min(maximum,e:Health()+math.floor(gain))) end
end

-- Measure the free ground between the two hulls. This only gates takeoff,
-- never an interception by a fighter already on patrol.
function flight.inRange(e,free)
    if e.UFEId=="nx_one" then return free>245*e.UFESize and free<1540*e.UFESize end
    if e.UFEDef.hero or e.UFEData and e.UFEData.fly then return free>3.5*e.UFEDef.h and free<5.5*e.UFEDef.h end
    return free>293*e.UFESize and free<810*e.UFESize
end

function flight.start(e,foe,now,dir)
    local kind=e.UFEData.flight
    local shot=kind=="shot"
    if not kind or shot and not foe or not e.loco:IsOnGround() or (e.UFEWaterDepth or 0)>0
        or now<(e.UFENextFlight or 0) then return end
    local s=e.UFESize
    local h,r=e.UFEDef.h,e.UFEDef.r
    local p=e:GetPos()
    local wing=e.UFEId=="nx_one"
    if (e.UFEDef.hero or e.UFEData.fly) and enemyNear(e,p,(wing and 245*s or 3.5*h)+r) then return end
    local a={start=p,height=(shot and 112 or 191)*s,foe=foe,
        mins=Vector(-r,-r,3*s),maxs=Vector(r,r,h+8*s)}
    local length=math.min(570*s,2400)
    if foe then
        local delta=foe:GetPos()-p
        if not foe.IsUFE and not (wing and (foe:IsNPC() or foe:IsNextBot())) then return end
        if math.abs(delta.z)>62*s or foe.UFEPair or foe.UFEAirborne then return end
        delta.z=0
        dir=delta:GetNormalized()
        length=delta:Length()-strikeGap(e,foe,dir)
        if e.UFEDef.hero or e.UFEData.fly then
            if not flight.inRange(e,delta:Length()-r-(foe.IsUFE and foe.UFEDef.r or 23)) then return end
        elseif length<175*s or length>850*s then return end
        if shot then length=math.min(length*.2,94*s)
        else
            if wing then
                a.pass=foe.IsUFE and math.Clamp(foe.UFEDef.h*.58-66*s,4*s,130*s) or 4*s
            else
                a.pass=math.Clamp(foe.UFEDef.h*.68-h*.48,28*s,112*s)
            end
            a.axis,a.gap=dir,delta:Length()-length
        end
    elseif e.UFEHome and e.UFEHome:Distance(p)>length*.58 then
        dir=e.UFEHome-p
        dir.z=0
        dir:Normalize()
    end
    if not foe then
        if not patrol(e,a,dir:Angle().y) then return end
    else
        a.tip=groundAt(e,p+dir*length)
        if not a.tip then return end
        local prev=p
        for i=1,12 do
            local q=path(a,i/12)
            if not clear(e,a,prev,q) or not util.IsInWorld(q+up*h) then return end
            prev=q
        end
    end
    e:SetAngles(Angle(0,dir:Angle().y,0))
    local speed=foe and not shot and math.Clamp(1050*s/length,1,1.38) or 1
    if not e:UFEPlay(foe and 901 or 904,shot and "special" or "flight",60*speed/e.UFEDef.fps) then return end
    e.UFENextFlight=now+(foe and (wing and math.Rand(7,11) or math.Rand(12,19)) or math.Rand(32,54))
    e.UFENextRest=now+7
    e.UFEPatrol=nil
    if shot then e.UFENextRanged=now+8 end
    takeoff(e,a,now)
    return true
end

function flight.stop(e)
    local a=e.UFEAirborne
    e.UFEAirborne=nil
    a.wind:Stop()
    if a.route or a.dive then e:SetAngles(Angle(0,e:GetAngles().y,0)) end
    e.loco:SetGravity(a.gravity)
    if a.step then e.loco:SetStepHeight(a.step) end
    e.loco:SetVelocity(vector_origin)
    if not a.leaving and a.lifted and not a.landed and math.abs(e:GetPos().z-a.tip.z)<7*e.UFESize then
        e:UFEGround(19,e:GetPos(),1.02)
        e:UFEQuake(e:GetPos(),1.45,true)
    end
end

-- For an oncoming enemy, spend less of the animation travelling forward.
-- Keep the original attack line and never slide back or chase a sidestep.
local function brake(e,a,q,t)
    local axis=a.axis
    if not axis then return q end
    local length=(a.tip-a.start):Dot(axis)
    local travel=(q-a.start):Dot(axis)
    if length<=0 or travel<=0 then return q end
    local cut=a.cut or 0
    if not a.hit and not e.UFEDidHit and IsValid(a.foe) and not a.foe.UFEDead then
        local d=a.foe:GetPos()-a.tip
        local along=d:Dot(axis)
        if math.abs(d.x*axis.y-d.y*axis.x)<a.gap then
            cut=math.max(cut,a.gap-along)
        end
    end
    if cut>(a.cut or 0) then
        -- Test the new landing, not the patch of ground we are flying over.
        -- A chasm halfway along must never undo braking in a single frame.
        local remaining=(a.tip-e:GetPos()):Dot(axis)
        cut=math.min(cut,length,math.max(0,remaining))
        local floor=groundAt(e,a.tip-axis*cut)
        if floor and math.abs(floor.z-a.tip.z)<=37*e.UFESize then
            a.cut,a.floor=cut,floor.z
        end
    end
    if not a.cut then return q end
    local step=math.max(0,(q-e:GetPos()):Dot(axis))
    local shorten=math.min(step,a.cut*math.min(1,travel/length))
    return q-axis*shorten+up*((a.floor-a.tip.z)*ramp(t,.53,a.land or .94))
end

function flight.step(e,frame,last)
    local a=e.UFEAirborne
    local t=math.min(frame/last,1)
    local q
    if a.leaving or a.arriving then
        local phase=a.leaving and t or 1-t
        local f=math.max(0,(phase-.09)/.91)^2
        q=LerpVector(a.leaving and f or 1-f,a.start,a.tip)
    elseif a.route then
        q=approach(e,a,t,last)
        if not q then return false end
    elseif a.dive then
        local lean=ramp(t,.34,.47)*ramp(.68-t,0,.15)
        e:SetAngles(Angle((e.UFEData.flight=="hover" and 8 or 21)*lean,
            a.heading+a.curve*ramp(t,.34,.61),a.curve*.09*lean))
        q=divePath(a,t)
    else q=path(a,t) end
    q=brake(e,a,q,t)
    if not clear(e,a,e:GetPos(),q) then
        flight.stop(e)
        if a.leaving then e.UFELeaveAt,e.UFELeaveRetry=CurTime(),CurTime()+3 end
        e:UFEIdle()
        return false
    end
    e.loco:SetVelocity(vector_origin)
    e:SetPos(q)
    if not a.lifted and q.z-a.start.z>=6*e.UFESize then
        a.lifted=true
        e:UFEGround(18,a.start,1.15)
        e:UFEQuake(a.start,.83,true)
    elseif not a.leaving and a.lifted and not a.landed and t>=(a.land or .83) and q.z-(a.floor or a.tip.z)<6*e.UFESize then
        a.landed=true
        e:UFEGround(19,q,1.1)
        e:UFEQuake(q,1.45,true)
    end
    local now=CurTime()
    local dt=now-a.soundAt
    if dt>=.13 then
        local speed=math.min(1,q:Distance(a.soundPos)/(dt*408*math.min(2.2,e.UFESize)))
        if math.abs(speed-(a.windSpeed or 0))>.04 then
            a.windSpeed=speed
            a.wind:ChangeVolume(speed*.38,.14)
            a.wind:ChangePitch(math.floor(78+33*speed),.16)
        end
        a.soundAt,a.soundPos=now,q
    end
    local foe=a.foe
    local wing=e.UFEId=="nx_one"
    if a.pass and t>=(wing and .65 or .50) and t<.79 and not a.hit and IsValid(foe) and not foe.UFEDead and not foe.UFEPair then
        local hand=e:UFEBone(e.UFEData.fly and e.UFEData.fly[2] or e.UFEData.handJoint)
        if e.UFEId=="fe3_bem" then hand=e:GetPos()+(e:GetForward()*68+up*114)*e.UFESize end
        if hand then
            -- The tip of THE ONE's long claw is 89 model units beyond the wrist.
            local tip=wing and e:UFEBone(22,Vector(88.8,2.93,-6.33)) or hand
            local radius=(wing and 24 or e.UFEData.flight=="hover" and 52 or 29)*e.UFESize
            local point
            if foe.IsUFE then
                point=foe:UFEContact(wing and hand or a.hand or hand,tip,radius)
            else
                local _,edge=util.DistanceToLine(hand,tip,foe:WorldSpaceCenter())
                local near=foe:NearestPoint(tip)
                if tip:DistToSqr(near)<=radius*radius then point=near
                else
                    near=foe:NearestPoint(edge)
                    if edge:DistToSqr(near)<=radius*radius then point=near end
                end
            end
            a.hand=tip
            if point then
                a.hit=true
                e:UFEHit(foe,point,e.UFEData.airPower,5,27,false)
            end
        end
    end
    if t>=1 then
        flight.stop(e)
        if a.leaving then shelter(e,a) return false end
    end
    return true
end
return flight
