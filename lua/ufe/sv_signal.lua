return function(ENT,roster)
-- Scene 16. The five original tracks share the same 160-frame gesture.
local native={man=194,zof=186,sev=181,jack=189,ace=185}
local brothers={"sev","zof","man","jack","ace","taro"}
local heisei={"tiga","dyna","gaia","agul"}
local cosmos={"cos","jus","lege"}
local teams={tiga=heisei,dyna=heisei,gaia={"agul","tiga","dyna"},agul={"gaia","tiga","dyna"},
    cos=cosmos,jus=cosmos,lege=cosmos,leo={"astra","sev","man"},astra={"leo","sev","man"}}
local aliases={ultra="man",ultraa="man",ultrac="man",ultraj="jack",zofy="zof",gaia2="gaia",agul2="agul",ag2="agul",gaa="gaia",dna="dyna",dnm="dyna",dns="dyna",
    tga="tiga",tgp="tiga",tgs="tiga",jak="jack",tar="taro"}
local function family(d)
    local name=d.n:match("^[^_]+")
    return aliases[name] or name
end

local function occupied(name)
    -- The original NextBot stays bound to the ragdoll until revival or removal.
    local seen={[name]=true}
    for _,a in ipairs(ents.FindByClass("npc_ufe_*")) do
        if a.UFEDef and a.UFEDef.hero and not a.UFENative then seen[family(a.UFEDef)]=true end
    end
    return seen
end

