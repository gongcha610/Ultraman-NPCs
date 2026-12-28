return function(ENT, roster,squad)
local cache = {}
local fight=include("ufe/fight.lua")
local audio=include("ufe/sv_audio.lua")
local travel=include("ufe/strike_travel.lua")
local anchorLimit=480
local function stageCombat(def)
    return def.g=="nx" or def.g=="asc" or def.g=="ps04" or def.g=="dx"
end
local forms=include("ufe/sv_forms.lua")
local flight=include("ufe/sv_flight.lua")
local host=include("ufe/sv_host.lua")
local enter=include("ufe/sv_intro.lua")
local drop=include("ufe/sv_drop.lua")
local touchProps=include("ufe/sv_props.lua")
local soil=include("ufe/sv_soil.lua")
local clash=include("ufe/sv_clash.lua")
local air=include("ufe/sv_aircatch.lua")
local rayClock=include("ufe/ray_clock.lua")
local helpers = include("ufe/helpers.lua")
local support = include("ufe/support.lua")
local timers = include("ufe/timers.lua")
-- Match the source cue and its loop duration. Alternate forms share the bank.
local alarms={}
local function alarm(bank,clip,seconds,ids)
    local name=type(clip)=="number" and string.format("%03d",clip) or clip
    local cue={"ufe/"..bank.."/"..name..".wav",seconds}
    for id in ids:gmatch("%S+") do alarms[id]=cue end
end
alarm("fe3",71,1.501,"fe3_zof asc_zof")
alarm("fe3",85,1.913,"fe3_man asc_man ps04_ultra ps04_ultraa ps04_ultrac")
alarm("fe3",119,1.704,"fe3_jack asc_jak ps04_ultraj")
alarm("fe3",145,.393,"fe3_ace asc_ace")
alarm("fe3",178,.715,"fe3_taro asc_tar")
alarm("fe3",202,.775,"fe3_leo asc_leo")
alarm("fe3",231,.849,"fe3_eity asc_m80")
alarm("fe3",252,.615,"fe3_tiga fe3_tiga_p fe3_tiga_s fe3_evil asc_tga asc_tgp asc_tgs")
alarm("fe3",284,1.001,"fe3_dyna fe3_dyna_m fe3_dyna_s fe3_idyna asc_dna asc_dns asc_dnm")
alarm("fe3",317,.615,"fe3_gaia fe3_gaia2 fe3_gaia_s asc_gaa")
alarm("fe3",349,.875,"fe3_agul fe3_agul2 asc_ag2")
alarm("fe3",371,.708,"fe3_cos fe3_cos_e fe3_cos_f asc_cos")
alarm("fe3",399,.691,"fe3_jus fe3_jus_c")
alarm("fe3",673,.748,"fe3_astra")
alarm("fer",90,1.913,"fer_man fer_cman")
alarm("fer",126,.715,"fer_taro fer_ctaro")
alarm("fer",159,.615,"fer_tiga fer_tiga_p fer_tiga_s")
alarm("fer",190,.615,"fer_gaia fer_gaia_s")
alarm("fer",218,.875,"fer_agul")
alarm("fer",238,.708,"fer_cos fer_cos_c fer_cos_e")
alarm("fe0",95,2.147,"fe0_dady")
alarm("fe0",110,1.535,"fe0_zof ps04_zofy")
alarm("fe0",125,1.806,"fe0_man")
alarm("fe0",157,1.704,"fe0_jack")
alarm("fe0",177,.393,"fe0_ace")
alarm("fe0",201,.715,"fe0_taro")
alarm("fe0",220,.775,"fe0_leo")
alarm("fe0",238,1.247,"fe0_mebi asc_mbi")
-- Temporary family cues until the corresponding warning samples are identified.
alarm("timer","nexus",.91,"nx_aps nx_blu nx_jns nx_nxj asc_nex")
alarm("timer","noa",.97,"nx_noa")
alarm("timer","zero",.88,"asc_abz asc_acz asc_axe asc_lmz")
alarm("timer","legend",1.13,"fe3_lege")
alarm("timer","max",.94,"asc_max")
alarm("timer","seven",.68,"asc_sev")
alarm("timer","zeas",.83,"dx_zeas")
alarm("timer","beli",1.04,"dx_beli")
alarm("timer","shad",.94,"dx_shad")
alarm("timer","king",1.19,"dx_king")
local disabled = GetConVar("ai_disabled")
local ignorePlayers = GetConVar("ai_ignoreplayers")
local function flat(v)
    v.z = 0
    return v
end
local function live(e)
    if not IsValid(e) or e.UFEDead or e.UFEViewing or e.UFEAway or e:Health() <= 0 then return false end
    if e:IsPlayer() then return e:Alive() and not ignorePlayers:GetBool() end
    return e.IsUFE or e:IsNPC() or e:IsNextBot()
