-- Shared by the client leg solver and the server's physical foot contacts.
-- A wide ankle hull can touch a kerb while the entire toe is out over a void.
local zero=Vector(0,0,0)
return function(e,pos,toe,base,s)
    local p=Vector(pos.x,pos.y,base.z)
    local tip=Vector(toe.x,toe.y,0)
    local above,below=Vector(0,0,24*s),Vector(0,0,25*s)
    local q={filter=e,mask=MASK_SOLID_BRUSHONLY}
    local function ground(at)
        q.start,q.endpos=at+above,at-below
        local t=util.TraceLine(q)
        return t.Hit and not t.StartSolid and not t.HitSky and t.HitNormal.z>=.65
    end
    local ankle,front=ground(p),ground(p+tip)
    if ankle and front then return zero end
    local inward=base-(front and p or p+tip)
    local len=inward:Length()
    if len<s or len>84*s then return zero end
    local dir=inward*(1/len)
    local function safe(d)
        local at=p+dir*d
        return ground(at) and ground(at+tip)
    end
    local low,high=0,len+6*s
    if not safe(high) then return zero end
    for i=1,4 do
        local mid=(low+high)*.5
        if safe(mid) then high=mid else low=mid end
    end
    return dir*(high+2*s)
end
