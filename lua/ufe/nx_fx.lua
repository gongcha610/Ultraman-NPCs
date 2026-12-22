local fx=include("ufe/nx_effects.lua")
local rayClock=include("ufe/ray_clock.lua")
local bank={}
local glow=Material("ufe/fx/glow")
local core=Material("ufe/fx/beam_core")
local field=Material("ufe/fx/beam_field")
local shock=Material("ufe/fx/shock")

local function sheet(name)
    if not bank[name] then bank[name]=Material("ufe/nx_fx/"..name) end
    return bank[name]
end

local function socket(v,row,fallback,joint)
    local e=v.ent
    local offset=Vector(row[2],row[3],row[4])
    if row[1]=="" then return e:LocalToWorld(offset*e:GetModelScale()) end
    return joint(e,row[1],fallback,offset)
end

local function muzzle(v,center,joint)
    return socket(v,fx[v.def.n][v.num].point[1],center,joint)
end

local function line(mat,a,b,width,col,t)
    render.SetMaterial(mat)
    render.DrawBeam(a,b,width,t or 0,(t or 0)+1,col)
end

local function flare(p,w,c)
    render.SetMaterial(glow)
    render.DrawSprite(p,w,w,c)
end

-- Texture animation belongs to each emitter. Index it by particle age,
-- so a fresh projectile starts its own cycle even during a volley.
local function imageFor(r,age)
    local frames=r[19]
    if not frames then return sheet(r[1]) end
    local count=#frames-2
    local i=math.floor(age*frames[1])
    if frames[2]>=0 and i>=count*(frames[2]+1) then i=count-1 end
    return sheet(frames[3+i%count])
end

local function stage(layers,frame,p,s,axis,burst,ground)
    if not layers or frame<0 then return end
    local right,up
    for _,r in ipairs(layers) do
        local age=frame-r[2]
        if age>=0 and age<r[3] then
            local u=age/r[3]
            local alpha=math.min(1,u*7+.34,(1-u)*4)*Lerp(u,r[13],r[14])
            local size=math.min(s*1.2,s*168/math.max(r[4],r[5]))*(.75+.4*u)
            local w,h=r[4]*size,r[5]*size
            local col=Color(Lerp(u,r[6],r[10]),Lerp(u,r[7],r[11]),Lerp(u,r[8],r[12]),alpha*.79)
            if ground then
                local ash=ground.ash
                col=Color(ash.r,ash.g,ash.b,alpha*.49*ground.dust*(1-u))
            elseif string.StartWith(r[1],"shade_") then
                col=Color(0,0,0,col.a*math.max(col.r,col.g,col.b)/255)
            end
            local material=imageFor(r,age)
            if burst and math.abs(r[15])>.15 then
                if not right then
                    local normal=axis:Angle()
                    right,up=normal:Right(),normal:Up()
                end
                local life=math.min(r[3],r[16])
                for j=1,r[17] do
                    local f=age-life*(j-1)*.54/r[17]
                    if f>=0 and f<life then
                        local a=2.4*j+r[4]
                        local dir=right*math.cos(a)+up*math.sin(a)-axis*(.28+.29*(j%3))
                        local distance=math.min(140,math.abs(r[15])*life)*s
                        local phase=f/life
                        local pos=p+dir*(distance*phase)
                        col.a=alpha*(1-phase)*.78
                        if r[9] then
                            line(material,pos-dir*(distance*math.min(.33,phase)),pos,math.min(w,14*s),col)
                        else
                            render.SetMaterial(imageFor(r,f))
                            render.DrawSprite(pos,w*.76,h*.76,col)
                        end
                    end
                end
            elseif r[9] then
                line(material,p-axis*h*.5,p+axis*h*.5,w,col)
            else
                render.SetMaterial(material)
                render.DrawSprite(p,w,h,col)
            end
        end
    end
end

