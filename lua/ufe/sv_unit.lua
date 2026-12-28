-- A support unit can fight alongside an actor without pretending to have
-- the giant's combat rig, hit table or damage scale.
return function(ENT,squad)
local disabled=GetConVar("ai_disabled")
local host=include("ufe/sv_host.lua")
local speed={crew=156,civilian=177,air=1660,invader=1270,beast=135,armor=126,transport=325,ship=170}
local life={crew=100,civilian=65,air=585,invader=500,beast=210,armor=420,transport=155,ship=680}
local up=Vector(0,0,1)
local function active(e)
    return IsValid(e) and not e.UFEDead and not e.UFEAway and not e.UFEViewing and e:Health()>0
end
local function enemy(e,b,assist)
    if not active(b) or b:IsFlagSet(FL_NOTARGET) then return false end
    if e.UFEEscort and b.UFEDriver and b.UFEDriver.pilot==e.UFEEscort.leader then return false end
    if b.UFEUnit then return e.UFEUnit.hero~=b.UFEUnit.hero end
    if b.IsUFE then return b.UFEDef and e.UFEUnit.hero~=b.UFEDef.hero end
    if not (b:IsNPC() or e.UFEEscort and b:IsNextBot() and not b:IsPlayer()) or b:GetClass()=="npc_bullseye" then return false end
    local p=e:GetCreator()
    if not IsValid(p) or not p:IsPlayer() then return false end
    local relation=b.Disposition and b:Disposition(p) or D_NU
    return relation==(e.UFEUnit.hero and D_HT or D_LI) or e.UFEEscort and relation==D_NU
        and (assist or e.UFERival==b and CurTime()<(e.UFERivalUntil or 0))
end
local function play(e,name)
    if e.UFEAction==name then return end
    local id=e:LookupSequence(name)
    if id<0 then return end
    e.UFEAction,e.UFESequence=name,id
    e:ResetSequence(id)
    e:ResetSequenceInfo()
    e:SetCycle(0)
    e:SetPlaybackRate(1)
end

local function afloat(e,point)
    local top=point+up*math.max(400,e.UFEH*3)
    local tr=util.TraceLine({start=top,endpos=point-up*e.UFEH,mask=MASK_WATER,filter=e})
    if not tr.Hit or tr.StartSolid then return end
    local pos=tr.HitPos-up*(e.UFEH*.23)
    if math.abs(pos.z-point.z)>e.UFEH*.65 then return end
    return pos
end

local function sail(e,dir,pace,dt)
    local start=e:GetPos()
    local nextPoint=afloat(e,start+dir*pace*dt)
    if not nextPoint then return end
    local a,b=e:GetCollisionBounds()
    local tr=util.TraceHull({start=start,endpos=nextPoint,mins=a,maxs=b,mask=MASK_NPCSOLID,filter=e})
    if not tr.Hit then e:SetPos(nextPoint) e.UFEVelocity=dir*pace end
end

-- Shot and fly-by pairs from the actual reinforcement banks.
local sounds={}
for id,pair in pairs({
    man={83,84},zof={83,69},sev={112,113},jac={129,130},ace={158,159},
    taro={187,188},leo={210,211},astra={680,681},eity={244,245},tiga={263,264},
    dyna={295,296},gaia={322,323},cos={385,386},jus={408,409},bal={430,431},
    kj={441,442},bem={443,446},dada={505,506},zet={517,518},ganq={565,564}
}) do
    sounds["fe3_"..id.."_engun"]={shot=string.format("fe3/%03d",pair[1]),move=string.format("fe3/%03d",pair[2])}
end
-- Small VTOL slot 69 is its fly-by. Its unassigned shot uses the full-size VTOL.
sounds.fer_bal_ufo=sounds.fe3_bal_engun
sounds.fer_mefi_haika_a,sounds.fer_mefi_haika_b=sounds.fe3_zet_engun,sounds.fe3_kj_engun
sounds.dx_pendr,sounds.dx_ufo=sounds.fe3_dyna_engun,sounds.fe3_zet_engun
sounds.ps04_ufo=sounds.fe3_bal_engun
sounds.ps04_vtol,sounds.ps04_armed=sounds.fe3_man_engun,sounds.fe3_man_engun
sounds.dx_nurse_enban={shot="dx/49600",move="dx/49602"}
sounds.dx_met_enban={shot="dx/50603",move="dx/50602"}
-- cr1..6/info.db pairs the firing cue with the pass that follows it.
for i=1,6 do
    sounds["nx_cr"..i]={shot="units/vs_attack_"..(i<=3 and "030" or i==4 and "040" or "050"),
        move="units/vs_attack_"..(i<=3 and "010" or "020")}
end
sounds.nx_enemy2={hurt="units/nr_pe2_020"}
sounds.nx_enemy3={hurt="units/nr_bug_010"}
sounds.nx_km0={move="units/nr_gunmode_020",shot="units/nr_kmn_040",heavy="units/nr_kmn_030",
    hurt="units/nr_kmn_120",down="units/nr_kmn_130"}
sounds.nx_kmn=sounds.nx_km0
sounds.nx_nag={move="units/nr_gunmode_020",shot="units/nr_kmn_040",heavy="units/nr_kmn_030"}
for _,id in ipairs({"hmy","ren"}) do
    local s="units/dn_"..id.."_"
    sounds["nx_"..id]={move="units/dn_gunmode_020",shot=s.."030",heavy=s.."020",hurt=s.."190",down=s.."150"}
