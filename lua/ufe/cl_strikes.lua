-- Short ribbons are drawn through the last few real tip positions.
-- The draw calls follow the visible pose even when the client interpolates a hit.
return function(mat,beam,sprite,light,joint,showModel,wheel)
local up=Vector(0,0,1)
local function trace(v,index,point,t,s,width,col)
    v.ribbon=v.ribbon or {}
    local p=v.ribbon[index] or {}
    v.ribbon[index]=p
    while #p>0 and (t-p[1][1]>.135 or #p>=12) do table.remove(p,1) end
    local last=p[#p]
    if last and last[2]:DistToSqr(point)>(205*s)^2 then
        p={} v.ribbon[index]=p last=nil
    end
    if not last or last[1]<t-.004 then p[#p+1]={t,point} end
    if #p<2 then return end
    render.SetMaterial(mat("beam_tail"))
    render.StartBeam(#p)
    for j,item in ipairs(p) do
        local f=math.Clamp(1-(t-item[1])/.135,0,1)
        render.AddBeam(item[2],width*s*f,j/#p,Color(col.r,col.g,col.b,col.a*f))
    end
    render.EndBeam()
end

return function(v,seconds,origin,dest,col,key)
    local e,fx=v.ent,v.fx
    local s=e:GetModelScale()
    local t=seconds*v.rate
    local f=t*60
    local age=(seconds-v.fire)*v.rate
    local lead,contact=age,1
    if v.contacts then
        for i,offset in ipairs(v.contacts) do
            local dt=age-offset*v.rate
            if math.abs(dt)<math.abs(lead) then lead,contact=dt,i end
        end
    end
    local flash=math.Clamp(1-math.abs(lead)*3.7,0,1)
    local dir,right=e:GetForward(),e:GetRight()
    local core=joint(e,0,origin)
    local hand=joint(e,22,origin)
    local tip=origin
    local function mark(id,pt,width,energy)
        local tint=Color(col.r,col.g,col.b,energy*195)
        trace(v,id,pt,t,s,width,tint)
        local size=(16+30*flash)*s
        sprite("glow",pt,size,size,tint)
    end
    local function sparks(a,b,w)
        if a:DistToSqr(b)>(420*s)^2 then return end
        beam("bolt_"..(math.floor(t*28)%8),a,b,w*s,Color(235,243,255,194))
    end
    if fx=="chop" then return end
    if fx=="blade" or fx=="sabre" then
        local ace=fx=="blade"
        local fade=ace and math.Clamp((f-158)/10,0,1)*math.Clamp((339-f)/15,0,1) or 1
        if fade<=0 then return end
        if ace then
            local axis=joint(e,22,hand+dir*12*s,Vector(0,-18,0))-hand
            if axis:IsZero() then return end
            axis:Normalize()
            local face=axis:Angle()
            face.r=25
            showModel(v.model,hand+axis*6*s,face,1.25*s,fade)
            tip=hand+axis*102*s
        elseif v.def.g=="dx" then
            -- The move already provides the animated tip. Only Agul's sword
            -- and the pincer have their own grip, the trident uses the wrist.
            if e.UFEId=="dx_agul_v2" then hand=joint(e,148,hand)
            elseif e.UFEId=="dx_akbuki" then hand=joint(e,113,hand) end
            fade=math.Clamp((lead+.97)*6,0,1)*math.Clamp((.85-lead)*6,0,1)
            if fade<=0 or tip:DistToSqr(hand)>(165*s)^2 then return end
        else
            tip=joint(e,"extra_052",hand+dir*95*s,Vector(0,-122,0))
        end
        beam("beam_field",hand,tip,10*s,Color(col.r,col.g,col.b,fade*135))
        mark(1,tip,29,fade)
    elseif fx=="nunchaku" then
        if f<20 or f>408 then return end
        local bone=v.def.g=="fe0" and "extra_040" or "extra_029"
        tip=joint(e,bone,hand,Vector(0,-36,0))
        mark(1,tip,17,.66+flash*.32)
    elseif fx=="kick" or fx=="spin" then
        local heat=flash
        if fx=="kick" then
            -- The muzzle already follows this fighter's boot, toe or effect attachment.
            local wind=math.min(90,v.fire*v.rate*60*.65)
            local frame=age*60
            heat=math.Clamp((frame+wind)/math.max(1,wind*.49),0,1)*math.Clamp((23-frame)/20,0,1)
        else
            tip=joint(e,5,origin)
            local other=joint(e,8,tip)
            if (other-tip):Dot(dir)>0 then tip=other end
        end
        if heat<=0 then return end
        mark(1,tip,52,heat)
        sprite("blaze_"..math.floor(t*28)%12,tip,79*s,85*s,Color(255,227,128,212*heat))
        beam("beam_field",tip,joint(e,4,core),29*s,Color(255,115,35,180*heat))
    elseif fx=="tail" or fx=="whip" or fx=="hook" or fx=="piercer" or fx=="coil" then
        local q=tonumber(v.emitter)
        tip=joint(e,q,core)
        if e.UFEId=="fer_rgomo" then
            local tail=e.UFEParts and e.UFEParts[1]
            if not IsValid(tail) then return end
            tip=joint(tail,69,tip)
            if tip.z<e:GetPos().z then return end
        end
        if fx=="coil" then
            if age<-.5 or age>4.6 and flash==0 then return end
            local at=IsValid(v.target) and joint(v.target,10,dest) or dest
            local last=joint(e,28,core)
            for i=66,69 do
                local here=joint(e,i,tip)
                sparks(last,here,43)
                last=here
            end
            for i=1,4 do
                local a=i*2.399+math.floor(t*15)*.45
                local p=at+(dir*math.cos(a)*52+right*math.sin(a)*56+up*(i*44-111))*s
                sparks(tip,p,45)
            end
            tip=at
        elseif fx=="whip" then
            mark(2,joint(e,147,origin),18,.55+flash*.45)
        elseif fx=="hook" then
            -- The chain feeds out of the ball on track 18. Track 71 is the tail.
            local frame=e:GetCycle()*395
            if frame<74 or frame>=324 then return end
            local ball=joint(e,"extra_028",joint(e,q,core,Vector(0,-16.065,0)))
            local target=v.target
            local caught=IsValid(target) and target.GetUFEMotion and target:GetUFEMotion()==913
            if caught and frame<311 then
                v.hooked=joint(target,0,dest)
                v.lastPull=frame
            elseif not v.hooked and frame<92 then
                local axis=dest-ball
                local stop=ball+axis:GetNormalized()*math.min(axis:Length(),315*s)
                v.castTo=util.TraceLine({start=ball,endpos=stop,filter={e,target},mask=MASK_SOLID}).HitPos
            end
            local point=v.hooked or v.castTo
            local reach=math.Clamp(math.min((frame-74)/9,1-(frame-(v.lastPull or 92))/13),0,1)
            if not point or reach==0 then return end
            local axis=point-ball
            local length=math.max(0,math.min(axis:Length(),486*s)*reach-19*s)
            if length<12*s then return end
            tip=ball+axis:GetNormalized()*length
            render.SetMaterial(mat("beam_chain"))
            render.DrawBeam(ball,tip,12*s,0,length/(24*s),Color(193,203,209))
            showModel(v.model,tip,axis:Angle(),1.35*s,1)
        elseif fx=="piercer" and flash>.1 then
            sprite("spark_any",tip,66*s,66*s,col)
        end
        mark(1,tip,fx=="coil" and 25 or 21,.48+flash*.52)
    elseif fx=="feed" then
        -- The animated tentacles are part of the boss's model.
        return
    elseif fx=="lift" then
        if f<238 or f>479 then return end
        local up=Vector(0,0,1)
        if IsValid(v.target) then dest=joint(v.target,10,v.target:WorldSpaceCenter()) end
        local hands=(joint(e,18,origin)+hand)*.5
        local glow=math.Clamp((f-238)/38,0,1)*math.Clamp((402-f)/33,0,1)
        if glow>0 then
            sprite("glow",hands,96*s,96*s,Color(112,213,255,184*glow))
            for i=0,2 do
                local u=math.Clamp((f-272-i*6)/29,0,1)
                local pos=LerpVector(u,hands,dest)+up*((i-1)*36*s*u)
                local normal=LerpVector(u,dir,up):GetNormalized()
                local w=(38+116*u)*s
                render.SetMaterial(mat("shock"))
                render.DrawQuadEasy(pos,normal,w,w,Color(135,226,255,182*glow),t*225)
            end
        end
        if f>=417 then
            local palm=joint(e,22,hand,Vector(0,-19,0))
            if f>=446 and not v.discStart then v.discStart=palm v.discEnd=dest end
            local u=math.Clamp((f-446)/18,0,1)
            tip=LerpVector(u,v.discStart or palm,v.discEnd or dest)
            local w=68*s*math.Clamp((f-417)/13,0,1)*math.Clamp((472-f)/8,0,1)
            wheel(tip,(v.discEnd or dest)-(v.discStart or palm),w,f*11.5,Color(110,216,255),"wheel_lift")
            flash=math.Clamp(1-math.abs(f-464)/11,0,1)
        else return end
    elseif fx=="illusion" then
        if age< -1.3 or age>.21 then return end
        for i=-1,1,2 do
            local offset=right*i*math.sin(math.Clamp(-age/1.3,0,1)*math.pi)*170*s
            showModel(v.model,e:GetPos()+offset,e:GetAngles(),1.23*s,.62)
        end
        tip=core
    elseif fx=="blink" or fx=="bolt" then
        if age<-.79 or age>.26 then return end
        local amount=math.Clamp((age+.79)*6,0,1)*math.Clamp((.26-age)*5,0,1)
        for i=-2,2 do
            local p=core+right*(i*17*s)
            beam("beam_field",p-up*98*s,p+up*116*s,23*s,Color(col.r,col.g,col.b,154*amount))
            if fx=="bolt" then sparks(p,core+Vector(0,0,i*62*s),43) end
        end
        mark(1,core,109,amount)
    elseif fx=="ram" then
        if age< -1 or age>.28 then return end
        tip=joint(e,14,origin)+dir*24*s
        for i=-1,1,2 do mark(i,tip+right*i*17*s,29,.7) end
    elseif fx=="rush" and v.def.g=="dx" then
        if flash==0 then return end
        -- Follow the emitting joint even when it is a horn, tail or claw.
        if e.UFEId=="dx_rrk" then mark(2,joint(e,18,origin),25,flash)
        elseif e.UFEId=="dx_ncd" then mark(2,joint(e,133,origin),25,flash) end
        local limbs=v.def.strikeBones and v.def.strikeBones[v.num]
        if limbs then tip=joint(e,limbs[contact],origin) end
        mark(limbs and limbs[contact] or 1,tip,32,flash)
    else
        if flash==0 then return end
        local left=joint(e,18,origin)
        if fx=="uppercut" then
            tip=left
            sprite("blaze_"..math.floor(t*34)%12,tip,125*s,156*s,color_white)
        else
            mark(2,left,25,flash)
            tip=hand
        end
        mark(1,tip,32,flash)
    end
    if flash>.08 then
        local size=(25+flash*55)*s
        sprite("stars",tip,size,size,Color(255,249,221,190*flash))
        light(tip,col,122*s,key,1.1*flash)
    end
end
end
