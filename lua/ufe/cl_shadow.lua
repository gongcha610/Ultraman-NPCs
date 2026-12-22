-- Keep a small set of pose textures for nearby actors. Contact shadows
-- remain available for distant actors and crowds outside this budget.
local res,pool=256,{}
local enabled=GetConVar("r_shadows")
local white=Material("models/debug/debugwhite")
local up=Vector(0,0,1)
local default=Vector(.49,-.48,-1):GetNormalized()
local function acquire(e,distance)
    local frame=FrameNumber()
    local slot=e.UFEShadow
    if not slot or slot.owner~=e then
        local far=distance*1.1
        slot=nil
        for i=1,24 do
            local candidate=pool[i]
            if not candidate then
                local rt=GetRenderTargetEx("ufe_pose_shadow"..i,res,res,RT_SIZE_NO_CHANGE,
                    MATERIAL_RT_DEPTH_SEPARATE,bit.bor(4,8,256,512),0,IMAGE_FORMAT_RGBA8888)
                candidate={target=rt,material=CreateMaterial("ufe_pose_floor"..i,"UnlitGeneric",{
                    ["$basetexture"]=rt:GetName(),["$translucent"]="1",["$vertexalpha"]="1",
                    ["$vertexcolor"]="1",["$nocull"]="1"
                })}
                pool[i]=candidate
            end
            if not candidate.frame or candidate.frame<frame-1 then
                slot=candidate
                break
            elseif candidate.distance>far then
                slot,far=candidate,candidate.distance
            end
        end
        if not slot then return end
        slot.owner,slot.time,slot.at=e,0,nil
        e.UFEShadow=slot
    end
    slot.frame,slot.distance=frame,distance
    return slot
end

local function capture(e,slot,center,ang,r)
    render.PushRenderTarget(slot.target)
    render.OverrideAlphaWriteEnable(true,true)
    render.SetWriteDepthToDestAlpha(false)
    render.Clear(0,0,0,0,true,true)
    cam.Start({type="3D",origin=center-ang:Forward()*r*2,angles=ang,x=0,y=0,w=res,h=res,znear=1,zfar=r*4,
        ortho={left=-r,right=r,top=-r,bottom=r}})
    render.SuppressEngineLighting(true)
    render.MaterialOverride(white)
    e:DrawModel()
    render.MaterialOverride(nil)
    render.SuppressEngineLighting(false)
    cam.End3D()
    render.SetWriteDepthToDestAlpha(true)
    render.OverrideAlphaWriteEnable(false)
    render.PopRenderTarget()
end

-- Intersect a light-space grid with the actual floor. Do not stretch a flat
-- quad across the lip of a roof or through a displacement.
local cells=6
local function floorGrid(e,pos,center,ray,ang,r,h,s)
    local tr=util.TraceLine({start=pos+up*24*s,endpos=pos-up*h*1.7,mask=e.UFEPreview and MASK_SOLID_BRUSHONLY or MASK_SOLID,filter=e})
    if not tr.Hit or tr.StartSolid or tr.HitNormal.z<.58 then return end
    local n=tr.HitNormal
    local cosine=ray:Dot(n)
    if cosine>-.3 then return end
    local right,top=ang:Right()*r,ang:Up()*r
    local trace={mask=tr.HitWorld and MASK_SOLID_BRUSHONLY or MASK_SOLID,filter=e}
    local step=ray*math.min(h*.31,236)
    local lift=math.Clamp(.88*s,.3,3.8)
    local grid={}
    for j=0,cells do
        for i=0,cells do
            local v=center+right*(2*i/cells-1)+top*(1-2*j/cells)
            local base=v-ray*((v-tr.HitPos):Dot(n)/cosine)
            trace.start,trace.endpos=base-step,base+step
            local q=util.TraceLine(trace)
            local ok=q.Hit and not q.StartSolid and q.HitNormal.z>.48
            grid[#grid+1]={ok and q.HitPos+q.HitNormal*lift or base,i/cells,j/cells,ok}
        end
    end
    local lum=render.GetLightColor(pos+up*.33*h)
    local alpha=math.Clamp(78+lum:Length()*54,78,133)*math.Clamp(1-(pos.z-tr.HitPos.z)/(1.55*h),0,1)
    return grid,alpha
end

local function vertex(v,alpha)
    mesh.Position(v[1])
    mesh.TexCoord(0,v[2],v[3])
    mesh.Color(6,11,19,v[4] and alpha or 0)
    mesh.AdvanceVertex()
end
return function(e,d,s,root)
    if not enabled:GetBool() then return end
    local pos=e:GetPos()
    local slot=acquire(e,EyePos():DistToSqr(pos)/(s*s))
    if not slot then return end
    local h=d.h*s
    local center=root or pos+up*h*.49
    local now=CurTime()
    if now>=slot.time or slot.scale~=s or slot.id~=e.UFEId then
        local sun=util.GetSunInfo()
        local ray=sun and -sun.direction or default
        if ray.z>-.42 then ray=Vector(ray.x,ray.y,-.42):GetNormalized() end
        local ang=ray:Angle()
        local r=math.max(d.h*.81,d.r*4.1)*s
        slot.time=now+(slot.distance>1250^2 and 1/20 or 1/40)
        if not slot.at or slot.pos:DistToSqr(pos)>(6*s)^2 or slot.at:DistToSqr(center)>(7*s)^2
            or now>slot.recheck or slot.scale~=s or slot.id~=e.UFEId then
            slot.grid,slot.alpha=floorGrid(e,pos,center,ray,ang,r,h,s)
            slot.at,slot.pos,slot.recheck=center,pos,now+.2
        end
        slot.scale,slot.id=s,e.UFEId
        if slot.grid then capture(e,slot,slot.at,ang,r) end
    end
    local grid=slot.grid
    if not grid or slot.alpha<2 then return end
    local alpha=slot.alpha
    if e.UFEBlowout then alpha=alpha*math.Clamp((e.UFEBlowout-now)/.31,0,1) end
    render.SetMaterial(slot.material)
    mesh.Begin(MATERIAL_QUADS,cells*cells)
    for j=0,cells-1 do
        for i=1,cells do
            local k=j*(cells+1)+i
            vertex(grid[k],alpha)
            vertex(grid[k+1],alpha)
            vertex(grid[k+cells+2],alpha)
            vertex(grid[k+cells+1],alpha)
        end
    end
    mesh.End()
end