function ENT:UFESignalRoster(foe,now)
    if self.UFEDef.g~="fe3" or not self.UFEDef.hero or self.UFEDef.allyBeast or self.UFENative or self.UFEReinforcement or self.UFESignUsed
        or self.UFEImmune or now<(self.UFENextSign or 0) or now<(foe.UFESignLock or 0) then return end
    local life=self:Health()/math.max(1,self:GetMaxHealth())
    local enemy=foe:Health()/math.max(1,foe:GetMaxHealth())
    if life>.55 or enemy<.28 then return end
    local name=family(self.UFEDef)
    local allies,opponents=0,0
    for _,a in ipairs(ents.FindInSphere(self:GetPos(),1550*self.UFESize)) do
        if a~=self and a.IsUFE and not a.UFEDead and not a.UFEAway and not a.UFEViewing and a:Health()>0 then
            if a.UFEDef.hero then
                allies=allies+1
            else opponents=opponents+1 end
        end
    end
    local gap=enemy-life
    if gap<.16 and opponents<=allies+1 then return end
    local count=enemy>=.83 and gap>=.58 and 3 or gap>=.4 and 2 or 1
    count=math.min(3,math.max(count,opponents-1)-allies)
    if count<1 then return end
    local seen=occupied(name)
    local squad={}
    for _,n in ipairs(teams[name] or brothers) do
        if not seen[n] then squad[#squad+1]="fe3_"..n end
        if #squad==count then break end
    end
    if #squad>0 then return squad end
end

function ENT:UFETrySignal(w,now)
    local squad=self:UFESignalRoster(w.foe,now)
    if not squad then return end
    self.UFENextSign=now+9
    if math.random()>.38+.14*(#squad-1) then return end
    local id=native[self.UFEDef.n] or 900
    local data=self.UFEData
    if id==900 and not data.clips[id] then
        data.clips[id]={160,0,{{100,16,data.idleSounds[1][1],90}}}
    end
    local rate=math.Clamp(110/(60*math.max(.9,w.ends-now-.24)),1.08,1.55)
    if not self:UFEPlay(id,"signal",rate) then return end
    w.frame,w.cost,w.squad=110,0,squad
    self.UFEFollow=w
    return true
end

local function landing(self,def)
    local s=self.UFESize
    local p=self:GetPos()
    local r=def.r*s
    for _,angle in ipairs({132,-132,180,87,-87,55,-55}) do
        local dir=Angle(0,self:GetAngles().y+angle,0):Forward()
        local at=p+dir*(self.UFEDef.r+r+179*s)
        local floor=util.TraceLine({start=at+Vector(0,0,91*s),endpos=at-Vector(0,0,155*s),mask=MASK_NPCSOLID,filter=self})
        if floor.Hit and not floor.StartSolid and floor.HitNormal.z>.72 and not floor.HitSky then
            local feet=floor.HitPos+Vector(0,0,2)
            local fit=util.TraceHull({start=feet,endpos=feet+Vector(0,0,1),mins=Vector(-r,-r,0),maxs=Vector(r,r,def.h*s),mask=MASK_NPCSOLID})
            if not fit.Hit and util.IsInWorld(feet) and not util.TraceLine({start=p+Vector(0,0,self.UFEDef.h*.5),
                endpos=feet+Vector(0,0,def.h*s*.5),mask=MASK_SOLID_BRUSHONLY}).Hit then return feet end
        end
    end
end

function ENT:UFESendSignal(w,now)
    local foe=w.foe
    if not IsValid(foe) or foe.UFEDead or foe:Health()<=0 or now<(foe.UFESignLock or 0) then return end
    self.UFESignUsed=true
    self.UFENextSign,foe.UFESignLock=now+55,now+35
    self:UFECue(783,.46)
    self:UFEEffect(16,self:UFEBone(self.UFEData.handJoint) or self:WorldSpaceCenter(),1)
    local name=family(self.UFEDef)
    local step=math.Rand(.65,1.35)
    local delay=math.Rand(5,10-step*(#w.squad-1))
    for i,planned in ipairs(w.squad) do
        timer.Simple(delay+step*(i-1),function()
            if not IsValid(self) or not self.UFEDef.hero or not IsValid(foe) or foe.UFEDead or foe:Health()<=0 then return end
            if foe.IsUFE and foe.UFEDef.hero then return end
            local seen=occupied(name)
            local key=planned
            if seen[family(roster[key])] then
                key=nil
                for _,n in ipairs(teams[name] or brothers) do
                    if not seen[n] then key="fe3_"..n break end
                end
                if not key then return end
            end
            local at=landing(self,roster[key])
            if not at then return end
            local helper=ents.Create("npc_ufe_"..key)
            if not IsValid(helper) then return end
            local owner=self:GetCreator()
            if not IsValid(owner) and game.SinglePlayer() then owner=player.GetAll()[1] end
            if IsValid(owner) and owner:IsPlayer() then
                helper:SetCreator(owner)
                cleanup.Add(owner,"npcs",helper)
            end
            helper:SetPos(at)
            helper:SetAngles(Angle(0,(foe:GetPos()-at):Angle().y,0))
            helper.UFEReinforcement=true
            helper:Spawn()
            helper:Activate()
            if IsValid(owner) and owner:IsPlayer() then
                local en=owner:GetInfo("ufe_language")=="en"
                local label=en and "Ultra Sign · "..roster[key].en or "奥特签名援军 · "..roster[key].label
                undo.Create("NPC")
                undo.SetPlayer(owner)
                undo.AddEntity(helper)
                undo.SetCustomUndoText((en and "Undone " or "已撤销")..label)
                undo.Finish(label)
            end
            -- A temporary doorway or entrance size must not become a recruit's permanent scale.
            if self.UFECompact then helper.UFECompact={entry=at,size=self.UFECompact.size} end
            if helper.UFESize~=self.UFESize then
                helper.UFESize=self.UFESize
                helper:UFEApplySize()
            end
            helper.UFENextSign=CurTime()+55
            helper.UFETarget=foe
            helper.UFENextSearch=CurTime()+2
            helper:UFECue(784,.42,101)
            helper:UFEEffect(6,helper:WorldSpaceCenter(),1.45)
            helper:UFEGround(5,at,1)
            helper:UFEQuake(at,.81,true)
        end)
    end
end
end
