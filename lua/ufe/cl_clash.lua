return function(powers,muzzle,sprite,beam,light,getmat)
local duel={}
local warm,cool=Color(255,172,89),Color(81,182,255)

net.Receive("ufe_clash",function()
    local a,b=powers[net.ReadEntity()],powers[net.ReadEntity()]
    local i,j=net.ReadUInt(16),net.ReadUInt(16)
    if not a or not b or a.serial~=i or b.serial~=j then return end
    local c={a=a,b=b,fire=net.ReadFloat(),duration=net.ReadFloat(),edge=net.ReadFloat(),win=net.ReadInt(3)}
    for _,v in ipairs({a,b}) do
        v.clash=c
        v.duration=v.fire+c.duration+.1
        v.travel=.16
    end
end)

local function ready(v)
    local cycle=v.ent:GetCycle()
    return cycle>=.999 or cycle*v.length>=math.min(v.length,v.fire)
end

function duel.time(v,now,t)
    local c=v.clash
    local other=v==c.a and c.b or c.a
    if not IsValid(other.ent) or other.ent:GetUFEActionSerial()%65536~=other.serial then return v.duration+1 end
    -- Both beams share one clock, even if their hold flags arrive a frame apart.
    if v.still or other.still then
        c.still=c.still or now
        now=c.still
    elseif c.still then
        local elapsed=now-c.still
        c.fire,c.still=c.fire+elapsed,nil
        if c.start then c.start=c.start+elapsed end
    end
    if not c.start then
        if now<c.fire or not ready(c.a) or not ready(c.b) then return math.min(t,v.fire-.0001) end
        c.start=now
    end
    return v.fire+(now-c.start)*c.duration/math.max(.1,c.fire+c.duration-c.start)
end

local function collision(p,axis,t,s,push,key)
    local burst=1+.19*math.sin(t*37)+push*.72
    local w=s*burst
    local ang=axis:Angle()
    local side,up=ang:Right(),ang:Up()
    local k=(t*3.1)%1
    render.SetMaterial(getmat("shock"))
    local rim=Color(183,222,255,195*(1-k))
    local width=(80+180*k)*w
    render.DrawQuadEasy(p,axis,width,width,rim,t*81)
    render.DrawQuadEasy(p,-axis,width,width,rim,-t*81)
    for j=1,16 do
        local u=(t*(2.1+j%5*.39)+j*.618)%1
        local a=j*2.4+math.floor(t*3+j*.23)*1.8
        local d=side*math.cos(a)+up*math.sin(a)+axis*(.45*math.sin(j*9))
        local hit=p+d*((21+94*u)*w)
        beam("ray",hit,hit-d*(w*math.sin(u*math.pi)*31),w*3.2,j%2==0 and warm or cool)
    end
    sprite("glow",p,205*w,192*w,Color(113,191,255,175))
    sprite("stars",p,w*134,w*134,color_white)
    sprite("glow",p,w*66,w*66,color_white)
    light(p,Color(180,217,255),w*273,key,2.4)
end

function duel.endpoint(v,origin,seconds)
    local c=v.clash
    if c.frame~=FrameNumber() then
        c.frame=FrameNumber()
        local t=seconds-v.fire
        local dt=math.max(0,t-v.travel)
        local endPhase=math.Clamp(1-(c.duration-t)/.45,0,1)
        local push=endPhase^2*(3-2*endPhase)
        local struggle=.074*math.sin(6*dt)+.038*math.sin(11.7*dt)+.017*math.sin(17*dt)
        local x=.5+math.Clamp(dt*3,0,1)*(struggle+math.Clamp(c.edge*1.1,-.23,.23))
        if c.win~=0 then x=Lerp(push,x,.5+c.win*.497) end
        local a,b=muzzle(c.a),muzzle(c.b)
        c.tip=LerpVector(x,a,b)
        if dt>0 then
            local scale=math.min(c.a.ent:GetModelScale(),c.b.ent:GetModelScale())
            collision(c.tip,(b-a):GetNormalized(),dt,scale,push,66000+c.a.ent:EntIndex())
        end
    end
    v.goal,v.contact=c.tip,c.tip
    v.axis=(c.tip-origin):GetNormalized()
    return c.tip
end

return duel
end
