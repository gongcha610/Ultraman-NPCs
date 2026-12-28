-- Shared original meshes, with separate paths for thrown and falling objects.
return function(mat,beam,sprite,light,joint,showModel)
local fx={}
local up=Vector(0,0,1)
local rocks={rubble=.23,rock=.9,fragments=.23,boulder=.225,magma=.9,meteor=.155,levitate=3.1,debris=1.13}
local function height(v,p,h)
    local tr=util.TraceLine({start=p,endpos=p+up*h,filter={v.ent,v.target},mask=MASK_SOLID})
    return math.max(0,(tr.HitPos.z-p.z)*.91)
end

local function drawRock(v,at,t,s,fade)
    local k=v.fx
    local a=Angle(t*209,t*136,t*59)
    if k=="boulder" then at=at-a:Up()*62*s+a:Forward()*15*s end
    if k=="rock" and v.def.g=="ps04" then at=at-a:Up()*32.4*s end
    showModel(v.model,at,a,rocks[k]*s,fade)
end

local function capture(v,p,f,s,key)
    local first=v.def.g=="fer" and 12 or 24
    local a=math.Clamp((f-first)/22,0,1)
    if a<=0 then return end
    local r=(19+23*a+21*math.Clamp((f-v.fire*v.rate*60+18)/18,0,1))*s
    local tint=Color(255,198,69,213*a)
    local last
    for i=0,28 do
        local angle=i*math.pi/14+f*.11
        local point=p+Vector(math.cos(angle),math.sin(angle),math.sin(angle*2+f*.14)*.13)*r
        if last then
            beam("beam_field",last,point,8*s,tint)
            beam("beam_core",last,point,2.4*s,Color(255,250,213,233*a))
        end
        if i%7==0 and i<28 then sprite("glow",point,28*s,28*s,tint) end
        last=point
    end
    light(p,tint,126*s,key,.84*a)
end

local function gather(v,right,f,s,col,key)
    local strong=v.fx=="garnate"
    local a=math.Clamp((f-(strong and 45 or 40))/15,0,1)
    if a<=0 then return end
    local function orb(p,size)
        local w=size*s*(1+.05*math.sin(f*.52))
        sprite("glow",p,w*1.8,w*1.8,col)
        if strong then sprite("blaze_"..math.floor(f*.3)%12,p,w,w,color_white) end
        sprite("stars",p,w*.83,w*.83,color_white)
    end
    local other=joint(v.ent,18,right,Vector(0,-19,0))
    local center=(other+right)*.5
    local split=math.Clamp((f-(strong and 110 or 108))/12,0,1)
    local merge=math.Clamp((f-(strong and 204 or 135))/15,0,1)
    local p=LerpVector(split,center,right)
    if split>0 and merge<1 then orb(LerpVector(merge,LerpVector(split,center,other),right),32*split*(1-merge)) end
    local release=math.Clamp(1-(v.fire*v.rate*60-f)/28,0,1)
    orb(p,(39+17*merge+17*release)*a)
    light(p,col,(99+66*merge)*s,key,a)
end

-- The Ultra Slash spins in the vertical plane of its flight. A thin edge
-- keeps the disc visible along the throw axis without turning it to the camera.
function fx.wheel(p,dir,w,spin,col,paint)
    local normal=Vector(dir.y,-dir.x,0)
    normal=normal:LengthSqr()>.000001 and normal:GetNormalized() or Vector(0,-1,0)
    if type(paint)=="function" then
        local forward=Vector(-normal.y,normal.x,0)
        local a=math.rad(spin)
        local co,si=math.cos(a)*w*.5,math.sin(a)*w*.5
        paint(forward*co+up*si,up*co-forward*si)
    else
        render.SetMaterial(mat(paint))
        render.DrawQuadEasy(p,normal,w,w,paint=="beam_saw" and col or color_white,spin)
    end
    local edge=(1-math.abs((EyePos()-p):GetNormalized():Dot(normal))*4)*(col.a or 255)/255
    if edge>0 then
        local r=up*(w*.41)
        beam("beam_field",p-r,p+r,w*.105,Color(col.r,col.g,col.b,230*edge))
        beam("beam_core",p-r,p+r,w*.035,Color(255,255,255,255*edge))
    end
end

