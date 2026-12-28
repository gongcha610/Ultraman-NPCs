return function(roster,menu,sheet)
local cards={}
local L,c=menu.lang.text,menu.colors
local folder="ufe_characters/"
local panels,records={},{}
local function definition(key)
    local unit=menu.units[key]
    if unit and unit.spawn and not unit.passive then return unit end
    return roster[key]
end
local function class(key)
    return (menu.units[key] and "npc_ufes_" or "npc_ufe_")..key
end

local function register(id,data)
    local k=data.key
    records[k]=records[k] or {}
    data.id=id
    records[k][data.name]=data
end
for _,path in ipairs(file.Find(folder.."*.json","DATA")) do
    local id=path:match("^(%d+)%.json$")
    local data=id and util.JSONToTable(file.Read(folder..path,"DATA") or "")
    if istable(data) and definition(data.key) and sheet.cardName(data.name) and istable(data.v) then
        register(id,data)
    end
end
local function remove(data)
    records[data.key][data.name]=nil
    file.Delete(folder..data.id..".json")
    file.Delete(folder..data.id..".jpg")
end
local function image(data)
    local pic=Material("../data/"..folder..data.id..".jpg","smooth")
    if not pic:IsError() then return pic end
    return Material("entities/"..class(data.key)..".png","smooth")
end
function cards.icon(r)
    local data=records[r.key] and records[r.key][r.alias]
    return data and image(data)
end

-- Append once the Sandbox category has finished adding its built-in icons.
local function refresh(cat)
    local parent=panels[cat]
    if not IsValid(parent) then return end
    for _,icon in ipairs(parent.UFECards or {}) do icon:Remove() end
    parent.UFECards={}
    for key,group in SortedPairs(records) do
        local d=definition(key)
        if d.cat==cat then
            for name,data in SortedPairs(group) do
                local icon=vgui.Create("DButton")
                icon:SetText("") icon:SetSize(128,128)
                icon:SetName("ufe_card_"..data.id)
                icon:SetTooltip(name.." · "..L(d.label).."\n"..L("右键管理本机角色"))
                local photo=image(data)
                function icon:Paint(w,h)
                    local hot=self:IsHovered()
                    menu.rect(3,3,w-6,h-6,hot and c.gold or c.violet)
                    surface.SetDrawColor(color_white)
                    surface.SetMaterial(photo)
                    surface.DrawTexturedRect(5,5,w-10,h-10)
                    menu.rect(5,5,54,17,c.on)
                    draw.SimpleText(L("自定义"),"DermaDefaultBold",32,13,color_white,1,1)
                    surface.SetFont("DermaDefault")
                    local wide=surface.GetTextSize(name)>w-16
                    local n=utf8.len(name)
                    local top=wide and h-39 or h-25
                    menu.rect(5,top,w-10,h-top-5,c.panel)
                    draw.SimpleText(wide and utf8.sub(name,1,math.ceil(n/2)) or name,"DermaDefault",w/2,top+9,c.ink,1,1)
                    if wide then draw.SimpleText(utf8.sub(name,math.ceil(n/2)+1),"DermaDefault",w/2,top+23,c.ink,1,1) end
                end
                function icon:DoClick()
                    net.Start("ufe_variant")
                    net.WriteString(key)
                    net.WriteString(name)
                    sheet.write(sheet.clean(data.v))
                    net.SendToServer()
                    surface.PlaySound("ui/buttonclickrelease.wav")
                end
                function icon:DoRightClick()
                    local list=DermaMenu()
                    list:AddOption(L("删除本机角色"),function()
                        Derma_Query(string.format(L("删除「%s」和头像？场上的角色会保留。"),name),L("自定义角色"),
                            L("删除"),function()
                                if records[key][name]==data then remove(data) refresh(cat) end
                            end,L("取消"))
                    end):SetIcon("icon16/delete.png")
                    list:Open()
                end
                parent:Add(icon)
                table.insert(parent.UFECards,icon)
            end
        end
    end
end
function menu.lang.attachCards(parent,class)
    local d=class and definition(class:match("^npc_ufes?_(.+)$"))
    if not d or not IsValid(parent) or not parent.SubCategories or panels[d.cat]==parent then return end
    panels[d.cat]=parent
    local id="ufe_cards_"..d.cat
    hook.Add("Think",id,function()
        hook.Remove("Think",id)
        refresh(d.cat)
    end)
end
hook.Add("UFELanguageChanged","ufe_cards",function()
    for cat in pairs(panels) do refresh(cat) end
end)

