-- The original assets supply the sprites. Beam masks scroll along one straight axis.
return function(getmat,beam,sprite,light,joint,rayClock)
local effects={}
local tint={
    spec={60,158,255}, wide={255,160,59}, zeperion={136,100,255},
    strium={89,225,255}, cosmic={253,181,69}, meta={123,166,255},
    mebium={255,135,35}, invasion={239,51,118}, double={255,80,56},
    solgent={40,192,255}, revolium={78,125,255}, quantum={75,194,255},
    agul={50,100,255}, photon={255,48,30}, crusher={39,121,255},
    stream={255,84,52}, emerium={44,255,131}, fake={255,49,75},
    cosmium={244,177,62}, moon={249,189,64},
    justice={255,86,38}, leo={71,180,255}, sparkred={253,72,52},
    gold={255,176,50}, dark={163,48,255}, chaos={235,34,121},
    horn={136,255,30}, pierce={184,50,249}, sonic={255,90,17},
    saber={70,130,255}, claw={255,55,148}, shrink={60,235,183},
    key={255,187,63}, counter={255,151,40}, mefi={255,224,105},
    ice={103,218,255}, mist={157,201,255}, water={63,176,255},
    flame={255,95,12}, lava={255,70,8}, ghost={141,70,255},
    redice={250,38,48}, flash={255,208,78}, volts={140,191,255},
    cannon={117,172,255}, zolbig={255,108,16}, zolsmall={255,158,33}, barrage={158,95,255}, gatling={255,175,63}, duo={247,157,68},
    inferno={255,64,14}, rain={252,71,150}, storm={106,179,255}, miasma={124,64,231},
    delacium={251,92,33}, runboldt={77,173,255}, garnate={248,99,38},
    saw={71,178,255}, vertical={124,200,255}, guillotine={242,178,62},
    wave={255,197,82}, zetfinal={255,235,135}, fireball={255,86,15}, dynamite={255,106,28}, sun={255,156,36},
    arrow={255,177,30}, diamond={82,209,255}, rubble={255,207,113}, haze={111,59,145},
    meteor={255,113,28}, magma={255,99,17}, wraith={142,60,251}, vortex={159,66,248},
    warp={120,55,241}, levitate={60,190,252}, debris={147,125,253}, gravity={202,104,255},
    ruin={255,93,105}, mines={235,113,245}, mimic={114,238,240}, supreme={255,191,69},
    kick={255,143,29}, blade={115,209,255}, sabre={74,168,255}, nunchaku={253,174,84},
    eye={255,249,159}, dart={70,224,255}, shuriken={255,44,31},
    destroy={249,121,57}, twinArrow={162,216,255}, timer={175,196,255},
    bolt={99,201,255}, coil={125,190,255}, uppercut={255,120,37}, chop={111,193,253}
}
local rainbow={timer=true,strium=true,meta=true,cosmic=true,duo=true}
local jet={water=true,ice=true,mist=true,flame=true,ghost=true}
local narrow={eye=true,double=true,emerium=true,fake=true,pulse=true,saber=true,cannon=true,slash=true,barrage=true}
function effects.color(v,base)
    local layer=v.layer
    if layer then return Color(layer[4],layer[5],layer[6]) end
    local rgb=tint[v.fx]
    if not rgb then return base end
    return Color(rgb[1],rgb[2],rgb[3])
end