local slash={
    ps04={frame=53,grow=27,width=88,texture="beam_saw",tint=Color(71,178,255)},
    fe3={frame=20,width=68,texture="wheel_fe3",tint=Color(107,202,252)},
    fe0={frame=35,width=72,texture="wheel_fe0",tint=Color(255,237,125)},
    fer={frame=171,width=69,texture="wheel_fer",tint=Color(149,220,255)},
    cman={frame=230,width=73,texture="wheel_cman",tint=Color(201,150,255)}
}
function fx.ultraSlash(v)
    if v.fx~="saw" then return end
    if v.def.g=="ps04" then return slash.ps04 end
    if v.def.n=="cman" then return slash.cman end
    if v.def.n=="man" then return slash[v.def.g] end
end

-- The Rebirth accessories have their own orientation clips. Track the hand
-- on the rendered actor, even when the original shot changed cameras.
local accessories=include("ufe/held_weapons.lua")
local function accessory(e,track,frame)
    local f=frame-track.start
    if f<0 or f>=#track then return end
    local i=1+math.floor(f)
    local a,b=track[i],track[i+1] or track[i]
    local angle=LerpAngle(f%1,Angle(a[1],a[2],a[3]),Angle(b[1],b[2],b[3]))
    return e:LocalToWorldAngles(angle),Lerp(f%1,a[4],b[4])
end
local function weapon(v,origin,dest,seconds,key)
    local e,k=v.ent,v.fx
    local s=e:GetModelScale()
    local f=seconds*v.rate*60
    local p=joint(e,22,origin,Vector(0,-14,0))
    local before=seconds<v.fire
    local face,amount
    if k=="bell" then
        face,amount=accessory(e,accessories.bell,f)
        if face then
            showModel(v.model,p,face,1.35*s*amount,1)
            local at=p-face:Up()*(14*s*amount)
            local ring=((f-112)/41)%1
            local span=(26+ring*95)*s*amount
            sprite("shock",at,span,span,Color(255,205,84,150*(1-ring)))
            light(at,Color(255,190,62),87*s,key,.72)
        elseif f>=451 then
            -- The bell itself vanishes. Only the pulse travels to the target.
            local u=math.Clamp((seconds-v.fire)/v.travel,0,1)
            local fade=math.Clamp((v.duration-seconds)*v.rate*5,0,1)
            local size=math.Clamp((f-451)/46,0,1)*(34+125*u)*s
            local at=before and origin or LerpVector(u,v.ignite,dest)
            sprite("shock",at,size*1.5,size*1.5,Color(251,161,39,210*fade))
            sprite("glow",at,size,size,Color(255,224,126,215*fade))
            light(at,Color(255,191,65),size*2,key,1.4*fade)
            v.contact=dest
        end
        return true
    end
    if k=="spear" then
        if not before and seconds<v.fire+v.travel then return false end
        face,amount=accessory(e,before and accessories.spear or accessories.returning,f)
        if not face then return true end
        amount=amount*1.35
    elseif before then
        local start=k=="lance" and 109 or v.def.n=="ak" and 72 or 82
        if f<start then return true end
        local raise=math.Clamp((f-start)/11,0,1)
        local forward=math.Clamp((v.fire-seconds)*v.rate*3.5,0,1)
        face=e:LocalToWorldAngles(Angle(-forward*(k=="lance" and 77 or 34),0,0))
        amount=raise*(k=="lance" and 1.15 or 2)
    else
        return false
    end
    showModel(v.model,p,face,s*amount,1)
    local shimmer=(19+3*math.cos(f*.2))*s
    sprite("glow",p,shimmer,shimmer,Color(155,212,255,130))
    light(p,Color(153,210,255),65*s,key,.54)
    return true
end

