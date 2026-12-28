local palette=include("ufe/palettes.lua")
local sheet=include("ufe/editor.lua")
local colors={}
function colors.available(k)
    local result={}
    for _,slot in pairs(palette[k] or {}) do
        if slot[2]=="split" then result.body=true result.mark=true else result[slot[2]]=true end
    end
    return result
end

-- Compose the original details and the two dyes once per visible look.
-- The texture pool is shared by the world, the preview and ragdolls.
local inputs,pools,active={},{},{}
local function input(path)
    if not inputs[path] then
        inputs[path]=CreateMaterial("ufe_paint_"..util.CRC(path),"UnlitGeneric",{
            ["$basetexture"]=path,["$translucent"]="1",["$vertexcolor"]="1",["$vertexalpha"]="1"
        })
    end
    return inputs[path]
end

local function acquire(w,h,cutout,lit)
    local key=w.."x"..h..(lit and "_cut_lit" or cutout and "_cut" or "")
    local pool=pools[key] or {count=0}
    pools[key]=pool
    if #pool>0 then return table.remove(pool) end
    pool.count=pool.count+1
    local name="ufe_dye_"..key.."_"..pool.count
    local rt=GetRenderTargetEx(name,w,h,RT_SIZE_NO_CHANGE,MATERIAL_RT_DEPTH_NONE,
        bit.bor(4,8,256,512),0,IMAGE_FORMAT_RGBA8888)
    local params={
        ["$basetexture"]=rt:GetName(),["$model"]="1",["$nocull"]="1",["$halflambert"]="1",
        ["$selfillum"]=cutout and "0" or "1",["$alphatest"]=cutout and "1" or "0"
    }
    local glow
    if lit then
        -- Alpha is already used by the silhouettes. Add a separate emission
        -- texture after lighting, leaving the original cutouts intact.
        glow=GetRenderTargetEx(name.."_emit",w,h,RT_SIZE_NO_CHANGE,MATERIAL_RT_DEPTH_NONE,
            bit.bor(4,8,256,512),0,IMAGE_FORMAT_RGBA8888)
        params["$detail"],params["$detailscale"]=glow:GetName(),"1"
        params["$detailblendmode"],params["$detailblendfactor"]="5","0.8"
    end
    return {pool=pool,rt=rt,glow=glow,mat=CreateMaterial(name.."_skin","VertexLitGeneric",params)}
end

local white={255,255,255,0}
local function compose(src,slot,a,b,layer)
    local w,h,cutout=slot[4],slot[5],slot[6]
    local gray=input("ufe/tint/"..slot[3])
    local original=input(src)
    local first=a and a[4] or 0
    local last=b and b[4] or 0
    layer=layer or acquire(w,h,cutout,cutout and (first>0 or last>0))
    local function paint(m,col,alpha,s,d,sa,da)
        surface.SetMaterial(m)
        surface.SetDrawColor(col[1],col[2],col[3],alpha)
        render.OverrideBlend(true,s,d,BLENDFUNC_ADD,sa or BLEND_ZERO,da or BLEND_ONE,BLENDFUNC_ADD)
        surface.DrawTexturedRect(0,0,w,h)
    end
    render.PushRenderTarget(layer.rt,0,0,w,h)
    render.OverrideAlphaWriteEnable(true,true)
    render.Clear(0,0,0,math.Round(first*2.55))
    cam.Start2D()
    local old=DisableClipping(true)
    if slot[2]~="split" then
        paint(gray,a,255,BLEND_ONE,BLEND_ZERO)
    else
        paint(a and b and gray or original,a and b and a or white,255,BLEND_ONE,BLEND_ZERO)
        if b then paint(gray,b,255,BLEND_SRC_ALPHA,BLEND_ONE_MINUS_SRC_ALPHA)
        else paint(gray,a,255,BLEND_ONE_MINUS_SRC_ALPHA,BLEND_SRC_ALPHA) end
        if not cutout and first~=last then
            if last>=first then
                paint(gray,white,(last-first)*2.55,BLEND_ZERO,BLEND_ONE,BLEND_ONE,BLEND_ONE)
            else
                paint(gray,white,255*(1-last/first),BLEND_ZERO,BLEND_ONE,BLEND_ZERO,BLEND_ONE_MINUS_SRC_ALPHA)
            end
        end
    end
    if cutout then
        -- Keep the original perforations on fins, wings and hair.
        paint(original,white,255,BLEND_ZERO,BLEND_ONE,BLEND_ONE,BLEND_ZERO)
    end
    if layer.glow then
        local function emission(col,strength)
            if not col then return {0,0,0} end
            return {col[1]*strength/100,col[2]*strength/100,col[3]*strength/100}
        end
        render.PopRenderTarget()
        render.PushRenderTarget(layer.glow,0,0,w,h)
        render.Clear(0,0,0,255)
        paint(gray,emission(a,first),255,BLEND_ONE,BLEND_ZERO)
        if slot[2]=="split" then paint(gray,emission(b,last),255,BLEND_SRC_ALPHA,BLEND_ONE_MINUS_SRC_ALPHA) end
    end
    render.OverrideBlend(false)
    DisableClipping(old)
    cam.End2D()
    render.OverrideAlphaWriteEnable(false)
    render.PopRenderTarget()
    return layer
