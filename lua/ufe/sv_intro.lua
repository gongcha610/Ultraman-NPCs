-- Original non-damaging entrances. Values after the clip number give
-- overhead travel and the frame on which the feet reach the floor.
local clips={
    fe3_ace={4,314,27},fe3_astra={4,226,28},fe3_bem={4,377,144},fe3_gb={4,212,70},
    fe3_jack={4,286,31},fe3_leo={4,226,28},fe3_mag={4,508,69},fe3_man={4,492,38},
    fe3_taro={4,269,19},fe3_tyrant={4,514,42},fe3_gaia={4,451,42},fe3_cos={4,61,21},
    fe3_gata={1},fe3_kj={5},fe3_sb={11},fe3_twin={3},fe3_zol={331},fe3_dada={4,64,80},
    nx_one={2,235,51},nx_mst={2,166,35},nx_twi={2,166,35},
    fe0_ace={6,314,27},fe0_dady={6,492,31},fe0_jack={6,286,31},fe0_leo={6,226,28},
    fe0_man={6,492,38},fe0_mebi={6,327,33},fe0_taro={6,269,19},fe0_temp={6,477,29},
    fe0_sev={5},
    fer_agul={6},fer_bul={1},fer_cman={6},fer_cos={6,58,7},fer_csev={79},fer_ctaro={3},
    fer_gaia={4,451,19},fer_gero={6},fer_man={6,492,19},fer_ncd={6,480,133},fer_ncd2={4},
    fer_taro={2,498,28},fer_tiga={3},fer_tyrant={2,514,26}
}
clips.fe3_gaia2,clips.fe3_gaia_s=clips.fe3_gaia,clips.fe3_gaia
clips.fe3_cos_e,clips.fe3_cos_f,clips.fe3_lege=clips.fe3_cos,clips.fe3_cos,clips.fe3_cos
clips.fer_gaia_s=clips.fer_gaia
clips.fer_cos_c,clips.fer_cos_e=clips.fer_cos,clips.fer_cos
clips.fer_tiga_s,clips.fer_tiga_p=clips.fer_tiga,clips.fer_tiga

local function overhead(e,rise)
    local p,s=e:GetPos(),e.UFESize
    local r=e.UFEDef.r+6*s
    local top=p+Vector(0,0,(rise+18)*s)
    local tr=util.TraceHull({start=p,endpos=top,mins=Vector(-r,-r,3*s),
        maxs=Vector(r,r,e.UFEDef.h),mask=MASK_NPCSOLID,filter=e})
    return not tr.Hit and not tr.StartSolid and util.IsInWorld(top+Vector(0,0,e.UFEDef.h))
end

return function(e,foe,now,flight)
    local def,d=e.UFEDef,e.UFEData
    local row=clips[e.UFEId] or d.entry
    local id=row and row[1] or (def.g=="fe3" and 4 or def.g=="fe0" and 6 or 2)
    local rise,land=row and row[2],row and row[3]
    local enemy=def.hero and not def.allyBeast and foe and foe.IsUFE and not foe.UFEDef.hero
    local roll=enemy and math.Rand(0,1) or 0
    if roll>=.62 and roll<.82 and flight.arrive(e,now) then return true end
    local light=roll>=.62
    local transform=e.UFEDriver and e.UFEDriver.weapon
    if light or rise and ((def.hero and not enemy and not transform) or not overhead(e,rise)) then
        id,land=d.motion.taunt or d.motion.idle,nil
        light=def.hero and enemy
    end
    local frames=d.clips[id][1]-1
    local duration=enemy and 1.82 or def.hero and 1.26 or 1.66
    local speed=math.Clamp(frames/(duration*def.fps),.84,1.08)
    if not e:UFEPlay(id,"intro",speed) then return end
    e.UFEIntro={land=land,limit=frames/(speed*def.fps)+.15}
    if light then e:SetNWFloat("UFEArrival",now) end
    return true
end
