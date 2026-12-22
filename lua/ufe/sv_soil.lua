local soil={}

-- Only a knockdown or a throw may leave a mark. The same animation can
-- report both an impact sound and an end-of-fall event.
function soil.mark(e)
    -- Zorlim's collision base is on the map, but even its lowest reaction
    -- leaves the entire model suspended over it.
    if e.UFEViewing or e.UFEId=="fe3_zol" or (e.UFEWaterDepth or 0)>0 then return end
    local id=e:GetUFEActionSerial()
    local d=e.UFESoil
    if d and d.action==id then return end
    local p,s=e:GetPos(),e.UFESize
    local tr=util.TraceLine({start=p+Vector(0,0,14*s),endpos=p-Vector(0,0,21*s),mask=MASK_SOLID,filter=e})
    if not tr.Hit or tr.StartSolid or tr.HitSky or tr.HitNormal.z<.46 then return end
    if tr.Entity and IsValid(tr.Entity) and (tr.Entity:IsNPC() or tr.Entity:IsNextBot() or tr.Entity:IsPlayer()) then return end
    local now=CurTime()
    d=d or {amount=0}
    d.amount=math.min(4,d.amount+1)
    d.action,d.last,d.rest,d.rate=id,now,nil,nil
    e.UFESoil=d
    e:SetNWInt("UFESoilMat",tr.MatType)
    e:SetNWFloat("UFESoilAt",now)
    e:SetNWInt("UFEGrain",e:GetNWInt("UFEGrain",0)+1)
    e:SetNWFloat("UFEDirt",d.amount)
end

function soil.tick(e,now,fighting)
    local d=e.UFESoil
    if now-d.last<.1 then return end
    local dt=now-d.last
    d.last=now
    if fighting then d.rest=nil else d.rest=d.rest or now end
    local wet=(e.UFEWaterDepth or 0)>0
    if wet then
        d.rest=nil
        d.rate=math.max(d.rate or 0,d.amount/1.35)
    else
        if not d.rest or now<d.rest+5 then d.rate=nil return end
        d.rate=d.rate or d.amount/26
    end
    d.amount=math.max(0,d.amount-d.rate*dt)
    e:SetNWFloat("UFEDirt",d.amount)
    if d.amount==0 then e.UFESoil=nil end
end
return soil