function fx.special(v,origin,dest,seconds,col,key)
    local k,e=v.fx,v.ent
    local age=(seconds-v.fire)*v.rate
    local s=e:GetModelScale()
    if k=="spear" or k=="spark" or k=="lance" or k=="bell" then
        return weapon(v,origin,dest,seconds,key)
    end
    if age<0 then
        local frame=seconds*v.rate*60
        local disc=fx.ultraSlash(v)
        if disc then
            local grow=math.Clamp((frame-disc.frame)/(disc.grow or 10),0,1)
            if grow>0 then
                local w=disc.width*s*grow
                fx.wheel(origin,dest-origin,w,frame*11.5,disc.tint,disc.texture)
                light(origin,disc.tint,w*1.35,key,.74*grow)
            end
            return true
        end
        if k=="bind" then capture(v,origin,frame,s,key) return true end
        if k=="garnate" or k=="revolium" and age<-.68 then
            gather(v,origin,frame,s,col,key)
            return true
        end
    end
    local left=-age
    local t=math.Clamp((seconds-v.fire)/v.travel,0,1)
    local fade=math.Clamp((v.duration-seconds)*v.rate*6,0,1)
    local side=e:GetRight()
    if rocks[k] then
        v.contact=dest
        local f=seconds*60*v.rate
        if k=="magma" then
            if f<90 then return true end
            v.starts=v.starts or {}
            for i,delay in ipairs(v.volley) do
                -- The second stone remains in the other hand after the first throw.
                local hand=joint(e,i==1 and 22 or 18,origin,Vector(0,-14,0))
                local drift=math.Clamp((f-(i==1 and 589 or 621))/36,0,1)
                local p=hand+up*((drift-.5)*107*s)
                p.z=math.max(e:GetPos().z+52*s,p.z)
                if seconds<v.fire+delay then
                    local q=math.Clamp((f-90)/34,0,1)
                    drawRock(v,p,0,s*q,q)
                    sprite("blaze_"..math.floor(seconds*21)%12,p,152*s*q,156*s*q,color_white)
                elseif not v.starts[i] then
                    v.starts[i]=p
                end
            end
            if age<0 then return true end
            v.ignite=v.starts[1]
        elseif k=="fragments" then
            -- The right fist smashes a single stone, then the chips leave together.
            local p=e:LocalToWorld(Vector(172,-48,64)*s)
            if age<0 then
                showModel(v.model,p,e:GetAngles(),.86*s,math.Clamp(f/15,0,1))
                return true
            end
            v.ignite=p
        elseif k=="rock" or k=="boulder" then
            local large=k=="boulder"
            local grow=large and math.Clamp((f-212)/57,0,1) or math.Clamp((f-14)/19,0,1)
            local p=origin+up*((large and 45 or 6)*s)
            if k=="rock" and v.def.g=="ps04" then
                grow=math.Clamp((f-28)/10,0,1)
                p.z=math.max(e:GetPos().z+33*s,p.z)
            else p.z=math.max(e:GetPos().z+65*s*grow,p.z) end
            if age<0 then
                if grow>0 then drawRock(v,p,0,s*grow,1) end
                return true
            end
            v.rockStart=v.rockStart or p
            v.ignite=v.rockStart
        elseif left>1.45 then return true end
        if k=="meteor" then
            if not v.apex or age<0 then v.apex=dest+up*height(v,dest,570*s) end
            local pos=LerpVector(t*t,v.apex,dest)
            if t<1 then
                drawRock(v,pos,seconds,s,math.Clamp(1.45-left,0,1))
                beam("beam_tail",pos,pos+up*(92+124*t)*s,96*s,Color(255,95,21,193))
                sprite("blaze_"..math.floor(seconds*26)%12,pos,245*s,261*s,color_white)
                light(pos,col,320*s,key)
            end
        elseif age<0 then
            return true
        else
            if not v.clear then
                local h=k=="rubble" and 28 or k=="levitate" and 94 or k=="debris" and 76 or 128
                v.clear=height(v,LerpVector(.5,v.ignite,dest),h*s)
            end
            local count=v.volley and #v.volley or k=="fragments" and 11 or 1
            for i=1,count do
                local u=(seconds-v.fire-(v.volley and v.volley[i] or 0))/v.travel
                if u>=0 and u<1 then
                    local a=i*2.4
                    local offset=up*v.clear
                    if k=="fragments" or k=="rubble" then
                        local r=k=="rubble" and 31 or 94
                        offset=offset+(side*math.cos(a)+up*math.sin(a))*(r*s)
                    end
                    local start=v.starts and v.starts[i] or v.ignite
                    local pos=LerpVector(u,start,dest)+offset*(4*u*(1-u))
                    drawRock(v,pos,k=="fragments" and u+i or u,s,1)
                    if k=="magma" then
                        sprite("blaze_"..math.floor(u*20)%12,pos,176*s,181*s,color_white)
                        beam("beam_field",pos,pos-e:GetForward()*83*s,66*s,Color(255,90,17))
                        light(pos,col,211*s,key)
                    elseif k=="debris" or k=="levitate" then
                        sprite("glow",pos,83*s,83*s,col)
                    end
                end
            end
        end
        if t>=1 then
            local r=(k=="rubble" and 68 or 183)*s
            sprite("shock",dest,r*1.33,r*1.33,Color(255,211,161,155*fade))
            sprite("dusts_any",dest,r*2,r*1.45,Color(222,205,186,164*fade))
        end
        return true
    end
    if k=="vortex" then
        local w=(121+16*math.sin(seconds*20))*s*math.Clamp(1.1+age,0,1)*fade
        sprite("shock",origin,w,w,col)
        sprite("glow",origin,w*.78,w*.78,Color(152,106,238,131))
        for i=1,12 do
            local a=i*2.4+seconds*7
            local t=(i/12+seconds*1.75)%1
            local pos=LerpVector(t,dest,origin)+(side*math.sin(a)+up*math.cos(a))*(1-t)*w*.62
            beam("beam_tail",pos,LerpVector(.14,pos,origin),w*.08,col)
        end
        light(origin,col,w*1.35,key)
        return true
    end
    if k=="mines" or k=="warp" or k=="gravity" or k=="ruin" then
        if left>1.6 then return true end
        local q=math.Clamp((1.6-left)*2.9,0,1)*fade
        local at=k=="mines" and origin or dest
        local radius=(k=="gravity" and 90 or k=="ruin" and 175 or 129)*s
        local bottom=at-up*math.min(93*s,radius*.65)
        local top=at+up*radius
        for i=0,3 do
            local p=(seconds*1.25+i*.25)%1
            if k=="gravity" and age>0 then p=1-p end
            local center=LerpVector(p,bottom,top)
            local size=radius*(1.18+.37*math.sin(p*math.pi))*q
            render.SetMaterial(mat("shock"))
            for sign=-1,1,2 do render.DrawQuadEasy(center,up*sign,size,size,col,seconds*108) end
        end
        if k=="ruin" then
            for i=0,5 do
                local axis=Angle(0,60*i+seconds*66,0):Forward()
                local p=top+axis*radius*q
                beam("bolt_"..(i+math.floor(seconds*31))%8,p,at,radius*.72,col)
            end
        elseif k=="warp" then
            sprite("beam_mist_"..math.floor(seconds*9)%4,at,radius*2*q,radius*2*q,col)
        end
        light(at,col,radius*1.7,key,q*1.42)
        return true
    end
