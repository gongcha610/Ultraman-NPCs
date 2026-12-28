-- Ultra Air Catch. The PS2 take joins a 376-frame hold to two 80-frame
-- shots. The opening pulse lifts the opponent. Only the disc does damage.
local air={}
local function clear(b,goal)
    local low,high=b:GetCollisionBounds()
    local tr=util.TraceHull({start=b:GetPos(),endpos=goal,filter=b,mask=MASK_NPCSOLID,
        mins=low+Vector(0,0,1),maxs=high})
    return not tr.Hit and not tr.StartSolid
end

function air.fits(a,b,feed)
    if not b.IsUFE or b.UFEPair or b.UFEAirborne or b.UFEDrop or b.UFEDead or b.UFEViewing
        or b.UFEDef.h>410*a.UFESize or b.UFEDef.n=="zol" or b.UFEDef.n=="gata" then return false end
    local rise=Vector(0,0,math.min(158*a.UFESize,b.UFEDef.h*.75))
    if feed then
        local delta,s=b:GetPos()-a:GetPos(),a.UFESize
        if math.abs(delta.z)>36*s or delta:Length2D()>385*s or b.UFEDef.h<95*s or b.UFEDef.h>312*s then return end
        local r=69*s
        local tr=util.TraceHull({start=a:GetPos()+Vector(0,0,456*s),endpos=b:GetPos()+Vector(0,0,456*s),
            mins=Vector(-r,-r,-33*s),maxs=Vector(r,r,253*s),filter={a,b},mask=MASK_SOLID})
        if tr.Hit or tr.StartSolid then return end
        rise.z=614*s-b.UFEDef.h*.55
    end
    if clear(b,b:GetPos()+rise) then return rise end
end

function air.start(a,b,feed)
    local rise=air.fits(a,b,feed)
    if not rise or b.UFEState=="fall" or b.UFEState=="up" or b.UFEState=="intro" then return end
    local id=b.UFEData.motion.hurt[1]
    -- Only Leo's matching stage take contains the actual struggle and lift.
    local leo=feed and b.UFEId=="fe3_leo" and b.UFESize==a.UFESize
    if leo then id=436 end
    if not id or not b:UFEPlay(id,"caught",(b.UFEData.clips[id][1]-1)*a.UFERate/(5*(b.UFEDef.fps or 60))) then return end
    if leo then b:SetAngles(Angle(0,a:GetAngles().y+180,0)) end
    b.UFEAirHeld={origin=b:GetPos(),rise=rise,gravity=b.loco:GetGravity(),step=b.loco:GetStepHeight()}
    -- Otherwise the locomotor snaps the first part of the lift back to the floor.
    b.loco:SetStepHeight(1)
    b.loco:SetGravity(0)
    b.loco:SetVelocity(vector_origin)
    b.UFEPush=nil
    a.UFEPair,b.UFEPair=b,a
    a.UFEGripped=true
    b.UFEGripPos=b:GetPos()
    if feed then
        b.UFEAirHeld.feed,b.UFEAirHeld.leo=true,leo
        a.UFEGripPos=a:GetPos()
        a.UFEHitFrame=a.UFEActiveSkill[7].hits[1][1]
    else a.UFEHitFrame=464 end
    return true
end

function air.step(b,f)
    local w=b.UFEAirHeld
    local t=math.Clamp((f-305)/71,0,1)
    if w.feed then
        -- Two pulls in the source. The first tightens the tentacles, the
        -- second brings the victim into the dome.
        local first=math.Clamp((f-300)/69,0,1)
        local last=math.Clamp((f-390)/64,0,1)
        t=.27*first*first*(3-2*first)+.73*last*last*(3-2*last)
    else t=t*t*(3-2*t) end
    local goal=w.origin+w.rise*t
    if not clear(b,goal) then return false end
    b.loco:SetVelocity(vector_origin)
    b:SetPos(goal)
    if w.leo then
        b:SetCycle(math.min(f/586,.999))
        b:SetUFEDisplacement(w.origin-goal)
        if f>=222 and not w.cry then b:UFECue(205,.74) w.cry=true end
    end
    b.UFEGripPos=goal
    return true
end

function air.stop(b)
    if b.UFEAirHeld.leo then b:SetUFEDisplacement(vector_origin) end
    b.loco:SetStepHeight(b.UFEAirHeld.step)
    b.loco:SetGravity(b.UFEAirHeld.gravity)
    b.UFEAirHeld,b.UFEGripPos=nil,nil
    if not b.UFEDead then b:UFEIdle() end
end
return air
