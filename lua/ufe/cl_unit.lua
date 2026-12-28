-- A short luminous pulse along the exact server trace. Never extend the
-- tracer through cover or reconnect it to an aircraft after it has moved.
local beam=Material("sprites/physbeam")
local glow=Material("sprites/light_glow02_add")
local colors={Color(255,181,66),Color(67,195,255),Color(255,71,179)}
local function age(fx)
    local now=CurTime()
    if IsValid(fx.gun) and fx.gun:GetNWBool("ufe_still") then
        fx.paused=fx.paused or now
    elseif fx.paused then
        fx.born,fx.paused=fx.born+now-fx.paused,nil
    end
    return (fx.paused or now)-fx.born
end
local shot={}
function shot:Init(data)
    self.gun=data:GetEntity()
    self.start=data:GetStart()
    self.tip=data:GetOrigin()
    local kind=data:GetFlags()
    self.color=colors[kind]
    self.width=data:GetScale()
    self.duration=kind==1 and .105 or .17
    self.born=CurTime()
    self:SetRenderBoundsWS(self.start,self.tip,Vector(72,72,72))
end
function shot:Think()
    return age(self)<self.duration
end
function shot:Render()
    local fade=math.Clamp(1-age(self)/self.duration,0,1)
    local c=self.color
    local tint=Color(c.r,c.g,c.b,fade*238)
    local core=Color(255,255,228,fade*255)
    local w=self.width*(.4+fade*.6)
    local tail=LerpVector((1-fade)^2,self.start,self.tip)
    render.SetMaterial(beam)
    render.DrawBeam(tail,self.tip,3.4*w,0,1,tint)
    render.DrawBeam(tail,self.tip,w,0,1,core)
    render.SetMaterial(glow)
    render.DrawSprite(self.start,14*w,14*w,tint)
    render.DrawSprite(self.start,7*w,7*w,core)
    render.DrawSprite(self.tip,10*w,10*w,tint)
    render.DrawSprite(self.tip,5*w,5*w,core)
end
effects.Register(shot,"ufe_support_shot")

-- The tank's gun has a local blast and a travelling shell. The server
-- chooses the actual impact, including objects moving into the flight path.
local flying={}
local function burst(pos,dir,size,impact,id)
    local light=DynamicLight(id)
    if light then
        light.pos=pos+dir*12
        light.r,light.g,light.b=255,168,76
        light.brightness=3
        light.size=210*size
        light.decay=1700*size
        light.dietime=CurTime()+.14
    end
    local parts=ParticleEmitter(pos)
    if not parts then return end
    for i=1,impact and 23 or 15 do
        local fire=i<=(impact and 9 or 5)
        local axis=dir*math.Rand(.28,1)+VectorRand()*(impact and .95 or .4)
        local p=parts:Add(fire and "effects/fire_cloud1" or "particle/particle_smokegrenade",pos+axis*(impact and 10 or 26)*size)
        if p then
            p:SetVelocity(axis*math.Rand(135,380)*size)
            p:SetAirResistance(impact and 76 or 54)
            p:SetGravity(Vector(0,0,fire and 12 or 49))
            p:SetDieTime(fire and math.Rand(.06,.13) or math.Rand(.42,1.02))
            p:SetStartAlpha(fire and 255 or impact and 203 or 142)
            p:SetEndAlpha(0)
            p:SetStartSize((fire and 17 or 16)*size)
            p:SetEndSize((fire and math.Rand(22,44) or math.Rand(44,68))*size)
            p:SetRoll(math.Rand(0,6.28))
            p:SetRollDelta(math.Rand(-1.4,1.4))
            if fire then p:SetColor(255,186,93)
            elseif impact then p:SetColor(78,71,66) else p:SetColor(168,161,148) end
        end
    end
    parts:Finish()
end

local shell={}
function shell:Init(data)
    self.gun=data:GetEntity()
    self.from,self.to=data:GetOrigin(),data:GetStart()
    self.pos=self.from
    self.born=CurTime()
    self.time=data:GetMagnitude()*.01
    self.size=data:GetScale()
    self.dir=(self.to-self.from):GetNormalized()
    self:SetRenderBoundsWS(self.from,self.to,Vector(90,90,90))
    flying[self.gun]=self
    burst(self.from,self.dir,self.size,false,self:EntIndex())
end
function shell:Think()
    local t=age(self)/self.time
    if flying[self.gun]~=self then return false end
    local nextPos=LerpVector(math.min(t,1),self.from,self.to)
    if t>=1 or not IsValid(self.gun) or util.TraceLine({start=self.pos,endpos=nextPos,filter=self.gun,mask=MASK_SHOT}).Hit then
        flying[self.gun]=nil
        return false
    end
    self.pos=nextPos
    return true
