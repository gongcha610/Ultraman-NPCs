-- Additional events live on the source frame clock, so changing speed or
-- cutting a wind-up short also changes or cancels the corresponding sound.
local audio={}

function audio.path(sample)
    if type(sample)=="number" then return string.format("ufe/fe3/%03d.wav",sample) end
    return "ufe/"..sample..".wav"
end

-- FE3 SD_* sample numbers, keyed by character and skill slot. A shout,
-- support aircraft, footsteps or hand movement do not sound like a discharge.
local extra={
    fe3_man={[8]=76},fe3_zof={63,149,64,65},fe3_sev={[9]=76,[10]=97},fe3_jack={[11]=76},
    fe3_ace={[6]=146,[10]=170,[11]=169,[12]=176,[14]=175,[15]=151,[16]=148},
    fe3_taro={[3]=196,[7]=183,[8]=182},fe3_astra={[2]=674},fe3_eity={239,240,242,243,[8]=241},
    fe3_evil={622},fe3_idyna={665},fe3_dsev={646,[3]=76},
    fe3_robo={632,631},fe3_ak={135,459},fe3_bal={[2]=419,[3]=425},fe3_bem={[2]=443,[3]=457},
    fe3_gb={607},fe3_golz={525},fe3_zet={509,507,513,514},fe3_dyna_m={[6]=288},fe3_ganq={556,[4]=556},
    fe3_dada={[2]=497},fe3_kj={432,437},fe3_mag={484,486},fe3_rei={538},
    fe3_tyrant={471,470,472},fe3_vaki={[3]=696},fe3_gomo={489,493},
    fe3_gata={[2]=717},fe3_rk={17},fe3_agul={[5]=341},
    fe0_man={"fe0/116",91,92},fe0_sev={"fe0/134","fe0/134",nil,"fe0/137","fe0/138"},
    fe0_zof={538,"fe0/102","fe0/100"},fe0_taro={[2]=196,[3]=193},
    fe0_jack={137,nil,135},fe0_ace={170,164,167},fe0_leo={[1]="fe0/235"},
    fe0_bal={"fe0/262","fe0/257","fe0/261"},fe0_zet={"fe0/279","fe0/272","fe0/278"},
    fe0_vaki={"fe0/298","fe0/296","fe0/297"},fe0_temp={758,76,201},
    fe0_baba={472,473,253},fe0_bk={489,470,493},fe0_hipo={757,608,501},
    fe0_mebi={91,759,267},fe0_dady={182,135,607},fe0_ele={758,242,759},
    asc_bla={[2]=622,[3]=621},asc_pze={[3]=507}
}
extra.fe3_agul2=extra.fe3_agul

local function add(c,frame,sample,level,pitch,stop)
    frame=math.max(0,math.floor(frame))
    local events=c[3]
    local at=#events+1
    while at>1 and events[at-1][1]>frame do at=at-1 end
    table.insert(events,at,{frame,41,sample,level,pitch,stop})
end

local function audible(c)
    for _,e in ipairs(c[3]) do
        if (e[2]==16 or e[2]==17 or e[2]==41) and e[1]<c[1] then return true end
    end
end

audio.audible=audible

local function power(key,c,sp,def)
    local slot,style,fire,info=sp[1],sp[2],sp[3],sp[7]
    if fire>=c[1] then return end -- Rebirth holds a two-frame pose through the shot.
    if info.kind=="defense" and not info.reflect then
        if not audible(c) then add(c,math.min(fire,12),key=="fe3_zet" and 509 or 149,.44) end
        return
    end
    local shot=extra[key] and extra[key][slot]
    if def.g=="fer" and info.kind=="extra" and style~="rush" then
        if style=="ray" then shot=76 elseif not audible(c) then shot=419 end
    end
    if not shot and not audible(c) then shot=style=="rush" and 19 or style=="disc" and 91 or 76 end
    if key=="fe0_ace" and slot==5 then shot=style=="ray" and "fe0/183" or "fe0/178" end
    if info.kind=="heal" then shot="contact/link" end
    if key=="fe3_zol" then shot=slot<=3 and 507 or 470 end
    -- Most ASC takes are complete mixes, including the release. Leave those alone.
    local wind=fire>=def.fps*1.16 and style~="rush" and info.kind~="replay"
    for _,e in ipairs(c[3]) do
        if e[2]==16 or e[2]==17 then
            local same=e[3]==shot and def.g=="fe3" or shot==string.format("%s/%03d",def.g,e[3])
            if same then shot=nil end
            if e[1]<=fire-def.fps*.25 then wind=false end
        end
    end
    if wind then add(c,fire-def.fps*.82,"contact/gather",.46,99,true) end
    if shot then add(c,fire,shot,.59,100,style=="ray" or style=="arc" or style=="heal") end
end

function audio.prepare(key,d,def)
    local m=d.motion
    for j,sp in pairs(d.skills) do power(key,d.clips[j],sp,def) end
    for _,move in ipairs(d.strikes) do
        local c=d.clips[move[1]]
        if not audible(c) then
            local at=move.windup or c[1]*.4
            local cue=move.power and move.power>=def.unit*.09 and 11 or 9
            -- Gaia a066 and Baltan a028/a029 end before their native swish.
            for _,e in ipairs(c[3]) do
                if e[2]==16 then cue=string.format("%s/%03d",def.g,e[3]) break end
            end
            add(c,math.min(c[1]-1,at-def.fps*.105),cue,.45)
        end
    end
    for _,move in ipairs(d.throws) do
        local c=d.clips[move[1]]
        if not audible(c) then add(c,c[1]*.17,17,.55) end
    end
    local function motion(id,t,sound,level,pitch)
        if not id or id==m.idle then return end
        local c=d.clips[id]
        if not audible(c) then add(c,(c[1]-1)*t,sound,level,pitch) end
    end
    -- Keep takeoff and return on the clip clock, also used by playback.
    for _,id in ipairs({901,904,905,906}) do
        local c=d.clips[id]
        if c and not d.skills[id] and not audible(c) then
            add(c,id>=905 and 0 or math.floor(c[1]*.09),13,.47,96)
        end
    end
    motion(m.guard,.18,14,.27)
    motion(m.up,.28,"contact/shift",.32,78)
    motion(m.fall,.65,16,.57)
    for _,pair in ipairs(d.falls) do
        motion(pair[1],.65,16,.57)
        motion(pair[2],.28,"contact/shift",.32,78)
    end
    for _,j in ipairs(m.hurt) do motion(j,.06,"contact/shift",.18,85) end
    motion(m.win,.25,"contact/shift",.32)
    motion(m.taunt,.23,"contact/shift",.26)
    if d.clips[907] then
        for _,j in ipairs({907,909,950}) do
            local c=d.clips[j]
            local finish=j==907 and 137 or j==909 and 327 or 164
            add(c,12,"contact/gather",.39,88,true)
            for frame=54,finish-31,80 do add(c,frame,"contact/link",.43,99+math.floor(frame/24),true) end
            add(c,finish,"contact/return",j==907 and .51 or .68,j==907 and 105 or 96)
        end
        add(d.clips[908],71,"contact/gather",.25,114,true)
    end
end
return audio