end

local engines={armor="vehicles/apc/apc_firstgear_loop1.wav",transport="vehicles/v8/v8_firstgear_rev_loop1.wav",
    ship="vehicles/airboat/pontoon_fast_water_loop1.wav",rotor="npc/attack_helicopter/aheli_rotor_loop1.wav"}
local function silence(e)
    if e.UFEEngine then e.UFEEngine:Stop() e.UFEEngine=nil end
end

local function motionSound(e,d,now)
    if now<(e.UFENextMotionSound or 0) then return end
    local v=e.UFEVelocity or e.loco:GetVelocity()
    local speed=v:Length()
    local loop=engines[d.rotary and "rotor" or d.kind]
    if loop then
        if speed<18 and not d.rotary then silence(e) return end
        local ratio=math.min(speed/420,1)
        if not e.UFEEngine then
            e.UFEEngine=CreateSound(e,loop)
            e.UFEEngine:SetSoundLevel(d.kind=="transport" and 73 or 82)
            e.UFEEngine:PlayEx(.32,87)
        end
        e.UFEEngine:ChangePitch(82+32*ratio,.18)
        e.UFEEngine:ChangeVolume(.23+.22*ratio,.18)
        e.UFENextMotionSound=now+.13
        return
    end
    if speed<24 or not d.vehicle and not e.loco:IsOnGround() then return end
    local id=e.UFEAudio.move
    if d.flying then
        id=id or (d.hero and "fe3/084" or "fe3/431")
        e.UFENextMotionSound=now+(id=="dx/49602" and 3.6 or 2.1)
        e:EmitSound("ufe/"..id..".wav",78,math.Clamp(88+speed*.023,90,115),.31,CHAN_BODY)
    else
        e.UFENextMotionSound=now+math.Clamp(43/speed,.19,.42)
        local step=id and "ufe/"..id..".wav" or "player/footsteps/concrete"..math.random(1,4)..".wav"
        e:EmitSound(step,65,math.random(97,102),.47,CHAN_BODY)
    end
end

function ENT:OnInjured(damage)
    local now=CurTime()
    if damage:GetDamage()<=0 or self:Health()<=0 or now<(self.UFENextHurtSound or 0) then return end
    local cue=self.UFEAudio.hurt
    self.UFENextHurtSound=now+(cue and 1.35 or .42)
    if self.UFEUnit.machine then
        self:EmitSound("physics/metal/metal_box_impact_hard"..math.random(1,3)..".wav",82,86,.54,CHAN_ITEM)
    else
        self:EmitSound("ufe/"..(cue or "contact/strike")..".wav",74,100,cue and .66 or .34,CHAN_VOICE)
    end
end

function ENT:Initialize()
    local d=self.UFEUnit
    self.UFEAudio=sounds[self:GetClass():sub(10)] or {}
    self:CallOnRemove("ufe_engine",silence)
    self:SetModel(d.model)
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionGroup(COLLISION_GROUP_NPC)
    if d.machine then self:SetBloodColor(DONT_BLEED) end
    self:SetHealth(life[d.kind])
    self:SetMaxHealth(self:Health())
    local a,b=d.bounds[1],d.bounds[2]
    self.UFEH=math.max(12,b[3]-a[3])
    self.UFER=d.vehicle and math.max(15,math.min(b[1]-a[1],b[2]-a[2])*.4)
        or d.kind=="beast" and 27 or 14
    local r=self.UFER
    self:SetCollisionBounds(Vector(-r,-r,0),Vector(r,r,self.UFEH))
    self.loco:SetAcceleration(d.mount and 93 or 760)
    self.loco:SetDeceleration(d.mount and 195 or 1050)
    self.loco:SetStepHeight(18)
    if d.kind=="ship" then
        local pos=afloat(self,self:GetPos())
        if pos then self:SetPos(pos) else self:DropToFloor() end
    end
    if d.flying or d.kind=="ship" then
        self.loco:SetGravity(0)
        self.loco:SetStepHeight(0)
        self.loco:SetDesiredSpeed(0)
        self.loco:SetVelocity(vector_origin)
        self:SetMoveType(MOVETYPE_NONE)
    end
    self.UFEReady=0
    self.UFEHome=self:GetPos()
    play(self,"idle")
end

function ENT:UFEEdit(v,current)
    local maximum=v and v.hp or life[self.UFEUnit.kind]
    local ratio=self:Health()/self:GetMaxHealth()
    self:SetMaxHealth(maximum)
    self:SetHealth(math.Clamp(current or math.Round(maximum*ratio),1,maximum))
    self.UFEPersonal=v
    self.UFERegenCarry=0
    self:UFESquadChanged(true)
end

function ENT:UFESquadChanged(edit)
    local v=self.UFEPersonal
    -- Never change another copy of this class, or its default team.
    if self.UFEOriginalHero==nil then
        self.UFEOriginalHero=self.UFEUnit.hero
        self.UFEUnit=table.Copy(self.UFEUnit)
    end
    local side=v and v.side or 0
    local hero=self.UFEEscort~=nil or side==1 or side==0 and self.UFEOriginalHero
    if hero~=self.UFEUnit.hero or not edit then
        self.UFEUnit.hero=hero
        self.UFEEnemy,self.UFEWind,self.UFEScan=nil,nil,0
        play(self,"idle")
    end
end