-- Keep contact on the original straight line. Never move an impact from
-- a deflecting shield, a missed shot or a wall onto the target.
local function contact(v,from,dest)
    if v.clash or v.shieldT or not IsValid(v.target) then return dest end
    local tr=util.TraceLine({start=from,endpos=dest,filter=v.ent,mask=MASK_SHOT})
    if tr.Entity~=v.target or tr.StartSolid then return dest end
    return tr.HitPos-tr.Normal*math.min(tr.Fraction*(dest-from):Length()*.08,3*v.ent:GetModelScale())
end

-- The source UVs run along X, across the beam on Y. A Source DrawBeam
-- scrolls the other way and cannot reproduce the rainbow band on Noa.
local function vertex(p,u,v,col)
    mesh.Position(p)
    mesh.TexCoord(0,u,v)
    mesh.Color(col.r,col.g,col.b,col.a)
    mesh.AdvanceVertex()
end

local ramp={0,.17,.83,1}
local transparent=Color(255,255,255,0)
local function laser(meta,origin,tip,frame,s,fade,c)
    local delta=tip-origin
    local wide=delta:Cross(EyePos()-origin)
    if wide:LengthSqr()<.001 then return end
    wide:Normalize()
    local r=meta.ray
    local length=delta:Length()/(r[8]*13.333*s)
    local v=frame*r[7]%1
    local pulse=1+.035*math.sin(frame*1.24)
    local edge=(r[2]+r[4]*(r[5]-1))*10*s*pulse*fade
    line(field,origin,tip,edge*2.55,Color(c.r,c.g,c.b,129*fade))
    render.SetMaterial(sheet(meta.strip))
    mesh.Begin(MATERIAL_QUADS,r[5]*3)
    for j=r[5]-1,0,-1 do
        local off=wide*((r[2]+r[4]*j)*7.3*s*pulse*fade)
        local col=Color(255,255,255,(j==0 and 248 or 99/j)*fade)
        local x=-(frame*r[6]*(1+j*.22))%1
        for i=1,3 do
            local a,b=ramp[i],ramp[i+1]
            local lo,hi=off*(a*2-1),off*(b*2-1)
            local ca,cb=i==1 and transparent or col,i==3 and transparent or col
            vertex(origin+lo,x,v+a,ca)
            vertex(origin+hi,x,v+b,cb)
            vertex(tip+hi,x+length,v+b,cb)
            vertex(tip+lo,x+length,v+a,ca)
        end
    end
    mesh.End()
    local coreWidth=r[1]*5.5*s*pulse*fade
    if meta.strip~="noa_lv2_0" then
        line(core,origin,tip,coreWidth,Color(255,255,255,168*fade))
    end
    flare(origin,edge*3.2,c)
    flare(tip,edge*3.8,c)
end