function cards.read(r)
    if menu.units[r.key] then
        local titles={"待机","奔跑","飞行","开火","踢击","变身"}
        r.poses={}
        for i,seq in ipairs(sheet.supportActions) do
            local frames=net.ReadUInt(16)
            if frames>0 then
                r.poses[#r.poses+1]={id=i,seq=seq,title=titles[i],frames=frames,hands=seq=="change" and {{0,1,1}} or {}}
            end
        end
        return
    end
    local names={}
    for _,m in ipairs(r.moves) do if m.name~="" then names[m.id]=m.name end end
    r.poses={}
    for i=1,net.ReadUInt(10) do
        local a={id=net.ReadUInt(12),kind=net.ReadUInt(4),frames=net.ReadUInt(16),hands={}}
        a.title=names[a.id]
        for j=1,net.ReadUInt(8) do a.hands[j]={net.ReadUInt(16),net.ReadUInt(8),net.ReadUInt(8)} end
        r.poses[i]=a
    end
    table.sort(r.poses,function(a,b)
        if a.kind~=b.kind then return a.kind<b.kind end
        return a.id<b.id
    end)
end

local function store(data,jpg,old)
    if not jpg or #jpg==0 then return false end
    file.CreateDir("ufe_characters")
    -- New paths prevent the engine's material cache reusing the old photo.
    local id=util.CRC(data.key..data.name..SysTime()..jpg)
    local path=folder..id
    if file.Exists(path..".json","DATA") or file.Exists(path..".jpg","DATA") then return false end
    local json=util.TableToJSON(data)
    file.Write(path..".jpg",jpg)
    file.Write(path..".json",json)
    if file.Size(path..".jpg","DATA")~=#jpg or file.Size(path..".json","DATA")~=#json then
        file.Delete(path..".jpg")
        file.Delete(path..".json")
        return false
    end
    if old then remove(old) end
    register(id,data)
    refresh(definition(data.key).cat)
    return true
end
function cards.save(r,map,say)
    local a=r.photo
    local name=sheet.cardName(string.Trim(a.name))
    if not name then say("请填写 1 到 18 个字的角色名") return end
    local old=records[r.key] and records[r.key][name]
    if old and a.pending~=old then
        a.pending=old
        say("同名角色已存在，再按一次确认替换")
        return
    end
    a.pending=nil
    local pose={id=a.clip.id,frame=a.frame,yaw=a.yaw,pitch=a.pitch,x=a.x,y=a.y,zoom=a.zoom}
    local data={key=r.key,name=name,v=sheet.clean(r.v,r.damage),pose=pose}
    map:shot(function(jpg)
        if not store(data,jpg,old) then say("头像未保存，请重新拍照") return end
        menu.play("apply")
        say("已保存「%s」 · Q → NPC → %s",name,menu.lang.category(definition(r.key).cat))
    end)
end

local kinds={"待机","防御","行走","奔跑","胜利","挑衅","警戒","起身","技能","普通攻击","投技"}
function cards.reset(a)
    a.yaw,a.pitch,a.x,a.y,a.zoom=-18,3,0,0,1
end
local function start(r)
    local a={name=r.alias,clip=r.poses[1],frame=1}
    cards.reset(a)
    local data=records[r.key] and records[r.key][r.alias]
    local pose=data and data.pose
    if istable(pose) then
        for _,clip in ipairs(r.poses) do
            if clip.id==pose.id then
                a.clip=clip
                a.frame=math.Clamp(math.Round(tonumber(pose.frame) or 1),1,clip.frames)
                break
            end
        end
        for _,k in ipairs({"yaw","pitch","x","y","zoom"}) do a[k]=tonumber(pose[k]) or a[k] end
    end
    return a
end
function cards.page(page,ui,map,r,scroll,say)
    r.photo=r.photo or start(r)
    local a=r.photo
    map:studio(a)
    local name=ui.entry(page,108,8,316,"角色名",a.name,false,function(t)
        a.name=t:GetText()
        a.pending=nil
        say("")
    end)
    name.hint="输入新名字，最多 18 个字"
    local list=scroll(page,14,82,413,194)
    local bar
    local function frame()
        if IsValid(bar) then bar:Remove() end
        bar=ui.create("DPanel",page,14,318,410,27)
        map.update=2
        bar.Paint=function()end
        if a.clip.frames==1 then
            bar.Paint=function()ui.text("固定姿势，可旋转取景",0,13,ui.note,c.muted)end
            return
        end
        ui.slider(bar,0,0,410,"姿势帧",a,"frame",1,a.clip.frames,1,1,function()map.update=2 end)
    end
    frame()
    local function fill(filter)
        list:Clear()
        local y,offset=0,0
        for _,clip in ipairs(r.poses) do
            local id=clip.seq or string.format("a%03d",clip.id)
            local title=clip.title or kinds[clip.kind]
            if string.find(string.lower(id.." "..title.." "..L(title)),filter,1,true) then
                local row=ui.button(list,0,y,399,30,id,function()
                    if a.clip==clip then return end
                    a.clip,a.frame=clip,1
                    frame()
                end)
                function row:Paint(w,h)
                    local on=a.clip==clip
                    ui.rect(0,0,399,30,on and c.on or self:IsHovered() and c.button or c.row)
                    if on then ui.rect(0,0,3,30,c.gold) end
                    ui.text(id,11,15,ui.tiny,on and c.gold or c.muted)
                    ui.fit(L(title),76,15,247,on and c.gold or c.ink,ui.note)
                    ui.text(string.format(L("%d 帧"),clip.frames),389,15,ui.tiny,c.muted,2)
                end
                if a.clip==clip then offset=math.max(0,y-64) end
                y=y+32
            end
        end
        list:InvalidateLayout(true)
        list:GetVBar():SetScroll(ui.px(offset))
    end
    local search=ui.entry(page,214,45,210,"查找动作","",false,function(t)
        fill(string.lower(string.Trim(t:GetText())))
    end)
    search.hint="搜索动作或编号"
    fill("")
    function page:Paint()
        ui.text("角色名",14,21,ui.label,c.gold)
        ui.text("头像动作",14,58,ui.label,c.gold)
        ui.rect(14,282,410,1,c.line)
        ui.fit(L(a.clip.title or kinds[a.clip.kind]),14,300,258,c.ink,ui.note)
        ui.text(string.format(L("第 %d / %d 帧"),a.frame,a.clip.frames),424,300,ui.tiny,c.muted,2)
    end
end
return cards
end
