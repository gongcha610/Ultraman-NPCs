return function(roster,menu,colors)
local sheet=include("ufe/editor.lua")
local active,list
local savePath="ufe_duel_presets.json"
local chaos={body={176,185,201,0},mark={37,37,55,0},eye={255,22,33,93},lamp={254,36,49,96}}
local channels={body="底色",mark="花纹",eye="眼睛",lamp="计时器"}
local areas={line="直线",one="单体",blast="爆炸",burst="周围",trap="陷阱",wave="波动",contact="接触",ally="队友",self="自身"}
local c,L=menu.colors,menu.lang.text
local gold,ice,ink=c.gold,c.muted,c.ink
local line,dark,navy=c.line,c.base,c.button
local blue,red=c.cyan,c.danger
local function request()
    net.Start("ufe_list")
    net.SendToServer()
end
concommand.Add("ufe_tune_personal",request)
local function send(r,op)
    net.Start("ufe_personal")
    net.WriteUInt(op,2)
    net.WriteUInt(r.id,16)
    net.WriteUInt(r.uid,32)
    net.WriteString(r.key)
    if op==1 then
        net.WriteUInt(r.current or 0,24)
        net.WriteUInt(r.energy or 127,7)
        sheet.write(sheet.clean(r.v,r.damage))
        net.WriteBool(r.remember==true)
    end
    net.SendToServer()
end
local function receive()
    return {id=net.ReadUInt(16),uid=net.ReadUInt(32),key=net.ReadString()}
end
local function same(a,b)
    return a and b and a.id==b.id and a.uid==b.uid and a.key==b.key
end
local function caption(r)
    return L(roster[r.key].label)
end
local function role(r)
    return string.upper(roster[r.key].g).."   #"..r.id
