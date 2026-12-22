-- Speed-dependent, world-space wakes. Samples follow the rendered bones through turns.
return function(mat,beam,sprite,light,joint)
local source=include("ufe/flight.lua")
local up=Vector(0,0,1)
local function anchors(e,id,p,s)
    if id=="nx_one" then
        -- The last wing bones pivot at the joint, 168 units in from the tips.
        return joint(e,"part_039",p,Vector(168.47,.45,.07)),joint(e,"part_044",p,Vector(168.47,.45,-.07))
    elseif id=="fe3_bem" then
        return joint(e,18,p,Vector(.5,-46,12)),joint(e,22,p,Vector(.5,-46,-12))
    elseif id=="fer_ncd" then
        return joint(e,"extra_039",p,Vector(1,-134,-1.4)),joint(e,82,p,Vector(1,-134,1.4))
    elseif id=="fe3_gb" then
        -- The two original exhaust cones point along opposite local Z axes.
        return joint(e,"extra_004",p,Vector(0,0,53)),joint(e,"extra_009",p,Vector(0,0,-53))
    end
    local back=e:GetForward()*(13*s)
    return joint(e,8,p)-back,joint(e,5,p)-back
end

local function ribbon(track,i,at,now,width,life,color,alpha)
    render.SetMaterial(mat("beam_field"))
    render.StartBeam(#track+1)
    for _,sample in ipairs(track) do
        local t=math.min(1,(now-sample.t)/life)
        local w=width*(.58+1.8*t)
        render.AddBeam(sample[i],w,t,Color(color.r,color.g,color.b,alpha*(1-t)^2))
    end
    render.AddBeam(at,width*.5,0,Color(color.r,color.g,color.b,alpha*.72))
    render.EndBeam()
end

-- Follow the shoulders through a bank. Paired vortices roll outwards and
-- disperse in world space, independent of the next turn of the fighter.
local function slipstream(v,now,at,i,life,power,s,detail)
    local side=i==1 and -1 or 1
    local trail=v.points
    local opacity=power^1.45
    local haze=Color(177,215,239)
    local line=Color(222,240,249)
    local width=(10+42*power)*s
    render.SetMaterial(mat("beam_field"))
    for j=1,detail and 3 or 1 do
        render.StartBeam(#trail+1)
        for _,q in ipairs(trail) do
            local t=(now-q.t)/life
            local swirl=4.9*t+.34*math.sin(q.phase+i)+j*2.1
            local spread=t*(34+82*power)*s
            local pos=q[i+2]+q.right*(side*spread*(.68+.43*math.cos(swirl)))+q.up*(.68*spread*math.sin(swirl)+side*9*s*math.sin(t*math.pi))
            local color=j==1 and haze or line
            color.a=opacity*(j==1 and 78 or 161)*(1-t)^1.5
            render.AddBeam(pos,width*(j==1 and 1.15+2.1*t or .064+.29*t),t,color)
        end
        render.AddBeam(at,width*(j==1 and .65 or .055),0,Color(216,237,251,76*opacity))
        render.EndBeam()
    end
    if not detail then return end
    -- Short, swept streamlines bend past the forearms. Their phase advances
    -- with distance travelled, so they slow and fade during the landing flare.
    local along=v.velocity:GetNormalized()
    local right=v.right*side
    for j=1,5 do
        local phase=v.phase*(.88+.16*j)+i*2.06+j*1.34
        local lift=v.up*((j-3)*13+8*math.sin(phase))
        local reach=58+146*power+45*math.sin(phase*.6)
        local base=at+(lift+right*(3+j*2))*s
        local alpha=(94+61*math.cos(phase))*opacity
        render.StartBeam(7)
        for k=0,6 do
            local t=k/6
            local bend=(21+24*power)*math.sin(t*math.pi*.69)
            local pos=base+(right*(bend-21)+along*(reach*(.38-t)+20*math.cos(phase)))*s
            render.AddBeam(pos,(2.5+5*t)*s,t,Color(225,244,255,alpha*math.sin(t*math.pi)))
        end
        render.EndBeam()
    end
    for k=1,#trail,2 do
        local q=trail[k]
        local t=(now-q.t)/life
        local wave=math.sin(i+q.phase*1.38)
        local pos=q[i+2]+(q.right*(side*(14+83*t))+q.up*(wave*(16+42*t)))*s
        local w=s*(33+59*power+167*t)*(1+.23*wave)
        sprite("kemuri",pos,w,w*.84,Color(218,232,243,opacity*(116+51*wave)*(1-t)^1.3))
    end
end

-- At high speeds a short cone of condensation forms just aft of the shoulders.
local function pressure(v,left,right,power,s)
    local fast=math.Clamp((v.speed-360)/455,0,1)
    if fast<=0 then return end
    local dir=v.velocity:GetNormalized()
    local mid=(left+right)*.5
    for i=1,19 do
        local angle=i*2*math.pi/19
        local edge=v.right*math.cos(angle)+v.up*math.sin(angle)
        local pulse=math.sin(v.phase*1.37+i*2.06)
        local r=34+6*pulse
        local w=s*(36+12*pulse)
        local p=mid+(edge*r-dir*(14+7*pulse))*s
        local opacity=power*fast*(.75+.25*math.cos(v.phase+i))
        sprite("beam_mist_1",p,w,w,Color(219,234,247,121*opacity))
        sprite("kemuri",p+(edge*19-dir*(48-12*pulse))*s,w*1.8,w*1.8,Color(226,235,241,109*opacity))
    end
end

local function draw(e,now,tint)
    local id=e:GetUFEMotion()
    local travel=id==905 or id==906
    if (id~=901 and id~=904 and not travel) or e:Health()<=0 then e.UFEWake=nil return end
    local p,s,key=e:GetPos(),e:GetModelScale(),e.UFEId
    local profile=source[key]
    if not (profile or travel or key:sub(1,3)=="nx_") or EyePos():DistToSqr(p)>(4600*math.max(1,s))^2 then e.UFEWake=nil return end
    local kind=profile and not travel and profile[3] or "glide"
    local serial=e:GetUFEActionSerial()
    local v=e.UFEWake
    local dt=v and now-v.t or 0
    local scale=math.min(s,2.2)
    if not v or serial~=v.serial or s~=v.s or dt>.17 or v.pos:DistToSqr(p)>math.max(172*s,3400*scale*dt)^2 then
        e.UFEWake={serial=serial,t=now,pos=p,s=s,velocity=Vector(0,0,0),speed=0,phase=e:EntIndex(),points={}}
        return
    end
    if dt>0 then
        local delta=p-v.pos
        v.velocity=v.velocity+(delta*(1/dt)-v.velocity)*(1-math.exp(-dt*14))
        v.speed=v.velocity:Length()/scale
        v.phase=v.phase+delta:Length()*.0085/s
        v.t,v.pos=now,p
    end
    local cycle=e:GetCycle()
    local fade=math.Clamp(math.min(cycle,1-cycle)*14,0,1)
    local phase=id==905 and cycle or 1-cycle
    if travel then
        local glow=math.Clamp((phase-.71)/.23,0,1)
        if glow>0 then
            local at=joint(e,0,p)
            local w=(110+235*glow)*s
            sprite("glow",at,w*1.5,w*1.5,Color(tint.r,tint.g,tint.b,220*glow))
            sprite("stars",at,w,w,Color(225,242,255,235*glow))
        end
    end
    local strength=math.Clamp((v.speed-19)/(v.speed+220),0,1)
    local power=math.min(1,strength*1.18)*fade
    local glide=kind=="glide" and (joint(e,14,p)-joint(e,0,p)):Dot(e:GetForward())/s
    local mist=kind=="shot" or travel and phase<.32 or not travel and glide and glide<38
    if mist~=v.mist then v.points={} v.mist=mist end
    local trail=v.points
    local jet=key=="fe3_gb"
    local wing=kind=="hover" and not jet or key=="nx_one"
    local life=(wing or mist) and .14+.21*strength or .22+(travel and .26 or .65)*strength
    while trail[1] and now-trail[1].t>=life do table.remove(trail,1) end
    if power<.018 then return end
    local a,b=anchors(e,key,p,s)
    local left,right
    if glide and not mist and not wing then
        v.right=e:GetRight()
        v.up=v.right:Cross(v.velocity:GetNormalized())
        left=joint(e,16,p)-v.right*(11*s)
        right=joint(e,20,p)+v.right*(11*s)
    end
    local last=trail[#trail]
    if not last or now-last.t>=.036 then
        trail[#trail+1]={a,b,left,right,t=now,right=v.right,up=v.up,phase=v.phase}
    end
    local vapor=Color(217,234,247)
    local color=jet and Color(46,185,255) or Color(160+.31*tint.r,175+.29*tint.g,184+.27*tint.b)
    local width=(jet and 54 or kind=="shot" and 17 or 14+38*strength)*s
    local detail=EyePos():DistToSqr(p)<(1600*s)^2
    for i,at in ipairs({a,b}) do
        if wing or mist then
            -- Fast wingbeats must not connect opposing strokes with a zigzag.
            local behind=wing and e:GetForward()*(106*s) or up*(29*s)
            if wing then
                beam("beam_tail",at,at-behind,24*s,Color(224,237,252,143*power))
                if detail then
                    render.SetMaterial(mat("beam_field"))
                    render.StartBeam(5)
                    for k=0,4 do
                        local t=k*.25
                        local w=(5+16*t)*s
                        local pos=at-behind*(1+power)*t+up*(s*t*16*math.sin(v.phase+i+t))
                        render.AddBeam(pos,w,t,Color(224,237,252,163*power*(1-t)^1.5))
                    end
                    render.EndBeam()
                end
            end
            local lastTip
            for _,q in ipairs(trail) do
                local t=(now-q.t)/life
                local w=((wing and 78 or 50)+68*t)*s
                local tip=q[i]-behind*t
                if wing and detail and lastTip and tip:DistToSqr(lastTip)>(.52*w)^2 then
                    sprite("kemuri",(tip+lastTip)*.5,w*1.45,w,Color(211,226,240,82*power*(1-t)))
                end
                sprite("beam_mist_1",tip,w,w*.76,Color(202,221,242,(wing and 102 or 78)*power*(1-t)))
                lastTip=tip
            end
        elseif #trail>1 then
            ribbon(trail,i,at,now,width,life,color,74*power)
            ribbon(trail,i,at,now,width*.14,life*.71,vapor,137*power)
        end
        if jet then
            local nozzle=joint(e,i==1 and "extra_004" or "extra_009",at)
            beam("beam_tail",nozzle,nozzle+(at-nozzle)*(2.1+.16*math.sin(now*56)),42*s,Color(78,212,255,217*power))
            sprite("glow",nozzle,83*s,83*s,Color(97,215,255,202*power))
        elseif left and #trail>1 then
            slipstream(v,now,i==1 and left or right,i,life,power,s,detail)
        end
    end
    if left and detail and #trail>1 then pressure(v,left,right,power,s) end
    if jet then light((a+b)*.5,color,117*s,66000+e:EntIndex(),.77*power) end
end

local function wash(v,t)
    local s,n=v.size,v.axis
    local side=n:Angle():Right()
    local front=n:Cross(side)
    local reach=(v.code==4 and 203 or 172)*s
    local radius=(.13+.87*(1-(1-t)^2))*reach
    local at=v.origin+n*(math.Clamp(2*s,.7,12)+s*9*t)
    local fade=(1-t)^2
    render.SetMaterial(mat("shock"))
    render.DrawQuadEasy(at,n,radius*2,radius*2,Color(202,224,241,145*fade),v.jitter*48)
    for i=1,12 do
        local angle=v.jitter+i*math.pi/6
        local p=at+(side*math.cos(angle)+front*math.sin(angle))*radius*(.8+.036*(i%5))
        local w=(.31+.51*t)*reach
        local c=v.tint
        sprite("dust_"..i%2,p+n*(i%3+1)*9*t*s,w,w*.74,Color(c.r,c.g,c.b,233*fade*v.dust))
    end
end
return draw,wash
end