end
function shell:Render()
    local k=self.size
    render.SetMaterial(glow)
    local flash=math.max(0,1-age(self)*11)*k
    if flash>0 then
        render.DrawSprite(self.from+self.dir*17,165*flash,142*flash,Color(255,152,51))
        render.DrawSprite(self.from+self.dir*14,76*flash,72*flash,Color(255,247,195))
    end
    local travel=math.min(self.from:Distance(self.pos),18*k)
    for i=1,6 do
        render.DrawSprite(self.pos-self.dir*(travel*i/6),k*(24-2*i),k*(24-2*i),Color(255,142,38,200-i*30))
    end
    render.DrawSprite(self.pos,k*21,k*21,Color(255,230,108))
    render.DrawSprite(self.pos,k*10,k*10,Color(255,255,236))
end
effects.Register(shell,"ufe_cannon")

local hit={}
function hit:Init(data)
    flying[data:GetEntity()]=nil
    local pos,dir,k=data:GetOrigin(),data:GetNormal(),data:GetScale()
    burst(pos,dir,k*1.38,true,self:EntIndex())
    local sparks=EffectData()
    sparks:SetOrigin(pos+dir*2)
    sparks:SetNormal(dir)
    sparks:SetMagnitude(3*k)
    sparks:SetRadius(20*k)
    sparks:SetScale(1.6*k)
    util.Effect("Sparks",sparks)
end
function hit:Think() return false end
function hit:Render() end
effects.Register(hit,"ufe_cannon_hit")

-- Keep the smoke and hot fragments in world space after the hull is removed.
local wreck={}
function wreck:Init(data)
    local pos,size=data:GetOrigin(),data:GetScale()
    local air,water=data:GetFlags()==2,data:GetFlags()==3
    local up=Vector(0,0,1)
    local v=data:GetStart()
    local drift=v:GetNormalized()*math.min(v:Length()*.42,720)
    burst(pos,up,size*1.8,true,self:EntIndex())
    if water then
        local fx=EffectData()
        fx:SetOrigin(pos) fx:SetScale(8*size) fx:SetNormal(up)
        util.Effect("watersplash",fx)
    end
    local parts=ParticleEmitter(pos)
    if not parts then return end
    local ash="particle/particle_smokegrenade"
    for i=1,19 do
        local dir=VectorRand()
        if not air then dir.z=math.abs(dir.z) end
        local fire=i<=7
        local p=parts:Add(fire and "effects/fire_cloud1" or ash,pos+dir*(38*size))
        if p then
            p:SetVelocity(drift*.5+dir*(fire and 410 or 190)*size)
            p:SetGravity(up*math.Rand(42,122))
            p:SetAirResistance(fire and 65 or 28)
            p:SetDieTime(fire and math.Rand(.16,.38) or math.Rand(1.4,2.45))
            p:SetRoll(math.Rand(0,6.28)) p:SetRollDelta(math.Rand(-1,1))
            p:SetStartSize(39*size) p:SetEndSize((fire and 77 or 136)*size)
            p:SetStartAlpha(255) p:SetEndAlpha(0)
            if fire then p:SetColor(255,141,49)
            elseif water then p:SetColor(169,178,180) else p:SetColor(28,26,24) end
        end
    end
    -- Ground dust expands under the fireball. In open air only the fragments fall.
    if not air and not water then
        local floor=util.TraceLine({start=pos,endpos=pos-up*310,mask=MASK_SOLID_BRUSHONLY})
        if floor.Hit then
            for i=1,12 do
                local dir=Angle(0,i*30,0):Forward()
                local p=parts:Add(ash,floor.HitPos+up*8+dir*35*size)
                if p then
                    p:SetVelocity(dir*math.Rand(350,550)*size+up*21)
                    p:SetAirResistance(67) p:SetDieTime(math.Rand(.5,1))
                    p:SetStartSize(18*size) p:SetEndSize(78*size)
                    p:SetStartAlpha(186) p:SetEndAlpha(0)
                    p:SetRoll(math.Rand(0,6.28))
                    p:SetColor(132,118,98)
                end
            end
        end
    end
    for i=1,40 do
        local dir=VectorRand():GetNormalized()
        if not air then dir.z=math.abs(dir.z) end
        local hot=i%3~=0
        local p=parts:Add(hot and "effects/spark" or "effects/fleck_cement"..(1+i%2),pos+dir*23*size)
        if p then
            p:SetVelocity(drift+dir*math.Rand(325,930)*size)
            p:SetGravity(-up*720)
            p:SetAirResistance(16)
            p:SetCollide(true) p:SetBounce(.27)
            p:SetDieTime(math.Rand(.36,1.06))
            p:SetStartAlpha(255) p:SetEndAlpha(0)
            if hot then
                p:SetStartSize(math.Rand(1.8,4.1)*size) p:SetEndSize(.45)
                p:SetStartLength(32*size) p:SetEndLength(3)
                p:SetColor(255,164,69)
            else
                p:SetStartSize(math.Rand(3,9)*size) p:SetEndSize(2*size)
                p:SetRollDelta(math.Rand(-13,13)) p:SetColor(45,39,36)
            end
        end
    end
    parts:Finish()
end
function wreck:Think() return false end
function wreck:Render() end
effects.Register(wreck,"ufe_vehicle_blast")
