local effects=include("ufe/asc_effects.lua")
local blades=include("ufe/asc_weapons.lua")
local rayClock=include("ufe/ray_clock.lua")
local glow=Material("ufe/fx/glow")
local field=Material("ufe/fx/beam_field")
local core=Material("ufe/fx/beam_core")
local shock=Material("ufe/fx/shock")
local materials={}

local function sheet(name)
    if not name then return glow end
    if not materials[name] then materials[name]=Material("ufe/asc_fx/"..name) end
    return materials[name]
end

local function other(v,m,i,base,joint)
    local slot=m.extra[i]
    local off=slot[2]
    return joint(v.ent,slot[1],base,Vector(off[1],off[2],off[3]))
end

local function muzzle(v,center,joint)
    local m=effects[v.def.psp][v.num]
    if not m then return center end
    local off=m.offset
    local p=joint(v.ent,m.socket,center,Vector(off[1],off[2],off[3]))
    if m.extra and v.style=="shot" and not v.volley then
        return LerpVector(.5,p,other(v,m,1,p,joint))
    end
    return p
end

local function spot(mat,pos,w,h,col)
    render.SetMaterial(mat)
    render.DrawSprite(pos,w,h,col)
end
local function beam(mat,a,b,w,col,x)
    render.SetMaterial(mat)
    render.DrawBeam(a,b,w,x or 0,(x or 0)+1,col)
end
local function vertex(p,u,v,col)
    mesh.Position(p)
    mesh.TexCoord(0,u,v)
    mesh.Color(col.r,col.g,col.b,col.a)
    mesh.AdvanceVertex()
end
local function plane(mat,p,axis,w,h,col,spin)
    render.SetMaterial(mat)
    render.DrawQuadEasy(p,axis,w,h,col,spin)
    render.DrawQuadEasy(p,-axis,w,h,col,-spin)
end