end

-- Share one animation clock between the preview swatch and the model.
-- The local single-player menu can pause simulation time.
local last,at=CurTime(),RealTime()
local function clock()
    if FrameTime()>0 then last,at=CurTime(),RealTime() end
    return last+RealTime()-at
end
function colors.sample(k,look,kind)
    local v=look[kind]
    if not (look.cycle and look.cycle[kind]) then return v end
    local t=clock()*.62
    local i=math.floor(t)
    local seed="ufe_dye_"..k..kind
    local start=util.SharedRandom(seed,0,360,i)
    local delta=math.AngleDifference(util.SharedRandom(seed,0,360,i+1),start)
    local hue=(start+delta*(.5-.5*math.cos(math.pi*(t-i))))%360
    local c=HSVToColor(hue,.83,1)
    local strength=v and v[4] or ((kind=="lamp" or kind=="eye") and 95 or 0)
    return {c.r,c.g,c.b,strength}
end

hook.Add("PreRender","UFE_PersonalDyes",function()
    local now=RealTime()
    for key,item in pairs(active) do
        if item.seen<FrameNumber()-2 then
            for _,layer in pairs(item.baked or {}) do table.insert(layer.pool,layer) end
            active[key]=nil
        elseif not item.baked or item.look.cycle and now>=item.due then
            local k,look=item.k,item.look
            local first=not item.baked
            item.baked=item.baked or {}
            item.due=now+.055
            for i,slot in pairs(palette[k]) do
                local kind=slot[2]
                local split=kind=="split"
                local cycle=look.cycle
                if first or cycle[kind] or split and (cycle.body or cycle.mark) then
                    local a=colors.sample(k,look,split and "body" or kind)
                    local b=split and colors.sample(k,look,"mark")
                    if a or b then
                        item.baked[i]=compose("ufe/"..k.."/"..k.."_"..slot[1],slot,a,b,item.baked[i])
                    end
                end
            end
        end
    end
end)

function colors.prepare(k,packed)
    if not packed or packed=="" or not palette[k] then return end
    local key=k..packed
    local t=active[key] or {k=k,look=sheet.unpack(packed)}
    active[key]=t
    t.seen=FrameNumber()
    return t.baked,t.look.aura,t.look.cycle
end
function colors.bind(e,k,packed,dead)
    local layers,aura=colors.prepare(k,packed)
    if not layers then return end
    local used={}
    for i,layer in pairs(layers) do
        local slot=palette[k][i]
        if not (dead and (slot[2]=="eye" or slot[2]=="lamp"))
            and i-1~=e.UFEGlitterSlot and not (i-1==e.UFEChannel and e.UFEColor and e.UFEColor~="") then
            render.MaterialOverrideByIndex(i-1,layer.mat)
            used[#used+1]=i-1
        end
    end
    return used,not dead and aura or 0
end
function colors.clear(used)
    if used then for _,i in ipairs(used) do render.MaterialOverrideByIndex(i,nil) end end
end
return colors
