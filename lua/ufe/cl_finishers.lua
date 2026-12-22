-- FE3 Spark Legend and FER Ultra Key have separate, non-beam releases.
return function(getmat,beam,sprite,light,joint,showModel)
local path=include("ufe/key_motion.lua")
local up=Vector(0,0,1)
local mint=Color(100,248,198)
local gold=Color(255,171,65)
local function sat(x) return math.Clamp(x,0,1) end
local function sheet(name,count,t)
    local m=getmat(name)
    m:SetInt("$frame",math.Clamp(math.floor(count*t),0,count-1))
    render.SetMaterial(m)
end
local function field(name,count,p,t,w,alpha)
    sheet(name,count,t)
    render.DrawSprite(p,w,w,Color(255,255,255,255*alpha))
end

local function legend(v,f,origin,s,id)
    local e=v.ent
    local front=e:GetForward()
    local chest=joint(e,10,origin)+front*(27*s)
    local a=sat((f-36)/19)*sat((95-f)/27)
    if a>0 then sprite("glow",chest,236*s,236*s,Color(148,255,217,138*a)) end
    if f<118 then return end
    if not v.aim then
        local t=sat((f-118)/225)
        local alpha=sat(t*4)*sat((366-f)/14)
        local center=chest+up*(16*s)+front*(9*s)
        if f>=169 then
            sheet("legend_gather",56,(f-169)/169)
            render.DrawQuadEasy(center,front,393*s,393*s,Color(255,255,255,246*alpha),0)
        end
        for _,b in ipairs({18,22}) do
            local hand=joint(e,b,center,Vector(0,-14,0))
            local w=(35+t*65)*s
            sprite("glow",hand,w,w,Color(110,255,206,212*alpha))
            sprite("stars",hand,w*.64,w*.64,Color(221,255,255,186*alpha))
        end
        local r=(315-250*t)*s
        for i=1,18 do
            local q=(f*.009+i*.237)%1
            local theta=i*2.4+f*.028+q
            local dir=e:GetRight()*math.sin(theta)+up*math.cos(theta)
            local p=center+dir*(r*(1-q))+front*((i%5-2)*6*s)
            local w=(4+i%5)*s
            sprite("glow",p,w,w,Color(119,255,203,243*math.sin(q*math.pi)*alpha))
        end
        light(center,mint,(96+174*t)*s,id,1.4*alpha)
        if f>338 then field("legend_release",24,center,sat((f-338)/28)*.48,236*s,sat((f-338)/16)*.72) end
        return
    end
    local t=sat((f/(60*v.rate)-v.fire)/v.travel)
    local fade=sat((419-f)/38)
    local p=LerpVector(t,v.ignite,v.aim)
    if fade>0 then
        local radius=(97+75*t)*s
        field("legend_release",24,v.ignite,.48+.52*t,(226+142*t)*s,.58*fade)
        if t<1 then
            local axis=(v.aim-v.ignite):GetNormalized()
            render.SetMaterial(getmat("shock"))
            render.DrawQuadEasy(p,axis,2.15*radius,2.15*radius,Color(130,255,206,218),0)
            field("legend_release",24,p,t,2.46*radius,.85)
            sprite("glow",p,3*radius,3*radius,Color(125,255,206,160))
        end
        light(p,mint,(345+100*t)*s,id,1.95*fade)
    end
end

