-- Clip and cue are in source frames. The form decision belongs to the NPC.
local forms={}
local function groupFor(root,id,at,power,speed)
    local group={id=id,at=at,base=root,power=power,speed=speed}
    forms[root],forms[group.power]=group,group
    if speed then forms[group.speed]=group end
end
local function options(root,id,at,power,speed)
    groupFor(root,id,at,root..power,speed and root..speed)
end
groupFor("asc_tga",12,94,"asc_tgp","asc_tgs")
groupFor("asc_dna",12,94,"asc_dns","asc_dnm")
groupFor("asc_axe",12,94,"asc_acz","asc_lmz")
options("fe3_tiga",473,120,"_p","_s")
options("fe3_dyna",466,110,"_s","_m")
options("fe3_gaia",476,230,"2","_s")
options("fe3_agul",478,90,"2")
options("fe3_cos",478,136,"_e","_f")
options("fe3_jus",465,162,"_c")
options("fer_tiga",7,58,"_p","_s")
options("fer_cos",11,69,"_e","_c")

function forms.choose(self,foe,dist,now)
    local key=self.UFEId
    local group=forms[key]
    if not group or self.UFENative or now<(self.UFENextForm or 0) then return end
    local life=self:Health()/math.max(1,self:GetMaxHealth())
    local enemy=foe:Health()/math.max(1,foe:GetMaxHealth())
    local crisis=enemy-life>.13 and life<.67
    local mobile=foe.UFEAirborne or dist>365*math.max(self.UFESize,foe.UFESize)
        or now-(self.UFERangedHurt or -10)<4 or self.UFEMissed
    if enemy<.18 or not (crisis or (mobile and life<.83) or life<.43) then return end
    local base=group.base
    local target=group.power
    if base=="fe3_gaia" or base=="fe3_cos" then
        if life<.35 or key==group.speed then target=group.speed end
    elseif group.speed then
        target=mobile and group.speed or group.power
        if target==key and crisis and self.UFEFormLife and self.UFEFormLife-life>.22 then
            target=key==group.power and group.speed or group.power
        end
    end
    if target~=key then return target end
end
return forms
