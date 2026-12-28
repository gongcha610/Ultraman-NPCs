-- Wire format for per-actor edits. Only numbers, flags and four colour
-- channels cross the network. Preset names and files stay on the client.
local sheet={supportActions={"idle","run","fly","fire","kick","change"}}
sheet.fields={
    {"size",10,5000,13},{"hp",1,9999999,24},{"damage",0,10000,14},
    {"radius",0,300,9},{"splash",0,300,9},
    {"melee",0,10000,14},{"skill",0,10000,14},{"taken",0,500,9},
    {"speed",25,300,9},{"regen",0,100,7,0},{"side",0,2,2,0},{"style",0,2,2,0},
    {"toughness",25,2000,11}
}
sheet.flags={"immune","god","mana","instant","solo"}
sheet.channels={"body","mark","eye","lamp"}

local function number(x,min,max,default)
    x=tonumber(x)
    if not x or x~=x then return default end
    return math.Clamp(math.Round(x),min,max)
end

function sheet.pack(colors)
    local parts,mask={},0
    for i,k in ipairs(sheet.channels) do
        if colors and colors.cycle and colors.cycle[k] then mask=mask+2^(i-1) end
        local c=colors and colors[k]
        parts[i]=c and string.format("%02x%02x%02x%02x",c[1],c[2],c[3],c[4]) or "--------"
    end
    local s=table.concat(parts)
    local aura=colors and colors.aura or 0
    -- Keep the original 32 characters for static presets.
    if mask>0 or aura>0 then return s..string.format("%02x%x",aura,mask) end
    return s:find("%x") and s or ""
end