-- Source poses separate the hands before they form the firing stance.
function effects.charge(v,origin,left,col)
    local fx,e=v.fx,v.ent
    local s=e:GetModelScale()
    local amount=math.Clamp((2.3-left)*2,0,1)
    if fx=="dynamite" then
        if v.rushStart then amount=math.max(amount,math.Clamp(((v.fire-v.rushStart)*v.rate-left)*4,0,1)) end
        for i=1,8 do
            local a=i*2.4-left*6
            local rise=(i/8-left*1.3)%1
            local at=origin+Vector(math.cos(a)*43,math.sin(a)*43,(rise-.5)*185)*s
            sprite("blaze_"..math.floor(rise*12),at,96*s,142*s,Color(255,244,212,228*amount))
        end
    end
    if fx=="photon" or fx=="crusher" then
        local hand=joint(e,22,origin,Vector(0,-19,0))
        if fx=="photon" then hand=(hand+joint(e,18,hand,Vector(0,-19,0)))*.5 end
        return LerpVector(math.Clamp((left-.21)*6,0,1),origin,hand)
    end
    if fx~="zeperion" and fx~="strium" and fx~="meta" then return origin end
    local a=joint(e,18,origin,Vector(0,-23,0))
    local b=joint(e,22,origin,Vector(0,-23,0))
    local glow=amount*math.Clamp((left-.18)*3,0,1)
    local w=42*s*glow
    sprite("glow",a,w,w,col)
    sprite("glow",b,w,w,col)
    if fx=="zeperion" and a:Distance(b)>86*s and math.abs(a.z-b.z)<33*s then
        local edge=Color(182,134,255,218*glow)
        beam("beam_field",a,b,3.8*s,edge)
        beam("beam_core",a,b,1.35*s,Color(243,230,255,204*glow))
        local t=left*3.9%1
        for i=1,7 do
            local at=LerpVector((t+i)/9,a,b)
            sprite("glow",at,19*s,13*s,edge)
        end
    end
    return LerpVector(glow,origin,(a+b)*.5)
end

local area={rain=true,storm=true,miasma=true,inferno=true,dynamite=true}
function effects.area(v,origin,dest,since,fade,col,key)
    local fx=v.fx
    if not area[fx] then return false end
    local s=v.ent:GetModelScale()
    local up=Vector(0,0,1)
    local age=(since-v.travel)*v.rate
    local progress=v.travel==0 and 1 or math.Clamp(since/v.travel,0,1)
    local white=Color(255,249,238,228*fade)
    local size=fade*s
    if fx=="rain" then
        if not v.ceiling then
            local tr=util.TraceLine({start=dest,endpos=dest+up*480*s,filter={v.ent,v.target},mask=MASK_SOLID})
            v.ceiling=tr.HitPos.z-dest.z
        end
        for i=0,9 do
            local a=i*2.4
            local r=i==0 and 0 or 60+i*9
            local p=dest+Vector(math.cos(a)*r,math.sin(a)*r,-87)*s
            local t=math.Clamp((age+.38-((i*3)%7)*.034)*2.85,0,1)
            local top=p+up*(v.ceiling+87*s)
            local tip=LerpVector(t,top,p)
            if t>0 then
                beam("beam_field",top,tip,45*size,col)
                beam("beam_core",top,tip,9*size,white)
                sprite("spark_waro",tip,90*size,90*size,col)
            end
        end
    elseif fx=="storm" then
        local tip=LerpVector(progress,origin,dest)
        beam("beam_field",origin,tip,68*size,col)
        beam("fe3_zof_3_ef",origin,tip,47*size,white)
        for i=1,6 do
            local a=i*2.4+math.floor(age*12)*.28
            local p=tip+Vector(math.cos(a)*123,math.sin(a)*123,i%2==0 and 105 or -102)*s*progress
            beam("bolt_"..((math.floor(age*23)+i)%8),tip,p,74*size,white)
        end
    elseif fx=="miasma" then
        for i=1,15 do
            local t=math.Clamp(progress*1.4-i*.029,0,1)
            local a=i*2.4+age
            local pt=LerpVector(t,v.ignite,dest)+Vector(math.cos(a),math.sin(a),math.sin(a*2))*(30+t*75)*s
            local w=(70+85*t)*size
            sprite("beam_mist_"..i%4,pt,w,w,Color(110,72,150,184*fade))
            sprite("glow",pt,w*.82,w*.8,Color(130,48,224,96*fade))
        end
    else
        local bomb=fx=="dynamite"
        local amp=bomb and 1 or math.Clamp((age+.42)*3.5,0,1)
        for i=0,10 do
            local a=i*2.4+since*v.rate
            local rise=(i/11+age*1.35)%1
            local r=(i%3)*57*amp
            local p=dest+Vector(r*math.cos(a),r*math.sin(a),rise*(bomb and 168 or 280)-82)*s
            local w=(bomb and 157 or 143)*size*amp
            sprite("blaze_"..math.floor(rise*12),p,w,w*(bomb and 1.16 or 1.9),white)
            sprite("glow",p,w*.98,w*1.7,Color(255,60,7,151*fade))
            if i%2==0 then
                sprite("boom_"..math.floor(2+4*rise),p,w,w*(bomb and 1 or 1.6),Color(255,172,75,155*fade))
            end
        end
        if bomb then
            local w=(130+math.max(0,age)*550)*size
            sprite("glow",dest,w*1.5,w*1.5,col)
            sprite("wave_"..v.pal,dest,w,w,white)
        end
    end
    light(dest,col,(118+132*progress)*size,key+4096)
    return true
