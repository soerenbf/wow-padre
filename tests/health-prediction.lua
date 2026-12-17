-- Run from the repo root: lua tests/health-prediction.lua
-- Mock the API boundary, not the native clamping or render engine.
local function noop() end
local combat = false
local function publicGeometry() assert(not combat, "geometry changed during lockdown") end
local function opaque()
    local function fail() error("restricted value inspected") end
    return setmetatable({}, { __index = fail, __lt = fail, __le = fail, __eq = fail, __add = fail,
        __sub = fail, __mul = fail, __div = fail, __concat = fail, __tostring = fail })
end

local eventFrames, cards = {}, {}
local units = {
    player = { health = opaque(), max = opaque(), incoming = opaque(), absorb = opaque(), clamped = opaque() },
    party1 = { health = 100, max = 100, incoming = 0, absorb = 0, clamped = true },
}
local methods = {}
local function widget(parent)
    return setmetatable({ parent = parent, level = parent and parent.level + 1 or 0, shown = true,
        scripts = {}, events = {}, points = {}, bars = {}, textures = {}, attrs = {} }, { __index = methods })
end
function methods:SetPoint(point, ...) publicGeometry(); self.points[point] = { ... } end
function methods:ClearAllPoints() publicGeometry(); self.points = {} end
function methods:SetAllPoints(frame) publicGeometry(); self.bounds = frame or self.parent end
function methods:SetParent(frame) publicGeometry(); self.parent = frame end
function methods:SetSize(w, h) publicGeometry(); self.width, self.height = w, h end
function methods:SetWidth(w) publicGeometry(); self.width = w end
function methods:SetHeight(h) publicGeometry(); self.height = h end
function methods:GetSize() if self.bounds then return self.bounds:GetSize() end return self.width, self.height end
function methods:GetFrameLevel() return self.level end
function methods:SetFrameLevel(level) publicGeometry(); self.level = level end
function methods:SetDrawLayer(layer) publicGeometry(); self.layer = layer end
function methods:EnableMouse(enabled) self.mouse = enabled end
function methods:SetScript(event, handler) self.scripts[event] = handler end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:RegisterUnitEvent(event, unit) self.events[event] = unit end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:SetAttribute(key, value) self.attrs[key] = value end
function methods:IsShown() return self.shown end
methods.IsVisible = methods.IsShown
function methods:SetShown(shown)
    if self.shown == shown then return end
    self.shown = shown
    local handler = self.scripts[shown and "OnShow" or "OnHide"]
    if handler then handler(self) end
