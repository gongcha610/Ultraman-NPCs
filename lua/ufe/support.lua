-- FE3's help table (0x48a690) distinguishes attacks from passive abilities.
-- Power is the whole formation's contribution to a 256-point stun gauge.
local function flight(model,arrival,shot,power,count,waves)
    waves=waves or 3
    local times={}
    for i=1,waves do times[i]=.84+(i-(waves+1)*.5)*.18 end
    return {model=model and "fe3_"..model.."_engun",arrival=arrival,shot=shot,
        power=power or 128,count=count or 5,waves=waves,times=times}
end
local attacks={
    man=flight("man","084","083"), sev=flight("sev","113","112"),
    jack=flight("jac","130","129"), ace=flight("ace","159","158"),
    taro=flight("taro","188","187"), leo=flight("leo","211",nil,256,1,1),
    zof=flight("zof","069","support_zof"), astra=flight("astra","681","680"),
    bal=flight("bal","431","430"), dada=flight("dada","506","505",128,5,1),
    kj=flight("kj","442","441",64,1,5), zet=flight("zet","518","517",64,1,5),
    ganq=flight("ganq","564","565",64,1,5),
    eity=flight("eity","245","244"), tiga=flight("tiga","264","263"),
    dyna=flight("dyna","296","295"), gaia=flight("gaia","323","322",192),
    agul=flight("gaia","355","354",192), cos=flight("cos","386","385"),
    jus=flight("jus","409","408"), mag=flight(nil,nil,"485",128,1,1),
    rei=flight(nil,nil,"537",128,1,3)
}
attacks.gaia2=attacks.gaia
attacks.agul2=attacks.agul
return function(def)
    if def.g=="fe3" then return attacks[string.match(def.n,"^[^_]+")] end
end