if SERVER then
    AddCSLuaFile()
    AddCSLuaFile("ufe/control.lua")
    AddCSLuaFile("ufe/player_contact.lua")
    AddCSLuaFile("ufe/fight.lua")
    AddCSLuaFile("ufe/device_map.lua")
    AddCSLuaFile("ufe/cl_changer.lua")
    AddCSLuaFile("ufe/units.lua")
    AddCSLuaFile("ufe/cl_input.lua")
    AddCSLuaFile("ufe/roster.lua")
    AddCSLuaFile("ufe/paths.lua")
    AddCSLuaFile("ufe/cl_body.lua")
    AddCSLuaFile("ufe/cl_fx.lua")
    AddCSLuaFile("ufe/cl_clash.lua")
    AddCSLuaFile("ufe/flight.lua")
    AddCSLuaFile("ufe/cl_flight.lua")
    AddCSLuaFile("ufe/ray_clock.lua")
    AddCSLuaFile("ufe/cl_rays.lua")
    AddCSLuaFile("ufe/beam_layers.lua")
    AddCSLuaFile("ufe/effect_phases.lua")
    AddCSLuaFile("ufe/cl_finishers.lua")
    AddCSLuaFile("ufe/key_motion.lua")
    AddCSLuaFile("ufe/held_weapons.lua")
    AddCSLuaFile("ufe/cl_strikes.lua")
    AddCSLuaFile("ufe/cl_objects.lua")
    AddCSLuaFile("ufe/cl_feet.lua")
    AddCSLuaFile("ufe/cl_soil.lua")
    AddCSLuaFile("ufe/sole.lua")
    AddCSLuaFile("ufe/cl_quake.lua")
    AddCSLuaFile("ufe/cl_shadow.lua")
    AddCSLuaFile("ufe/music.lua")
    AddCSLuaFile("ufe/cl_music.lua")
    AddCSLuaFile("ufe/fxmodels.lua")
    AddCSLuaFile("ufe/helpers.lua")
    AddCSLuaFile("ufe/support.lua")
    AddCSLuaFile("ufe/timers.lua")
    AddCSLuaFile("ufe/cl_viewer.lua")
    AddCSLuaFile("ufe/cl_tune.lua")
    AddCSLuaFile("ufe/cl_bars.lua")
    AddCSLuaFile("ufe/editor.lua")
    AddCSLuaFile("ufe/cl_personal.lua")
    AddCSLuaFile("ufe/cl_variants.lua")
    AddCSLuaFile("ufe/cl_colors.lua")
    AddCSLuaFile("ufe/palettes.lua")
    AddCSLuaFile("ufe/cl_menu.lua")
    AddCSLuaFile("ufe/cl_language.lua")
    AddCSLuaFile("ufe/english.lua")
    AddCSLuaFile("ufe/cl_scale.lua")
    AddCSLuaFile("ufe/preview.lua")
    AddCSLuaFile("ufe/cameras.lua")
    for _,path in ipairs(file.Find("ufe/scales/*.lua","LUA")) do AddCSLuaFile("ufe/scales/"..path) end
    for _,path in ipairs(file.Find("ufe/cameras/*.lua","LUA")) do AddCSLuaFile("ufe/cameras/"..path) end
    for _, fileName in pairs(include("ufe/paths.lua")) do AddCSLuaFile(fileName) end
    for _, msg in ipairs({"ufe_view", "ufe_action", "ufe_effect", "ufe_power", "ufe_clash", "ufe_tremor"}) do util.AddNetworkString(msg) end
end

cleanup.Register("ufe_bodies")
local english=include("ufe/english.lua")
local colors=CLIENT and include("ufe/cl_colors.lua")
local squad=SERVER and include("ufe/sv_squad.lua")
local units,registerUnits=include("ufe/units.lua")(english,colors,squad)
local lang
local roster = include("ufe/roster.lua")
for _,name in ipairs(file.Find("ufe/extra/*.lua","LUA")) do
    local path="ufe/extra/"..name
    if SERVER then AddCSLuaFile(path) end
    for key,def in pairs(include(path)) do roster[key]=def end