hook.Add("EntityTakeDamage","ufe_support_guard",function(e,dmg)
    local d=e.UFEUnit
    if not d then return end
    -- Block ordinary rounds before the NextBot can bleed or play a hit sound.
    if d.machine and (dmg:IsBulletDamage() or dmg:IsDamageType(DMG_BUCKSHOT))
        and not dmg:IsDamageType(bit.bor(DMG_BLAST,DMG_ENERGYBEAM,DMG_AIRBOAT,DMG_DISSOLVE)) then
        dmg:SetDamage(0)
        return true
    end
    if not e.UFEPersonal then return end
    if e.UFEPersonal.immune or e.UFEPersonal.taken==0 then return true end
    dmg:ScaleDamage(e.UFEPersonal.taken/100)
end)

local function shotRange(d,b)
    if d.bite then return (b.IsUFE and b.UFEDef.r or 22)+80 end
    if d.flying then return 6000 end
    if d.kind=="armor" then return 4800 end
    if d.kind=="crew" then return 2850 end
    return 776
end

local function priority(self,b,old,dist,assigned)
    if not assigned then return 0 end
    local base=dist<=shotRange(self.UFEUnit,b) and 0 or 5
    local answering=b.UFEEnemy==self or b.UFETarget==self
    if b==old and (answering or not assigned[b]) then return base end
    if answering then return base+1 end
    if not assigned[b] then return base+2 end
    return base+(b==old and 3 or 4)
end

function ENT:UFEPick(now,aim)
    local pos=self:WorldSpaceCenter()
    local range=self.UFEUnit.flying and 6900 or self.UFEUnit.mount and 5450 or 3400
    local old=self.UFEEnemy
    if now<(self.UFEScan or 0) and (not old or enemy(self,old)) then return old end
    self.UFEScan=now+(aim and .12 or .34)
    local nearby=ents.FindInSphere(pos,range)
    local target,best,rank,assigned
    if not aim and not self.UFEUnit.passive then
        assigned={}
        for _,a in ipairs(nearby) do
            if a~=self and a.UFEUnit and a.UFEUnit.hero==self.UFEUnit.hero and not a.UFEUnit.passive
                and a.UFEEnemy and active(a) then assigned[a.UFEEnemy]=true end
        end
    end
    for _,b in ipairs(nearby) do
        if b~=self and (b.IsUFE or b.UFEUnit or b:IsNPC()) and enemy(self,b) then
            local delta=b:WorldSpaceCenter()-pos
            local dot=aim and aim:Dot(delta:GetNormalized()) or 1
            local dist=delta:Length()
            local order=priority(self,b,old,dist,assigned)
            local score=dist+(1-dot)*range*2
            if b==old then score=score*.79 end
            if dot>.88 and (not rank or order<rank or order==rank and score<best)
                and not util.TraceLine({start=pos,endpos=pos+delta,mask=MASK_SHOT,filter={self,b}}).Hit then
                target,best,rank=b,score,order
            end
        end
    end
    if old~=target then self.UFEBreakOff,self.UFEWeak=nil,nil end
    self.UFEEnemy=target
    return target
end

local function hit(e,tr,dir,heavy)
    local d=e.UFEUnit
    local bite=d.bite
    local b=tr.Entity
    if not enemy(e,b) then return end
    local dmg=DamageInfo()
    local base=d.kind=="armor" and 68 or d.flying and 42 or bite and 22 or 15
    if b.IsUFE and d.kind~="crew" then base=b.UFEDef.hp*(d.kind=="armor" and .019 or d.flying and .012 or bite and .009 or .0045) end
    local v=e.UFEPersonal
    local scale=v and v.damage*(heavy and v.skill or v.melee)/10000 or 1
    if scale==0 then return end
    dmg:SetDamage(math.max(1,base*(heavy and 2.6 or 1))*scale)
    dmg:SetAttacker(e)
    dmg:SetInflictor(e)
    dmg:SetDamageType(bite and DMG_SLASH or (d.kind=="armor" or d.kind=="crew" and heavy) and DMG_BLAST or d.kind=="crew" and DMG_BULLET or DMG_ENERGYBEAM)
    dmg:SetDamagePosition(tr.HitPos)
    dmg:SetDamageForce(dir*base*4)
    local before=b:Health()
    b:TakeDamageInfo(dmg)
    if IsValid(b) then return b,before-b:Health() end
end

-- This model's barrel points up even in its rest pose. Aim about the
-- turret ring, then the trunnion. Both the shell and flash use this bore.
local function cannonAim(e,foe,aim,lock)
    local d=e.UFEUnit
    local ring,hinge,z=unpack(d.mount)
    local center=e:LocalToWorld(Vector(ring,0,z))
    local rest=Vector(d.muzzle[1]-hinge,0,d.muzzle[3]-z)
    local target=enemy(e,foe) and foe:WorldSpaceCenter()
    if aim and target and aim:Dot((target-center):GetNormalized())<.86 then target=nil end
    local yaw=target and (target-center):Angle().y or aim and aim:Angle().y or e:GetAngles().y
    local pivot=center+Angle(0,yaw,0):Forward()*(hinge-ring)
    local pitch=math.NormalizeAngle(rest:Angle().p)
    local angle=target and (target-pivot):Angle() or aim and aim:Angle() or Angle(pitch,yaw,0)
    angle.p=math.Clamp(math.NormalizeAngle(angle.p),-80,20)
    local turn=math.AngleDifference(yaw,e:GetAngles().y)
    if lock or not e.UFETurret or math.abs(turn-e.UFETurret)>.5 then
        e:ManipulateBoneAngles(e:LookupBone("part_001"),Angle(0,turn,0))
        e.UFETurret=turn
    end
    if lock or not e.UFEPitch or math.abs(angle.p-e.UFEPitch)>.5 then
        e:ManipulateBoneAngles(e:LookupBone("part_002"),Angle(angle.p-pitch,0,0))
        e.UFEPitch=angle.p
    end
    local dir=Angle(angle.p,yaw,0):Forward()
    return pivot,pivot+dir*rest:Length(),dir