function sheet.unpack(s)
    local colors={}
    if type(s)~="string" or not (#s==32 or #s==35 and s:sub(33):match("^%x+$")) then return colors end
    local mask=tonumber(s:sub(35),16) or 0
    if mask>0 then colors.cycle={} end
    if #s==35 then colors.aura=math.min(100,tonumber(s:sub(33,34),16)) end
    for i,k in ipairs(sheet.channels) do
        if math.floor(mask/2^(i-1))%2==1 then colors.cycle[k]=true end
        local str=s:sub(i*8-7,i*8)
        if str:match("^%x+$") then
            local c={}
            for j=1,4 do c[j]=tonumber(str:sub(2*j-1,2*j),16) end
            c[4]=math.min(100,c[4])
            colors[k]=c
        end
    end
    return colors
end

function sheet.cardName(s)
    if type(s)~="string" or #s>72 or s=="" or s:find("[%c]") or s:match("^%s*$") then return end
    local n=utf8.len(s)
    if n and n<=18 then return s end
end

-- Only offer stand-alone actor poses. Camera tracks, paired victims,
-- helper models and unused fragments stay in the replay browser.
function sheet.poses(d,aux)
    local poses={}
    local function add(j,kind)
        local c=d.clips[j]
        if aux and aux[j] and aux[j][1]~=j then return end
        if c and c[1]>1 and not poses[j] then poses[j]=kind end
    end
    for i,k in ipairs({"idle","guard","walk","run","win","taunt","rest","up"}) do add(d.motion[k],i) end
    for id,sp in pairs(d.skills) do
        if sp[7].kind~="other" and sp[7].kind~="replay" then add(id,9) end
    end
    for _,strike in ipairs(d.strikes) do add(strike[1],10) end
    for _,hold in ipairs(d.throws) do add(hold[1],11) end
    return poses
end

local function values(raw,skills)
    local v={moves={},look={}}
    for _,f in ipairs(sheet.fields) do v[f[1]]=number(raw[f[1]],f[2],f[3],f[5] or 100) end
    for _,k in ipairs(sheet.flags) do v[k]=raw[k]==true end
    if type(raw.look)=="table" then
        v.look.aura=number(raw.look.aura,0,100,0)
        for _,k in ipairs(sheet.channels) do
            if type(raw.look.cycle)=="table" and raw.look.cycle[k]==true then
                v.look.cycle=v.look.cycle or {}
                v.look.cycle[k]=true
            end
            local c=raw.look[k]
            if type(c)=="table" then
                v.look[k]={number(c[1],0,255,255),number(c[2],0,255,255),number(c[3],0,255,255),number(c[4],0,100,0)}
            end
        end
    end
    if type(raw.moves)=="table" then
        for id,n in pairs(raw.moves) do
            local id=tonumber(id)
            local m=number(n,0,10000,100)
            if id and id>=0 and id<4096 and id%1==0 and (not skills or skills[id]) and m~=100 then v.moves[id]=m end
        end
    end
    return v
end

sheet.chaos={body={176,185,201,0},mark={37,37,55,0},eye={255,22,33,93},lamp={254,36,49,96}}
local quick={
    {style=1,melee=190,speed=110},
    {style=2,mana=true,skill=150},
    {style=0,side=2,solo=true,taken=65,regen=3,damage=135,look=sheet.chaos}
}

-- Named presets keep one level of undo information, including the palette
-- that the boss preset replaced. Ignore any nested or unknown presets.
function sheet.clean(raw,skills)
    local v=values(raw,skills)
    local before=raw.preset
    if type(before)=="table" and quick[before.id] then
        v.preset=values(before,{})
        v.preset.id=before.id
    end
    return v
end

function sheet.unsupported(id,melee,skills)
    if id==1 and not melee then return "该角色没有近战招式，无法使用近战擂台。" end
    if id~=2 then return end
    for _,damage in pairs(skills) do if damage then return end end
    return "该角色没有伤害技能，无法使用光线对决。"
end

-- Only undo bonuses the previous preset actually applied. Restore manual
-- values (including the original palette) unless the user edited them since.
function sheet.quick(v,id,previous)
    local old=previous and quick[previous.id]
    if old then
        for k,value in pairs(old) do
            if k=="look" then
                for channel,color in pairs(value) do
                    local c=v.look[channel]
                    if c and not (v.look.cycle and v.look.cycle[channel]) and c[1]==color[1] and c[2]==color[2] and c[3]==color[3] and c[4]==color[4] then
                        v.look[channel]=previous.look[channel]
                        if previous.look.cycle and previous.look.cycle[channel] then
                            v.look.cycle=v.look.cycle or {}
                            v.look.cycle[channel]=true
                        end
                    end
                end
            elseif v[k]==value then
                v[k]=previous[k]
            end
        end
    end
    if not id then return end
    local before={id=id}
    for k,value in pairs(quick[id]) do
        before[k]=v[k]
        v[k]=k=="look" and table.Copy(value) or value
        if k=="look" then v.look.aura=before.look.aura end
    end
    return before
end

local function writeValues(v)
    for _,f in ipairs(sheet.fields) do net.WriteUInt(v[f[1]],f[4]) end
    for _,k in ipairs(sheet.flags) do net.WriteBool(v[k]) end
    net.WriteString(sheet.pack(v.look))
    net.WriteUInt(table.Count(v.moves),6)
    for id,n in pairs(v.moves) do net.WriteUInt(id,12) net.WriteUInt(n,14) end
end

function sheet.write(v)
    writeValues(v)
    net.WriteUInt(v.preset and v.preset.id or 0,2)
    if v.preset then writeValues(values(v.preset,{})) end
end

local function readValues(skills)
    local v={moves={}}
    for _,f in ipairs(sheet.fields) do v[f[1]]=net.ReadUInt(f[4]) end
    for _,k in ipairs(sheet.flags) do v[k]=net.ReadBool() end
    v.look=sheet.unpack(net.ReadString())
    for i=1,net.ReadUInt(6) do
        local id=net.ReadUInt(12)
        v.moves[id]=net.ReadUInt(14)
    end
    return values(v,skills)
end

function sheet.read(skills)
    local v=readValues(skills)
    local id=net.ReadUInt(2)
    if id>0 then
        v.preset=readValues({})
        v.preset.id=id
    end
    return v
end
return sheet
