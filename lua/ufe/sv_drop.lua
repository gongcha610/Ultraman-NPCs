-- Check a whole jump, including the outside corner of the takeoff ledge.
local drop={}
local up=Vector(0,0,1)
local function point(a,t)
    local along=a.vault and t*t*t*(10+t*(6*t-15)) or t
    local p=a.base+a.delta*along+up*(a.arc*t*(1-t))
    if a.shift and t>a.shiftAt then
        local f=(t-a.shiftAt)/(1-a.shiftAt)
        p=p+a.shift*(f*f*(3-2*f))
    end
    return p
end

-- The locomotor can bridge a slot shorter than a stride. Require a
-- supported far lip within that stride, on the centre and both foot paths.
local function unsupported(e,p,dir,length,step)
    local s=e.UFESize
    local span=math.min(45*s,e.UFEDef.r*1.2)
    local intervals=math.Clamp(math.ceil(length/math.min(14*s,span*.36)),1,25)
    local pitch=length/intervals
    local scan={mask=MASK_NPCSOLID,filter=e}
    local down=up*(step+24*s)
    local z,last=p.z,0
    for i=1,intervals+1 do
        local at=i*pitch
        if i>intervals then
            if last==intervals*pitch then return false end
            at=last+span
        end
        scan.start=p+dir*at
        scan.start.z=z+step
        scan.endpos=scan.start-down
        local t=util.TraceLine(scan)
        if t.Hit and not t.HitSky and (t.StartSolid or t.HitNormal.z>=.64) then
            if not t.StartSolid then z=t.HitPos.z end
            last=at
        elseif at-last>=span or i>intervals then
            return true
        end
    end
    return false
end

-- Sample the intervening floor as well as the far lip. One trace at the
-- end can land on a narrow median with a trench on either side.
function drop.edge(e,p,dir,length)
    local s=e.UFESize
    local step=e.UFEHumanStep or math.max(12,29*s)
    if s>1 and length>0 then
        if unsupported(e,p,dir,length,step) then return true end
        local side=Vector(-dir.y,dir.x,0)*(.76*e.UFEDef.r)
        if unsupported(e,p+side,dir,length,step) or unsupported(e,p-side,dir,length,step) then
            return true,true
        end
        return false
    end
    local count=math.Clamp(math.ceil(length/math.max(22,61*s)),1,6)
    local scan={mask=MASK_NPCSOLID,filter=e}
    local down=up*(step+math.max(42,36*s))
    for i=1,count do
        scan.start=p+dir*(length*i/count)+up*step
        scan.endpos=scan.start-down
        if not util.TraceLine(scan).Hit then return true end
    end
    return false
end

local function clearArc(a,from)
    from=from or 0
    local start=point(a,from)+up*1.5
    for i=1,12 do
        local t=from+(1-from)*i/12
        local test=t<.2 and a.lift or a.trace
        test.start,test.endpos=start,point(a,t)
        local tr=util.TraceHull(test)
        if tr.Hit or tr.StartSolid then return end
        start=test.endpos
    end
    return a
end

local function landing(e,test,base,dir,side,rise)
    local s,r,h=e.UFESize,e.UFEDef.r,e.UFEDef.h
    test.start=base+up*rise
    -- A pit already classified as missing floor is not a landing.
    test.endpos=base-up*math.max(42,36*s)
    local floor=util.TraceHull(test)
    if not floor.Hit or floor.StartSolid or floor.HitSky or floor.HitNormal.z<.7 or not floor.HitWorld then return end
    local tip=floor.HitPos+up*1.5
    if not util.IsInWorld(tip+up*h) then return end
    -- A hull may be balanced on a rail or the very edge of a roof.
    for _,offset in ipairs({dir*.72,dir*-.72,side*.72,side*-.72}) do
        local at=tip+offset*r
        local tr=util.TraceLine({start=at+up*2,endpos=at-up*math.max(14,28*s),filter=e,mask=MASK_NPCSOLID})
        if not tr.HitWorld or not tr.Hit or tr.HitSky or tr.HitNormal.z<.66 then return end
    end
    return tip