end

local function impact(e,tr,dir,heavy)
    if tr.HitSky then return end
    local fx=EffectData()
    fx:SetEntity(e)
    fx:SetOrigin(tr.HitPos)
    fx:SetNormal(tr.HitNormal)
    fx:SetScale(heavy and 1.32 or 1)
    util.Effect("ufe_cannon_hit",fx,true,true)
    sound.Play("ambient/explosions/explode_4.wav",tr.HitPos,91,heavy and 84 or 99,.72)
    hit(e,tr,dir,heavy)
end

-- The longest shot finishes before the gun can fire again. Sweep each
-- elapsed segment so a moving target can evade it or cover can intercept.
local function advanceShell(e,now)
    local s=e.UFEShell
    local t=math.min((now-s.start)/s.time,1)
    local p=LerpVector(t,s.from,s.to)
    local tr=util.TraceLine({start=s.last,endpos=p,mask=MASK_SHOT,filter=e})
    s.last=p
    if tr.Hit or t>=1 then e.UFEShell=nil end
    if tr.Hit then impact(e,tr,s.dir,s.heavy) end
end

local function fireCannon(e,foe,aim,heavy)
    local pivot,tip,dir=cannonAim(e,foe,aim,true)
    local tr=util.TraceLine({start=e:WorldSpaceCenter(),endpos=pivot,mask=MASK_SHOT,filter=e})
    if tr.Hit and tr.Entity~=foe then return end
    if not tr.Hit then tr=util.TraceLine({start=pivot,endpos=tip,mask=MASK_SHOT,filter=e}) end
    if tr.Hit then
        if not enemy(e,tr.Entity) then return end
        tip=tr.HitPos
    end
    local time=1.06
    local endpos=tip+dir*5300
    local fx=EffectData()
    fx:SetEntity(e)
    fx:SetOrigin(tip)
    fx:SetStart(endpos)
    fx:SetMagnitude(time*100)
    fx:SetScale(heavy and 1.32 or 1)
    util.Effect("ufe_cannon",fx,true,true)
    play(e,"fire")
    e:EmitSound("weapons/mortar/mortar_explode1.wav",98,heavy and 86 or 103,.79,CHAN_WEAPON)
    if tr.Hit then impact(e,tr,dir,heavy) return end
    e.UFEShell={start=CurTime(),time=time,from=tip,last=tip,to=endpos,dir=dir,heavy=heavy}
end

local function strike(e,foe,aim,heavy)
    local d=e.UFEUnit
    if d.mount then fireCannon(e,foe,aim,heavy) return end
    local bite=d.bite
    local origin=e:GetPos()+up*(e.UFEH*.7)
    if d.muzzle and not bite then
        local tip=e:LocalToWorld(Vector(unpack(d.muzzle)))
        local block=util.TraceLine({start=origin,endpos=tip,mask=MASK_SHOT,filter=e})
        if block.Hit and block.Entity~=foe then return end
        origin=block.Hit and origin or tip
    end
    local dir=aim
    if enemy(e,foe) then
        dir=(foe:WorldSpaceCenter()-origin):GetNormalized()
        if aim and aim:Dot(dir)<.86 then dir=aim end
    end
    if not dir then return end
    local len=bite and (d.flying and 135 or 110) or d.flying and 6500 or 3150
    local tr=util.TraceLine({start=origin,endpos=origin+dir*len,mask=MASK_SHOT,filter=e})
    if not bite then
        local fx=EffectData()
        fx:SetEntity(e)
        fx:SetStart(origin)
        fx:SetOrigin(tr.HitPos)
        local kind=d.kind=="crew" and 1 or d.hero and 2 or 3
        fx:SetFlags(kind)
        fx:SetScale((kind==1 and 1.4 or 4)*(heavy and 1.55 or 1))
        util.Effect("ufe_support_shot",fx,true,true)
        if d.vehicle then
            e.UFEKick=CurTime()
            e.UFERecoilAngle=heavy and 4.5 or 2.4
            if tr.Hit and not tr.HitSky then
                fx:SetNormal(tr.HitNormal)
                fx:SetMagnitude(3)
                fx:SetRadius(14)
                util.Effect("Sparks",fx,true,true)
            end
        end
        local shot=heavy and e.UFEAudio.heavy or e.UFEAudio.shot
        local path=shot and "ufe/"..shot..".wav"
            or (heavy and "ufe/fe3/112.wav" or "ufe/fe3/083.wav")
        e:EmitSound(path,d.flying and 92 or 75,shot and 100 or heavy and 89 or 116,.66,CHAN_WEAPON)
    else e:EmitSound("ufe/contact/strike.wav",73,90,.54,CHAN_WEAPON) end
    return hit(e,tr,dir,heavy)
end