end

function fx.shot(v,at,axis,t,s,main)
    local k=v.fx
    local right=v.ent:GetRight()
    if k=="arrow" then
        local tail=at-axis*123*s
        beam("beam_field",tail,at,21*s,main)
        beam("beam_core",tail,at,5*s,color_white)
        for i=-1,1,2 do
            beam("beam_core",at,at+(-axis*31+up*i*13)*s,6*s,main)
            beam("ray",tail,tail+(axis*23+up*i*9)*s,5*s,main)
        end
    elseif k=="dart" then
        local back=at-axis*55*s
        beam("beam_core",back,at,9*s,color_white)
        for side=-1,1,2 do
            local wing=back+up*(14*side*s)
            beam("beam_threads",wing,at,11*s,main)
            beam("beam_core",wing,at,3*s,color_white)
        end
    elseif k=="shuriken" then
        for i=0,3 do
            local a=i*math.pi*.5+t*19
            local wing=at+(up*math.sin(a)+right*math.cos(a))*37*s
            local barb=at+(up*math.sin(a+.7)+right*math.cos(a+.7))*16*s-axis*10*s
            beam("beam_field",wing,barb,14*s,main)
            beam("beam_core",at,wing,5*s,color_white)
        end
    elseif k=="destroy" then
        sprite("blaze_"..math.floor(t*10),at,83*s,83*s,color_white)
        sprite("glow",at,110*s,110*s,main)
        render.SetMaterial(mat("wave_"..v.pal))
        render.DrawQuadEasy(at,-axis,87*s,87*s,main,t*270)
    elseif k=="diamond" then
        for i=0,3 do
            local edge=(i%2==0 and right or up)*(i<2 and 26 or -26)*s
            beam("beam_core",at+axis*37*s,at+edge,8*s,main)
            beam("beam_core",at+edge,at-axis*37*s,8*s,main)
        end
        sprite("stars",at,79*s,82*s,color_white)
    elseif k=="haze" then
        for i=0,5 do
            local q=(i/6+t*1.7)%1
            local pos=at-axis*q*97*s+(right*math.cos(i*2.4)+up*math.sin(i*2.4))*39*q*s
            sprite("beam_mist_"..i%4,pos,124*s,111*s,Color(62,31,111,170*(1-q)))
        end
    elseif k=="wraith" then
        local a=t*14
        for i=0,3 do
            local r=math.sin(t*math.pi)*78*s
            local p=at+(up*math.sin(a)+right*math.cos(a))*r
            sprite("beam_mist_"..math.floor(t*18+i)%4,p,113*s,115*s,main)
            sprite("spark_any",p,44*s,56*s,color_white)
            a=a+math.pi*.5
        end
        showModel(v.model,at+up*31*s,Angle(0,t*360,0),s,.72)
    else return false end
    return true
end
return fx
end
