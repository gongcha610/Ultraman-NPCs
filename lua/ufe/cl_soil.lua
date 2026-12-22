-- Project dirt where the body actually touches down, then keep just those
-- triangles and their original skin weights as the actor gets up.
local dust=Material("ufe/fx/scuff")
local earth=Color(94,68,45)
local concrete=Color(113,102,87)
local colors={[MAT_DIRT]=earth,[MAT_GRASS]=Color(83,73,42),[MAT_FOLIAGE]=earth,
    [MAT_SAND]=Color(186,149,96),[MAT_SNOW]=Color(225,234,242),
    [MAT_METAL]=Color(76,75,71),[MAT_WOOD]=Color(133,94,59)}

local function skin(v,m)
    local a=v.w[1]
    local p=m[a.bone]*v.p
    if #v.w==1 then return p end
    p=p*a.weight
    for i=2,#v.w do
        local b=v.w[i]
        p=p+(m[b.bone]*v.p)*b.weight
    end
    return p
end

local function pose(e,bones)
    local m={}
    for i,bind in pairs(bones) do
        local world=e:GetBoneMatrix(i)
        if world then m[i]=world*bind.matrix end
    end
    return m
end

-- Strip material/tangent data after the first fall. Living actors of the
-- same model share the geometry. No model stays pinned after cleanup.
local cache=setmetatable({},{__mode="v"})
local function surface(e,model)
    if cache[model] then return cache[model] end
    local meshes,bind=util.GetModelMeshes(model,0,0)
    if not meshes or not bind then return end
    local head=e:LookupBone("track_014")
    local g={parts={},bones=bind}
    for _,part in ipairs(meshes) do
        for _,v in ipairs(part.verticies) do
            v.p,v.w=v.pos+v.normal*.17,v.weights
            v.normal,v.pos,v.weights,v.tangent,v.userdata=nil,nil,nil,nil,nil
            v.omit=not v.w or not v.w[1]
            for _,w in ipairs(v.w or {}) do
                if w.bone==head and w.weight>.3 then v.omit=true end
            end
        end
        g.parts[#g.parts+1]=part
    end
    cache[model]=g
    return g
end

local function imprint(e,d,grain,h)
    d.surface=d.surface or surface(e,d.model)
    if not d.surface then return end
    local meshes,bind=d.surface.parts,d.surface.bones
    local m=pose(e,bind)
    local s=e:GetModelScale()
    local base=e:GetPos()
    local vmap,low,other,touch={},{},{},{}
    local close=CurTime()-e:GetNWFloat("UFESoilAt")<.85
    for _,part in ipairs(meshes) do
        for _,v in ipairs(part.verticies) do
            local ok=not v.omit
            for _,w in ipairs(v.w or {}) do
                if not m[w.bone] then ok=false break end
            end
            if ok then
                local p={p=v.p,w=v.w,xyz=(skin(v,m)-base)/s}
                vmap[v]=p
                local body=v.p.z<h*.83 and v.p.z>h*.13
                if body then other[#other+1]=p end
                if close and p.xyz.z<h*.074 then
                    touch[#touch+1]=p
                    if body then low[#low+1]=p end
                end
            end
        end
    end
    -- Hovering and scripted elevated reactions must not pick up soil.
    if close and #low==0 then low=touch end
    if close and #low==0 or not close and #other==0 then return end
    local seed=e:EntIndex()*241+grain
    local pool=#low>0 and low or other
    local r=math.Clamp(h*.122,20,53)
    local a=pool[math.floor(util.SharedRandom("ufe_dust",0,#pool,seed))%#pool+1].xyz
    local b=pool[math.floor(util.SharedRandom("ufe_scuff",0,#pool,seed))%#pool+1].xyz
    local patch={vertices={},triangles={},t=CurTime(),strength=1,color=colors[e:GetNWInt("UFESoilMat")] or concrete}
    local function attach(v)
        if v.keep then return end
        v.keep=true
        for _,w in ipairs(v.w) do d.bones[w.bone]=bind[w.bone] end
        patch.vertices[#patch.vertices+1]=v
    end
    for _,v in pairs(vmap) do
        local p=v.xyz
        local da,db=p:DistToSqr(a),p:DistToSqr(b)*1.6
        local rel=(p-(da<db and a or b))/r
        local falloff=math.Clamp(1.35-1.18*math.sqrt(math.min(da,db))/r,0,1)
        if #low>0 then falloff=falloff*math.Clamp(1.18-p.z/(h*.115),0,1) end
        v.alpha=falloff*170
        v.u,v.v=.5+rel.x*.41,.5+(rel.y-rel.z*.45)*.44
        v.xyz=nil
    end
    for _,part in ipairs(meshes) do
        local tri=part.triangles
        for i=1,#tri,3 do
            local x,y,z=vmap[tri[i]],vmap[tri[i+1]],vmap[tri[i+2]]
            if x and y and z and x.alpha+y.alpha+z.alpha>0 then
                attach(x) attach(y) attach(z)
                local t=patch.triangles
                t[#t+1]=x t[#t+1]=y t[#t+1]=z
            end
        end
    end
    if #patch.vertices==0 then return end
    if #d.patches>=4 then table.remove(d.patches,1) end
    d.patches[#d.patches+1]=patch
end

local lastFrame
return function(e,def)
    local amount=e:GetNWFloat("UFEDirt",0)
    if amount<=0 then e.UFEScuffs=nil return end
    local s=e:GetModelScale()
    local dist=EyePos():Distance(e:GetPos())/(s*def.h)
    if dist>14 or s<=0 then return end
    local grain=e:GetNWInt("UFEGrain",0)
    local d=e.UFEScuffs
    if not d or d.model~=e:GetModel() then
        d={model=e:GetModel(),bones={},patches={},last=grain-math.ceil(amount)}
        e.UFEScuffs=d
    end
    if d.amount and amount<d.amount then
        for _,patch in ipairs(d.patches) do patch.strength=patch.strength*amount/d.amount end
    end
    d.amount=amount
    if d.last<grain and e:GetNWFloat("UFESoilAt")+.06<=CurTime() and lastFrame~=FrameNumber() then
        lastFrame=FrameNumber()
        d.last=math.max(d.last+1,grain-3)
        imprint(e,d,d.last,def.h)
    end
    if #d.patches==0 then return end
    local m=pose(e,d.bones)
    local now=CurTime()
    local light=render.GetLightColor(e:WorldSpaceCenter())
    local shade=math.Clamp(.29+math.sqrt(light:Length()),.32,1.12)
    local fade=math.Clamp((14-dist)*.25,0,1)*math.min(1,amount)
    render.SetMaterial(dust)
    for _,patch in ipairs(d.patches) do
        for _,v in ipairs(patch.vertices) do v.xyz=skin(v,m) end
        local c=patch.color
        local opacity=math.min(1,(now-patch.t)*7)*fade*patch.strength
        mesh.Begin(MATERIAL_TRIANGLES,#patch.triangles/3)
        for _,v in ipairs(patch.triangles) do
            mesh.Position(v.xyz)
            mesh.TexCoord(0,v.u,v.v)
            mesh.Color(c.r*shade,c.g*shade,c.b*shade,v.alpha*opacity)
            mesh.AdvanceVertex()
        end
        mesh.End()
    end
end
