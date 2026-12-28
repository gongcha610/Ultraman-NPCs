local fight={}

function fight.mode(choice,game)
    if choice==1 or choice==2 or choice==3 then return choice end
    return game=="fer" and 2 or game=="fe0" and 3 or 1
end

-- In the side camera "toward" flips with the fighters.
function fight.tier(buttons,side)
    local lr=bit.band(buttons,IN_MOVELEFT+IN_MOVERIGHT)
    if side and side~=0 then
        if bit.band(buttons,IN_BACK)~=0 then return 2 end
        if lr==IN_MOVELEFT then return side==1 and 3 or 1 end
        if lr==IN_MOVERIGHT then return side==1 and 1 or 3 end
    else
        if bit.band(buttons,IN_FORWARD)~=0 then return 1 end
        if bit.band(buttons,IN_BACK)~=0 then return 3 end
        if lr~=0 then return 2 end
    end
end

function fight.gather(buttons)
    return bit.band(buttons,IN_SPEED+IN_FORWARD+IN_BACK+IN_MOVELEFT+IN_MOVERIGHT)==IN_SPEED
end

function fight.chargeSlots(data,limits)
    -- Keep Gaia's empty first slot and Cosmos's two moves at the same cost.
    local slots,last={},0
    for _,id in ipairs(data.finishers) do
        local m=data.skills[id][7]
        if m.kind~="team" then
            local i=1
            while limits and limits[i] and limits[i]<m.cost do i=i+1 end
            while slots[i] do i=i+1 end
            slots[i]=id
            last=math.max(last,i)
        end
    end
    return slots,math.ceil(last/3)
end

function fight.slot(data,tier,style,limits)
    if style==2 then
        local slots=fight.chargeSlots(data,limits)
        if slots[tier] then return slots[tier],"finishers" end
        return
    end
    -- Several rosters list the same attack as both a projectile and a
    -- finisher. Keep a dedicated projectile first, or one shared opener.
    local ids,finish,opener={},{},nil
    for _,id in ipairs(data.finishers) do finish[id]=true end
    for _,id in ipairs(data.ranged) do
        local meta=data.skills[id][7]
        if meta.kind~="team" then
            if finish[id] then
                opener=opener or id
                finish[id]="shared"
            else ids[#ids+1]={id,"ranged",meta.cost,1} end
        end
    end
    local basic=#ids>0
    for _,id in ipairs(data.finishers) do
        local meta=data.skills[id][7]
        if meta.kind~="team" then
            local quick=basic and finish[id]=="shared" or not basic and id==opener
            ids[#ids+1]={id,quick and "ranged" or "finishers",meta.cost,quick and 2 or 3}
        end
    end
    if #ids==0 then return end
    table.sort(ids,function(a,b)
        if a[4]~=b[4] then return a[4]<b[4] end
        if a[3]~=b[3] then return a[3]<b[3] end
        return a[1]<b[1]
    end)
    local pick=tier==1 and 1 or tier==3 and #ids or math.ceil((#ids+1)*.5)
    return ids[pick][1],ids[pick][2]
end

function fight.page(names,index)
    local pages=math.ceil(#names/4)
    return table.concat(names,"\n",4*index+1,math.min(#names,4*index+4)),
        pages>1 and (index+1).."/"..pages or ""
end

function fight.level(limits,amount,reserve)
    if not limits then return math.floor(math.min(1,math.max(0,reserve or 1))*3) end
    for i=#limits,1,-1 do
        if amount>=limits[i] then return i end
    end
    return 0
end

function fight.boost(seconds)
    return math.min(1,math.max(0,(seconds-.1)/.62))
end

return fight