end
local function open(rows,focus)
    local f=vgui.Create("DFrame")
    f.background=IsValid(active) and active.background or menu.pick()
    local selected,tab,channel=nil,1,"eye"
    local k=math.min((ScrW()-18)/984,(ScrH()-20)/562,.56+ScrH()/1200,1.85)
    local ui=menu.controls(k)
    local px,label,note,tiny=ui.px,ui.label,ui.note,ui.tiny
    local text,fit,rect,button=ui.text,ui.fit,ui.rect,ui.button
    local create,entry,number,slider=ui.create,ui.entry,ui.number,ui.slider
    local function scroll(parent,x,y,w,h)
        local p=create("DScrollPanel",parent,x,y,w,h)
        local a=p:GetVBar()
        a:SetWide(px(9)) a:SetHideButtons(true)
        a.Paint=function(_,w,h) surface.SetDrawColor(navy) surface.DrawRect(0,0,w,h) end
        a.btnGrip.Paint=function(_,w,h) surface.SetDrawColor(c.violet) surface.DrawRect(1,0,w-2,h) end
        return p
    end
    f:SetName("UFEPersonal") f:SetTitle("") f:SetSize(px(984),px(562)) f:Center()
    f:ShowCloseButton(false) f:SetDeleteOnClose(true)
    menu.open(f)
    local message=""
    local function say(s,...) message=string.format(L(s),...) end
    local page=create("DPanel",f,272,118,440,362)
    local map=menu.mapPanel(f,px(744),px(113),px(208))
    local rebuild
    local function stats(r,v)
        for i,s in ipairs({"原阵营","正方","反派"}) do
            button(page,104+(i-1)*108,2,100,27,s,function() v.side=i-1 end,function()return v.side==i-1 end)
        end
        local size=slider(page,104,69,316,"大小倍率",v,"size",10,5000,100,3)
        for i,p in ipairs({{"人类",30},{"原版",100},{"城市",667}}) do
            button(page,104+(i-1)*108,36,100,26,p[1],function() size:set(p[2]) end,function()return v.size==p[2]end)
        end
        number(page,104,111,90,"生命上限",v,"hp",1,9999999,1)
        local hp=number(page,247,111,91,"当前生命",r,"current",1,9999999,1,true)
        hp.hint="保持比例"
        button(page,347,111,73,26,"回满",function() hp:set(v.hp) end)
        local en=number(page,104,144,90,"当前能量",r,"energy",0,100,1,true)
        en.hint=r.meter.."%"
        slider(page,104,177,316,"移动倍率",v,"speed",25,300,100,1)
        slider(page,104,209,316,"承伤倍率",v,"taken",0,500,100,2)
        slider(page,104,241,316,"每秒回血",v,"regen",0,100,10,1)
        for i,opt in ipairs({{"无伤","immune","免疫伤害，保留受击动作"},{"无限血","god","保持满血，免疫硬直、击倒和眩晕"},
            {"无限蓝","mana","保持满能量"},{"无冷却","instant","取消出招冷却，保留收势和命中条件"}}) do
            local key=opt[2]
            local b=button(page,12+(i-1)*104,285,96,29,opt[1],function()
                v[key]=not v[key]
                say(v[key] and "已开启%s，应用后生效" or "已关闭%s，应用后生效",L(opt[1]))
            end,function()return v[key]end)
            menu.tip(b,opt[3])
        end
        local solo=button(page,12,322,117,29,"一骑当千",function()v.solo=not v.solo end,function()return v.solo end)
        menu.tip(solo,"保持阵营。围攻人数越多，攻防越强，部分攻击可同时击中多人。")
        function page:Paint()
            text("阵营",16,15) text("体型",16,49) text("大小倍率",16,82)
            rect(16,102,404,1,line)
            text("生命上限",16,124) text("当前",204,124)
            text("能量 %",16,157) text("留空保留当前能量",204,157,tiny,ice)
            text("移动倍率",16,190) text("承伤倍率",16,222) text("回血 %/秒",16,254)
            rect(16,275,404,1,line)
            text("受围攻时增强攻防，可反击多人",142,337,tiny,ice)
        end
    end
    local function skills(r,v)
        for i,s in ipairs({"均衡","偏近战","偏远程"}) do
            button(page,104+(i-1)*108,6,100,27,s,function()v.style=i-1 end,function()return v.style==i-1 end)
        end
        for i,opt in ipairs({"总伤害","平 A 伤害","技能伤害"}) do
            slider(page,104,9+i*34,316,opt,v,({"damage","melee","skill"})[i],0,10000,100,3)
        end
        function page:Paint()
            text("出招倾向",16,19)
            text("总伤害",16,56) text("平 A 伤害",16,90) text("技能伤害",16,124)
            rect(10,146,414,26,navy)
            text("招式",20,159,note,gold) text("范围",173,159,note,gold)
            text("单招倍率 × 技能 × 总伤害",416,159,tiny,ice,2)
            if #r.moves==0 then text("这个形态没有独立技能",220,218,note,ice,1) end
        end
        local p=scroll(page,10,175,418,168)
        for i,m in ipairs(r.moves) do
            local a=create("DPanel",p,0,34*(i-1),405,32)
            local id=m.id
            menu.tip(a,m.name)
            if r.damage[id] then
                v.moves[id]=v.moves[id] or 100
                slider(a,209,3,193,"招式"..id,v.moves,id,0,10000,100,3)
            end
            function a:Paint()
                if i%2==1 then rect(0,0,405,32,Color(35,54,108,110)) end
                fit(m.name~="" and L(m.name) or string.format(L("招式 %d"),id),8,16,150,ink,note)
                text(areas[m.area] or "其他",163,16,tiny,ice)
                if not r.damage[id] then text("无直接伤害",391,16,note,ice,2) end
            end
        end
    end
    local function looks(r,v)
        local available=colors.available(r.key)
        if not available[channel] then
            for _,name in ipairs(sheet.channels) do if available[name] then channel=name break end end
        end
        for i,name in ipairs(sheet.channels) do
            local b=button(page,12+(i-1)*104,6,99,29,channels[name],function()
                channel=name
                rebuild()
            end,function()return channel==name end)
            if not available[name] then b:SetEnabled(false) b:SetAlpha(70) end
        end
        local values=table.Copy(v.look[channel] or {255,255,255,0})
        for i,s in ipairs({"红","绿","蓝","发光 %"}) do
            slider(page,104,70+i*33,316,s,values,i,0,i==4 and 100 or 255,1,1,function()
                v.look[channel]=values
            end)
        end
        for i,c in ipairs({{255,255,255},{129,156,183},{29,29,48},{235,34,53},{255,153,58},{255,222,77},
            {115,245,168},{47,210,251},{44,108,232},{150,88,247},{255,106,182}}) do
            local b=button(page,13+(i-1)*37,63,35,29,"色样"..i,function()
                v.look[channel]={c[1],c[2],c[3],values[4]}
                rebuild()
            end)
            function b:Paint(w,h)
                menu.button(w,h,false,self:IsHovered())
                rect(5,2,25,25,Color(unpack(c)))
            end
        end
        button(page,12,245,128,29,"还原此部位",function()v.look[channel]=nil rebuild()end)
        button(page,150,245,128,29,"还原全部",function()v.look={} rebuild()end)
        button(page,288,245,132,29,"卡欧斯配色",function()v.look=table.Copy(chaos) rebuild()end,function()return true end)
        function page:Paint()
            text("快速选色",16,49,note,gold)
            text(v.look[channel] and "自定义" or "原材质",363,49,tiny,ice,2)
            if v.look[channel] then rect(373,43,38,13,Color(values[1],values[2],values[3])) end
            text("红",16,116,label,red) text("绿",16,149,label,Color(122,255,166))
            text("蓝",16,182,label,blue) text("发光 %",16,215)
            text("灰色部位无法单独调色。",16,301,note,ice)
            text("改色保留红灯提示。可在属性页调整阵营。",16,325,note,ice)
        end
    end
    local presets=util.JSONToTable(file.Read(savePath,"DATA") or "{}")
    if not istable(presets) then presets={} end
    local pending,nameText=nil,""
    local function save()
        file.Write(savePath,util.TableToJSON(presets))
        menu.play("apply")
        pending=nil
        rebuild()
    end
    local function plans(r,v)
        local function stage(s)
            say("已载入「%s」，点应用后生效",s)
            tab=1
            rebuild()
        end
        for i,label in ipairs({"近战擂台","光线对决","卡欧斯首领"}) do
            button(page,12+(i-1)*138,32,132,31,label,function()
                if i==1 then v.style,v.melee,v.speed=1,190,110
                elseif i==2 then v.style,v.mana,v.skill=2,true,150
                else
                    v.side,v.solo,v.taken,v.regen,v.damage=2,true,65,3,135
                    v.look=table.Copy(chaos)
                end
                stage(L(label))
            end)
        end
        local name=entry(page,12,99,264,"预设名称",nameText,false,function(t)
            nameText=t:GetText()
            pending=nil
        end)
        name.hint="输入预设名，最多 18 个字"
        button(page,285,97,135,30,"保存到本机",function()
            local s=string.Trim(name:GetText())
            if #s==0 or utf8.len(s)>18 or s:find("[%c]") then say("请填写 1 到 18 个字的预设名") return end
            local key="p:"..s
            if presets[key] and pending~=key then pending=key say("同名预设已存在，再按保存确认覆盖") return end
            presets[key]={key=r.key,v=sheet.clean(v,r.damage)}
            say("已保存「%s」",s)
            nameText=""
            save()
        end)
        button(page,12,306,418,30,"再次生成该角色时沿用个人设置",function()r.remember=not r.remember end,function()return r.remember end)
        local p=scroll(page,12,142,418,154)
        local i=0
        for key,data in SortedPairs(presets) do
            if isstring(key) and key:sub(1,2)=="p:" and istable(data) and istable(data.v) and roster[data.key] then
                local s=key:sub(3)
                local a=create("DPanel",p,0,42*i,405,40)
                function a:Paint()
                    rect(0,0,405,40,navy)
                    fit(s,8,11,222,gold)
                    fit(L(roster[data.key].label),8,29,222,ice,tiny)
                end
                button(a,239,6,76,28,"载入",function()
                    local copy=sheet.clean(data.v,r.damage)
                    if r.key~=data.key then copy.moves=v.moves end
                    r.v=copy
                    stage(s)
                end)
                button(a,321,6,79,28,"删除",function()
                    if pending~="-"..key then pending="-"..key say("再点一次删除「%s」",s) return end
                    presets[key]=nil
                    say("已删除「%s」",s)
                    save()
                end)
                i=i+1
            end
        end
        function page:Paint()
            text("快捷玩法",15,15,label,gold)
            text("本机预设",15,83,label,gold)
            text("当前生命和能量不保存",417,83,tiny,ice,2)
            if i==0 then text("还没有保存的预设",220,212,note,ice,1) end

        end
    end
    rebuild=function()
        page:Clear()
        pending=nil
        page.Paint=function()end
        local ready=selected and selected.v~=nil
        map:SetVisible(ready or false)
        if ready then ({stats,skills,looks,plans})[tab](selected,selected.v) end
    end
    for i,t in ipairs({"属性","招式","外观","预设"}) do
        button(f,274+(i-1)*109,74,108,33,t,function()tab=i rebuild()end,function()return tab==i end,"tab")
    end
    menu.languageButton(create("DButton",f,817,19,102,30),note)
    button(f,928,18,36,32,"×",function()f:Close()end,nil,"close")
    button(f,177,76,64,25,"刷新",request)
    local function choose(r)
        selected=r
        say("")
        if not r.v then send(r,0) end
        rebuild()
    end
    local function showRows(filter)
        if IsValid(f.list) then f.list:Remove() end
        f.list=scroll(f,28,148,219,330)
        local i=0
        for _,r in ipairs(rows) do
            if string.find(string.lower(roster[r.key].label.." "..roster[r.key].en.." "..role(r).." "..r.key),filter,1,true) then
                local b=button(f.list,0,65*i,206,60,r.key.."#"..r.id,function() choose(r) end)
                b:SetTooltip(caption(r).."   "..role(r))
                local icon=Material("entities/npc_ufe_"..r.key..".png","smooth")
                function b:Paint(w,h)
                    local on=selected==r
                    if on or self:IsHovered() then
                        menu.button(w,h,on,self:IsHovered())
                        rect(0,0,3,60,on and gold or ice)
                    else rect(0,0,206,60,c.row) end
                    if not icon:IsError() then
                        surface.SetMaterial(icon) surface.SetDrawColor(color_white)
                        surface.DrawTexturedRect(px(7),px(7),px(46),px(46))
                    end
                    fit(caption(r),60,17,139,on and gold or ink,note)
                    text(role(r),60,37,tiny,ice)
                    text(r.own and "个人" or "全体",196,37,tiny,ice,2)
                    rect(60,49,136,3,dark)
                    rect(60,49,136*math.Clamp(r.hp/r.cap,0,1),3,r.hero and blue or red)
                end
                if r==selected then f.list:GetVBar():SetScroll(px(math.max(0,65*i-125))) end
                i=i+1
            end
        end
    end
    local search=entry(f,30,111,212,"查找人物","",false,function(t)
        showRows(string.lower(string.Trim(t:GetText())))
    end)
    search.hint="搜索名字、作品或编号"
    hook.Add("UFELanguageChanged",f,function()
        message=""
        showRows(string.lower(string.Trim(search:GetText())))
    end)
    local lock=button(f,744,447,208,29,"锁定机位",function()map:lock()end,function()return map.fixed end)
    local reset=button(f,577,505,164,34,"恢复跟随全体",function()
        send(selected,2)
    end)
    local apply=button(f,756,505,194,34,"应用到此人物",function()
        send(selected,1)
    end,nil,"apply")
    function f:Paint(w,h)
        menu.backdrop(self)
        menu.card(self,0,w,h)
        menu.heading("个人调节",k)
        rect(18,68,236,419,c.panel)
        rect(262,68,460,419,c.panel)
        rect(730,68,236,419,c.panel)
        rect(18,495,948,54,c.panel)
        text("场上角色",32,89,label)
        text(tostring(#rows),109,89,note,gold)
        local ready=selected and selected.v~=nil or false
        apply:SetEnabled(ready) reset:SetEnabled(ready) lock:SetVisible(ready)
        apply:SetAlpha(ready and 255 or 80) reset:SetAlpha(ready and 255 or 80)
        if not ready then
            text(selected and "读取中…" or "场上暂无可调节的角色",492,260,label,ice,1)
        else
            local r,v=selected,selected.v
            local d=roster[r.key]
            local e=Entity(r.id)
            if not IsValid(e) or e:GetCreationID()~=r.uid then e=nil end
            map:set(r.key,v.size,sheet.pack(v.look),e)
            fit(caption(r),744,89,209,ink,label)
            local hero=v.side==1 or v.side==0 and d.hero
            text(role(r),744,340,note,ice)
            text(hero and "正方" or "反派",952,340,note,hero and blue or red,2)
            text("当前生命",744,366,tiny,ice)
            text(r.hp.." / "..r.cap,952,366,tiny,ink,2)
            rect(744,380,208,3,dark)
            rect(744,380,208*math.Clamp(r.hp/r.cap,0,1),3,hero and blue or red)
            text(string.format(L("%.2f 倍  ·  约 %d 单位"),v.size/100,math.Round(map.height)),848,402,note,ink,1)
            text(map.fixed and "再次点击恢复自动取景" or "拖动旋转   滚轮缩放",848,428,tiny,ice,1)
        end
        fit(message~="" and message or L("关闭窗口会放弃未应用的更改。"),34,522,526,ice,note)
    end
    function f:sync(r,op)
        for i,old in ipairs(rows) do
            if same(old,r) then
                r.dist=old.dist
                for k,v in pairs(r) do old[k]=v end
                old.current,old.energy=nil,nil
                if selected==old then
                    if op>0 then
                        menu.play("apply")
                        say(op==1 and "已应用到「%s」" or "已恢复跟随全体",caption(old))
                    end
                    rebuild()
                end
                break
            end
        end
    end
    table.sort(rows,function(a,b)
        if a.id==focus or b.id==focus then return a.id==focus and b.id~=focus end
        if a.dist~=b.dist then return a.dist<b.dist end
        return a.id<b.id
    end)
    active=f
    showRows("")
    if rows[1] then choose(rows[1]) else rebuild() end
end
net.Receive("ufe_list",function()
    local first,last,focus=net.ReadBool(),net.ReadBool(),net.ReadUInt(16)
    if first then list={} end
    for i=1,net.ReadUInt(9) do
        local r=receive()
        r.hero,r.hp,r.cap,r.dist,r.own=net.ReadBool(),net.ReadUInt(24),net.ReadUInt(24),net.ReadUInt(16),net.ReadBool()
        if roster[r.key] then list[#list+1]=r end
    end
    if last then open(list,focus) end
end)
net.Receive("ufe_personal",function()
    if not IsValid(active) then return end
    local op=net.ReadUInt(2)
    if op==3 then
        notification.AddLegacy(L("目标已变化，正在刷新人物列表"),NOTIFY_HINT,3)
        request()
        return
    end
    local r=receive()
    r.own,r.hero,r.hp=net.ReadBool(),net.ReadBool(),net.ReadUInt(24)
    r.meter=net.ReadUInt(7)
    r.damage,r.moves={},{}
    for i=1,net.ReadUInt(6) do
        local id,name,damage,area=net.ReadUInt(12),net.ReadString(),net.ReadBool(),net.ReadString()
        r.damage[id]=damage
        r.moves[i]={id=id,name=name,area=area}
    end
    table.sort(r.moves,function(a,b)return a.id<b.id end)
    r.v=sheet.read(r.damage)
    r.remember=net.ReadBool()
    r.cap=r.v.hp
    active:sync(r,op)
end)
end