end
local function pick(t) return t[math.random(#t)] end
-- In a crowded fight a bystander can intercept a beam and take a hit
-- without turning into a wall. Solid scenery and props still block it.
local function scenery(e)
    return not (e.IsUFE or e:IsNPC() or e:IsNextBot() or e:IsPlayer())
end
local function visible(a,b,filter,point)
    local tr=util.TraceLine({start=a:WorldSpaceCenter(),endpos=point or b:WorldSpaceCenter(),filter=filter or {a,b},mask=MASK_SOLID})
    local hit=tr.Entity
    if tr.Hit and hit and not b.IsUFE then hit=a:UFETraceActor(hit) end
    return not tr.Hit or hit==b,hit
end
local function direction(a, b)
    return flat(b:GetPos()-a:GetPos()):GetNormalized()
end
local function distance(a, b)
    return a:GetPos():Distance(b:GetPos())
end
local function center(ent)
    if ent.IsUFE then return ent:GetPos() + Vector(0, 0, ent.UFEDef.h*.57) end
    return ent:WorldSpaceCenter()
end
local function projectile(sp)
    local info=sp[7]
    return sp[4]>0 and info.area~="contact" and info.area~="trap" and info.kind~="team"
        and info.kind~="pacify" and sp[2]~="rush" and sp[2]~="upgrade"
end

function ENT:UFEDoorCanShoot(foe)
    local w=self.UFEDoorShot
    if w and w.foe==foe and w.misses>=2 then return false end
    local d=self.UFEData
    for _,key in ipairs({"ranged","quick","finishers"}) do
        for _,id in ipairs(d[key] or {}) do
            if projectile(d.skills[id]) and d.skills[id][7].cost<=self.UFEGauge then
                if not visible(self,foe) then return false end
                local tr=util.TraceHull({start=center(self),endpos=center(foe),
                    mins=Vector(-1,-1,-1),maxs=Vector(1,1,1),filter={self,foe},mask=MASK_SOLID})
                if tr.Hit and self:UFETraceActor(tr.Entity)~=foe then return false end
                if not w or w.foe~=foe then self.UFEDoorShot={foe=foe,misses=0} end
                return true
            end
        end
    end
    return false
end

local function incoming(e,foe)
    return e.UFEDef.hero and foe.IsUFE and foe.UFETarget==e and foe.UFEState=="special" and not foe.UFEReleased and foe.UFEActiveSkill and foe.UFEActiveSkill[7].kind~="upgrade" and foe.UFEHitFrame
end
local function unblockable(info,step)
    local hit=info.hits[step or 1]
    return info.pierceGuard or hit and hit[2]==9999 or false
end
local function guarding(e)
    -- Luna's only close attacks are counters. Cover their opening movement.
    return e.UFEState=="guard" or (e.UFEId=="fe3_cos" and e.UFEState=="attack" and e.UFEFrame<69)
end
local lastShake=setmetatable({},{__mode="k"})
function ENT:UFEQuake(at,power,outward,contact)
    if self.UFEViewing or power<=0 then return end
    local now=CurTime()
    local s=self.UFESize or 1
    local giant=math.Clamp(math.log(s)/1.9,0,1.35)
    local stride=self.UFEState=="walk" or self.UFEState=="run"
    local load=(self.UFEWaterPace or 1)*(giant>0 and stride and (.86+.28*math.random()) or 1)
    local amp=math.min(5,1.32*power*math.sqrt(s)*load)
    local radius=math.Clamp((650+355*power)*s*(1+.65*giant),150,28000)
    local shake=contact and math.min(5,amp*1.65) or amp
    local strong=power>1.2
    local duration=contact and (strong and .145 or .09) or (strong and .21 or .125)
    local frequency=contact and (strong and 28 or 34) or (strong and 19 or 23)
    -- Vary the impulse only after the animation reaches contact.
    local tempo=.8+.4*math.random()
    frequency=frequency*tempo*(1-.13*giant)
    duration=duration*(1.09-.45*(tempo-.8))
    local gap=contact and duration or giant>0 and (stride and .165 or .12)/tempo or .12
    -- Allow a quick second foot plant from the same giant. A crowd
    -- still shares the longer cooldown, with priority for a nearby hit.
    local walker=giant>0 and stride and self
    local groups={}
    for _,ply in ipairs(player.GetAll()) do
        local pilot=ply.UFEDriver and ply.UFEDriver.actor
        local listener=IsValid(pilot) and pilot:WorldSpaceCenter() or ply:EyePos()
        local strength=shake*(1-(listener-at):Length()/radius)
        local last=lastShake[ply]
        if strength>.04 and (not last or now>=last.untilTime or strength>last.power*1.75
            or walker and last.walker==walker and now>=last.nextPlant
            or contact and not last.contact and strength>=last.power*.6) then
            lastShake[ply]={power=strength,untilTime=now+gap,contact=contact,walker=walker,nextPlant=now+.115}
            local pct=math.Clamp(ply:GetInfoNum("ufe_screen_shake",100),0,100)
            if pct>0 then
                groups[pct]=groups[pct] or RecipientFilter()
                groups[pct]:AddPlayer(ply)
            end
        end
    end
    for pct,listeners in pairs(groups) do
        util.ScreenShake(at,shake*pct/100,frequency,duration,radius,true,listeners)
        if giant>0 then
            -- A low, damped pulse under the initial Source impact.
            net.Start("ufe_tremor",true)
            net.WriteVector(at)
            net.WriteFloat(radius)
            net.WriteFloat(giant*(.56+math.sqrt(math.min(3.2,power))*1.18)*load*pct/100)
            net.WriteFloat(frequency)
            net.Send(listeners)
        end
    end
    if amp<.5 or now<(self.UFENextRattle or 0) then return end
    self.UFENextRattle=now+.12
    local reach=math.min(giant>0 and 3200 or 1100,(195+85*power)*s*(1+.55*giant))
    if giant>0 then
        -- A giant's firing hand can be thousands of units above the props.
        -- Start at the first floor, never the other side of a ceiling.
        local ground=util.TraceLine({start=at+Vector(0,0,2),endpos=at-Vector(0,0,214*s),mask=MASK_SOLID_BRUSHONLY})
        if ground.Hit and not ground.StartSolid then at=ground.HitPos end
    end
    local moved=0
    for _,e in ipairs(ents.FindInSphere(at,reach)) do
        if e:GetClass()=="prop_physics" and now>=(e.UFENextRattle or 0) and not IsValid(e:GetParent()) and not e:IsPlayerHolding() then
            local phys=e:GetPhysicsObject()
            if IsValid(phys) and phys:IsMotionEnabled() and phys:GetMass()<=75+295*math.min(1,giant)
                and phys:GetVelocity():LengthSqr()<900 and not constraint.HasConstraints(e) then
                local p=e:WorldSpaceCenter()
                local pulse=math.min(46,18+13*amp)
                if giant>0 then
                    local mass=math.max(1,phys:GetMass())
                    local jump=math.min(164,pulse+giant*(59+40*math.sqrt(power)*load))
                    local damping=math.min(1,(23/mass)^.75)
                    pulse=jump*(1-math.min(1,giant)*(1-damping))
                end
                local push=pulse*(1-(p-at):Length()/reach)
                if push>6 and not util.TraceLine({start=at+Vector(0,0,2),endpos=p,mask=MASK_SOLID_BRUSHONLY}).Hit then
                    phys:Wake()
                    local impulse=Vector(0,0,push)
                    if outward then impulse=impulse+flat(p-at):GetNormalized()*push*(.88-.59*math.min(1,giant)) end
                    phys:AddVelocity(impulse)
                    e.UFENextRattle=now+.32
                    moved=moved+1
                    if moved>=(giant>0 and 24 or 8) then break end
                end
            end
        end
    end
end

hook.Add("UFEVehicleBlast","ufe_vehicle_quake",ENT.UFEQuake)

-- Increase the audible radius for giants without raising near-field volume.
local function soundLevel(base,s)
    return math.min(125,base+math.floor(20*math.log(math.max(1,s))/math.log(10)+.5))
end

function ENT:UFECue(sample,volume,pitch,bound)
    local path=audio.path(sample)
    self:EmitSound(path,soundLevel(85,self.UFESize),pitch or 100,volume,CHAN_AUTO)
    if bound or self.UFEViewing then
        self.UFEBoundCues=self.UFEBoundCues or {}
        self.UFEBoundCues[path]=true
    end
end

-- Walk/run clips can continue briefly after hitting a wall or stopping.
local function canPlant(e)
    if e.UFEAirborne or e.UFEDrop or not e.loco:IsOnGround() then return false end
    if e.UFESize>1 and (e.UFEState=="walk" or e.UFEState=="run") then
        return e.loco:GetVelocity():Length2D()>=4*e.UFESize
    end
    return true
end

local function stepCue(e,toe)
    if not e.UFEClip or e.UFEClip.stepSound or (e.UFEWaterDepth or 0)>0 or CurTime()<(e.UFENextStep or 0) then return end
    local hover=e.UFEId=="fe3_sb" or e.UFEId=="fer_ncd2"
    local roll=e.UFEId=="asc_bul" or e.UFEId=="fer_bul" or e.UFEId=="dx_bul" or e.UFEId=="dx_dt"
    if not toe and not e.UFEViewing and not hover and not (roll and canPlant(e)) then return end
    if not e.UFEViewing and e.loco:GetVelocity():Length2D()<4*e.UFESize then return end
    if hover or roll then
        e.UFENextStep=CurTime()+.58
        e:UFECue(hover and 450 or 22,.21,hover and 90 or 76)
        return
    end
    e.UFENextStep=CurTime()+.095
    e.UFEOtherSole=not e.UFEOtherSole
    local effort=e.UFEState=="run" and .38 or .26
    local pitch=math.Clamp(100-9*math.log(e.UFESize),78,116)+(e.UFEOtherSole and 2 or -2)
    local step=e.UFEDef.stepSound
    e:UFECue(step and "dx/"..step or (e.UFEOtherSole and 88 or 89),effort,pitch)
end

local function giantStep(e,toe,power)
    local now=CurTime()
    if now<(e.UFENextPlant or 0) or not canPlant(e) then return end
    e.UFENextPlant=now+.115
    if not power then
        local run=e.UFEState=="run"
        local pace=e.loco:GetVelocity():Length2D()/e:UFEGroundSpeed(run and 300 or 135)
        power=(run and .86 or .32)*math.Clamp(.72+.28*pace,.72,1.12)
    end
    e:UFEQuake(toe or e:GetPos(),power)
end

local function actorSound(ent, id, volume, voice)
    if id == nil or id < 0 then return end
    local defStep=ent.UFEData.steps[id]
    local level=math.Clamp((volume or 86)/114,.12,1)
    if defStep then
        local moving=ent.UFEState=="run" or ent.UFEState=="walk"
        if CurTime()<(ent.UFENextStep or 0) or moving and ent.UFESize>1 and not canPlant(ent) then return end
        ent.UFENextStep=CurTime()+.095
        -- With a measured sole position the matching foot event owns the impact.
        local measured=moving and ent.UFEClip and ent.UFEClip.soleSteps
        if moving and not measured then
            local toe
            if not ent.UFEData.soles[ent.UFEIndex] and (ent.UFEWaterDepth or 0)==0 then
                toe=ent:UFEFootfall(ent.UFEState=="run" and 1 or .68)
            end
            if ent.UFESize>1 then giantStep(ent,toe)
            else ent:UFEQuake(ent:GetPos(),ent.UFEState=="run" and .86 or .32) end
        end
        if (ent.UFEWaterDepth or 0)>0 then
            if not measured then ent:UFEWetImpact(ent:GetPos(),ent.UFEState=="run" and .81 or .55) end
            return
        end
        level=level*.46
    elseif id==(ent.UFEDef.g=="fer" and 19 or 16) then level=level*.72 end
    local state=ent.UFEState
    local call=ent.UFEClip and ent.UFEClip.hasCall==id
    if not ent.UFEViewing and (voice or call) and (state=="hurt" or state=="fall" or state=="stun") then
        -- Authored cries and fallback cries share one voice and one cooldown.
        local now=CurTime()
        local light=state=="hurt"
        if now<(ent.UFENextHurtCry or 0) and (light or now<(ent.UFELastHurtCry or 0)+1.1) then return end
        local entry=ent.UFEData.painVoice
        ent.UFELastHurtCry=now
        ent.UFENextHurtCry=now+math.max(light and 2.4 or 1.7,entry and entry[2]+.14 or 0)
        voice,level=true,math.min(level,light and .38 or .56)
    elseif ent.UFEDef.g=="nx" and state=="attack" then
        if call then voice,level=true,math.min(level,.61)
        elseif id==105 or id==106 then level=math.min(level,.39) end
    end
    local channel=defStep and CHAN_BODY or voice and CHAN_VOICE or CHAN_AUTO
    -- PS2 character effects start at 38. Keep shared contact sounds on FE3.
    local bank=id<38 and ent.UFEDef.audioBank or voice and ent.UFEDef.voiceBank or ent.UFEDef.cueBank or ent.UFEDef.g
    local path="ufe/"..bank.."/"..string.format("%03d.wav",id)
    if ent.UFEViewing then
        ent.UFEBoundCues=ent.UFEBoundCues or {}
        ent.UFEBoundCues[path]=true
    end
    ent:EmitSound(path,soundLevel(defStep and 82 or 86,ent.UFESize),100,level,channel)
end

-- Use the actor's voice channel independently of swishes, weapons and impacts.
-- The clock belongs to this action, so an interruption cancels a pending cry.
function ENT:UFEActionVoice(now,state)
    local d,def=self.UFEData,self.UFEDef
    local pain=state=="hurt" or state=="fall" or state=="dead" or state=="stun"
    local entry
    if pain then
        entry=d.painVoice
        if not entry then return end
    else
        if state=="attack" and now<(self.UFENextEffort or 0) then return end
        local list=state=="attack" and def.attackSounds or d.idleSounds
        if not list or #list==0 then return end
        self.UFEEffort=(self.UFEEffort or 0)%#list+1
        entry=list[self.UFEEffort]
    end
    self.UFENextEffort=now+math.Clamp(entry[2]+.19,.73,2.35)
    actorSound(self,entry[1],pain and 77 or state=="attack" and 69 or 87,true)
end

local quiet={rest=true,taunt=true,victory=true}

local function ambientVoice(e,now,id,vol,length)
    if now<(e.UFENextVoice or 0) then return end
    -- Leave a gap between calls even when several actors share a patrol area.
    for _,v in ipairs(ents.FindInSphere(e:GetPos(),math.Clamp(810*math.sqrt(e.UFESize),540,2000))) do
        if v~=e and (v.UFEVoiceUntil or 0)>now then
            e.UFENextVoice=v.UFEVoiceUntil+math.Rand(.25,2)
            return
        end
    end
    e.UFEVoiceUntil=now+(length or 3.5)+1.4
    e.UFENextVoice=now+math.Rand(15,26)
    e.UFEVoicePath="ufe/"..(e.UFEDef.voiceBank or e.UFEDef.g).."/"..string.format("%03d.wav",id)
    actorSound(e,id,vol,true)
end

-- Approach windows from PSP stage motion, in compiled 60 Hz frames.
-- Only follow the live gap, never the camera cuts in the stage track.
local runStart={
    asc_4=12,asc_34=6,asc_54=14,asc_64=26,asc_74=188,asc_92=106,
    asc_114=56,asc_124=12,asc_132=0,asc_133=50,asc_164=10,asc_174=8,
    asc_212=20,asc_232=0,asc_233=48,asc_242=74,asc_243=42,asc_244=46,
    asc_302=0,asc_314=0,asc_344=44,asc_384=8,asc_464=10,asc_472=0,
    asc_474=0,asc_532=74,asc_533=42,asc_544=14,asc_554=82,asc_572=230,
    asc_574=68,asc_584=222,asc_594=178,asc_604=146,asc_624=222,
}

-- First held pose after the wind-up, measured on both hands and head.
-- Use the same release frame for damage, AI telegraphs and the client.
local heldPose={
    fe3_ace={[454]=120},
    fe3_agul={[472]=403,[468]=259},
    fe3_agul2={[472]=403,[468]=259},
    fe3_bal={[398]=60},
    fe3_bem={[394]=114},
    fe3_cos_e={[465]=329},
    fe3_dsev={[403]=139},
    fe3_eity={[441]=104,[439]=61},
    fe3_evil={[409]=324,[413]=34},
    fe3_gaia={[462]=395,[466]=249},
    fe3_gaia2={[462]=395,[466]=249},
    fe3_gaia_s={[462]=395},
    fe3_gb={[386]=147},
    fe3_golz={[390]=74},
    fe3_idyna={[405]=54,[401]=40},
    fe3_jack={[458]=34,[460]=34},
    fe3_jus_c={[458]=413},
    fe3_kj={[401]=77},
    fe3_leo={[447]=200,[449]=104},
    fe3_mag={[397]=314},
    fe3_man={[462]=27},
    fe3_robo={[404]=157},
    fe3_sev={[452]=39,[454]=57,[456]=259,[446]=54,[464]=20},
    fe3_taro={[455]=57},
    fe3_zof={[450]=209,[456]=149},
    fe0_ace={[191]=120},
    fe0_hipo={[153]=53},
    fe0_jack={[189]=34},
    fe0_man={[201]=27},
    fe0_sev={[197]=54,[199]=39},
    fe0_taro={[202]=355},
    fe0_temp={[149]=52},
    fe0_zof={[172]=149,[174]=209},
    fer_agul={[7]=485},
    fer_ctaro={[7]=507},
    fer_rtai1={[4]=425},
    fer_taro={[6]=507},
    fer_tyrant={[4]=423},
}
local function heavyStrike(def,power,response)
    -- ASC tags the finisher with reaction 12. Base attack varies by fighter.
    if def.g=="asc" then return response==12 end
    if def.g=="dx" then return response==5 end
    return power*256/def.unit>=38
end
local function setForm(self,key)
    local def = roster[key]
    self:SetModel(def.model)
    if not cache[key] then
        local data=include("ufe/data/" .. key .. ".lua")
        if def.g=="asc" then
            for _,sp in pairs(data.skills) do
                if sp[2]=="rush" then sp[7].approach=runStart[sp[7].fx] end
            end
        end
        local releases=heldPose[def.template or key]
        if releases then
            for id,frame in pairs(releases) do
                local skill=data.skills[id]
                if skill and frame>skill[3] and frame<data.clips[id][1] then skill[3]=frame end
            end
        end
        data.steps={}
        data.soles={}
        data.feet={}
        for _,name in ipairs({"walk","run","back","left","right"}) do
            local id=data.motion[name]
            if id and id~=data.motion.idle then
                local clip=data.clips[id]
                local first,multiple
                for _,e in ipairs(clip[3]) do
                    if e[2]==16 then
                        data.steps[e[3]]=true
                        clip.stepSound=true
                    end
                    if e[2]==16 or e[2]==20 then
                        first=first or e[1]
                        if e[1]~=first then multiple=true end
                    end
                    if e[2]==20 then
                        data.soles[id]=true
                        if type(e[4])=="table" then clip.soleSteps=true end
                        if e[3]~=0 then data.feet[e[3]]=true end
                    end
                end
                clip.previewStep=true
                clip.silentStride=not first
                -- Many walking loops only tag one of the two foot plants.
                if first and not multiple and clip[1]>1 then
                    clip.otherFoot=(first+(clip[1]-1)*.5)%(clip[1]-1)
                end
            end
        end
        for _,move in ipairs(data.strikes) do
            if def.g=="asc" then data.weaponRange=math.max(data.weaponRange or 0,move[2]) end
            local clip=data.clips[move[1]]
            local start,power=clip[1],0
            for _,ev in ipairs(clip[3]) do
                if ev[2]==0 or ev[2]==24 then
                    -- Projected limbs are placed at the target, not at the actor's feet.
                    if ev[12] then move[2],data.weaponRange=anchorLimit,anchorLimit end
                    if ev[1]>start then move.multi=true end
                    start=math.min(start,ev[1])
                    power=def.g=="dx" and power+ev[4] or math.max(power,ev[4],ev[11]*.73)
                    if def.g=="fer" and ev[2]==24 and ev[11]>0 then move.charge=true end
                    local force=(def.g=="fe3" or def.g=="fer") and ev[9] or ev[4]
                    if heavyStrike(def,force,ev[5]) or (ev[5]>=12 and ev[5]<=19) then move.stuns=true end
                end
            end
            clip.strike=move
            move.travel=travel[key] and travel[key][move[1]]
            move.windup=start
            move.power=power
        end
        if def.g=="fer" then
            for id,branches in pairs(data.chains) do
                local move=data.clips[id] and data.clips[id].strike
                if move and move.charge then
                    for _,branch in ipairs(branches) do
                        local nextClip=data.clips[branch[2]]
                        if nextClip and nextClip.strike and nextClip.strike.charge then
                            move.heavyLinks=move.heavyLinks or {}
                            table.insert(move.heavyLinks,branch[2])
                        end
                    end
                end
            end
        end
        if def.hero and not def.allyBeast then
            data.clips[907]={199,1,{},0,0,0}
            data.clips[908]={199,1,{},0,0,0}
            data.clips[909]={359,1,{},0,0,0}
            data.clips[950]={199,1,{},0,0,0}
        end
        flight.setup(key,data,def.hero and not def.allyBeast)
        -- Retreat-only cruise does not unlock flight attacks or patrols.
        if not data.clips[904] and self:LookupSequence("a904")>=0 then
            data.clips[904]={841,1,{},0,0,0}
        end
        audio.prepare(key,data,def)
        cache[key]=data
    end
    self.UFEId = key
    self.UFEDef = def
    self.UFEData = cache[key]
    self.UFEUses = {}
    self:SetUFEForm(key)
    if self.UFESize then self:UFEApplySize() end
    self.UFEBones = {}
    for idx, name in pairs(self.UFEData.bones) do self.UFEBones[idx] = self:LookupBone(name) end
end

local function switchInPlace(self,key)
    local cycle=self:GetCycle()
    setForm(self,key)
    self:ResetSequence(self:LookupSequence(string.format("a%03d",self.UFEIndex)))
    self.UFEBodySequence=self:GetSequence()
    self:ResetSequenceInfo()
    self:SetCycle(cycle)
    self:SetPlaybackRate(self.UFEBodyRate)
    self.UFEFormLife=self:Health()/math.max(1,self:GetMaxHealth())
    self.UFENextForm=CurTime()+14
    self.UFEFormGoal=nil
    self.UFEPreviousAttack,self.UFELastAttack,self.UFEMissed=nil,nil,nil
    if self.UFEDef.g=="fe3" then self.UFEQueues=nil end
    self:UFEEffect(17,center(self),1)
end

local function disguise(self,key)
    local original=self.UFENative or self.UFEId
    self.UFEImitateEnd=key and CurTime()+self.UFEActiveSkill[7].mimicSeconds or nil
    self.UFENative=key and original or nil
    self.UFEPreviousAttack,self.UFELastAttack,self.UFEMissed=nil,nil,nil
    self.UFEQueues,self.UFELastSpecial,self.UFEUpgraded,self.UFEUseQuick=nil,nil,nil,nil
    self.UFEGauge=0
    setForm(self,key or original)
    self:UFEPlay(self.UFEData.motion.idle,"idle")
    self:UFEEffect(6,center(self),1.1)
end

function ENT:Initialize()
    local key = self.UFEId
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionGroup(COLLISION_GROUP_NPC_ACTOR)
    self:UFEPlayerContact()
    self:AddFlags(FL_OBJECT)
    setForm(self,key)
    self:UFEApplyTuning(self:UFESpawnPreset())
    -- Signal helpers already have a landing checked at the caller's size.
    if not self.UFEReinforcement and not self.UFEHost and self:UFEFitRoom(true)==false then
        self.UFEDead=true
        self:SetNoDraw(true)
        self:SetNotSolid(true)
        -- Sandbox assigns the creator after Spawn and Activate.
        timer.Simple(0,function()
            if not IsValid(self) then return end
            local owner=self:GetCreator()
            if not IsValid(owner) and game.SinglePlayer() then owner=player.GetAll()[1] end
            if IsValid(owner) and owner:IsPlayer() then
                if owner:GetInfo("ufe_language")=="en" then
                    owner:ChatPrint(string.format("[UFE] No room for %s at %.2fx. Try another spot or reduce the scale in Ultraman NPCs.",self.UFEDef.en,self.UFESize))
                else
                    owner:ChatPrint(string.format("[UFE] 未找到能容纳 %.2f 倍%s的空地，已取消生成。请换个位置或用人物调节工具调小。",self.UFESize,self.UFEDef.label))
                end
            end
            self:Remove()
        end)
        return
    end
    self:SetBloodColor(DONT_BLEED)
    self:SetUseType(SIMPLE_USE)
    self.loco:SetMaxYawRate(285)
    self.loco:SetDesiredSpeed(0)
    self.UFENextSearch = 0
    self.UFENextVoice=CurTime()+math.Rand(3.5,7.5)
    self.UFENextMove = 0
    self.UFENextSpecial = CurTime() + (key=="fe3_cos" and 1.05 or math.Rand(3.8, 6.8))
    self.UFEGauge,self.UFEGaugeTime=0,CurTime()
    self.UFENextRanged=CurTime()+math.Rand(1.4,2.9)
    self.UFENextEquip=0
    self.UFENextThrow = CurTime() + 4
    self.UFENextGuard = CurTime() + math.Rand(0, 2)
    self.UFEStagger = 0
    self.UFEHits = 0
    self.UFEGeneration = 0
    self.UFEReverse = false
    self.UFEPlacedPaused=disabled:GetBool() or self.UFEIntroActs==false or self.UFEHost~=nil
    local start=not self.UFEPlacedPaused and self:UFESevenStart()
    self:UFEPlay(start or self.UFEData.motion.idle, "idle")
end

function ENT:UFEEffect(kind, pos, size, direction, mat, hit)
    net.Start("ufe_effect")
    net.WriteEntity(self)
    net.WriteUInt(kind, 5)
    net.WriteVector(pos)
    net.WriteFloat(size or 1)
    if kind<=3 or kind==9 then net.WriteNormal(direction or self:GetForward()) end
    if kind==3 or kind==6 then net.WriteUInt(mat or 0,6) end
    if hit then
        net.WriteUInt(self.UFEGeneration%65536,16)
        net.WriteUInt(hit,6)
    end
    if kind==0 then net.WriteFloat(CurTime()) end
    if kind==24 then
        net.WriteEntity(mat or NULL)
        net.WriteVector(direction)
        net.WriteUInt(self.UFEGeneration%65536,16)
    end
    if kind==15 then net.WriteUInt(self.UFEGeneration%65536,16) net.WriteFloat(CurTime()) end
    if kind==4 or kind==5 or kind==13 or kind==14 or kind==18 or kind==19 or kind==23 then
        net.WriteNormal(direction)
        net.WriteUInt(mat,8)
        net.SendPVS(pos+direction*4)
    else
        net.SendPVS(pos+Vector(0,0,6))
    end
end

local function submerged(p)
    return bit.band(util.PointContents(p),CONTENTS_WATER)~=0
end

function ENT:UFEWetImpact(at,power)
    local now=CurTime()
    if now<(self.UFENextWake or 0) then return end
    local deep=not self.UFEWaterZ
    local s=self.UFESize
    local pos=deep and self:GetPos()+Vector(0,0,.22*self.UFEDef.h) or Vector(at.x,at.y,self.UFEWaterZ)
    if not deep and not submerged(pos-Vector(0,0,2)) then
        local base=self:GetPos()
        pos=Vector(base.x,base.y,self.UFEWaterZ)
    end
    self.UFENextWake=now+(power>=1 and .23 or .115)
    self:UFEEffect(deep and 12 or 11,pos,power)
    if not deep then
        local name=power>=1 and "ambient/water/water_splash" or "player/footsteps/wade"
        self:EmitSound(name..math.random(3)..".wav",s>1 and soundLevel(76,s) or math.max(64,76+7*math.log(s)),math.Clamp(100-12*math.log(s),68,125),math.min(.85,power*.72),CHAN_BODY)
    end
end

function ENT:UFEWater(now)
    if now<(self.UFEWaterCheck or 0) then return end
    local last=self.UFEWaterCheck
    self.UFEWaterCheck=now+.05
    local p=self:GetPos()
    local drop=last and (self.UFEHeightBeforeWater-p.z)/math.max(.01,now-last+.05) or 0
    self.UFEHeightBeforeWater=p.z
    local foot=p+Vector(0,0,1)
    local old=self.UFEWaterDepth
    if not submerged(foot) then
        if old and old>0 and self.UFEWaterZ and self.UFEWaterPos:DistToSqr(p)<(115*self.UFESize)^2 then
            self:UFEWetImpact(self.UFEWaterPos,.55)
        end
        self.UFEWaterDepth,self.UFEWaterZ,self.UFEWaterPace=0,nil,1
        return
    end
    local h=self.UFEDef.h
    local top=p+Vector(0,0,h+8)
    local tr=util.TraceLine({start=top,endpos=foot,mask=MASK_WATER})
    local z=tr.Hit and not tr.StartSolid and tr.HitPos.z or nil
    local depth=z and math.max(1,z-p.z) or h
    self.UFEWaterDepth=depth
    self.UFEWaterZ=depth<h and z or nil
    self.UFEWaterPace=1-.31*math.min(depth/h*1.6,1)
    self.UFEWaterPos=p
    if old==0 then
        drop=math.max(0,drop,-self:GetVelocity().z)/self.UFESize
        self:UFEWetImpact(p,math.Clamp(.78+drop/580,.78,1.9))
    end
end

local function surface(tr)
    if not tr.Hit or tr.HitSky or tr.StartSolid then return false end
    local e=tr.Entity
    return not IsValid(e) or not (e:IsPlayer() or e:IsNPC() or e:IsNextBot())
end

function ENT:UFESlam(tr,power)
    if self.UFEViewing or not surface(tr) or tr.HitNormal.z<.46 then return end
    local at=tr.HitPos
    if (self.UFEWaterDepth or 0)>0 then
        self:UFEWetImpact(at,power)
        self:UFEQuake(at,power*.85,true)
    else
        self:UFEEffect(23,at,power,tr.HitNormal,tr.MatType)
        self:UFEQuake(at,power*1.92,true)
    end
    return true
end

-- A throw can lift the victim twice. Arm another impact only after a
-- distinct lift, never on a small bounce or at the end of a held pose.
function ENT:UFESlamStep(final)
    if self.UFEViewing or self.UFEId=="fe3_zol" then return end
    local s,base=self.UFESize,self:GetPos()
    local p,head
    for _,track in ipairs({"track_000","track_010","track_014"}) do
        local id=self:LookupBone(track)
        local m=id and self:GetBoneMatrix(id)
        local q=m and m:GetTranslation()
        if q and (not p or q.z<p.z) then p,head=q,track=="track_014" end
    end
    local height=p and (p.z-base.z)/s or 0
    local thrown=self.UFEState=="thrown"
    if self.UFELanded then
        if not thrown or height<111 or CurTime()<(self.UFESlamAt or 0)+.34 then return end
        self.UFELanded=false
    end
    self.UFEFallPeak=math.max(self.UFEFallPeak or height,height)
    local drop=self.UFEFallPeak-height
    local reach=head and 22 or math.Clamp(self.UFEDef.h*.16/s,32,60)
    if not p or height>reach or drop<42 then
        if not final or not self.loco:IsOnGround() then return end
        p=base
    end
    local tr=util.TraceLine({start=p+Vector(0,0,9*s),endpos=p-Vector(0,0,reach*s),
        mask=MASK_SOLID,filter=self.UFEPair and {self,self.UFEPair} or self})
    local strength=math.Clamp((thrown and 1.12 or .91)+drop/315,.92,1.95)
    if not self:UFESlam(tr,strength) then return end
    self.UFELanded,self.UFESlamAt,self.UFEFallPeak=true,CurTime(),nil
    soil.mark(self)
end

function ENT:UFEGround(kind,at,power)
    if (self.UFEWaterDepth or 0)>0 then
        self:UFEWetImpact(at,power)
        return
    end
    local now=CurTime()
    if now<(self.UFENextGround or 0) and power<=(self.UFEGroundPower or 0) then return end
    local s=self.UFESize
    local tr=util.TraceLine({start=at+Vector(0,0,13*s),endpos=at-Vector(0,0,(kind==4 and 53 or 20)*s),mask=MASK_SOLID,filter=self})
    if not surface(tr) or tr.HitNormal.z<.46 then return end
    self.UFENextGround,self.UFEGroundPower=now+.094,power
    if kind==18 or kind==19 then
        self:UFEJumpImpact(tr.HitPos,kind==19)
        if kind==18 and self.UFEDrop then self:UFEQuake(tr.HitPos,.83,true) end
    end
    self:UFEEffect(kind,tr.HitPos,power,tr.HitNormal,tr.MatType)
end

-- Foot joint numbers vary by rig. When a clip has only a sound cue, use
-- the lower of the joints named by that fighter's other movement clips.
function ENT:UFEFootfall(power,id,sole)
    if not canPlant(self) then return end
    local p,s=self:GetPos(),self.UFESize
    local foot=type(sole)=="table" and self:LocalToWorld(Vector(sole[1],sole[2],sole[3])*s)
        or id and id~=0 and self:UFEBone(id)
    if not foot or foot.z>p.z+32*s then
        foot=nil
        for joint in pairs(self.UFEData.feet) do
            local at=self:UFEBone(joint)
            if at and (not foot or at.z<foot.z) then foot=at end
        end
    end
    if not foot and id==0 then foot=p end
    if foot and foot.z<=p.z+35*s and foot.z>=p.z-12*s then
        self:UFEGround(4,foot,power)
        if foot~=p then self:UFEPlantHit(foot) end
        return foot
    end
end

local function collision(ent,tr,kind,power)
    if not surface(tr) or ent.UFEViewing or CurTime()<(ent.UFENextCollision or 0) then return end
    ent.UFENextCollision=CurTime()+.19
    ent:UFEEffect(kind,tr.HitPos,power,tr.HitNormal,tr.MatType)
    ent:UFEQuake(tr.HitPos+tr.HitNormal*3,power*1.45,true)
end

function ENT:UFEBone(idx, offset)
    local id = self.UFEBones[idx]
    if not id then return end
    local m = self:GetBoneMatrix(id)
    if not m then return end
    return offset and m*offset or m:GetTranslation()
end

local function resetApproach(e)
    e.UFEDoorProgress,e.UFEObstacle=nil,nil
    e.UFEBodyRoute,e.UFEProbeAt,e.UFEFlankedUntil=nil,nil,nil
    e.UFEOrbit,e.UFEPath,e.UFEBypass,e.UFEDetour=nil,nil,nil,nil
    e.UFEFlankStart=nil
    e.UFESteerTime,e.UFEPathTime,e.UFEEvadeUntil=0,0,0
    e.UFEFootDir,e.UFEAwayFrom=nil,nil
    e.UFEStrideUntil,e.UFEBackStepUntil,e.UFEStrideSide,e.UFEStrideRetry=nil,nil,nil,nil
end

local function attackAnchor(self,foe)
    local delta=flat(foe:GetPos()-self:GetPos())
    return delta:GetNormalized()*math.min(delta:Length(),anchorLimit*self.UFESize)
end

-- These attacks carry a body. Punches, kicks and tail strikes can still
-- hit normally when their optional cinematic reaction isn't available.
local carry={chop=755,wind=755,toss=520,slam=440,swing=325,hook=470,maul=470,coil=420}
local function needsGrip(info)
    return info.grabs or info.fx=="lift" or info.fx=="feed" or info.receive and carry[info.fx]
end
local function grabChoice(e,foe,grabs)
    local q=(foe:GetForward():Dot(e:GetForward())>0 and grabs[2]) or grabs[1]
    local book=foe.UFEData.received[e.UFEData.book]
    if book and book[q[2]] then return q end
end
local function canCatch(foe)
    local state=foe.UFEState
    return state=="idle" or state=="walk" or state=="run" or state=="attack" or state=="hurt" or state=="rest" or state=="taunt"
end
local function gripRange(info)
    return info.gripRange or info.grabs and 208 or info.fx=="swing" and 420 or 484
end
local function canLift(e,foe,info)
    if not live(foe) or foe.UFEGod or foe.UFEPair or foe.UFEAirborne or foe.UFEDrop then return false end
    if info.fx=="feed" then return visible(e,foe) and air.fits(e,foe,true) end
    if info.fx=="lift" then return not guarding(foe) and visible(e,foe) and air.fits(e,foe) end
    if not foe.IsUFE or foe.UFEDef.g~=e.UFEDef.g or foe.UFESize~=e.UFESize or guarding(foe)
        or foe.UFEStun and info.fx~="swing" and not (e.UFEDriver and e.UFEDriver.pilot and foe.UFEStun.source==e
            and (info.receive or info.grabs) and (e.UFEDef.g=="fe3" or e.UFEDriver.style==1))
        or not foe.UFEStun and not canCatch(foe) then return false end
    if info.receive and not foe.UFEData.clips[info.receive[1]] then return false end
    if info.grabs and not grabChoice(e,foe,info.grabs) then return false end
    local s=e.UFESize
    local base=foe:GetPos()
    if math.abs(e:GetPos().z-base.z)>29*s then return false end
    if distance(e,foe)>gripRange(info)*s or not visible(e,foe) then return false end
    local r=math.max(65*s,foe.UFEDef.r)
    local tr=util.TraceHull({start=e:GetPos()+Vector(0,0,3*s),endpos=base+Vector(0,0,3*s),
        mins=Vector(-r,-r,0),maxs=Vector(r,r,(carry[info.fx] or 755)*s),mask=MASK_SOLID_BRUSHONLY})
    return not tr.Hit and not tr.StartSolid
end

local function displaced(e)
    return e.UFEGripPos and e:GetPos():DistToSqr(e.UFEGripPos)>(52*e.UFESize)^2
end
local function held(e,foe)
    if not live(foe) or e.UFETarget~=foe or e.UFEPair~=foe or foe.UFEPair~=e or displaced(foe) or displaced(e) then return false end
    if foe.UFEAirHeld then return foe.UFEState=="caught" end
    return foe.UFEState=="thrown"
        and e.UFESize==foe.UFESize and e.UFEDef.g==foe.UFEDef.g
end

local function teamReady(lead,mate,info)
    return live(mate) and mate.UFEId==info.mate and live(lead)
        and lead.UFEDef.hero and mate.UFEDef.hero
        and mate.UFEState=="assist" and mate.UFEIndex==info.assist
        and live(lead.UFETarget) and mate.UFETarget==lead.UFETarget
end

local function hasCastRoom(e,info)
    if not info.headroom then return true end
    local p=e:GetPos()
    local r=math.min(e.UFEDef.r,47*e.UFESize)
    local top=p+Vector(0,0,info.headroom*e.UFESize)
    local tr=util.TraceHull({start=p+Vector(0,0,e.UFEDef.h*.7),endpos=top,
        mins=Vector(-r,-r,-2),maxs=Vector(r,r,2),mask=MASK_SOLID,filter=e})
    return not tr.Hit and not tr.StartSolid
end

function ENT:UFEPlay(id, state, rate, partner, previewFrame)
    if self.UFEGod and (state=="thrown" or state=="caught" or state=="captured" or state=="stun") then return false end
    local data = self.UFEData
    local skill=state=="special" and data.skills[id]
    if skill and skill[7].kind=="team" and not teamReady(self,partner,skill[7]) then return false end
    if skill and not hasCastRoom(self,skill[7]) then return false end
    local grip=skill and needsGrip(skill[7])
    if grip and not canLift(self,self.UFETarget,skill[7]) then return false end
    if self.UFEState=="captured" then self:SetNWFloat("UFECapsuleEnd",0) end
    local clip = data.clips[id]
    if not clip then return false end
    local aux = helpers[self.UFEId] and helpers[self.UFEId][id]
    local body = aux and aux[1] or id
    local seq = self:LookupSequence(string.format("a%03d",body))
    if not seq or seq < 0 then return false end
    if self.UFEAirborne then flight.stop(self) end
    if self.UFEDrop and state~="drop" and not (state=="attack" and self.UFEDrop.strike==id) then drop.stop(self) end
    if self.UFEPair then self:UFEEndPair(true) end
    self.UFEThrowAxis=nil
    self.UFEGripTarget,self.UFEGripped=grip and self.UFETarget or nil,nil
    if state=="throw" or state=="thrown" or state=="fall" then
        resetApproach(self)
        self.UFEPush=nil
    end
    if self.UFELink then self:UFECancelLife() end
    if state=="attack" or state=="throw" then self.UFEUses[id]=(self.UFEUses[id] or 0)+1 end
    if self.UFEVoicePath and state~="idle" and state~="walk" and state~="rest" and state~="taunt" then
        if CurTime()<self.UFEVoiceUntil then self:StopSound(self.UFEVoicePath) end
        self.UFEVoicePath=nil
    end
    local reverse=state=="attack" and data.reverse and data.reverse[id] or false
    if reverse~=self.UFEReverse then
        self:SetAngles(Angle(0,self:GetAngles().y+180,0))
    end
    if self.UFEStun then
        self.UFEStun.ends=math.min(CurTime(),self.UFEStun.ends)
        self.UFEStun=nil
    end
    if self.UFEBoundCues then
        for path in pairs(self.UFEBoundCues) do self:StopSound(path) end
        self.UFEBoundCues=nil
    end
    if self.UFEFollow and self.UFEFollow.sounds then
        for path in pairs(self.UFEFollow.sounds) do self:StopSound(path) end
    end
    self.UFEChance,self.UFEFollow,self.UFEFollowFired,self.UFEFollowDeadline=nil,nil,nil,nil
    self.UFEReverse=reverse
    if state~="run" and state~="walk" and state~="idle" then self.UFELightUntil=nil end
    self.UFEGeneration = self.UFEGeneration + 1
    self.UFEPropHits,self.UFEPropTarget,self.UFEFreeAim=nil,nil,nil
    self:SetUFEActionSerial(self.UFEGeneration)
    self:SetUFEMotion(id)
    -- The aerial arrival, the floating disc and the stage boss have their own origins.
    self.UFEPoseOffset,self.UFEStill=nil,nil
    self:SetUFEHoldRoot(id~=906 and self.UFEId~="fe3_sb" and self.UFEId~="fe3_zol"
        and (state=="intro" or state=="taunt" or state=="rest" or state=="victory" or state=="lend"))
    self:SetUFEAim(vector_origin)
    if skill and skill[7].fx=="feed" then
        self:SetUFEAnchor(attackAnchor(self,self.UFETarget))
    elseif aux and aux[2] then
        self:SetUFEAnchor(live(self.UFETarget) and attackAnchor(self,self.UFETarget) or self:GetForward()*190*self.UFESize)
    else
        self:SetUFEAnchor(vector_origin)
    end
    if self.UFEState=="lend" then self:SetNWEntity("UFEScaleAlly",NULL) end
    if self.UFEState=="run" and (state=="idle" or state=="attack" or state=="guard")
        and self:GetVelocity():Length2D()>140*self.UFESize then self:UFEFootfall(.9) end
    self.UFEResize,self.UFEIntro=nil,nil
    self.UFECrestCarry=self.UFEId=="fe0_sev" and self.UFEIndex==203 and id==205 and state=="special"
    self.UFEState, self.UFEIndex, self.UFEClip = state, id, clip
    -- A neutral aggressor may outlast its hostility timer during the wind-up.
    -- Retain permission for this move and this attacker only.
    self.UFEReplyTarget=nil
    if (state=="attack" or state=="special" or state=="flight") and self.UFERival==self.UFETarget
        and CurTime()<(self.UFERivalUntil or 0) then self.UFEReplyTarget=self.UFERival end
    -- The compiled sequences use a 60 Hz time base. Keep the requested
    -- multiplier separate so a loop never applies the source clock twice.
    self.UFEInputRate=rate or (state=="idle" and math.Clamp((clip[1]-1)/(self.UFEDef.fps*1.55),.72,.9) or 1)
    self.UFEStart, self.UFERate, self.UFEStop = CurTime(), self:UFETravelRate(id,state,self.UFEInputRate)*self.UFEDef.fps/60, 0
    self.UFEFrame, self.UFECursor, self.UFEPending = 0, 1, {}
    self.UFECallFrame=nil
    if (state=="attack" or state=="special" or state=="throw" or state=="preview") and clip.callAt then
        self.UFECallFrame=clip.callAt
    elseif (state=="hurt" or state=="fall" or state=="stun") and not clip.hasCall then
        self:UFEActionVoice(self.UFEStart,state)
    elseif (state=="intro" or state=="victory" or state=="aid") and not audio.audible(clip) then
        self.UFECallFrame=math.min(6,clip[1]-1)
    end
    self.UFESwept=nil
    if state=="fall" or state=="thrown" then self.UFELanded,self.UFEFallPeak=false,nil end
    self.UFECombo = self.UFECombo or 1
    local chargeChance=stageCombat(self.UFEDef) and ((self.UFEMeleeHits or 0)>0 and .1 or 0)
        or clip.strike and clip.strike.heavyLinks and .65 or .28
    local driver=self.UFEDriver
    self.UFEManualGuard,self.UFEWindPower,self.UFEWindAt=nil,nil,nil
    if driver and driver.pilot then
        if driver.picking then
            driver.pilot:SetNWString("ufe_finish","")
            driver.picking=nil
        end
        self.UFECharged=state=="attack" and driver.heavy or false
        if self.UFECharged and driver.style==2 and clip.strike and clip.strike.windup>2 then
            self.UFEWindAt=math.max(1,math.floor(clip.strike.windup*.4))
        end
        driver.heavy,driver.link=nil,nil
        if state=="attack" or state=="special" or state=="prepare" then driver.key=nil end
    else
        self.UFECharged=state=="attack" and (self.UFECombo==1 or self.UFEDef.g=="fer") and math.random()<chargeChance
    end
    self.UFEDidHit = false
    self.UFEBlocked = false
    self.UFECopy,self.UFEGrabAt,self.UFERethrow=nil,nil,nil
    if self.UFEId=="fe0_ace" and (state=="preview" or id==71) or self.UFEId=="fe3_ace" and (state=="preview" or state=="dead") then
        self:SetNWFloat("UFEFlashEnd",0)
    end
    self.UFEReleased = false
    self.UFEChargeDamage=0
    self.UFEBeamEnd,self.UFEHeldBy,self.UFEClash=nil,nil,nil
    self.UFEHold = 0
    if self.UFECover then self:SetUFEBlockSource(NULL) end
    self.UFEGuardEnd,self.UFECover,self.UFEGuardShift=nil,nil,nil
    self.UFEReflect,self.UFEAbsorbed=nil,nil
    if state~="walk" then self.UFEEvadeUntil=0 end
    self.UFEChainHit,self.UFEChainStep = nil,nil
    self:ResetSequence(seq)
    self.UFEBodySequence=seq
    self:ResetSequenceInfo()
    self:SetCycle(0)
    if (state=="attack" or state=="special" or state=="throw" or state=="flight") and live(self.UFETarget) and self.UFETarget.IsUFE then
        self:SetNWEntity("UFEFighting",self.UFETarget)
        self:SetNWFloat("UFEBattleUntil",CurTime()+math.max(7,clip[1]/(60*self.UFERate)+2))
    elseif state=="victory" or state=="preview" or state=="dead" or state=="calm" then
        self:SetNWEntity("UFEFighting",NULL)
        self:SetNWFloat("UFEBattleUntil",0)
    end
    self.UFEBaseRate = self.UFERate
    self.UFESourceRate = self.UFERate
    self.UFEBodyRatio = math.max(1,data.clips[body][1]-1)/math.max(1,clip[1]-1)
    self.UFEBodyRate = self.UFERate * self.UFEBodyRatio
    self:SetPlaybackRate(self.UFEBodyRate)
    if state ~= "walk" and state ~= "run" then self.loco:SetDesiredSpeed(0) end
    for _,hand in ipairs(data.idlehands) do self:SetBodygroup(hand[1], hand[2]) end
    if self.UFEId=="fe3_mag" then
        self.UFEHandPose={[data.groups.hand0]=0,[data.groups.hand1]=0}
        self:SetBodygroup(data.groups.hand1,6)
        if (self.UFEClawEnd or 0)>CurTime() then self:SetBodygroup(data.groups.hand0,6) end
    end
    if data.groups.prop then self:SetBodygroup(data.groups.prop, data.props[id] or 0) end
    if data.groups.tail then self:SetBodygroup(data.groups.tail,aux and not aux[2] and 1 or 0) end
    if data.groups.crest then self:SetBodygroup(data.groups.crest,self.UFECrestCarry and 1 or 0) end
    if data.groups.tentacles then self:SetBodygroup(data.groups.tentacles,id==15 and 1 or 0) end
    if data.groups.eyelids then self:SetBodygroup(data.groups.eyelids,state=="dead" and 1 or 0) end
    if self.UFESync or self.UFEPreviewJump or self.UFEPressLift or self.UFEId=="fe3_sb" then self:SetUFEDisplacement(vector_origin) end
    self.UFEPressLift,self.UFEPressPlan=nil,nil
    self.UFEPreviewJump=nil
    if state=="preview" and data.jumps then
        for _,move in ipairs(data.jumps) do
            if move[1]==id then self.UFEPreviewJump=move break end
        end
    end
    if previewFrame then self:UFEViewPose(previewFrame) end
    self.UFESync=nil
    self.UFECare=state=="aid" and partner or nil
    local sp = (state=="special" or state=="preview" or state=="aid") and data.skills[id] or nil
    -- Isolated replays show the actor's pose, without summoning a second model.
    if state=="preview" and sp and sp[7].kind=="team" then sp=nil end
    self.UFEActiveSkill=sp
    self.UFECastMove=nil
    self.UFEContactPulse=nil
    self.UFEChargedPulse,self.UFEFiredPulse,self.UFEFormGoal=nil,nil,nil
    if state=="lend" then self:UFECue(501,.41,103,true)
    elseif state=="resize" then self:UFECue(self.UFEDef.hero and 253 or 501,.42,98,true)
    elseif state=="intro" then
        if self.UFEDriver and self.UFEDriver.weapon then
            if not audio.audible(clip,self.UFEDef.fps*.4) then self:UFECue("contact/return",.46,104,true) end
        elseif not audio.audible(clip) then self:UFECue("contact/gather",.39,self.UFEDef.hero and 104 or 95,true) end
    end
    self.UFEHitStep=1
    self.UFEField=nil
    self.UFEVolley,self.UFEVolleyGoals,self.UFEVolleyCarry=nil,nil,0
    if sp and (sp[7].kind=="defense" and not sp[7].reflect or sp[7].kind=="replay") then self.UFEActiveSkill=nil return true end
    if sp then
        local secs = math.max(1,clip[1]-1)/(60*self.UFERate)
        local start = sp[3]/(60*self.UFERate)
        local sustained = sp[2]=="ray" or sp[2]=="arc"
        local flying = not sustained and sp[2]~="rush"
        local travel = (sustained and .115 or flying and math.Clamp((secs-start)*.48,.17,.64) or .04)/self.UFERate
        if self.UFEDef.g=="dx" and sp[2]=="shot" and #sp[7].hits>1 and sp[7].fx~="shell" then
            travel=.24/self.UFERate
        end
        local span = sustained and math.Clamp(secs-start,.55/self.UFERate,2.9/self.UFERate) or travel+.4/self.UFERate
        if sp[2]=="ring" then span=travel+1.1 end
        if sp[7].beamFrames then
            span=sp[7].beamFrames/(60*self.UFERate)
            travel=(sp[7].fx=="wave" and .38 or .18)/self.UFERate
        end
        if sp[7].fx=="chop" or sp[7].rushStart then travel=0 end
        if sp[7].fx=="slugger" then span=(rayClock.crest[id][2]-sp[3])/(60*self.UFERate) end
        if sp[7].travelFrames then
            travel=sp[7].travelFrames/(60*self.UFERate)
            span=secs-start
        end
        if state=="special" and live(self.UFETarget) and self.UFETarget.IsUFE then
            self.UFETarget.UFENextSearch=0
        end
        self.UFEGrabAt=sp[7].grabFrame
        local healing=sp[7].kind=="heal"
        if healing then travel=0 span=secs-start end
        local flashes=sp[7].flashes
        self.UFEHitFrame = sp[3]+travel*60*self.UFERate+(flashes and flashes[1][1] or 0)
        local hits=sp[7].hits
        local lastHit=hits[#hits] and hits[#hits][1] or 0
        if #hits>1 and (sp[2]=="shot" or sp[2]=="disc" or sp[7].launches or sp[7].fx=="army" or sp[7].fx=="double") then
            local first=hits[1][1]>0 and hits[1][1] or sp[3]
            local times={flashes and flashes[1][1] or 0}
            for i=2,#hits do
                local at=sp[7].launches and sp[7].launches[i]-sp[3] or hits[i][1]-first
                times[i]=math.max(times[i-1]+1,at)
            end
            self.UFEVolley=times
            self.UFEVolleyGoals={}
            span=math.max(span,travel+(times[#times]+19)/(60*self.UFERate))
        elseif #hits>1 then
            span=math.max(span,(lastHit+6)/(60*self.UFERate)-start)
        end
        if sustained then self.UFEBeamEnd=self.UFEStart+start+span end
        self.UFEHold=math.max(0,start+span-secs)
        if previewFrame and not self.UFEViewFrozen then
            self.UFESeeking=true
            while not self.UFEReleased and previewFrame>=self.UFEHitFrame do self:UFERelease(sp) end
            self.UFESeeking=nil
        end
        net.Start("ufe_power")
        net.WriteEntity(self)
        net.WriteEntity(healing and (self.UFECare or NULL) or (IsValid(self.UFETarget) and self.UFETarget or NULL))
        net.WriteUInt(self.UFEGeneration%65536, 16)
        net.WriteUInt(sp[1],6)
        net.WriteString(sp[2])
        net.WriteString(sp[5])
        net.WriteFloat(secs)
        net.WriteFloat(start)
        net.WriteFloat(self.UFERate)
        net.WriteFloat(travel)
        net.WriteFloat(span)
        net.WriteFloat(self.UFEStart)
        net.WriteString(sp[7].emitter or "")
        net.WriteString(sp[7].fx or "")
        net.WriteBool(unblockable(sp[7]))
        if sp[2]=="rush" then net.WriteUInt(sp[7].rushStart or 0,10) end
        net.WriteUInt(flashes and #flashes or 0,5)
        if flashes then
            for _,p in ipairs(flashes) do net.WriteUInt(p[1],8) net.WriteUInt(p[2],5) end
        end
        net.WriteUInt((self.UFEVolley or sp[2]=="rush") and #hits or 0,6)
        if self.UFEVolley then
            for _,frame in ipairs(self.UFEVolley) do net.WriteFloat(frame/(60*self.UFERate)) end
        elseif sp[2]=="rush" then
            for i,hit in ipairs(hits) do net.WriteFloat(i==1 and travel or (hit[1]-sp[3])/(60*self.UFERate)) end
        end
        if healing then
            net.WriteUInt(sp[7].count,4)
            net.WriteUInt(sp[7].interval,8)
        end
        local team=sp[7].kind=="team"
        net.WriteBool(team)
        if team then
            net.WriteEntity(partner)
            net.WriteString(sp[7].mate)
        end
        net.WriteBool(state=="preview")
        if state=="preview" then
            net.WriteInt(self.UFEViewFrozen and previewFrame or -1,17)
        end
        net.SendPVS(center(self))
        if state=="special" then clash.join(self,self.UFETarget) end
    end
    return true
end

function ENT:UFEIdle()
    if self.UFEState ~= "idle" then self:UFEPlay(self.UFEData.motion.idle,"idle") end
end

-- Keep attack directions in world space. Turning to face one attacker
-- should not rotate every other fighter's destination.
local function surround(foe,now)
    if (foe.UFENextFormation or 0)>now then return end
    foe.UFENextFormation=now+.32
    local team={}
    for _,e in ipairs(ents.FindInSphere(foe:GetPos(),3200*math.max(1,foe.UFESize))) do
        if e.IsUFE and live(e) and e.UFETarget==foe then team[#team+1]=e end
    end
    local old=foe.UFELanes
    if #team<2 then foe.UFELanes=nil return end
    if old and table.Count(old)==#team then
        local same=true
        for _,e in ipairs(team) do if not old[e] then same=false break end end
        if same then return end
    end
    -- A fixed boss cannot move to an assigned flank. Anchor the lanes on it.
    table.sort(team,function(a,b)
        local ma,mb=a.UFEData.motion,b.UFEData.motion
        local fixedA,fixedB=ma.walk==ma.idle,mb.walk==mb.idle
        if fixedA~=fixedB then return fixedA end
        return distance(a,foe)<distance(b,foe)
    end)
    local base=direction(foe,team[1]):Angle().y
    local available={}
    for i=0,#team-1 do
        available[i+1]=Angle(0,base+i*math.min(128,360/#team),0):Forward()
    end
    foe.UFELanes={}
    for _,e in ipairs(team) do
        local radial=direction(foe,e)
        local slot=1
        for k=2,#available do
            if radial:Dot(available[k])>radial:Dot(available[slot]) then slot=k end
        end
        foe.UFELanes[e]=table.remove(available,slot)
    end
end

function ENT:UFERestore(ally,info)
    if not live(ally) or not ally.IsUFE or ally.UFEDef.hero~=self.UFEDef.hero then return end
    if (info.area=="self")~=(ally==self) then return end
    local gain=math.floor(info.restore*ally.UFEDef.unit/self.UFEDef.unit)
    ally:SetHealth(math.min(ally:GetMaxHealth(),ally:Health()+gain))
end

local function inReach(e,ally)
    return live(ally) and ally:Health()<ally:GetMaxHealth()
        and (ally==e or (distance(e,ally)<=950*math.max(e.UFESize,ally.UFESize) and visible(e,ally)))
end

local function tryAid(e,now)
    if e.UFEPersonal and e.UFEPersonal.side==2 then return end
    local id=e.UFEData.aid
    if not id or now<(e.UFENextAid or 0) then return end
    local ally=e.UFEPatient
    if not inReach(e,ally) then return end
    if ally~=e then
        local ends=e:UFEAidWindow(ally,now)
        if not ends or ends-now<e.UFEData.skills[id][3]/e.UFEDef.fps+.1 then return end
        e:SetAngles(Angle(0,direction(e,ally):Angle().y-45,0))
    end
    if e:UFEPlay(id,"aid",1,ally) then
        e.UFENextAid=now+(ally==e and 22 or 17)
        return true
    end
end

function ENT:UFESupportHit(power,waves)
    if self.UFEGod then return end
    -- Assistance primes the next heavy strike without taking health or
    -- interrupting a move on its own. Do not lower a pre-existing stagger.
    if self.UFEStagger<135 then
        self.UFEStagger=math.min(135,self.UFEStagger+135*power/(256*waves))
    end
end

function ENT:UFECallSupport(foe,now)
    if self.UFEPersonal and self.UFEPersonal.side==2 then return end
    local aid=support(self.UFEDef)
    if not aid or self.UFEAirUsed or now<(foe.UFEAirUntil or 0) or now<(self.UFEAirCheck or 0) then return end
    if foe.UFEStun or foe.UFEPair or guarding(foe) or self.UFEDef.hero==foe.UFEDef.hero then return end
    self.UFEAirCheck=now+1
    local s=math.max(self.UFESize,foe.UFESize)
    local dir=direction(self,foe)
    local mark=center(foe)
    local aim=mark-dir*(foe.UFEDef.r*.88)+Vector(0,0,foe.UFEDef.h*.205)
    local high=aim+Vector(0,0,214*s)
    local run=dir*((aid.count==5 and 480 or 130)*s)
    local radius=(aid.count==5 and 192 or 42)*s
    local hull=Vector(radius,radius,34*s)
    if util.TraceHull({start=high-run,endpos=high+run,mins=-hull,maxs=hull,mask=MASK_SOLID_BRUSHONLY}).Hit
        or util.TraceLine({start=high,endpos=aim,filter=foe,mask=MASK_SOLID}).Hit then return end
    self.UFEAirUsed=true
    foe.UFEAirUntil=now+5
    self:UFEEffect(0,aim,s/self.UFESize,dir)
    local function soundAt(id,pos,vol)
        if id then sound.Play("ufe/fe3/"..id..".wav",pos,soundLevel(85,s),100,vol) end
    end
    soundAt(aid.arrival or "450",high,aid.arrival and .68 or .4)
    for _,at in ipairs(aid.times) do
        timer.Simple(at,function()
            if disabled:GetBool() or not live(self) or not live(foe) or self.UFEDef.hero==foe.UFEDef.hero then return end
            soundAt(aid.shot or "203",high,.56)
            if foe.UFEPair or foe.UFEStun or guarding(foe) or center(foe):DistToSqr(mark)>(104*s)^2 then return end
            if util.TraceLine({start=high,endpos=center(foe),filter=foe,mask=MASK_SOLID}).Hit then return end
            foe:UFESupportHit(aid.power,aid.waves)
        end)
    end
end

local function playerTarget(e,ply)
    return not ply.UFEDriver and not (e.UFEEscort and e.UFEEscort.leader==ply)
        and not (e.UFEFriends and e.UFEDef.hero) and not ply:IsFlagSet(FL_NOTARGET)
end

-- A fighter passing between two opponents can block a shot, not break their duel.
local function holdingDuel(e,foe,edge,unclaimed)
    if not foe.IsUFE or foe.UFEPair or e.UFEPressure then return false end
    -- After finishing a group, do not retarget the first outline at the edge of the local scan.
    local chasing=edge and edge.IsUFE and distance(e,foe)<=distance(e,edge)+1200*math.max(1,e.UFESize)
    return (foe.UFETarget==e or unclaimed or chasing) and visible(e,foe,scenery)
end
local function frontGap(a,b)
    return distance(a,b)-math.max(a.UFEDef.r,a.UFEDef.front)-math.max(b.UFEDef.r,b.UFEDef.front)
end

function ENT:UFESearch()
    local now=CurTime()
    local candidates,pressure,allies,calls={},{},{self},{}
    local paired
    for _,e in ipairs(ents.FindInSphere(self:GetPos(),3200*math.max(1,self.UFESize))) do
        if e:IsPlayer() and self.UFEEnemies and not self.UFEDef.hero and live(e) and playerTarget(self,e) then
            candidates[#candidates+1]=e
        elseif e~=self and live(e) and not e:IsPlayer() and not self:UFEHidden(e) then
            if self:UFEHostile(e,false,true) then
                if not e.UFEPair then candidates[#candidates+1]=e
                elseif not paired or e==self.UFETarget then paired=e end
            elseif e.IsUFE then
                allies[#allies+1]=e
                if self.UFEDef.hero==e.UFEDef.hero and now<(e.UFEHelpUntil or 0) and live(e.UFEHelpTarget) then
                    calls[e.UFEHelpTarget]=e
                end
                if IsValid(e.UFETarget) then pressure[e.UFETarget]=(pressure[e.UFETarget] or 0)+1 end
            end
        end
    end
    if self.UFEData.aid then
        local own=self.UFEData.skills[self.UFEData.aid][7].area=="self"
        local low=own and .76 or .74
        self.UFEPatient=nil
        for _,e in ipairs(allies) do
            if (e==self)==own and e:Health()<e:GetMaxHealth()*low and inReach(self,e) then
                self.UFEPatient=e
                low=e:Health()/e:GetMaxHealth()
            end
        end
    end
    for attacker in pairs(calls) do
        if not attacker.IsUFE and not attacker:IsFlagSet(FL_NOTARGET)
            and (attacker:IsPlayer() and playerTarget(self,attacker) or self:UFEHostile(attacker,true)) and not table.HasValue(candidates,attacker) then
            candidates[#candidates+1]=attacker
        end
    end
    local current=self.UFETarget
    local first=not live(current)
    local spare=not self.UFEPressure and (first or (current.IsUFE and pressure[current]
        and current.UFETarget~=self and not (current.UFEStun and current.UFEStun.source==self)))
    local foe,best,giant,near,open,space,priority,duel
    for _,e in ipairs(candidates) do
        -- At the scan boundary only one half of a duel may be in view.
        local peer=e.IsUFE and e.UFETarget
        if peer and peer~=self and not pressure[e] and live(peer) and peer.IsUFE and peer.UFETarget==e then
            pressure[e]=1
        end
        local dist=distance(self,e)
        local clear=visible(self,e)
        -- Allies can screen a shot without concealing the enemy from the squad.
        local spotted=false
        if not clear and e.IsUFE and spare then
            spotted=visible(self,e,scenery)
        elseif not clear and #allies>1 then
            allies[#allies+1]=e
            spotted=not util.TraceLine({start=self:WorldSpaceCenter(),endpos=e:WorldSpaceCenter(),filter=allies,mask=MASK_SOLID}).Hit
            allies[#allies]=nil
        end
        if clear or spotted or calls[e] or (dist<1000 and math.abs(self:GetPos().z-e:GetPos().z)<120) or e==self.UFETarget or drop.plan(self,e,now) then
            if self.UFECompact and (clear or spotted) and (not near or dist<near) and not self:UFEHumanHeight(e) then
                giant,near=e,dist
            end
            if e==current and holdingDuel(self,e) then duel=e
            elseif spare and e.IsUFE and e~=current and not pressure[e] and (clear or spotted)
                and e.UFEState~="fall" and e.UFEState~="up" and not e.UFEStun then
                local gap=frontGap(self,e)
                -- Return an unclaimed challenge before starting a second fight.
                if first or gap<=165*self.UFESize then
                    local rank=e.UFETarget==self and 1 or live(e.UFETarget) and 3 or 2
                    if not open or rank<priority or rank==priority and gap<space then
                        open,space,priority=e,gap,rank
                    end
                end
            end
            local score=dist/self.UFESize+(pressure[e] or 0)*295+(clear and 0 or 420)
            -- The ally under attack is a reason to go help, not a surplus attacker.
            if calls[e] then score=dist/self.UFESize-650 end
            if e==self.UFETarget then
                local engaged=clear and dist<self.UFEDef.r+(e.IsUFE and e.UFEDef.r or 23)+165*self.UFESize
                local focused=now<(self.UFEFocusUntil or 0)
                -- An ally calling for help shouldn't break two nearby duels.
                -- Keep the current exchange through brief screens by teammates.
                if e.IsUFE and not self.UFEPressure and (clear or spotted)
                    and (engaged or (focused or e.UFETarget==self) and dist<740*self.UFESize) then
                    score=dist/self.UFESize-1440
                else
                    score=score-(engaged and 850 or clear and focused and 480 or 147)
                end
            end
            if e==self.UFERival and now<(self.UFERivalUntil or 0) then score=score-170 end
            if self.UFEPressure and e.IsUFE then
                if e.UFEState=="fall" or e.UFEState=="up" or e.UFEStun then score=score+640
                elseif e.UFETarget==self and clear and e.UFEState=="attack" then score=score-125 end
            end
            if clear and incoming(self,e) and dist<1400*e.UFESize then score=dist/e.UFESize-(e==self.UFETarget and 2100 or 750) end
            if not best or score<best then foe,best=e,score end
        end
    end
    -- The front line can enter the local scan before the rest of its group.
    local wide=current==self.UFEWideTarget and (not foe or distance(self,foe)>1400*math.max(1,self.UFESize))
    -- A call already answered by an ally need not reshuffle the other helpers.
    local helping=not open and foe and foe.IsUFE and foe~=current and pressure[foe] and foe.UFETarget~=self
    -- Do not abandon an unclaimed opponent on the next scan just to join a nearer duel.
    local unclaimed=helping and not pressure[current]
    if not duel and not first and (wide or helping) and holdingDuel(self,current,foe,unclaimed)
        and self:UFEHostile(current) and not self:UFEHidden(current) then duel=current end
    if duel then foe=duel
    elseif open and first and foe.IsUFE then foe=open
    elseif open and (foe==current or pressure[foe]) then
        -- Search order must not send the back row past a closer free teammate.
        for _,a in ipairs(allies) do
            if a~=self and a.UFETarget==current and not a.UFEDriver and not a.UFEPair
                and (a.UFEState=="idle" or a.UFEState=="walk" or a.UFEState=="run")
                and (not IsValid(current) or current.UFETarget~=a)
                and frontGap(a,open)<space
                and visible(a,open) then open=nil break end
        end
        foe=open or foe
    end
    -- Break a small-target pursuit to grow again, without reshuffling full-sized opponents.
    if giant and self:UFEHumanHeight(foe) then foe=giant end
    if not foe and live(self.UFERival) and (self.UFERival:IsPlayer() and playerTarget(self,self.UFERival) or self:UFEHostile(self.UFERival))
        and not self:UFEHidden(self.UFERival) and visible(self,self.UFERival) then foe=self.UFERival end
    -- A teammate can block sight during a throw. Keep the local opponent
    -- ahead of a distant fight, but still respond to a free attacker nearby.
    if not foe and paired and (paired==self.UFETarget or visible(self,paired)) then foe=paired end
    local route
    -- A row on the edge of sight may have only the already occupied opponents in range.
    -- Keep an unanswered challenge or a free opponent ahead of a closer occupied one.
    local edge=first and spare and foe and foe.IsUFE and (not open or priority==3)
        and distance(self,foe)>1600*math.max(1,self.UFESize)
    if self.UFEEscort then
        foe=squad.focus(self,foe,now)
    elseif not foe or edge then
        local candidate,path=self:UFEFindRemote(now,pressure,scenery)
        if not foe or candidate and candidate.IsUFE and not pressure[candidate]
            and distance(self,candidate)<distance(self,foe)+1600*math.max(1,self.UFESize) then
            foe,route=candidate,path
        end
    end
    if self.UFEData.team then
        local name=self.UFEData.skills[self.UFEData.team][7].mate
        self.UFEMate=nil
        for _,other in ipairs(allies) do
            if other.UFEId==name and other.UFETarget==foe and not (other.UFEDriver and other.UFEDriver.pilot)
                and (not self.UFEMate or distance(self,other)<distance(self,self.UFEMate)) then
                self.UFEMate=other
            end
        end
    end
    if self.UFEAirUsed then
        if not foe then
            self.UFEAirReset=self.UFEAirReset or now+5
            if now>=self.UFEAirReset then self.UFEAirUsed,self.UFEAirReset=nil,nil end
        else self.UFEAirReset=nil end
    end
    if self.UFETarget~=foe then
        resetApproach(self)
        self.UFEFocusUntil=now+4
    end
    if calls[foe] and not foe.IsUFE then
        self.UFERival,self.UFERivalUntil=foe,math.max(now+2.1,calls[foe].UFEHelpUntil)
    end
    self.UFEHelping=calls[foe]
    if route then self.UFEPath=route self.UFERepath=now+.8 end
    if not foe and self.UFETarget and not live(self.UFETarget) then self.UFEWon=true end
    self:UFETrack(foe,now)
    self.UFETarget=foe
    if foe then self.UFELeaveAt,self.UFELeaveRetry=nil,nil end
    if foe and foe.IsUFE then surround(foe,now) end
    self.UFENextSearch=now+.37
end

function ENT:UFEFreeze(duration,paired)
    if self.UFEDead or self.UFEPair and not paired or self.UFEStop > CurTime() then return end
    self.UFEStop = CurTime()+duration
    self.UFEStart = self.UFEStart+duration
    self:SetPlaybackRate(0)
end

local function closest(a,b,p)
    if not b then return a end
    local v = b-a
    return a+v*math.Clamp((p-a):Dot(v)/math.max(v:LengthSqr(),.01),0,1)
end

local function strikeGap(self,foe,move)
    local s=self.UFESize
    -- Nosferu raises its snout as the claws come up inside its usual reach.
    local margin=self.UFEId=="nx_nos" and move[1]==23 and 0 or foe.UFEDef.r
    return math.max(self.UFEDef.r+foe.UFEDef.r+3*s,
        math.min(self.UFEDef.front+foe.UFEDef.front,move[2]*s*.82+margin))
end

local function objectContact(self,a,b,radius)
    local r=Vector(1,1,1)*radius
    -- Large body strikes can start inside the ground. Find the prop first,
    -- then trace to its surface with world collisions enabled.
    local tr=util.TraceHull({start=a,endpos=b or a,mins=r*(-1),maxs=r,mask=MASK_SOLID,filter=scenery,ignoreworld=true})
    if tr.Hit and IsValid(tr.Entity) and not tr.Entity:IsWorld() then
        local path=util.TraceLine({start=center(self),endpos=tr.Entity:NearestPoint(tr.HitPos),mask=MASK_SOLID,filter=scenery})
        if path.Entity==tr.Entity or not path.Hit then return path.Entity==tr.Entity and path or tr end
    end
end

-- Probe the same contact volumes used on impact in the stance the NPC
-- will take. The rising follow-up kicks can clear a crouching opponent.
function ENT:UFEStrikeFits(foe,id,reply,advance,object)
    if not object and (not foe.IsUFE or not stageCombat(self.UFEDef) and not reply) then return true end
    local s,d=self.UFESize,self.UFEData
    local origin=self:GetPos()
    local dir=object and self:GetForward() or direction(self,foe)
    local move=d.clips[id].strike
    if not object and move and move.travel and not advance and not self:UFETowersOver(foe) then
        advance=math.Clamp(distance(self,foe)-strikeGap(self,foe,move),0,move.travel[#move.travel]*s)
    end
    if advance then origin=origin+dir*advance end
    local axis=dir*(d.reverse and d.reverse[id] and -s or s)
    local side=Vector(-axis.y,axis.x,0)
    local base=origin
    local function point(x,y,z) return base+axis*x+side*y+Vector(0,0,z*s) end
    for _,hit in ipairs(d.clips[id][3]) do
        if (hit[2]==0 or hit[2]==24) and (not object or hit[4]>0) then
            local pts=hit[8]
            -- Fast kicks and weapon sweeps can cross between samples.
            -- The boss's tentacles are animated around the opponent.
            base=hit[12] and origin+(object and dir*190*s or attackAnchor(self,foe)) or origin
            local sweep=hit[12] or stageCombat(self.UFEDef)
            -- A slow wind-up can outlast an idle shift of the foot or glove.
            -- Keep a little reserve in AI selection only, never on impact.
            local slack=sweep and not object and not self.UFEDriver and foe.UFEState=="idle" and hit[1]>=24 and 3*s or 0
            for i=1,sweep and #pts or 3 do
                local q=pts[sweep and i or 1+math.floor((#pts-1)*(i-1)/2)]
                for j=2,#q,7 do
                    local a=point(q[j],q[j+1],q[j+2])
                    local b=q[j+3] and point(q[j+3],q[j+4],q[j+5])
                    local r=(q[j+6] or hit[7])*s
                    if object then
                        local tr=objectContact(self,a,b,r)
                        if tr and tr.Entity==foe then return true end
                    elseif foe:UFEContact(a,b,math.max(r*.85,r-slack)) then return true end
                end
                if #pts==1 then break end
            end
        end
    end
    return false
end

function ENT:UFEContact(a,b,r)
    local data=self.UFEData
    local area=data.areas[self.UFEClip[4]] or data.areas[data.clips[data.motion.idle][4]]
    local tested=0
    if area then
        for _,z in ipairs(area) do
            if z[1] <= self.UFEFrame and (z[2]>=self.UFEFrame or z[2]==999) then
                local shape=data.zones[z[4]]
                local scale=data.scale
                local v=self:UFEBone(z[3],Vector(shape[1],shape[2],shape[3])*scale)
                if v and v:DistToSqr(self:GetPos())<900000*self.UFESize^2 then
                    tested=tested+1
                    local w=#shape==7 and self:UFEBone(z[5] or z[3],Vector(shape[4],shape[5],shape[6])*scale) or nil
                    if w and z[5] and z[6] then
                        local span=z[6]*scale*self.UFESize
                        if w:DistToSqr(v)>span*span then w=v+(w-v):GetNormalized()*span end
                    end
                    local near=closest(a,b,v)
                    local touch=closest(v,w,near)
                    near=closest(a,b,touch)
                    if near:DistToSqr(touch)<(r+(shape[#shape]*scale+10)*self.UFESize)^2 then return (near+touch)*.5 end
                end
            end
        end
    end
    if tested==0 or self.UFEDef.r>=55*self.UFESize then
        local mid=center(self)
        local v=closest(a,b,mid)
        local touch=closest(self:GetPos()+Vector(0,0,30*self.UFESize),self:GetPos()+Vector(0,0,self.UFEDef.h-23*self.UFESize),v)
        if v:Distance(touch)<r+self.UFEDef.r+8*self.UFESize then return (v+touch)*.5 end
    end
end

-- The ruleset's "special" flag also affects armour. A quick shot can
-- use normal armour rules and still belong to the owner's skill sliders.
local function outgoing(self,special,trap)
    local multiplier=(self.UFEDamageScale or 1)*(1+1.05*(self.UFEPressure or 0))
    local v=self.UFEPersonal
    if not v then return multiplier end
    local id
    if trap then id=self.UFETrapSkill
    elseif self.UFEState=="throw" then id=self.UFEThrowSkill
    elseif self.UFEState=="special" or special then id=self.UFEIndex end
    if id or special or trap then
        local moves=self.UFEFormSkills and self.UFEFormSkills[self.UFEId]
        return multiplier*((v.skill or 100)/100)*((moves and moves[id] or 100)/100)
    end
    return multiplier*((v.melee or 100)/100)
end

-- Round a personal bonus once over successive contacts. For example,
-- two 1-HP shots at 150% deal 2 then 1. Preview queries never spend it.
local function contactPoints(self,e,total,landed,bonus)
    if not landed then return math.floor(total) end
    if self.UFEChipTarget==e and self.UFEChipBonus==bonus then
        total=total+self.UFEChipCarry
    elseif bonus then
        total=total+.5
    end
    local points=math.floor(total)
    self.UFEChipTarget,self.UFEChipBonus,self.UFEChipCarry=e,bonus,total-points
    return points
end

-- Keep the native health scales. The defense band uses the victim's
-- current HP. The attack multipliers come from the attacker's ruleset.
function ENT:UFEDamage(e,power,special,volley,landed,trap,heavy)
    local multiplier=outgoing(self,special,trap)
    if not e.IsUFE then
        if e.IsNPC and (e:IsNPC() or e:IsNextBot()) then
            local sp=not trap and self.UFEState=="special" and self.UFEActiveSkill
            if sp and sp[7].opening and self.UFEFrame<sp[3] then sp=nil end
            local beam=sp and (clash.beam(self,self.UFEIndex) or sp[7].kind=="team")
            -- A leg or rotor-height contact can leave only one usable animation for both buttons.
            if self.UFEState=="attack" and self.UFEDriver and self.UFEDriver.pilot and self:UFEArmored(e) then
                heavy=self.UFECharged
            end
            return self:UFEExternalDamage(e,power,heavy,multiplier,beam,sp)
        end
        return math.floor(math.Clamp(power,1,280)*multiplier)
    end
    local a,b=self.UFEDef,roster[e.UFENative] or e.UFEDef
    local bonus=self.UFEPersonal and multiplier>1 and multiplier or nil
    if power==9999 then return math.floor(e:Health()*math.min(1,multiplier)) end
    -- Within these games a single damage table covers different HP pools.
    local base=a.g==b.g and stageCombat(a) and power or math.floor(power*b.unit/a.unit)
    -- Zetton Final Beam returns a fixed 100 FE3 points, independent of
    -- the finisher loadout and armor. Keep cross-game units and tuning.
    if special and self.UFEId=="fe3_zet" and self.UFEIndex==415 then return math.floor(base*multiplier) end
    local slot=math.Clamp(math.floor(e:Health()/(e.UFEHealthFactor or 1)/(b.g=="fe3" and 32 or 192)),0,8)+1
    local armor=math.floor(b.form*b.bands[slot]/128)
    local hit=math.floor(base*armor/128)
    -- Rounding the converted power before armour can erase a whole combo.
    -- Carry fractions only for actual contacts, separately for FE0 volleys.
    if hit==0 and power>0 and a.g=="fe3" and not special then
        return contactPoints(self,e,power*b.unit/a.unit*armor/128*2*multiplier,landed,bonus)
    end
    -- Stage moves split one power value across their recorded contacts.
    -- Converting and rounding every part separately also penalizes hits above 1 HP.
    if (hit==0 or stageCombat(a)) and power>0 and a.g~=b.g and a.g~="fe3" then
        local total=power*b.unit/a.unit*armor/128*multiplier
        if a.g=="fer" then total=total*(special and 1.5 or 1.625) end
        if volley and a.g=="fe0" then
            total=total+(self.UFEVolleyCarry or 0)
            self.UFEVolleyCarry=total-math.floor(total)
            return math.floor(total)
        end
        return contactPoints(self,e,total,landed,bonus)
    end
    if a.g=="fe3" then
        hit=special and math.floor(hit*a.load/100) or hit*2
    elseif a.g=="fer" then
        if base==0 and power>0 then hit=power*b.unit/a.unit*armor/128 end
        hit=math.floor(hit*(special and 1.5 or 1.625))
    end
    if bonus and hit>0 then return contactPoints(self,e,hit*multiplier,landed,bonus) end
    return math.floor(hit*multiplier)
end

local function areaScale(e)
    local v=e.UFEPersonal
    if v and v.splash==0 then return 0 end
    return (v and v.radius or 100)/100
end

local function piercesActors(e)
    return e.UFEPressure or (e.UFESize or 1)>1 and areaScale(e)>0
end

-- Scale the contact pause by the authored wind-up and impulse, independently
-- of custom damage and maximum health. Only a real melee contact reaches here.
local function strikeWeight(a,b,power,push)
    local move=a.UFEClip and a.UFEClip.strike
    local swing=move and move.windup/a.UFEDef.fps or .26
    local force=math.Clamp(power*256/a.UFEDef.unit/54,0,1)
    local pace=math.Clamp((swing-.09)/.5,0,1)
    local impulse=math.Clamp((push or 0)/78,0,1)
    local size=b.IsUFE and math.sqrt(a.UFEDef.h/math.max(1,b.UFEDef.h)) or 1
    local weight=math.Clamp(.36*force+.39*pace+.25*impulse,0,1)
    return weight,math.Clamp(size,.62,1.38)
end

function ENT:UFEHit(e,pos,power,response,push,heavy,paired,special,splash,trap,index,stagger)
    if not live(e) or self.UFEViewing then return end
    if splash and areaScale(self)==0 then return end
    if not splash and not trap then
        local sp=piercesActors(self) and self.UFEState=="special" and self.UFEActiveSkill
        local filter=sp and sp[7].area=="line" and scenery or self.UFESync and self.UFESync.filter
        if not visible(self,e,filter,self:UFEArmored(e) and pos) then return end
    end
    local reply=e==self.UFEReplyTarget and e==self.UFETarget and not splash and not trap
    if e:IsPlayer() and not playerTarget(self,e) or not e:IsPlayer() and not self:UFEHostile(e,reply) then return end
    if e.UFEPair and e.UFEPair~=self then return end
    if e==self.UFETarget and e.IsUFE and not (splash or trap) then self.UFEFocusUntil=CurTime()+4 end
    local slice=paired and (self.UFEId=="fe3_jack" and self.UFEIndex==466 or self.UFEId=="fe0_jack" and self.UFEIndex==192)
    if slice then
        local hand=self:LookupBone("track_022")
        local m=hand and self:GetBoneMatrix(hand)
        if m then pos=m*Vector(0,-16,0) end
    end
    local sp=self.UFEActiveSkill
    local opening=sp and sp[7].opening and self.UFEFrame<sp[3]
    local energy=trap or self.UFEState=="special" and not (slice or opening)
    local staged=stageCombat(self.UFEDef)
    local primary=staged and energy and not (splash or trap)
    local onset=primary and not self.UFEContactPulse
    if onset then self.UFEContactPulse=true end
    local terminal=power==9999 and not splash
    local block=e.IsUFE and guarding(e) and not paired and not terminal and not trap
    local volley=self.UFEVolley and self.UFETarget==e and not (block or splash or trap or e.UFEImmune)
    local damage=self:UFEDamage(e,power,special,volley,not (e.UFEImmune or block or splash),trap,heavy or (response>=12 and response<=19))
    if splash then
        local scale=(self.UFEPersonal and self.UFEPersonal.splash or 100)/100
        -- An ordinary soldier takes the scaled hit even when its maximum HP
        -- is smaller than the jab. Keep the safety limit for duels and armour.
        if e.IsUFE or e:IsPlayer() or self:UFEArmored(e) then damage=math.min(damage,e:GetMaxHealth()*.48) end
        if damage>0 then damage=math.max(1,math.floor(damage*splash*scale+.5)) end
    end
    if block then damage=math.floor(damage*(special and self.UFEDef.g=="fe3" and .25 or .17)) end
    if e.IsUFE and not special and self.UFEId~="fe3_cos" and #self.UFEData.finishers>0 then damage=math.min(damage,math.max(0,e:Health()-8)) end
    local impact=e.IsUFE and damage*256/e.UFEDef.unit or damage
    if energy and block then
        pos=e:GetPos()+e:GetForward()*math.max(e.UFEDef.r+21*e.UFESize,e.UFEDef.h*.36)+Vector(0,0,e.UFEDef.h*.57)
    end
    local knock=heavy or (response>=12 and response<=19) or (e.IsUFE and e.UFEStagger+(stagger or impact)>135)
    local hard=impact>=35 or knock or (staged and not energy and response==5)
    local stop=block and .052 or knock and .14 or hard and .098 or .064
    local mass
    if not energy and not paired then
        local weight
        weight,mass=strikeWeight(self,e,power,push)
        stop=block and (.044+.047*weight) or knock and (.13+.082*weight)
            or hard and (.09+.059*weight) or (.046+.048*weight)
        if not splash and not trap and self.UFEState=="attack" then
            if block and e.IsUFE then self:UFERecoil(e,4+9*weight,.13,stop) end
            if self.UFEDriver or e.UFEDriver then
                for _,fighter in ipairs({self,e}) do
                    local d=fighter.UFEDriver
                    if d and d.pilot and d.pilot.UFEDriver==d then
                        d.pilot:SetNWFloat("ufe_kick",stop*(block and -1 or 1))
                        d.pilot:SetNWFloat("ufe_impact",CurTime())
                    end
                end
            end
        end
    elseif onset and not (block or heavy) then
        stop=.104
        push=32
    end
    local axis=direction(self,e)
    if staged and e.IsUFE and not (block or splash or paired) then
        -- The simplified hurt volume returns an interior point. Keep the
        -- flash on the incoming side, even when the fist overlaps the rig.
        local r=e.UFEDef.r
        pos=pos-axis*math.Clamp((pos-e:GetPos()):Dot(axis)+r*.8,0,r)
    end
    local d=DamageInfo()
    d:SetAttacker(self)
    d:SetInflictor(self)
    d:SetDamageType(energy and DMG_ENERGYBEAM or DMG_CLUB)
    d:SetDamage(damage)
    d:SetDamagePosition(pos)
    d:SetDamageForce(axis*math.min(impact,280)*32)
    if e.IsUFE then
        local launch=self.UFEState=="attack" and (heavy or (response>=12 and response<=19))
            or self.UFEId=="fe3_zol" and self.UFEIndex>=332 and self.UFEIndex<=334
        local stun=launch and not (paired or block or splash or trap or e.UFEImmune)
            and self.UFEDef.hero~=e.UFEDef.hero and CurTime()>=(e.UFENextStun or 0)
        e.UFEImpact={response,push,heavy,paired,stop,stun,mass,stagger}
    end
    if block then self.UFEBlocked=true end
    if self.UFEDoorShot and self.UFEDoorShot.foe==e then self.UFEDoorShot.misses=0 end
    if e.UFEImmune or (e.IsUFE and damage==0) then e:OnInjured(d)
    elseif self:UFEArmored(e) then self:UFEHitArmor(e,d,damage)
    else e:TakeDamageInfo(d) end
    if IsValid(e) and e.IsUFE then e.UFEImpact=nil end
    if not self.UFEDidHit and not splash and (self.UFEState=="attack" or self.UFEState=="throw" or self.UFEState=="flight") then
        self.UFEMeleeHits=(self.UFEMeleeHits or 0)+1
    end
    self.UFEHits=self.UFEHits+1
    if e==self.UFECutBy then self.UFECutBy=nil end
    self.UFEDidHit=true
    if self.UFEState=="attack" and not splash and not trap and e==self.UFETarget then self.UFEChainHit=e end
    if not paired and not energy then
        self:UFEFreeze(stop)
        if self.UFEState=="attack" and not splash then
            self:UFEFootfall(block and .58 or hard and 1.15 or .75)
            if hard and not block and live(e) and e.IsUFE then e:UFEFootfall(1.1) end
        end
    elseif paired and (slice or not special and self.UFEState=="throw") and live(e) and self.UFEPair==e then
        local pause=heavy and .132 or .076
        self:UFEFreeze(pause,true)
        e:UFEFreeze(pause,true)
    end
    local slot=self.UFEActiveSkill and self.UFEActiveSkill[1]
    if onset and not block then
        sound.Play("ufe/contact/"..(heavy and "smash" or "strike")..".wav",pos,soundLevel(91,self.UFESize),heavy and 84 or 93,.82)
        local info=self.UFEActiveSkill and self.UFEActiveSkill[7]
        local sample=info and (not live(e) and info.fatalSound or info.impactSound)
        if sample then sound.Play("ufe/"..self.UFEDef.g.."/"..sample..".wav",pos,soundLevel(86,self.UFESize),100,.59) end
    end
    if onset and not heavy and not block then
        self:UFEEffect(3,pos,special and .87 or .56,axis,slot,index)
    elseif energy and not heavy and not block then
        self:UFEEffect(6,pos,.64,nil,slot,index)
    elseif energy and not block then
        actorSound(self,self.UFEDef.g=="fer" and 26 or 23,94)
        if not (self.UFEActiveSkill and self.UFEActiveSkill[7].travelFrames) then self:UFEEffect(3,pos,1.42,axis,slot,index) end
    elseif not primary or onset or heavy then
        local tone=block and "block" or knock and "smash" or hard and "strike" or "jab"
        local pitch=(knock and 87 or hard and 92 or 98)+(self.UFEIndex+self.UFEHits*3)%7
        if not splash then
            local native=self.UFEDef.g=="nx" and not block and not energy
            local sample=native and (knock and "nx/103" or "nx/104") or "contact/"..tone
            sound.Play("ufe/"..sample..".wav",pos,soundLevel(hard and 91 or 87,self.UFESize),pitch,hard and not block and .95 or .78)
        end
        if block and IsValid(e) then e:UFEEffect(2,pos,1,-axis)
        else self:UFEEffect(hard and 9 or 1,pos,knock and 1.21 or hard and 1 or .78,axis) end
    end
    if primary then
        -- A sustained laser has a front and a finishing blow. Repeating a
        -- full shake on every damage tick masks both contacts.
        if onset or heavy then
            self:UFEQuake(pos,block and 1.32 or heavy and 3.2 or special and 1.85 or 1.08,true,true)
            if e.IsUFE and live(e) then e:UFEGround(5,e:GetPos(),block and .68 or heavy and 1.23 or .9) end
        end
    elseif not splash then
        self:UFEQuake(pos,block and (energy and 1.32 or .47) or energy and (heavy and 3.2 or 1.22) or knock and 2.52 or hard and 1.42 or .68,hard or energy,not energy)
    end
    if not splash and not live(e) then self.UFEWon=true end
    if not (paired or splash or trap or block or terminal) and power>0 and self.UFESize>1 then
        local skill=energy and self.UFEActiveSkill
        if not energy or skill and (skill[7].area=="one" or skill[2]=="rush" and not skill[7].rushStart) then
            self:UFEImpactArea(e,pos,power,heavy,special,energy)
        end
    end
end

-- Extra reach comes from the enlarged body. Use the contact point, not
-- the attacker origin, so a forward punch cannot clear a ring behind it.
function ENT:UFEImpactArea(foe,pos,power,heavy,special,energy)
    local radius=(self.UFESize-1)*(energy and 100 or heavy and 89 or 66)*areaScale(self)
    if radius<=0 then return end
    local swept=not energy and self.UFEState=="attack"
    if swept then self.UFESwept=self.UFESwept or {} end
    for _,e in ipairs(ents.FindInSphere(pos,radius)) do
        if e~=foe and not e.UFEPair and not (swept and self.UFESwept[e]) and self:UFEHostile(e) then
            local at=e:NearestPoint(pos)
            local d=pos:Distance(at)
            if d<radius and not util.TraceLine({start=pos,endpos=center(e),filter=scenery,mask=MASK_SOLID}).Hit then
                if swept then self.UFESwept[e]=true end
                self:UFEHit(e,at,power,5,32,false,false,special,.8-.55*d/radius)
            end
        end
    end
end

-- Let the map or vehicle decide how to break. Never remove scenery directly.
local breakable={func_breakable=true,func_breakable_surf=true,func_physbox=true}
local loose={prop_physics=true,prop_physics_override=true,prop_physics_multiplayer=true,gmod_dynamite=true}
local function canHitObject(obj)
    if not IsValid(obj) or obj:IsWorld() or not scenery(obj) then return false end
    local class=obj:GetClass()
    local brush=breakable[class]
    if not brush and not loose[class] and not obj:IsVehicle() then return end
    local phys=obj:GetPhysicsObject()
    if not brush or class=="func_physbox" then
        if not IsValid(phys) or not phys:IsMotionEnabled() or obj:IsPlayerHolding()
            or IsValid(obj:GetParent()) or phys:HasGameFlag(FVPHYSICS_PLAYER_HELD) or constraint.HasConstraints(obj) then return end
    end
    return true
end
function ENT:UFEHitObject(tr,power,beam)
    local obj=tr.Entity
    if power<=0 or self.UFEPropHits and self.UFEPropHits[obj] or not canHitObject(obj) then return end
    local class=obj:GetClass()
    local brush=breakable[class]
    local amount=self:UFEExternalDamage(obj,power,false,outgoing(self,beam),beam)
    if amount<=0 then return end
    self.UFEPropHits=self.UFEPropHits or {}
    self.UFEPropHits[obj]=true
    if class=="gmod_dynamite" then obj:Explode(0,self) return end
    local dmg=DamageInfo()
    dmg:SetAttacker(self)
    dmg:SetInflictor(self)
    dmg:SetDamagePosition(tr.HitPos)
    dmg:SetDamageType(brush and DMG_BULLET or beam and DMG_ENERGYBEAM or DMG_CLUB)
    dmg:SetDamage(amount)
    local dir=(tr.HitPos-center(self)):GetNormalized()
    dmg:SetDamageForce(dir*math.min(18000,amount*60))
    if class=="func_breakable_surf" then obj:DispatchTraceAttack(dmg,tr,dir)
    else obj:TakeDamageInfo(dmg) end
end

local function clearContact(self,e,point)
    -- The midpoint of two overlapping volumes can lie just below the floor.
    if e.IsUFE then point.z=math.max(point.z,math.min(self:GetPos().z,e:GetPos().z)+1) end
    return visible(self,e,scenery,point)
end

local function checkSample(self,hit,row,j)
    local foe=self.UFETarget
    local s=self.UFESize
    local radius=(row[j+6] or hit[7])*s
    local a=self:LocalToWorld(Vector(row[j],row[j+1],row[j+2])*s)
    local b=row[j+3] and self:LocalToWorld(Vector(row[j+3],row[j+4],row[j+5])*s) or nil
    if hit[12] then
        local shift=self:GetUFEAnchor()
        a=a+shift
        if b then b=b+shift end
    end
    if self.UFEViewing then self:UFEEffect(1,b or a,.7) return true end
    local charged=hit[2]==24 and self.UFECharged and (hit[14]~=nil or hit[11]>0)
    local power=charged and hit[11] or hit[4]
    local response=charged and hit[15] or hit[5]
    local push=charged and hit[16] or hit[6]
    local stagger
    if self.UFEDef.g=="fe3" or self.UFEDef.g=="fer" then
        stagger=charged and hit[14] or hit[9]
    end
    if self.UFEWindPower then power=power*(1+self.UFEWindPower*.4) end
    local object=power>0 and objectContact(self,a,b,radius)
    -- A thrown prop can reach the target well beyond the actor's own hull.
    -- Its moving hit volume, not the gap between origins, decides contact.
    if not live(foe) and self.UFEDriver and not self.UFEPropTarget and (self.UFEState=="attack"
        or self.UFEActiveSkill and self.UFEActiveSkill[7].opening) then
        -- A fighter can walk into a swing that started in empty space.
        local mid=b and (a+b)*.5 or a
        local best
        for _,e in ipairs(ents.FindInSphere(mid,a:Distance(mid)+radius+14)) do
            if not e.UFEPair and self:UFEHostile(e) then
                local gap=mid:DistToSqr(e:NearestPoint(mid))
                if not best or gap<best then foe,best=e,gap end
            end
        end
    end
    if not live(foe) then
        if self.UFEPropTarget and (not object or object.Entity~=self.UFEPropTarget) then return end
        if object then self:UFEHitObject(object,power,false) end
        return object~=nil or not self.UFEDriver and j+7>#row
    end
    local point
    local armored=self:UFEArmored(foe)
    if armored then
        point=self:UFEArmorContact(foe,a,b,radius)
    elseif foe.IsUFE and not self:UFETowersOver(foe) then
        point=foe:UFEContact(a,b,radius)
    else
        local small=self:UFETowersOver(foe)
        local tolerance=radius+(small and math.max(14,8*s) or 14)
        local from=closest(a,b,center(foe))
        local near=foe:NearestPoint(from)
        if from:Distance(near)<tolerance then point=near end
        if small and not point and self.UFEId=="fe3_sb" and self.UFEIndex==25 then
            -- The fixed boss has a low inner lobe behind the tip of its whip.
            local root=self:UFEBone(2)
            if root then
                from=closest(root,a,center(foe))
                near=foe:NearestPoint(from)
                if from:Distance(near)<53*s then point=near end
            end
        end
    end
    -- A clear sightline to the torso need not clear a low kick. Check the
    -- contact before damaging a pane that may break during DispatchTraceAttack.
    local covered=point and not clearContact(self,foe,point) or object and not visible(self,foe,scenery)
    if object then self:UFEHitObject(object,power,false) end
    if covered then return true end
    if (self.UFEId=="fe0_ace" or self.UFEId=="fe3_ace" and hit[13]==1)
        and self:GetNWFloat("UFEFlashEnd",0)>CurTime() then power=power*2 end
    -- Test only the recorded attack volume, once per bystander per swing.
    if power>0 and self.UFEState=="attack" and self.UFENear and areaScale(self)>0 then
        for _,e in ipairs(self.UFENear) do
            if e~=foe and live(e) and e.UFEDef.hero~=self.UFEDef.hero and not e.UFEPair and not (self.UFESwept and self.UFESwept[e]) then
                local contact=e:UFEContact(a,b,radius*areaScale(self))
                if contact and visible(self,e) and clearContact(self,e,contact) then
                    self.UFESwept=self.UFESwept or {}
                    self.UFESwept[e]=true
                    self:UFEHit(e,contact,power,response,push,false,false,false,.6)
                end
            end
        end
    end
    if point then
        local heavy=charged or self.UFECharged and self.UFEDriver and self.UFEDriver.pilot and power>0 or heavyStrike(self.UFEDef,stagger or power,response) or (self.UFEId=="fer_bul" and self.UFEIndex==26)
            or (self.UFEId=="fer_ncd2" and (self.UFEIndex==10 or self.UFEIndex==11))
        if self.UFEId=="fe3_twin" and self.UFEIndex>=123 and self.UFEIndex<=126 then
            heavy=stagger+(foe.UFEStagger or 0)>=135
        end
        self:UFEHit(foe,point,power,response,push,heavy,false,self.UFEActiveSkill and self.UFEActiveSkill[7].opening,nil,nil,nil,stagger)
        -- A connected counter or a heavy blow can clear a tight ring.
        -- Share the sweep ledger so even a multi-frame swing hits only once.
        if self.UFEPressure and power>0 and areaScale(self)>0 and self.UFESurge~=self.UFEGeneration
            and (heavy or CurTime()<(self.UFEReplyUntil or 0)) and not self.UFEBlocked and self.UFEDidHit then
            self.UFESurge=self.UFEGeneration
            self.UFESwept=self.UFESwept or {}
            local origin=center(self)
            local radius=(self.UFEDef.r+(heavy and 160 or 118)*s)*areaScale(self)
            for _,e in ipairs(ents.FindInSphere(origin,radius+90*s)) do
                if e~=foe and not self.UFESwept[e] and not e.UFEPair and self:UFEHostile(e) then
                    local at=center(e)
                    if origin:Distance(at)<=radius+(e.IsUFE and e.UFEDef.r or 20)
                        and not util.TraceLine({start=origin,endpos=at,filter=scenery,mask=MASK_SOLID}).Hit then
                        self.UFESwept[e]=true
                        self:UFEHit(e,at,power,heavy and 13 or 5,heavy and 55 or 32,heavy,false,false,heavy and .62 or .46)
                    end
                end
            end
        end
        return true
    end
end

-- One sample per clip frame. A tick may cross the entire swing, or land
-- between two frames. Test the crossed samples in order, never a future one.
function ENT:UFECheckHit(hit,frame,previous)
    local pts=hit[8]
    local last=math.min(#pts,math.floor(frame-hit[1])+1)
    if last<1 then return end
    local first=previous and math.Clamp(math.floor(previous-hit[1])+2,1,last) or last
    for i=first,last do
        local row=pts[i]
        for j=2,#row,7 do
            if checkSample(self,hit,row,j) then return true end
        end
    end
end

local function shotContact(foe,from)
    local core=foe.UFEDef.core[2] or foe.UFEDef.core[1]
    local at=foe:UFEBone(core[1]) or center(foe)
    local delta=from-at
    return at+delta:GetNormalized()*math.min(delta:Length()*.68,core[2]*.82*foe.UFESize)
end

function ENT:UFECommand(e,poseOnly)
    local op,id=e[2],e[3]
    local fe=self.UFEDef.g=="fe3"
    local groups=self.UFEData.groups
    if op==41 then
        self:UFECue(id,e[4],e[5],e[6])
    elseif op==16 or op==17 then
        if (self.UFEState=="rest" or self.UFEState=="taunt") and not self.UFEData.steps[id] then
            ambientVoice(self,CurTime(),id,e[4]*.6)
            return
        end
        if self.UFEFollow then
            local sounds=self.UFEFollow.sounds or {}
            sounds["ufe/"..self.UFEDef.g.."/"..string.format("%03d.wav",id)]=true
            self.UFEFollow.sounds=sounds
        end
        actorSound(self,id,e[4],false)
    elseif op==18 then
        if self.UFEHandPose then
            self.UFEHandPose[id]=e[4]
            if self:GetBodygroup(id)==6 then return end
        end
        self:SetBodygroup(id,e[4])
    elseif op==0 or op==24 then
        if (e[13]==19 or e[13]==20) and (e[13]==20)~=(self:GetBodygroup(groups.hand0)==6) then return end
        self.UFEPending[#self.UFEPending+1]=e
    elseif op==20 then
        local toe=self:UFEFootfall(self.UFEState=="run" and 1 or self.UFEState=="walk" and .68 or .82,id,e[4])
        local moving=self.UFEState=="run" or self.UFEState=="walk"
        if toe and self.UFESize>1 then
            if moving and (type(e[4])=="table" or not (self.UFEClip and self.UFEClip.stepSound)) then giantStep(self,toe)
            elseif self.UFEState=="attack" or self.UFEState=="special" then giantStep(self,toe,.46) end
        elseif toe and moving and (type(e[4])=="table" or CurTime()>=(self.UFENextStep or 0)) then
            self:UFEQuake(toe,self.UFEState=="run" and .86 or .32)
        end
        if moving or self.UFEViewing and self.UFEClip.previewStep then stepCue(self,toe) end
    elseif op==22 then
        if self.UFEState=="thrown" or self.UFEState=="fall" then return end
        if id<=3 and self.UFEData.soles[self.UFEIndex] then return end
        if self.UFESize>1 and (self.UFEState=="walk" or self.UFEState=="run") and not canPlant(self) then return end
        if (self.UFEDustTime or 0)<CurTime() then
            self:UFEGround(5,self:GetPos(),math.Clamp(id/11,.4,1.7))
            self.UFEDustTime=CurTime()+.04
        end
    elseif op==23 and not self.UFEViewing then
        if self.UFEState=="thrown" or self.UFEState=="fall" then return end
        if (self.UFEState=="run" or self.UFEState=="walk") and (self.UFESize>1 or CurTime()<(self.UFENextStep or 0)) then return end
        self:UFEQuake(self:UFEBone(e[4]) or self:GetPos(),math.min(id*1.45,5))
    elseif op==9 then
        if self.UFEId=="fe0_ace" and id==36 or self.UFEId=="fe3_ace" and id==241 and self.UFEIndex==460 then
            if not self.UFEViewing then self:SetNWFloat("UFEFlashEnd",CurTime()+8) end
        elseif self.UFEHandPose and id>=28 and id<=34 then
            if id==31 or id==30 or id==28 then
                self:SetBodygroup(groups.hand1,6)
            elseif id==32 or id==29 then
                self:SetBodygroup(groups.hand1,self.UFEHandPose[groups.hand1])
            end
            if id==33 or id==28 then
                self:SetBodygroup(groups.hand0,6)
                self.UFEClawEnd=CurTime()+(self.UFEViewing and 1 or 10)
            end
        elseif groups.prop and (id==37 or id==38) and self.UFEDef.n=="dada" then
            self:SetBodygroup(groups.prop,id==37 and 1 or 0)
        elseif groups.crest and (id==(fe and 201 or 69) or id==(fe and 202 or 70)) then
            self:SetBodygroup(groups.crest,id==(fe and 201 or 69) and 1 or 0)
        elseif poseOnly then return
        elseif e[5] then
            local foe=self.UFEPair
            if not self.UFEViewing and not (self.UFEThrowShots and held(self,foe)) then return end
            local off=e[7]
            local from=self:UFEBone(e[4],off and Vector(off[1],off[2],off[3]) or Vector(0,-22,0))
            if not from then return end
            local goal=self.UFEViewing and from+self:GetForward()*180*self.UFESize or shotContact(foe,from)
            local tr=util.TraceLine({start=from,endpos=goal,filter=scenery,mask=MASK_SOLID})
            if not self.UFEViewing and not tr.Hit and not tr.StartSolid then self.UFEThrowShots[e[6]]=from end
            self:UFEEffect(24,from,e[5]/(60*self.UFERate),tr.HitPos,not tr.Hit and foe)
        elseif id==(fe and 47 or 1) or (fe and id==48) then
            if self.UFEState~="thrown" and self.UFEState~="fall" then self:UFEGround(5,self:GetPos(),1.05) end
        elseif id==(fe and 52 or 7) or (not fe and id==214) then
            self:UFEEffect(6,center(self),1)
        elseif id>0 then
            self:UFEEffect(7,self:UFEBone(self.UFEData.handJoint or 0) or center(self),.8)
        end
    end
end

-- Lock only after a real close approach. Different rigs, a sidestep, guard
-- or another throw keep the normal hit test and independent reactions.
local function receiveMove(e,foe)
    local sp=e.UFEActiveSkill
    local move=sp and sp[7].receive
    if move and foe.IsUFE and foe.UFEDef.g==e.UFEDef.g and foe.UFESize==e.UFESize and foe.UFEData.clips[move[1]] then return move end
end
local function catchMove(e,foe,move,frame)
    local stunned=foe.UFEStun and e.UFEFollowFired and (e.UFEActiveSkill[7].fx=="swing"
        or foe.UFEStun.source==e and e.UFEGripTarget==foe)
    if e.UFEPair or foe.UFEPair or foe.UFEStun and not stunned or foe.UFEViewing or e.UFEFollow or guarding(foe) then return end
    if not stunned and not canCatch(foe) then return end
    local delta=foe:GetPos()-e:GetPos()
    local reach=move[3][1][2]
    if math.abs(delta.z)>29*e.UFESize or delta:Length()>(reach+64)*e.UFESize or not visible(e,foe) then return end
    if e.UFEGripTarget and not canLift(e,foe,e.UFEActiveSkill[7]) then return end
    if not foe:UFEPlay(move[1],"thrown",e.UFERate*60/foe.UFEDef.fps) then return end
    local yaw=delta:Angle().y
    e:SetAngles(Angle(0,yaw,0))
    foe:SetAngles(Angle(0,yaw+180,0))
    e.loco:SetVelocity(vector_origin)
    foe.loco:SetVelocity(vector_origin)
    e.UFEPair,foe.UFEPair=foe,e
    e.UFEGripped=true
    e.UFEGripPos=e:GetPos()
    foe.UFEPush,foe.UFEDuet,foe.UFEGripBehind=nil,move,nil
    foe.UFEPairBase=foe:GetPos()
    foe.UFEGripPos=foe.UFEPairBase
    foe.UFEStart=e.UFEStart+move[2]/(60*e.UFERate)
    foe:SetCycle(math.Clamp((frame-move[2])/(foe.UFEClip[1]-1),0,.999))
end

local function duetGoal(e,frame,landing)
    local move=landing and landing.move or e.UFEDuet
    -- The receiver's baked path follows the actual ankle even when the
    -- server hasn't updated both bone caches on the same tick.
    local path,lead=e.UFEData.clips[move[1]][8] or move[3],e.UFEPair
    local time=frame+move[2]
    local a,b=path[1],path[1]
    for i=2,#path do
        a,b=path[i-1],path[i]
        if time<=b[1] then break end
    end
    local t=math.Clamp((time-a[1])/(b[1]-a[1]),0,1)
    local x,y=Lerp(t,a[2],b[2]),Lerp(t,a[3],b[3])
    local origin=landing and landing.origin or lead:GetPos()
    local axis=landing and landing.axis or lead:GetForward()
    local side=landing and landing.side or lead:GetRight()
    local goal=origin+(axis*x-side*y)*e.UFESize
    local f=math.min(1,frame/10)
    return LerpVector(f*f*(3-2*f),landing and landing.base or e.UFEPairBase,goal)
end

local rushMargin=12
local function rushRange(e,foe,info)
    local move=not info and receiveMove(e,foe)
    if move then return move[3][1][2]*e.UFESize end
    local r=foe.IsUFE and foe.UFEDef.r or 22
    info=info or e.UFEActiveSkill and e.UFEActiveSkill[7]
    if info and info.rushReach then return r+info.rushReach*e.UFESize end
    local fx=info and info.fx
    if fx=="kick" then return r+119*e.UFESize end
    if fx=="blade" then return r+172*e.UFESize end
    if fx=="sabre" then return r+179*e.UFESize end
    if fx=="whip" then return r+158*e.UFESize end
    if fx=="coil" then return r+138*e.UFESize end
    if e.UFEId=="fe0_bk" and e.UFEIndex==149 then return r+164*e.UFESize end
    if e.UFEId=="fer_gomo" and e.UFEIndex==3 then return r+190*e.UFESize end
    return math.max(r+e.UFEDef.r+34*e.UFESize,e.UFEDef.front+(foe.IsUFE and foe.UFEDef.front or r)+6*e.UFESize)
end

-- The originals are duels. In GMod secondary targets use the visible
-- path or impact area, never the primary target's instant-win effect.
function ENT:UFESplash(foe,sp,aim,power,special,missed)
    local mode=sp[7].area
    if mode=="one" or power<=0 or areaScale(self)==0 then return end
    -- An enemy that dodged the projectile can still be in its blast.
    local includeTarget=missed and (mode=="blast" or mode=="burst") and (sp[2]=="shot" or sp[2]=="disc")
    local origin=center(self)
    local line,wave=mode=="line",mode=="wave"
    local crowd=self.UFEPressure and (line or wave or mode=="blast" or mode=="burst")
    local stop=line and aim+(aim-origin):GetNormalized()*116*self.UFESize or aim
    local from=(line or wave) and origin or aim
    local mid=(from+stop)*.5
    local radius=(line and 29 or mode=="trap" and 181 or (sp[2]=="burst" or sp[7].rushStart) and 161 or 116)*self.UFESize
    radius=radius*areaScale(self)
    if crowd then radius=radius*(line and 1.55 or 1.45) end
    local impact=line and (self.UFESize-1)*100*areaScale(self) or 0
    local search=from:Distance(stop)*.5+math.max(radius,impact)+140*self.UFESize
    for _,e in ipairs(ents.FindInSphere(mid,search)) do
        if (e~=foe or includeTarget) and not e.UFEPair and self:UFEHostile(e) then
            local at=center(e)
            local near=(line or wave) and closest(origin,stop,at) or aim
            local d=at:Distance(near)
            local width=wave and radius*(.55+.45*origin:Distance(near)/math.max(1,origin:Distance(stop))) or radius
            local reach=width+(e.IsUFE and e.UFEDef.r or 21)
            local start=from
            if impact>0 and at:Distance(aim)/impact<d/reach then
                start,d,reach=aim,at:Distance(aim),impact
            end
            if d<reach and not util.TraceLine({start=start,endpos=at,filter=(crowd or self.UFESize>1) and scenery or {self,foe,e},mask=MASK_SOLID}).Hit then
                local fraction=crowd and (line and .82 or .88-.36*d/reach) or line and .6 or .75-.45*d/reach
                if line and start==aim then fraction=fraction*(1-.6*d/reach) end
                self:UFEHit(e,at,power,5,crowd and 46 or 22,false,false,special,fraction)
            end
        end
    end
end

-- Bullton's SP leaves ten independent contacts around the marked point.
local function placeTraps(self,foe,power)
    self.UFETraps={}
    self.UFETrapEnd=CurTime()+8
    self.UFETrapPower,self.UFETrapSkill=power,self.UFEIndex
    self.UFETrapNext=CurTime()+.18
    if self.UFEId=="fe0_hipo" then
        local pos=self:GetPos()+Vector(0,0,27*self.UFESize)
        self.UFETraps[1]=pos
        self:UFEEffect(10,pos,1)
        return
    end
    local origin=foe:GetPos()+Vector(0,0,27*self.UFESize)
    local radius=(foe.IsUFE and foe.UFEDef.r or 35)+131*self.UFESize
    for j=0,9 do
        local pos=origin+Angle(0,j*36,0):Forward()*radius
        if not util.TraceLine({start=origin,endpos=pos,filter={self,foe},mask=MASK_SOLID_BRUSHONLY}).Hit then
            self.UFETraps[#self.UFETraps+1]=pos
            self:UFEEffect(10,pos,1)
        end
    end
end

local function capsule(self,e)
    if e.UFEGod then return end
    local bank=e.UFEDef.g=="fe0" and e.UFEData.received[15]
    local reaction=bank and bank[530]
    local rate=2.25
    local delay=reaction and reaction[2][1]/(60*rate) or 1.85
    e:UFEPlay(reaction and reaction[1] or e.UFEData.motion.guard,"captured",rate)
    e.UFEHold=math.max(0,delay+.25-(e.UFEClip[1]-1)/(60*rate))
    e:SetNWFloat("UFECapsuleEnd",CurTime()+delay)
    local serial=e.UFEGeneration
    timer.Simple(delay*.5,function()
        if live(self) and live(e) and e.UFEGeneration==serial then actorSound(self,328,92,true) end
    end)
    timer.Simple(delay,function()
        if not live(e) or e.UFEGeneration~=serial or not live(self) then return end
        self:UFEHit(e,center(e),self.UFETrapPower,5,9,false,false,true,nil,true)
    end)
end

local function checkTraps(self,now)
    if now>=self.UFETrapEnd then self.UFETraps=nil return end
    self.UFETrapNext=now+.07
    for j=#self.UFETraps,1,-1 do
        local pos=self.UFETraps[j]
        for _,e in ipairs(ents.FindInSphere(pos,45*self.UFESize)) do
            if self:UFEHostile(e) and not e.UFEPair and
                not util.TraceLine({start=pos,endpos=center(e),filter={e,self},mask=MASK_SOLID}).Hit then
                if e.IsUFE and self.UFEId=="fe0_hipo" then capsule(self,e)
                else self:UFEHit(e,pos,self.UFETrapPower,5,9,false,false,false,nil,true) end
                self:UFEEffect(10,pos,0)
                self:UFEEffect(3,pos,.54)
                actorSound(self,self.UFEId=="fe0_hipo" and 327 or 550,74)
                table.remove(self.UFETraps,j)
                break
            end
        end
    end
end

local machines={kj=true,gb=true,robo=true,ak=true}
function ENT:UFERelease(sp,rushGap)
    local info=sp[7]
    local i=self.UFEHitStep or 1
    if not self.UFEViewing and needsGrip(info)
        and (info.grabs or not held(self,self.UFETarget) or self.UFETarget.UFEDuet~=info.receive) then
        self.UFEReleased=true
        return
    end
    if info.kind=="heal" then
        if not self.UFEViewing and inReach(self,self.UFECare)
            and (self.UFECare==self or self:UFEAidWindow(self.UFECare,CurTime())) then self:UFERestore(self.UFECare,info) end
        self.UFEReleased=i>=info.count
        self.UFEHitStep=i+1
        self.UFEHitFrame=self.UFEHitFrame+info.interval
        return
    end
    local hit=info.hits[i]
    local nextHit=info.hits[i+1]
    self.UFEReleased=not nextHit
    if nextHit then
        self.UFEHitStep=i+1
        if self.UFEVolley then
            self.UFEHitFrame=self.UFEHitFrame+self.UFEVolley[i+1]-self.UFEVolley[i]
        else
            self.UFEHitFrame=math.max(self.UFEHitFrame+1,nextHit[1])
        end
    end
    local foe=self.UFETarget
    if self.UFEViewing then
        if info.fx=="chop" or info.grabs or self.UFESeeking then return end
        if info.rushStart then
            self:SetUFEAim(center(self)+self:GetForward()*self.UFEDef.r)
            return
        end
        self:UFEEffect(info.fx=="legend" and 21 or info.fx=="ultrakey" and 22 or 3,center(self)+self:GetForward()*460*self.UFESize,1)
        return
    end
    if info.form and info.form~=self.UFEId then
        switchInPlace(self,info.form)
    end
    if info.kind=="upgrade" then
        if self.UFEId=="fe0_baba" then
            if live(foe) and foe.IsUFE and foe.UFEDef.hero then self.UFECopy=foe.UFEId end
            return
        end
        self.UFEUpgraded=true
        return
    end
    -- Count a complete projectile salvo once. A hit on the intended target clears the streak.
    local door=self.UFEDoorShot
    if door and door.foe==foe and i==1 and projectile(sp) then door.misses=door.misses+1 end
    local aim=self.UFEVolleyGoals and self.UFEVolleyGoals[i] or self:GetUFEAim()
    if self.UFEPropTarget or self.UFEFreeAim then
        if info.kind=="pacify" then return end
        local start=center(self)
        local tr=util.TraceLine({start=start,endpos=aim+(aim-start):GetNormalized()*3,filter=self,mask=MASK_SOLID})
        if not hit or not tr.Hit or self.UFEPropTarget and tr.Entity~=self.UFEPropTarget then return end
        local obj=self:UFETraceActor(tr.Entity)
        if self.UFEFreeAim then self:SetUFEAim(tr.HitPos) end
        if sp[2]=="rush" and start:Distance(tr.HitPos)>rushRange(self,obj,info) then return end
        if self.UFEFreeAim and self:UFEHostile(obj) and not obj.UFEPair then
            self:UFEHit(obj,tr.HitPos,hit[2],5,26,false,false,hit[3]==1)
            self:UFESplash(obj,sp,tr.HitPos,hit[2],hit[3]==1)
        else
            self:UFEHitObject(tr,hit[2],true)
            collision(self,tr,14,hit[3]==1 and 1.36 or .78)
        end
        return
    end
    if info.travelFrames and not aim:IsZero() then
        -- Detonate once at the released position, even if the target has moved.
        self:UFEEffect(info.fx=="legend" and 21 or 22,aim,1)
        self:UFESplash(foe,sp,aim,hit[2],true)
    end
    if not live(foe) or distance(self,foe)>1400*math.max(self.UFESize,foe.UFESize or 1) then return end
    local straight=sp[2]=="ray" or sp[2]=="arc"
    local path=util.TraceLine({start=straight and center(self) or self:WorldSpaceCenter(),endpos=straight and not aim:IsZero() and aim or foe:WorldSpaceCenter(),filter=piercesActors(self) and info.area=="line" and scenery or self.UFESync and self.UFESync.filter or {self,foe},mask=MASK_SOLID})
    if path.Hit and self:UFETraceActor(path.Entity)~=foe then
        if hit and projectile(sp) then self:UFEHitObject(path,hit[2],true) end
        if hit and (sp[2]=="ray" or sp[2]=="arc") then collision(self,path,14,hit[3]==1 and 1.36 or .78) end
        return
    end
    if info.kind=="trap" or info.kind=="capsule" then placeTraps(self,foe,info.trapPower) return end
    if not hit then return end
    local armored=not foe.IsUFE and self:UFEArmored(foe)
    local r=foe.IsUFE and foe.UFEDef.r or armored and 38 or 22
    local power,special=hit[2],hit[3]==1
    if info.closeDamage and distance(self,foe)<=rushRange(self,foe)+32*self.UFESize then power=info.closeDamage end
    if info.travelFrames then
        if aim:IsZero() then return end
        local at=center(foe)
        local d=at:Distance(aim)
        local direct=r+(info.fx=="legend" and 113 or 31)*self.UFESize
        if d>direct then
            local reach=r+161*self.UFESize*areaScale(self)*(self.UFEPressure and 1.45 or 1)
            if d<reach and not util.TraceLine({start=aim,endpos=at,filter=scenery,mask=MASK_SOLID}).Hit then
                self:UFEHit(foe,at,power,5,22,false,false,special,.75-.45*d/reach)
            end
            return
        end
    elseif info.fx=="lift" or info.fx=="feed" then
        if self.UFEPair~=foe or not foe.UFEAirHeld then return end
        self:UFEEndPair()
    elseif sp[2]=="rush" then
        local tolerance=(info.rushStart and rushMargin or 58)*self.UFESize
        if self.UFEPair~=foe and distance(self,foe)>rushRange(self,foe)+tolerance then
            if not foe.IsUFE or (rushGap or -self:UFEOverlap(foe,direction(self,foe),tolerance))>=tolerance then return end
        end
    else
        if aim:IsZero() then aim=center(foe) end
        local at=center(self)
        local extend=(info.area=="line" and 125 or 28)*self.UFESize
        local tip=aim+(aim-at):GetNormalized()*extend
        local near=closest(at,tip,center(foe))
        local missed=near:Distance(center(foe))>r+21*self.UFESize and not (armored and self:UFEArmorContact(foe,at,tip,21*self.UFESize))
        self:UFESplash(foe,sp,aim,power,special,missed)
        if missed then
            self:UFEEffect(7,aim,.52)
            return
        end
    end
    if info.kind=="pacify" and foe.IsUFE then
        if foe.UFEImmune or outgoing(self,true)==0 then return end
        if self.UFEDef.g=="fe3" and machines[foe.UFEDef.n] then return end
        self.UFEHits=self.UFEHits+1
        self.UFEDidHit=true
        self.UFEWon=true
        foe.UFEDead=true
        foe:UFEPlay(foe.UFEData.motion.idle,"calm")
        foe:SetSolid(SOLID_NONE)
        foe:UFEEffect(6,center(foe),1.1)
        timer.Simple(1.15,function()if IsValid(foe) then foe:Remove() end end)
        return
    end
    if foe.IsUFE and guarding(foe) then
        if self.UFEId=="fe0_sev" and self.UFEIndex==203 then self.UFERethrow=foe end
        if info.pierceGuard or power==9999 then foe:UFEIdle()
        elseif foe.UFEReflect and foe.UFECover==self and foe.UFEReadSerial==self.UFEGeneration then
            -- Only a real hit on the chosen guard charges the return. Absorb
            -- the remaining hits of this beam without scheduling extra shots.
            if not foe.UFEAbsorbed then
                foe.UFEAbsorbed=true
                foe:UFECue(foe.UFEId=="fe3_zet" and 509 or 287,.61)
            end
            return
        end
    end
    local hard=not nextHit and special and sp[2]~="ring"
    local together=self.UFEPair==foe
    local point=together and (foe:UFEBone(0) or center(foe)) or armored and path.Hit and path.HitPos or center(foe)
    local limbs=self.UFEDef.strikeBones and self.UFEDef.strikeBones[sp[1]]
    local limb=limbs and limbs[i] or info.fx=="kick" and (tonumber(info.emitter) or 5) or info.rushStart and self.UFEDef.g=="dx" and tonumber(info.emitter)
    if not together and not guarding(foe) and (limb or not info.rushStart and (info.rushReach or info.fx=="blade" or info.fx=="sabre")) then
        local height=info.hitHeights and info.hitHeights[i]
        local bone=not height and self:LookupBone(limb and string.format("track_%03d",limb) or info.rushReach and info.emitter or "track_022")
        local m=bone and self:GetBoneMatrix(bone)
        local tip=height and self:GetPos()+Vector(0,0,height*self.UFESize) or m and m:GetTranslation()
        if limb and limb>=100 and self.UFEDef.g=="dx" then
            local id=self:LookupAttachment("muzzle"..(limb-100))
            local socket=id and id>0 and self:GetAttachment(id)
            if socket then tip=socket.Pos end
        end
        if tip then
            if not info.rushStart then point=point-direction(self,foe)*r*.7 end
            if (limb or height) and foe.IsUFE then
                local z,h=foe:GetPos().z,foe.UFEDef.h
                point.z=math.Clamp(tip.z,z+h*.04,z+h*.96)
            else point.z=math.Clamp(tip.z,point.z-r,point.z+r) end
        end
    end
    if info.rushStart then
        point=point-direction(self,foe)*math.min(r*.85,distance(self,foe)*.5)
        self:SetUFEAim(point)
        self:UFESplash(foe,sp,point,power,special)
    end
    self:UFEHit(foe,point,power,hard and 14 or 4,hard and 65 or 7,hard,together,special,nil,nil,i)
    if sp[2]=="ring" and live(foe) and foe.IsUFE and not foe.UFEGod and not guarding(foe) then
        if foe.UFEState~="hurt" then foe:UFEPlay(foe.UFEData.motion.hurt[1],"hurt") end
        foe.UFEHold=.79
    elseif self.UFEBeamEnd and self.UFEDidHit and live(foe) and foe.IsUFE and foe.UFEState=="fall" then
        foe.UFEHeldBy=self
    end
end

local function dropGrip(e)
    e.UFERise,e.UFELanded=nil,false
    local d=e.UFEData.motion
    if e.UFEFrame<20 and d.hurt[1] then e:UFEPlay(d.hurt[1],"hurt",1.14)
    else e:UFEPlay(d.fall,"fall",1.25) end
end

function ENT:UFEEndPair(interrupted)
    local other=self.UFEPair
    self.UFEDuet,self.UFEGripPos=nil,nil
    self.UFEPair,self.UFEPairBase,self.UFEEntry=nil,nil,nil
    if self.UFEAirHeld then air.stop(self) end
    if IsValid(other) and other.UFEPair==self then
        local dropped=interrupted and other.UFEState=="thrown" and not other.UFEDead and other:GetCycle()<.91
        other.UFEDuet,other.UFEGripPos=nil,nil
        other.UFEPair,other.UFEPairBase,other.UFEEntry=nil,nil,nil
        if other.UFEAirHeld then air.stop(other) end
        if dropped then dropGrip(other) end
    end
end

local function freeMove(ent, offset,partner)
    if offset:LengthSqr()<.00001 then return end
    local p=ent:GetPos()
    local r=ent.UFEDef.r
    if not ent.UFEPair then r=r-math.min(1.5,r*.06) end
    local sweep={start=p,endpos=p+offset,mins=Vector(-r,-r,math.min(3,r*.18)),maxs=Vector(r,r,ent.UFEDef.h*.96),filter=partner and {ent,partner} or ent,mask=MASK_NPCSOLID}
    local tr=util.TraceHull(sweep)
    if tr.StartSolid and partner and not ent.UFEPair then
        -- A third overlapping hull can pin both actors. Only exclude actors
        -- already inside the starting box during this small separation step.
        for _,e in ipairs(ents.FindInBox(p+sweep.mins,p+sweep.maxs)) do
            if e.IsUFE and e~=ent and e~=partner and not e.UFEPair then
                sweep.filter[#sweep.filter+1]=e
            end
        end
        if #sweep.filter>2 then tr=util.TraceHull(sweep) end
    end
    if not tr.StartSolid and tr.Fraction>.03 then
        ent:SetPos(p+offset*(tr.Hit and tr.Fraction-.02 or 1))
    end
    return tr
end

-- Test only the body core; hand/foot contact is handled by UFECheckHit.
local function bodyPoints(e)
    local points={}
    for i,shape in ipairs(e.UFEDef.core) do
        local p=shape[3]
        points[i]=shape[1]>=0 and e:UFEBone(shape[1],p and Vector(p[1],p[2],p[3])) or center(e)
    end
    return points
end

local function closingPair(e,foe)
    if e.UFETarget~=foe or e.UFEReleased or e.UFEGripped then return false end
    local move=receiveMove(e,foe)
    if not move or e.UFEFrame>move[2]+16 then return false end
    local fx=e.UFEActiveSkill[7].fx
    return fx=="swing" or fx=="slam" or fx=="toss" or fx=="piercer"
        or fx=="uppercut" and e.UFEFrame>=move[2]-10
end

function ENT:UFEOverlap(foe,dir,advance)
    -- The reaching limbs must not push a matching receiver out of range.
    -- Movement traces and the two standing hulls still limit the approach.
    if closingPair(self,foe) or not advance and closingPair(foe,self) then return -(advance or 0) end
    local a,b=bodyPoints(self),bodyPoints(foe)
    local need=-(advance or 0)
    for i,p in ipairs(a) do
        for j,q in ipairs(b) do
            local v=q-p
            local radius=self.UFEDef.core[i][2]*(self.UFESize or 1)+foe.UFEDef.core[j][2]*(foe.UFESize or 1)
            local along=v:Dot(dir)
            local lateral=v:LengthSqr()-along*along
            if lateral<radius*radius and along>-radius then
                need=math.max(need,math.sqrt(radius*radius-lateral)-along)
            end
        end
    end
    return need
end

local function yieldSpace(e,dir,amount,partner)
    local name=e.UFEDef.n
    if name=="gata" or name=="zol" then return 0 end
    local p=e:GetPos()
    local edge=p+dir*(amount+e.UFEDef.r*.8)
    if not util.TraceLine({start=edge+Vector(0,0,20),endpos=edge-Vector(0,0,54),filter=e,mask=MASK_NPCSOLID}).Hit then return 0 end
    local vel=e.loco:GetVelocity()
    if vel:Dot(dir)<0 then e.loco:SetVelocity(vel-dir*vel:Dot(dir)) end
    freeMove(e,dir*amount,partner)
    return (e:GetPos()-p):Dot(dir)
end

local function linkTravel(frames)
    return math.min(64,6*frames)
end

-- Move the hull along the omitted part of the authored approach. The attack
-- samples stay local to the mesh. Never snap to the target or extend a hit.
local function advanceStrike(self,move,previous,frame)
    local path,foe=move.travel,self.UFETarget
    local last=path and #path-1 or self.UFEChainStep and move.windup
    local carry=path and move.multi and last>move.windup
    if not last or previous>=last or self.UFEDidHit and not carry or self.UFEPair or self.UFEViewing
        or not live(foe) or not foe.IsUFE or self:UFETowersOver(foe) or not self.loco:IsOnGround() then return end
    local function offset(t)
        -- Linked clips restart at the origin. Follow the recoil only during
        -- the wind-up, using the same speed, spacing and hull checks as a rush.
        if not path then return math.min(t/last,1)*linkTravel(last) end
        if t>=#path-1 then return path[#path] end
        local i=math.floor(t)+1
        return Lerp(t%1,path[i],path[i+1])
    end
    local from=offset(previous)
    local part=offset(frame)-from
    if part<=0 then return end
    local dir=self:GetForward()*(self.UFEReverse and -1 or 1)
    local room=(foe:GetPos()-self:GetPos()):Dot(dir)-strikeGap(self,foe,move)
    if room<=0 then return end
    -- Chained takes retain their own steps. Spend only this frame's travel,
    -- even if the preceding hit pushed the opponent out of reach.
    local allowed=carry and room or room*part/(offset(last)-from)
    local step=math.min(part*self.UFESize,allowed,980*self.UFESize*engine.TickInterval())
    step=-self:UFEOverlap(foe,dir,step)
    if step>0 then yieldSpace(self,dir,step) end
end

function ENT:UFEKeepSpace(now)
    if self.UFETeamWalk or self.UFESync or self.UFEPair or self.UFEViewing or self.UFEAirborne or self.UFEDrop or self.UFELink or self.UFEStop>now then return end
    if now>=(self.UFENearTime or 0) then
        self.UFENearTime=now+.12
        self.UFENear={}
        for _,e in ipairs(ents.FindInSphere(self:GetPos(),485*math.max(1,self.UFESize))) do
            if e.IsUFE and e~=self then self.UFENear[#self.UFENear+1]=e end
        end
    end
    for _,e in ipairs(self.UFENear) do
        -- The larger actor sees the whole contact radius even when the
        -- smaller actor was created first and its search misses the giant.
        if live(e) and (self.UFESize>e.UFESize or self.UFESize==e.UFESize and self:EntIndex()<e:EntIndex())
            and not e.UFEPair and not e.UFESync and not e.UFETeamWalk and not e.UFEAirborne and e.UFEStop<=now and distance(self,e)<self.UFEDef.front+e.UFEDef.front+160*self.UFESize then
            local dir=direction(self,e)
            if dir:IsZero() then dir=Angle(0,self:EntIndex()*137+e:EntIndex()*59,0):Forward() end
            local depth=self:UFEOverlap(e,dir)
            -- A diagonal throw can end with both axis-aligned hulls already
            -- touching. Ignore only the partner while moving apart.
            local delta=e:GetPos()-self:GetPos()
            -- Let the foot pads reach a small opponent before the upright
            -- movement box pushes them away. Core collisions still separate.
            local stepping=e==self.UFETarget and (self.UFEState=="run" or self.UFEState=="walk")
                and self:UFETowersOver(e)
            if not stepping and delta.z<self.UFEDef.h and -delta.z<e.UFEDef.h then
                local hull=(self.UFEDef.r+e.UFEDef.r+1)/math.max(math.abs(dir.x),math.abs(dir.y))
                depth=math.max(depth,hull-flat(delta):Length())
            end
            if depth>1 then
                local shift=math.min(depth,engine.TickInterval()*530*math.max(.24*self.UFESize,e.UFESize))
                local moved=yieldSpace(self,-dir,shift*e.UFESize/(self.UFESize+e.UFESize),e)
                local other=yieldSpace(e,dir,shift-moved,self)
                if moved+other<shift-1 then yieldSpace(self,-dir,shift-moved-other,e) end
            end
        end
    end
end

local function entryClear(e,partner,offset)
    local p,r,s=e:GetPos(),e.UFEDef.r,e.UFESize
    if offset:LengthSqr()<s*s then return true end
    local goal=p+offset
    local filter={e,partner}
    local path=util.TraceHull({start=p,endpos=goal,filter=filter,mask=MASK_NPCSOLID,
        mins=Vector(-r,-r,math.min(3,r*.18)),maxs=Vector(r,r,e.UFEDef.h*.96)})
    if path.Hit or path.StartSolid then return false end
    local floor=util.TraceLine({start=goal+Vector(0,0,6*s),endpos=goal-Vector(0,0,29*s),filter=filter,mask=MASK_NPCSOLID})
    return floor.Hit and not floor.StartSolid
end

function ENT:UFETryThrow(foe,grabs)
    local data=self.UFEData
    if not live(foe) or foe.UFEGod or not foe.IsUFE or self.UFESize~=foe.UFESize or foe.UFEDef.g~=self.UFEDef.g
        or self.UFEPair or foe.UFEPair or foe.UFEAirborne or foe.UFEDrop
        or math.abs(self:GetPos().z-foe:GetPos().z)>29*self.UFESize or not visible(self,foe) then return false end
    local follow=grabs and self.UFEFollowFired and self.UFEGripTarget==foe and foe.UFEStun and foe.UFEStun.source==self
    if foe.UFEStun and not follow then return false end
    local ground=not grabs and foe.UFEState=="fall" and foe.UFELanded==true
    if not ground and not follow and foe.UFEState~="walk" and foe.UFEState~="idle" and foe.UFEState~="guard" and foe.UFEState~="attack"
        and not (grabs and (foe.UFEState=="run" or foe.UFEState=="rest" or foe.UFEState=="hurt" or foe.UFEState=="taunt")) then return false end
    local function reactionFor(choice)
        local bank=foe.UFEData.received[not grabs and choice[6] or data.book]
        return bank and bank[choice[2]]
    end
    local delta=flat(self:GetPos()-foe:GetPos())
    local dist=delta:Length()
    if dist<1 then return false end
    local dir=delta:GetNormalized()
    local limit=85*self.UFESize
    local approach=limit
    local q
    if grabs then
        if guarding(foe) then return false end
        q=grabChoice(self,foe,grabs)
        if not q then return false end
    else
        local pairs,least={},math.huge
        local function consider(choice)
            local count=self.UFEUses[choice[1]] or 0
            if count<least then pairs,least={},count end
            if count==least then pairs[#pairs+1]=choice end
        end
        -- Test the actual two-axis entry before choosing the least-used move.
        -- Otherwise one unplayable hold can starve every other throw.
        -- A bulky opponent can already be touching at twice the authored
        -- spacing. Allow a longer, swept step only while actually touching.
        if dist>limit and not ground then
            local touch=(self.UFEDef.r+foe.UFEDef.r+1)/math.max(math.abs(dir.x),math.abs(dir.y))
            local pad=5*self.UFESize
            if dist<=touch+pad or self:UFEOverlap(foe,-dir,pad)>-pad then approach=2*limit end
        end
        for _,choice in ipairs(data.throws) do
            local offset=math.sqrt(choice[3]^2+choice[4]^2)*self.UFESize-dist
            if (choice[7]==true)==ground and reactionFor(choice) and offset>=-approach and offset<=2*limit then consider(choice) end
        end
        if not ground and data.tackle and foe.UFEData.clips[903]
            and math.abs(self:GetPos().z-foe:GetPos().z)<12*self.UFESize then
            consider(data.tackle)
            if data.tackleAlt then consider(data.tackleAlt) end
        end
        if #pairs==0 then return false end
        q=pick(pairs)
    end
    local angle=Angle(0,delta:Angle().y-math.deg(math.atan2(q[4],q[3])),0)
    local gap=math.sqrt(q[3]^2+q[4]^2)*self.UFESize
    local tackle=q==data.tackle or q==data.tackleAlt
    local reaction=tackle and {903,q[6]} or reactionFor(q)
    local shift=gap-dist
    if tackle then
        -- The two square hulls touch further apart on a diagonal.
        local touch=(self.UFEDef.r+foe.UFEDef.r+1)/math.max(math.abs(dir.x),math.abs(dir.y))
        approach=math.max(limit,touch+4*self.UFESize-gap)
    end
    if shift< -approach or shift>2*limit
        or not data.clips[q[1]] or not foe.UFEData.clips[reaction[1]] then return false end
    -- Very close starts need room on both sides. Clamping only the
    -- attacker would leave a permanent error throughout the paired clip.
    local entry,other=dir*shift
    if shift>limit then entry,other=entry*.5,entry*-.5 end
    if not entryClear(self,foe,entry) or other and not entryClear(foe,self,other) then return false end
    local lift=tackle and foe.UFEData.proneLift
    if tackle and q[9] then
        -- Allow for the receiver's slide and the attacker's leap before
        -- either actor commits to the ground sequence.
        local path=foe.UFEData.root[903]
        local recoil=(other or vector_origin)+dir*(path[#path][1]*self.UFESize)
        if not entryClear(foe,self,recoil) then return false end
        local r=self.UFEDef.r
        local leap=util.TraceHull({start=self:GetPos()+entry,endpos=foe:GetPos()+recoil,
            mins=Vector(-r,-r,math.min(3,r*.18)),maxs=Vector(r,r,math.max(self.UFEDef.h,(q[9]+(lift or 0))*self.UFESize)),
            filter={self,foe},mask=MASK_NPCSOLID})
        if leap.Hit or leap.StartSolid then return false end
    end
    self.UFEReverse,foe.UFEReverse=false,false
    local opposite=Angle(0,angle.y+180,0)
    self:SetAngles(q[3]>0 and opposite or angle)
    foe:SetAngles(q[3]>0 and angle or opposite)
    self.loco:SetVelocity(vector_origin)
    foe.loco:SetVelocity(vector_origin)
    local rate=grabs and math.Clamp(q[2]/248,1.2,2.25) or q[2]>190 and 1.5 or 1.06
    self.UFEThrowSpecial=grabs~=nil
    self.UFEThrowSkill=grabs and self.UFEIndex or nil
    if not self:UFEPlay(q[1],"throw",rate) then return false end
    if data.throwYaw and data.throwYaw[q[1]] then self.UFEThrowAxis=self:GetAngles() end
    local burst=not tackle and not grabs and q[8]
    self.UFEThrowShots=burst and {} or nil
    self.UFEThrowImpact,self.UFEThrowStep,self.UFEThrowDamage=burst or reaction[2],1,q[5]
    if not foe:UFEPlay(reaction[1],"thrown",rate) then self:UFEIdle() return false end
    if tackle then
        self.UFEPressLift,self.UFEPressPlan=lift,q
        local lead=q[7] or 0
        foe.UFEStart=foe.UFEStart+lead/(60*rate)
        foe.UFEHold=(q[2]-lead-foe.UFEClip[1])/(60*rate)
    end
    self.UFEPair,self.UFEPairBase,self.UFEEntry=foe,self:GetPos(),entry
    foe.UFEPair,foe.UFEPairBase,foe.UFEEntry=self,foe:GetPos(),other
    self.UFEGripPos,foe.UFEGripPos=self.UFEPairBase,foe.UFEPairBase
    self.UFENextThrow=CurTime()+12
    return true
end

local function sweepPair(e,goal,partner)
    local step=flat(goal-e:GetPos())
    local swing=e.UFEDuet and IsValid(partner) and partner.UFEActiveSkill and partner.UFEActiveSkill[7].fx=="swing"
    local limit=engine.TickInterval()*(swing and 2240 or 1280)*e.UFERate*e.UFESize
    if step:LengthSqr()>limit*limit then step=step:GetNormalized()*limit end
    local tr=freeMove(e,step,partner)
    return swing and tr and not tr.StartSolid and not tr.Hit
end

local function throwGoal(e,frame,base)
    local path=e.UFEData.root[e.UFEIndex]
    if not path then return base end
    local i=math.min(#path,1+math.floor(frame/3))
    local p,q=path[i],path[i+1] or path[i]
    local t=frame/3%1
    local axis=e.UFEThrowAxis
    local forward,right=axis and axis:Forward() or e:GetForward(),axis and axis:Right() or e:GetRight()
    return base+(forward*Lerp(t,p[1],q[1])-right*Lerp(t,p[2],q[2]))*e.UFESize
end

-- A lifted or prone partner can be far above or below the standing hull.
local function throwContact(e,foe)
    local best,point=math.huge
    local hands=bodyPoints(e)
    for i,p in ipairs(bodyPoints(foe)) do
        if i>3 then break end
        local radius=foe.UFEDef.core[i][2]*foe.UFESize
        for _,q in ipairs(hands) do
            local gap=p:Distance(q)-radius
            if gap<best then
                best=gap
                point=p+(q-p):GetNormalized()*radius*.82
            end
        end
    end
    return point or center(foe)
end

function ENT:UFEPairUpdate(frame)
    if not IsValid(self.UFEPair) or self.UFEState=="special" then return end
    if self.UFEThrowAxis then
        -- Keep the authored travel axis fixed as the body turns to follow a throw.
        local t=math.Clamp(1+(frame-self.UFEClip[1]+1)/42,0,1)
        self:SetAngles(Angle(0,self.UFEThrowAxis.y+self.UFEData.throwYaw[self.UFEIndex]*t*t*(3-2*t),0))
    end
    if self.UFEPressLift then
        local q=self.UFEPressPlan
        local t=math.Clamp(math.min(frame-q[7]-20,q[2]-frame)/48,0,1)
        self:SetUFEDisplacement(Vector(0,0,t*t*(3-2*t)*self.UFEPressLift*self.UFESize))
    end
    -- Move the collision hull with the authored path. A visual-only offset
    -- would snap back on recovery or when the throw kills its target.
    local goal=self.UFEDuet and duetGoal(self,frame) or self.UFEPairBase
    if self.UFEEntry then
        local f=math.min(1,frame/10)
        goal=goal+self.UFEEntry*(f*f*(3-2*f))
    end
    local desired=throwGoal(self,frame,goal)
    local clearSwing=sweepPair(self,desired,self.UFEPair)
    self.UFEGripPos=self:GetPos()
    if flat(desired-self.UFEGripPos):LengthSqr()>(74*self.UFESize)^2 then
        -- The fast part of a swing can advance several frames between ticks.
        -- Allow one unobstructed catch-up step, without teleporting or ignoring a wall.
        if clearSwing and not self.UFEGripBehind then self.UFEGripBehind=true return end
        self:UFEEndPair(true)
        if self.UFEState=="thrown" then dropGrip(self) else self:UFEFinish() end
        return false
    end
    self.UFEGripBehind=nil
    if self.UFEState=="throw" then
        local i=self.UFEThrowStep
        local hits=self.UFEThrowImpact
        while hits[i] and frame>=hits[i] and held(self,self.UFEPair) do
            local foe=self.UFEPair
            local power=self.UFEThrowDamage
            if type(power)=="table" then power=power[i] or power[#power] end
            local point
            if self.UFEThrowShots and i<#hits then
                local from=self.UFEThrowShots[i]
                if from then
                    point=shotContact(foe,from)
                    if util.TraceLine({start=from,endpos=point,filter=scenery,mask=MASK_SOLID}).Hit then point=nil end
                end
            elseif self.UFEPressPlan then
                local contacts=self.UFEPressPlan[8]
                if contacts then
                    local p=contacts[i]
                    local at=self:LocalToWorld(Vector(p[1],p[2],p[3])*self.UFESize)
                    if self.UFEPressLift then at=at+self:GetUFEDisplacement() end
                    point=foe:UFEContact(at,nil,p[4]*self.UFESize)
                    if point and not clearContact(self,foe,point) then point=nil end
                else
                    point=foe:GetPos()+(Vector(0,0,57)+self:GetForward()*32)*self.UFESize
                    foe:SetCycle(.87)
                end
                if i==1 then foe:UFESlamStep(true) end
            else
                point=throwContact(self,foe)
            end
            if point then self:UFEHit(foe,point,power,13,58,i==#hits,true,self.UFEThrowSpecial) end
            i=i+1
        end
        self.UFEThrowStep=i
    end
end

-- Both fighters need the same recovery window or the other one chases the retreat.
function ENT:UFESeparate(foe,now)
    if not live(foe) or not foe.IsUFE or foe.UFEPair or (self.UFENextBreak or 0)>now then return end
    local untilTime=now+math.Rand(1.05,1.55)
    local range=self.UFEDef.r+foe.UFEDef.r+math.Rand(225,335)*math.max(self.UFESize,foe.UFESize)
    for _,e in ipairs({self,foe}) do
        e.UFEAwayFrom=e==self and foe or self
        e.UFEOpenUntil=untilTime
        e.UFENextBreak=untilTime+math.Rand(2.6,3.4)
        e.UFERange=range
        e.UFESide=math.random(2)==1 and 1 or -1
        e.UFEPathTime=0
    end
end

local function clearStep(e,dir)
    local p=e:GetPos()
    local r=e.UFEDef.r
    local tip=p+dir*92*e.UFESize
    local foe=e.UFETarget
    local filter=IsValid(foe) and dir:Dot(direction(e,foe))<0 and {e,foe} or e
    if util.TraceHull({start=p,endpos=tip,mins=Vector(-r,-r,e.UFEHumanStep or 10*e.UFESize),maxs=Vector(r,r,e.UFEDef.h-3*e.UFESize),filter=filter,mask=MASK_NPCSOLID}).Hit then return false end
    return not drop.edge(e,p,dir,92*e.UFESize+r)
end

function ENT:UFEFlank(foe,lane,dist,gap,blocked)
    local m=self.UFEData.motion
    if not lane or m.walk==m.idle or self.UFEObstacle and not self.UFEObstacle.crowd then return false end
    local radial=direction(foe,self)
    local aligned=radial:Dot(lane)
    if aligned>.91 and not blocked then return false end
    if not blocked then
        local now=CurTime()
        self.UFEFlankStart=self.UFEFlankStart or now
        if now-self.UFEFlankStart>1.15 then
            self.UFEFlankStart=nil
            self.UFEFlankedUntil=now+1.7
            return false
        end
    end
    local side=Vector(-radial.y,radial.x,0)
    local sign=side:Dot(lane)>=0 and 1 or -1
    if aligned<-.97 and self.UFEOrbit then sign=self.UFEOrbit end
    local inward=math.Clamp(((dist-gap)/self.UFESize-76)/169,-.8,1.45)
    for _,offset in ipairs({inward,0,-.8}) do
        local dir=(side*sign-radial*offset):GetNormalized()
        if clearStep(self,dir) then
            -- A clear flank supersedes the old route around a moving teammate.
            if self.UFEObstacle then self.UFEObstacle,self.UFEBypass,self.UFESteerTime=nil,nil,0 end
            self.UFEOrbit=sign
            local fast=offset>1 or dist>520*self.UFESize
            local id=fast and m.run or (sign==1 and m.right or m.left) or m.walk
            local state=fast and "run" or "walk"
            if self.UFEIndex~=id or self.UFEState~=state then self:UFEPlay(id,state,1.09) end
            if self.loco:IsStuck() then self.loco:ClearStuck() end
            self.loco:SetDesiredSpeed(self:UFEGroundSpeed(fast and 300 or 211))
            self.loco:Approach(self:GetPos()+dir*140*self.UFESize,1)
            return true
        end
    end
    return false
end

local function evade(self,foe,now,eta,charging)
    local m=self.UFEData.motion
    local face=direction(self,foe)
    local side=Vector(-face.y,face.x,0)
    local sign=math.random(2)==1 and 1 or -1
    for _,s in ipairs({sign,-sign}) do
        local dir=(side*s-face*(charging and .12 or 1.3)):GetNormalized()
        if clearStep(self,dir) then
            self.UFEEvadeDir=dir
            self.UFEEvadeId=charging and (s==1 and m.left or m.right) or m.back or m.walk
            self.UFEEvadeUntil=now+eta+.13
            self.UFENextGuard=now+2.1
            return true
        end
    end
end

function ENT:UFEStep(foe,now,range,dist,delta,evading)
    local m=self.UFEData.motion
    if m.walk==m.idle then self:UFEIdle() return end
    local away=delta and not delta:IsZero() and -delta:GetNormalized() or -direction(self,foe)
    local side=Vector(away.y,-away.x,0)
    local sign=self.UFESide or 1
    local back=dist<range-16*self.UFESize
    -- Dodge a charge diagonally if this rig has no sidestep. Keep the
    -- usual spacing while waiting for a prone opponent to get up.
    local diagonal=evading and not back and not m.left
    local mode=back and "back" or diagonal and "diagonal" or "side"
    if now>=(self.UFEPathTime or 0) or mode~=self.UFEStepMode then
        self.UFEPathTime=now+.17
        self.UFEStepMode=mode
        local tilt=back and .32 or 1
        local reverse=back and 1 or diagonal and (m.back and .8 or -.8) or 0
        self.UFEFootDir=nil
        -- Under fire, try the open side of a wall or crowd before giving up on a retreat.
        for i=1,back and evading and 4 or 2 do
            local s=i%2==1 and sign or -sign
            local dir=(i<=2 and away*reverse+side*s*tilt or away*.12+side*s):GetNormalized()
            if clearStep(self,dir) then
                self.UFEFootDir=dir
                self.UFESide=s
                break
            end
        end
    end
    if not self.UFEFootDir or (mode=="side" and not m.left) then self:UFEIdle() return end
    local lateral=mode=="side" or (m.left and back and evading and self.UFEFootDir:Dot(away)<.5)
    local id=lateral and (self.UFESide==1 and m.left or m.right) or m.back or m.walk
    if self.UFEState~="walk" or self.UFEIndex~=id then
        self:UFEPlay(id,"walk",lateral and .73 or 1.08)
    end
    self.loco:SetDesiredSpeed(self:UFEGroundSpeed(back and math.Clamp((range-dist)*2.4/self.UFESize,99,205) or 159))
    self.loco:Approach(self:GetPos()+self.UFEFootDir*125*self.UFESize,1)
    if self.loco:IsStuck() then self.loco:ClearStuck() end
end

-- Move the collision hull by the stride that cl_feet removes from the
-- rendered hips. Leave the small natural sway on the skeleton.
local function poseStep(e)
    local root=e:UFEBone(0)
    if not root then return end
    local p,s=e:GetPos(),e.UFESize
    local offset=flat(root-p)
    local len=offset:Length()
    offset=len>5*s and offset*(1-5*s/len) or vector_origin
    local delta=offset-(e.UFEPoseOffset or offset)
    e.UFEPoseOffset=offset
    -- Never catch up on motion lost against a wall or during a size change.
    local travel=delta:Length()
    if e.UFEId=="fe3_gata" or travel<.025 or travel>21*s or e.UFEDrag or e.UFEHullChange or not e.loco:IsOnGround() then return end
    local tip=p+delta+delta*(e.UFEDef.r*.6/travel)
    local ground=util.TraceLine({start=tip+Vector(0,0,12*s),endpos=tip-Vector(0,0,16*s),
        filter=e,mask=MASK_NPCSOLID})
    if surface(ground) and ground.HitNormal.z>=.68 then freeMove(e,delta) end
end

local function pose(e,state,id)
    local seconds=(e.UFEData.clips[id][1]-1)/e.UFEDef.fps
    local rate=math.Clamp(seconds/(state=="victory" and 3.25 or 2.08),.84,1.08)
    e:UFEPlay(id,state,rate)
end

local function needsRecoveryFlight(e)
    return not e.UFEHost and e.UFEDef.hero and not e.UFEDef.allyBeast and e:UFERedTimer()
end

local function celebrate(e,now)
    if e.UFENative then disguise(e) end
    e.UFEWon=false
    if needsRecoveryFlight(e) then e.UFELeaveAt=now+.85 end
    e.UFEPatrol=nil
    e.UFENextRest=now+math.Rand(5,8)
    pose(e,"victory",e.UFEData.motion.win)
end

-- Short, local paths only. Check the floor along each route even without a navmesh.
local function safePatrol(e,tip)
    local p=e:GetPos()
    local r=e.UFEDef.r
    local tr=util.TraceHull({start=p,endpos=tip,mins=Vector(-r,-r,6*e.UFESize),maxs=Vector(r,r,e.UFEDef.h),mask=MASK_NPCSOLID,filter=e})
    if tr.Hit then return false end
    local count=math.Clamp(math.ceil(p:Distance(tip)/55),2,24)
    for i=1,count do
        local at=LerpVector(i/count,p,tip)
        local ground=util.TraceLine({start=at+Vector(0,0,21),endpos=at-Vector(0,0,30),mask=MASK_NPCSOLID,filter=e})
        if not surface(ground) or ground.HitNormal.z<.68 then return false end
    end
    return true
end

function ENT:UFETryFlight(foe,now,dir)
    return flight.start(self,foe,now,dir or self:GetForward())
end

local function leisure(e,now)
    if e.UFENative then disguise(e) end
    e.UFECloseUntil,e.UFEMeleeHits=nil,nil
    e.UFESignUsed,e.UFEReinforcement=nil,nil
    if e.UFEWon then celebrate(e,now) return end
    if e.UFELeaveAt then
        if not needsRecoveryFlight(e) then e.UFELeaveAt,e.UFELeaveRetry=nil,nil
        elseif now>=(e.UFELeaveRetry or 0) then
            if now<e.UFELeaveAt then return end
            if not e:UFERecoveryTurn(now) then
                e.UFELeaveAt=now+.22
                if e.UFEState=="walk" or e.UFEState=="run" then e:UFEIdle() end
                return
            end
            if flight.depart(e) then
                e.UFELeaveAt,e.UFELeaveRetry=nil,nil
                return
            end
            -- A low ceiling must not hold the rest of the team here.
            e.UFELeaveRetry=now+3
        end
    end
    if e.UFEIdleActs==false and e.UFEState~="victory" then
        e.UFEHome,e.UFEPatrol,e.UFENextRest=nil,nil,nil
        e:UFEIdle()
        return
    end
    if e.UFEState=="idle" and now>=(e.UFENextVoice or 0) and #e.UFEData.idleSounds>0 then
        local choices=e.UFEData.idleSounds
        e.UFECall=(e.UFECall or math.random(#choices))%#choices+1
        local sound=choices[e.UFECall]
        ambientVoice(e,now,sound[1],e.UFEDef.hero and 43 or 52,sound[2])
    end
    if quiet[e.UFEState] then return end
    local m=e.UFEData.motion
    local p=e:GetPos()
    local s=e.UFESize
    if not e.UFEHome then
        e.UFEHome=p
        e.UFENextRest=e.UFENextRest or now+math.Rand(2.2,5.2)
        e.UFELeisure=math.random(3)
    end
    if e.UFEPatrol then
        local d=flat(e.UFEPatrol-p)
        if d:Length()<math.max(10,13*s) or now>e.UFEWalkLimit or e.loco:IsStuck()
            or (now>=e.UFEPathCheck and not safePatrol(e,e.UFEPatrol)) then
            e.UFEPatrol=nil
            e.loco:ClearStuck()
            e:UFEIdle()
            e.UFENextRest=now+math.Rand(2.1,3.8)
        else
            if now>=e.UFEPathCheck then e.UFEPathCheck=now+.21 end
            e.loco:FaceTowards(e.UFEPatrol)
            if d:GetNormalized():Dot(e:GetForward())>.82 then
                if e.UFEState~="walk" then e:UFEPlay(m.walk,"walk",.78) end
                e.loco:SetDesiredSpeed(e:UFEGroundSpeed(112))
                e.loco:Approach(e.UFEPatrol,1)
            end
        end
        return
    end
    e:UFEIdle()
    if now<e.UFENextRest or now<e.UFENextMove or not e.loco:IsOnGround() then return end
    e.UFENextRest=now+math.Rand(4.1,6.2)
    local turn=e.UFELeisure
    e.UFELeisure=turn%3+1
    if turn==1 and m.walk~=m.idle then
        if e.UFEData.flight and e.UFEData.flight~="shot" and math.random()<.22 then
            local dir=Angle(0,e:GetAngles().y+math.Rand(-115,115),0):Forward()
            if e:UFETryFlight(nil,now,dir) then return end
        end
        local radius=math.min(330*s,1700)
        for i=1,5 do
            local dir=Angle(0,e:GetAngles().y+math.Rand(-128,128),0):Forward()
            local tip=p+dir*radius*math.Rand(.49,.88)
            if flat(tip-e.UFEHome):Length()>radius then tip=p+flat(e.UFEHome-p)*.85 end
            if tip:Distance(p)>radius*.28 and safePatrol(e,tip) then
                e.UFEPatrol=tip
                e.UFEPathCheck=now+.21
                e.UFEWalkLimit=now+4.4
                return
            end
        end
        local jump=drop.escape(e,now,e:GetForward())
        if jump then drop.start(e,jump,now) return end
    end
    if turn==2 and (not forms[e.UFEId] or m.taunt~=forms[e.UFEId].id) then pose(e,"taunt",m.taunt)
    elseif m.rest~=m.idle then pose(e,"rest",m.rest) end
end

-- In these sequences the remaining frames turn back to neutral, away from
-- the next strike. Use the recorded link only after a direct hit.
local directLinks={
    fe3_gaia={[39]=40,[56]=40},fe3_gaia2={[39]=40,[56]=40},fe3_gaia_s={[39]=40,[56]=40},
    fe3_jus={[43]=45},fe3_jus_c={[43]=45},fe3_taro={[32]=33},
    fer_agul={[10]=11,[11]=12,[17]=18},fer_csev={[15]=16,[16]=17,[22]=23},
    fer_kiri={[7]=8,[12]=18,[14]=15,[17]=18},fer_ckiri={[7]=8,[12]=18,[14]=15,[17]=18},
    fer_gaia={[22]=23},fer_gaia_s={[22]=23},fer_ctaro={[11]=12},fer_taro={[13]=14}
}
-- A stun can start on the first blow of a multi-hit clip. Don't spend
-- the follow-up window before the remaining swings have been tested.
local function pendingStrike(e)
    if e.UFEState~="attack" then return false end
    if e.UFEAirborne and e.UFEAirborne.leap and not e.UFEAirborne.landed then return true end
    if #e.UFEPending>0 then return true end
    local events=e.UFEClip[3]
    for i=e.UFECursor,#events do
        local op=events[i][2]
        if op==0 or op==24 then return true end
    end
    return false
end

local function followStrike(e,frame,now,finished)
    local id,foe=e.UFEIndex,e.UFETarget
    local branches=e.UFEData.chains[id]
    if not branches or e.UFEChainHit~=foe or e.UFEBlocked or e.UFECombo>=3 then return end
    local d=e.UFEDriver
    if d then
        if d.key and now<=d.expires and (d.key==IN_ATTACK or d.key==IN_USE) then
            d.link,d.key=d.key,nil
        end
        if d.gather or not d.link and bit.band(d.buttons,IN_ATTACK)==0 then return end
    end
    local direct=directLinks[e.UFEId] and directLinks[e.UFEId][id]
    local branch=branches[1]
    if e.UFEId=="fer_ctaro" and id==33 then
        -- Same pose, different tempo and power. Reserve the less used route
        -- until its own link frame instead of always taking the earlier one.
        local a,b=e.UFEUses[34] or 0,e.UFEUses[35] or 0
        if a>b or a==b and (e.UFEUses[id] or 1)%2==0 then branch=branches[2] end
        direct=branch[2]
    end
    if not finished and (not direct or branch[2]~=direct or frame<branch[1] or frame>=branch[1]+4
        or e.UFEStop>now or e.UFEHold>0 or e.UFEFollow or pendingStrike(e)) then return end
    if not live(foe) or distance(e,foe)>=225*e.UFESize or e:GetForward():Dot(direction(e,foe))*(e.UFEReverse and -1 or 1)<=.8
        or not visible(e,foe) then return end
    if not finished then
        if e:UFEStrikeFits(foe,direct,true) then return direct end
        local move=e.UFEData.clips[direct].strike
        if not move or foe.UFEState=="fall" or not e.loco:IsOnGround() or e:UFETowersOver(foe) then return end
        local room=distance(e,foe)-strikeGap(e,foe,move)
        local advance=math.min(room,linkTravel(move.windup)*e.UFESize)
        local push=foe.UFEPush
        if push then advance=advance-math.max(0,push.delta:Dot(e:GetForward())*(1-push.done)) end
        if advance>0 and e:UFEStrikeFits(foe,direct,true,advance) then return direct end
        return
    end
    local best,score
    for _,branch in ipairs(branches) do
        local nextId=branch[2]
        if frame>=branch[1] and e.UFEData.clips[nextId] and e:UFEStrikeFits(foe,nextId,true) then
            local rank=(e.UFEUses[nextId] or 0)+math.random()
            if not score or rank<score then best,score=nextId,rank end
        end
    end
    return best
end

function ENT:UFEFinish(chain)
    local state=self.UFEState
    local d=self.UFEData
    if state=="dead" or self.UFEDead then return end
    if self.UFECopy then disguise(self,self.UFECopy) return end
    if self.UFEBlastDown and (state=="up" or state=="fall" and self.UFERise==d.motion.idle) then
        self.UFEBlastDown=nil
        self.UFEBlastGuard=CurTime()+4.5
    end
    if state=="attack" then self.UFEMissed=not self.UFEDidHit end
    if state=="special" and self.UFEActiveSkill and self.UFEActiveSkill[2]=="rush" then
        resetApproach(self)
        local miss=self.UFEActiveSkill[7].miss
        if miss and not self.UFEPair and not self.UFEReleased then
            self:UFEPlay(miss,"recover")
            return
        end
    end
    if state=="up" and self.UFEPressure and not self.UFEViewing then
        self.UFERiseGuard=CurTime()+.75
        self.UFEReplyUntil=CurTime()+1.1
        self.UFECounterUntil=self.UFEReplyUntil
    end
    if state=="hurt" and (self.UFEPressure or (self.UFEHurtCount or 0)>=2) and not self.UFEViewing then
        self.UFEHurtCount=0
        self.UFENextGuard=CurTime()
        if CurTime()<(self.UFEReplyUntil or 0) then self.UFECounterUntil=self.UFEReplyUntil
        else self:UFESeparate(self.UFETarget,CurTime()) end
    end
    if self.UFEViewing then
        if self.UFERepeat then self:UFEPlay(self.UFEIndex,"preview",self.UFEInputRate)
        else self:UFEPlay(d.motion.idle,"preview") end
        return
    end
    if self.UFEPair or self.UFEGripPos then self:UFEEndPair() end
    if state=="fall" or state=="thrown" then
        if state=="thrown" then self:UFESeparate(self.UFETarget,CurTime()) end
        if not self.UFELanded then self:UFESlamStep(true) end
        local rise=state=="fall" and self.UFERise or state=="thrown" and self.UFEClip[7] or d.motion.up
        if rise==d.motion.idle then self:UFEIdle()
        else self:UFEPlay(rise,"up",math.Clamp(d.clips[rise][1]/86,1.13,3.2)) end
        return
    end
    if self.UFEWon or (state=="special" and not self.UFEDriver and not self.UFEPropTarget and not live(self.UFETarget)) then self:UFESearch() end
    if self.UFEWon then
        self.UFEWon=false
        if not live(self.UFETarget) then celebrate(self,CurTime()) return end
    end
    if chain and self.UFEChainHit==self.UFETarget then
        local early=self.UFEFrame<self.UFEClip[1]-1
        self.UFECombo=self.UFECombo+1
        if self.UFEDriver then self.UFEDriver.heavy=self.UFEDriver.link==IN_USE end
        self:UFEPlay(chain,"attack")
        self.UFEChainStep=early
        return
    end
    if (state=="attack" and self.UFEDidHit and d.motion.walk~=d.motion.idle and not self.UFEBlocked) or state=="throw" then
        self:UFESeparate(self.UFETarget,CurTime())
    end
    if state=="walk" or state=="run" or state=="idle" then
        self:UFEPlay(self.UFEIndex,state,self.UFEInputRate)
        return
    end
    -- Beam casts already include the full follow-through. Accept movement
    -- on the next tick without waiving the separate skill cooldowns.
    local fired=state=="special" and self.UFEReleased and self.UFEBeamEnd
    self.UFENextMove=CurTime()+(fired and 0 or (state=="guard" or state=="hurt" or state=="up") and .035
        or self.UFEDriver and .085 or math.Rand(.13,.38))
    self:UFEPlay(d.motion.idle,"idle")
end

local function bodySpark(e,sp,frame,now)
    local info=sp[7]
    if e.UFEViewing or frame<sp[3] or frame>=sp[3]+info.beamFrames then return end
    local field=e.UFEField
    if field and now<field.nextCheck then return end
    if not field then field={} e.UFEField=field end
    field.nextCheck=now+.05
    local s=e.UFESize
    local p=e:GetPos()
    for _,foe in ipairs(ents.FindInSphere(center(e),e.UFEDef.h+110*s)) do
        if not field[foe] and e:UFEHostile(foe) and not foe.UFEPair then
            local delta=foe:GetPos()-p
            local r=foe.IsUFE and foe.UFEDef.r or 22
            if math.abs(delta.z)<e.UFEDef.h*.55 and delta:Length2D()<=e.UFEDef.r+r+69*s and visible(e,foe) then
                field[foe]=true
                e:UFEHit(foe,center(foe),info.hits[1][2],5,26,false,false,false)
            end
        end
    end
end

-- Anticipation, contact and follow-through stay on the original event clock.
local function weightStrike(self,now,frame,move)
    local left=(move.windup-frame)/(60*self.UFEBaseRate)
    local speed=self.UFESourceRate
    if speed>=self.UFEBaseRate*.75 then
        if left>.065 and left<.33 then
            speed=speed*(move.stuns and .76 or .89)
        elseif left>0 and left<=.065 then
            speed=speed*1.06
        elseif left<=0 and left>-.22 and self.UFEDidHit then
            speed=speed*(move.stuns and .82 or .93)
        end
    end
    if speed==self.UFERate then return end
    self.UFEStart=now-frame/(60*speed)
    self.UFERate=speed
    self.UFEBodyRate=speed*self.UFEBodyRatio
    self:SetPlaybackRate(self.UFEBodyRate)
end

function ENT:UFEAdvance(now)
    if not self.UFEClip or self.UFEDead or self.UFEViewFrozen then return end
    if self.UFEImitateEnd and now>=self.UFEImitateEnd and not self.UFEViewing and not self.UFEPair
        and not self.UFEHullChange and not self.UFEDrop and not self.UFEAirborne then
        -- Wait for a neutral frame. Keep the copied rig for any active grab, beam or fall.
        local state=self.UFEState
        if state=="idle" or state=="walk" or state=="run" or state=="guard" and self.UFEManualGuard then
            disguise(self)
            return
        end
    end
    if self.UFEIdleActs==false and self.UFEState=="idle" and not self.UFEDriver and not live(self.UFETarget) then
        self.UFEStill=true
        self:SetPlaybackRate(0)
        return
    elseif self.UFEStill then
        self.UFEStill=nil
        self.UFEStart=now-self.UFEFrame/(60*self.UFERate)
        self:SetPlaybackRate(self.UFEBodyRate)
    end
    -- Never pull a displaced receiver back into the animation, or continue
    -- a throw after a removal, retarget, interruption or size change.
    local grip=self.UFEGripTarget
    local hold=grip and self.UFEActiveSkill[7]
    if displaced(self) or self.UFEState=="thrown" and not IsValid(self.UFEPair) and self:GetCycle()<.91
        or self.UFEState=="throw" and self.UFEThrowImpact[self.UFEThrowStep] and not held(self,self.UFEPair)
        or grip and not self.UFEReleased and (grip~=self.UFETarget or not live(grip)
            or not self.UFEGripped and hold.fx~="lift" and distance(self,grip)>gripRange(hold)*self.UFESize
            or self.UFEPair and self.UFEPair~=grip or self.UFEGripped and not held(self,grip)) then
        self:UFEEndPair(true)
        if self.UFEState=="thrown" then dropGrip(self) else self:UFEFinish() end
        return
    end
    if self.UFEAirHeld then
        if not live(self.UFEPair) or self.UFEPair.UFEPair~=self then self:UFEEndPair(true) end
        return
    end
    if self.UFEDrop then
        drop.step(self,now)
        if self.UFEState~="attack" then return end
    end
    if self.UFELink and self:UFELifeTick(now) then return end
    if self.UFEStop>now then return end
    if self.UFEState=="hurt" and now<(self.UFEReplyUntil or 0) and now-self.UFEStart>=.27 then
        self:UFEFinish()
        return
    end
    if self.UFEStun and now>=self.UFEStun.ends then
        self:UFEFinish()
        self.UFENextMove=now
        return
    end
    local duo=self.UFESync
    if duo and not duo.launched then
        local lead,mate=duo.lead,duo.mate
        if not live(lead) or lead.UFESync~=duo or not teamReady(lead,mate,lead.UFEActiveSkill[7]) or mate.UFESync~=duo then
            self:UFEFinish()
            return
        end
        if self:GetPos():DistToSqr(duo[self])>(7*duo.scale)^2 or self.UFETarget~=duo.foe then
            self:UFEFinish()
            return
        end
        if self==lead and now>=self.UFEStart+self.UFEActiveSkill[3]/(60*self.UFERate) then
            if not visible(mate,self.UFETarget,duo.filter) or not visible(lead,self.UFETarget,duo.filter)
                or direction(lead,duo.foe):Dot(duo.dir)<.82 then self:UFEFinish() return end
            duo.launched=true
            self.UFEFollowFired=true
        end
    end
    if self.UFEFollow then
        local w=self.UFEFollow
        -- The release frame precedes both projectile travel and subsequent hits.
        local fire=self.UFEStart+w.frame/(60*self.UFERate)
        local deadline=self.UFEFollowDeadline or w.ends
        if live(w.foe) and now>=fire and fire<=deadline then
            if not (self.UFEPersonal and self.UFEPersonal.mana) then self.UFEGauge=math.max(0,self.UFEGauge-w.cost) end
            self.UFEFollowFired=true
            self.UFEFollow=nil
            if w.squad then self:UFESendSignal(w,now) end
        elseif now>=deadline or not live(w.foe) then
            self.UFENextSpecial=math.min(self.UFENextSpecial,now+3)
            self.UFENextRanged=math.min(self.UFENextRanged,now+1.6)
            self:UFEEffect(7,center(self),.45)
            self:UFEPlay(self.UFEData.motion.idle,"idle")
            self.UFENextMove=now+.35
            return
        end
    end
    if self.UFEClawEnd and now>=self.UFEClawEnd and self.UFEState~="attack" then
        self.UFEClawEnd=nil
        local hand=self.UFEData.groups.hand0
        self:SetBodygroup(hand,self.UFEHandPose[hand])
    end
    if self.UFEManualGuard then
        local pilot=self.UFEDriver
        if pilot and (pilot.riposte or 0)>now and pilot.key and pilot.key~=IN_ATTACK2
            and pilot.expires>=now and now>=self.UFEStop then
            pilot.riposte=nil
            pilot.counter=now+.22
            self:UFEFinish()
            self.UFENextMove=now
            return
        end
        if not self.UFEDriver or bit.band(self.UFEDriver.buttons,IN_JUMP)==0 then self:UFEFinish() return end
        self.UFEGuardEnd=now+.15
        if self:GetCycle()>=.56 then self:SetPlaybackRate(0) end
    end
    if self.UFEState=="guard" and (self.UFEGuardEnd or self.UFECover) then
        local foe=self.UFECover
        local ended=foe and (not live(foe) or foe.UFEGeneration~=self.UFEReadSerial or foe.UFETarget~=self
            or foe.UFEState~="special" or not foe.UFEActiveSkill or not foe.UFEHitFrame
            or foe.UFEReleased and now>=(foe.UFEBeamEnd or 0) or not visible(self,foe))
        if ended or now>=(self.UFEGuardEnd or now) then
            if self.UFEAbsorbed and self.UFETarget==foe and live(foe) and visible(self,foe) then
                self:SetAngles(Angle(0,direction(self,foe):Angle().y,0))
                self:UFEPlay(self.UFEReflect,"special")
                return
            end
            self:UFEFinish()
            return
        end
        if foe then
            local eta=(foe.UFEHitFrame-foe.UFEFrame)/(60*foe.UFERate)
            if self.UFEGuardShift and eta<=.48 and not foe:GetUFEAim():IsZero() then
                self.UFEGuardShift=nil
                -- Allow for acceleration from rest, the hit radius and two decision ticks.
                if eta>.38 and evade(self,foe,now,eta,true) then
                    self:UFEPlay(self.UFEEvadeId,"walk",1.1)
                    return
                end
            end
            -- Ease through the raised pose without zeroing the playback clock.
            local cycle=self:GetCycle()
            if cycle>=.52 then
                local left=math.max(.015,self.UFEGuardEnd-now)
                local rate=math.max(.01,(.62-cycle)*self:SequenceDuration()/left)
                self:SetPlaybackRate(math.min(self.UFEBodyRate,rate))
            end
        end
    end
    if self.UFEPush and not self.UFEPair then
        local push=self.UFEPush
        local t=math.Clamp((now-push.time)/push.seconds,0,1)
        local done=1-(1-t)^2.6
        local tr=freeMove(self,push.delta*(done-push.done))
        if tr and tr.Hit and not push.collided and math.abs(tr.HitNormal.z)<.6 and push.delta:Length()>24*self.UFESize then
            push.collided=true
            -- The swept hull reports its own origin. Find the actual point on the wall.
            local p=center(self)
            local edge=p-tr.HitNormal*(self.UFEDef.r*1.26+4)
            local contact=util.TraceLine({start=p,endpos=edge,mask=MASK_SOLID,filter=self})
            collision(self,contact,13,math.Clamp(push.delta:Length()/(92*self.UFESize),.6,1.45))
        end
        push.done=done
        if t>=1 then self.UFEPush=nil end
    end
    if self.UFEStop>0 then self.UFEStop=0 self:SetPlaybackRate(self.UFEBodyRate) end
    local clip=self.UFEClip
    if self.UFEResize and self:UFEResizeStep(now-self.UFEStart) then return end
    local frame=math.max(0,(now-self.UFEStart)*60*self.UFERate)
    local last=math.max(1,clip[1]-1)
    if self.UFEWindAt and frame>=self.UFEWindAt then
        local held=self.UFEDriver and bit.band(self.UFEDriver.buttons,IN_USE)~=0
        self.UFEWindPower=fight.boost((frame-self.UFEWindAt)/(60*self.UFERate))
        if held and self.UFEWindPower<1 then
            frame=self.UFEWindAt
            self:SetCycle(frame/last)
            self:SetPlaybackRate(0)
        else
            frame=self.UFEWindAt
            self.UFEStart=now-frame/(60*self.UFERate)
            self:SetPlaybackRate(self.UFEBodyRate)
            self.UFEWindAt=nil
        end
    end
    -- Repeated hit stops can leave the pose behind the paired root motion.
    if self.UFEPair and (self.UFEState=="throw" or self.UFEState=="thrown")
        and frame<last and math.abs(self:GetCycle()*last-frame)>2.5 then
        self:SetCycle(frame/last)
    end
    if self.UFEClash then
        frame=clash.step(self,now,frame,last)
        if not frame then return end
    end
    if self.UFEState=="special" and self.UFEReleased and self.UFEBeamEnd and now>=self.UFEBeamEnd
        and not self.UFEClash and not self.UFEPair and not self.UFEAirborne and not duo and #self.UFEPending==0 then
        local resume,rejoin=rayClock.recover(self.UFEId,self.UFEIndex,frame,last,self.UFERate)
        if resume then
            frame=resume
            self:SetCycle(math.min(.99999,frame/last))
            if rejoin then self.UFEStart=now-frame/(60*self.UFERate) end
        end
    end
    if self.UFEAirborne and not flight.step(self,frame,last) then return end
    if self.UFEPreviewJump then self:UFEViewJump(frame) end
    if (self.UFEState=="intro" or quiet[self.UFEState]) and self:GetUFEHoldRoot() then poseStep(self) end
    local intro=self.UFEIntro
    if intro then
        if intro.land and frame>=intro.land then
            intro.land=nil
            self:UFEGround(19,self:GetPos(),1.13)
            self:UFEQuake(self:GetPos(),1.43,true)
        end
        if now-self.UFEStart>=intro.limit then self:UFEFinish() return end
    end
    if self.UFEState=="up" and frame>=last*.44 and live(self.UFETarget) and not self.UFEPair then
        self.loco:FaceTowards(self.UFETarget:GetPos())
    end
    if duo then
        local ramp=math.Clamp(math.min(frame,duo.finish-frame)/32,0,1)
        self:SetUFEDisplacement(duo.offset*(ramp*ramp*(3-2*ramp))*(self==duo.lead and 1 or -1))
    end
    if self.UFEFormGoal and frame>=forms[self.UFEId].at then
        if self.UFEDef.g=="fer" then self.UFEPreferredForm=self.UFEFormGoal end
        switchInPlace(self,self.UFEFormGoal)
    end
    if self.UFEState=="prepare" and self.UFEChance and (not live(self.UFEChance.foe) or self.UFEChance.foe.UFEStun~=self.UFEChance) then
        self:UFEIdle()
        return
    end
    if self.UFEChance and (now>=self.UFEChance.after or frame>=last) and not pendingStrike(self) then
        local w=self.UFEChance
        self.UFEChance=nil
        local d=self.UFEDriver
        local pursue=d and now>=self.UFENextSpecial and (bit.band(d.buttons,IN_ATTACK2)~=0
            or d.key==IN_ATTACK2 and now<=d.expires)
        local offer=d and d.style==1 and d.pilot and now>=self.UFENextSpecial
        if (not d or self.UFEState=="prepare" or offer or pursue and not d.tier)
            and self:UFEChase(w,now,offer and not pursue) then return end
        if self.UFEState=="prepare" then self:UFEIdle() return end
    end
    local previous=self.UFEFrame
    if self.UFEViewing and clip.silentStride and previous<last*.25 and frame>=last*.25 then
        stepCue(self)
    end
    if self.UFEState=="walk" or self.UFEState=="run" then
        if self.UFESize>1 then self:UFEStridePace(now,frame) end
        if clip.silentStride and math.floor(previous/last*2+.65)<math.floor(frame/last*2+.65) then
            local toe=self:UFEFootfall(self.UFEState=="run" and 1 or .68)
            if self.UFESize>1 and (toe or self.UFEId=="asc_bul" or self.UFEId=="dx_bul" or self.UFEId=="dx_dt") then giantStep(self,toe,.24) end
            stepCue(self,toe)
        elseif self.UFESize>1 and clip.otherFoot and previous<=clip.otherFoot and frame>clip.otherFoot then
            giantStep(self,self:UFEFootfall(self.UFEState=="run" and 1 or .68))
        end
    end
    self.UFEFrame=self.UFEActiveSkill and frame or math.min(last,frame)
    if self.UFECallFrame and frame>=self.UFECallFrame then
        self.UFECallFrame=nil
        self:UFEActionVoice(now,self.UFEState)
    end
    while clip[3][self.UFECursor] and clip[3][self.UFECursor][1]<=frame do
        local event=clip[3][self.UFECursor]
        if quiet[self.UFEState] or self.UFEStun or self.UFEResize or self.UFEState=="intro" or self.UFEState=="prepare" then
            if event[2]==16 or event[2]==17 or event[2]==18 or event[2]==41 then self:UFECommand(event) end
        elseif event[2]==14 and not self.UFEViewing and not self.UFEPair and not self.UFEActiveSkill then
            local speed=self.UFEBaseRate*event[3]
            self.UFESourceRate=speed
            frame=event[1]+(frame-event[1])*speed/self.UFERate
            self.UFEStart=now-frame/(60*speed)
            self.UFEFrame=math.min(last,frame)
            self.UFERate=speed
            self.UFEBodyRate=speed*self.UFEBodyRatio
            self:SetPlaybackRate(self.UFEBodyRate)
        else
            self:UFECommand(event)
        end
        self.UFECursor=self.UFECursor+1
    end
    if self.UFEState=="attack" and self.UFEId=="fe3_twin" and self.UFEIndex==122 and frame>=5 then
        local tier=math.min(4,1+math.floor((frame-5)/30))
        local d,foe=self.UFEDriver,self.UFETarget
        local hold=d and bit.band(d.buttons,IN_USE)~=0
        if not d then
            hold=live(foe) and (foe.UFEState=="fall" or foe.UFEState=="stun" or tier==1 and foe.UFEState~="attack")
        end
        if not hold or frame>=last then
            self:UFEPlay(122+tier,"attack")
            return
        end
    end
    if not self.UFEDrop and self.UFEState=="attack" and clip.strike then advanceStrike(self,clip.strike,previous,frame) end
    if not self.UFEDrop and self.UFEState=="attack" and clip.strike and not self.UFEFollow and not self.UFEViewing then
        weightStrike(self,now,frame,clip.strike)
    end
    if self.UFEActiveSkill and self.UFEActiveSkill[7].opening and self.UFEDef.g=="asc" then
        flight.opening(self,self.UFETarget,previous,frame,yieldSpace)
    end
    for i=#self.UFEPending,1,-1 do
        local hit=self.UFEPending[i]
        if self:UFECheckHit(hit,frame,previous) or frame>=hit[1]+hit[3] then table.remove(self.UFEPending,i) end
    end
    local sp=self.UFEActiveSkill
    if sp and sp[7].flightWindow and self.UFEState=="special" then
        flight.castStep(self,self.UFETarget,sp[7].flightWindow,previous,frame)
    end
    if sp and sp[7].fx=="slugger" and self.UFEData.groups.crest then
        local slot=self.UFEData.groups.crest
        local window=rayClock.crest[self.UFEIndex]
        local off=(self.UFECrestCarry or frame>=window[1]) and frame<window[2] and 1 or 0
        if self:GetBodygroup(slot)~=off then self:SetBodygroup(slot,off) end
    end
    if self.UFECare then
        if not self.UFEReleased and not inReach(self,self.UFECare) then self:UFEFinish() return end
        if self.UFECare~=self and not self.UFEReleased then
            if not self:UFEAidWindow(self.UFECare,now) then self:UFEFinish() return end
            self:SetAngles(Angle(0,direction(self,self.UFECare):Angle().y-45,0))
        end
    end
    -- Drop an unfinished wind-up if a teammate already defeated the target.
    if sp and not self.UFECare and not self.UFEViewing and not self.UFEReleased and frame<sp[3] and sp[7].kind~="upgrade"
        and not self.UFEFreeAim and not live(self.UFETarget) and not IsValid(self.UFEPropTarget) then
        self:UFEFinish()
        return
    end
    if sp and sp[7].fx=="feed" and not self.UFEViewing then
        local u=math.Clamp(math.min(frame/112,(last-frame)/57),0,1)
        self:SetUFEDisplacement(self:GetUFEAnchor()*(u*u*(3-2*u)))
    end
    local rushGap
    if sp and not self.UFECare and not self.UFEReleased and not self.UFEViewing and live(self.UFETarget) then
        local foe=self.UFETarget
        -- Guts has a running start before planting both feet for the beam.
        if sp[7].fx=="asc_553" and not self.UFEPair then
            local lastPos=throwGoal(self,previous,vector_origin)
            local stride=lastPos:Distance(throwGoal(self,frame,vector_origin))
            if stride>0 then
                local dir=direction(self,foe)
                local gap=self.UFEDef.front+(foe.IsUFE and foe.UFEDef.front or 22)+105*self.UFESize
                local path=self.UFEData.root[self.UFEIndex]
                local left=math.max(stride,path[#path][1]*self.UFESize-lastPos:Length())
                local step=stride*math.min(1,(distance(self,foe)-gap)/left)
                if step>0 then yieldSpace(self,dir,step) end
            end
        end
        if sp[2]~="rush" and sp[7].kind~="upgrade" and #sp[7].hits>0 then
            local left=(sp[3]-frame)/(60*self.UFERate)
            local buildup=sp[3]/(60*self.UFERate)
            if not self.UFEFiredPulse and left<=0 then
                self.UFEFiredPulse=true
                local strong=sp[7].hits[1][3]==1
                local staged=stageCombat(self.UFEDef)
                if not sp[7].airCast and self.loco:IsOnGround() then
                    if sp[7].area=="line" or staged and strong then
                        self:UFEGround(5,self:GetPos(),staged and strong and 1.03 or .86)
                    elseif staged then
                        self:UFEFootfall(.79)
                    end
                end
                if staged then
                    self:UFEQuake(center(self),strong and 2.1 or .87,true,true)
                else
                    self:UFEQuake(center(self),strong and 2.05 or .95,true,true)
                end
            elseif not self.UFEChargedPulse and buildup>=65/60 and left>0 and left<=math.Clamp(buildup*.18,.26,.78) then
                self.UFEChargedPulse=true
                self:UFEQuake(self:GetPos(),math.min(.52,.25+buildup*.06))
            end
        end
        if sp[7].fx=="lift" or sp[7].fx=="feed" then
            if frame>=sp[3] then
                local feed=sp[7].fx=="feed"
                local missed=feed and self:GetUFEAnchor():Distance(attackAnchor(self,foe))>72*self.UFESize
                if not self.UFEPair and (missed or not feed and guarding(foe) or not visible(self,foe) or not air.start(self,foe,feed))
                    or self.UFEPair~=foe or not foe.UFEAirHeld or not air.step(foe,frame) then
                    self:UFEFinish()
                    return
                end
            end
        elseif sp[2]=="rush" then
            local move=receiveMove(self,foe)
            local left=distance(self,foe)-rushRange(self,foe)
            local when=self.UFEGrabAt or (move and move[2]) or sp[3]
            if self.UFEHitStep>1 then
                -- Follow a short recoil across the next swing. A dodge beyond
                -- that step still escapes, and the hull trace can block it.
                local follow=30*self.UFESize
                if self.UFEDef.g=="dx" and self.UFEDidHit and foe.IsUFE then
                    -- Recoil plus the two hulls separating can exceed the normal
                    -- step. Recover at most one more hull radius after contact.
                    follow=follow+math.min(foe.UFEDef.r,60*self.UFESize)
                end
                if (sp[7].rushStart or sp[7].approach) and sp[7].rushReach and left<=follow then
                    when=self.UFEHitFrame
                else left=left-16*self.UFESize end
            end
            local remaining=(when-frame)/(60*self.UFERate)
            local dive=self.UFEId=="fer_gomo" and self.UFEIndex==3
            local approach=sp[7].rushStart or sp[7].approach
            if approach then
                -- Spread the approach across the running pose. Recalculate from the
                -- live gap so sidesteps, hit-stop and obstruction cannot warp the actor.
                local from=math.max(previous,approach)
                if frame>from and from<when and left>0 and not self.UFEPair then
                    local part=math.min(frame,when)-from
                    local step=math.min(left*part/(when-from),930*self.UFESize*engine.TickInterval())
                    local dir=direction(self,foe)
                    if foe.IsUFE and sp[7].rushStart and frame>=when then
                        -- Bones still refer to the pose before SetPos on this tick.
                        -- Count only forward travel actually allowed by the hull trace.
                        rushGap=-self:UFEOverlap(foe,dir,step+rushMargin*self.UFESize)
                        step=math.min(step,rushGap)
                    elseif foe.IsUFE then step=-self:UFEOverlap(foe,dir,step) end
                    if step>0 then
                        local moved=yieldSpace(self,dir,step)
                        if rushGap then rushGap=rushGap-math.min(moved,step) end
                    end
                end
            elseif not self.UFEPair and left>self.UFESize and ((dive and frame>=125) or (not dive and remaining<math.max(.68,left/(910*self.UFESize)))) then
                local speed=930*self.UFESize
                if dive then speed=math.min(speed,left/math.max(remaining,.025)) end
                local dir=direction(self,foe)
                local step=math.min(left,engine.TickInterval()*speed)
                if foe.IsUFE then step=-self:UFEOverlap(foe,dir,step) end
                if step>0 then freeMove(self,dir*step) end
            elseif not self.UFEPair and left< -9*self.UFESize and remaining>.13
                -- A PSP rush reach limits forward travel. A close target is already in range.
                and (sp[7].fx=="blade" or sp[7].fx=="sabre" or sp[7].fx=="kick") then
                freeMove(self,direction(self,foe)*math.max(left, -engine.TickInterval()*210*self.UFESize))
            end
            if move and frame>=when and frame<=math.min(when+16,self.UFEHitFrame+2) then catchMove(self,foe,move,frame) end
            if grip and sp[7].receive and not self.UFEPair and (not move or frame>=math.min(when+10,self.UFEHitFrame)) then
                self:UFEFinish()
                return
            end
        elseif sp[7].travelFrames then
            if self:GetUFEAim():IsZero() and frame>=sp[3] then
                local tip=sp[7].fx=="ultrakey" and Vector(126,-10,111) or Vector(35,0,154)
                local origin=self:LocalToWorld(tip*self.UFESize)
                local tr=util.TraceLine({start=origin,endpos=center(foe),filter={self,foe},mask=MASK_SOLID})
                self:SetUFEAim(tr.HitPos)
            end
        elseif foe.UFEUnit and foe.UFEUnit.flying and projectile(sp) then
            -- Lead an aircraft at launch. A turn after release can still dodge the shot.
            if self:GetUFEAim():IsZero() and frame>=sp[3]-4*self.UFERate then
                local time=math.Clamp((self.UFEHitFrame-frame)/(60*self.UFERate),0,.75)
                local goal=center(foe)+(foe.UFEVelocity or vector_origin)*time
                self:SetAngles(Angle(0,(goal-self:GetPos()):Angle().y,0))
                self:SetUFEAim(goal)
            end
        elseif self:GetUFEAim():IsZero() and frame>=sp[3]-math.min(sp[3]*.57,18*self.UFERate) then
            self:SetUFEAim(center(foe))
        end
        if self.UFEVolley then
            local goals=self.UFEVolleyGoals
            while #goals<#self.UFEVolley and frame>=sp[3]+self.UFEVolley[#goals+1] do
                goals[#goals+1]=rayClock.volleyGoal(center(self),self:GetUFEAim(),center(foe),self.UFESize)
            end
        end
        if self.UFEGrabAt and frame>=self.UFEGrabAt then
            self.UFEGrabAt=nil
            if distance(self,foe)<=rushRange(self,foe)+58*self.UFESize and self:UFETryThrow(foe,sp[7].grabs) then return end
            if grip then self:UFEFinish() return end
        end
        if not duo and not self.UFEPair and (self:GetUFEAim():IsZero() or sp[2]=="rush") then
            self:SetAngles(Angle(0,direction(self,foe):Angle().y,0))
        end
    end
    if sp and frame>=sp[3] and not self.UFEReleased and not self.UFEViewing then clash.spend(self,now) end
    if sp and sp[7].area=="contact" then
        bodySpark(self,sp,frame,now)
        self.UFEReleased=frame>=sp[3]
    else
        while sp and not self.UFEClash and not self.UFEReleased and frame>=self.UFEHitFrame do self:UFERelease(sp,rushGap) end
    end
    -- Frame 115 is the splice from Seven's throw to the normal recovery.
    if self.UFERethrow and frame>=115 then
        local foe=self.UFERethrow
        self.UFERethrow=nil
        if live(foe) and self.UFETarget==foe and visible(self,foe) then
            self:SetAngles(Angle(0,direction(self,foe):Angle().y,0))
            self:UFEPlay(205,"special")
            return
        end
    end
    if self.UFEPair and self:UFEPairUpdate(frame)==false then return end
    if self.UFEState=="thrown" or self.UFEState=="fall" and not self.UFELanded then self:UFESlamStep(false) end
    local source=self.UFEHeldBy
    if IsValid(source) and source.UFEBeamEnd and now<source.UFEBeamEnd then
        -- Keep the hit reaction, never steer the attack after launch.
        return
    end
    if self.UFEDrop or self.UFEClash or self.UFEChance or self.UFEStun or self.UFEManualGuard then return end
    local finished=frame>=last+60*self.UFEHold*self.UFERate
    local chain=self.UFEState=="attack" and self.UFEDidHit and followStrike(self,frame,now,finished)
    if finished or chain then self:UFEFinish(chain) end
end

function ENT:UFEApproach(foe,now,dist,gap,close,blocked,focus,stride)
    local m=self.UFEData.motion
    if m.walk==m.idle then self:UFEIdle() return end
    local goal=focus or foe:GetPos()
    local detour=self:UFEDoorSide(goal,now,blocked or self.UFEBypass==false)
    if detour then
        if self.UFEState~="run" then self:UFEPlay(m.run,"run") end
        self.loco:SetDesiredSpeed(self:UFEGroundSpeed(210))
        self.loco:Approach(detour,1)
        return
    end
    local p=self:GetPos()
    local dir=flat(goal-p):GetNormalized()
    local dest=goal-dir*gap
    local stuck=self.loco:IsStuck()
    if stuck then self.loco:ClearStuck() end
    local turn=self.UFEObstacle
    if turn and (turn.foe~=foe or now>=turn.untilTime or p:DistToSqr(turn.pos)<=(19*self.UFESize)^2) then
        self.UFEObstacle,self.UFESteerTime=nil,0
        turn=nil
    end
    if now>=(self.UFESteerTime or 0) or stuck then
        self.UFESteerTime=now+.12
        local r=self.UFEDef.r
        local reach=blocked and self.UFEDetour and 318 or 148
        local ahead=dir*math.Clamp(dist-gap,50*self.UFESize,reach*self.UFESize)
        local scan={start=p,endpos=p+ahead,mins=Vector(-r,-r,self.UFEHumanStep or math.max(12,27*self.UFESize)),maxs=Vector(r,r,self.UFEDef.h-2*self.UFESize),filter={self,foe},mask=MASK_NPCSOLID}
        if turn and not stuck and (not turn.crowd or util.TraceHull(scan).Hit) then
            scan.endpos=turn.pos
            if not util.TraceHull(scan).Hit then
                self.loco:SetDesiredSpeed(self:UFEGroundSpeed(196))
                self.loco:Approach(turn.pos,1)
                return
            end
            scan.endpos=p+ahead
        end
        self.UFEObstacle,self.UFEBypass=nil,nil
        local tr=util.TraceHull(scan)
        -- A Strider's bone followers can report their filtered owner.
        if tr.Hit and self:UFEArmored(foe) and self:UFETraceActor(tr.Entity)==foe then tr.Hit,tr.StartSolid=false,false end
        local edge,narrow=drop.edge(self,p,dir,ahead:Length()+r)
        local class=IsValid(tr.Entity) and tr.Entity:GetClass()
        local prop=class=="prop_dynamic" or class=="prop_dynamic_override" or class=="prop_physics"
            or class=="prop_physics_multiplayer" or class=="prop_physics_override"
        if class=="prop_ragdoll" and dist>close then
            local jump=drop.escape(self,now,dir,foe)
            if jump then drop.start(self,jump,now) return end
        end
        if (edge and not narrow or tr.HitWorld or prop) and not tr.StartSolid then
            local jump=drop.cross(self,foe,now,dir,dist,gap,edge,tr.Hit and tr.Fraction*ahead:Length(),tr.HitNormal)
            if jump then drop.start(self,jump,now) return end
        end
        if self.UFEPath and not blocked and not edge and not tr.Hit then
            scan.endpos=dest
            -- Seeing a clear line across a valley does not make it walkable.
            if not util.TraceHull(scan).Hit and not drop.edge(self,p,dir,math.max(1,dist-gap)) then self.UFEPath=nil end
        end
        -- A valid nav route may lead straight through a crate or an ally.
        local nearWall=tr.Hit and (tr.StartSolid or (tr.Fraction or 1)*ahead:Length()<r+12*self.UFESize)
        if stuck or nearWall or tr.Hit and not tr.HitWorld and IsValid(tr.Entity) then
            self.UFEPath=nil
        elseif (blocked or tr.HitWorld or edge) and now>=(self.UFERepath or 0) then
            self.UFERepath=now+.8
            self.UFEPath=self:UFEPathTo(goal,gap)
        end
        if edge and self.UFEPath and self.UFEPath:IsValid() then
            local node=self.UFEPath:GetCurrentGoal()
            local delta=node and flat(node.pos-p)
            if not delta or delta:IsZero() or drop.edge(self,p,delta:GetNormalized(),math.min(ahead:Length()+r,delta:Length()+r)) then
                self.UFEPath=nil
            end
        end
        if self.UFEData.flight and not (self.UFEEscort and not self.UFETarget)
        and (tr.HitWorld or edge or self.UFEPath and self.UFEPath:IsValid())
            and flight.cross(self,foe,now,dist) then return end
        if (tr.Hit or edge or stuck) and not (self.UFEPath and self.UFEPath:IsValid()) then
            local spot,blind=drop.around(self,foe,dir,dist,gap,tr)
            self.UFEBypass=spot and (spot-p):GetNormalized() or false
            if spot then
                self.UFEObstacle={pos=spot,foe=foe,blind=blind,crowd=IsValid(tr.Entity) and tr.Entity.IsUFE,untilTime=now+.26+p:Distance(spot)/self:UFEGroundSpeed(196)}
            end
        end
    end
    local path=self.UFEPath
    if self.UFEBypass==false and not (path and path:IsValid()) then self:UFEIdle() return end
    local hurry=(stride or dist>close+(foe.UFEState=="special" and 103 or 200)*self.UFESize) and not self.UFEBypass
    local state=hurry and "run" or "walk"
    local id=m[state]
    if self.UFEBypass and m.left then id=self.UFEDetour==1 and m.left or m.right end
    if self.UFEState~=state or self.UFEIndex~=id then self:UFEPlay(id,state,1.04) end
    local speed=hurry and (stride and 132 or 300) or (self.UFEBypass or blocked) and 196 or math.Clamp((dist-gap)*1.45/self.UFESize,103,192)
    self.loco:SetDesiredSpeed(self:UFEGroundSpeed(speed))
    if path and path:IsValid() then path:Update(self)
    else self.loco:Approach(self.UFEObstacle and self.UFEObstacle.pos or dest,1) end
end

-- Some PSP fighters have only one long attack. A short approach opens up
-- the rest of the string, but should never delay a swing against a blocker.
function ENT:UFELightStep(foe,now,dist,chosen)
    if now>=(self.UFELightUntil or math.huge) then return end
    local quick=foe.UFEState=="attack"
    if not chosen.stuns and chosen[1]~=self.UFELastAttack and not quick then return end
    local s=self.UFESize
    local advance=math.min(78*s,dist-self.UFEDef.r-foe.UFEDef.r-6*s)
    if advance<10*s then return end
    advance=-self:UFEOverlap(foe,direction(self,foe),advance)
    if advance<10*s then return end
    for _,move in ipairs(self.UFEData.strikes) do
        local sooner=quick and move.windup+18<chosen.windup
        if move~=chosen and (sooner or not move.stuns and (not quick or move.windup<chosen.windup))
            and dist-advance<=move[2]*s+foe.UFEDef.r+12*s
            and (dist>move[2]*s+foe.UFEDef.r+12*s or not self:UFEStrikeFits(foe,move[1],true))
            and self:UFEStrikeFits(foe,move[1],true,advance) then
            self.UFELightUntil=self.UFELightUntil or now+.64
            self:UFEApproach(foe,now,dist,dist-advance,dist,false)
            if self.UFEState=="walk" and not self.UFEBypass then self.loco:SetDesiredSpeed(self:UFEGroundSpeed(quick and 195 or 145)) end
            return true
        end
    end
end

local function meleeOnly(data)
    return #data.finishers==0 and #data.ranged==0
end

local function manualScore(self,move,button)
    if button==IN_USE then
        return move.power>0 and (move.charge and 4 or move.stuns and 3 or 2) or 1,
            move.power*256/self.UFEDef.unit-move.windup*.12
    end
    return move.power>0 and (move.stuns and 2 or self.UFEData.chains[move[1]] and 4 or 3) or 1,
        -move.windup-(move[1]==self.UFELastAttack and 4 or 0)
end

local function freeStrike(self,button,air)
    local choice,rank,best
    for _,move in ipairs(self.UFEData.strikes) do
        local priority,score=manualScore(self,move,button)
        if not (air and (move.charge or self.UFEData.reverse and self.UFEData.reverse[move[1]]))
        and (not rank or priority>rank or priority==rank and score>best) then
            choice,rank,best=move[1],priority,score
        end
    end
    return choice
end

function ENT:UFEJumpStrike(a,d)
    local id=freeStrike(self,d.key,true)
    if not id then return end
    a.strike=id
    d.heavy=d.key==IN_USE
    if not self:UFEPlay(id,"attack") then a.strike=nil return end
    d.key=nil
    self.UFECombo=1
    self.UFEPreviousAttack,self.UFELastAttack=self.UFELastAttack,id
end

local function chooseStrike(self,foe,dist,r,counter,checkReach,button)
    local data=self.UFEData
    -- A snout or shell can extend well beyond the movement hull. It still
    -- has to intersect the actual swing in UFEStrikeFits.
    if foe.IsUFE then r=math.max(r,foe.UFEDef.front or r) end
    local quick=counter or foe.UFEState=="attack"
    local reply=counter and (self.UFEDef.g=="fe3" or self.UFEPressure or meleeOnly(data))
        or self.UFECutBy==foe and CurTime()<self.UFECutUntil
    local punish=foe.UFEState=="hurt" or foe.UFEState=="special"
    local now=CurTime()
    local canStun=foe.IsUFE and now>=(foe.UFENextStun or 0)
    local rescue=canStun and self:UFEFallenNearby(now)
    local needsHelp=canStun and self.UFEDef.g=="fe3" and self:UFESignalRoster(foe,now)
    -- Chaining two zero-power knockdowns can push the opponent out of reach.
    -- Keep the rescue opener and never trade a real contact for a whiff.
    local last=self.UFELastAttack and data.clips[self.UFELastAttack]
    local follow=last and last.strike and last.strike.power==0 and not self.UFEMissed and not rescue and not needsHelp
    local choice,best,rank
    for _,move in ipairs(data.strikes) do
        local id,reach=move[1],move[2]*self.UFESize+r
        local score=math.Rand(0,1.2)
        local advance=move.travel and foe.IsUFE and move.travel[#move.travel]*self.UFESize or 0
        local fits=reach+advance+12*self.UFESize>=dist and self:UFEStrikeFits(foe,id,true)
        if fits then
            score=score-(self.UFEUses[id] or 0)*1.25
        else
            score=score-(dist-reach)*.023/self.UFESize
        end
        if id==self.UFELastAttack then score=score-1.8
        elseif id==self.UFEPreviousAttack then score=score-.62 end
        if reply then score=score-move.windup*.14-(move.power==0 and 5 or 0)
        elseif quick then score=score+math.max(0,1-move.windup/30)*1.7 end
        if punish then score=score+math.min(move.power/30,1.4) end
        if canStun and move.heavyLinks and fits and not quick then score=score+.83 end
        if stageCombat(self.UFEDef) then
            if not punish and not rescue and move.stuns then score=score-1.65 end
            if quick then score=score-move.windup*.075 end
        end
        if move.stuns then score=score+(rescue and 3.5 or needsHelp and 1.17 or self.UFEPressure and 1.6 or 0) end
        if self:UFEDamage(foe,move.power,false)>=foe:Health() then score=score+.65 end
        if self.UFEMissed then score=score+math.Clamp((reach-dist)/(66*self.UFESize),0,1)*.83 end
        local priority=fits and (follow and move.power>0 and 2 or 1) or 0
        if button and fits then priority,score=manualScore(self,move,button) end
        if not best or priority>rank or priority==rank and score>best then choice,best,rank=id,score,priority end
    end
    if (checkReach or stageCombat(self.UFEDef)) and foe.IsUFE and rank==0 then return end
    return choice
end

-- React once per telegraph. A sidestep still has to clear the real attack volume.
local function runupFits(e,foe,skill)
    local info=skill[7]
    if e.UFEDef.g~="asc" or not (info.approach or info.rushStart) then return true end
    local contact=rushRange(e,foe,info)
    local frames=skill[3]-(info.approach or info.rushStart)
    return distance(e,foe)>=contact+math.min(90,frames)*e.UFESize
end

-- Shuffle once per cycle. A costly move stays queued while the actor
-- builds meter with normal attacks instead of repeatedly spending on SP1.
local function freeSkill(sp)
    return projectile(sp) or sp[7].kind=="pacify" or sp[2]=="rush" and not needsGrip(sp[7])
end

local function nextMove(self,key,distant)
    local pool=self.UFEData[key]
    if #pool==0 then return end
    self.UFEQueues=self.UFEQueues or {}
    local q=self.UFEQueues[key]
    if not q or #q==0 then
        q={}
        for _,id in ipairs(pool) do
            local kind=self.UFEData.skills[id][7].kind
            if kind~="team" and not (kind=="upgrade" and self.UFEUpgraded) then
                table.insert(q,math.random(#q+1),id)
            end
        end
        if not self.UFEQueues[key] and self.UFEDef.gauge then
            table.sort(q,function(a,b)return self.UFEData.skills[a][7].cost>self.UFEData.skills[b][7].cost end)
        elseif #q>1 and q[#q]==self.UFELastSpecial then
            q[1],q[#q]=q[#q],q[1]
        end
        self.UFEQueues[key]=q
    end
    if distant then
        local eligible=distant=="free" and freeSkill or projectile
        local found
        for i=#q,1,-1 do
            local sp=self.UFEData.skills[q[i]]
            local info=sp[7]
            if info.cost<=self.UFEGauge and eligible(sp) and hasCastRoom(self,info) then
                found=found or i
                if sp[2]=="ray" or sp[2]=="arc" then found=i break end
            end
        end
        -- A mixed queue can contain only grabs after its last shot was used.
        -- Reuse an affordable shot without consuming the queued melee moves.
        if not found and #q<#pool then
            for _,id in ipairs(pool) do
                local sp=self.UFEData.skills[id]
                if sp[7].cost<=self.UFEGauge and eligible(sp) and hasCastRoom(self,sp[7]) then
                    q[#q+1]=id
                    return id
                end
            end
        end
        if not found then return end
        q[found],q[#q]=q[#q],q[found]
        return q[#q]
    end
    if self.UFEPressure then
        for i=#q,1,-1 do
            local sp=self.UFEData.skills[q[i]]
            local area=sp[7].area
            if (area=="burst" or area=="blast" or area=="wave" or area=="line") and sp[7].cost<=self.UFEGauge and projectile(sp) then
                q[i],q[#q]=q[#q],q[i]
                break
            end
        end
    elseif key=="finishers" and self.UFEPreferredForm then
        for i,id in ipairs(q) do
            if self.UFEData.skills[id][7].form==self.UFEPreferredForm then
                q[i],q[#q]=q[#q],id
                break
            end
        end
    end
    local id=q[#q]
    if id and key=="ranged" then
        local info=self.UFEData.skills[id][7]
        if info.grabs and not canLift(self,self.UFETarget,info) then return end
    end
    if id and key=="finishers" then
        local foe=self.UFETarget
        for i=#q,1,-1 do
            local info=self.UFEData.skills[q[i]][7]
            local close=info.area~="contact" or distance(self,foe)<=self.UFEDef.r+(foe.IsUFE and foe.UFEDef.r or 22)+100*self.UFESize
            if close and hasCastRoom(self,info) and runupFits(self,foe,self.UFEData.skills[q[i]]) and (not needsGrip(info) or canLift(self,foe,info)) then
                q[i],q[#q]=q[#q],q[i]
                id=q[#q]
                break
            end
            if i==1 then self.UFEQueues[key]=nil return end
        end
    end
    if id and self.UFEData.skills[id][7].cost<=self.UFEGauge then return id end
end

-- Keep a guard through a continuous beam or a tight burst only. Volley
-- entries are launch offsets. UFEHitFrame already includes flight time.
local function guardUntil(foe,now,eta)
    local info=foe.UFEActiveSkill[7]
    local volley,hits=foe.UFEVolley,info.hits
    local last,fps=foe.UFEHitFrame,60*foe.UFERate
    for i=foe.UFEHitStep+1,#hits do
        local at=volley and last+volley[i]-volley[i-1] or math.max(last+1,hits[i][1])
        if at-last>fps*1.2 or unblockable(info,i) then break end
        last=at
    end
    local finish=now+eta+(last-foe.UFEHitFrame)/fps+.23
    if foe.UFEBeamEnd and not volley and not info.flashes then
        finish=math.max(finish,foe.UFEBeamEnd+.08)
    end
    return finish
end

function ENT:UFEDefend(foe,now,dist,charging)
    local cover=charging and self.UFEDef.hero
    if foe.UFETarget~=self or dist>=(cover and 1400 or 960)*math.max(self.UFESize,foe.UFESize) or (not cover and now<self.UFENextGuard) then return end
    if self.UFERead==foe and self.UFEReadSerial==foe.UFEGeneration then
        if not cover or (now<(self.UFEEvadeUntil or 0) and clearStep(self,self.UFEEvadeDir)) then return end
    end
    local eta,brace
    if charging then
        eta=(foe.UFEHitFrame-foe.UFEFrame)/(60*foe.UFERate)
    elseif foe.UFEState=="flight" and foe.UFEAirborne and foe.UFEAirborne.foe==self then
        eta=(139-foe.UFEFrame)/(60*foe.UFERate)
    elseif foe.UFEState=="attack" then
        brace=meleeOnly(self.UFEData)
        if not brace and foe.UFEFrame<4 then return end
        local reach=314*math.max(self.UFESize,foe.UFESize)
        local move=foe.UFEClip.strike
        if brace and move then reach=math.max(reach,move[2]*foe.UFESize+self.UFEDef.front) end
        if dist>=reach then return end
        for _,e in ipairs(foe.UFEClip[3]) do
            if (e[2]==0 or e[2]==24) and e[1]>=foe.UFEFrame then
                eta=(e[1]-foe.UFEFrame)/(60*foe.UFERate)
                break
            end
        end
    end
    if not eta or eta<=0 then return end
    -- Fighters with no ranged option must enter the opponent's reach. If
    -- even their quickest attack would be interrupted, read the swing early.
    local lead=charging and .48 or .28
    if brace then
        local first=.5
        for _,strike in ipairs(self.UFEData.strikes) do first=math.min(first,strike.windup/self.UFEDef.fps) end
        lead=math.max(lead,first)
    end
    if not cover and eta>lead then return end
    -- Delay committing to a swing until the first readable frame.
    if brace and foe.UFEFrame<4 then return now-foe.UFEStart<.12 end
    if charging and eta>.76 then return end
    if charging and unblockable(foe.UFEActiveSkill[7],foe.UFEHitStep) then
        if eta<.48 and eta>.16 and self.UFEData.motion.walk~=self.UFEData.motion.idle then
            self.UFERead,self.UFEReadSerial=foe,foe.UFEGeneration
            evade(self,foe,now,eta,true)
        end
        return
    end
    if cover and now-foe.UFEStart<.16 and eta>.3 then
        self:UFEIdle()
        return true
    end
    self.UFERead=foe
    self.UFEReadSerial=foe.UFEGeneration
    local m=self.UFEData.motion
    local roll=math.Rand(0,1)
    if not cover and roll<(charging and .22 or .13) and eta>.14 and m.walk~=m.idle then
        if evade(self,foe,now,eta,charging) then return end
    end
    if cover or roll<(charging and .39 or brace and .63 or .43)+(self:Health()<self:GetMaxHealth()*.3 and .1 or 0) then
        self.UFENextGuard=now+math.Rand(1.6,3)
        if cover then self:SetAngles(Angle(0,direction(self,foe):Angle().y,0)) end
        local guard=charging and nextMove(self,"defenses")
        local reflect
        if guard and self.UFEData.skills[guard][7].reflect then
            if clash.beam(foe,foe.UFEIndex) then
                reflect=guard
                cover=true
                self:SetAngles(Angle(0,direction(self,foe):Angle().y,0))
            end
            guard=nil
        end
        if guard or reflect then table.remove(self.UFEQueues.defenses) end
        local rate=guard and math.Clamp(self.UFEData.clips[guard][1]/(self.UFEDef.fps*math.max(.42,eta*1.32)),1,3.1) or 1
        local finish=cover and guardUntil(foe,now,eta) or now+eta+.23
        -- Legend alternates hands in the opening of Spark Legend. In guard
        -- state stop before its first cast cue. Do not grant a counterattack.
        if cover and m.beamGuard and clash.beam(foe,foe.UFEIndex) then
            guard=m.beamGuard[1]
            rate=math.min(3.6,m.beamGuard[2]/(self.UFEDef.fps*(finish-now)))
        end
        self:UFEPlay(guard or m.guard,"guard",rate)
        self.UFEGuardEnd=finish
        if cover then
            self.UFECover=foe
            self:SetUFEBlockSource(foe)
            self.UFEReflect=reflect
            self.UFEGuardShift=not reflect and roll<.24 and m.walk~=m.idle and eta>.48
        end
        self.UFEHold=math.max(0,self.UFEGuardEnd-now-(self.UFEClip[1]-1)/(60*self.UFERate))
    end
end

local function castRate(self,id,extra)
    local sp=self.UFEData.skills[id]
    local nf=self.UFEData.clips[id][1]
    local rateFrames=math.max(sp[7].castFrames or nf,sp[3],nf*.73)
    local limit=stageCombat(self.UFEDef) and 1.25 or 2.25
    return math.Clamp(rateFrames/(extra and 142 or self.UFEId=="fe3_cos" and 185 or 286),1,limit)
end

local function cast(self,foe,id,key,now,lane,follow,partner)
    local d=self.UFEData
    local sp=d.skills[id]
    local nf=d.clips[id][1]
    local extra=key=="ranged" or key=="quick"
    local rate=castRate(self,id,extra)
    local duration=nf/(self.UFEDef.fps*rate)
    local q=self.UFEQueues and self.UFEQueues[key]
    if not partner and q and q[#q]==id then table.remove(q) end
    if not follow and not (self.UFEPersonal and self.UFEPersonal.mana) then self.UFEGauge=math.max(0,self.UFEGauge-sp[7].cost) end
    self.UFELastSpecial=id
    if key=="finishers" then self.UFEPreferredForm=nil end
    self.UFECloseUntil=now+duration+math.Rand(3.6,5.1)
    self.UFENextTeam=math.max(self.UFENextTeam or 0,now+duration+1.5)
    self.UFEMeleeHits=0
    if extra then
        self.UFEUseQuick=key=="ranged"
        -- In FE0 a quick projectile uses the same meter as the finisher.
        local delay=self.UFEDef.g=="fe0" and not lane and math.Rand(10,13) or math.Rand(3.4,5.1)
        self.UFENextRanged=now+duration+delay
    else
        -- Don't lock a stationary opponent out of its only way to reach us.
        if foe and foe.IsUFE and not lane and not (foe.UFEDriver and foe.UFEDriver.pilot)
            and foe.UFEData.motion.walk~=foe.UFEData.motion.idle then
            foe.UFENextSpecial=math.max(foe.UFENextSpecial,now+duration+1.5)
        end
        local delay=sp[7].kind=="bind" and 2.1 or math.Rand(6.6,10.3)
        self.UFENextSpecial=now+duration+delay
    end
    -- In the stage games a beam can be both a ranged shot and a finisher.
    -- Changing queues must not let the AI immediately fire it a second time.
    if not self.UFEDriver and stageCombat(self.UFEDef) then
        local rest=now+duration+3.4
        self.UFENextSpecial=math.max(self.UFENextSpecial or 0,rest)
        self.UFENextRanged=math.max(self.UFENextRanged or 0,rest)
    end
    if foe then self:SetAngles(Angle(0,direction(self,foe):Angle().y,0)) end
    self:UFEPlay(id,"special",rate,partner)
    if follow then
        follow.frame,follow.cost=sp[7].grabFrame or sp[7].receive and needsGrip(sp[7]) and sp[7].receive[2] or sp[3],sp[7].cost
        if key=="finishers" and foe.UFEStun==follow then
            local release=now+follow.frame/(self.UFEDef.fps*rate)
            -- A manual pick starts the move, not a guaranteed hit. The victim
            -- recovers on time. Rebirth keeps its original 50% follow-up rule.
            if release>follow.ends and (self.UFEDef.g=="fer" and math.random()<.5
                or self.UFEDef.g~="fer" and follow.slots and follow.pick>0) then
                self.UFEFollowDeadline=release+.1
            end
        end
        self.UFEFollow=follow
    end
end

-- A directional command asks for a specific move. Do not substitute a
-- cheaper attack when its gauge, target or space requirement is unmet.
local function commandReady(self,foe,now,id,key)
    local sp=self.UFEData.skills[id]
    local info=sp[7]
    if now<(key=="ranged" and self.UFENextRanged or self.UFENextSpecial)
        or info.cost>self.UFEGauge or not hasCastRoom(self,info) or info.kind=="upgrade" and self.UFEUpgraded then return end
    if foe and self.UFETarget==foe then
        if info.area=="contact" and distance(self,foe)>self.UFEDef.r+(foe.IsUFE and foe.UFEDef.r or 22)+100*self.UFESize
            or not runupFits(self,foe,sp) or needsGrip(info) and not canLift(self,foe,info) then return end
    elseif not freeSkill(sp) and info.kind~="upgrade" then return end
    return true
end
local function directional(self,foe,now)
    local d=self.UFEDriver
    local id,key=fight.slot(self.UFEData,d.tier,d.style,self.UFEDef.gauge)
    if not id or not commandReady(self,foe,now,id,key) then return end
    cast(self,foe,id,key,now)
    return true
end

local function shootAt(self,foe,now,lane)
    local d=self.UFEData
    if self.UFEDriver and self.UFEDriver.tier then return directional(self,foe,now) end
    for _,key in ipairs({"ranged","quick","finishers"}) do
        local special=key=="finishers"
        if d[key] and now>=(special and self.UFENextSpecial or self.UFENextRanged) then
            local id=nextMove(self,key,foe and true or "free")
            if id then
                if self.UFEId=="fe0_ace" and key=="quick" and self:GetNWFloat("UFEFlashEnd",0)<=now then
                    if now>=self.UFENextEquip then
                        self.UFENextEquip=now+18
                        self:UFEPlay(70,"equip")
                        return true
                    end
                else
                    cast(self,foe,id,key,now,lane)
                    return true
                end
            end
        end
    end
end

local function teamFree(e,foe,now)
    return live(e) and e.UFEDef.hero and e.UFETarget==foe and e.UFEStop<=now
        and (e.UFEState=="idle" or e.UFEState=="walk" or e.UFEState=="run")
end

-- Check the full approach, including floor support and the short jump into the kneel.
local function teamPath(e,goal,actors,jump,p)
    local s,r=e.UFESize,e.UFEDef.r
    if util.TraceHull({start=p,endpos=goal,mins=Vector(-r,-r,3*s),maxs=Vector(r,r,e.UFEDef.h+jump*s),
        filter=actors,mask=MASK_NPCSOLID}).Hit then return false end
    local count=math.max(1,math.ceil(p:Distance(goal)/(42*s)))
    for i=1,count do
        local at=LerpVector(i/count,p,goal)
        local tr=util.TraceLine({start=at+Vector(0,0,6*s),endpos=at-Vector(0,0,6*s),filter=actors,mask=MASK_NPCSOLID})
        if tr.StartSolid or not tr.Hit or tr.HitNormal.z<.9 then return false end
    end
    return true
end

local function teamStep(plan,now)
    if plan.tick==now then return end
    plan.tick=now
    local a,b,foe=plan.lead,plan.mate,plan.foe
    local valid=now<plan.untilTime and live(foe) and not foe.UFEStun and not foe.UFEPair
        and teamFree(a,foe,now) and teamFree(b,foe,now) and a.UFETeamWalk==plan and b.UFETeamWalk==plan
        and a.UFESize==plan.scale and b.UFESize==plan.scale
    if valid then
        -- Both partners move in from the sides. Aim from the planned formation.
        local aim=flat(foe:GetPos()-plan.center)
        valid=aim:Dot(plan.dir)>math.max(.91*aim:Length(),plan.near)
    end
    local ready=valid
    if valid then
        local corner=plan.via[1]
        local goals=corner or plan
        for _,e in ipairs({a,b}) do
            local goal=goals[e]
            local d=goal:Distance(e:GetPos())
            if d>(corner and 7 or 2.5)*plan.scale then
                local fast=d>94*plan.scale
                local state=fast and "run" or "walk"
                if e.UFEState~=state then e:UFEPlay(e.UFEData.motion[state],state) end
                e.loco:FaceTowards(goal)
                local speed=e:UFEGroundSpeed(fast and 254 or 110)
                -- When both retreat into position, let the rear partner clear the lane first.
                local other=e==a and b or a
                local gap=goals[other]-goal
                if (goal-e:GetPos()):Dot(gap)>0 and (other:GetPos()-e:GetPos()):Dot(gap)<gap:LengthSqr() then
                    speed=speed*.64
                end
                e.loco:SetDesiredSpeed(math.min(d*8,speed))
                e.loco:Approach(goal,1)
                ready=false
            else
                e:UFEIdle()
                e.loco:SetVelocity(vector_origin)
                if not corner then
                    e.loco:FaceTowards(e:GetPos()+plan.dir*180)
                    if e:GetForward():Dot(plan.dir)<.995 then ready=false end
                end
            end
        end
        if not ready then return end
        if corner then table.remove(plan.via,1) return end
    end
    for _,e in ipairs({a,b}) do
        if IsValid(e) and e.UFETeamWalk==plan then
            e.UFETeamWalk=nil
            e.UFENextTeam=now+1.5
        end
    end
    if not ready or not visible(a,foe,plan.filter) or not visible(b,foe,plan.filter) then return end
    local id=a.UFEData.team
    local info=a.UFEData.skills[id][7]
    local angle=plan.dir:Angle()
    b:SetAngles(angle)
    if not b:UFEPlay(info.assist,"assist",castRate(a,id,false)) then return end
    cast(a,foe,id,"team",now,plan.lane,nil,b)
    a:SetAngles(angle)
    local finish=math.max(a.UFEClip[1]-1,b.UFEClip[1]-1,a.UFEActiveSkill[3]+info.beamFrames)
    plan.finish=finish
    plan.offset=(b:GetPos()-a:GetPos()-plan.gap)*.5
    for _,e in ipairs({a,b}) do
        e.UFEHold=(finish-e.UFEClip[1]+1)/(60*e.UFERate)
        e.UFESync=plan
        e.UFENextTeam=now+24
    end
    b.UFENextSpecial,b.UFECloseUntil,b.UFEMeleeHits=a.UFENextSpecial,a.UFECloseUntil,0
end

local function teamCast(e,foe,now,lane,partner,check)
    local mate=partner or e.UFEMate
    if not teamFree(mate,foe,now) or not teamFree(e,foe,now) or foe.UFEStun or mate.UFETeamWalk
        or not check and mate.UFEDriver and mate.UFEDriver.pilot and (not partner
            or bit.band(mate.UFEDriver.buttons,IN_USE+IN_ATTACK2)~=IN_USE+IN_ATTACK2)
        or now<(e.UFENextTeam or 0) or now<(mate.UFENextTeam or 0) or mate.UFESize~=e.UFESize then return end
    local info=e.UFEData.skills[e.UFEData.team][7]
    if mate.UFEId~=info.mate then return end
    local s=e.UFESize
    local actors={e,mate,foe}
    if distance(e,mate)>480*s or not visible(mate,foe,actors) then return end
    for _,caster in ipairs({e,mate}) do
        local range=distance(caster,foe)
        if range>1180*math.max(s,foe.UFESize or 1) then return end
        -- If both partners have room to set up, use it before they surround the foe.
        if range<385*s and not caster.UFELastSpecial and (now<caster.UFENextSpecial or
            (now<(caster.UFECloseUntil or math.huge) and (caster.UFEMeleeHits or 0)<2)) then return end
    end
    local mid=(e:GetPos()+mate:GetPos())*.5
    local aim=flat(foe:GetPos()-mid)
    local dist=aim:Length()
    if dist<42*s then return end
    local dir=aim:GetNormalized()
    local near=133*s+(foe.IsUFE and foe.UFEDef.r or 21)
    if dist<near+28*s then mid=mid-dir*(near+28*s-dist) end
    local right=dir:Angle():Right()
    local pairDX=info.mate=="dx_astra" or info.mate=="dx_leo"
    local brothers=pairDX or info.mate=="fe3_astra" or info.mate=="fe3_leo"
    -- Match the hand positions in the two clips. Diagonal AABBs need a little
    -- more space than the visible stances, especially at city scale.
    local gap=(pairDX and dir*(info.mate=="dx_astra" and 90 or -90) or brothers and dir*76+right*6 or right*(info.mate=="fe3_jus_c" and 155 or -155))*s
    local factor=math.max(1,(e.UFEDef.r+mate.UFEDef.r+7*s)/math.max(math.abs(gap.x),math.abs(gap.y)))
    local half=gap*(factor*.5)
    local front,back=mid+half,mid-half
    local first=flat(mate:GetPos()-e:GetPos())
    local bodies={e,mate}
    local lastA,lastB=e:GetPos(),mate:GetPos()
    local via={}
    local function clear(offset,jump)
        local left,right=mid-offset,mid+offset
        if not teamPath(e,left,bodies,0,lastA) or not teamPath(mate,right,bodies,jump,lastB) then return false end
        lastA,lastB=left,right
        return true
    end
    -- Walk around the other hull, keeping at least one world axis clear
    -- on every leg. A reversed starting order needs two corners.
    local limit=e.UFEDef.r+mate.UFEDef.r
    if not (math.min(math.abs(first.x),math.abs(half.x)*2)>=limit and first.x*half.x>0
        or math.min(math.abs(first.y),math.abs(half.y)*2)>=limit and first.y*half.y>0) then
        local x=math.abs(half.x)>=math.abs(half.y)
        local axis=x and Vector(1,0,0) or Vector(0,1,0)
        local side=x and Vector(0,1,0) or Vector(1,0,0)
        local span=(limit+32*s)*.5
        if axis:Dot(half)<0 then axis=-axis end
        if side:Dot(first)<0 then side=-side end
        for _,sign in ipairs({1,-1}) do
            local turn=side*span*sign
            local reverse=side:Dot(first)*sign<limit
            if not reverse or axis:Dot(first)<=-limit and clear(turn-axis*span,0) then
                if reverse then via[1]={[e]=lastA,[mate]=lastB} end
                if clear(turn+axis*span,0) then
                    via[#via+1]={[e]=lastA,[mate]=lastB}
                    break
                end
            end
            via={}
            lastA,lastB=e:GetPos(),mate:GetPos()
        end
        if not via[1] then return end
    end
    if not clear(half,brothers and 42 or 0) then
        if not check then e.UFENextTeam=now+.45 end
        return
    end
    if check then return true end
    local plan={lead=e,mate=mate,foe=foe,filter=actors,lane=lane,dir=dir,scale=s,gap=gap,center=mid,near=near,
        [e]=back,[mate]=front,via=via,untilTime=now+2.85+#via*1.4}
    e.UFETeamWalk,mate.UFETeamWalk=plan,plan
    teamStep(plan,now)
    return true
end

local function covering(w)
    local link=w and w.rescue
    return link and IsValid(link.giver) and link.giver.UFELink==link
end

function ENT:UFEChase(w,now,offerOnly)
    local foe=w.foe
    if not live(foe) or foe.UFEStun~=w or now>=w.ends or not visible(self,foe) then return end
    local data=self.UFEData
    self.UFETarget=foe
    if covering(w) then self:UFEIdle() return true end
    if not self.UFEDriver and w.chain and self:UFEStrikeFits(foe,w.chain,true) then
        local move=data.clips[w.chain].strike
        if now+move.windup/self.UFEDef.fps<w.ends then
            self.UFECombo=self.UFECombo+1
            self:UFEPlay(w.chain,"attack")
            self.UFECharged=true
            w.frame,w.cost=move.windup,0
            self.UFEFollow=w
            return true
        end
    end
    local prep
    if self.UFEState~="prepare" then
        if not self.UFEDriver and self:UFEAssistLife(now,w) then return true end
        if self.UFEDef.g=="fe3" then
            if not self.UFEDriver and self:UFETrySignal(w,now) then return true end
            -- The standard FE3 movement bank ends with a two-second charge.
            -- Five monsters omit one of the preceding movement clips.
            if data.motion.walk~=data.motion.run then
                for j=data.motion.walk+14,data.motion.walk+13,-1 do
                    if data.clips[j] and data.clips[j][1]==120 then prep=j break end
                end
            end
        end
    end
    local driver=self.UFEDriver
    local picker=driver and driver.pilot and (driver.style==1 or w.slots)
    if driver and driver.style and driver.style~=1 then prep=nil end
    if picker and self.UFEState~="prepare" and not prep then
        local guard=data.motion.guard
        if guard and data.clips[guard] and data.clips[guard][1]>2 then prep=guard end
    end
    for _,key in ipairs({"finishers","ranged"}) do
        local gate
        if key=="ranged" and (driver or stageCombat(self.UFEDef)) then gate=self.UFENextRanged
        elseif not driver and stageCombat(self.UFEDef) then gate=self.UFENextSpecial end
        if #data[key]>0 and now>=(gate or 0) then
            nextMove(self,key)
            local q=self.UFEQueues[key] or {}
            local charge=prep and key=="finishers"
            local function allowed(id)
                local info=data.skills[id][7]
                local frame=info.receive and needsGrip(info) and info.receive[2] or data.skills[id][3]
                local spare=w.ends-now-frame/(self.UFEDef.fps*castRate(self,id,key=="ranged"))
                local manual=picker and key=="finishers"
                local fits=manual or self.UFEDef.g=="fer" or self.UFEDef.g=="fe0" or spare>=(charge and 1.2 or 0)
                if fits and hasCastRoom(self,info) and runupFits(self,foe,data.skills[id]) and info.cost<=self.UFEGauge and info.area~="contact"
                    and (info.kind~="upgrade" or manual and not self.UFEUpgraded and (info.fx~="mimic" or foe.UFEDef.hero))
                    and (not needsGrip(info) or canLift(self,foe,info))
                    and info.kind~="team"
                    and not (info.kind=="pacify" and self.UFEDef.g=="fe3" and machines[foe.UFEDef.n])
                    and not (self.UFEId=="fe3_zol" and id<335) then return spare end
            end
            if picker and key=="finishers" and (charge or w.slots) then
                if charge then
                    local slots,names,seconds={},{},math.min(1.6,w.ends-now-.18)
                    for _,id in ipairs(data.finishers) do
                        if allowed(id) then
                            slots[#slots+1]=id
                            names[#names+1]=data.skills[id][7].title
                        end
                    end
                    if #slots>0 and seconds>=.6 then
                        self:SetAngles(Angle(0,direction(self,foe):Angle().y,0))
                        if self:UFEPlay(prep,"prepare",(data.clips[prep][1]-1)/(seconds*self.UFEDef.fps)) then
                            w.after,w.slots,w.pick=now+seconds,slots,0
                            w.names,w.page=names,0
                            self.UFEChance=w
                            driver.picking=true
                            driver.key,driver.tier=nil,nil
                            driver.pilot:SetNWInt("ufe_pick",0)
                            driver.pilot:SetNWFloat("ufe_window",seconds)
                            driver.pilot:SetNWFloat("ufe_deadline",w.after)
                            local page,mark=fight.page(names,0)
                            driver.pilot:SetNWString("ufe_page",mark)
                            driver.pilot:SetNWString("ufe_finish",page)
                            return true
                        end
                    end
                else
                    local id=w.slots[w.pick]
                    if id and allowed(id) then
                        cast(self,foe,id,key,now,foe.UFELanes and foe.UFELanes[self],w)
                        return true
                    end
                    return
                end
            end
            if offerOnly then return end
            for j=#q,1,-1 do
                local id=q[j]
                local spare=allowed(id)
                if spare then
                    q[j],q[#q]=q[#q],q[j]
                    if charge and not picker then
                        local seconds=math.min((data.clips[prep][1]-1)/self.UFEDef.fps,spare-.06)
                        self:SetAngles(Angle(0,direction(self,foe):Angle().y,0))
                        if self:UFEPlay(prep,"prepare",(data.clips[prep][1]-1)/(seconds*self.UFEDef.fps)) then
                            w.after=now+seconds
                            self.UFEChance=w
                            return true
                        end
                    end
                    cast(self,foe,id,key,now,foe.UFELanes and foe.UFELanes[self],w)
                    return true
                end
            end
        end
    end
    if self.UFEDriver then return end
    -- A physical follow-up is possible without meter or a projectile.
    local dist=distance(self,foe)
    local best
    for _,move in ipairs(data.strikes) do
        if move[1]~=self.UFEIndex and move[2]*self.UFESize+foe.UFEDef.r>=dist
            and self:UFEStrikeFits(foe,move[1])
            and (not best or move.power>best.power) then best=move end
    end
    if best then
        self:SetAngles(Angle(0,direction(self,foe):Angle().y,0))
        self:UFEPlay(best[1],"attack",1.1)
        w.frame,w.cost=best.windup,0
        self.UFEFollow=w
        return true
    end
end

-- Aim shots at the fuselage. For melee, face a reachable part and
-- approach its horizontal position even if the NPC's origin is in the sky.
local function armorFight(self,foe,now)
    local p,s=self:GetPos(),self.UFESize
    local focus,piece=self:UFEArmorContact(foe,p+Vector(0,0,self.UFEDef.h*.5))
    local delta=flat(focus-p)
    local dist=delta:Length()
    local aim=visible(self,foe)
    -- An animated foot can dip below the floor while the shin is still exposed.
    local near=dist<math.max(265,self.UFEData.weaponRange or 0)*s and (aim or visible(self,foe,nil,focus))
    local id,yaw,stand,at,projected
    if near then
        id,yaw,stand,at,projected=self:UFELowStrike(foe,dist,focus,piece)
        if id and at and not visible(self,foe,nil,at) then id,stand,at,projected=nil,nil,nil,nil end
        -- A shin can be in reach even when the nearest point is on the body.
        if (not id or stand) and foe:GetClass()=="npc_strider" then
            local gap=stand and math.abs(stand-(at-p):Length2D())
            for _,part in ipairs(foe.UFEParts) do
                if part~=piece then
                    local aim=part[1]
                    local j,angle,step,point,ground=self:UFELowStrike(foe,(aim-p):Length2D(),aim,part)
                    local travel=step and math.abs(step-(point-p):Length2D())
                    if j and (not travel or not gap or travel<gap) and visible(self,foe,nil,point) then
                        id,yaw,stand,at,projected,gap=j,angle,step,point,ground,travel
                        if not stand then break end
                    end
                end
            end
        end
        if at then delta=flat(at-p) dist=delta:Length() end
    end
    if not (near or aim) then return end
    local foot=near and not id and self:UFEStriderFoot(foe)
    if self.UFEDriver then
        -- A held punch may close a small gap, but must not fire a skill or take over steering.
        if not (id or foot) then return end
        if stand or foot then
            local gap=math.min(dist,((foot or focus)-p):Length2D())
            if gap>220*s or bit.band(self.UFEDriver.buttons,IN_FORWARD+IN_BACK+IN_MOVELEFT+IN_MOVERIGHT)~=0 then return end
        end
    elseif aim and distance(self,foe)<1250*math.max(s,1) and (not id or stand or self.UFEMissed or self.UFEPersonal and self.UFEPersonal.style==2)
        and shootAt(self,foe,now) then return true end
    if id and not stand then
        self.UFECombo,self.UFECounterUntil=1,0
        self.UFEPreviousAttack,self.UFELastAttack=self.UFELastAttack,id
        self:SetAngles(Angle(0,delta:Angle().y-yaw,0))
        self:UFEPlay(id,"attack")
        -- Ground strikes emerge under the selected limb.
        if projected then self:SetUFEAnchor(delta) end
    elseif foot then
        self:UFEStrideAt(foe,now,(foot-p):Length2D(),foot)
    elseif stand and stand>dist then
        self:UFEStep(foe,now,stand+16*s,dist,delta)
    elseif dist>math.max(stand or 0,60*s) then
        self:UFEApproach(foe,now,dist,stand or 60*s,145*s,false,p+delta)
    else
        self:UFEStep(foe,now,130*s,dist,delta)
    end
    return true
end

local strideWidth={nx_gal=1.1,ps04_pestar=1.1,dx_nurse=0,dx_gata=.77,dx_zet=.62,dx_enp=0}
function ENT:UFEStrideAt(foe,now,dist,foot)
    local s=self.UFESize
    local forward=self:GetForward()
    local target=foot or foe:GetPos()
    local ahead=forward:Dot(target-self:GetPos())
    if ahead<=0 then
        -- A runner can pass between the feet. Turn before taking another step.
        self.UFEStrideUntil=nil
    elseif dist<130*s then
        if now>=(self.UFEStrideUntil or 0) then
            self.UFEStrideGoal=foe:GetPos()
            self.UFEStrideRetry=now+1.45
        end
        self.UFEStrideUntil=now+.15
    end
    -- A collision box can stop the last step before the foot gets there.
    if (ahead<=6*s or dist<130*s and now>=(self.UFEStrideRetry or math.huge)) and now>=(self.UFEBackStepUntil or 0) then
        self.UFEBackStepUntil=now+.42
        self.UFEStrideRetry=now+1.92
        self.UFEStrideSide=-(self.UFEStrideSide or 1)
    end
    if now<(self.UFEBackStepUntil or 0) then
        self:UFEStep(foe,now,108*s,dist,ahead>0 and forward)
    else
        -- Aim one foot at the opponent. If it missed, try the other side.
        -- Match the lateral plant of wide stances and sliding bodies.
        local width=foot and self.UFEId=="asc_pba" and .14 or strideWidth[self.UFEId]
        local offset=self.UFEDef.r*(width or .48)
        local goal=target-self:GetRight()*(offset*(self.UFEStrideSide or 1))
        -- DX Zetton plants farther forward when walking.
        local run=self.UFEId~="dx_zet" or dist>110*s
        self:UFEApproach(foe,now,dist,width and 0 or 24*s,32*s,false,goal,run)
    end
end

function ENT:UFEChoose(foe,now)
    if covering(foe.UFEStun) then
        if self.UFEState~="idle" then self:UFEIdle() end
        return
    end
    if self:UFEArmored(foe) and armorFight(self,foe,now) then return end
    local descent=drop.plan(self,foe,now)
    if descent then drop.start(self,descent,now) return end
    local d=self.UFEData
    local dist=distance(self,foe)
    local air=foe.UFEUnit and foe.UFEUnit.flying
    local r=foe.IsUFE and foe.UFEDef.r or air and foe.UFER or 23
    local base=self.UFEDef.r+r
    local s=self.UFESize
    local reachScale=math.max(s,foe.UFESize or 1)
    local gap,close=base+26*s,base+70*s
    local preference=self.UFEPersonal and self.UFEPersonal.style or 0
    local luna=self.UFEId=="fe3_cos"
    if luna then gap,close=base+32*s,base+101*s end
    local name=self.UFEDef.n
    if name=="sb" then close=math.max(close,330*s+r)
    elseif name=="gata" or name=="ncd2" then close=math.max(close,305*s)
    elseif name=="twin" or name=="rtai2" or name=="rtai1" then close=base+129*s
    elseif name=="gomo" or name=="rgomo" or name=="rele" or name=="gudon" then close=base+94*s end
    if foe.IsUFE then
        local fronts=self.UFEDef.front+foe.UFEDef.front
        gap=math.max(gap,fronts+4*s)
        close=math.max(close,gap+24*s)
    end
    local duel=foe.IsUFE
    local lane=duel and foe.UFELanes and foe.UFELanes[self]
    local sight,screen=visible(self,foe)
    if not sight and lane and d.motion.walk==d.motion.idle and IsValid(screen) and foe.UFELanes[screen]
        and screen.UFETarget==foe and screen.UFEDef.hero==self.UFEDef.hero then
        screen.UFEYieldFoe,screen.UFEYieldUntil=foe,now+.12
    end
    local around=self:UFEAroundBody(foe,now,gap,close,lane)
    if around and not incoming(self,foe) then return end
    if around==false and dist>close and not incoming(self,foe) then
        local jump=drop.escape(self,now,flat(foe:GetPos()-self:GetPos()):GetNormalized(),foe,true)
        if jump then drop.start(self,jump,now) return end
        if sight then
            if not shootAt(self,foe,now,lane) then self:UFEIdle() end
            return
        end
    end
    if sight and now<(self.UFEFlankedUntil or 0) then lane=nil end
    if not sight then
        -- A partner already in front can screen the lead of a tandem beam.
        -- Ignore only that partner while checking the shared approach.
        local mate=self.UFEMate
        if d.team and preference~=1 and live(mate) and now>=(self.UFECounterUntil or 0)
            and foe.UFEState~="fall" and foe.UFEState~="up" and foe.UFEState~="special"
            and visible(self,foe,{self,mate,foe}) and teamCast(self,foe,now,lane) then return end
        if self.UFEHelping or self.UFEDef.h<=112 or not self:UFEFlank(foe,lane,dist,gap,true) then
            self:UFEApproach(foe,now,dist,gap,close,true)
        end
        return
    end
    local charging=duel and foe.UFETarget==self and foe.UFEState=="special" and not foe.UFEReleased and foe.UFEActiveSkill and foe.UFEActiveSkill[7].kind~="upgrade" and foe.UFEHitFrame
    local counter=now<(self.UFECounterUntil or 0)
    if duel and (not counter or incoming(self,foe)) and (not luna or charging or dist>close) then
        if self:UFEDefend(foe,now,dist,charging) or self.UFEState=="guard" then return end
        if now<(self.UFEEvadeUntil or 0) and clearStep(self,self.UFEEvadeDir) then
            if self.UFEIndex~=self.UFEEvadeId then self:UFEPlay(self.UFEEvadeId,"walk",1.1) end
            self.loco:SetDesiredSpeed(298*s)
            self.loco:Approach(self:GetPos()+self.UFEEvadeDir*157*s,1)
            return
        end
    end
    if air and foe:GetPos().z>self:GetPos().z+self.UFEDef.h then
        -- A charge along the ground cannot reach a craft above the actor's head.
        if dist<math.max(5100,1400*reachScale) and shootAt(self,foe,now) then return end
        local range=(foe:GetPos()-self:GetPos()):Length2D()
        if range>close then self:UFEApproach(foe,now,range,gap,close,false)
        else
            self:SetAngles(Angle(0,direction(self,foe):Angle().y,0))
            if self.UFEState~="idle" then self:UFEIdle() end
        end
        return
    end
    -- For a low pass, pick the limb and stance from height and horizontal range separately.
    if air then dist=(foe:GetPos()-self:GetPos()):Length2D() end
    local small=air or self:UFETowersOver(foe)
    if self.UFEId=="nx_one" and preference~=2 and not charging and not counter and not self.UFEDoorShot
        and foe.UFEState~="fall" and foe.UFEState~="up" and flight.inRange(self,dist-base)
        and now>=(self.UFEFlightCheck or 0) and now>=(self.UFENextFlight or 0) then
        self.UFEFlightCheck=now+math.Rand(1.9,3.2)
        if math.random()<.83 and self:UFETryFlight(foe,now) then return end
    end
    if (small or self.UFEDoorShot and self.UFEDoorShot.foe==foe) and dist<1250*s then
        if shootAt(self,foe,now,lane) then return end
        if self.UFEDoorShot then self:UFEIdle() return end
    end
    if duel and not charging and not counter and forms[self.UFEId] and now>=(self.UFENextForm or 0)
        and foe.UFEState~="attack" and foe.UFEState~="stun" and dist<1050*reachScale then
        local goal=forms.choose(self,foe,dist,now)
        if goal then
            local id=forms[self.UFEId].id
            local rate=math.Clamp((d.clips[id][1]-1)/(self.UFEDef.fps*1.82),1,3)
            if self:UFEPlay(id,"change",rate) then
                self.UFEFormGoal=goal
                self.UFENextForm=now+4
                return
            end
        end
    end
    if not charging and (dist>close+36*s or foe.UFEState=="fall") and tryAid(self,now) then return end
    if d.team and preference~=1 and not counter and not charging and foe.UFEState~="fall" and foe.UFEState~="up"
        and teamCast(self,foe,now,lane) then return end
    local punishCast=duel and foe.UFEState=="special" and foe.UFETarget~=self
    local yieldLane=self.UFEYieldFoe==foe and now<(self.UFEYieldUntil or 0)
    if (dist>close or yieldLane) and not punishCast and not counter and not charging and self:UFEFlank(foe,lane,dist,gap,false) then return end
    local stationary=d.motion.walk==d.motion.idle
    local eta=charging and (foe.UFEHitFrame-foe.UFEFrame)/(60*foe.UFERate)
    local press=stationary and eta and eta>1.3 and dist<=close and #d.strikes>0
    if charging and not stationary and #d.strikes>0 then
        local arrival=math.max(0,dist-close)/(270*s)+.65
        if self.UFEChargeFoe~=foe or self.UFEChargeSerial~=foe.UFEGeneration then
            self.UFEChargeFoe,self.UFEChargeSerial=foe,foe.UFEGeneration
            self.UFERushIn=eta>arrival+.52 and math.random()<.46
            self.UFEChargeShot=nil
        end
        press=self.UFERushIn and eta>1.06
        if not press and eta>2.1 and not self.UFEChargeShot and dist>close+72*s and dist<850*reachScale
            and now>=self.UFENextRanged and ((self.UFEMeleeHits or 0)>0 or now-foe.UFEStart>2) then
            local shot=nextMove(self,"ranged")
            if shot and d.skills[shot][2]~="rush" and d.clips[shot][1]/self.UFEDef.fps+.88<eta then
                self.UFEChargeShot=true
                cast(self,foe,shot,"ranged",now,lane)
                return
            end
        end
        -- Reconsider a defensive sidestep during a long wind-up. Leave room
        -- for a strike and a guard even if the ranged reply is on cooldown.
        if not press and now-foe.UFEStart>2.1 and eta>arrival+1.3 then
            self.UFERushIn,press=true,true
        end
    end
    local open=duel and not counter and not punishCast and self.UFEAwayFrom==foe and now<(self.UFEOpenUntil or 0)
    local down=duel and (foe.UFEState=="fall" or foe.UFEState=="up")
    if lane and (foe.UFEData.motion.walk==foe.UFEData.motion.idle or foe.UFEState=="up") then down=false end
    local firingRange=lane and close+16*s or base+(luna and 154 or 214)*s
    -- Count close exchanges, not seconds spent waiting for an opponent.
    if not self.UFECloseUntil then
        self.UFECloseUntil=now+(lane and 5.2 or math.Clamp(6+dist/(255*s),7,11))
    end
    local opening=not small and #d.strikes>0 and now<self.UFECloseUntil and (self.UFEMeleeHits or 0)<2
        and (d.motion.walk~=d.motion.idle or dist<=close)
        and math.abs(foe:GetPos().z-self:GetPos().z)<self.UFEDef.h*.68
    -- Bias the normal decision without bypassing charge, sight or the
    -- special cases for unreachable targets. Stationary bosses still shoot.
    if preference==1 and not small and #d.strikes>0 and d.motion.walk~=d.motion.idle and (self.UFEMeleeHits or 0)<4
        and math.abs(foe:GetPos().z-self:GetPos().z)<self.UFEDef.h*.68 then
        opening=true
        open=false
    elseif preference==2 then
        opening=false
        firingRange=close+18*s
        if not down and not charging and not counter and dist<=close+18*s and dist>base
            and shootAt(self,foe,now,lane) then return end
    end
    -- A low barricade can leave a clean shot but no walkable melee lane.
    local turn=self.UFEObstacle
    if dist>close and dist<980*reachScale and not down and not counter and not charging
        and (self.UFEBypass==false or turn and turn.foe==foe and (turn.blind or turn.crowd) and now<turn.untilTime)
        and shootAt(self,foe,now,lane) then return end
    if self.UFEId=="fe3_eity" and dist<=base+90*s and not down and not charging and now>=self.UFENextRanged
        and nextMove(self,"ranged")==453 then
        cast(self,foe,453,"ranged",now,lane)
        return
    end
    if duel and d.flight and self.UFEId~="nx_one" and (preference~=1 or d.flight~="shot") and not luna and not down and not charging and not counter and not open
        and flight.inRange(self,dist-base) and now>=(self.UFEFlightCheck or 0)
        and (d.flight~="shot" or not opening and now>=self.UFENextRanged) then
        self.UFEFlightCheck=now+math.Rand(3.4,5.8)
        if math.random()<(d.flight=="shot" and .58 or opening and .15 or .28) and self:UFETryFlight(foe,now) then return end
    end
    if duel and d.jumps and not down and not charging and not counter and not open and not lane
        and dist>close+38*s and dist<close+178*s and now>=(self.UFENextJump or 0) then
        self.UFENextJump=now+1.7
        if math.random()<.35 and flight.jump(self,foe,now,d.jumps[math.random(#d.jumps)]) then return end
    end
    if duel and not opening and not down and not charging and not counter and not self.UFEAirUsed
        and self.UFEDef.g=="fe3" and dist<930*reachScale and foe.UFEState~="special"
        and (self:Health()<self:GetMaxHealth()*.7 or (lane and foe.UFETarget~=self)) then
        self:UFECallSupport(foe,now)
    end
    if self.UFEId=="fe3_ace" and not charging and not counter and not open and now>=self.UFENextEquip
        and dist>close+105*s and dist<925*reachScale and (not opening or (self.UFEMeleeHits or 0)>0) then
        self.UFENextEquip=now+18
        self:UFEPlay(460,"equip")
        return
    end
    if preference~=2 and #d.strikes>0 and not small and dist<=close and
        (punishCast or (self.UFEDef.g=="fer" or stageCombat(self.UFEDef)) and not down and (self.UFEMeleeHits or 0)<3) then
        opening,open=true,false
    elseif self.UFEPressure and counter and dist<=close and #d.strikes>0 and preference~=2 then
        -- A close counter should land before a lengthy finisher wind-up.
        opening=true
    elseif self.UFEPressure and preference~=1 and (counter or dist>close or (self.UFEMeleeHits or 0)>0) then
        opening=false
        firingRange=0
    end
    local ready=not opening and now>=self.UFENextSpecial and (not counter or dist>close or self.UFEPressure)
        and (preference==2 and nextMove(self,"finishers",true) or nextMove(self,"finishers"))
    if not opening and self.UFEId=="fer_gaia" and now>=self.UFENextSpecial and not counter
        and self:Health()<self:GetMaxHealth()*.64 and self.UFEGauge>=d.skills[6][7].cost then
        local q=self.UFEQueues.finishers
        for i,id in ipairs(q) do
            if id==6 then q[i],q[#q]=q[#q],id ready=id break end
        end
    end
    if self.UFEId=="fe3_cos" and duel and machines[foe.UFEDef.n] then ready=nil end
    if ready and d.skills[ready][2]=="rush" then
        local rate=castRate(self,ready,false)*self.UFEDef.fps/60
        local info=d.skills[ready][7]
        local windup=info.grabFrame or info.receive and info.receive[2] or d.skills[ready][3]-(info.rushStart or self.UFEId=="fer_gomo" and ready==3 and 125 or 0)
        local reach=gap+(windup*15/rate+(info.rushStart and 0 or 42))*s
        if info.approach then
            local contact=rushRange(self,foe,info)
            reach=contact+(windup-info.approach)*15/rate*s
        end
        if dist>reach then ready=nil end
        if ready and (info.rushStart or needsGrip(info)) then
            firingRange=0
        else firingRange=math.min(firingRange,reach-50*s) end
    end
    if duel and not down and not charging and ready and dist<firingRange and not open and d.motion.walk~=d.motion.idle then
        self:UFESeparate(foe,now)
        open=self.UFEAwayFrom==foe and now<(self.UFEOpenUntil or 0)
    end
    -- A stationary boss cannot close the gap to the normal AI firing range.
    local castLimit=stationary and 1400 or lane and 1250 or 970
    local canReply=stationary and ready and eta and eta>d.clips[ready][1]/(self.UFEDef.fps*castRate(self,ready,false))+.5
    if ready and (not charging or canReply) and not down and dist<castLimit*reachScale and (dist>=firingRange or not duel or stationary or #d.strikes==0) then
        if duel and clash.plan(self,foe,ready,now,nextMove,castRate,cast) then return end
        cast(self,foe,ready,"finishers",now,lane)
        return
    end
    if not opening and not charging and not down and (dist>close+24*s or stationary and #d.strikes==0)
        and dist<(stationary and castLimit or 980)*reachScale then
        if self.UFEId=="fe3_mag" and now>=self.UFENextEquip and not self.UFEClawEnd then
            self.UFENextEquip=now+17
            self:UFEPlay(403,"equip")
            return
        end
        local shot=now>=self.UFENextRanged and nextMove(self,"ranged")
        if d.quick and now>=self.UFENextRanged and (self.UFEUseQuick or not shot) then
            if self.UFEId=="fe0_ace" and self:GetNWFloat("UFEFlashEnd",0)<=now then
                if now>=self.UFENextEquip then
                    self.UFEUseQuick=true
                    self.UFENextEquip=now+18
                    self:UFEPlay(70,"equip")
                    return
                end
            else
                cast(self,foe,nextMove(self,"quick"),"quick",now,lane)
                return
            end
        end
        if shot then cast(self,foe,shot,"ranged",now,lane) return end
    end
    if down and not open and not charging then
        if d.groundThrows and foe.UFEState=="fall" and foe.UFELanded and not foe.UFEStun and dist<=close
            and now>=self.UFENextThrow and now>=(self.UFEReplyUntil or 0) then
            self.UFENextThrow=now+2
            if math.random()<.45 and self:UFETryThrow(foe) then return end
        end
        -- Close the distance while the opponent recovers, without striking a prone target.
        -- Start closing in during the fall. Long falls can last several seconds.
        local retreat=foe.UFEState=="fall" and d.motion.back and not d.motion.left
            and foe.UFEFrame<.55*(foe.UFEClip[1]-1)
        local range=math.max(gap,close+(preference==2 and 105 or 4)*s)+(retreat and 120*s or 0)
        if dist>range+36*s then self:UFEApproach(foe,now,dist,range,range+36*s,not sight)
        else self:UFEStep(foe,now,range,dist) end
        return
    end
    if (open or charging) and not press then
        local range=open and self.UFERange or base+315*s
        if charging or dist<range+60*s then self:UFEStep(foe,now,range,dist,nil,charging)
        else self:UFEApproach(foe,now,dist,range,range+60*s,false) end
        return
    end
    if (dist<=close or d.throwReach and dist<=(d.throwReach+32)*s and foe.IsUFE and foe.UFEDef.g==self.UFEDef.g)
        and now>=(self.UFEReplyUntil or 0) and now>=self.UFENextThrow and #d.throws>0
        and math.random()<(foe.UFEState=="guard" and .8 or counter and .28 or .14) then
        self.UFENextThrow=now+(dist<=close and 4 or .4)
        if self:UFETryThrow(foe) then return end
    end
    local canReach=duel and d.weaponRange and dist<=d.weaponRange*s+r
    -- Two bulky poses can touch before either fighter reaches jab range.
    -- Probe for an actual swing, without unlocking a special on a miss.
    local probe=duel and opening and self.UFEState=="walk" and now-self.UFEStart>=.25
        and dist>close and dist<=close+75*s and not canReach and now>=(self.UFENextReachProbe or 0)
    if probe then self.UFENextReachProbe=now+.14 end
    local checkReach=probe or duel and dist>close and not canReach and dist<=close+65*s
        and (meleeOnly(d) or self.UFEBypass~=nil or now<(self.UFENextDrop or 0)
            or self.UFELastAttack and not self.UFEMissed and now<(self.UFEFocusUntil or 0))
    if (dist<=close or canReach or checkReach or small and dist<=320*s) and #d.strikes>0 then
        local id,yaw,stand
        if small then
            id,yaw,stand=self:UFELowStrike(foe,dist)
            if not id and d.motion.walk~=d.motion.idle then
                self:UFEStrideAt(foe,now,dist)
                return
            end
            if not id and dist>close then self:UFEApproach(foe,now,dist,gap,close,false) return end
            if stand and d.motion.walk~=d.motion.idle then
                if stand>dist then self:UFEStep(foe,now,stand+16*s,dist)
                else self:UFEApproach(foe,now,dist,stand,close,false) end
                return
            end
        end
        id=id or chooseStrike(self,foe,dist,r,counter,checkReach or canReach and dist>close)
        if not id then
            if not probe and shootAt(self,foe,now,lane) then return end
            if dist>gap then self:UFEApproach(foe,now,dist,gap,close,false) else self:UFEStep(foe,now,dist+30*s,dist) end
            return
        end
        if duel and stageCombat(self.UFEDef) and not small and not counter and not punishCast
            and foe.UFEState~="special" and foe.UFEState~="hurt" and foe.UFEState~="stun"
            and self:UFELightStep(foe,now,dist,d.clips[id].strike) then return end
        self.UFECombo=1
        self.UFEPreviousAttack=self.UFELastAttack
        self.UFELastAttack=id
        self.UFECounterUntil=0
        self:SetAngles(Angle(0,direction(self,foe):Angle().y-(yaw or 0),0))
        if self.UFEId=="fe3_twin" and id==123 then id=122 end
        self:UFEPlay(id,"attack",luna and 1.64 or 1)
        return
    end
    if dist<=gap or d.motion.walk==d.motion.idle then
        self:UFEIdle()
        return
    end
    self:UFEApproach(foe,now,dist,gap,close,false)
end

function ENT:UFEFlyAway(foe,now)
    return flight.escape(self,foe,now)
end

local function driveFooting(self,obj)
    local s=self.UFESize
    local tip=self:GetPos()+self:GetForward()*(55*s)
    local tr=util.TraceLine({start=tip+Vector(0,0,16*s),endpos=tip-Vector(0,0,25*s),
        filter={self,obj},mask=MASK_NPCSOLID})
    if surface(tr) and tr.HitNormal.z>=.68 then return tip end
end

-- A player can aim at scenery even when no living opponent is in sight.
-- Keep props out of the enemy list and recheck the actual contact on release.
local function driveObject(self,now,shot)
    local d,s=self.UFEDriver,self.UFESize
    local start=center(self)
    local dir=Angle(d.pitch or 0,d.yaw,0):Forward()
    local tr=util.TraceLine({start=start,endpos=start+dir*(shot and 1400 or 360)*s,filter=self,mask=MASK_SOLID})
    if not shot and (not tr.Hit or tr.HitWorld) then
        -- A short vehicle or crate can sit entirely below the chest.
        local low=self:GetPos()+Vector(0,0,math.min(12,20*s))
        tr=util.TraceHull({start=low,endpos=low+self:GetForward()*240*s,filter=self,mask=MASK_SOLID,
            mins=Vector(-1,-1,0),maxs=Vector(1,1,math.max(1,start.z-low.z))})
    end
    local obj=tr.Hit and canHitObject(tr.Entity) and tr.Entity or nil
    if not obj and not shot then return end
    if shot then
        if not shootAt(self,obj,now) then d.chargingAt=obj or self return end
        self:SetAngles(Angle(0,d.yaw,0))
        if self.UFEState~="special" then return true end
        self.UFEFreeAim=not obj
        if self.UFEActiveSkill[2]=="rush" then
            self:SetUFEAim(start+self:GetForward()*math.min(145*s,start:Distance(tr.HitPos)))
        else self:SetUFEAim(tr.HitPos) end
    else
        local best
        for _,move in ipairs(self.UFEData.strikes) do
            if (not best or move.windup<best.windup) and self:UFEStrikeFits(obj,move[1],true,nil,true) then best=move end
        end
        if best then
            self.UFECombo=1
            self:UFEPlay(best[1],"attack")
        else
            self.UFENextMove=now+.15
            local m=self.UFEData.motion
            if m.walk==m.idle or bit.band(d.buttons,IN_FORWARD+IN_BACK+IN_MOVELEFT+IN_MOVERIGHT)~=0
                or tr.HitPos:DistToSqr(self:GetPos())>(120*s)^2 then return end
            -- One short step. Damage still needs a swept sole contact.
            local tip=driveFooting(self,obj)
            if not tip then return end
            self:UFEPlay(m.run or m.walk,"run")
            self.UFENextMove=now+.42
            self.loco:SetDesiredSpeed(self:UFEGroundSpeed(145))
            self.loco:Approach(tip,1)
        end
    end
    self.UFEPropTarget=obj
    return true
end

-- Keep one opponent through a string. A lost sight line never authorizes a hit.
local function pilotTeam(e,foe,now,check)
    if not live(foe) or not e:UFEHostile(foe) or foe.UFEPair or now<e.UFENextSpecial then return end
    local key=e.UFEData.skills[e.UFEData.team][7].mate
    for _,mate in ipairs(ents.FindInSphere(e:GetPos(),480*e.UFESize)) do
        if mate.UFEId==key and visible(e,foe,{e,mate,foe})
            and teamCast(e,foe,now,nil,mate,check) then return true end
    end
end

local function duelLock(e,d,now,face)
    if not d.pilot then return end
    if now<(d.scan or 0) and (not d.rival or live(d.rival)) then return d.rival end
    d.scan=now+.14
    local foe,score
    local radius=math.max(e.UFEDef.h*4.4,480*e.UFESize)
    local old=d.rival
    if not d.free then
        if live(old) and e:UFEHostile(old) and distance(e,old)<=radius*1.2 and visible(e,old) then foe=old end
        if not foe or d.cycle then
            local origin=e:WorldSpaceCenter()
            for _,other in ipairs(ents.FindInSphere(origin,radius)) do
                if other.IsUFE and other~=old and not other.UFEPair and e:UFEHostile(other) then
                    local dist=distance(e,other)
                    local dot=face:Forward():Dot(direction(e,other))
                    local rank=dist+(1-dot)*radius*.21
                    if (d.cycle or dot>.15 or other.UFETarget==e or dist<radius*.39)
                        and (not score or rank<score) and visible(e,other) then
                        foe,score=other,rank
                    end
                end
            end
        end
    end
    d.cycle=nil
    local side=0
    if foe then
        local right=direction(e,foe):Angle():Right()
        if d.axis and d.axis:Dot(right)<0 then right=-right end
        local mid=(e:WorldSpaceCenter()+foe:WorldSpaceCenter())*.5
        local space=math.max(e.UFEDef.h,foe.UFEDef.h,distance(e,foe)*.52)
        local tr={start=mid,filter=scenery,mask=MASK_SOLID}
        local function clear(axis)
            tr.endpos=mid+axis*space
            return util.TraceLine(tr).Fraction
        end
        local room=clear(right)
        if room<.88 and clear(-right)>room+.16 then right=-right room=clear(right) end
        if room>.64 then
            d.axis=right
            side=right:Dot(direction(e,foe):Angle():Right())>0 and 1 or -1
        end
        e.UFETarget=foe
    else
        if e.UFETarget==old then e.UFETarget=nil end
        d.axis=nil
    end
    d.teamReady=e.UFEData.team and foe and pilotTeam(e,foe,now,true)
    if d.side~=side then d.pilot:SetNWInt("ufe_side",side) d.side=side end
    if old~=foe then d.pilot:SetNWEntity("ufe_duel",foe or NULL) d.rival=foe end
    return foe
end

function ENT:UFEDrive(now)
    local d=self.UFEDriver
    d.chargingAt=nil
    if now<self.UFEStop or self.UFEPair then return end
    local function held(key) return bit.band(d.buttons,key)~=0 end
    local face=Angle(0,d.yaw,0)
    local rival=duelLock(self,d,now,face)
    if rival then face=direction(self,rival):Angle() end
    self:SetAngles(face)
    local forward=(held(IN_FORWARD) and 1 or 0)-(held(IN_BACK) and 1 or 0)
    local side=(held(IN_MOVERIGHT) and 1 or 0)-(held(IN_MOVELEFT) and 1 or 0)
    if rival and d.side~=0 then forward,side=side*d.side,-forward*d.side end
    if d.jump and now>=self.UFENextMove then
        local untilTime=d.jump
        d.jump=nil
        if now<=untilTime and drop.manual(self,now,(face:Forward()*forward+face:Right()*side):GetNormalized()) then return end
    end
    if held(IN_JUMP) and now>=self.UFENextMove and now>=(d.counter or 0) then
        self.loco:SetDesiredSpeed(0)
        if self:UFEPlay(self.UFEData.motion.guard,"guard") then
            self.UFEManualGuard=true
            self.UFEGuardEnd=now+.15
            d.key=nil
        end
        return
    end
    local button=d.key and now<=d.expires and d.key or held(IN_ATTACK2) and IN_ATTACK2
        or held(IN_USE) and IN_USE or held(IN_ATTACK) and IN_ATTACK
    if d.gather and not (d.key==IN_ATTACK2 and now<=d.expires) then button=nil end
    if self.UFEPropTarget then
        if held(IN_ATTACK) and now<self.UFENextMove and IsValid(self.UFEPropTarget)
            and bit.band(d.buttons,IN_FORWARD+IN_BACK+IN_MOVELEFT+IN_MOVERIGHT)==0 then
            local tip=driveFooting(self,self.UFEPropTarget)
            if tip then self.loco:Approach(tip,1) return end
        end
        self.UFEPropTarget=nil
    end
    if not live(self.UFETarget) or distance(self,self.UFETarget)>2400*math.max(1,self.UFESize) then
        self.UFETarget=nil
    end
    if button and now>=self.UFENextMove then
        local foe,best=rival
        -- Reserve a double finisher only when the pilot requests it.
        if self.UFEData.team and (foe or self.UFETarget) and held(IN_USE) and held(IN_ATTACK2) then
            if pilotTeam(self,foe or self.UFETarget,now) then d.key=nil end
            return
        end
        if foe and (not self:UFEHostile(foe) or foe.UFEPair or not visible(self,foe)) then foe=nil end
        local origin=self:WorldSpaceCenter()
        for _,e in ipairs(foe and {} or ents.FindInSphere(origin,2400*math.max(1,self.UFESize))) do
            if not e.UFEPair and self:UFEHostile(e) then
                local dot=face:Forward():Dot(direction(self,e))
                local score=distance(self,e)+(1-dot)*560*self.UFESize
                local underfoot=e==self.UFETarget and distance(self,e)<60*self.UFESize and self:UFETowersOver(e)
                if (dot>.3 or underfoot) and (not best or score<best) and visible(self,e) then foe,best=e,score end
            end
        end
        self.UFETarget=foe
        if button==IN_ATTACK+IN_USE then
            d.key=nil
            if foe and #self.UFEData.throws>0 and self:UFETryThrow(foe) then return end
            button=IN_USE
        end
        -- A melee-only fighter uses its strongest close strike on the skill button.
        if button==IN_ATTACK2 and #self.UFEData.finishers==0 and #self.UFEData.ranged==0 then button=IN_USE end
        if button==IN_USE and self.UFEId=="fe3_twin" then
            self.UFECombo=1
            self:UFEPlay(122,"attack")
            return
        end
        d.heavy=button==IN_USE
        if button==IN_ATTACK2 then
            if d.key~=button or now>d.expires then d.tier=d.style==3 and fight.tier(d.buttons,d.side) or nil end
            if d.tier then
                if foe then directional(self,foe,now) else driveObject(self,now,true) end
                return
            end
        end
        if not foe and driveObject(self,now,button==IN_ATTACK2 or #self.UFEData.strikes==0) then return end
        if not foe and button==IN_ATTACK2 then
            -- A paired throw cannot start without a victim. Use a heavy swing
            -- only for actors with no solo attack skill, never to bypass meter.
            local solo=false
            for _,id in ipairs(self.UFEData.finishers) do
                if freeSkill(self.UFEData.skills[id]) then solo=true break end
            end
            if not solo and #self.UFEData.ranged==0 then button,d.heavy=IN_USE,true end
        end
        if foe then
            if button==IN_ATTACK2 or #self.UFEData.strikes==0 then
                if now>=self.UFENextSpecial then
                    local w=foe.UFEStun
                    if button==IN_ATTACK2 and w and w.source==self
                        and self:UFEChase(w,now) then return end
                    local id=nextMove(self,"finishers")
                    if id then cast(self,foe,id,"finishers",now) return end
                end
                if shootAt(self,foe,now) then return end
            elseif self:UFEArmored(foe) then
                if armorFight(self,foe,now) then return end
            else
                local r=foe.IsUFE and foe.UFEDef.r or 22
                local dist=distance(self,foe)
                local id,yaw,stand
                if self:UFETowersOver(foe) then
                    id,yaw,stand=self:UFELowStrike(foe,dist)
                    if stand or not id then
                        -- A low kick needs room. Holding attack can take a step,
                        -- but never override steering or advance from across the map.
                        if dist<=220*self.UFESize and self.UFEData.motion.walk~=self.UFEData.motion.idle
                            and not (held(IN_FORWARD) or held(IN_BACK) or held(IN_MOVERIGHT) or held(IN_MOVELEFT)) then
                            if not stand then self:UFEStrideAt(foe,now,dist)
                            elseif stand>dist then self:UFEStep(foe,now,stand+16*self.UFESize,dist)
                            else self:UFEApproach(foe,now,dist,stand,32*self.UFESize,false) end
                            return
                        end
                        id=nil
                    end
                else
                    id=chooseStrike(self,foe,dist,r,false,true,button)
                end
                if id then
                    self.UFECombo=1
                    self.UFEPreviousAttack,self.UFELastAttack=self.UFELastAttack,id
                    self:SetAngles(Angle(0,direction(self,foe):Angle().y-(yaw or 0),0))
                    self:UFEPlay(id,"attack")
                    return
                end
            end
        end
        -- A whiff costs the same commitment as an attack that connects.
        -- Keep the recorded strike samples as the only source of damage.
        if button~=IN_ATTACK2 then
            local choice=freeStrike(self,button)
            if choice then
                self.UFECombo=1
                self.UFEPreviousAttack,self.UFELastAttack=self.UFELastAttack,choice
                self:UFEPlay(choice,"attack")
                return
            end
        end
    end
    if rival and forward>0 and not self:UFETowersOver(rival) then
        local gap=self.UFEDef.r+rival.UFEDef.r+3*self.UFESize
        local speed=math.max(0,self.loco:GetVelocity():Dot(face:Forward()))
        if distance(self,rival)<=gap+speed*engine.TickInterval() then
            forward=0
            if speed>0 then self.loco:SetVelocity(self.loco:GetVelocity()-face:Forward()*speed) end
        end
    end
    local m=self.UFEData.motion
    if m.walk==m.idle then self.loco:SetDesiredSpeed(0) self:UFEIdle() return end
    local lateral=held(IN_SPEED) and forward==0 and side~=0
    if lateral and not d.sidestepping and now>=(d.nextStep or 0) and self.loco:IsOnGround() then
        local dir=face:Right()*side
        if clearStep(self,dir) then
            d.evade={dir=dir,side=side,untilTime=now+.24}
            d.nextStep=now+.6
        end
    end
    d.sidestepping=lateral
    local step=d.evade
    if step then
        if now<step.untilTime and not button and clearStep(self,step.dir) then
            local id=(step.side>0 and m.right or m.left) or m.walk
            if self.UFEState~="walk" or self.UFEIndex~=id or self.UFEInputRate~=1.38 then self:UFEPlay(id,"walk",1.38) end
            self.loco:SetDesiredSpeed(self:UFEGroundSpeed(410))
            self.loco:Approach(self:GetPos()+step.dir*94*self.UFESize,1)
            return
        end
        d.evade=nil
    end
    if forward==0 and side==0 then
        self.loco:SetDesiredSpeed(0)
        if self.UFECompact and d.pilot and now>=d.ready and not button and not held(IN_JUMP)
            and self:UFEPassage(now,self.UFETarget) then return end
        self:UFEIdle()
        return
    end
    local run=held(IN_SPEED) and forward>0 and m.run
    local state=run and "run" or "walk"
    local id=run or forward<0 and m.back or forward==0 and (side>0 and m.right or m.left) or m.walk
    if self.UFEState~=state or self.UFEIndex~=id or self.UFEInputRate~=1 then self:UFEPlay(id,state) end
    self.loco:SetDesiredSpeed(self:UFEGroundSpeed(run and 300 or 135))
    self.loco:Approach(self:GetPos()+(face:Forward()*forward+face:Right()*side)*125*self.UFESize,1)
end

function ENT:RunBehaviour()
    while true do
        local now=CurTime()
        -- A hit can end the entrance before the hull reaches the new attack scale.
        if not self.UFEDead and not self.UFEStudioStill and not self.UFEViewing and not self.UFEPaused and not self.UFEHullChange
            and (not disabled:GetBool() or self.UFEDriver and self.UFEDriver.pilot) then
            local state=self.UFEState
            if self.UFETeamWalk then
                teamStep(self.UFETeamWalk,now)
            elseif self.UFEClashReply then
                clash.reply(self,now,cast)
            elseif self.UFEDriver and (state=="idle" or state=="walk" or state=="run" or quiet[state]) then
                if self.UFEGeneration==1 then
                    if self.UFEDriver.weapon and self.UFEIntroActs~=false then
                        if self:UFESevenRise(now) or enter(self,nil,now,flight) then
                            self:SetNWInt("UFETransformIntro",self.UFEGeneration)
                        end
                    elseif self.UFECompact then self:UFESevenRise(now) end
                end
                if self.UFEState~="intro" then self:UFEDrive(now) end
            elseif state=="idle" or state=="walk" or state=="run" or quiet[state] then
                if now>=self.UFENextSearch then self:UFESearch() end
                local foe=self.UFETarget
                if live(foe) and (self.UFEHome or quiet[state]) then
                    self.UFEHome,self.UFEPatrol,self.UFENextRest=nil,nil,nil
                    self.UFENextMove=0
                    self:UFEIdle()
                end
                if self.UFEGeneration==1 and not self.UFEReinforcement and not self.UFEPlacedPaused then
                    if live(foe) then self:SetAngles(Angle(0,direction(self,foe):Angle().y,0)) end
                    if not self:UFESevenRise(now) then enter(self,live(foe) and foe or nil,now,flight) end
                elseif self.UFEHost and host.step(self,live(foe) and foe or nil,now,flight,setForm) then
                    -- The host changed form or started to withdraw.
                elseif self.UFEEscort and not live(foe) then
                    self.UFEHunt,self.UFEWon=nil,nil
                    local leader,delta,dist=squad.goal(self)
                    if leader then
                        local goal=self:GetPos()+delta
                        self.loco:FaceTowards(goal)
                        self:UFEApproach(leader,now,dist,0,48,false,goal)
                    elseif self.UFEEscort.hold or not self:UFEAssistLife(now) then
                        self.loco:SetDesiredSpeed(0)
                        self:UFEIdle()
                    end
                elseif not self.UFEEscort and self:UFERetreat(now,live(foe) and foe or nil) then
                    -- Break contact and run to cover.
                elseif not live(foe) and self:UFEHuntStep(now) then
                    -- Search from the last sighting until the enemy reappears.
                elseif self:UFEPassage(now,live(foe) and foe or nil) then
                    -- Stay clear of doorways until the full hull fits.
                elseif self:UFEAssistLife(now) then
                    -- The giver is approaching a teammate or already transferring energy.
                elseif live(foe) and not foe.UFEPair then
                    -- Hold the heading through the last step. Constantly turning
                    -- the hips to face a tiny target steers both feet around it.
                    local stride=now<(self.UFEStrideUntil or 0) and self.UFEStrideGoal:DistToSqr(foe:GetPos())<(32*self.UFESize)^2
                    if not stride then
                        self.UFEStrideUntil=nil
                        self.loco:FaceTowards(foe:GetPos())
                    end
                    local dir=direction(self,foe)
                    if not stride and not dir:IsZero() and self:GetForward():Dot(dir)<.91 and not incoming(self,foe) then
                        self:UFEIdle()
                    elseif now>=self.UFENextMove or incoming(self,foe) then self:UFEChoose(foe,now) end
                elseif live(foe) then
                    local dist=distance(self,foe)
                    local lane=foe.UFELanes and foe.UFELanes[self]
                    if not self:UFEFlank(foe,lane,dist,280*self.UFESize,false) then self:UFEStep(foe,now,315*self.UFESize,dist) end
                elseif not self.UFEPatient or self.UFEWon or self.UFELeaveAt or not tryAid(self,now) then leisure(self,now) end
            end
        end
        coroutine.yield()
    end
end

-- A physgun can place a NextBot directly on the floor without a locomotion
-- landing callback. Track the last fast descent while it is being held.
hook.Add("PhysgunPickup","ufe_impact",function(_,e)
    if e.IsUFE and e.UFESize and e.UFESize>1 and not e.UFEDead and not e.UFEStudioStill and not e.UFEViewing then
        e.UFEDrag={z=e:GetPos().z,time=CurTime()}
    end
end)

local function dragImpact(e,now)
    local d=e.UFEDrag
    local p=e:GetPos()
    local speed=(d.z-p.z)/math.max(engine.TickInterval(),now-d.time)
    d.z,d.time=p.z,now
    if speed>360 then d.untilTime=now+.12 d.speed=speed end
    if not d.untilTime or now>d.untilTime or speed<0 or now<(e.UFEDragCooldown or 0) then return end
    local tr=util.TraceLine({start=p+Vector(0,0,8),endpos=p-Vector(0,0,12),filter=e,mask=MASK_NPCSOLID})
    if tr.Hit and e:UFESlam(tr,math.Clamp(d.speed/600,.8,2.5)) then
        e.UFEDragCooldown=now+.5
        e.UFELeftGroundZ=nil
        d.untilTime=nil
    end
end

hook.Add("PhysgunDrop","ufe_impact",function(_,e)
    if not e.UFEDrag then return end
    if not e.UFEDead then dragImpact(e,CurTime()) end
    e.UFEDrag=nil
end)

function ENT:OnLeaveGround()
    self.UFELeftGroundZ=self:GetPos().z
end

function ENT:OnLandOnGround()
    local z=self.UFELeftGroundZ
    self.UFELeftGroundZ=nil
    if not z or self.UFEDrag or CurTime()<(self.UFEDragCooldown or 0) or self.UFEDead or self.UFEViewing or self.UFEAirborne or self.UFEDrop or self.UFEPair
        or self.UFEState=="fall" or self.UFEState=="thrown" or self.UFEState=="intro" then return end
    local p=self:GetPos()
    if z-p.z<math.max(90,self.UFEDef.h*.25) then return end
    local tr=util.TraceLine({start=p+Vector(0,0,8),endpos=p-Vector(0,0,24),filter=self,mask=MASK_NPCSOLID})
    if tr.Hit then self:UFESlam(tr,math.Clamp((z-p.z)/self.UFEDef.h,.65,2.5)) end
end

function ENT:Think()
    if self.UFEStudioStill then self:NextThink(CurTime()) return true end
    local now=CurTime()
    local target=self.UFETarget
    if self.UFEHudTarget~=target then
        self.UFEHudTarget=target
        local facing=IsValid(target) and target.IsUFE
        self:SetNWEntity("UFECurrentOpponent",facing and target or NULL)
        self:SetNWFloat("UFEFightSince",facing and now or 0)
    end
    -- Foreign damage hooks can force a sequence even when flinching is off.
    -- Restore only the visual clock without replaying sounds or hits.
    if self.UFEBodySequence and not self.UFEDead and not self.UFEViewing and self:GetSequence()~=self.UFEBodySequence then
        self:ResetSequence(self.UFEBodySequence)
        self:ResetSequenceInfo()
        self:SetCycle(math.Clamp(self.UFEFrame/math.max(1,self.UFEClip[1]-1),0,1))
        self:SetPlaybackRate((self.UFEPaused or self.UFEStop>now) and 0 or self.UFEBodyRate)
    end
    if self.UFEDrag and not self.UFEDead then dragImpact(self,now) end
    if self.UFELeftGroundZ then self.UFELeftGroundZ=math.max(self.UFELeftGroundZ,self:GetPos().z) end
    if self.UFEHullChange then self:UFEHullStep() end
    if self.UFEAway then
        if self.UFEHost and not disabled:GetBool() and host.back(self,now) then return end
        flight.rest(self,now,disabled:GetBool())
        self:NextThink(self.UFEAway and now+.18 or now)
        return true
    end
    if self.UFEViewing and (not IsValid(self.UFEViewing) or not self.UFEViewing.UFEStudio and now>=self.UFEViewLimit) then self:UFEViewEnd() end
    if not self.UFEDead then
        if disabled:GetBool() and not self.UFEViewing and not (self.UFEDriver and self.UFEDriver.pilot) then
            if not self.UFEPaused then
                self.UFEPaused=now
                self.UFERecoverAt=nil
                self:SetPlaybackRate(0)
                if not self.UFEDrag and (self.UFEState=="walk" or self.UFEState=="run") then
                    -- A stride can be between steps when thinking stops. Keep gravity and the landing.
                    self.loco:SetDesiredSpeed(0)
                    local z=self.loco:IsOnGround() and 0 or self.loco:GetVelocity().z
                    self.loco:SetVelocity(Vector(0,0,z))
                end
            end
        else
            if self.UFEPaused then
                local paused=now-self.UFEPaused
                if self.UFEImitateEnd then self.UFEImitateEnd=self.UFEImitateEnd+paused end
                self.UFEStart=self.UFEStart+math.min(paused,math.max(0,now-self.UFEStart))
                self.UFENextSearch=0
                if self.UFEDrop then
                    self.UFEDrop.launch=self.UFEDrop.launch+paused
                    if self.UFEDrop.landed then self.UFEDrop.landed=self.UFEDrop.landed+paused end
                end
                self.UFEPaused=nil
                self:SetPlaybackRate(self.UFEBodyRate)
            end
            if self.UFEPersonal and not self.UFEViewing then self:UFETuneTick(now) end
            if not self.UFEViewing and (timers[self.UFEId] or self.UFEDef.timer) and self:UFERedTimer() and now>=(self.UFENextBeep or 0) then
                local cue=alarms[self.UFEId] or alarms[self.UFEDef.timerSound]
                if cue then
                    self.UFENextBeep=now+cue[2]
                    self:EmitSound(cue[1],soundLevel(84,self.UFESize),100,.38,CHAN_AUTO)
                end
            end
            if self.UFEDef.gauge then
                local target=self.UFETarget
                local fighting=live(target)
                local aiming=self.UFEDriver and IsValid(self.UFEDriver.chargingAt)
                local gather=self.UFEDriver and self.UFEDriver.gather and self.UFEState=="idle"
                if (fighting or aiming or gather) and not self.UFEViewing and not self.UFEClash then
                    local growth=self:Health()*2<self:GetMaxHealth() and 1.2 or 1
                    if fighting then
                        if target:Health()<=8 then growth=growth*4
                        elseif target:Health()*2<target:GetMaxHealth() then growth=growth*1.2 end
                    end
                    local limits=self.UFEDef.gauge
                    local dt=math.min(.12,now-self.UFEGaugeTime)
                    self.UFEGauge=math.min(limits[#limits],self.UFEGauge+dt*(gather and limits[#limits]/5 or (self.UFEDef.charge or 24)*growth))
                end
            elseif not self.UFEViewing then clash.rest(self,now) end
            self.UFEGaugeTime=now
            if now>=(self.UFENextBars or 0) then
                self.UFENextBars=now+.1
                local limits=self.UFEDef.gauge
                local energy=limits and self.UFEGauge/limits[#limits] or self.UFEReserve or 1
                self:SetUFEChargeLevel(math.Clamp(math.floor(energy*100),0,100))
                self:SetUFEPowerTier(fight.level(limits,self.UFEGauge,self.UFEReserve))
                local d=self.UFEDriver
                if d and d.pilot then
                    local text=""
                    local show=d.style==3 and now<(d.showEnd or 0) and d.showTier
                    if d.gather and self.UFEState=="idle" or show then
                        local choices={}
                        for i=show or 1,show or 3 do
                            local id,key
                            if d.chargeSlots and d.chargeData==self.UFEData then
                                id,key=d.chargeSlots[i+3*d.chargePage],"finishers"
                            else
                                id,key=fight.slot(self.UFEData,i,d.style,limits)
                            end
                            if id then
                                local meta=self.UFEData.skills[id][7]
                                local ready=self.UFEState=="special" and self.UFEIndex==id
                                    or commandReady(self,live(self.UFETarget) and self.UFETarget or nil,now,id,key)
                                choices[#choices+1]=i..(ready and "+" or "-")..meta.title
                            end
                        end
                        if d.chargePages and d.chargePages>1 then
                            choices[#choices+1]="@"..(d.chargePage+1).."/"..d.chargePages
                        end
                        -- Keep layout and choices in one update when the client switches styles.
                        if #choices>0 then text=d.style..table.concat(choices,"\n") end
                    end
                    if text~=d.panel then d.pilot:SetNWString("ufe_panel",text) d.panel=text end
                end
                local stun=self.UFEStun
                local remaining=stun and (stun.ends-now)/math.max(.01,stun.span or 3) or self.UFEStagger/135
                self:SetUFEStunLevel(math.Clamp(math.Round(remaining*100),0,100))
            end
            if not self.UFEViewing then
                self:UFEWater(now)
                if self.UFESoil then soil.tick(self,now,live(self.UFETarget)) end
                self:UFEKeepSpace(now)
                if self.UFETraps and now>=self.UFETrapNext then checkTraps(self,now) end
            end
            if self.UFEViewing or self.UFELink or self.UFEFlee or self.UFEHunt or live(self.UFETarget)
                or self.UFEState~="idle" and self.UFEState~="walk" and not quiet[self.UFEState]
                or self.UFEPersonal and (self.UFEPersonal.regen or 0)>0 then
                self.UFERecoverAt=nil
            elseif not self.UFERecoverAt then
                self.UFERecoverAt=now+10
            elseif now>=self.UFERecoverAt then
                local hp,cap=self:Health(),self:GetMaxHealth()
                if hp>0 and hp<cap then self:SetHealth(math.min(cap,hp+math.max(1,math.Round(cap*.005)))) end
                self.UFERecoverAt=now+1
            end
            self:UFEAdvance(now)
            touchProps(self,now)
        end
    end
    local landing=self.UFELanding
    if landing then
        local frame=(now-self.UFEStart)*60*self.UFERate
        local goal=landing.move and duetGoal(self,frame,landing) or throwGoal(self,frame,landing.base)
        sweepPair(self,goal,IsValid(landing.lead) and landing.lead or nil)
    end
    self:NextThink(self.UFESettled and now+1 or now)
    return true
end

function ENT:BodyUpdate()
    self:FrameAdvance()
end

hook.Add("EntityTakeDamage","ufe_duel_guard", function(e, dmg)
    if not e.IsUFE then return end
    if e.UFEDead or e.UFEViewing or e.UFEAway or e.UFEImmune then return true end
    if guarding(e) and not e.UFEImpact then dmg:ScaleDamage(.17) end
    if e.UFEPersonal and e.UFEPersonal.taken then dmg:ScaleDamage(e.UFEPersonal.taken/100) end
    if e.UFEPressure then dmg:ScaleDamage(1/(1+2.6*e.UFEPressure)) end
    if e.UFEDef and e:UFEHumanDamage(dmg,e:UFENPCWeapon(dmg)) then return true end
end)

function ENT:UFERecoil(inst,amount,duration,delay)
    if not IsValid(inst) or inst==self or self.UFEDef.n=="gata" or self.UFEDef.n=="zol" then return end
    if amount>8 and self.UFEImpact and self.UFEImpact[7] then amount=amount*self.UFEImpact[7] end
    local delta=direction(inst,self)*amount*self.UFESize*(self.UFEWaterPace or 1)
    self.UFEPush={delta=delta,time=CurTime()+delay,seconds=duration,done=0}
end

-- Only a connected Rebirth charge can reserve its recorded heavy follow-up.
local function chargedBranch(inst,foe)
    local move=inst.UFEClip.strike
    if not move or not move.heavyLinks or inst.UFEState~="attack" or inst.UFECombo>=3 or not inst.UFECharged then return end
    local best,score
    for _,id in ipairs(move.heavyLinks) do
        if inst:UFEStrikeFits(foe,id,true) then
            local n=(inst.UFEUses[id] or 0)+math.random()
            if not score or n<score then best,score=id,n end
        end
    end
    return best
end

local function outsideAttacker(e)
    if not IsValid(e) then return false end
    if scenery(e) then e=e:GetOwner() end
    return IsValid(e) and not e.IsUFE and not e.UFEUnit and not scenery(e)
end

function ENT:OnInjured(dmg)
    if self.UFEGod or not self.UFEData or self.UFEDead or self.UFEViewing then return end
    if self.UFEFlee and dmg:GetDamage()>0 then self.UFEFlee.hit=CurTime() end
    local weapon,gunner=self:UFENPCWeapon(dmg)
    local inst=gunner or dmg:GetAttacker()
    -- Rifle damage accumulates fractional HP. The squad still hears the first hit.
    local struck=dmg:GetDamage()>0 or weapon=="bullet"
    if struck then self.UFERecoverAt=nil end
    local aggressor=live(inst) and inst~=self and (inst:IsPlayer() and playerTarget(self,inst) or self:UFEHostile(inst,true))
    if struck and aggressor then
        self.UFEHelpTarget,self.UFEHelpUntil=inst,CurTime()+8
    end
    -- Do not turn from one soldier to the next on every round of a burst.
    if (not weapon or inst==self.UFETarget or not live(self.UFETarget))
        and aggressor then
        if inst~=self.UFETarget and live(self.UFETarget) and (inst.IsUFE and holdingDuel(self,self.UFETarget)
            or (self.UFEPressure or self.UFEState=="attack" or CurTime()<(self.UFEFocusUntil or 0) or visible(self,self.UFETarget) and distance(self,self.UFETarget)<300*self.UFESize)
                and distance(self,self.UFETarget)<=distance(self,inst)+145*self.UFESize) then
            self.UFERival=self.UFETarget
        else self.UFERival=inst end
        if inst.UFEActiveSkill and inst.UFEActiveSkill[2]~="rush" then self.UFERangedHurt=CurTime() end
        self.UFERivalUntil=CurTime()+(inst.IsUFE and 2.1 or 8)
        if self.UFEEscort then
            self.UFENextSearch=0
        elseif self.UFERival==inst and not (self.UFEPressure and self.UFEState=="attack") and not self.UFEPair and self.UFEState~="special" and self.UFETarget~=inst then
            resetApproach(self)
            self.UFETarget=inst
            self.UFEFocusUntil=CurTime()+4
        end
    end
    if self.UFELink and self.UFELink.fallen then
        local heavy=self.UFEImpact and (self.UFEImpact[3] or self.UFEImpact[6])
            or dmg:GetDamage()>=math.max(1,self:GetMaxHealth()*.05)
        local melee=live(inst) and inst~=self and distance(self,inst)<=self.UFEDef.r+125*self.UFESize+
            (inst.IsUFE and inst.UFEDef.r or 20)
        if not struck or not heavy and not melee then return end
        self:UFECancelLife()
        self:UFEIdle()
    end
    -- Reaction filtering happens after aggro and outside the damage hook.
    local impact=dmg:GetDamage()
    local toughness=self.UFEToughness or 1
    local outside=toughness~=1 and not self.UFEImpact and outsideAttacker(inst)
    if outside then
        if toughness>1 and CurTime()<(self.UFEBraceUntil or 0) then return end
        -- Brace against small hits as toughness rises. Never change the DMG info
        -- or the damage already used for aggro, rescue and actual health loss.
        if impact<self.UFEDef.unit*.015*(toughness-1) then return end
        impact=impact/toughness
    end
    if self.UFEReactions==2 or self.UFEReactions==1 and impact<math.max(1,self:GetMaxHealth()*.015) then return end
    if weapon=="bullet" or self.UFEPair or self.UFEState=="fall" or self.UFEState=="up" then return end
    -- Support units still deal damage, but cannot pin a fighter in hit reactions.
    if weapon=="blast" or weapon=="support" then
        if CurTime()<(self.UFEBlastGuard or 0) or self.UFEState=="attack" or self.UFEState=="special" then return end
        self.UFEBlastGuard=CurTime()+3
    end
    local force=self.UFEImpact
    if guarding(self) then
        if force then
            if self.UFEGuardEnd then
                if not self.UFECover then self.UFEGuardEnd=CurTime()+.16 end
                self.UFECounterUntil=self.UFEGuardEnd+.65
                if self.UFEManualGuard and self.UFEDriver and self.UFEDriver.style==2 then
                    self.UFEDriver.riposte=CurTime()+.38
                end
            end
            self:UFEFreeze(force[5])
            if self.UFEState=="guard" then self:UFERecoil(inst,force[3] and 26 or 8,.14,force[5]) end
        end
        return
    end
    local power=impact*256/self.UFEDef.unit
    local heavy=(force and force[3]) or power>=75
    -- Pay the damage but brace once against a melee launcher on rising.
    -- Throws, finishers and the next launcher can still interrupt.
    if self.UFEPressure and force and not force[4] and (heavy or force[6] or force[1]>=12 and force[1]<=19)
        and CurTime()<(self.UFERiseGuard or 0) and IsValid(inst) and inst.UFEState=="attack" then
        self.UFERiseGuard=nil
        return
    end
    -- Light strikes cannot keep restarting the counter animation.
    if self.UFEPressure and not heavy and not (force and (force[6] or force[1]>=12 and force[1]<=19)) then
        if self.UFEState=="attack" or self.UFEState=="special" or CurTime()<(self.UFEReplyUntil or 0) then return end
        self.UFEReplyUntil=CurTime()+1.25
    end
    -- A surrounded defender can finish the wind-up. Damage still applies.
    if self.UFEState=="special" and self.UFEFollowFired and not self.UFEReleased then return end
    if self.UFEState=="special" and self.UFELanes and not self.UFESync and not self.UFEReleased then return end
    -- The kneeling partner channels the same attack as the lead.
    if (self.UFEState=="special" or self.UFESync) and not heavy then
        self.UFEChargeDamage=self.UFEChargeDamage+power
        if self.UFEReleased or not self:GetUFEAim():IsZero() or self.UFEChargeDamage<52 then return end
    end
    if self.UFEState=="special" and not self.UFEReleased then
        self.UFENextSpecial=math.min(self.UFENextSpecial,CurTime()+4.5)
    end
    local d=self.UFEData
    self.UFEStagger=self.UFEStagger+(force and force[8] or power)
    local response=force and force[1] or math.random(0,6)
    if self.UFEStun and force and inst.UFEChance==self.UFEStun then return end
    local knock=heavy or self.UFEStagger>135 or (response>=12 and response<=19)
    local melee=force and IsValid(inst) and inst.UFEState=="attack"
    -- After a cancelled wind-up, the next swing can trade with jabs. Damage and stagger still count.
    if melee and not self.UFEDriver and inst==self.UFETarget and self.UFEState=="attack" then
        local strike=self.UFEClip.strike
        if strike and self.UFEFrame<strike.windup then
            if self.UFECutBy==inst and CurTime()<self.UFECutUntil and not knock and not force[6] then return end
            self.UFECutBy,self.UFECutUntil=inst,CurTime()+6
        end
    end
    if force and force[6] and live(inst) then
        local now=CurTime()
        local lost=1-self:Health()/math.max(1,self:GetMaxHealth())
        local span=math.Clamp(1.92+self.UFEStagger*.022+lost*1.28,1.92,6.4)
        local id=d.motion.stun
        local window={foe=self,source=inst,span=span,ends=now+span,after=now+.38}
        self.UFEStagger,self.UFEHurtCount=0,0
        self.UFENextStun=window.ends+4.6
        self:UFEPlay(id,"stun",(d.clips[id][1]-1)/(self.UFEDef.fps*(span-force[5])))
        self.UFEStun=window
        inst.UFEChance=window
        if heavy and not inst.UFEDriver and inst.UFETarget==self then window.chain=chargedBranch(inst,self) end
        self:UFERecoil(inst,window.chain and 8 or math.Clamp(50+force[2]*.72,50,120),.37,force[5])
        self:UFEFreeze(force[5])
        self:UFEEffect(15,center(self),span)
        return
    end
    -- Two light hits can otherwise restart the entire reaction indefinitely.
    -- Damage and stagger have already been applied. Launchers still win.
    if not knock and melee and CurTime()<(self.UFEReplyUntil or 0)
        and (self.UFEState=="hurt" or self.UFEState=="attack" or self.UFEState=="idle" or self.UFEState=="walk") then return end
    if not knock and self.UFEState=="hurt" and CurTime()<(self.UFELastHurt or 0)+.22 then return end
    self.UFEHurtCount=CurTime()<(self.UFELastHurt or 0)+1.65 and (self.UFEHurtCount or 0)+1 or 1
    self.UFELastHurt=CurTime()
    local id=pick(d.motion.hurt)
    if force and stageCombat(self.UFEDef) and inst.UFEDef and stageCombat(inst.UFEDef) and (response==1 or response==2) then
        id=d.motion.hurt[response] or id
    end
    if d.pivot>0 and response>=0 and response<12 then
        -- FE3 has ten recoil clips before its first fall, FER and FE0 twelve.
        -- Keep the short fallback when the longer recoil sinks through the floor.
        local clip=d.pivot+4+response
        if response<8 or clip<d.motion.fall and self.UFEId~="fe3_gudon"
            and not (self.UFEId=="fe0_ele" and response==9) then id=clip end
    end
    if self.UFEId=="fe3_sb" and IsValid(inst) then
        id=self:GetForward():Dot(direction(self,inst))>=0 and 12 or 9
    end
    if knock then
        if weapon=="blast" then self.UFEBlastDown=true end
        self.UFEStagger=0
        self.UFEHurtCount=0
        self.UFELanded=false
        local fall=d.motion.fall
        self.UFERise=d.motion.up
        if #d.falls>0 then
            local behind=IsValid(inst) and self:GetForward():Dot(direction(self,inst))<0
            local variant=behind and 2 or heavy and 1 or math.max(1,response-10)
            local pair=d.falls[(variant-1)%#d.falls+1]
            fall,self.UFERise=pair[1],pair[2]
        end
        self:UFEPlay(fall,"fall",math.Clamp(d.clips[fall][1]/94,1.1,2.3))
    else
        if melee and self.UFEDef.g=="fe3" and self.UFEHurtCount>=2 then self.UFEReplyUntil=CurTime()+1.05 end
        self:UFEPlay(id,"hurt",1.2)
    end
    if outside and toughness>1 then
        -- Let the victim finish recovering and take a step between rapid external hits.
        local recovery=(self.UFEClip[1]-1)/(60*self.UFERate)
        if knock and self.UFERise~=d.motion.idle then
            local frames=d.clips[self.UFERise][1]
            recovery=recovery+(frames-1)/(60*math.Clamp(frames/86,1.13,3.2))
        end
        self.UFEBraceUntil=CurTime()+recovery+math.min(1.6,(toughness-1)*.22)
    end
    local stop=force and force[5] or (knock and .075 or .045)
    local amount=force and force[2] or power
    if knock then amount=math.Clamp(38+amount*1.18,50,142)
    else amount=math.Clamp(amount*.48+power*.24,self.UFEId=="fe3_sb" and 24 or 9,32) end
    if melee then amount=amount*(knock and 1.12 or 1.08) end
    self:UFERecoil(inst,amount,melee and (knock and .41 or .19) or (knock and .36 or .15),stop)
    if not knock then
        local last=math.max(1,self.UFEClip[1]-1)
        local pose=math.min(5,last*.17)
        self.UFEStart=self.UFEStart-pose/(60*self.UFERate)
        self:SetCycle(pose/last)
    end
    self:UFEFreeze(stop)
end

function ENT:OnKilled(dmg)
    if self.UFEDead then return end
    self.UFEDead=true
    self:AddFlags(FL_NOTARGET)
    if self.UFELink then self:UFECancelLife() end
    local native=roster[self.UFENative or self.UFEId]
    local keep=self.UFEDef.hero and native.hero and not native.allyBeast
    -- A lethal hit can occur halfway through a throw. Finish its original
    -- landing independently, even if the attacker turns away or is removed.
    if self.UFEState=="thrown" and self.UFEPairBase and self.UFEData.root[self.UFEIndex] then
        self.UFELanding={lead=self.UFEPair,base=self.UFEPairBase}
    elseif keep and self.UFEDuet and IsValid(self.UFEPair) then
        local lead=self.UFEPair
        self.UFELanding={move=self.UFEDuet,lead=lead,base=self.UFEPairBase,
            origin=lead:GetPos(),axis=lead:GetForward(),side=lead:GetRight()}
    end
    local down=self.UFELanding or self.UFEState=="fall" or self.UFEState=="thrown" and self:GetCycle()>.94
    self:UFEEndPair(true)
    if self.UFELanding or keep and down then
        self.UFEState="dead"
        self.UFEStart=CurTime()-self:GetCycle()*(self.UFEClip[1]-1)/(60*self.UFERate)
        self:SetPlaybackRate(self.UFEBodyRate)
    else
        self:UFEPlay(self.UFEData.motion.fall,"dead",1.12)
    end
    if self.UFEClip.hasCall and self.UFEIndex==self.UFEData.motion.fall then
        actorSound(self,self.UFEClip.hasCall,81,true)
    else
        self:UFEActionVoice(CurTime(),"dead")
    end
    self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    hook.Run("OnNPCKilled",self,dmg:GetAttacker(),dmg:GetInflictor())
    if keep then
        self.UFETarget,self.UFENear,self.UFELanes=nil,nil,nil
        self.UFEFellAt=CurTime()
        self:SetNWBool("UFECorpse",true)
        self:UFEEffect(20,center(self),1)
        for slot,mat in ipairs(self:GetMaterials()) do
            if mat:match("_1_%d$") then self:SetSubMaterial(slot-1,mat.."_off") end
        end
        self:SetSolid(SOLID_NONE)
        self.loco:SetDesiredSpeed(0)
        self.loco:SetVelocity(vector_origin)
        local left=self.UFEStart+(self.UFEClip[1]-1)/(60*self.UFERate)-CurTime()
        local delay=down and left or math.min(left*.39,.68)
        local force=dmg:GetDamageForce()
        local velocity=force:GetNormalized()*math.min(145*self.UFESize,force:Length()/130)
        timer.Simple(math.max(.015,delay),function()
            if IsValid(self) then self:UFEDropBody(velocity) end
        end)
        return
    end
    local delay=self.UFELanding and math.max(.015,self.UFEStart+(self.UFEClip[1]-1)/(60*self.UFERate)-CurTime()) or math.Clamp(self.UFEClip[1]/67,.52,2.1)
    timer.Simple(delay,function()
        if not IsValid(self) then return end
        self:UFEEffect(8,center(self),1.7)
        self:UFEQuake(self:GetPos(),2,true)
        self:UFEGround(5,self:GetPos(),1.42)
        actorSound(self,self.UFEDef.g=="fer" and 26 or 23,108)
        timer.Simple(.36,function() if IsValid(self) then self:Remove() end end)
    end)
end

function ENT:OnRemove()
    if self.UFELink then self:UFECancelLife() end
    if self.UFEAirborne then self.UFEAirborne.wind:Stop() end
    if IsValid(self.UFEPair) then self:UFEEndPair(true) end
end
end
