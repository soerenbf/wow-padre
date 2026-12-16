-- Run from the repo root: lua tests/unit-frames-proof.lua
-- Mock the addon/native API boundary, not secure actions or aura filtering.
local function noop() end
local combat, group, occupied = true, "solo", { player = true }
local eventFrames, buttons = {}, {}
local function widget()
    return {
        scripts = {}, attrs = {}, labels = {}, bars = {}, shown = true,
        SetPoint = function(self, ...) assert(not self.secure or not combat); self.point = { ... } end,
        SetSize = function(self, ...) assert(not self.secure or not combat); self.size = { ... } end,
        SetAllPoints = noop, SetHeight = noop, SetWidth = noop, SetJustifyH = noop, SetColorTexture = noop,
        SetStatusBarTexture = noop, SetStatusBarColor = noop,
        SetScript = function(self, key, handler) self.scripts[key] = handler end,
        SetAttribute = function(self, key, value) assert(not combat); self.attrs[key] = value end,
        SetText = function(self, text) self.text = text end,
        SetAlphaFromBoolean = function(self, value, yes, no) self.alphaInput = { value, yes, no } end,
        IsShown = function(self) return self.shown end,
        SetShown = function(self, flag) assert(not self.secure or not combat); self.shown = flag end,
        Hide = function(self) self:SetShown(false) end,
        CreateTexture = widget,
        CreateFontString = function(self)
            local label = widget()
            self.labels[#self.labels + 1] = label
            return label
        end,
    }
end
UIParent = {}
Enum = { PowerType = { Mana = 0 }, CustomAuraButtonDispelTypeTextureStyle = { BorderWithIcon = 1 } }
SlashCmdList = {}
function InCombatLockdown() return combat end
function CreateFrame(kind, name, parent, template)
    local frame = widget()
    if kind == "Button" then
        assert(not combat and name and not buttons[name])
        assert(parent == UIParent and template == "SecureUnitButtonTemplate")
        buttons[name], frame.secure = frame, true
        frame.RegisterForClicks = function(self, ...) assert(not combat); self.clicks = { ... } end
    elseif kind == "AuraContainer" then
        assert(not combat and parent.secure and not parent.debuffs and template == "CustomAuraContainerTemplate")
        parent.debuffs = frame
        frame.SetUnit = function(self, unit) self.unit = unit end
        frame.SetEditModePreviewEnabled = function(_, enabled) assert(enabled == false) end
        frame.SetEnabled = function(self, flag) self.enabled = flag end
        frame.SetAuraGroupFilterString = function(self, key, filter)
            assert(key == "debuffs")
            self.filter = filter
        end
        frame.refreshes = 0
        frame.UpdateAllAuras = function(self) self.refreshes = self.refreshes + 1 end
        frame.AddAuraGroup = function(self, key, filter, options)
            self:SetAuraGroupFilterString(key, filter)
            assert(options.maxFrameCount >= 2)
            local iconBound, typeBound
            local button = widget()
            button.EnableMouse = function(_, flag) assert(flag == false) end
            button.SetIcon = function(_, icon) iconBound = icon end
            button.AddDispelTypeTexture = function(_, border, style)
                assert(border ~= iconBound and style.style == Enum.CustomAuraButtonDispelTypeTextureStyle.BorderWithIcon)
                typeBound = border
            end
            options.initializeFrame(button)
            assert(iconBound and typeBound, "native icon and dispel type cue must both be registered")
            self.rowWidth = options.maxFrameCount * button.size[1]
                + (options.maxFrameCount - 1) * options.layout.elementSpacing
            self.rowHeight = button.size[2]
        end
    elseif kind == "StatusBar" then
        assert(parent.secure)
        parent.bars[#parent.bars + 1] = frame
        frame.SetMinMaxValues = function(self, min, max) assert(min == 0); self.max = max end
        frame.SetValue = function(self, value) self.value = value end
    elseif kind == "Frame" and not parent then
        eventFrames[#eventFrames + 1] = frame
        local registered = {}
        frame.registered = registered
        frame.RegisterEvent = function(_, event) registered[event] = true end
        frame.UnregisterEvent = function(_, event) registered[event] = nil end
        frame.RegisterUnitEvent = function(_, event, unit) registered[event] = unit end
    else
        assert(kind == "Frame" and parent.secure)
        parent.range = frame
    end
    return frame
end

local function opaque()
    local function fail() error("mock restricted value inspected") end
    return setmetatable({}, { __index = fail, __lt = fail, __le = fail, __add = fail, __sub = fail,
        __div = fail, __mul = fail, __concat = fail, __tostring = fail })
end
local seats = { player = { 0, -135 }, party1 = { 0, -39 }, party2 = { 208, -135 },
    party3 = { 0, -231 }, party4 = { -208, -135 } }
local data = {}
for unit in pairs(seats) do
    data[unit] = { name = opaque(), hp = opaque(), maxHP = opaque(), mp = opaque(), maxMP = opaque(),
        compared = opaque(), inRange = opaque(), checked = opaque(), connected = true, powerType = Enum.PowerType.Mana }
end
local hasTarget = true
function UnitExists(unit) if unit == "target" then return hasTarget end; return occupied[unit] == true end
function UnitName(unit) return data[unit].name, "Realm" end
function UnitHealth(unit) return data[unit].hp end
function UnitHealthMax(unit) return data[unit].maxHP end
function UnitPowerType(unit) return data[unit].powerType end
function UnitPower(unit, power) assert(power == Enum.PowerType.Mana); return data[unit].mp end
function UnitPowerMax(unit, power) assert(power == Enum.PowerType.Mana); return data[unit].maxMP end
function UnitIsConnected(unit) return data[unit].connected end
function UnitIsDeadOrGhost(unit) return data[unit].dead end
function UnitIsUnit(unit, other) assert(hasTarget and other == "target"); return data[unit].compared end
function UnitInRange(unit)
    assert(unit ~= "player", "no range check needed for self")
    return data[unit].inRange, data[unit].checked
end
GameTooltip = {
    SetOwner = function(self, owner) assert(owner.secure); self.owner = owner end,
    IsOwned = function(self, owner) return self.owner == owner end,
    SetUnit = function(self, unit) assert(UnitExists(unit)); self.unit = unit; return true end,
    Show = function(self) assert(self.owner); self.shown = true end,
    Hide = function(self) self.shown, self.owner = false, nil end,
}

-- Simulate only the visibility rule used here; addon Lua must not show/hide secure cards in combat.
local function applyVisibility(card)
    local shown = group ~= "raid" and UnitExists(card.visibilityUnit)
    if shown == card.shown then return end
    card.shown = shown
    card.scripts[shown and "OnShow" or "OnHide"](card)
end
function RegisterStateDriver(card, state, rule)
    assert(not combat and card.secure and state == "visibility")
    local unit = rule:match("^%[group:raid%] hide; %[@(%w+),exists%] show; hide$")
    assert(seats[unit] and unit == card.attrs.unit, "visibility must follow the button's fixed unit")
    card.visibilityUnit = unit
    applyVisibility(card)
end
local function fire(event, arg)
    for _, frame in ipairs(eventFrames) do
        local registration = frame.registered[event]
        if registration and (registration == true or registration == arg) then frame.scripts.OnEvent(frame, event, arg) end
    end
end
local function roster(mode, ...)
    group, occupied = mode, { player = true }
    for _, unit in ipairs({ ... }) do occupied[unit] = true end
    for _, card in pairs(buttons) do applyVisibility(card) end
    fire("GROUP_ROSTER_UPDATE")
end

local namespace = {}
PadreUnitFramesSettings = nil
for line in io.lines("Padre_UnitFrames/Padre_UnitFrames.toc") do
    local file = line:match("^(%S+%.lua)$")
    if file then assert(loadfile("Padre_UnitFrames/" .. file))("Padre_UnitFrames", namespace) end
end
local pending
for _, frame in ipairs(eventFrames) do
    if frame.registered.PLAYER_REGEN_ENABLED then pending = frame end
end
assert(pending and not next(buttons), "defer secure setup during lockdown")
local mode = SlashCmdList.PADREUNITFRAMES
mode("mine")
assert(not next(buttons), "selecting a mode must not force card creation in combat")
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(not pending.registered.PLAYER_REGEN_ENABLED)

local cards = {}
for _, card in pairs(buttons) do
    local unit = card.attrs.unit
    local seat = seats[unit]
    assert(seat and not cards[unit], "one card per fixed unit")
    cards[unit] = card
    local point = card.point
    assert(point[1] == "TOP" and point[2] == UIParent and point[3] == "TOP")
    assert(point[4] == seat[1] and point[5] == seat[2], "wrong position for " .. unit)
    assert(card.attrs["*type1"] == "target" and card.attrs["*type2"] == "togglemenu")
    assert(card.clicks[1] == "LeftButtonUp" and card.clicks[2] == "RightButtonUp" and not card.scripts.OnClick)
    local debuffs = card.debuffs
    assert(debuffs.unit == unit and debuffs.rowWidth <= card.size[1])
    assert(debuffs.point[1] == "TOPLEFT" and debuffs.point[2] == card and debuffs.point[3] == "BOTTOMLEFT")
end
for unit in pairs(seats) do assert(cards[unit], "missing card for " .. unit) end
local function checkVerticalGap(above, below)
    local gap = above.point[5] - above.size[2] - below.point[5]
    assert(gap > above.debuffs.rowHeight - above.debuffs.point[5], "debuff row overlaps the card below")
end
checkVerticalGap(cards.party1, cards.player)
checkVerticalGap(cards.player, cards.party3)

local function checkShown(...)
    local expected = {}
    for _, unit in ipairs({ ... }) do expected[unit] = true end
    for unit, card in pairs(cards) do assert(card.shown == (expected[unit] == true), "wrong visibility for " .. unit) end
end
local function checkMode(enabled, filter)
    for unit, card in pairs(cards) do
        assert(card.debuffs.enabled == enabled and (not filter or card.debuffs.filter == filter), "wrong aura mode for " .. unit)
    end
end
checkShown("player")
checkMode(true, "HARMFUL|RAID") -- Mode selected before the cards appeared.
PadreUnitFramesSettings = { debuffMode = "off", preserved = true }
fire("ADDON_LOADED", "Unrelated")
checkMode(true, "HARMFUL|RAID")
fire("ADDON_LOADED", "Padre_UnitFrames")
checkMode(false)
assert(namespace.auras.getMode() == "off" and PadreUnitFramesSettings.preserved)

combat = true
roster("party", "party1", "party2")
checkShown("player", "party1", "party2")
roster("party", "party1", "party2", "party3", "party4")
checkShown("player", "party1", "party2", "party3", "party4")
fire("SPELLS_CHANGED")
for unit, card in pairs(cards) do
    local unitData = data[unit]
    local name, target = card.labels[1], card.labels[2]
    local health, mana = card.bars[1], card.bars[2]
    assert(name.text == unitData.name and target.alphaInput[1] == unitData.compared)
    local range = card.range.labels[1].alphaInput
    if unit == "player" then
        assert(card.range.alphaInput[1] == false)
    else
        assert(card.range.alphaInput[1] == unitData.checked)
        assert(range[1] == unitData.inRange and range[2] == 0 and range[3] == 1)
    end
    assert(health.max == unitData.maxHP and health.value == unitData.hp)
    assert(mana.shown and mana.max == unitData.maxMP and mana.value == unitData.mp)
    assert(card.debuffs.refreshes == 3, "refresh each aura container once per roster or spell event")
    card.scripts.OnEnter(card)
    assert(GameTooltip.shown and GameTooltip.unit == unit)
    card.scripts.OnLeave(card)
    assert(not GameTooltip.shown)
end
-- Unit events update only the card for that token.
local party1, party2 = cards.party1, cards.party2
data.party1.dead, data.party2.dead, data.party2.powerType = true, true, 1
fire("UNIT_HEALTH", "party2")
assert(party1.labels[3].text == "" and party2.labels[3].text == "Dead" and not party2.bars[2].shown)
data.party2.connected = false
fire("UNIT_CONNECTION", "party2")
assert(party2.labels[3].text == "Offline")
hasTarget = false
fire("PLAYER_TARGET_CHANGED")
for _, card in pairs(cards) do assert(card.labels[2].alphaInput[1] == false) end

roster("party", "party2", "party4")
checkShown("player", "party2", "party4")
party2.scripts.OnEnter(party2)
roster("raid", "party1", "party2", "party3", "party4")
checkShown()
assert(not GameTooltip.shown)
roster("solo")
checkShown("player")
assert(party2.point[4] == seats.party2[1] and party2.attrs.unit == "party2", "changing roster must not reseat cards")

mode("all")
assert(SLASH_PADREUNITFRAMES1 == "/padreuf")
checkMode(true, "HARMFUL|DISPELLABLE")
mode("mine")
checkMode(true, "HARMFUL|RAID")
mode("off")
checkMode(false)
assert(PadreUnitFramesSettings.debuffMode == "off")
mode("unknown")
checkMode(false)
mode("all")
checkMode(true, "HARMFUL|DISPELLABLE")
local printResult, messages = print, {}
print = function(message) messages[#messages + 1] = message end
mode("seats")
assert(messages[1]:find("readback-unavailable", 1, true))
PadreGetRaidSeatSnapshot = function() return nil, "unsupported-layout" end
mode("seats")
assert(messages[2]:find("unsupported-layout", 1, true))
PadreGetRaidSeatSnapshot = function()
    return { L3 = { "player", false, "raid2", false, false }, R3 = { "raid5", false, false, false, false } }
end
local secretName = opaque()
UnitName = function(unit) return unit == "raid2" and secretName or unit end
issecretvalue = function(value) return value == secretName end
mode("seats")
assert(messages[3]:find("L3 center=player:player up=- right=raid2 down=- left=-", 1, true))
assert(messages[4]:find("R3 center=raid5:raid5 up=- right=- down=- left=-", 1, true))
checkMode(true, "HARMFUL|DISPELLABLE")
checkShown("player")
print = printResult
print("unit-frames proof: passed (party cross, mocked API boundary and raid seat inspection)")
