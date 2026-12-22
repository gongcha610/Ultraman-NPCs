-- Wire format for per-actor edits. Only numbers, flags and four colour
-- channels cross the network. Preset names and files stay on the client.
local sheet={}
sheet.fields={
    {"size",10,5000,13},{"hp",1,9999999,24},{"damage",0,10000,14},
    {"melee",0,10000,14},{"skill",0,10000,14},{"taken",0,500,9},
    {"speed",25,300,9},{"regen",0,100,7,0},{"side",0,2,2,0},{"style",0,2,2,0}
}
sheet.flags={"immune","god","mana","instant","solo"}
sheet.channels={"body","mark","eye","lamp"}

local function number(x,min,max,default)
    x=tonumber(x)
    if not x or x~=x then return default end
    return math.Clamp(math.Round(x),min,max)
end

function sheet.pack(colors)
    local parts={}
    for i,k in ipairs(sheet.channels) do
        local c=colors and colors[k]
        parts[i]=c and string.format("%02x%02x%02x%02x",c[1],c[2],c[3],c[4]) or "--------"
    end
    local s=table.concat(parts)
    return s:find("%x") and s or ""
end

function sheet.unpack(s)
    local colors={}
    if type(s)~="string" or #s~=32 then return colors end
    for i,k in ipairs(sheet.channels) do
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

function sheet.clean(raw,skills)
    local v={moves={},look={}}
    for _,f in ipairs(sheet.fields) do v[f[1]]=number(raw[f[1]],f[2],f[3],f[5] or 100) end
    for _,k in ipairs(sheet.flags) do v[k]=raw[k]==true end
    if type(raw.look)=="table" then
        for _,k in ipairs(sheet.channels) do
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
            if id and skills[id] and m~=100 then v.moves[id]=m end
        end
    end
    return v
end

function sheet.write(v)
    for _,f in ipairs(sheet.fields) do net.WriteUInt(v[f[1]],f[4]) end
    for _,k in ipairs(sheet.flags) do net.WriteBool(v[k]) end
    net.WriteString(sheet.pack(v.look))
    net.WriteUInt(table.Count(v.moves),6)
    for id,n in pairs(v.moves) do net.WriteUInt(id,12) net.WriteUInt(n,14) end
end

function sheet.read(skills)
    local v={moves={}}
    for _,f in ipairs(sheet.fields) do v[f[1]]=net.ReadUInt(f[4]) end
    for _,k in ipairs(sheet.flags) do v[k]=net.ReadBool() end
    v.look=sheet.unpack(net.ReadString())
    for i=1,net.ReadUInt(6) do
        local id=net.ReadUInt(12)
        v.moves[id]=net.ReadUInt(14)
    end
    return sheet.clean(v,skills)
end
return sheet
