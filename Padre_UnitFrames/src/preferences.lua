local _, ns = ...
local DebuffMode = { HARMFUL = "harmful", MINE = "mine", OFF = "off" }
local EmptySeats = { SHOW = "show", HIDE = "hide" }
local HealthColor = { DEFAULT = "default", CLASS = "class" }
ns.DebuffMode, ns.EmptySeats, ns.HealthColor = DebuffMode, EmptySeats, HealthColor

local defaults = {
    debuffMode = DebuffMode.HARMFUL, emptySeats = EmptySeats.SHOW, showWhenSolo = false, healthColor = HealthColor.DEFAULT,
    cardSize = 80, cardGap = 0, replacePartyFrames = true,
}
local geometryLimits = { cardSize = { 72, 120 }, cardGap = { 0, 24 } }
ns.geometryLimits = geometryLimits
local preferences = {}
ns.preferences = preferences
for key, value in pairs(defaults) do preferences[key] = value end

local function valid(key, value)
    if key == "debuffMode" then
        return value == DebuffMode.HARMFUL or value == DebuffMode.MINE or value == DebuffMode.OFF
    end
    if key == "emptySeats" then return value == EmptySeats.SHOW or value == EmptySeats.HIDE end
    if key == "healthColor" then return value == HealthColor.DEFAULT or value == HealthColor.CLASS end
    if key == "showWhenSolo" or key == "replacePartyFrames" then return type(value) == "boolean" end
    local limits = geometryLimits[key]
    return limits ~= nil and type(value) == "number" and value >= limits[1] and value <= limits[2] and value % 1 == 0
end

function ns.loadPreferences()
    local saved = type(PadreUnitFramesSettings) == "table" and PadreUnitFramesSettings or {}
    if saved.debuffMode == "all" then saved.debuffMode = DebuffMode.HARMFUL end
    for key, default in pairs(defaults) do
        local value = saved[key]
        if not valid(key, value) then value = default end
        preferences[key] = value
    end
end

function ns.setPreference(key, value)
    if not valid(key, value) then return false end
    if type(PadreUnitFramesSettings) ~= "table" then PadreUnitFramesSettings = {} end
    PadreUnitFramesSettings[key] = value
    preferences[key] = value
    return true
end