end

local function flow(name,a,b,width,start,extent,col)
    render.SetMaterial(getmat(name))
    render.DrawBeam(a,b,width,start,start+extent,col)
end

local function plume(v,a,b,phase,s,col,fade)
    local fire=v.fx=="flame" or v.fx=="ghost"
    local reach=math.Clamp(a:Distance(b)/(380*s),.12,1)
    local breath=v.fx=="flame" or v.fx=="ice"
    local side=v.ent:GetRight()
    local count=14
    if breath then
        -- Overlap the rolling clouds even on a long shot. The narrow core
        -- stays on the traced axis and stops at the advancing front.
        count=math.Clamp(math.ceil(a:Distance(b)/(21*s)),9,32)
        beam("beam_field",a,b,(fire and 30 or 23)*s,Color(col.r,col.g,col.b,170*fade))
    end
    for i=0,count-1 do
        local t=(phase*1.7+i/count)%1
        local p=LerpVector(t,a,b)
        local w=((breath and 38 or 20)+t*(fire and 112 or 84)*reach)*s
        local angle=i*2.4+phase*3
        p=p+(side*math.cos(angle)+Vector(0,0,math.sin(angle)))*w*.115
        local alpha=fade*(1-t*t)
        if v.fx=="flame" then
            p.z=p.z+w*t*.27
            sprite("beam_mist_"..i%4,p,w*1.44,w*1.52,Color(255,89,8,224*alpha))
        elseif v.fx=="ice" then
            p.z=p.z-w*t*.21
            sprite("beam_mist_"..i%4,p,w*1.68,w*1.55,Color(151,216,255,235*alpha))
            local edge=p+(side*math.sin(angle*2)+Vector(0,0,math.cos(angle)))*w*.34
            beam("ray",edge,edge+(b-a)*.036,2*s,Color(205,245,255,218*alpha))
        end
        if v.fx=="ghost" then
            local idx=math.floor(t*11)
            sprite("blaze_"..idx,p,w*1.35,w*1.35,Color(255,235,197,232*alpha))
        elseif not fire and (not breath or i%2==0) then
            sprite("splash_"..i%4,p,w,w,Color(171,222,255,166*alpha))
        end
        if not breath then sprite("glow",p,w*1.26,w*1.26,Color(col.r,col.g,col.b,129*alpha)) end
    end
    if v.fx=="flame" then
        -- Draw the hot centre after the smoke, or the next puff masks it.
        render.SetMaterial(getmat("beam_field"))
        render.StartBeam(15)
        for i=0,14 do
            local t=i/14
            local p=LerpVector(t,a,b)
            local w=(23+82*t*reach)*s
            p.z=p.z+w*math.sin(math.pi*t)*(.15+.12*math.sin(22*t-phase*16))
            render.AddBeam(p,w,t*3-phase*4,Color(255,213,78,225*fade))
        end
        render.EndBeam()
        for i=0,count-1 do
            local t=(phase*1.7+i/count)%1
            local p=LerpVector(t,a,b)
            local w=(32+85*t*reach)*s
            local lift=.18+.2*math.sin(i*2.4+phase*5)
            p.z=p.z+w*t*lift
            local alpha=fade*(1-t*t*.8)
            sprite("blaze_"..math.floor(t*9),p,w*1.45,w*(1.45+lift),Color(255,253,219,250*alpha))
            sprite("glow",p,w,w,Color(255,181,42,168*alpha))
        end
    end