local function pilot(e,d)
    local function held(k) return bit.band(d.buttons,k)~=0 and 1 or 0 end
    local face=Angle(0,d.yaw,0)
    local dir=face:Forward()*(held(IN_FORWARD)-held(IN_BACK))+face:Right()*(held(IN_MOVERIGHT)-held(IN_MOVELEFT))
    if e.UFEUnit.flying then dir.z=held(IN_JUMP)-held(IN_DUCK) end
    local heavy=held(IN_ATTACK2)==1 or held(IN_USE)==1
    local aim=Angle(d.pitch or 0,d.yaw,0):Forward()
    return dir,face,held(IN_SPEED)==1,held(IN_ATTACK)==1 or heavy,heavy,aim
end

-- The level may have no navmesh. Recheck the whole escape lane ahead of
-- the next few steps, including the floor and other fleeing civilians.
local function escape(e,now)
    if now<(e.UFERouteAt or 0) then return e.UFERoute end
    e.UFERouteAt=now+.22
    local pos=e:GetPos()
    local best,threat,away
    local crowd=Vector()
    for _,b in ipairs(ents.FindInSphere(pos,7200)) do
        if b~=e and (b.IsUFE or b.UFEUnit or b:IsNPC()) then
            local delta=pos-b:GetPos()
            delta.z=0
            local dist=delta:Length()
            if b.UFEUnit and b.UFEUnit.kind=="civilian" and dist<146 then
                crowd=crowd+delta:GetNormalized()*(1-dist/146)
            elseif enemy(e,b) then
                local safe=b.IsUFE and math.min(7000,3750+b.UFEDef.h*2)
                    or b.UFEUnit and b.UFEUnit.flying and 6650 or 3300
                local risk=dist/safe
                if risk<(b==e.UFEEnemy and 1 or .83) and (not best or risk<best)
                    and not util.TraceLine({start=e:WorldSpaceCenter(),endpos=b:WorldSpaceCenter(),mask=MASK_SOLID_BRUSHONLY}).Hit then
                    best,threat,away=risk,b,dist>1 and delta/dist or e:GetForward()
                end
            end
        end
    end
    if threat then
        e.UFEEnemy,e.UFEExit,e.UFEShelterAt=threat,away,now+2
    elseif not active(e.UFEEnemy) or now>=(e.UFEShelterAt or 0) then
        e.UFEEnemy,e.UFERoute=nil,nil
        return
    end
    -- Keep going briefly when a corner breaks sight. Pick a consistent
    -- side around obstructions instead of oscillating against the wall.
    local side=e:EntIndex()%2==0 and 1 or -1
    local aim=(e.UFEExit+crowd*.55):Angle().y+side*9
    local a,b=e:GetCollisionBounds()
    local score,route
    for _,turn in ipairs({0,38,-38,70,-70,95,-95,133,-133,180}) do
        local dir=Angle(0,aim+side*turn,0):Forward()
        local tr=util.TraceHull({start=pos,endpos=pos+dir*152,mins=a+up*17,maxs=b,filter=e,mask=MASK_NPCSOLID})
        if tr.Fraction>.44 then
            local step=pos+dir*math.min(104,tr.Fraction*145)
            local ground=util.TraceLine({start=step+up*24,endpos=step-up*58,filter=e,mask=MASK_NPCSOLID})
            local value=tr.Fraction+dir:Dot(e.UFEExit)*.38+(e.UFERoute and dir:Dot(e.UFERoute)*.32 or 0)
            if ground.Hit and ground.HitNormal.z>.55 and (not score or value>score) then
                route,score=dir,value
                if turn==0 and tr.Fraction==1 then break end
            end
        end
    end
    e.UFERoute=route
    return route
end

-- Seek enough clearance to bank and shoot, even when spawned on the ground.
-- The swept hull in fly() still limits ascent indoors.
local function cruise(e)
    local now=CurTime()
    if now>=(e.UFEAltAt or 0) then
        e.UFEAltAt=now+.3
        local p=e:GetPos()
        local ground=util.TraceLine({start=p+up*4,endpos=p-up*2600,mask=MASK_SOLID_BRUSHONLY})
        local clearance=e.UFEUnit.rotary and 710 or math.max(1120,e.UFEH*4.5)
        e.UFEAltitude=math.max(e.UFEHome.z,(ground.Hit and ground.HitPos.z or e.UFEHome.z)+clearance)
    end
    return e.UFEAltitude
end

local function airCourse(e,foe,toward,dist)
    local d=e.UFEUnit
    local band=math.max(2350,e.UFER*8,foe.IsUFE and foe.UFEDef.r+1500 or 0)
    local face=toward:Angle()
    local dir
    if d.kind=="air" then
        -- Fixed wings bank out of an attack run, then turn back at range.
        if dist<band then e.UFEBreakOff=true
        elseif dist>band+1730 then e.UFEBreakOff=nil end
        if e.UFEBreakOff then face.y=face.y+(e:EntIndex()%2==0 and 131 or -131) end
        dir=e:GetForward()
        dir.z=0
        dir:Normalize()
    else
        -- Saucers can aim inwards while moving sideways.
        local side=e:EntIndex()%2==0 and .62 or -.62
        dir=toward*math.Clamp((dist-band)/630,-1,1)+face:Right()*side
    end
    local altitude=math.max(cruise(e),foe:WorldSpaceCenter().z+460)
    dir.z=math.Clamp((altitude-e:GetPos().z)*.0028,-.6,1.1)
    local range=foe:WorldSpaceCenter()-e:WorldSpaceCenter()
    face.p=math.Clamp(math.NormalizeAngle(range:Angle().p),-28,32)
    if e.UFEBreakOff then face.p=-8 end
    return dir,face,false,not e.UFEBreakOff and range:Length()<=shotRange(d,foe)
