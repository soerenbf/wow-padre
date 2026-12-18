local _, ns = ...
local bindings = ns.bindings
if not bindings then return end

local config = {}
ns.config = config

config.layers = { "base", "L2", "R2", "both" }
local function safeSpellText(text)
    return type(text) == "string" and text:find("%S") and not text:find("[%c%[%];|/\\!@(),]")
end

local function resolveSpell(value)
    if not C_Spell or not C_Spell.GetSpellName then return end
    local id = tonumber(value)
    local name, subtext
    if id then
        if not (id >= 1 and id <= 4294967295 and id % 1 == 0) then return end
    elseif type(value) == "string" then
        name, subtext = value:match("^(.-)%((.-)%)$")
        if subtext then
            if not safeSpellText(name) or not safeSpellText(subtext) then return end
            id = C_Spell.GetSpellIDForSpellIdentifier and C_Spell.GetSpellIDForSpellIdentifier(value)
        elseif safeSpellText(value) then
            name = C_Spell.GetSpellName(value)
            if safeSpellText(name) then return name end
        end
    end
    if not id or not C_Spell.GetSpellSubtext or not C_Spell.GetSpellIDForSpellIdentifier then return end

    name = C_Spell.GetSpellName(id)
    if not safeSpellText(name) then return end
    local rank = C_Spell.GetSpellSubtext(id)
    if subtext and (not rank or subtext:lower() ~= rank:lower()) then return end
    if rank == "" and C_Spell.IsSpellDataCached and C_Spell.IsSpellDataCached(id) then
        rank = nil
    elseif not safeSpellText(rank) then
        return
    end
    -- Match the spellbook's macro syntax and reject ambiguous or unavailable ranks.
    local token = rank and (name .. "(" .. rank .. ")") or name
    if C_Spell.GetSpellIDForSpellIdentifier(token) == id then return token end
end

function config.applySettings(cast, settings)
    if InCombatLockdown() then return false end
    cast:SetAttribute("focus-enabled", settings.focusEnabled == true)
    for _, face in ipairs(bindings.faces) do
        for _, layer in ipairs(config.layers) do
            local value = type(settings[face]) == "table" and settings[face][layer] or nil
            local harm = type(settings.harm) == "table" and type(settings.harm[face]) == "table" and settings.harm[face][layer] or nil
            cast:SetAttribute("spell-" .. face .. "-" .. layer, resolveSpell(value))
            cast:SetAttribute("harm-spell-" .. face .. "-" .. layer, resolveSpell(harm))
        end
    end
    return true
end

function config.isDebugEnabled()
    return type(PadreSettings) == "table" and PadreSettings.debugEnabled == true
end

function config.getReload()
    local reload = C_UI and C_UI.Reload
    if type(reload) == "function" then return reload end
    if type(ReloadUI) == "function" then return ReloadUI end
end

function config.setDebugEnabled(enabled)
    if InCombatLockdown() then return false, "leave combat before changing debug mode." end
    local reload = config.getReload()
    if not reload then return false, "debug mode unchanged; UI reload is unavailable." end
    if type(PadreSettings) ~= "table" then PadreSettings = {} end
    PadreSettings.debugEnabled = enabled == true
    reload()
    return true
end

function config.saveSettings(settings, applySettings)
    if applySettings(settings) then
        settings.debugEnabled = config.isDebugEnabled()
        PadreSettings = settings
        return true
    end
    return false
end
