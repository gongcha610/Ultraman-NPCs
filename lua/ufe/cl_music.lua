return function(roster)
local themes=include("ufe/music.lua")
local enabled=CreateClientConVar("ufe_battle_music","1",true,false,"附近的 NPC 战斗时播放背景音乐",0,1)
local station,current,waiting,wanted
local volume,nextScan,keepUntil=0,0,0
local function stop()
    if IsValid(station) then station:Stop() end
    station,current,waiting,wanted=nil,nil,nil,nil
    volume,nextScan,keepUntil=0,0,0
end
cvars.AddChangeCallback("ufe_battle_music",function(_,_,value)
    if tonumber(value)==0 then stop() end
end,"ufe_duel_music")
hook.Add("PreCleanupMap","ufe_duel_music",stop)
hook.Add("ShutDown","ufe_duel_music",stop)

-- Pick one nearby fight, even in a crowd. Use the opponent's original
-- low-health threshold as a proportion of its adjusted maximum health.
local function nearby(now)
    local listener=LocalPlayer()
    if not IsValid(listener) then return end
    local pos=listener:EyePos()
    local best,chosen,climax
    for _,e in ipairs(ents.FindByClass("npc_ufe_*")) do
        if e:GetNWFloat("UFEBattleUntil")>now and e:Health()>0 then
            local b=e:GetNWEntity("UFEFighting")
            if IsValid(b) and b.IsUFE and b:Health()>0 then
                local dist=math.min(pos:DistToSqr(e:GetPos()),pos:DistToSqr(b:GetPos()))
                local limit=math.min(15000,2250*math.max(1,e:GetModelScale(),b:GetModelScale()))
                if dist<limit*limit and (not best or dist<best) then
                    local aKey,bKey=e:GetUFEForm(),b:GetUFEForm()
                    if e:GetClass()=="npc_ufe_fe0_baba" then aKey="fe0_baba" end
                    if b:GetClass()=="npc_ufe_fe0_baba" then bKey="fe0_baba" end
                    local aDef,bDef=roster[aKey],roster[bKey]
                    local aSide,bSide=e:GetUFESide(),b:GetUFESide()
                    local aHero=aSide==1 or aSide==0 and aDef and aDef.hero
                    local bHero=bSide==1 or bSide==0 and bDef and bDef.hero
                    if aDef and bDef and aHero~=bHero then
                        local ap=e:Health()/math.max(1,e:GetMaxHealth())
                        local bp=b:Health()/math.max(1,b:GetMaxHealth())
                        local alow=ap<(aDef.g=="asc" and .31 or (aDef.g=="fe3" and 85 or 256)/aDef.hp)
                        local blow=bp<(bDef.g=="asc" and .31 or (bDef.g=="fe3" and 85 or 256)/bDef.hp)
                        local useA=aHero
                        if alow or blow then useA=ap>bp end
                        local pair=themes[useA and aKey or bKey] or (useA and aDef or bDef).theme
                        if pair then
                            best,climax=dist,alow or blow
                            chosen=pair[climax and 2 or 1]
                        end
                    end
                end
            end
        end
    end
    return chosen,climax
end

local function play(name)
    local token={}
    waiting=token
    sound.PlayFile("sound/ufe/music/"..name..".mp3","noplay noblock",function(ch,err,desc)
        if waiting~=token or not enabled:GetBool() or wanted~=name then
            if IsValid(ch) then ch:Stop() end
            if waiting==token then waiting=nil end
            return
        end
        waiting=nil
        if not IsValid(ch) then
            MsgN("[UFE] "..name.."  "..tostring(err).." "..tostring(desc))
            nextScan=CurTime()+8
            wanted=nil
            return
        end
        station,current,volume=ch,name,0
        ch:SetVolume(0)
        ch:EnableLooping(true)
        ch:Play()
    end)
end

hook.Add("Think","ufe_duel_music",function()
    if not enabled:GetBool() then return end
    local now=CurTime()
    if now>=nextScan then
        nextScan=now+.42
        local name,climax=nearby(now)
        if not name then
            wanted=nil
            keepUntil=0
        elseif not wanted or now>=keepUntil or (climax and now>=keepUntil-7) then
            if wanted~=name then keepUntil=now+12 end
            wanted=name
        end
    end
    if IsValid(station) then
        local target=wanted==current and .23 or 0
        volume=math.Approach(volume,target,FrameTime()*(target>0 and .21 or .31))
        station:SetVolume(volume)
        if target==0 and volume==0 then
            station:Stop()
            station,current=nil,nil
        end
    elseif wanted and not waiting then play(wanted) end
end)
end