end

local function course(e,foe)
    local d=e.UFEUnit
    local delta=foe:WorldSpaceCenter()-e:WorldSpaceCenter()
    local dist=delta:Length2D()
    delta.z=0
    local toward=delta:GetNormalized()
    if d.passive then
        if dist<math.max(1200,(foe.IsUFE and foe.UFEDef.r or 0)+860) then
            local away=dist>1 and -toward or e:GetForward()
            if d.flying then away.z=math.Clamp((foe:WorldSpaceCenter().z+265-e:GetPos().z)*.004,-.4,.8) end
            return away,Angle(0,away:Angle().y,0),true,false
        end
        return vector_origin,e:GetAngles(),false,false
    end
    if d.flying and d.bite then
        local dir=(foe:WorldSpaceCenter()-e:WorldSpaceCenter()):GetNormalized()
        return dir,Angle(0,toward:Angle().y,0),false,dist<=shotRange(d,foe)
    end
    if d.flying then return airCourse(e,foe,toward,dist) end
    local reach=shotRange(d,foe)
    if d.bite then return dist>reach-16 and toward or vector_origin,toward:Angle(),dist>1100,dist<=reach end
    local range=e:WorldSpaceCenter():Distance(foe:WorldSpaceCenter())
    local stand=d.mount and 3520 or 1980
    local close=d.mount and 890 or 660
    local dir=range>stand and toward or dist<close and -toward or vector_origin
    return dir,toward:Angle(),not d.mount and dist>reach,range<=reach
end

local function fly(e,dir,pace,dt)
    local v=e.UFEVelocity or vector_origin
    local pos=e:GetPos()
    local a,b=e:GetCollisionBounds()
    local function clear(d)
        local t=util.TraceHull({start=pos,endpos=pos+d,mins=a+up*2,maxs=b,filter=e,mask=MASK_NPCSOLID})
        return t.Fraction,t.HitNormal,t.Entity
    end
    local fraction,normal,block=clear(dir*math.max(110,pace*.5))
    if fraction<1 and not (e.UFEUnit.bite and block==e.UFEEnemy) then
        dir=dir-normal*math.min(0,dir:Dot(normal))
        if not e.UFEDriver and block~=e.UFEEnemy and math.abs(normal.z)<.55 and clear(up*200)>.95 then dir.z=1 end
    end
    if dir:Length()>1 then dir:Normalize() end
    -- A grounded NextBot cancels vertical locomotor velocity even at zero gravity.
    -- Sweep the banked craft through its actual displacement before moving it.
    v=LerpVector(math.min(1,dt*5),v,dir*pace)
    local reach,wall=clear(v*dt)
    e.loco:SetVelocity(vector_origin)
    if reach>0 then e:SetPos(pos+v*dt*reach) end
    e.UFEVelocity=reach==1 and v or v-wall*math.min(0,v:Dot(wall))
end

function ENT:UFEMove(dir,face,boost)
    local d=self.UFEUnit
    local now=CurTime()
    local dt=math.min(.1,now-(self.UFELastMove or now-FrameTime()))
    self.UFELastMove=now
    local moving=dir:LengthSqr()>.01
    local v=self.UFEPersonal
    local base=d.rotary and 840 or d.flying and not d.machine and 625 or speed[d.kind]
    local pace=base*(boost and (d.mount and 1.2 or 1.55) or 1)*(v and v.speed/100 or 1)
    if v and v.regen>0 and self:Health()<self:GetMaxHealth() then
        local amount=self.UFERegenCarry+dt*self:GetMaxHealth()*v.regen/1000
        self.UFERegenCarry=amount%1
        if amount>=1 then self:SetHealth(math.min(self:GetMaxHealth(),self:Health()+math.floor(amount))) end
    end
    if d.vehicle and not d.flying and moving then
        local heading=dir:Angle()
        local reverse=(self.UFEDriver or d.mount) and dir:Dot(face:Forward())<-.5
        if reverse then heading.y=heading.y+180 pace=pace*.53 end
        face.y=heading.y
        dir=self:GetForward()*(reverse and -1 or 1)
        pace=pace*math.Clamp(1-math.abs(math.AngleDifference(face.y,self:GetAngles().y))/95,0,1)
    end
    if d.kind=="ship" then
        self.UFEVelocity=vector_origin
        sail(self,dir,pace,dt)
    elseif d.flying then
        fly(self,dir,pace,dt)
        local lean=math.Clamp(-self:GetRight():Dot(self.UFEVelocity)*.018,-20,20)
        face.r=math.ApproachAngle(self:GetAngles().r,lean,dt*75)
    elseif moving then
        dir:Normalize()
        local pos=self:GetPos()
        local a,b=self:GetCollisionBounds()
        local function clear(v)
            return util.TraceHull({start=pos,endpos=pos+v*58,mins=a+up*17,maxs=b,filter=self,mask=MASK_NPCSOLID}).Fraction
        end
        if not self.UFEDriver and d.kind~="civilian" and clear(dir)<.76 then
            local right=dir:Angle():Right()
            dir=clear(right)>=clear(-right) and right or -right
            if d.vehicle then face.y=dir:Angle().y pace=0 end
        end
        self.loco:SetDesiredSpeed(pace)
        self.loco:Approach(pos+dir*75,1)
        if self.loco:IsStuck() then self.loco:ClearStuck() end
    else self.loco:SetDesiredSpeed(0) end
    if d.flying then face.p=math.ApproachAngle(self:GetAngles().p,face.p,dt*62) end
    face.y=math.ApproachAngle(self:GetAngles().y,face.y,dt*(d.flying and 115 or d.mount and 48 or d.vehicle and 86 or 440))
    if self.UFEKick then
        local t=(now-self.UFEKick)/.22
        if t<1 then face.p=face.p-self.UFERecoilAngle*math.sin(t*math.pi)
        else self.UFEKick=nil end
    end
    self:SetAngles(face)
    if moving or self.UFEEngine or d.rotary then motionSound(self,d,now) end
    if not self.UFEWind then
        play(self,(d.rotary or moving and d.flying) and "fly" or moving and not d.vehicle and "run" or "idle")
        if self.UFEAction=="run" then self:SetPlaybackRate(math.Clamp(self.loco:GetVelocity():Length2D()/speed[d.kind],.3,1.55)) end
    end