end

-- These traversal banks put a standing back handspring after the dash.
-- Zetton and FE0 Baltan use the same slot for a non-rotating evade.
function drop.backflip(e)
    local g=e.UFEDef.g
    if g~="fe3" and g~="fe0" and g~="fer" then return end
    if e.UFEId=="fe3_zet" or e.UFEId=="fe0_zet" or e.UFEId=="fe0_bal" then return end
    local id=e.UFEData.motion.walk+(g=="fer" and 8 or 6)
    local clip=e.UFEData.clips[id]
    if clip and (clip[1]==(g=="fer" and 34 or 68) or e.UFEId=="fe3_eity" or e.UFEId=="fe0_mebi") then return id end
end

-- A player jump uses the same measured hull and landing checks as an AI vault.
function drop.manual(e,now,dir)
    local s,r,h=e.UFESize,e.UFEDef.r,e.UFEDef.h
    if now<(e.UFENextDrop or 0) or e.UFECompact or not e.loco:IsOnGround()
        or e.UFEData.motion.walk==e.UFEData.motion.idle then return end
    local p=e:GetPos()
    local forward=dir:IsZero() and e:GetForward() or dir
    local side=Vector(-forward.y,forward.x,0)
    local test={mins=Vector(-r,-r,0),maxs=Vector(r,r,h),mask=MASK_NPCSOLID,filter=e}
    for _,reach in ipairs({220,110,0}) do
        local goal=landing(e,test,p+dir*reach*s,forward,side,48*s)
        if goal then
            local a={base=p,delta=goal-p,duration=.74,arc=428*s,trace=test,across=true,manual=true}
            if dir:Dot(e:GetForward())<-.65 then a.flip=drop.backflip(e) end
            if clearArc(a) then drop.start(e,a,now) return true end
        end
        if dir:IsZero() then return end
    end
end