end
local base = {
    Type = "nextbot", Base = "base_nextbot", PrintName = "UFE",
    IsUFE = true, Spawnable = false, AdminOnly = false,
    RenderGroup = RENDERGROUP_BOTH
}
include("ufe/player_contact.lua")(base)
function base:UFERedTimer()
    local hp=self:Health()
    return hp>0 and hp*100<self:GetMaxHealth()*31
end
function base:SetupDataTables()
    self:NetworkVar("Int",0,"UFEActionSerial")
    self:NetworkVar("Vector",0,"UFEDisplacement")
    self:NetworkVar("Int",1,"UFEMotion")
    self:NetworkVar("Bool",0,"UFEHoldRoot")
    self:NetworkVar("Vector",1,"UFEAnchor")
    self:NetworkVar("Vector",2,"UFEAim")
    self:NetworkVar("Entity",0,"UFEBlockSource")
    self:NetworkVar("String",0,"UFEForm")
    self:NetworkVar("String",1,"UFEColorway")
    self:NetworkVar("Int",2,"UFESide")
    self:NetworkVar("Int",3,"UFEChargeLevel")
    self:NetworkVar("Int",4,"UFEStunLevel")
    self:NetworkVar("Int",5,"UFEPowerTier")
end
if SERVER then
    local tune=include("ufe/sv_tune.lua")(base, roster)
    include("ufe/control.lua")(roster,nil,tune)
    include("ufe/sv_editor.lua")(base, roster, tune, units)
    local passage=include("ufe/sv_passage.lua")(base, include("ufe/sv_forms.lua"))
    include("ufe/sv_retreat.lua")(base, passage)
    include("ufe/sv_targets.lua")(base,tune.defaults)
    include("ufe/sv_actor.lua")(base, roster,squad)
    include("ufe/sv_body.lua")(base,passage.fixed)
    include("ufe/sv_life.lua")(base)
    include("ufe/sv_signal.lua")(base, roster)
    include("ufe/sv_viewer.lua")(base)
else
    lang=include("ufe/cl_language.lua")(roster,english,units)
    spawnmenu.AddContentType("ufe_npc",lang.icon)
    include("ufe/cl_fx.lua")(base, roster, colors)
    include("ufe/cl_quake.lua")
    include("ufe/cl_music.lua")(roster)
    local menu=include("ufe/cl_menu.lua")
    menu.lang,menu.units=lang,units
    include("ufe/control.lua")(roster,menu)
    include("ufe/cl_scale.lua")(roster,menu,colors)
    include("ufe/cl_viewer.lua")(roster, menu)
    include("ufe/cl_tune.lua")(roster,menu)
    include("ufe/cl_personal.lua")(roster,menu,colors)
end
registerUnits(lang)
scripted_ents.Register(base, "ufe_actor_base")

for id, def in pairs(roster) do
    local class = "npc_ufe_" .. id
    local name=lang and lang.text(def.label) or def.label
    local cat=lang and lang.category(def.cat) or def.cat
    def.en=english[def.label]
    local ent = {
        Type = "nextbot", Base = "ufe_actor_base", PrintName = name,
        Category = cat, UFEId = id, Spawnable = false, AdminOnly = false
    }
    scripted_ents.Register(ent, class)
    list.Set("NPC", class, {
        Name = name, Class = class, Category = cat, Model = def.model,
        SpawnFlags = 0, Offset = 6, ScriptedEntityType = CLIENT and "ufe_npc" or nil
    })
    if CLIENT then
        language.Add(class, name)
        killicon.AddFont(class, "Trebuchet24", string.upper(def.g), def.hero and Color(88,198,255) or Color(255,133,84))
    end
end