local function keyPose(e,f,origin,s)
    local i,j=1,#path
    while j-i>1 do
        local mid=math.floor((i+j)*.5)
        if f<path[mid][1] then j=mid else i=mid end
    end
    local a,b=path[i],path[j]
    local t=sat((f-a[1])/(b[1]-a[1]))
    local angles=LerpAngle(t,Angle(a[2],a[3],a[4]),Angle(b[2],b[3],b[4]))
    local delta=LerpVector(t,Vector(a[5],a[6],a[7]),Vector(b[5],b[6],b[7]))
    local facing=e:LocalToWorldAngles(angles)
    local l=joint(e,18,origin,Vector(0,-11,0))
    local r=joint(e,22,origin,Vector(0,-11,0))
    local grip=LerpVector(.5*sat((f-63)/16),r,l)
    if f>352 and l:DistToSqr(r)>(12*s)^2 then
        local dir=LerpVector(.68*sat((f-352)/15),facing:Forward(),(l-r):GetNormalized())
        local aligned=dir:Angle()
        aligned.r=facing.r
        facing=aligned
    end
    delta:Rotate(e:GetAngles())
    local pos=grip+(delta+facing:Forward()*Lerp(t,a[8],b[8]))*s
    return pos,facing
end

local function ultraKey(v,f,origin,s,id)
    local e=v.ent
    local pos,ang=keyPose(e,f,origin,s)
    local fade=sat((606-f)/32)
    if fade>0 then showModel(v.model,pos,ang,1.35*s,fade) end
    local tip=pos+ang:Forward()*(45.312*1.35*s)
    if not v.aim then
        if f>58 and f<274 then
            local t=sat((f-95)/160)
            local p=pos-ang:Forward()*(72*s)
            local a=sat((f-58)/38)*sat((274-f)/21)
            field("key_aura",32,p,t,182*s,.85*a)
            sprite("stars",p,106*s,106*s,Color(215,255,242,206*a))
            light(p,mint,203*s,id,1.3*a)
        elseif f>443 then
            local t=sat((f-443)/28)
            local w=(11+78*t*t)*s
            sprite("stars",tip,w,w,Color(255,250,213,248*t))
            field("key_flare",16,tip,t*.55,w*1.55,t)
            light(tip,gold,w*2.2,id,1.4*t)
        end
        return
    end
    if not v.tip then v.tip=tip end
    local t=sat((f/(60*v.rate)-v.fire)/v.travel)
    if t<1 then
        local p=LerpVector(t,v.tip,v.aim)
        local w=(50+41*t)*s
        field("key_flare",16,p,.55+t*.45,w,1)
        sprite("glow",p,1.68*w,1.68*w,Color(255,191,81,230))
        sprite("stars",p,1.1*w,1.1*w,Color(255,255,255))
        local tail=LerpVector(math.max(0,t-.14),v.tip,v.aim)
        beam("ray",tail,p,w*.36,Color(255,216,107,166))
        light(p,gold,202*s,id,2.1)
    end
end

local function cast(v,origin,seconds,id)
    local f=seconds*60*v.rate
    local s=v.ent:GetModelScale()
    if v.fx=="legend" then legend(v,f,origin,s,id)
    else ultraKey(v,f,origin,s,id) end
end

local function impact(v,t)
    local p,s=v.origin,v.scale
    local sky=v.code==21
    local color=sky and mint or gold
    local a=sat((1-t)*3)
    local d=(sky and 402 or 584)*s
    if sky then
        field("legend_after",24,p,t,d,.84*a)
        sprite("glow",p,d,d,Color(138,255,207,215*a))
        for i=1,28 do
            local theta=i*2.4
            local axis=Vector(math.sin(theta),math.cos(theta),.23+(i%11)*.14)
            local q=(.21+.79*t)*(39+(i%7)*17)*s
            local w=(14-9*t)*s
            sprite("stars",p+axis*q,w,w,Color(210,255,243,218*a))
        end
    else
        field("key_blast",48,p,t,d,.97*a)
        sprite("glow",p,d*.73,d*.73,Color(255,141,37,184*a))
    end
    if t<.65 then
        render.SetMaterial(getmat("shock"))
        local w=d*(.32+1.38*t)
        render.DrawQuadEasy(p,up,w,w,Color(color.r,color.g,color.b,217*(1-t/.65)),0)
    end
    light(p,color,d*.91,59000+(IsValid(v.ent) and v.ent:EntIndex()%4096 or 0),2.33*a)
end
return cast,impact
end