-- If both walking flanks are closed by a pile, try a short vault first.
-- Only the bodies already touching the feet may be left on the way up.
function drop.escape(e,now,dir,foe,blocked)
    if now<(e.UFENextDrop or 0) or now<(e.UFEPileCheck or 0) or not e.loco:IsOnGround()
        or e.UFEAirborne or (e.UFEWaterDepth or 0)>e.UFEDef.h*.12 then return end
    e.UFEPileCheck=now+.52
    local p,s,r,h=e:GetPos(),e.UFESize,e.UFEDef.r,e.UFEDef.h
    local width=r+176*s
    local bodies=0
    for _,v in ipairs(ents.FindInBox(p-Vector(width,width,54*s),p+Vector(width,width,96*s))) do
        if v:GetClass()=="prop_ragdoll" then bodies=bodies+1 end
        if bodies==2 then break end
    end
    -- A single body can seal a narrow lane if both walking flanks failed.
    if bodies<(blocked and 1 or 2) then return end
    local lo,hi=Vector(-r,-r,0),Vector(r,r,h)
    local test={mins=lo,maxs=hi,mask=MASK_NPCSOLID,filter=e,start=p+up*1.5,endpos=p+up*2}
    local first=util.TraceHull(test)
    local lift
    if first.StartSolid and IsValid(first.Entity) and first.Entity:GetClass()=="prop_ragdoll" then
        local ignore={e}
        for _,v in ipairs(ents.FindInBox(p-Vector(r,r,8*s),p+Vector(r,r,65*s))) do
            if v:GetClass()=="prop_ragdoll" then ignore[#ignore+1]=v end
        end
        lift={mins=lo,maxs=hi,mask=MASK_NPCSOLID,filter=ignore}
    end
    local side=Vector(-dir.y,dir.x,0)
    for _,angle in ipairs({0,42,-42,82,-82,137,-137,180}) do
        local rad=math.rad(angle)
        local heading=dir*math.cos(rad)+side*math.sin(rad)
        local right=Vector(-heading.y,heading.x,0)
        for _,reach in ipairs({286,400,510}) do
            local tip=landing(e,test,p+heading*reach*s,heading,right,74*s)
            if tip then
                local a={base=p,delta=tip-p,duration=.61+reach/860,trace=test,lift=lift,foe=foe,across=true,vault=true}
                for _,height in ipairs({98,172}) do
                    a.arc=4*height*s
                    if clearArc(a) then return a end
                end
            end
        end
    end
end

-- Cross a gap or vault a low obstacle. The recipient's hull may occupy
-- the straight landing, so also check both shoulders before going around.
function drop.cross(e,foe,now,dir,dist,gap,edge,barrier,normal)
    if now<(e.UFENextDrop or 0) or now<(e.UFECrossAt or 0) or not e.loco:IsOnGround()
        or e.UFEAirborne or foe.UFEAirborne or (e.UFEWaterDepth or 0)>e.UFEDef.h*.12 then return end
    local s,r,h=e.UFESize,e.UFEDef.r,e.UFEDef.h
    local p=e:GetPos()
    if dist<gap+27*s or math.abs(p.z-foe:GetPos().z)>math.max(48,108*s) then return end
    e.UFECrossAt=now+.32
    local side=Vector(-dir.y,dir.x,0)
    local limit=math.max(162,512*s)
    local across=math.min(limit,dist-gap)
    local near=math.max(2.2*r,edge and 130*s or 97*s,(barrier or 0)+2*r)
    if near>across then near=across end
    local rise=math.min(h*.45,104*s)
    local test={mins=Vector(-r,-r,0),maxs=Vector(r,r,h),mask=MASK_NPCSOLID,filter=e}
    local function try(x,y)
        if barrier and not edge and x<barrier+1.8*r and math.abs(y)<r then return end
        -- A diagonal hop can get closer to the target while landing
        -- against the very same wall, undoing the previous sidestep.
        if barrier and normal and math.abs(normal.z)<.4
            and (dir*(x-barrier)+side*y):Dot(normal)>-r*.85 then return end
        local base=p+dir*x+side*y
        local tip=landing(e,test,base,dir,side,rise)
        if not tip then return end
        local delta=tip-p
        local seconds=math.Clamp(.53+delta:Length()/(730*s),.69,1.28)
        local lift=math.min(h*.65,math.max(64*s,x*.22))+.5*math.abs(delta.z)
        local a={base=p,delta=delta,duration=seconds,arc=lift*4,trace=test,foe=foe,across=true}
        if clearArc(a) then return a end
        if lift<h*.65 then
            a.arc=h*2.6
            if clearArc(a) then return a end
        end
        -- On a narrow street the hull can touch the wall before the feet
        -- have risen. Lift first and slow over the far lip, only if there
        -- is a supported landing within striking distance on the other side.
        if s>1 and barrier and x>=dist-gap-18*s and math.abs(tip.z-foe:GetPos().z)<47*s then
            a.vault=true
            a.duration=seconds+.28
            for _,height in ipairs({.65,.98,1.45}) do
                a.arc=4*math.min(h*height,270*s)
                if clearArc(a) then return a end
            end
        end
    end
    -- Prefer a short hop over a wall, and the far bank over a median.
    for i=0,3 do
        local f=edge and 1-i/3 or i/3
        local path=try(near+(across-near)*f,0)
        if path then return path end
    end
    local flank=math.max(r+(foe.IsUFE and foe.UFEDef.r or 22)+12*s,gap*.83)
    -- Large heads and tails can push the desired stand-off point into
    -- a trench. Search diagonally along the opponent's contact radius.
    if barrier or edge then
        for _,u in ipairs({.7,.44,.22}) do
            local x,y=dist-gap*u,gap*math.sqrt(1-u*u)
            if x*x+y*y<=limit*limit then
                local path=try(x,y) or try(x,-y)
                if path then return path end
            end
        end
    end
    local x=math.min(limit*.94,dist-15*s)
    if x*x+flank*flank<=limit*limit then
        local path=try(x,flank) or try(x,-flank) or try(across,flank) or try(across,-flank)
        if path then return path end
    end
    if s>1 and barrier then
        -- If the stand-off circle is on the rim, use the remaining reach
        -- of a close strike. The same hull sweep still includes the foe.
        local reach=gap+16*s
        if dist>reach and dist-reach<=limit then
            local path=try(dist-reach,0)
            if path then return path end
        end
        local forward,offset=dist+.4*reach,math.sqrt(.84)*reach
        if forward*forward+offset*offset<=limit*limit then
            return try(forward,offset) or try(forward,-offset)
        end
    end
end

local function route(e,foe,at,r,h)
    local target=foe:GetPos()
    local test={start=at,endpos=at-up*(at.z-target.z+math.max(49,47*e.UFESize)),
        mins=Vector(-r,-r,0),maxs=Vector(r,r,h),filter=e,mask=MASK_NPCSOLID}
    local ground=util.TraceHull(test)
    if not ground.Hit or ground.StartSolid or ground.HitSky or ground.HitNormal.z<.68
        or math.abs(ground.HitPos.z-target.z)>math.max(45,38*e.UFESize)
        or IsValid(ground.Entity) and (ground.Entity:IsNextBot() or ground.Entity:IsNPC() or ground.Entity:IsPlayer()) then return end
    local tip=ground.HitPos+up*1.5
    if not util.IsInWorld(tip+up*h) then return end
    local clear=util.TraceLine({start=tip+up*(h*.56),endpos=foe:WorldSpaceCenter(),mask=MASK_SOLID,filter={e,foe}})
    if clear.Hit then return end
    local start=e:GetPos()
    local delta=tip-start
    local g=math.max(e.loco:GetGravity(),500)
    local lift=math.Clamp(72*e.UFESize,32,202)
    local seconds=math.sqrt(2*lift/g)+math.sqrt(2*(lift-delta.z)/g)
    if delta:Length2D()>seconds*math.max(332,450*e.UFESize) then return end
    local a={base=start,delta=delta,duration=seconds,arc=.5*g*seconds*seconds,trace=test,foe=foe}
    return clearArc(a)
end

function drop.plan(e,foe,now)
    if e.UFEData.motion.walk==e.UFEData.motion.idle or not e.loco:IsOnGround()
        or now<(e.UFENextDrop or 0) or foe.UFEAirborne or foe.UFEDrop then return end
    local p=e:GetPos()
    local s=e.UFESize
    local d=foe:GetPos()-p
    if d.z>-math.max(61,36*s) or d.z<-math.min(4000,2100*math.max(1,s)) then return end
    d.z=0
    local dist=d:Length()
    if dist>math.max(525,750*s) then return end
    local prev=e.UFEDropPlan
    if prev and now<prev.untilTime and prev.foe==foe and p:DistToSqr(prev.base)<4 then return prev.path end
    local memo={base=p,untilTime=now+.34,foe=foe}
    e.UFEDropPlan=memo
    local r,h=e.UFEDef.r+1,e.UFEDef.h
    local dir=dist>1 and d/dist or e:GetForward()
    local side=Vector(-dir.y,dir.x,0)
    local gap=r+(foe.IsUFE and foe.UFEDef.r or 21)+62*s
    local function try(x,y)
        if x<=0 then return end
        return route(e,foe,p+dir*x+side*y+up*3,r,h)
    end
    -- An opponent tight against the wall can occupy the first safe spot.
    -- Continue past either shoulder, with enough outward travel to clear the rim.
    local beyond=math.max(gap,125)
    memo.path=try(dist-gap,0) or try(dist,gap) or try(dist,-gap)
        or try(dist+beyond,gap) or try(dist+beyond,-gap)
        or try(dist+beyond*1.55,0) or try(dist+2*beyond,gap) or try(dist+2*beyond,-gap)
    return memo.path
end

-- Try both sides of the actual wall. Prefer a turn from which the whole
-- body can continue to the target; otherwise follow the face past the corner.
function drop.around(e,foe,dir,dist,gap,wall)
    local p,s,r=e:GetPos(),e.UFESize,e.UFEDef.r
    local right=Vector(-dir.y,dir.x,0)
    local side=right
    -- Following the side of a moving fighter's box can send both opponents backwards.
    local crowd=IsValid(wall.Entity) and wall.Entity.IsUFE
    if not crowd and wall.Hit and not wall.StartSolid and math.abs(wall.HitNormal.z)<.4 then
        side=Vector(-wall.HitNormal.y,wall.HitNormal.x,0):GetNormalized()
        if side:Dot(right)<0 then side=side*-1 end
    end
    local goal=foe:GetPos()
    -- The locomotor can stop a few units inside a tree's collision mesh.
    -- Allow a little clearance only while steering out of that overlap.
    local width=wall.StartSolid and r-math.min(12,r*.06) or r
    local scan={mins=Vector(-width,-width,e.UFEHumanStep or math.max(12,27*s)),
        maxs=Vector(width,width,e.UFEDef.h-2*s),mask=MASK_NPCSOLID,filter=e}
    local best,score,way,blind
    local preferred=e.UFEDetour or (e:EntIndex()<foe:EntIndex() and 1 or -1)
    local lane=crowd and foe.UFELanes and foe.UFELanes[e]
    if lane and math.abs(lane:Dot(right))>.1 then preferred=lane:Dot(right)>0 and 1 or -1 end
    local function try(v,sign)
        local length=math.max(3*r,math.min(dist,224*s))
        scan.start=p
        scan.endpos=p+v*length
        local hit=util.TraceHull(scan)
        if hit.StartSolid then return end
        if hit.Hit then length=length*hit.Fraction-6*s end
        if length<math.max(8,.56*r) then return end
        for i=1,3 do
            local d=math.min(length,(i==1 and 76 or i==2 and 143 or 224)*s)
            if drop.edge(e,p,v,d) then return end
            local turn=p+v*d
            local toward=goal-turn
            toward.z=0
            local left=math.max(0,toward:Length()-gap)
            toward=toward:GetNormalized()
            -- A backward step must not put the original obstacle beyond
            -- the probe, making a retreat appear to be an open exit.
            local probe=math.min(318*s+math.max(0,left+gap-dist),left)
            scan.start=turn
            scan.endpos=turn+toward*probe
            local exit=util.TraceHull(scan)
            local open=not exit.Hit and not exit.StartSolid and not drop.edge(e,turn,toward,probe)
            local cost=d+left+(sign~=preferred and s*24 or 0)
            if not open then
                -- While both exits are blind, keep following the same wall.
                -- Scoring by distance to the foe here makes every step back
                -- toward the middle of a long wall look better.
                cost=dist+540*s-d*(math.abs(v:Dot(side))-.6)
                if crowd then
                    cost=cost-.7*d*v:Dot(dir)
                elseif e.UFEDetour then
                    if sign==preferred then cost=cost-38*s end
                else
                    cost=cost-.3*d*v:Dot(dir)
                end
            end
            if not score or cost<score then best,score,way,blind=turn,cost,sign,not open end
            if d>=length or open then return end
        end
    end
    for _,sign in ipairs({preferred,-preferred}) do
        if math.abs(side:Dot(dir))>.02 then try(side*sign,sign) end
        try((dir*.75+right*sign):GetNormalized(),sign)
        try(right*sign,sign)
        try((right*sign-dir*.75):GetNormalized(),sign)
    end
    if not best then try(dir*-1,preferred) end
    if best then e.UFEDetour=way end
    return best,blind
end

local function pose(e,id,seconds)
    local a=e.UFEData.clips[id]
    if not a then id=e.UFEData.motion.run a=e.UFEData.clips[id] end
    e:UFEPlay(id,"drop",(a[1]-1)/(seconds*e.UFEDef.fps))
end

function drop.start(e,a,now)
    local m=e.UFEData.motion
    local first=e.UFEData.clips[m.walk-2]
    a.staged=first and first[1]==2
    a.jump=e.UFEDef.g=="fer" and first and first[1]==45 and m.walk-2 or m.run
    a.gravity,a.step=e.loco:GetGravity(),e.loco:GetStepHeight()
    a.launch=now+.21
    e.UFEDrop=a
    e.UFEObstacle=nil
    e.UFEBypass,e.UFEPath,e.UFEPatrol,e.UFEDropPlan=nil,nil,nil,nil
    e.loco:ClearStuck()
    e.loco:SetVelocity(vector_origin)
    if not a.manual then e:SetAngles(Angle(0,a.delta:Angle().y,0)) end
    pose(e,a.staged and m.walk-3 or a.jump,a.staged and .21 or a.duration+.44)
end

local function restore(e,a)
    e.loco:SetGravity(a.gravity)
    e.loco:SetStepHeight(a.step)
end

function drop.stop(e)
    local a=e.UFEDrop
    e.UFEDrop=nil
    restore(e,a)
    e.loco:SetVelocity(vector_origin)
    e.UFENextDrop=CurTime()+.65
end

-- A teammate can occupy the destination after takeoff. Bend just the
-- remaining arc to a supported position, without moving the actor instantly.
local function adjust(e,a,t)
    if clearArc(a,t) then return end
    local dir=Vector(a.delta.x,a.delta.y,0):GetNormalized()
    local side=Vector(-dir.y,dir.x,0)
    local goal=a.base+a.delta
    for _,sign in ipairs({1,-1,1.5,-1.5}) do
        local offset=side*(sign*2.5*e.UFEDef.r)
        local tip=landing(e,a.trace,goal+offset,dir,side,34*e.UFESize)
        if tip then
            a.shift,a.shiftAt=tip-goal,t
            if clearArc(a,t) then return end
            a.shift=nil
        end
    end
end

function drop.step(e,now)
    local a=e.UFEDrop
    local foe=a.foe
    if a.landed then
        local d=a.manual and e.UFEDriver
        local link=d and d.key and d.expires>=now
        if now>=a.landed+(link and .07 or .32) then e.UFENextMove=0 e:UFEIdle() end
        return
    end
    if now<a.launch then
        if foe and (not IsValid(foe) or foe.UFEDead or foe.UFEAway) then e:UFEIdle() end
        return
    end
    if not a.started then
        if a.across and not clearArc(a) then
            e:UFEIdle()
            e.UFECrossAt,e.UFENextDrop,e.UFESteerTime=0,0,0
            return
        end
        a.started=true
        e:UFEGround(18,a.base,.82)
        e.loco:SetGravity(0)
        -- Otherwise the NextBot snaps back to the curb each tick until
        -- the jump clears the giant's entire step height.
        e.loco:SetStepHeight(1)
        if a.flip then
            pose(e,a.flip,a.duration)
            e:SetUFEHoldRoot(true)
        elseif a.staged then pose(e,e.UFEData.motion.walk-2,a.duration) end
    end
    local t=math.min(1,(now-a.launch)/a.duration)
    if a.across and not a.shift and t>=(a.check or .28) and t<.65 then
        a.check=t+.24
        adjust(e,a,t)
    end
    local tr=t<.2 and a.lift or a.trace
    tr.start=e:GetPos()+up*.5
    tr.endpos=point(a,t)
    local hit=util.TraceHull(tr)
    if hit.StartSolid or hit.Hit and hit.HitNormal.z<.68 then
        e:UFEIdle()
        return
    end
    e.loco:SetVelocity(vector_origin)
    e:SetPos(hit.HitPos)
    if a.manual and e.UFEDriver and not a.strike and not hit.Hit then
        local d=e.UFEDriver
        if d.key and now<=d.expires then
            if t>=.78 then
                d.expires=math.max(d.expires,a.launch+a.duration+.16)
            elseif not a.flip and t>=.08 and (d.key==IN_ATTACK or d.key==IN_USE) then
                e:UFEJumpStrike(a,d)
            end
        end
    end
    if t>=1 or hit.Hit then
        restore(e,a)
        a.landed=now
        e.UFENextSearch=0
        if a.strike then drop.stop(e)
        elseif a.staged then pose(e,e.UFEData.motion.walk-1,.32) end
        e:UFEGround(19,hit.HitPos,1.12)
        e:UFEQuake(hit.HitPos,1.36,true)
    end
end
return drop
