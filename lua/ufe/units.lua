-- Keep scenery, aircraft and supporting cast out of the fighter data tables.
return function(english,colors,squad)
local units={}
local unarmed={fer_bullton09=true,ps04_vtol=true,nx_cc1=true,nx_cc2=true,nx_cc3=true}
local creatures={fe3_bal_engun=true,fe3_bem_engun=true,fe3_dada_engun=true,fe3_ganq_engun=true,nx_enemy3=true}
local games={dx="大怪兽格斗 DX",ps04="空想特摄",nx="NX",fe3="FE3",fer="FER",fe0="FE0",asc="ASC"}
for _,fileName in ipairs(file.Find("ufe/units/*.lua","LUA")) do
    local path="ufe/units/"..fileName
    if SERVER then AddCSLuaFile(path) end
    local game=games[string.StripExtension(fileName)]
    for key,d in pairs(include(path)) do
        d.game,d.g,d.key=game,string.StripExtension(fileName),key
        local a,b=d.bounds[1],d.bounds[2]
        d.h,d.r=b[3]-a[3],math.max(b[1]-a[1],b[2]-a[2])*.5
        d.flying=d.kind=="air" or d.kind=="invader"
        d.vehicle=d.flying or d.kind=="armor" or d.kind=="transport" or d.kind=="ship"
        d.machine=d.vehicle and not creatures[key]
        d.passive=unarmed[key] or d.kind=="civilian" or d.kind=="ship" or d.kind=="transport"
        d.bite=d.kind=="beast" or key=="nx_enemy3"
        d.hero=d.kind~="invader" and d.kind~="beast"
        d.spawn=d.kind~="prop" and d.kind~="figure"
        d.label=d.zh
        d.cat=game.." · "..(d.flying and "飞行单位" or d.vehicle and "地面与水面载具" or d.hero and "人类角色" or "怪兽与星人")
        english[d.zh]=english[d.zh] or d.en
        units[key]=d
    end
end
local base={Type="nextbot",Base="base_nextbot",PrintName="UFE",Spawnable=false,AdminOnly=false}
if SERVER then
    AddCSLuaFile("ufe/cl_unit.lua")
    include("ufe/sv_unit.lua")(base,squad)
else
    include("ufe/cl_unit.lua")
    function base:Draw(flags)
        if not colors.inPreview then self:DrawModel(flags) end
    end
end
scripted_ents.Register(base,"ufe_support_base")
local function register(lang)
    for key,d in pairs(units) do
        if d.spawn then
            local class="npc_ufes_"..key
            local name=lang and lang.text(d.zh) or d.zh
            local group=lang and lang.category(d.cat) or d.cat
            scripted_ents.Register({Type="nextbot",Base="ufe_support_base",UFEUnit=d,
                PrintName=name,Category=group,Spawnable=false,AdminOnly=false},class)
            list.Set("NPC",class,{Name=name,Class=class,Category=group,Model=d.model,
                SpawnFlags=0,Offset=6,NoDrop=d.flying or d.kind=="ship",ScriptedEntityType=CLIENT and "ufe_npc" or nil})
            if CLIENT then language.Add(class,name) end
        end
    end
    if SERVER then return end
    local headings={unit="角色与载具",prop="装备与场景",figure="图鉴造型",board="战棋造型",choose="请在左侧选择作品"}
    spawnmenu.AddContentType("ufe_heading",function(container,obj)
        local name=headings[obj.section]
        local title=spawnmenu.GetContentType("header")(container,{text=lang.text(name)})
        hook.Add("UFELanguageChanged",title,function(panel) panel:SetText(lang.text(name)) end)
        return title
    end)
    hook.Add("PopulatePropMenu","UFE_Placeable",function()
        local parent=3861185
        spawnmenu.AddPropCategory("ufe_units","奥特曼 / Ultraman",{{type="ufe_heading",section="choose"}},"icon16/group.png",parent)
        for i,id in ipairs({"fe3","fer","fe0","nx","asc","ps04","dx"}) do
            local groups,contents={},{}
            for key,d in SortedPairs(units) do
                if d.game==games[id] then
                    local kind=d.spawn and "unit" or string.StartWith(key,"asc_map_") and "board" or d.kind
                    groups[kind]=groups[kind] or {}
                    table.insert(groups[kind],{type="model",model=d.model})
                end
            end
            for _,kind in ipairs({"unit","prop","figure","board"}) do
                if groups[kind] then
                    contents[#contents+1]={type="ufe_heading",section=kind}
                    table.Add(contents,groups[kind])
                end
            end
            if #contents>0 then
                spawnmenu.AddPropCategory("ufe_units_"..i,id=="ps04" and "空想特摄 / PS2 2004" or id=="dx" and "大怪兽格斗 / Ultra Coliseum DX" or games[id],contents,"icon16/brick.png",parent+i,parent)
            end
        end
    end)
end
return units,register
end