local borders={0,.16,.84,1}
local mirrored={0,.08,.5,.92,1}
local function soft(mat,pos,w,h,col,u0,v0,u1,v1,fold)
    local clear=Color(col.r,col.g,col.b,0)
    local x=(fold==1 or fold==3) and mirrored or borders
    local y=(fold==2 or fold==3) and mirrored or borders
    local function point(i,j)
        local a,b=x[i],y[j]
        local u=x==mirrored and math.abs(2*a-1) or a
        local v=y==mirrored and math.abs(2*b-1) or b
        vertex(pos+w*(2*a-1)+h*(1-2*b),Lerp(u,u0,u1),Lerp(v,v0,v1),
            (i==1 or i==#x or j==1 or j==#y) and clear or col)
    end
    render.SetMaterial(mat)
    mesh.Begin(MATERIAL_QUADS,(#x-1)*(#y-1))
    for i=1,#x-1 do
        for j=1,#y-1 do
            point(i,j)
            point(i+1,j)
            point(i+1,j+1)
            point(i,j+1)
        end
    end
    mesh.End()
end

local function tile(m,p,w,h,col,t)
    local cell=m.cell
    if not cell then return end
    local offsets=cell[6]
    local shift=offsets[math.floor(t)%#offsets+1]
    soft(sheet(cell[1]),p,w,h,col,cell[2]+shift[1],cell[3]+shift[2],cell[4]+shift[1],cell[5]+shift[2],cell[7])
end
local function flare(m,p,size,col,t)
    local a=EyeAngles()
    tile(m,p,a:Right()*(size*.5),a:Up()*(size*.5),col,t)
end

local stages={}
local function stage(id,slot)
    if not stages[id] then stages[id]=include("ufe/asc_stages/"..id..".lua") end
    return stages[id][slot]
end

-- Coordinates for the wind-up live on hand/head/chest bones. The second
-- set of PSP curves is relative to the actual point of contact in GMod.
local function particles(rows,t,e,p,s,joint,axis,alpha,wheel)
    local view=EyeAngles()
    local side,up=view:Right(),view:Up()
    local direction=axis:Angle()
    local left,vertical=-direction:Right(),direction:Up()
    for _,row in ipairs(rows) do
        local keys=row[4]
        if t>=keys[1][1] and t<keys[#keys][1] then
            local j=2
            while keys[j][1]<t do j=j+1 end
            local a,b=keys[j-1],keys[j]
            local u=(t-a[1])/(b[1]-a[1])
            local x,y,z=Lerp(u,a[2],b[2]),Lerp(u,a[3],b[3]),Lerp(u,a[4],b[4])
            local point
            if row[2]==-1 then point=p+(axis*x+left*y+vertical*z)*s
            else point=joint(e,row[2],p,Vector(x,y,z)) end
            local ang=math.rad(Lerp(u,a[7],b[7]))
            local co,si=math.cos(ang),math.sin(ang)
            local w=(side*co+up*si)*Lerp(u,a[5],b[5])*(s*.5)
            local h=(up*co-side*si)*Lerp(u,a[6],b[6])*(s*.5)
            local uv=row[3]
            local tile=uv[6] and uv[6][math.floor(t-keys[1][1])+1]
            local dx,dy=tile and tile[1] or a[9],tile and tile[2] or a[10]
            local color=Color(255,255,255,alpha*Lerp(u,a[8],b[8])*math.min(1,(keys[#keys][1]-t)*.5))
            if wheel then
                wheel(point,axis,(w:Length()+h:Length())*.61,math.deg(ang),color,function(x,y)
                    soft(sheet(row[1]),point,x,y,color,uv[1]+dx,uv[2]+dy,uv[3]+dx,uv[4]+dy,uv[5])
                end)
            else
                soft(sheet(row[1]),point,w,h,color,uv[1]+dx,uv[2]+dy,uv[3]+dx,uv[4]+dy,uv[5])
            end
        end
    end
end

local function edge(piece,pos,axis,right,up,s,t,second)
    local x=right*s
    local y=up*(s*math.cos(t))+axis*(s*math.sin(t))
    local z=axis*(s*math.cos(t))-up*(s*math.sin(t))
    local points={}
    for i,v in ipairs(piece[2]) do
        local p=pos+x*v[1]+y*v[2]+z*v[3]
        if second and v[6]>0 then
            local q=second[1]+second[2]*v[1]+second[3]*v[2]+second[4]*v[3]
            p=LerpVector(v[6],p,q)
        end
        points[i]=p
    end
    local name=piece[1]
    if not materials[name] then
        materials[name]=CreateMaterial("ufe_asc_"..name:match("/(.+)$"),"UnlitGeneric",{
            ["$basetexture"]="ufe/"..name,["$nocull"]="1",["$vertexcolor"]="1"
        })
    end
    render.SetMaterial(materials[name])
    mesh.Begin(MATERIAL_TRIANGLES,#piece[3])
    for _,tri in ipairs(piece[3]) do
        for _,i in ipairs(tri) do
            local v=piece[2][i]
            vertex(points[i],v[4],v[5],color_white)
        end
    end
    mesh.End()
end

local function held(e,cues,t,s)
    local grip=cues.grip
    local keys=grip[2]
    if t<keys[1][1] or t>=keys[#keys][1]+1 then return end
    local idx=e:LookupBone(string.format("track_%03d",grip[1]))
    local mat=idx and e:GetBoneMatrix(idx)
    if not mat then return end
    local j=2
    while j<#keys and keys[j][1]<t do j=j+1 end
    local a,b=keys[j-1],keys[j]
    local u=math.min(1,(t-a[1])/(b[1]-a[1]))
    local function sample(i)
        return Vector(Lerp(u,a[i],b[i]),Lerp(u,a[i+1],b[i+1]),Lerp(u,a[i+2],b[i+2]))
    end
    local root=mat:GetTranslation()
    local function dir(i) return (mat*sample(i)-root)/s end
    local p=mat*sample(2)
    local contact=p
    if cues.sword then
        local tip=p+dir(11)*122*s
        contact=LerpVector(.78,p,tip)
        local side=(tip-p):Cross(EyePos()-p):GetNormalized()*(6*s)
        local uv=cues.sword
        render.SetMaterial(sheet(uv[1]))
        mesh.Begin(MATERIAL_QUADS,1)
        vertex(p-side,uv[2],uv[3],color_white)
        vertex(p+side,uv[2],uv[5],color_white)
        vertex(tip+side,uv[4],uv[5],color_white)
        vertex(tip-side,uv[4],uv[3],color_white)
        mesh.End()
        beam(core,p,tip,4*s,Color(255,255,255,148))
    else
        local second
        if a[14] then second={mat*sample(14),dir(17)*s,dir(20)*s,dir(23)*s} end
        edge(cues.prop,p,dir(11),dir(5),dir(8),s,0,second)
        if second then contact=second[1] end
    end
    return contact
end

local function double(v,track,t,s)
    if t<track[1] or t>=track[2] then return end
    local e=v.ent
    if not IsValid(v.model) then
        v.model=ClientsideModel(e:GetModel(),RENDERGROUP_TRANSLUCENT)
        if not IsValid(v.model) then return end
        v.model:SetNoDraw(true)
        v.model:DrawShadow(false)
        v.model:ResetSequence("a951")
        v.model:SetPlaybackRate(0)
    end
    local m=v.model
    local fade=math.Clamp(math.min(t-track[1],track[2]-t)/11,0,1)
    local p=e:GetPos()+e:GetUFEDisplacement()
    local side=-e:GetRight()*s*(152*fade)
    local tr=util.TraceHull({start=p,endpos=p+side,mins=Vector(-36,-36,8)*s,maxs=Vector(36,36,162)*s,
        filter={e,v.target},mask=MASK_SOLID_BRUSHONLY})
    if tr.StartSolid or tr.Fraction<.35 then return end
    m:SetPos(tr.HitPos)
    local facing=e:GetAngles()
    if IsValid(v.target) then
        local dir=v.target:GetPos()-tr.HitPos
        facing=Angle(0,dir:Angle().y,0)
    end
    m:SetAngles(facing)
    m:SetCycle(t/track[3])
    if m:GetModelScale()~=s then m:SetModelScale(s,0) end
    m:SetupBones()
    local blend=render.GetBlend()
    render.SetBlend(blend*.84*fade)
    m:DrawModel()
    render.SetBlend(blend)
end

local function laser(m,a,b,s,t,c,fade)
    local d=b-a
    local tangent=d:Cross(EyePos()-a)
    if tangent:LengthSqr()<.001 then return end
    tangent:Normalize()
    local w=s*(.96+.04*math.sin(t*1.7))*fade
    local r=m.beam
    local base=(r and math.Clamp(r[1][2]*.68,18,52) or 25)*w
    beam(field,a,b,base*2,Color(c.r,c.g,c.b,(r and 106 or 173)*fade))
    if r then
        for _,layer in ipairs(r) do
            local scroll=layer[6]
            local shift=scroll[math.floor(t)%#scroll+1]
            local width=tangent*(layer[2]*w)
            local vertices={}
            for i,v in ipairs(layer[4]) do
                vertices[i]=a+d*v[1]+width*v[2]
            end
            render.SetMaterial(sheet(layer[1]))
            mesh.Begin(MATERIAL_TRIANGLES,#layer[5])
            for _,tri in ipairs(layer[5]) do
                for _,i in ipairs(tri) do
                    local v=layer[4][i]
                    mesh.Position(vertices[i])
                    mesh.TexCoord(0,v[3]+shift[1],v[4]+shift[2])
                    mesh.Color(v[5],v[6],v[7],v[8]*layer[3]*fade/255)
                    mesh.AdvanceVertex()
                end
            end
            mesh.End()
        end
    else
        local mode=m.kind
        if mode=="electric" then
            local count=math.Clamp(math.ceil(d:Length()/math.max(1,s*34)),4,24)
            local endPoint=a
            for i=1,count do
                local jitter=math.sin(i*71+math.floor(t)*29)
                local p=a+d*(i/count)+tangent*(i==count and 0 or jitter*w*15)
                beam(field,endPoint,p,18*w,c)
                beam(core,endPoint,p,5*w,color_white)
                endPoint=p
            end
        else
            local axis=d:GetNormalized()
            local count=mode=="wave" and 5 or 9
            for i=1,count do
                local u=(i/count+t*.095)%1
                local p=a+d*u
                local size=(mode=="wave" and 44+u*104 or 36+u*15)*w
                local tint=Color(c.r,c.g,c.b,175*math.min(1,(1-u)*4)*fade)
                if mode=="wave" then plane(shock,p,axis,size,size,tint,180*u)
                else spot(glow,p,size,size,tint) end
            end
        end
    end
    beam(core,a,b,base*(r and .32 or .48),Color(255,255,255,(r and 106 or 184)*fade))
end

local function breath(m,a,b,s,t,c,fade)
    local d=b-a
    local ang=d:Angle()
    local right,up=ang:Right(),ang:Up()
    for i=1,16 do
        local u=(t*.073+i/16)%1
        local size=(27+u*58)*s
        local p=a+d*u+(right*math.cos(i*9)+up*math.sin(i*7))*u*size*.29
        local alpha=math.min(1,(1-u)*6)*fade
        spot(glow,p,size,size,Color(c.r,c.g,c.b,157*alpha))
        flare(m,p,size*1.32,Color(255,255,255,222*alpha),t+i*3)
    end
end

local function contact(v,origin,dest)
    if v.clash or v.shieldT or not IsValid(v.target) then return dest end
    local tr=util.TraceLine({start=origin,endpos=dest,filter=v.ent,mask=MASK_SHOT})
    if tr.Entity~=v.target or tr.StartSolid then return dest end
    return tr.HitPos
end

local function projectiles(v,m,origin,dest,s,dt,c,key,light,piece,wheel,joint)
    v.starts=v.starts or {}
    v.ends=v.ends or {}
    for i=1,v.volley and #v.volley or 1 do
        local age=dt-(v.volley and v.volley[i] or 0)
        if age<0 then break end
        if not v.starts[i] then
            local p=i==1 and (v.grasp or v.ignite) or origin
            if m.extra and i>1 and (v.fx~="asc_513" or i>2) then
                p=other(v,m,1,origin,joint)
            end
            local goal=dest
            if v.volley and not v.shieldT and IsValid(v.target) then
                goal=rayClock.volleyGoal(v.ent:WorldSpaceCenter(),dest,v.target:WorldSpaceCenter(),s)
            end
            local tr=util.TraceLine({start=p,endpos=goal,filter={v.ent,v.target},mask=MASK_SOLID})
            v.ends[i]=contact(v,p,tr.HitPos)
            v.starts[i],v.ends[i]=rayClock.launchPoint(v,p,v.ends[i])
        end
        local a,b=v.starts[i],v.ends[i]
        local u=math.Clamp(age/v.travel,0,1)
        local axis=(b-a):GetNormalized()
        local ang=axis:Angle()
        local right,up=ang:Right(),ang:Up()
        local p=LerpVector(u,a,b)
        local t=age*30*v.rate
        local w=(v.volley and 28 or 51)*s
        if u<1 and a==b then
            spot(glow,p,w*1.8,w*1.8,c)
        elseif u<1 and wheel then
            wheel(p,axis,76*s,t*22,c,function(x,y) tile(m,p,x,y,color_white,t) end)
        elseif u<1 then
            local tail=LerpVector(math.max(0,u-.35),a,b)
            render.SetMaterial(field)
            render.StartBeam(3)
            render.AddBeam(tail,w*.06,0,Color(c.r,c.g,c.b,0))
            render.AddBeam(LerpVector(.68,tail,p),w*.58,.68,Color(c.r,c.g,c.b,176))
            render.AddBeam(p,w*.91,1,c)
            render.EndBeam()
            spot(glow,p,w*1.8,w*1.8,c)
            if piece then
                local spin=v.style=="disc" and v.def.psp~=12 and t*.66 or 0
                edge(piece,p,axis,right,up,s,spin)
            elseif m.blade then
                edge(blades[v.def.psp][i],p,axis,right,up,s,t*.66)
            elseif v.style=="disc" then
                local side=(right+up*.36):GetNormalized()
                local co,si=math.cos(t*.58),math.sin(t*.58)
                tile(m,p,(side*co+axis*si)*w,(axis*co-side*si)*w,color_white,t)
                plane(shock,p,up-right*.36,w*1.37,w*1.37,Color(c.r,c.g,c.b,120),t*34)
            else
                flare(m,p,w*1.65,color_white,t)
                spot(glow,p,w*.61,w*.61,color_white)
            end
        else
            local fade=1-(age-v.travel)*v.rate*4
            if fade>0 then spot(glow,b,w*3,w*3,Color(c.r,c.g,c.b,170*fade)) end
        end
        if i==1 and u<1 then light(p,c,w*4,key,1.4) end
    end
end

local function draw(v,origin,dest,seconds,key,light,joint,drawWheel)
    local wheel=v.fx=="asc_3" and drawWheel
    local e=v.ent
    local m=effects[v.def.psp][v.num]
    if not m then return end
    local rgb=m.color
    local c=Color(rgb[1],rgb[2],rgb[3])
    local s=e:GetModelScale()
    local dt=seconds-v.fire
    local t=dt*30*v.rate
    local axis=dest==origin and e:GetForward() or (dest-origin):GetNormalized()
    local fade=math.Clamp((v.duration-seconds)*v.rate*6,0,1)
    local cues=stage(v.def.psp,v.num)
    -- Props follow the rendered animation, including pauses. Detached
    -- projectiles keep their own travel time on the network clock.
    local frame=e:GetCycle()*v.length*v.rate*30
    if cues.double then double(v,cues.double,frame,s) end
    if cues.grip and (v.style~="disc" or t<0) then
        local center=held(e,cues,frame,s)
        if center and (t<0 or v.style=="rush") then
            origin=center
            if v.style=="disc" then v.grasp=center end
        end
    end
    if t<17 and (t<0 or v.style~="shot" and v.style~="disc") then
        particles(cues.charge,frame,e,origin,s,joint,axis,.75*fade,wheel)
    end
    if t<0 then
        if v.fx=="asc_154" or v.fx=="asc_172" then
            local strong=v.fx=="asc_172"
            local a=math.Clamp((frame-(strong and 26 or 76))/8,0,1)
            local w=(strong and 42 or 30)*s*a*(1+.05*math.sin(frame))
            if a>0 then
                local p=origin
                if strong and frame<65 then
                    local other=joint(e,18,p,Vector(0,-17,0))
                    p=LerpVector(math.Clamp((65-frame)/20,0,.5),p,other)
                end
                spot(glow,p,w*1.9,w*1.9,c)
                spot(glow,p,w*.82,w*.82,color_white)
                light(p,c,97*s*a,key,.75)
            end
        end
        local charge=math.Clamp(1+t/math.min(34,m.frame),0,1)
        if charge>0 and not wheel and (v.style~="rush" or cues.grip) then
            local w=(25+54*charge)*s*(1+.065*math.cos(t))
            spot(glow,origin,w,w,Color(c.r,c.g,c.b,212*charge))
            if #cues.charge==0 then spot(glow,origin,w*.63,w*.63,Color(255,255,255,187*charge)) end
            plane(shock,origin,axis,w*1.52,w*1.52,Color(c.r,c.g,c.b,106*charge),t*8)
            if m.extra and (v.style=="ray" or v.volley and v.fx~="asc_513") then
                for i=1,#m.extra do
                    local q=other(v,m,i,origin,joint)
                    spot(glow,q,w,w,Color(c.r,c.g,c.b,212*charge))
                end
            end
            light(origin,c,148*s*charge,key,.95)
        end
        return
    end
    if t<7 and not wheel then
        local u=t/7
        local w=s*(23+139*math.sqrt(u))
        plane(shock,origin+axis*(u*36*s),axis,w,w,Color(c.r,c.g,c.b,188*(1-u)^2),u*34)
        spot(glow,origin,144*s,144*s,Color(c.r,c.g,c.b,233*(1-u)))
    end
    if v.style=="rush" then
        for i,at in ipairs(v.contacts or {0}) do
            local f=t-at*30*v.rate
            if f>=0 and f<10 then
                local tip=i>1 and m.extra and other(v,m,i-1,origin,joint) or origin
                local w=s*(67+f*8)
                flare(m,tip,w,Color(255,255,255,196*(1-f/10)),t)
                beam(field,tip-axis*76*s,tip,24*s,Color(c.r,c.g,c.b,216*(1-f/10)))
            end
        end
        return
    end
    if v.style=="ray" or v.style=="arc" then
        local endpos=contact(v,origin,dest)
        local step=math.Clamp(dt/v.travel,0,1)
        local p=LerpVector(step,origin,endpos)
        local width=m.extra and s*.62 or s
        local size=(108+5*math.sin(t*1.9))*width*fade
        if v.style=="ray" then
            laser(m,origin,p,width,t,c,fade)
            for i=1,m.extra and #m.extra or 0 do
                local q=other(v,m,i,origin,joint)
                q=rayClock.launchPoint(v,q,endpos)
                laser(m,q,LerpVector(step,q,endpos),width,t,c,fade)
                spot(glow,q,size,size,c)
                spot(glow,q,size*.55,size*.55,color_white)
            end
        else breath(m,origin,p,s,t,c,fade) end
        v.contact=endpos
        spot(glow,origin,size,size,c)
        spot(glow,origin,size*.55,size*.55,color_white)
        spot(glow,p,size*1.6,size*1.6,c)
        if step>=1 then
            local u=(t%6)/6
            plane(shock,p,axis,size*(.46+u),size*(.46+u),Color(c.r,c.g,c.b,125*(1-u)),t*18)
            spot(glow,p,size*.72,size*.72,color_white)
        end
        light(origin,c,s*182*fade,key,1.5)
        light(p,c,s*225*fade,key+5200,1.68)
    else
        projectiles(v,m,origin,dest,s,dt,c,key,light,cues.prop,wheel,joint)
    end
end

local function impact(v,t)
    if v.code~=3 then return end
    local m=effects[v.def.psp][v.slot]
    if not m then return end
    v.hitColor=m.color
    local cues=stage(v.def.psp,v.slot)
    particles(cues.impact,t*27,v.ent,v.origin,math.min(v.scale,v.size),nil,v.axis or vector_up,.64*(1-t*t))
end
return {muzzle=muzzle,drawPower=draw,drawImpact=impact}