end

-- Keep the original beam's colour and animated core. Both layers share
-- the already traced endpoints, including when a prop intercepts the ray.
function effects.original(v,a,b,phase,col,fade,s)
    local layer=v.layer
    if not layer then return false end
    local w=layer[3]*s*fade
    local count=layer[2]
    local mat=getmat(layer[1])
    if count>1 then
        local fps=count<=3 and 18 or 48
        mat:SetInt("$frame",math.floor(phase*fps)%count)
    end
    beam("beam_field",a,b,w*1.62,Color(col.r,col.g,col.b,62*fade))
    render.SetMaterial(mat)
    local repeats=v.fx=="zetfinal" and a:Distance(b)/(365*s) or 1
    render.DrawBeam(a,b,w,0,repeats,Color(255,255,255,241*fade))
    return true
end

local function shaft(v,a,b,phase,width,col,fade,s)
    if a==b then return end
    local fx=v.fx
    if fx=="flame" or fx=="ice" then
        plume(v,a,b,phase,s,col,fade)
        return
    end
    if effects.original(v,a,b,phase,col,fade,s) then
        if jet[fx] then plume(v,a,b,phase,s,col,fade) end
        return
    end
    local span=math.Clamp(a:Distance(b)/(s*306),.04,6)
    local offset=-phase*3.15
    local halo=Color(col.r,col.g,col.b,161*fade)
    local white=Color(245,251,255,224*fade)
    beam("beam_field",a,b,width*2.45,halo)
    if rainbow[fx] then
        flow("beam_prism",a,b,width*1.32,offset,span,Color(255,255,255,245*fade))
    else
        beam("beam_core",a,b,width*.78,Color(col.r,col.g,col.b,170*fade))
    end
    flow("beam_threads",a,b,width,offset,span,Color(133+col.r*.47,139+col.g*.45,146+col.b*.42,249*fade))
    if fx=="spec" or fx=="wide" or fx=="zeperion" or fx=="meta" then
        flow("beam_threads",a,b,width*.88,offset*1.38,span*.5,white)
    end
    beam("beam_core",a,b,width*(fx=="spec" and .12 or .23),white)
    if fx=="volts" or fx=="counter" or fx=="mefi" then
        local side=math.floor(phase*16)%2==0
        beam(fx=="mefi" and "fer_mefi_ef_kousen" or "fe3_zof_3_ef",side and a or b,side and b or a,width*1.46,white)
    elseif jet[fx] then
        plume(v,a,b,phase,s,col,fade)
    end
end

function effects.paired(emitter)
    return emitter=="claws" or emitter=="palms" or emitter=="eyes" or emitter=="tail"
end

function effects.nozzle(v,side,base,nose)
    local e=v.ent
    local pair=v.def.castPoints and v.def.castPoints[v.num]
    if pair then
        local tip=pair[side<0 and 1 or 2] or pair[1]
        return joint(e,tip[1],base,Vector(tip[2],tip[3],tip[4]))
    end
    if v.def.g=="fe3" and v.def.n=="vaki" then
        if nose or v.emitter=="nostrils" then
            return joint(e,30,base,side<0 and Vector(0,-5.3,52.9) or Vector(0,1.1,50.36))
        end
        return joint(e,side<0 and 18 or 22,base,Vector(-2.34,-59.82,side<0 and .19 or -.19))
    end
    -- The cannon tips are separate from the wrists on both Rebirth rigs.
    if v.fx=="cannon" then
        if v.def.n=="cwaro" then
            return joint(e,side<0 and "extra_021" or "extra_042",base,Vector(-2.72,-75.96,0))
        end
        return joint(e,side<0 and "extra_021" or "extra_041",base,Vector(3.47,-39.13,0))
    end
    if v.emitter=="eyes" then
        if v.def.n=="kj" then return joint(e,10,base,Vector(side*10.9,72.2,16.7)) end
        return joint(e,14,base,Vector(side*6.14,14.84,13.6))
    end
    local length=v.emitter=="claws" and 49 or v.def.n=="vaki" and 56 or 19
    return joint(e,side<0 and 18 or 22,base,Vector(0,-length,0))