end

-- The sandbox may have no navmesh. Stay near the spawn point and steer
-- toward a clear heading. The locomotor or the swept flight hull moves us.
local function patrol(e,d,now)
    local pos=e:GetPos()
    if now>=(e.UFETravelAt or 0) then
        local home=e.UFEHome-pos
        local far=home:Length2D()>(d.flying and 4600 or 1150)
        local yaw=far and home:Angle().y or e:GetAngles().y+math.Rand(-36,36)
        local length=d.flying and 760 or d.kind=="ship" and 320 or math.max(220,e.UFER*3)
        local a,b=e:GetCollisionBounds()
        local turn=e:EntIndex()%2==0 and 1 or -1
        local best=-1
        for _,degrees in ipairs({0,42,-42,85,-85,145,-145,180}) do
            local angle=yaw+turn*degrees
            local aim=pos+Angle(0,angle,0):Forward()*length
            local tr=util.TraceHull({start=pos,endpos=aim,mins=a+up*17,maxs=b,mask=MASK_NPCSOLID,filter=e})
            local reach=tr.Fraction
            if d.kind=="ship" then
                if not afloat(e,aim) then reach=0 end
            elseif not d.flying and not util.TraceLine({start=aim+up*18,endpos=aim-up*45,mask=MASK_NPCSOLID,filter=e}).Hit then
                reach=0
            end
            if reach>best then best,e.UFEHeading=reach,angle end
            if reach>.98 then break end
        end
        e.UFETravelAt=now+(best>.75 and math.Rand(.87,1.5) or .32)
    end
    local face=Angle(0,e.UFEHeading,0)
    local dir=face:Forward()
    if d.flying then
        dir.z=math.Clamp((cruise(e)-pos.z)*.003,-.5,1)
        dir=dir*.84
    end
    return dir,face
end

function ENT:UFESupportStep()
    if self.UFEStudioStill then return end
    local now=CurTime()
    local d,driver=self.UFEUnit,self.UFEDriver
    if self.UFEShell then advanceShell(self,now) end
    if driver or disabled:GetBool() then
        self.UFEWeak=nil
        self.UFERouteAt,self.UFERoute,self.UFEShelterAt=nil,nil,nil
        if self.UFEWind then self.UFEWind.form=nil end
        if self.UFEChanging then host.cancel(self) play(self,"idle") end
    end
    if disabled:GetBool() and not driver then
        silence(self)
        self.loco:SetDesiredSpeed(0)
        self.UFEWind,self.UFEEnemy,self.UFEVelocity,self.UFEBreakOff=nil,nil,nil,nil
        self.loco:SetVelocity(vector_origin)
        play(self,"idle")
        return
    end
    if self.UFEChanging then
        if host.change(self,now) then return end
        play(self,"idle")
    end
    if self.UFERestUntil then
        if now>=self.UFERestUntil or driver then self.UFERestUntil=nil
        else
            if now>=(self.UFENextRecover or 0) then
                self:SetHealth(math.min(self:GetMaxHealth(),self:Health()+math.ceil(self:GetMaxHealth()/12)))
                self.UFENextRecover=now+1
            end
            return
        end
    end
    local dir,face,boost,shoot,heavy,aim=Vector(),Angle(0,self:GetAngles().y,0)
    local foe
    if driver then
        dir,face,boost,shoot,heavy,aim=pilot(self,driver)
        if shoot then foe=self:UFEPick(now,aim) end
    elseif self.UFEEscort and self.UFEEscort.hold then
        self.UFEVelocity=nil
    elseif d.kind=="civilian" then
        local route=escape(self,now)
        if route then dir,face,boost=route,route:Angle(),true
        elseif self.UFEEscort then dir,face,boost=squad.unit(self) end
    else
        foe=self:UFEPick(now)
        if self.UFEEscort then
            foe=squad.focus(self,foe,now,enemy)
            self.UFEEnemy=foe
        end
        if foe then
            dir,face,boost,shoot=course(self,foe)
            if shoot and not d.mount and math.abs(math.AngleDifference(face.y,self:GetAngles().y))>24 then shoot=false end
        end
        if self.UFEEscort and not foe then
            dir,face,boost=squad.unit(self)
        elseif d.vehicle and (not foe or d.passive and dir:IsZero()) then
            dir,face=patrol(self,d,now)
        end
    end
    local w=self.UFEWind
    if d.mount and not (w and w.fired) then cannonAim(self,foe,aim) end
    if w then
        if not w.fired and now>=w.fire then
            w.fired=true
            local b,loss=strike(self,w.target,w.aim,w.heavy)
            if d.kind=="crew" then
                w.form=host.hit(self,b,loss,now)
                w.foe=b
            end
        end
        if now>=w.recover then
            self.UFEWind=nil
            if w.form and not driver and enemy(self,w.foe) and host.room(self,w.foe,w.form) then
                play(self,"change")
                self:SetBodygroup(1,1)
                self.UFEChanging={form=w.form,foe=w.foe,ready=now+self:SequenceDuration()}
                self.loco:SetDesiredSpeed(0)
                self.loco:SetVelocity(vector_origin)
                return
            end
            play(self,"idle")
        end
    elseif shoot and not d.passive and now>=self.UFEReady then
        local delay=d.vehicle and .045 or d.kind=="beast" and .22 or d.fireFrame/30
        local gap=d.flying and .82 or d.kind=="armor" and 1.75 or .92
        self.UFEReady=now+gap*(heavy and 1.8 or 1)
        self.UFEWind={aim=aim,target=foe,heavy=heavy,fire=now+delay,recover=now+delay+.22}
        if not d.vehicle then
            play(self,"fire")
            if d.kind=="crew" then
                self.UFEWind.recover=now+self:SequenceDuration()
                self.UFEReady=math.max(self.UFEReady,self.UFEWind.recover+.06)
            end
        end
    end
    if self.UFEWind and not d.flying then
        dir=vector_origin
        if d.mount then face.y=self:GetAngles().y end
    end
    self:UFEMove(dir,face,boost)