end
function methods:Hide() self:SetShown(false) end
function methods:Show() self:SetShown(true) end
function methods:CreateTexture(_, layer)
    local texture = widget(self)
    texture.layer = layer
    self.textures[#self.textures + 1] = texture
    return texture
end
function methods:CreateFontString() return widget(self) end
function methods:GetFont() return "font", 12, "OUTLINE" end
function methods:SetStatusBarTexture() self.fill = widget(self) end
function methods:GetStatusBarTexture() return self.fill end
function methods:SetMinMaxValues(min, max)
    assert(min == 0 or (self.bounds == self.parent and self.parent.height == 5))
    self.min, self.max = min, max
end
function methods:SetStatusBarColor(...) self.color = { ... } end
function methods:SetValue(value) self.value = value end
function methods:SetIgnoreParentAlpha() end
function methods:SetAlphaFromBoolean(flag, yes, no) self.flag, self.yes, self.no = flag, yes, no end
for _, key in ipairs({ "SetClampedToScreen", "SetMovable", "SetFrameStrata", "SetBackdrop", "SetBackdropBorderColor",
    "SetColorTexture", "SetVertexOffset", "SetFont", "SetText", "SetJustifyH", "SetWordWrap",
    "SetMaxLines", "SetTextColor", "RegisterForClicks", "RegisterForDrag" }) do methods[key] = noop end

UIParent = widget()
UIParent:SetSize(1920, 1080)
Enum = { PowerType = { Mana = 0 }, UnitIncomingHealClampMode = { MissingHealth = 0 },
    UnitDamageAbsorbClampMode = { MissingHealth = 0 }, UnitHealAbsorbMode = { ReducedByIncomingHeals = 0 },
    UnitMaximumHealthMode = { Default = 0 } }
EventRegistry = { RegisterCallback = noop }
GameTooltip = { IsOwned = function() return false end }
function InCombatLockdown() return combat end
function IsInGroup() return true end
function IsInRaid() return false end
function UnitExists(unit) return units[unit] ~= nil end
function UnitName(unit) return unit end
function UnitHealth(unit) return units[unit].health end
function UnitHealthMax(unit) return units[unit].max end
function UnitPowerType() return 1 end
function UnitIsConnected() return true end
function UnitIsDeadOrGhost() return false end
function UnitInRange() return true, true end
function RegisterStateDriver(card) card:SetShown(UnitExists(card.attrs.unit)) end
function CreateFrame(kind, name, parent, template)
    local frame = widget(parent)
    if not parent then eventFrames[#eventFrames + 1] = frame end
    if kind == "StatusBar" then parent.bars[#parent.bars + 1] = frame end
    if template == "SecureUnitButtonTemplate" then cards[name] = frame end
    return frame
end

local function fire(event, argument, ...)
    local count = 0
    for _, frame in ipairs(eventFrames) do
        local registered = frame.events[event]
        if registered == true or registered and registered == argument then
            count = count + 1
            frame.scripts.OnEvent(frame, event, argument, ...)
        end
    end
    return count
end

local function boot()
    eventFrames, cards = {}, {}
    local ns = { preferences = { cardSize = 84, cardGap = 2 }, EmptySeats = {}, HealthColor = { CLASS = "class" },
        auras = { attach = function() return noop end }, loadPreferences = noop }
    for line in io.lines("Padre_UnitFrames/Padre_UnitFrames.toc") do
        if line == "src/health_prediction.lua" or line == "src/party_card.lua" then
            assert(loadfile("Padre_UnitFrames/" .. line))("Padre_UnitFrames", ns)
        end
    end
    fire("ADDON_LOADED", "Padre_UnitFrames")
    return ns, cards.PadreUnitFramesPlayer, cards.PadreUnitFramesParty1
end

local calls = {}
function CreateUnitHealPredictionCalculator()
    local calc = {}
    for _, key in ipairs({ "IncomingHealClampMode", "IncomingHealOverflowPercent", "DamageAbsorbClampMode",
        "HealAbsorbMode", "MaximumHealthMode" }) do calc["Set" .. key] = function(self, value) self[key] = value end end
    function calc:GetIncomingHeals() return self.values.incoming, -1, -2, false end
    function calc:GetDamageAbsorbs() return self.values.absorb, self.values.clamped end
    return calc
end
local _, fallback = boot() -- Missing the prediction query, even though the factory exists.
assert(#fallback.bars == 1 and rawequal(fallback.bars[1].value, units.player.health))
assert(fire("UNIT_HEAL_PREDICTION", "player") == 0)

function UnitGetDetailedHealPrediction(unit, healer, calc)
    assert(healer == nil and calc.IncomingHealClampMode == 0 and calc.IncomingHealOverflowPercent == 1
        and calc.DamageAbsorbClampMode == 0 and calc.HealAbsorbMode == 0 and calc.MaximumHealthMode == 0)
    calls[unit] = (calls[unit] or 0) + 1
    calc.values = assert(units[unit])
end
local ns, player, party1 = boot()
local health, incoming, absorb = player.bars[1], player.bars[2], player.bars[3]
local depleted, marker = health.textures[1], health.textures[2]
assert(calls.player == 1 and calls.party1 == 1, "refresh on show")
assert(player.attrs["*type1"] == "target" and player.attrs["*type2"] == "togglemenu")
assert(depleted.parent == player.textures[1].parent and depleted.parent.level < incoming.level)
assert(incoming.level < health.level and absorb.level < health.level)
assert(not incoming.mouse and not absorb.mouse and not depleted.parent.mouse)
assert(incoming.points.TOPLEFT[1] == health.fill and incoming.points.TOPLEFT[2] == "TOPRIGHT")
assert(absorb.points.BOTTOMLEFT[1] == incoming.fill and absorb.points.BOTTOMLEFT[2] == "BOTTOMRIGHT")
assert(marker.layer == "OVERLAY" and marker.points.TOPRIGHT[2] == "TOPRIGHT" and marker.points.BOTTOMRIGHT[2] == "BOTTOMRIGHT")
assert(marker.width == 3 and marker.yes == 1 and marker.no == 0)
assert(incoming.width == 82 and absorb.width == 82)
assert(rawequal(incoming.max, units.player.max) and rawequal(absorb.max, units.player.max))
assert(rawequal(incoming.value, units.player.incoming) and rawequal(absorb.value, units.player.absorb))
assert(rawequal(marker.flag, units.player.clamped), "forward the native flag untouched")
local partyMarker = party1.bars[1].textures[2]
assert(partyMarker.flag == true and party1.bars[3].value == 0, "show overflow for a full-health shield")
assert(partyMarker.width == 3 and partyMarker.points.TOPRIGHT[1] == party1.bars[1]
    and partyMarker.points.BOTTOMRIGHT[1] == party1.bars[1], "absorb marker spans the interior without covering the border")

combat = true
for _, event in ipairs({ "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED",
    "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION", "UNIT_FLAGS" }) do
    local before = calls.party1
    assert(fire(event, "party1") == 1 and calls.party1 == before + 1 and calls.player == 1, event)
end
assert(fire("UNIT_POWER_UPDATE", "player") == 1 and calls.player == 1, "no query on unrelated events")
units.party1.health, units.party1.incoming, units.party1.absorb = 60, 10, 20
fire("UNIT_HEAL_PREDICTION", "party1")
assert(party1.bars[2].value == 10 and party1.bars[3].value == 20)
units.party1.incoming = 0
fire("UNIT_HEAL_PREDICTION", "party1")
assert(party1.bars[2].value == 0 and party1.bars[3].value == 20, "clear incoming when a cast ends")
units.party1.absorb, units.party1.clamped = 0, false
fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
assert(partyMarker.flag == false, "clear overflow on shield removal")
fire("PLAYER_ENTERING_WORLD")
assert(calls.player == 2)
local occupant = units.party1
units.party1 = nil
party1.bars[2].value, party1.bars[3].value, partyMarker.flag = 8, 9, true
fire("GROUP_ROSTER_UPDATE")
assert(party1.bars[2].value == 0 and party1.bars[3].value == 0 and partyMarker.flag == false)
units.party1 = occupant
party1:Hide()
player:Hide()
assert(incoming.value == 0 and absorb.value == 0 and marker.flag == false)
fire("UNIT_HEAL_PREDICTION", "player")
assert(calls.player == 3, "skip hidden cards")
player:Show()
assert(calls.player == 4 and rawequal(marker.flag, units.player.clamped))

ns.preferences.cardSize = 96
ns.refreshGeometry()
assert(incoming.width == 82 and absorb.width == 82, "defer geometry during lockdown")
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(incoming.width == 94 and absorb.width == 94)
print("health-prediction: passed (native API wiring, per-unit refresh, clearing, layout and fallback)")

-- Player mana uses its own native bar pair; no predictive party fill or cast subscription.
local rawMana, secret, secretNumber = opaque(), opaque(), 77
local inaccessible = opaque()
function issecretvalue(value)
    return rawequal(value, secret) or rawequal(value, secretNumber) or rawequal(value, rawMana)
end
function canaccesstable(value) return not rawequal(value, inaccessible) end
local powerType, maxMana = Enum.PowerType.Mana, 100
function UnitPowerType(unit) return unit == "player" and powerType or Enum.PowerType.Mana end
function UnitPower(_, power) assert(power == Enum.PowerType.Mana); return rawMana end
function UnitPowerMax(_, power) assert(power == Enum.PowerType.Mana); return maxMana end
local cast, queries, costQueries = nil, 0, 0
function UnitCastingInfo(unit)
    assert(unit == "player")
    queries = queries + 1
    if cast then return "cast", nil, nil, cast.startTime, cast.endTime, nil, cast.id, nil, cast.spell end
end
local _, noCostAPI = boot()
local ordinary = noCostAPI.bars[1].bars[1]
assert(#ordinary.bars == 0 and ordinary.min == 0 and rawequal(ordinary.value, rawMana))
assert(fire("UNIT_SPELLCAST_START", "player") == 0 and queries == 0)

local validCosts = { { type = 1, cost = 31 }, { type = 0, cost = 20, minCost = 9, costPerSec = 15 } }
local costRows = validCosts
C_Spell = { GetSpellPowerCost = function(spell)
    assert(spell == 42, "use current cast spell, not cast event payload")
    costQueries = costQueries + 1
    return costRows
end }
local _, selfCard, partyCard = boot()
local back, partyMana = selfCard.bars[1].bars[1], partyCard.bars[1].bars[1]
local front = back.bars[1]
assert(front.bounds == back and front.level > back.level and not front.mouse)
assert(back.height == 5 and back.color[1] > front.color[1] and front.color[1] == partyMana.color[1])
assert(#partyMana.bars == 0 and partyMana.min == 0 and rawequal(partyMana.value, rawMana))
assert(fire("UNIT_SPELLCAST_START", "party1") == 0)
local function checkRange(cost, max)
    assert(back.min == 0 and rawequal(back.max, max))
    assert(front.min == cost and rawequal(front.max, cost == 0 and max or max + cost))
    assert(rawequal(back.value, rawMana) and rawequal(front.value, rawMana), "forward same raw value twice")
end
checkRange(0, 100)
cast = { startTime = 1000, endTime = 2500, id = "cast-1", spell = 42 }
combat = true
assert(fire("UNIT_SPELLCAST_START", "player", cast.id) == 1)
checkRange(20, 100)
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "unrelated-instant", 43)
checkRange(20, 100)
fire("UNIT_SPELLCAST_FAILED", "player", secret)
checkRange(20, 100)
rawMana = opaque()
fire("UNIT_POWER_UPDATE", "player", "MANA")
checkRange(20, 100)
maxMana = 120
fire("UNIT_MAXPOWER", "player", "MANA")
checkRange(20, 120)
fire("UNIT_SPELLCAST_DELAYED", "player", cast.id)
checkRange(20, 120)
for _, event in ipairs({ "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_SUCCEEDED" }) do
    fire(event, "player", cast.id, cast.spell)
    checkRange(0, 120) -- Even if the synchronous terminal event beats the native cast update.
    fire("UNIT_POWER_UPDATE", "player", "MANA")
    checkRange(0, 120)
    cast.id = event -- New cast of the same spell.
    fire("UNIT_SPELLCAST_START", "player", cast.id)
    checkRange(20, 120)
end

for _, rows in ipairs({ false, {}, { { type = 1, cost = 31 } }, { { type = 0, cost = 0 } },
    { { type = 0, cost = -1 } }, { { type = 0, cost = math.huge } }, { { type = 0, cost = 0 / 0 } },
    secret, inaccessible, { secret }, { inaccessible }, { { type = secret, cost = 20 } },
    { { type = 0, cost = secretNumber } }, { { type = 0, costPerSec = 20 } } }) do
    costRows = rows or nil
    fire("UNIT_POWER_UPDATE", "player", "MANA")
    checkRange(0, 120)
end
costRows = validCosts
local before = costQueries
for _, max in ipairs({ secret, secretNumber, 0, math.huge }) do
    maxMana = max
    fire("UNIT_MAXPOWER", "player", "MANA")
    checkRange(0, max)
end
maxMana = 120
for _, field in ipairs({ "startTime", "endTime", "spell", "id" }) do
    local public = cast[field]
    cast[field] = secret
    fire("UNIT_POWER_UPDATE", "player", "MANA")
    checkRange(0, 120)
    cast[field] = public
end
assert(costQueries == before, "do not query cost with unusable cast data or max mana")
fire("PLAYER_REGEN_DISABLED")
checkRange(20, 120)
powerType = 1
fire("UNIT_DISPLAYPOWER", "player")
assert(not back:IsShown())
powerType = secret
fire("UNIT_DISPLAYPOWER", "player")
assert(not back:IsShown())
powerType = Enum.PowerType.Mana
fire("UNIT_DISPLAYPOWER", "player")
assert(back:IsShown())
checkRange(20, 120)
selfCard:Hide()
assert(back.value == 0 and front.value == 0)
before = queries
fire("UNIT_SPELLCAST_START", "player", cast.id)
fire("UNIT_POWER_UPDATE", "player", "MANA")
assert(queries == before)
selfCard:Show()
checkRange(20, 120)
cast.endTime = cast.startTime
fire("UNIT_SPELLCAST_START", "player", cast.id)
checkRange(0, 120)
cast = nil
assert(fire("UNIT_SPELLCAST_CHANNEL_START", "player") == 0)
rawMana = 48 -- A gain changes live fill, not prediction.
fire("UNIT_POWER_UPDATE", "player", "MANA")
checkRange(0, 120)
print("mana-prediction: passed (self-only ranges, event lifecycle, restricted values and combat refresh)")