end

function effects.bodySpark(v,seconds,key)
    local e=v.ent
    local s=e:GetModelScale()
    local time=(seconds-v.fire)*v.rate
    local alpha=math.Clamp(1+time*1.42,0,1)*math.Clamp((v.duration-seconds)*v.rate*5,0,1)
    if alpha<=0 then return end
    local core=joint(e,10,e:WorldSpaceCenter())
    local origin=joint(e,10,core,Vector(0,18,17))
    local width=s*alpha
    local c=Color(116,203,255,218*alpha)
    local flash=Color(250,243,174,230*alpha)
    sprite("glow",origin,93*width,93*width,c)
    if time>=0 then
        local phase=math.floor(time*20)
        for i,j in ipairs({5,8,14,18,22}) do
            local edge=joint(e,j,core)
            local mid=LerpVector(.54,origin,edge)
            mid=mid+e:GetRight()*(math.sin(phase*3+i)*24*s)+e:GetForward()*24*s
            beam("beam_threads",origin,mid,7*width,c)
            beam("beam_threads",mid,edge,6*width,flash)
            sprite("stars",edge,61*width,61*width,flash)
        end
        local radius=(73+113*((time*3)%1))*s
        render.SetMaterial(getmat("wave_"..v.pal))
        render.DrawQuadEasy(core+e:GetForward()*29*s,e:GetForward(),radius,radius,c,phase*11)
    end
    light(core,c,195*width,key,1.8*alpha)
end

function effects.orb(fx,at,w,phase,fade)
    local name=fx=="cannon" and "waro_orb" or "zol_fire"
    local count=fx=="cannon" and 8 or 3
    getmat(name):SetInt("$frame",math.floor(phase*28)%count)
    sprite(name,at,w,w,Color(255,255,255,255*fade))
end