local models=include("ufe/nx_weapons.lua")
local function piece(data,p,x,y,z,t,alpha)
    local points={}
    for i,row in ipairs(data[2]) do
        points[i]=p+x*row[1]+y*row[2]+z*row[3]
    end
    render.SetMaterial(sheet(data[1]))
    mesh.Begin(MATERIAL_TRIANGLES,#data[3])
    for _,face in ipairs(data[3]) do
        for _,i in ipairs(face) do
            local row=data[2][i]
            vertex(points[i],row[4],row[5]+t,Color(row[6],row[7],row[8],row[9]*alpha))
        end
    end
    mesh.End()
    return points
end

local function bow(v,grip,axis,right,up,s,frame,elapsed,joint,c)
    local parts=models.blu_bow
    local fade=math.Clamp(math.min((frame-228)/19,(31-elapsed)/31),0,1)
    local size=s*fade*1.38
    if size<=0 then return end
    local turn=math.rad(110)*math.Clamp(1-(frame-265)/44,0,1)
    local span=(up*math.cos(turn)+right*math.sin(turn))*size
    local normal=(right*math.cos(turn)-up*math.sin(turn))*size
    local center=grip+axis*(4*s)
    if frame<343 then
        local a=math.min(1,(343-frame)/39)
        piece(parts[1],center,span,normal,axis*size,0,a)
        piece(parts[3],center,span,normal,axis*size,0,a)
        piece(parts[4],center,span,normal,axis*size,0,a)
    end
    if frame<265 then return end
    local base=center-axis*size*24+normal*5
    local intensity=math.min(1,(frame-265)/46)*fade
    local arc
    for _,i in ipairs({2,5,6,7}) do
        local points=piece(parts[i],base,axis*size,span,normal,i>=6 and frame*.04%1 or 0,intensity*(i>=6 and .61 or .82))
        if i==5 then arc=points end
    end
    if frame>=390 and elapsed<=0 then
        local nock=joint(v.ent,18,center-axis*43*s)
        local tip=center+axis*26*s
        for _,i in ipairs(parts[5][4]) do
            line(core,nock,arc[i],2*s,Color(255,219,130,195))
        end
        line(field,nock,tip,17*s,c)
        line(core,nock,tip,5*s,color_white)
    end
end

local function arrow(at,dir,right,up,s,c)
    local tail=at-dir*105*s
    line(field,tail,at,27*s,c)
    line(core,tail,at,9*s,color_white)
    for i=-1,1,2 do
        local tip=at-dir*26*s+up*(17*s*i)
        line(core,tip,at,5*s,c)
        line(core,at-right*(11*s*i)-dir*19*s,at,4*s,color_white)
    end
end

-- The two wing passes use a textured history between elbow and wingtip.
-- Record in animation time and discard the gap between flaps.
local function wingWake(v,meta,frame,joint)
    for pass,window in ipairs(meta.wingTimes) do
        local age=frame-window[1]
        if age>=0 and age<window[2] then
            if v.flap~=pass then v.flap=pass v.wake={{},{}} end
            for j,marks in ipairs(meta.wings) do
                local a=socket(v,marks[1],nil,joint)
                local b=socket(v,marks[2],nil,joint)
                local strip=v.wake[j]
                if a and b and (#strip==0 or frame-strip[#strip][1]>=.7) then
                    strip[#strip+1]={frame,a,b}
                end
                while #strip>0 and strip[1][1]<frame-15 do table.remove(strip,1) end
                if #strip>=2 then
                    render.SetMaterial(sheet(meta.strip))
                    mesh.Begin(MATERIAL_QUADS,#strip-1)
                    local fade=math.min(1,(window[2]-age)/7)
                    for i=2,#strip do
                        local old,new=strip[i-1],strip[i]
                        local u,w=(frame-old[1])/15,(frame-new[1])/15
                        local ca=Color(255,255,255,174*fade*(1-u))
                        local cb=Color(255,255,255,174*fade*(1-w))
                        vertex(old[2],0,u,ca)
                        vertex(old[3],1,u,ca)
                        vertex(new[3],1,w,cb)
                        vertex(new[2],0,w,cb)
                    end
                    mesh.End()
                end
            end
            return
        end
    end
end

local function cuttingEdge(material,p,dir,side,w,c)
    local last=p-dir*w-side*w
    for j=1,10 do
        local f=j*.2-1
        local nextPoint=p+(side*f-dir*f*f)*w
        line(material,last,nextPoint,w*(.21-.14*f*f),c)
        last=nextPoint
    end
end

-- The PS2 draws the short charging arcs separately from the laser strip.
-- Keep the same samples for a complete flicker interval, including hit stop.
local function arc(a,b,s,c,seed)
    local delta=b-a
    local n=delta:Angle()
    local width=math.min(s*16,delta:Length()*.21)
    render.SetMaterial(sheet("line"))
    render.StartBeam(8)
    for i=0,7 do
        local t=i/7
        local q=LerpVector(t,a,b)
        if i~=0 and i~=7 then
            local f=i*17.3+seed*25.1
            q=q+(n:Right()*math.sin(f)+n:Up()*math.sin(f*2.7))*width
        end
        render.AddBeam(q,(.98+math.sin(t*math.pi))*s*2.4,t,c)
    end
    render.EndBeam()
end

local function chargeArcs(v,meta,frame,origin,s,joint,c)
    local cfg=meta.blitz
    local age=frame-cfg[1]
    if age<0 then return end
    local seed=math.floor(age/cfg[4])
    if meta.bolts then
        for i=1,meta.bolts[1] do
            local t=(age-(i-1)*meta.bolts[2])/cfg[2]
            if t>=0 and t<1 then
                local p=socket(v,meta.neck[1+(i-1)%#meta.neck],origin,joint)
                local theta=2.4*i
                local edge=p+Vector(math.sin(theta)*73,math.cos(theta)*73,82)*s*(.5+t)
                arc(p,edge,s,Color(255,163,63,230*(1-t)),seed+i)
            end
        end
        return
    end
    if frame>=cfg[3]+cfg[2] then return end
    local a,b=joint(v.ent,18,origin),joint(v.ent,22,origin)
    local col=Color(124+.5*c.r,124+.5*c.g,124+.5*c.b,210)
    if cfg[1]==cfg[3] and cfg[5]==0 then
        arc(a,b,s,col,seed)
    else
        local radius=(cfg[5]>0 and cfg[5] or 6)*s
        for i=1,2 do
            local start=i==1 and cfg[1] or cfg[3]
            if frame>=start and frame<start+cfg[2] then
                local p=i==1 and a or b
                local theta=seed*1.8+i*3.14
                arc(p,p+Vector(math.sin(theta),math.cos(theta),math.sin(2*theta))*4*radius,s,col,seed+i)
            end
        end
    end
end

local function splitShot(meta,i,t,v,dir,from,to,s)
    local length=math.min(.65,meta.cluster[2]/(60*v.rate*v.travel))
    local spread=math.sin(math.pi*.5*(t<length and t/length or (1-t)/(1-length)))
    local n=dir:Angle()
    local a=2*math.pi*(i-1)/#v.volley
    local side=n:Up()*math.cos(a)+n:Right()*math.sin(a)
    return LerpVector(t,from,to)+side*(math.max(0,spread)*s*meta.cluster[1]*8)
end

local function draw(v,origin,dest,seconds,key,light,joint)
    local e=v.ent
    local meta=fx[v.def.n][v.num]
    local k=v.fx
    local s=e:GetModelScale()
    local frame=seconds*60*v.rate
    local dt=seconds-v.fire
    local elapsed=dt*60*v.rate
    local axis=dest==origin and e:GetForward() or (dest-origin):GetNormalized()
    local a=axis:Angle()
    local right,up=a:Right(),a:Up()
    local rgb=meta.color
    local c=Color(rgb[1],rgb[2],rgb[3])
    local fade=math.Clamp((v.duration-seconds)*v.rate*6,0,1)
    if meta.blitz then chargeArcs(v,meta,frame,origin,s,joint,c) end
    if meta.wings then wingWake(v,meta,frame,joint) end
    for _,part in ipairs(meta.stages) do
        local f=frame-part[1]
        if f>=0 then
            local p=socket(v,part[2],origin,joint)
            if k=="twi_crst" then
                p=LerpVector(math.Clamp((elapsed+38)/38,0,1),p+up*(54*s),origin)
            end
            stage(part[3],f,p,s,axis)
        end
    end
    if k=="blu_arsm" then bow(v,origin,axis,right,up,s,frame,elapsed,joint,c) end
    if dt<0 then
        local charge=math.Clamp(1+elapsed/math.min(v.fire*60*v.rate,64),0,1)
        if charge>0 then
            flare(origin,s*(24+58*charge),Color(c.r,c.g,c.b,charge*191))
            light(origin,c,125*s*charge,key,.94)
        end
        return
    end
    if v.style=="rush" then
        if elapsed<16 then flare(origin,114*s,Color(c.r,c.g,c.b,220*(1-elapsed/16))) end
        return
    end
    if elapsed<14 then
        local u=elapsed/14
        local pos=origin+axis*(u*44*s)
        local radius=(25+157*math.sqrt(u))*s*(v.style=="ray" and 1 or .62)
        local tint=Color(c.r,c.g,c.b,195*(1-u)^2)
        render.SetMaterial(shock)
        render.DrawQuadEasy(pos,axis,radius,radius,tint,u*65)
        render.DrawQuadEasy(pos,-axis,radius,radius,tint,-u*65)
    end
    local step=math.Clamp(dt/v.travel,0,1)
    if v.style=="ray" then
        dest=contact(v,origin,dest)
        v.contact=dest
        local at=LerpVector(step,origin,dest)
        stage(meta.flash,elapsed,origin,s,axis)
        if meta.ray then
            laser(meta,origin,at,frame,s,fade,c)
        else
            -- THE ONE uses a moving fire emitter rather than a laser strip.
            for i=0,10 do
                local u=step*(1-i/11)
                stage(meta.trail,(elapsed+i*4)%19,LerpVector(u,origin,dest),s*(.46+.69*u)*fade,axis)
            end
        end
        if step>=1 then
            local age=(dt-v.travel)*60*v.rate
            if meta.interval then age=age%(meta.interval*2) end
            stage(meta.impact,age,dest,s,axis,true)
        end
        light(origin,c,s*174*fade,key,1.3)
        light(at,c,s*245*fade,key+5200,1.65)
        return
    end
    v.starts=v.starts or {}
    v.ends=v.ends or {}
    for i=1,v.volley and #v.volley or 1 do
        local age=dt-(v.volley and v.volley[i] or 0)
        if age<0 then break end
        if not v.starts[i] then
            local p=meta.point[i] or meta.point[1]
            v.starts[i]=(i==1 or meta.cluster) and v.ignite or socket(v,p,origin,joint)
            local goal=dest
            if v.volley and not v.shieldT and IsValid(v.target) then
                goal=rayClock.volleyGoal(e:WorldSpaceCenter(),dest,v.target:WorldSpaceCenter(),s)
            end
            if meta.cloud then
                -- Sample the available ceiling separately for each falling bolt.
                local phase=i*2.4
                local offset=Vector(math.cos(phase)*meta.cloud[1],math.sin(phase)*meta.cloud[1],meta.cloud[2])*13.333*s
                local path=util.TraceLine({start=goal,endpos=goal+offset,filter={e,v.target},mask=MASK_SOLID})
                v.starts[i]=LerpVector(.98,goal,path.HitPos)
            end
            local hit=util.TraceLine({start=v.starts[i],endpos=goal,filter={e,v.target},mask=MASK_SOLID})
            v.ends[i]=contact(v,v.starts[i],hit.HitPos)
            if not meta.cloud then v.starts[i],v.ends[i]=rayClock.launchPoint(v,v.starts[i],v.ends[i]) end
        end
        local from,to=v.starts[i],v.ends[i]
        local t=math.Clamp(age/v.travel,0,1)
        local dir=to==from and e:GetForward() or (to-from):GetNormalized()
        local p=LerpVector(t,from,to)
        local w=(v.num==1 and 19 or v.volley and 25 or 41)*s
        if meta.cluster and from~=to then p=splitShot(meta,i,t,v,dir,from,to,s) end
        if i==1 or not meta.cluster then stage(meta.flash,age*v.rate*60,from,s,dir) end
        if t<1 and from==to then
            flare(p,w*1.95,c)
        elseif t<1 then
            local trail=i==2 and meta.second or meta.trail
            local progress=age*60*v.rate
            if k=="noa_slsh" or k=="zag_slsh" then progress=24*t end
            stage(trail,progress,p,s,dir)
            if meta.endColor then
                local dst=meta.endColor
                c=Color(Lerp(t,rgb[1],dst[1]),Lerp(t,rgb[2],dst[2]),Lerp(t,rgb[3],dst[3]))
            end
            local tail=meta.cluster and splitShot(meta,i,math.max(0,t-.13),v,dir,from,to,s)
                or LerpVector(math.max(0,t-.38),from,to)
            if meta.strip then
                local scroll=-frame*.03
                render.SetMaterial(sheet(meta.strip))
                render.StartBeam(4)
                render.AddBeam(tail,w*.16,scroll,transparent)
                render.AddBeam(LerpVector(.64,tail,p),w*.67,scroll+.64,c)
                render.AddBeam(LerpVector(.91,tail,p),w,scroll+.91,c)
                render.AddBeam(p,w*.68,scroll+1,transparent)
                render.EndBeam()
            end
            if k=="blu_arsm" then
                arrow(p,dir,right,up,s,c)
                piece(models.blu_bow[4],p,up*s*.39,right*s,dir*s,0,1)
            elseif k=="gra_tmsl" then
                piece(models.gra_m[1],p,right*s*1.5,up*s*1.5,dir*s*1.5,0,1)
            elseif meta.cloud then
                line(field,tail,p,29*s,Color(167,92,251,216))
                line(core,tail,p,8*s,color_white)
            elseif k=="nxj_hsls" then
                local side=up*.86+right*.51
                for j=0,3 do
                    cuttingEdge(sheet(meta.edge),p-dir*(j*8*s),dir,side,w*1.44,Color(255,194,90,j==0 and 216 or 64/j))
                end
            elseif meta.cluster then
                render.SetMaterial(sheet(meta.edge))
                render.StartBeam(3)
                render.AddBeam(tail,w*.15,0,transparent)
                render.AddBeam(LerpVector(.7,tail,p),w*.68,.7,color_white)
                render.AddBeam(p,w*.17,1,transparent)
                render.EndBeam()
                flare(p,w*1.67,c)
                flare(p,w*.81,color_white)
            elseif v.style=="disc" then
                cuttingEdge(meta.strip and sheet(meta.strip) or core,p,dir,right*.8+up*.6,w*1.28,c)
            elseif meta.bolts then
                arc(tail,p,s,c,math.floor(frame/3))
            elseif v.style=="burst" then
                local mat=meta.strip and sheet(meta.strip) or field
                render.SetMaterial(mat)
                render.DrawQuadEasy(p,dir,w*(2+t),w*(2+t),c,frame*5)
                render.DrawQuadEasy(p,-dir,w*(2+t),w*(2+t),c,-frame*5)
            end
            if not trail then
                line(field,LerpVector(math.max(0,t-.38),from,to),p,w*.83,c)
                flare(p,w*1.95,c)
                flare(p,w*.72,color_white)
            end
        else
            local q=(age-v.travel)*60*v.rate
            stage(meta.impact,q,to,s,dir,true)
            if q<16 then flare(to,w*2.5*fade,Color(c.r,c.g,c.b,130*(1-q/16))) end
        end
        if i==1 or meta.cloud and t<1 then light(p,c,w*4*fade,key,1.4) end
    end
end

local function impact(v,t,power)
    local code=v.code
    local layers=fx.common[code]
    if code==3 or code==6 then
        -- The active projectile/beam already owns its impact emitter. After
        -- a cancellation or a marked splash use the network hit directly.
        local meta=fx[v.def.n][v.slot]
        if code==3 and meta then v.hitColor=meta.color end
        if meta and #meta.impact>0 then
            if power and power.num==v.slot and power.target and IsValid(power.target)
                and power.target:WorldSpaceCenter():DistToSqr(v.origin)<(150*power.target:GetModelScale())^2 then return code==6 end
            layers=meta.impact
        else
            layers=fx.common[9]
        end
    end
    if not layers then return false end
    if code==4 or code==5 then
        if not v.ash or v.metal then return false end
        local s=v.size*(code==4 and .56 or .94)
        local p=v.origin+v.drift*(27*s*t)+v.axis*((8+39*t)*s)
        local tangent=v.axis:Angle():Right()
        for i=-1,1,2 do
            local at=p+tangent*i*s*(6+44*t)
            stage(layers,t*v.time*60,at,s,v.axis,false,v)
        end
    else
        stage(layers,t*v.time*60,v.origin,v.size,v.axis or vector_up,true)
    end
    -- Keep the PS2 emitter under the fighting system's spark, shock and
    -- surface layers. Footsteps and intermediate beam ticks stay subtle.
    return code==4 or code==6
end

return {muzzle=muzzle,drawPower=draw,drawImpact=impact}
