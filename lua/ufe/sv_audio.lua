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
    asc_bla={[2]=622,[3]=621},asc_pze={[3]=507},
    -- PS2 character banks include voices and a few launches. Fill just the
    -- missing discharge cues, leaving the claw shots and palm bursts intact.
    ps04_ultra={92,91},ps04_ultraj={135,137,91,"contact/air"},ps04_baltan2={[2]=425},
    ps04_aboras={96,96},ps04_banila={470},ps04_bemular={76},ps04_blackk={470},
    ps04_geronimo={419,76,419,419},ps04_kemular={96,76,76,76,96},ps04_kings3={76,76},
    ps04_redking={17},ps04_redking2={17},ps04_skydon={470},
    ps04_neronga={437,437},ps04_ragon={76},ps04_pestar={470,470},ps04_zton={507,513}
}
extra.fe3_agul2=extra.fe3_agul
extra.ps04_ultraa=extra.ps04_ultra
extra.ps04_ultrac=extra.ps04_ultra
extra.ps04_zofy=extra.fe0_zof

local function add(c,frame,sample,level,pitch,stop)
    frame=math.max(0,math.floor(frame))
    local events=c[3]
    local at=#events+1
    while at>1 and events[at-1][1]>frame do at=at-1 end
    table.insert(events,at,{frame,41,sample,level,pitch,stop})
end

local function audible(c,before)
    local limit=before and math.min(c[1],before) or c[1]
    for _,e in ipairs(c[3]) do
        if (e[2]==16 or e[2]==17 or e[2]==41) and e[1]<limit then return true end
    end
end

audio.audible=audible

local function power(key,c,sp,def,id)
    local slot,style,fire,info=sp[1],sp[2],sp[3],sp[7]
    if fire>=c[1] then return end -- Rebirth holds a two-frame pose through the shot.
    if info.kind=="defense" and not info.reflect then
        if not audible(c) then add(c,math.min(fire,12),key=="fe3_zet" and 509 or 149,.44) end
        return
    end
    local shot=extra[key] and extra[key][slot]
    if def.release and def.release[id] then shot="dx/"..def.release[id] end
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
    if shot and info.fx=="shell" then
        for _,hit in ipairs(info.hits) do add(c,hit[1],shot,.59,100) end
        return
    end
    if wind then add(c,fire-def.fps*.82,def.chargeSound and "dx/"..def.chargeSound or "contact/gather",.46,99,true) end
    if shot and def.g=="dx" and style=="shot" and #info.hits>1 then
        -- The arm cannon recording is a burst. The palm sample fires twice.
        local stride=key=="dx_df" and 7 or key=="dx_baba" and 2 or 1
        for i=1,#info.hits,stride do add(c,info.hits[i][1],shot,stride==1 and .33 or .54,100) end
    elseif shot then
        add(c,fire,shot,.59,100,style=="ray" or style=="arc" or style=="heal")
    end
end

-- KOE, WARAI, BRES and mechanical calls in the FE3 index. A weapon,
-- step or swing on the same clip must not suppress a missing voice.
local fe3Call={}
for _,r in ipairs({
    {66,68},{77,82},{106,111},{124,128},{152,157},{184,186},{205,209},{228,230},{246,251},{278,283},
    {307,312},{335,340},{365,370},{393,398},{426,429},{434,434},{439,439},{452,456},{462,462},{468,468},
    {477,478},{487,488},{494,496},{502,504},{515,516},{519,524},{532,536},{547,555},{557,559},{566,573},
    {578,588},{599,606},{613,618},{635,640},{647,651},{658,662},{675,679},{686,689},{699,702},{708,714},{749,751}
}) do for i=r[1],r[2] do fe3Call[i]=true end end

local function recorded(d,g,c)
    for _,event in ipairs(c[3]) do
        local op,id=event[2],event[3]
        if (op==16 or op==17) and event[1]<c[1] and id>=38 and not (d.steps and d.steps[id]) then
            if g=="fe3" then
                if fe3Call[id] then return id end
            elseif g=="nx" then
                if id>=108 then return id end
            elseif g~="asc" or id~=3517 then return id end
        end
    end
end

local function calls(d,def)
    local m=d.motion
    local function cue(j,at)
        local c=d.clips[j]
        if not c then return end
        c.hasCall=recorded(d,def.g,c)
        if not c.hasCall then c.callAt=math.max(0,math.min(at,c[1]-1)) end
    end
    d.painVoice=def.hurtSound or d.hurtCry
    for _,id in ipairs(m.hurt) do
        cue(id,0)
        if not d.painVoice and d.clips[id].hasCall then d.painVoice={d.clips[id].hasCall,1.1} end
    end
    cue(m.fall,0)
    d.painVoice=d.painVoice or (d.clips[m.fall].hasCall and {d.clips[m.fall].hasCall,1.25}) or d.idleSounds[1]
    for _,pair in ipairs(d.falls) do cue(pair[1],0) end
    for _,move in ipairs(d.throws) do cue(move[1],4) end
    for _,move in ipairs(d.strikes) do
        local at=move.windup or d.clips[move[1]][1]*.4
        cue(move[1],math.floor(math.min(at*.5,def.fps*.18)))
    end
    for j,sp in pairs(d.skills) do
        cue(j,math.floor(sp[3]-def.fps*.32))
        if def.release and d.idleSounds[1] and def.release[j]==d.idleSounds[1][1] then
            d.clips[j].hasCall,d.clips[j].callAt=def.release[j],nil
        end
    end
end

function audio.prepare(key,d,def)
    local m=d.motion
    calls(d,def)
    for j,sp in pairs(d.skills) do power(key,d.clips[j],sp,def,j) end
    for _,move in ipairs(d.strikes) do
        local c=d.clips[move[1]]
        local at=move.windup or c[1]*.4
        if def.g=="nx" then
            -- Nexus uses separate effort voices and swing effects. Leave the
            -- impact to UFEHit so a miss never sounds like a connected blow.
            local swing=false
            for _,e in ipairs(c[3]) do
                if (e[2]==16 or e[2]==17) and (e[3]==105 or e[3]==106) and e[1]<c[1] then swing=true break end
            end
            if not swing then add(c,math.min(c[1]-1,at-def.fps*.14),"nx/105",.32,114) end
        elseif not audible(c) then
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