function effects.draw(v,origin,tip,seconds,fade,col,key)
    local e=v.ent
    local s=e:GetModelScale()
    local since=seconds-v.fire-(v.second and v.volley[2] or 0)
    local phase=since*v.rate
    local fx=v.fx
    if fx=="wave" then
        -- A moving train of detached shots. Stop spawning before the
        -- recoil and let the last group travel to the traced endpoint.
        local span=v.duration-v.fire
        local axis=tip-origin
        local len=axis:Length()
        local trail=math.Clamp((since-span+v.travel)/v.travel,0,1)
        local start=origin+axis*trail
        local head=math.max(1,since/v.travel)
        local pitch=562*s
        flow("zet_wave",start,tip,35*s,(trail-head)*len/pitch,(1-trail)*len/pitch,Color(255,255,255,255*fade))
        if trail==0 then
            local radius=(59+6*math.sin(phase*72))*s
            sprite("zet_orb",origin,radius,radius,color_white)
            sprite("glow",origin,radius*1.35,radius*1.35,col)
        end
        if since>=v.travel then
            local w=(116+math.sin(phase*55)*23)*s*fade
            sprite("blaze_"..math.floor(phase*28)%12,tip,w,w,color_white)
            light(tip,col,w*1.7,key+4096,1.5)
        end
        return
    end
    if v.joint or fx=="pulse" or fx=="cannon" or fx=="double" or fx=="invasion" then
        local tail=math.Clamp((since/v.travel-.62)/.95,0,1)
        fade=fade*(1-tail*tail)
        if fade<=0 then return end
        origin=LerpVector(tail,origin,tip)
    end
    if fx=="cannon" then
        local delta=tip-origin
        if delta:LengthSqr()>(88*s)^2 then origin=tip-delta:GetNormalized()*(88*s) end
        effects.orb(fx,tip,(v.joint and 49 or 72)*s,phase,fade)
    end
    local width=v.joint and 11 or narrow[fx] and 16 or rainbow[fx] and 43 or fx=="spec" and 37 or 33
    if jet[fx] then width=13 end
    width=width*fade*s*(1+.042*math.sin(phase*72))
    local white=Color(244,251,255,232*fade)
    local size=(44+math.max(0,1-phase*6)*26)*s*fade
    if narrow[fx] then size=size*.72 end
    -- Shield contact can precede the normal ray lock. Follow its live point
    -- without overwriting the directions of an unblocked shot.
    local direction=not v.shieldT and v.axis or (tip-origin):GetNormalized()
    if direction:IsZero() then direction=e:GetForward() end
    if effects.paired(v.emitter) then
        local goal=v.shieldT and v.contact or v.goal or v.contact or tip
        local progress=v.shieldT and (goal==origin and 1 or math.Clamp(origin:Distance(tip)/origin:Distance(goal),0,1))
        for side=-1,1,2 do
            local p=effects.nozzle(v,side,origin)
            p=rayClock.launchPoint(v,p,goal)
            local last=tip
            if progress then
                last=LerpVector(progress,p,goal)
            elseif not v.clash then
                v.axes=v.axes or {}
                local axis=v.axes[side] or (goal-p):GetNormalized()
                v.axes[side]=axis
                last=p+axis*math.max(0,(tip-origin):Dot(direction))
            end
            local tr=util.TraceLine({start=p,endpos=last,filter={e,v.target},mask=MASK_SOLID})
            if tr.Hit then last=tr.HitPos end
            shaft(v,p,last,phase,width*(v.emitter=="eyes" and .36 or .57),col,fade,s)
            sprite("stars",p,size,size,white)
            sprite("glow",last,size*1.6,size*1.6,col)
        end
    else
        shaft(v,origin,tip,phase,width,col,fade,s)
        sprite("stars",origin,size*1.24,size*1.24,white)
        sprite("glow",origin,size*2,size*2,col)
    end
    sprite("glow",tip,size*2.65,size*2.65,col)
    sprite("spark_"..v.pal,tip,size*1.9,size*1.9,white)
    local age=(since-v.travel)*v.rate
    if age>=0 and age<.26 then
        local k=age/.26
        local w=(24+122*k)*s
        render.SetMaterial(getmat("wave_"..v.pal))
        render.DrawQuadEasy(tip,-direction,w,w,Color(209,232,255,190*(1-k)*fade),phase*80)
    end
    light(tip,col,184*fade*s,key+4096)
end
-- Freeze each launch separately so sweeping arms never curve a pulse.
function effects.flashOrigin(v,bone,origin)
    if bone==0 then return origin end
    if v.fx=="cannon" then return effects.nozzle(v,bone==18 and -1 or 1,origin) end
    return joint(v.ent,bone,origin,Vector(0,-22,0))
end

function effects.flashes(v,origin,dest,seconds,col,key)
    local e=v.ent
    local pose=e:GetCycle()
    for i,p in ipairs(v.flashes) do
        local age=seconds-p.fire
        if age<0 or pose<.999 and pose*v.length<p.fire then break end
        if age<1.57*v.travel then
            if not p.origin then
                p.origin=effects.flashOrigin(v,p.joint,origin)
                local tr=util.TraceLine({start=p.origin,endpos=dest,filter={e,v.target},mask=MASK_SOLID})
                p.goal=tr.HitPos
                p.origin,p.goal=rayClock.launchPoint(v,p.origin,p.goal)
                p.axis=p.origin==p.goal and e:GetForward() or (p.goal-p.origin):GetNormalized()
                p.ent,p.fx,p.rate,p.travel,p.pal=e,v.fx,v.rate,v.travel,v.pal
                p.layer=v.layer
            end
            local tip=LerpVector(math.min(1,age/v.travel),p.origin,p.goal)
            effects.draw(p,p.origin,tip,seconds,1,col,key)
            if v.fx=="twinArrow" and age<v.travel then
                local s=e:GetModelScale()
                for side=-1,1,2 do
                    local wing=tip+(-p.axis*34+Vector(0,0,18*side))*s
                    beam("beam_core",wing,tip,8*s,color_white)
                end
            end
        end
    end
end
return effects
end
