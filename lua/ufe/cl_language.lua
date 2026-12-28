-- Each client chooses a display language. IDs and server-side combat data stay unchanged.
return function(roster,english,units)
local setting=CreateClientConVar("ufe_language",cookie.GetString("ufe_language","zh"),false,true,"Ultraman NPC language (zh / en)")
local lang={en=setting:GetString()=="en"}
function lang.text(s)
    return lang.en and english[s] or s
end
-- Keep the groups adjacent in Sandbox's alphabetically sorted NPC tree.
local groups={
    ["奥特曼"]="战士",["奥特战士"]="战士",["怪兽与宿敌"]="宿敌",
    ["怪兽与星人"]="怪兽",["友军怪兽与星人"]="友军"
}
function lang.category(s)
    local game,role=s:match("^(%S+) · (.+)$")
    if not game then return lang.text(s) end
    return lang.text("奥特曼").." "..lang.text(game).." · "..lang.text(groups[role] or role)
end
function lang.switch()
    setting:SetString(lang.en and "zh" or "en")
end

local phrases={
    ["tool.ufe_tuner.name"]="奥特曼 NPC 调节",
    ["tool.ufe_tuner.desc"]="设置角色属性、阵营、招式和配色，保存个人预设",
    ["tool.ufe_tuner.left"]="调节全体",
    ["tool.ufe_tuner.right"]="操控或调节角色，Shift + 右键直接接管",
    ["ufe.control"]="操控奥特曼 / 怪兽",
    ["ufe.release"]="取消操控",
    ["ufe.follow"]="跟随我",
    ["ufe.hold"]="原地待命",
    ["ufe.dismiss"]="解除跟随",
    ["ufe.tuner.category"]="UFE · 奥特曼 NPC",
    ["ufe.actions"]="动作回放",
    Cleanup_ufe_bodies="奥特曼遗体",
    Cleaned_ufe_bodies="已清理奥特曼遗体"
}
local function labels()
    for k,s in pairs(phrases) do language.Add(k,lang.text(s)) end
end
labels()

-- Sandbox clips captions wider than 108 px and scrolls them with the cursor.
-- Keep the stock NPC button and its full name for search, tooltips and copying.
function lang.icon(parent,data)
    local shadow=Color(0,0,0,200)
    local icon=spawnmenu.CreateContentIcon("npc",parent,data)
    if not IsValid(icon) then return end
    if lang.attachCards then lang.attachCards(parent,data.spawnname) end
    local paint=icon.Paint
    local name,top,bottom
    function icon:Paint(w,h)
        if name~=self.m_NiceName then
            name,top,bottom=self.m_NiceName,nil,nil
            surface.SetFont("DermaDefault")
            if surface.GetTextSize(name)>w-20 then
                top,bottom=name:match("^(.-)%s*·%s*(.+)$")
                if not top then top,bottom=name:match("^(.-) (%(.+%))$") end
                if not top then top,bottom=name:match("^(.+) (%S+ %S+)$") end
            end
        end
        if not top or self.Depressed or self:IsHovered() or self:IsChildHovered() then return paint(self,w,h) end
        self.m_NiceName=""
        paint(self,w,h)
        self.m_NiceName=name
        for i,s in ipairs({top,bottom}) do
            local y=h-9-(2-i)*13
            draw.SimpleText(s,"DermaDefault",w/2+1,y+1,shadow,1,4)
            draw.SimpleText(s,"DermaDefault",w/2,y,color_white,1,4)
        end
    end
    return icon
end

local function refreshTool()
    if not IsValid(g_SpawnMenu) or not g_SpawnMenu.GetToolMenu then return end
    local tools=g_SpawnMenu:GetToolMenu()
    if not IsValid(tools) then return end
    for _,tab in pairs(tools.ToolPanels or {}) do
        local list=tab.List and tab.List.pnlCanvas
        if IsValid(list) then
            for _,cat in ipairs(list:GetChildren()) do
                for _,b in ipairs(cat:GetChildren()) do
                    if b.Name=="ufe_tuner" then
                        b:SetText(lang.text(phrases["tool.ufe_tuner.name"]))
                        cat:SetLabel(lang.text(phrases["ufe.tuner.category"]))
                        return
                    end
                end
            end
        end
    end
end

-- Sandbox nodes capture their original category when created. Populate our nodes before
-- replacing those keys, so an unopened category can still be clicked after a switch.
local tree
hook.Add("PopulateNPCs","UFE_Language",function(_,nodes) tree=nodes end)
local function update()
    local classes={}
    for id,d in pairs(roster) do classes["npc_ufe_"..id]=d end
    for id,d in pairs(units or {}) do
        if d.spawn then classes["npc_ufes_"..id]=d end
    end
    local npcs=list.GetForEdit("NPC")
    local categories=IsValid(tree) and tree.Categories
    local panels={}
    if categories then
        for class,d in pairs(classes) do
            local entry=npcs[class]
            local old=entry and entry.Category
            local node=categories[old]
            local name=lang.category(d.cat)
            if old~=name and IsValid(node) and node.DoPopulate then
                node:DoPopulate()
                node:SetText(name)
                if IsValid(node.PropPanel) then panels[#panels+1]=node.PropPanel end
                categories[old],categories[name]=nil,node
            end
        end
    end
    for class,d in pairs(classes) do
        local name,cat=lang.text(d.label),lang.category(d.cat)
        local def=scripted_ents.GetStored(class).t
        def.PrintName,def.Category=name,cat
        if npcs[class] then npcs[class].Name,npcs[class].Category=name,cat end
        language.Add(class,name)
    end
    for _,p in ipairs(panels) do
        for _,group in pairs(p.SubCategories or {}) do
            for _,icon in ipairs(group) do
                local npc=icon.GetSpawnName and npcs[icon:GetSpawnName()]
                if npc and classes[npc.Class] then icon:SetName(npc.Name) end
            end
        end
    end
    for _,e in ipairs(ents.FindByClass("npc_ufe_*")) do
        local d=roster[e.UFEId]
        if d then e.PrintName,e.Category=lang.text(d.label),lang.category(d.cat) end
    end
    labels()
    refreshTool()
    hook.Run("UFELanguageChanged")
end
cvars.AddChangeCallback("ufe_language",function(_,_,value)
    if lang.en==(value=="en") then return end
    lang.en=value=="en"
    cookie.Set("ufe_language",lang.en and "en" or "zh")
    update()
end,"UFE")
return lang
end
