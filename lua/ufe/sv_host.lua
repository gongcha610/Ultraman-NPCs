-- Human forms are support NPCs. Never leave an invisible second combatant
-- behind while their Ultra is active.
local host={}
local forms={nx_km0="nx_aps",nx_kmn="nx_aps",nx_hmy="nx_jns",nx_ren="nx_blu",nx_nag="nx_aps",ps04_crew1="ps04_ultra"}
local up=Vector(0,0,1)

function host.hit(e,b,loss,now)
    local form=forms[e.UFEUnit.key]
    if not form then return end
    local last=e.UFEWeak
    e.UFEWeak=nil
    if e.UFEDriver or not e.UFEUnit.hero or not IsValid(b) or not b.IsUFE or b.UFEDead or b:Health()<=0
        or b.UFEDef.hero or b:UFEUltraBody() or loss*200>b:GetMaxHealth() or not b:UFEAutoHost(form) then return end
    local n=last and last.foe==b and now-last.time<=3 and last.n+1 or 1
    if n==3 then return form end
    e.UFEWeak={foe=b,n=n,time=now}
end

local function clear(e,pos,r,h)
    local tr=util.TraceHull({start=pos,endpos=pos,mins=Vector(-r,-r,1),maxs=Vector(r,r,h+1),
        mask=MASK_NPCSOLID,filter=e})
    return not tr.Hit and not tr.StartSolid and util.IsInWorld(pos+up*h)
end

local function replace(e,class,pos,data)
    local other=ents.Create(class)
    if not IsValid(other) then return end
    local p=e:GetCreator()
    if IsValid(p) then other:SetCreator(p) end
    other:SetAngles(Angle(0,e:GetAngles().y,0))
    other:SetPos(pos)
    other.UFEHost=data
    other:Spawn()
    if not IsValid(other) or other.UFEDead then return end
    other:Activate()
    if e.UFEEscort then hook.Run("UFESquadTransfer",e,other) end
    undo.ReplaceEntity(e,other)
    cleanup.ReplaceEntity(e,other)
    if IsValid(p) and p:IsPlayer() and p.AddCount then p:AddCount("npcs",other) end
    e:Remove()
    return other
end

function host.cancel(e)
    e.UFEChanging,e.UFEWeak=nil,nil
    e:SetBodygroup(1,0)
end

function host.room(e,b,form)
    local s,d=b:UFEAutoHost(form)
    return s and e.loco:IsOnGround() and clear(e,e:GetPos(),s==.3 and 13 or d.r*s,s==.3 and 72 or d.h*s)
end

function host.change(e,now)
    local a=e.UFEChanging
    local b=a.foe
    if not e.UFEDriver and e.UFEUnit.hero and IsValid(b) and not b.UFEDead and b:Health()>0 and not b.UFEDef.hero
        and not b.UFEAway and not b.UFEViewing and not b:UFEUltraBody() and b:UFEAutoHost(a.form) then
        if now<a.ready then return true end
        if host.room(e,b,a.form) then
            local key=e.UFEUnit.key
            local actor=replace(e,"npc_ufe_"..a.form,e:GetPos(),{key=key,hp=e:Health(),custom=e.UFEPersonal,
                komon=key=="nx_km0" or key=="nx_kmn",last=now})
            if actor then
                actor.UFETarget=b
                actor:UFEEffect(17,actor:WorldSpaceCenter(),1)
                return true
            end
        end
    end
    host.cancel(e)
end

local function landing(e,p)
    local ground=util.TraceHull({start=p,endpos=p-up*6500,mins=Vector(-14,-14,0),maxs=Vector(14,14,8),
        mask=MASK_NPCSOLID,filter=e})
    if ground.Hit and not ground.HitSky and not ground.StartSolid and ground.HitNormal.z>.7
        and (not IsValid(ground.Entity) or ground.Entity:IsWorld())
        and bit.band(util.PointContents(ground.HitPos+up*5),MASK_WATER)==0
        and clear(e,ground.HitPos,14,74) then return ground.HitPos end
end

function host.back(e,now)
    local p=e:GetPos()
    if e.UFEAway then p=landing(e,p) or e.UFEAway.home end
    if not clear(e,p,14,74) then return end
    local data=e.UFEHost
    local life=math.max(1,e:Health()/e:GetMaxHealth()*data.hp)
    local person=replace(e,"npc_ufes_"..data.key,p)
    if not person then return end
    person:UFEEdit(data.custom,math.Round(life))
    person.UFERestUntil=now+12
    local light=EffectData()
    light:SetOrigin(person:WorldSpaceCenter())
    util.Effect("cball_explode",light,true,true)
    return true
end

function host.step(e,foe,now,flight,setForm)
    local data=e.UFEHost
    if foe then
        data.last=now
        if data.komon and e.UFEId=="nx_aps" and foe.IsUFE and not foe:UFEUltraBody() and not e.UFECompact then
            local _,d=e:UFEAutoHost("nx_noa")
            if data.foe~=foe then data.foe,data.since=foe,now end
            if d and now-data.since>=6 and (foe:Health()>=e:GetMaxHealth()*1.35 or e:Health()<=e:GetMaxHealth()*.5)
                and clear(e,e:GetPos(),e.UFEDef.r,d.h*e.UFESize) then
                setForm(e,"nx_noa")
                e.UFEPreviousAttack,e.UFELastAttack,e.UFELastSpecial=nil,nil,nil
                e:UFEPlay(e.UFEData.motion.idle,"idle")
                e:UFEEffect(17,e:WorldSpaceCenter(),1)
                return true
            end
        end
        return
    end
    data.foe=nil
    if now-data.last<5 or not e.loco:IsOnGround() or e.UFEHunt or e.UFEPatient or e.UFEWon then return end
    local leaving=flight.depart(e)
    if leaving==false then data.last=now return end
    if not leaving then return host.back(e,now) end
    return true
end

return host