end

function ENT:RunBehaviour()
    while not self.UFEDead do
        self:UFESupportStep()
        coroutine.yield()
    end
end

function ENT:BodyUpdate()
    if self.UFESequence and self:GetSequence()~=self.UFESequence then
        local cycle,rate=self:GetCycle(),self:GetPlaybackRate()
        self:ResetSequence(self.UFESequence)
        self:SetCycle(cycle)
        self:SetPlaybackRate(rate)
    end
    self:FrameAdvance()
end

local function dropPerson(e,damage)
    local body=ents.Create("prop_ragdoll")
    if not IsValid(body) then return end
    body:SetModel("models/ufe/bodies/"..e:GetClass():sub(10)..".mdl")
    body:SetPos(e:GetPos())
    body:SetAngles(e:GetAngles())
    body:Spawn()
    body:Activate()
    body:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    local force=damage:GetDamageForce()
    local v=e.loco:GetVelocity()+force:GetNormalized()*math.min(218,force:Length()/72)
    for i=0,body:GetPhysicsObjectCount()-1 do
        local obj=body:GetPhysicsObjectNum(i)
        local bone=e:LookupBone(body:GetBoneName(body:TranslatePhysBoneToBone(i)))
        local m=bone and e:GetBoneMatrix(bone)
        if m then
            obj:SetAngles(m:GetAngles())
            obj:SetPos(m:GetTranslation())
            obj:SetVelocity(v)
            obj:Wake()
        end
    end
    local owner=e:GetCreator()
    if IsValid(owner) and owner:IsPlayer() then
        body:SetCreator(owner)
        cleanup.Add(owner,"ufe_bodies",body)
    end
    -- Keep the original spawn's place in the Sandbox undo stack.
    undo.ReplaceEntity(e,body)
    cleanup.ReplaceEntity(e,body)
    hook.Run("UFEBodyLanded",body)
end

local function wreck(e)
    local pos,d=e:WorldSpaceCenter(),e.UFEUnit
    local size=math.Clamp(d.r/142,.82,2.15)
    local water=e:WaterLevel()>0 or bit.band(util.PointContents(e:GetPos()+up*3),MASK_WATER)~=0
    local air=d.flying and not util.TraceLine({start=e:GetPos()+up*4,endpos=e:GetPos()-up*94,filter=e,mask=MASK_SOLID_BRUSHONLY}).Hit
    local fx=EffectData()
    fx:SetOrigin(pos)
    fx:SetStart(e.UFEVelocity or e.loco:GetVelocity())
    fx:SetScale(size)
    fx:SetFlags(water and 3 or air and 2 or 1)
    util.Effect("ufe_vehicle_blast",fx,true,true)
    local sample=d.g=="nx" and "units/nr_gunmode_080" or d.kind=="transport" and "fe3/008"
        or d.mount and "fe3/000" or water and "fe3/004" or "fe3/003"
    sound.Play("ufe/"..sample..".wav",pos,98,math.Clamp(112-12*size,84,104),.92)
    hook.Run("UFEVehicleBlast",e,pos,size*1.55,true)
end

function ENT:OnKilled(damage)
    if self.UFEDead then return end
    self.UFEDead=true
    if self.UFEAudio.down then sound.Play("ufe/"..self.UFEAudio.down..".wav",self:WorldSpaceCenter(),76,100,.68) end
    hook.Run("OnNPCKilled",self,damage:GetAttacker(),damage:GetInflictor())
    if self.UFEUnit.kind=="crew" or self.UFEUnit.kind=="civilian" then
        dropPerson(self,damage)
    elseif self.UFEUnit.machine then
        wreck(self)
    end
    self:Remove()
end
end
