-- Ultra Air Catch. The PS2 take joins a 376-frame hold to two 80-frame
-- shots. The opening pulse lifts the opponent. Only the disc does damage.
local air={}
local function clear(b,goal)
    local low,high=b:GetCollisionBounds()
    local tr=util.TraceHull({start=b:GetPos(),endpos=goal,filter=b,mask=MASK_NPCSOLID,
        mins=low+Vector(0,0,1),maxs=high})
    return not tr.Hit and not tr.StartSolid
end

function air.fits(a,b)
    if not b.IsUFE or b.UFEPair or b.UFEAirborne or b.UFEDrop or b.UFEDead or b.UFEViewing
        or b.UFEDef.h>410*a.UFESize or b.UFEDef.n=="zol" or b.UFEDef.n=="gata" then return false end
    local rise=Vector(0,0,math.min(158*a.UFESize,b.UFEDef.h*.75))
    if clear(b,b:GetPos()+rise) then return rise end
end

function air.start(a,b)
    local rise=air.fits(a,b)
    if not rise or b.UFEState=="fall" or b.UFEState=="up" or b.UFEState=="intro" then return end
    local id=b.UFEData.motion.hurt[1]
    if not id or not b:UFEPlay(id,"caught",(b.UFEData.clips[id][1]-1)*a.UFERate/(5*(b.UFEDef.fps or 60))) then return end
    b.UFEAirHeld={origin=b:GetPos(),rise=rise,gravity=b.loco:GetGravity(),step=b.loco:GetStepHeight()}
    -- Otherwise the locomotor snaps the first part of the lift back to the floor.
    b.loco:SetStepHeight(1)
    b.loco:SetGravity(0)
    b.loco:SetVelocity(vector_origin)
    b.UFEPush=nil
    a.UFEPair,b.UFEPair=b,a
    a.UFEGripped=true
    b.UFEGripPos=b:GetPos()
    a.UFEHitFrame=464
    return true
end

function air.step(b,f)
    local w=b.UFEAirHeld
    local t=math.Clamp((f-305)/71,0,1)
    local goal=w.origin+w.rise*(t*t*(3-2*t))
    if not clear(b,goal) then return false end
    b.loco:SetVelocity(vector_origin)
    b:SetPos(goal)
    b.UFEGripPos=goal
    return true
end

function air.stop(b)
    b.loco:SetStepHeight(b.UFEAirHeld.step)
    b.loco:SetGravity(b.UFEAirHeld.gravity)
    b.UFEAirHeld,b.UFEGripPos=nil,nil
    if not b.UFEDead then b:UFEIdle() end
end
return air
