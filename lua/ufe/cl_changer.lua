return function(sw,weapon,device,arms)
local glow=Material("sprites/light_glow02_add")
local function ease(v)
    v=math.Clamp(v,0,1)
    return v*v*(3-2*v)
end
local function phase(w)
    local start=w:GetNWFloat("ufe_raise",0)
    local _,def,move=device(w)
    if start<=0 then return nil,move,def end
    local t=(CurTime()-start)/def.time
    if t>=0 and t<=1.09 then return math.min(t,1),move,def end
    return nil,move,def
end
local function limb(move,t)
    local path=arms[move]
    if path then
        local u=math.min(1,t*1.10)*(#path-1)
        local i=math.min(#path-1,math.floor(u)+1)
        local function sample(j)
            local a,b=path[i],path[i+1]
            return LerpVector(u+1-i,Vector(a[j],a[j+1],a[j+2]),Vector(b[j],b[j+1],b[j+2])):GetNormalized()
        end
        return sample(1),sample(4)
    end
    local w=ease((t-.28)*1.82)
    local a,b=Vector(.52,-.37,-.77),Vector(.26,.95,.14)
    if move=="call" then
        local arm=ease(t*2.8)
        local push=ease((t-.43)*2.4)
        return LerpVector(arm,a,Vector(.7+.27*push,-.18,-.69+.52*push)),
               LerpVector(arm,b,Vector(.23+.65*push,.78-.74*push,.59-.09*push))
    elseif move=="eyes" then
        return LerpVector(w,a,Vector(.65,-.18,-.74)),LerpVector(w,b,Vector(-.06,.42,.9))
    elseif move=="cross" then
        return LerpVector(w,a,Vector(.54,-.41,-.73)),LerpVector(w,b,Vector(.35,.76,.53))
    elseif move=="sweep" then
        local s=math.sin(w*math.pi)
        return Vector(.74-.5*w,-.65*s,.02+w-.81*(1-w)),Vector(.26+.26*s,.95-w-.66*s,.14+.8*w)
    end
    return LerpVector(w,a,Vector(.32,-.27,.91)),LerpVector(w,b,Vector(.23,.07,.97))
end
local worn
local posed={brace=true,touch=true,fist=true,bare=true,spark=true}
function sw:PreDrawViewModel(vm)
    local index,def,move=device(self)
    if posed[move] then
        vm:SetupBones()
        worn(vm,phase(self) or 0,move,true,def)
    end
    if vm:GetBodygroup(0)~=index then vm:SetBodygroup(0,index) end
end
function sw:GetViewModelPosition(pos,ang)
    local t,move=phase(self)
    if not t or posed[move] then return pos,ang end
    local a,b=limb(move,t)
    local u=ease(t*5)
    -- Keep the raised lens visible even when the world hand passes the head.
    local vertical=math.Clamp((a.z+b.z)*2.4+1.5,-3.6,5)
    local across=math.Clamp(-4.3-(a.y+b.y)*4,-9,1.6)
    if move=="eyes" then
        local fit=ease((t-.19)*1.72)
        across=Lerp(fit,across,-8)
        vertical=Lerp(fit,vertical,2.8)
    elseif move=="badge" then
        across=-6.5
        vertical=6.8-2.6*ease((t-.6)*2.8)
    elseif move=="brush" then
        local fit=ease((t-.08)*3.4)*(1-ease((t-.59)*3.8))
        across=Lerp(fit,across,-7.8+1.65*math.sin(32*t))
        vertical=Lerp(fit,vertical,-1.1)
    elseif move=="cross" then
        across=-6.8+math.sin(t*math.pi*2)*1.05
        vertical=.35-2.2*math.sin(t*math.pi)
    end
    local shifted=pos+(ang:Right()*across+ang:Up()*vertical+ang:Forward()*(a.x+b.x-1))*u
    local roll=(move=="eyes" and 12 or -9*(a.y+b.y))*u
    local rotated=Angle(ang.p,ang.y,ang.r)
    rotated:RotateAroundAxis(ang:Forward(),roll)
    return shifted,rotated
end
local function shine(ent,t,def)
    if def.open and t<.46 then return end
    local i=ent:LookupBone("ValveBiped.Bip01_"..(def.bone or "R_Hand"))
    local m=i and ent:GetBoneMatrix(i)
    if not m then return end
    local q,rgb=def.light,def.rgb
    local point=m*Vector(q[1],q[2],q[3])
    point=point+(EyePos()-point):GetNormalized()*1.5
    local size=def.move=="eyes" and .45+8*ease((t-.82)*5) or 2+2*t+11*ease((t-.65)*3.4)
    render.SetMaterial(glow)
    render.DrawSprite(point,size,size,Color(rgb[1],rgb[2],rgb[3],225*ease(t*3)))
    render.DrawSprite(point,size*.32,size*.32,color_white)
end
function sw:PostDrawViewModel(vm)
    local t,_,def=phase(self)
    if t then shine(vm,t,def) end
end

-- Rotate whole bone subtrees, never stretch an arm or write persistent
-- manipulations to the player. Models without a ValveBiped arm keep their pose.
local grip=Matrix()
grip:SetAngles(Vector(-.002,.984,.182):AngleEx(Vector(.37,.17,-.91)))
grip=grip:GetInverse()
local function bones(p,side)
    local ids,mats={},{}
    for i,suffix in ipairs({"UpperArm","Forearm","Hand"}) do
        local id=p:LookupBone("ValveBiped.Bip01_"..side.."_"..suffix)
        if not id then return end
        ids[i],mats[i]=id,p:GetBoneMatrix(id)
        if not mats[i] then return end
    end
    return ids,mats
end
local function solve(mats,target,bend)
    local shoulder=mats[1]:GetTranslation()
    local elbow=mats[2]:GetTranslation()
    local r=shoulder:Distance(elbow)
    local s=elbow:Distance(mats[3]:GetTranslation())
    local reach=target-shoulder
    local dist=math.Clamp(reach:Length(),math.abs(r-s)+.01,r+s-.01)
    local dir=reach:GetNormalized()
    bend=(bend-dir*dir:Dot(bend)):GetNormalized()
    local along=(r*r-s*s+dist*dist)/(2*dist)
    local joint=dir*along+bend*math.sqrt(math.max(0,r*r-along*along))
    return joint:GetNormalized(),(dir*dist-joint):GetNormalized()
end
local function point(p,ids,mats,a,b,wrist,normal)
    local function swing(id,delta)
        local m=p:GetBoneMatrix(id)
        if not m then return end
        p:SetBoneMatrix(id,delta*m)
        for _,child in ipairs(p:GetChildBones(id))do
            if child~=ids[2] and child~=ids[3] then swing(child,delta) end
        end
    end
    local pivot=mats[1]:GetTranslation()
    for i,dir in ipairs({a,b}) do
        dir:Normalize()
        local pos=mats[i]:GetTranslation()
        local axis=mats[i+1]:GetTranslation()-pos
        local len=axis:Length()
        axis:Normalize()
        local rot=Angle()
        rot:RotateAroundAxis(axis:Cross(dir):GetNormalized(),math.deg(math.acos(math.Clamp(axis:Dot(dir),-1,1))))
        local delta=Matrix()
        delta:SetAngles(rot)
        if i==2 and normal then
            delta:SetAngles(dir:AngleEx(normal))
            delta=delta*mats[i]:GetInverse()
            delta:SetTranslation(vector_origin)
        end
        delta:SetTranslation(pivot-delta*pos)
        swing(ids[i],delta)
        pivot=pivot+dir*len
    end
    wrist:SetTranslation(pivot)
    swing(ids[3],wrist*mats[3]:GetInverse())
    return swing
end
worn=function(p,t,move,view,def)
    local cam=view and EyeAngles() or Angle(0,p:EyeAngles().y,0)
    local fw,left,up=cam:Forward(),-cam:Right(),cam:Up()
    local l,lm=bones(p,"L")
    local r,rm=bones(p,"R")
    if not (l and r) then return end
    local base=(lm[1]:GetTranslation()+rm[1]:GetTranslation())*.5
    local lift=ease((t-.17)*2.05)
    local function place(ids,mats,x,y,z,roll,angle,normal)
        local side=ids==l and 1 or -1
        local target=base+fw*x+left*y+up*z
        local pole=move=="bare" and not view and (fw-left*.25-up*.5) or left*side-up*1.3
        local a,b=solve(mats,target,pole)
        local wrist=Matrix()
        if angle then
            local _,rot=LocalToWorld(vector_origin,angle,vector_origin,cam)
            wrist:SetAngles(rot)
        else
            local rot=b:AngleEx(normal or up)
            rot:RotateAroundAxis(b,roll)
            wrist:SetAngles(rot)
        end
        local swing=point(p,ids,mats,a,b,wrist,normal)
        if move=="fist" or move=="touch" or move=="bare" and view then
            local prefix="ValveBiped.Bip01_"..(side==1 and "L" or "R").."_Finger"
            local bend=move=="bare" and {13+20*lift,37*lift,28*lift} or view and {side==1 and 36 or 17} or {-19,-48,-36}
            for digit=1,4 do
                for joint,angle in ipairs(bend) do
                    local id=p:LookupBone(prefix..digit..(joint==1 and "" or joint-1))
                    local m=id and p:GetBoneMatrix(id)
                    if m then
                        local rot=Matrix()
                        rot:SetAngles(Angle(0,angle,0))
                        swing(id,m*rot*m:GetInverse())
                    end
                end
            end
        end
    end
    if move=="brace" then
        local reach=ease(t*2.75)*(1-ease((t-.5)*3.1))
        local raise=ease((t-.49)*2.5)
        local z=view and 6.9 or -3
        place(l,lm,17-2*reach,(view and -2.85 or .3)-2.4*reach+raise,z+raise*(view and 2 or 10),85,nil,up+(view and -fw*1.45 or fw*.95))
        place(r,rm,16-3*reach,-10+(view and 5 or 8)*reach,z-6+9.7*reach,0,Angle(-26+40*reach,52*reach,151-56*reach))
    elseif move=="spark" then
        local raise=ease(t*2.7)
        local meet=ease((t-.49)*2.56)
        local z=view and 7 or -2
        local facing=view and (up-fw*.85) or (up*.56+fw)
        place(l,lm,14+(view and 3 or 0),-2+3*(1-meet),z-10*(1-raise),85,nil,facing)
        local forearm=p:GetBoneMatrix(l[2])
        local joint=forearm:GetTranslation()
        local direction=(p:GetBoneMatrix(l[3]):GetTranslation()-joint):GetNormalized()
        local top=forearm:GetAngles():Up()
        local front=joint+direction*7.2+top*2.95
        local _,start=LocalToWorld(vector_origin,Angle(0,-90,-12+raise*12),vector_origin,cam)
        local wrist=Matrix()
        wrist:SetAngles(LerpAngle(meet,start,top:Cross(direction):AngleEx(direction)))
        wrist=wrist*grip
        local q=def.light
        local stop=front-wrist*Vector(q[1],q[2],q[3])
        local high=base+fw*(view and 19 or 14-7*raise)-left*(7-raise*4)+up*(view and 1+6*raise or -7+25*raise)
        local a,b=solve(rm,LerpVector(meet,high,stop),-left+fw*.5-up*.67)
        point(p,r,rm,a,b,wrist)
    elseif move=="bare" then
        place(r,rm,view and 17 or 14-4*lift,-8+4*lift,(view and 1+4*lift or -6+25.2*lift),0,Angle(-17-42*lift,20*lift,162-48*lift))
    elseif move=="touch" then
        local gap=7.2-5.45*lift
        local z=(view and 2.15 or -3)+(view and 1.6 or 3)*lift
        place(l,lm,view and 14.5 or 17,gap,z,0,Angle(view and -53 or -27,-12*lift,74+83*lift))
        place(r,rm,view and 14.5 or 17,-gap,z,0,Angle(view and -51 or -27,12*lift,106-83*lift))
    elseif move=="fist" then
        place(l,lm,view and 14 or 14+lift*5,5-lift*3,(view and 2.35 or -6)+lift*(view and 2 or 10),0,
            Angle(view and -56 or -26+16*lift,-19+22*lift,view and 94 or 57))
        place(r,rm,12-4*lift,-9,-10-5*lift,0,Angle(32,3,156))
    end
end

local function pose(p,t,move,def,lens)
    local ids,mats=bones(p,"R")
    if not ids then return end
    local yaw=Angle(0,p:EyeAngles().y,0)
    local u=ease(t*4.6)
    local a,b=limb(move,t)
    if a.y+b.y>.3 then a.x=math.max(.83,a.x) end
    a=LerpVector(u,Vector(.45,-.22,-.87),a)
    b=LerpVector(u,Vector(.78,.36,.52),b)
    a:Rotate(yaw)
    b:Rotate(yaw)
    local wrist=Matrix()
    local focus=move=="eyes" and ease((t-.19)*1.72) or 0
    if move=="badge" then focus=ease(t*2.4) end
    if move=="brush" then focus=ease((t-.08)*3.4)*(1-ease((t-.59)*3.8)) end
    local facing=lens and LerpAngle(focus,yaw,lens.Ang) or yaw
    local _,angle=LocalToWorld(vector_origin,Angle(0,-90,-12*(1-focus)),vector_origin,facing)
    wrist:SetAngles(angle)
    wrist=wrist*grip
    if focus>0 then
        -- Bend the elbow to position the chosen device against the face.
        local head=p:LookupBone("ValveBiped.Bip01_Head1")
        local m=head and p:GetBoneMatrix(head)
        local eyes=m and (m:GetTranslation()+yaw:Forward()*3.9+Vector(0,0,2.65)) or p:EyePos()
        local front=eyes+yaw:Forward()*2.4
        if lens then front=lens.Pos+facing:Forward()*1.8
        elseif move=="eyes" then front=front+yaw:Forward()*.35-Vector(0,0,.32) end
        if move=="badge" then front=front+Vector(0,0,1.67)+yaw:Forward()*ease((t-.6)*2.8)*9 end
        if move=="brush" then front=front-Vector(0,0,2.35)+yaw:Right()*(1.65*math.sin(32*t)) end
        local q=def.light
        local target=front-wrist*Vector(q[1],q[2],q[3])
        local upper,lower=solve(mats,target,yaw:Forward()-Vector(0,0,.8))
        a=LerpVector(focus,a,upper)
        b=LerpVector(focus,b,lower)
    end
    point(p,ids,mats,a,b,wrist)
end
hook.Add("PrePlayerDraw","ufe_raise",function(p)
    local w=p:GetActiveWeapon()
    if not IsValid(w) or w:GetClass()~=weapon then return end
    local t,move,def=phase(w)
    -- Query before SetupBones. Source can rebuild the skeleton for an attachment.
    local slot=move=="eyes" and t and t>.19 and p:LookupAttachment("eyes")
    local lens=slot and slot>0 and p:GetAttachment(slot)
    p:SetupBones()
    if posed[move] then worn(p,t or 0,move,false,def) else pose(p,t or 0,move,def,lens) end
end)
hook.Add("PostPlayerDraw","ufe_raise",function(p)
    local w=p:GetActiveWeapon()
    if not IsValid(w) or w:GetClass()~=weapon then return end
    local t,_,def=phase(w)
    if t then shine(p,t,def) end
end)
end
