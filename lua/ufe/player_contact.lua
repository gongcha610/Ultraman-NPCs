-- The NextBot hull is for navigation. Walkers collide with the actual pose,
-- including feet outside that hull and open space between a giant's legs.
return function(ENT)
local actors,models={},{}
local function forget(e) actors[e]=nil end
function ENT:UFEPlayerContact()
    actors[self]=true
    self:CallOnRemove("ufe_player_contact",forget)
    -- NPC_ACTOR skips the player's movement hull but still accepts physgun traces.
    -- ShouldCollide also suppresses pickup even when the crosshair hits the actor.
end

local function boxes(e)
    local model=e:GetModel()
    if models[model] then return models[model] end
    local list={}
    local function add(bone,lo,hi)
        local half=(hi-lo)*.5
        list[#list+1]={bone=bone,center=(hi+lo)*.5,half=half,r=half:Length()}
    end
    for i=0,(e:GetHitBoxCount(0) or 0)-1 do
        local bone=e:GetHitBoxBone(i,0)
        local name=model=="models/ufe/dx_dt.mdl" and e:GetBoneName(bone)
        if name=="part_051" then
            -- The compiled chassis fills the space between both treads.
            -- Split along the measured wheel edges in chassis bone space.
            add(bone,Vector(-66,-69,10),Vector(-40,-12,165))
            add(bone,Vector(40,-69,10),Vector(66,-12,165))
            add(bone,Vector(-41,-61,18),Vector(41,0,157))
            add(bone,Vector(-69,-43,-19),Vector(69,10,205))
        elseif name=="track_000" then
            -- Exclude the child attachment origins below the belly.
            add(bone,Vector(-75,-80,-122),Vector(75,64,56))
        else
            add(bone,e:GetHitBoxBounds(i,0))
        end
    end
    if #list>0 then models[model]=list end
    return list
end

local abs=math.abs
local axes={Vector(1,0,0),Vector(0,1,0),Vector(0,0,1)}
-- Sweep an axis-aligned player hull against an oriented bone box. A collision
-- requires overlap on all separating axes at the same point in the step.
local function sweep(offset,step,hull,half,x,y,z,ground)
    local enter,leave,depth=0,1,-math.huge
    local face,near,side
    local sideDepth=-math.huge
    for i=1,15 do
        local n
        if i<=3 then n=axes[i]
        elseif i<=6 then n=i==4 and x or i==5 and y or z
        else
            n=axes[(i-1)%3+1]:Cross(i<=9 and x or i<=12 and y or z)
            if n:LengthSqr()>.00001 then n:Normalize() else n=nil end
        end
        if n then
            local projected=abs(n.x)*hull.x+abs(n.y)*hull.y+abs(n.z)*hull.z
                +abs(n:Dot(x))*half.x+abs(n:Dot(y))*half.y+abs(n:Dot(z))*half.z
            local pos,speed=offset:Dot(n),step:Dot(n)
            local gap=abs(pos)-projected
            if gap>depth then depth,near=gap,pos<0 and -n or n end
            if ground and gap>sideDepth and abs(n.z)<.25 then
                sideDepth,side=gap,pos<0 and -n or n
            end
            if abs(speed)<.00001 then
                if gap>0 then return end
            else
                local t=-pos/speed
                local span=projected/abs(speed)
                if t-span>enter then enter,face=t-span,speed>0 and -n or n end
                leave=math.min(leave,t+span)
                if enter>leave then return end
            end
        end
    end
    if face then return face,.025-(1-enter)*step:Dot(face) end
    -- A moving limb can overlap an already stationary player. Let them walk
    -- out and limit recovery so a fast turn never launches them across the map.
    -- A foot can settle over the player. The floor prevents escape downwards.
    if side and near.z<-.95 then near,depth=side,sideDepth end
    local inward=step:Dot(near)
    if inward<=0 and leave>0 then return near,math.min(5,.025-depth)-inward end
end

hook.Add("SetupMove","ufe_player_contact",function(p,mv)
    if next(actors) then p.UFEStepOrigin=mv:GetOrigin() end
end)
hook.Add("FinishMove","ufe_player_contact",function(p,mv)
    local origin=p.UFEStepOrigin
    p.UFEStepOrigin=nil
    if not origin or p:GetMoveType()~=MOVETYPE_WALK or not p:Alive() or not p:IsSolid()
        or p:InVehicle() or IsValid(p:GetNWEntity("ufe_drive")) then return end
    local dest=mv:GetOrigin()
    local step=dest-origin
    if step:LengthSqr()>512*512 then return end
    local lo,hi=p:OBBMins(),p:OBBMaxs()
    local start,hull=origin+(lo+hi)*.5,(hi-lo)*.5
    local margin=hull:Length()+step:Length()+6
    local velocity
    local ground=p:OnGround()
    for e in pairs(actors) do
        if IsValid(e) and not e:IsDormant() and e:IsSolid() and e:GetCollisionGroup()==COLLISION_GROUP_NPC_ACTOR
            and start:DistToSqr(e:GetPos())<(e:BoundingRadius()*5+margin)^2 then
            local scale=e:GetModelScale()
            local shift=SERVER and (e:GetUFEDisplacement()-(e.UFEPoseOffset or vector_origin)) or vector_origin
            for _,box in ipairs(boxes(e)) do
                local m=e:GetBoneMatrix(box.bone)
                if m then
                    local delta=start-(m*box.center+shift)
                    if delta:LengthSqr()<=(box.r*scale+margin)^2 then
                        local x,y,z=m:GetForward(),m:GetRight(),m:GetUp()
                        local size=Vector(x:Length(),y:Length(),z:Length())
                        x:Normalize() y:Normalize() z:Normalize()
                        local n,d=sweep(delta,step,hull,box.half*size,x,y,z,ground)
                        if n and d>0 then
                            velocity=velocity or mv:GetVelocity()
                            step=step+n*d
                            velocity=velocity-n*math.min(0,velocity:Dot(n))
                        end
                    end
                end
            end
        end
    end
    if not velocity then return end
    local ignore={p}
    for e in pairs(actors) do ignore[#ignore+1]=e end
    local tr=util.TraceHull({start=dest,endpos=origin+step,mins=lo,maxs=hi,
        filter=ignore,mask=MASK_PLAYERSOLID,collisiongroup=COLLISION_GROUP_PLAYER_MOVEMENT})
    if not tr.StartSolid then mv:SetOrigin(tr.HitPos) mv:SetVelocity(velocity) end
end)
end
