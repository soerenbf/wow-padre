-- Run from the repo root: lua tests/unit-frames-proof.lua
-- Check the addon/native API boundary; the mock does not implement secure actions or aura filtering.
local function noop() end
local combat = true
local events, loader, card, auras, bars, labels
bars, labels = {}, {}
local function widget()
    return {
        scripts = {}, attrs = {}, shown = true,
        SetPoint = noop, SetAllPoints = noop, SetSize = noop, SetHeight = noop,
        SetWidth = noop, SetJustifyH = noop, SetColorTexture = noop,
        SetStatusBarTexture = noop, SetStatusBarColor = noop,
        SetScript = function(self, key, handler) self.scripts[key] = handler end,
        SetAttribute = function(self, key, value) assert(not combat); self.attrs[key] = value end,
        SetText = function(self, text) self.text = text end,
        SetAlphaFromBoolean = function(self, value, yes, no) self.alphaInput = { value, yes, no } end,
        IsShown = function(self) return self.shown end,
        SetShown = function(self, flag) assert(self ~= card or not combat); self.shown = flag end,
        Hide = function(self) self:SetShown(false) end,
        CreateTexture = widget,
        CreateFontString = function()
            local label = widget()
            labels[#labels + 1] = label
            return label
        end,
    }
end
UIParent = {}
Enum = { PowerType = { Mana = 0 }, CustomAuraButtonDispelTypeTextureStyle = { BorderWithIcon = 1 } }
SlashCmdList = {}
function InCombatLockdown() return combat end
local function party1(value) assert(value == "party1", "must use the fixed seat token"); return value end
function CreateFrame(kind, name, parent, template)
    local frame = widget()
    if kind == "Button" then
        assert(not combat and not card and name == "PadreUnitFramesParty1")
        assert(parent == UIParent and template == "SecureUnitButtonTemplate")
        card = frame
        frame.RegisterForClicks = function(self, ...) assert(not combat); self.clicks = { ... } end
    elseif kind == "AuraContainer" then
        assert(not combat and not auras and parent == card and template == "CustomAuraContainerTemplate")
        auras = frame
        frame.SetUnit = function(_, unit) party1(unit) end
        frame.SetEditModePreviewEnabled = function(_, enabled) assert(enabled == false) end
        frame.SetEnabled = function(self, flag) self.enabled = flag end
        frame.SetAuraGroupFilterString = function(self, key, filter)
            assert(key == "debuffs")
            self.filter = filter
        end
        frame.UpdateAllAuras = function(self) self.updated = true end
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
        end
    elseif kind == "StatusBar" then
        assert(parent == card)
        bars[#bars + 1] = frame
        frame.SetMinMaxValues = function(self, min, max) assert(min == 0); self.max = max end
        frame.SetValue = function(self, value) self.value = value end
    elseif kind == "Frame" and not parent then
        if not loader then loader = frame else assert(not events); events = frame end
        local registered = {}
        frame.registered = registered
        frame.RegisterEvent = function(_, event) registered[event] = true end
        frame.UnregisterEvent = function(_, event) registered[event] = nil end
        frame.RegisterUnitEvent = function(_, event, unit) registered[event] = party1(unit) end
    else
        assert(kind == "Frame" and parent == card)
    end
    return frame
end
function RegisterStateDriver(frame, state, rule)
    assert(not combat and frame == card and state == "visibility")
    assert(rule == "[group:raid] hide; [@party1,exists] show; hide")
end

local function opaque()
    local function fail() error("mock restricted value inspected") end
    return setmetatable({}, { __index = fail, __lt = fail, __le = fail, __add = fail, __sub = fail,
        __div = fail, __mul = fail, __concat = fail, __tostring = fail })
end
local name, hp, maxHP, mp, maxMP, compared, inRange, checked = opaque(), opaque(), opaque(), opaque(),
    opaque(), opaque(), opaque(), opaque()
local connected, dead, powerType, hasTarget = true, false, Enum.PowerType.Mana, true
function UnitExists(unit) if unit == "target" then return hasTarget end; return party1(unit) ~= nil end
function UnitName(unit) party1(unit); return name, "Realm" end
function UnitHealth(unit) party1(unit); return hp end
function UnitHealthMax(unit) party1(unit); return maxHP end
function UnitPowerType(unit) party1(unit); return powerType end
function UnitPower(unit, power) party1(unit); assert(power == Enum.PowerType.Mana); return mp end
function UnitPowerMax(unit, power) party1(unit); assert(power == Enum.PowerType.Mana); return maxMP end
function UnitIsConnected(unit) party1(unit); return connected end
function UnitIsDeadOrGhost(unit) party1(unit); return dead end
function UnitIsUnit(unit, other) party1(unit); assert(hasTarget and other == "target"); return compared end
function UnitInRange(unit) party1(unit); return inRange, checked end
GameTooltip = {
    SetOwner = function(self, owner) assert(owner == card); self.owner = owner end,
    IsOwned = function(self, owner) return self.owner == owner end,
    SetUnit = function(self, unit) self.unit = party1(unit); return true end,
    Show = function(self) assert(self.owner == card); self.shown = true end,
    Hide = function(self) self.shown, self.owner = false, nil end,
}

local namespace = {}
PadreUnitFramesSettings = nil
for line in io.lines("Padre_UnitFrames/Padre_UnitFrames.toc") do
    local file = line:match("^(%S+%.lua)$")
    if file then assert(loadfile("Padre_UnitFrames/" .. file))("Padre_UnitFrames", namespace) end
end
assert(events.registered.PLAYER_REGEN_ENABLED and not card, "defer secure setup during lockdown")
local mode = SlashCmdList.PADREUNITFRAMES
mode("mine")
assert(not card and not auras, "selecting a mode must not force card creation in combat")
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(auras.enabled and auras.filter == "HARMFUL|RAID", "apply queued aura mode when the card appears")
-- SavedVariables arrive after all TOC scripts, with an already attached container.
PadreUnitFramesSettings = { debuffMode = "off", preserved = true }
loader.scripts.OnEvent(loader, "ADDON_LOADED", "Unrelated")
assert(auras.enabled and loader.registered.ADDON_LOADED)
loader.scripts.OnEvent(loader, "ADDON_LOADED", "Padre_UnitFrames")
assert(not auras.enabled and namespace.auras.getMode() == "off" and PadreUnitFramesSettings.preserved)
assert(not loader.registered.ADDON_LOADED)
mode("mine")
assert(auras.enabled and auras.filter == "HARMFUL|RAID")
assert(not events.registered.PLAYER_REGEN_ENABLED and not card.shown)
assert(card.attrs.unit == "party1" and card.attrs["*type1"] == "target" and card.attrs["*type2"] == "togglemenu")
assert(card.clicks[1] == "LeftButtonUp" and card.clicks[2] == "RightButtonUp" and not card.scripts.OnClick)

card.shown = true -- Simulate secure visibility; addon Lua must not show/hide the card in combat.
combat = true
card.scripts.OnShow(card)
assert(labels[1].text == name and labels[2].alphaInput[1] == compared)
assert(labels[4].alphaInput[1] == inRange and labels[4].alphaInput[2] == 0 and labels[4].alphaInput[3] == 1)
assert(bars[1].max == maxHP and bars[1].value == hp)
assert(bars[2].shown and bars[2].max == maxMP and bars[2].value == mp)
assert(events.registered.UNIT_IN_RANGE_UPDATE == "party1")
card.scripts.OnEnter(card)
assert(GameTooltip.shown and GameTooltip.unit == "party1")
card.scripts.OnLeave(card)
assert(not GameTooltip.shown)
dead, powerType, hasTarget = true, 1, false
events.scripts.OnEvent(events, "UNIT_HEALTH")
assert(labels[3].text == "Dead" and not bars[2].shown and labels[2].alphaInput[1] == false)
connected = false
events.scripts.OnEvent(events, "UNIT_CONNECTION")
assert(labels[3].text == "Offline")
events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
assert(auras.updated)

mode("all")
assert(SLASH_PADREUNITFRAMES1 == "/padreuf" and auras.enabled and auras.filter == "HARMFUL|DISPELLABLE")
mode("mine")
assert(auras.enabled and auras.filter == "HARMFUL|RAID")
mode("off")
assert(not auras.enabled and PadreUnitFramesSettings.debuffMode == "off")
mode("unknown")
assert(not auras.enabled)
mode("all")
assert(auras.enabled and auras.filter == "HARMFUL|DISPELLABLE")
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
UnitName = function(unit) return unit == "raid2" and name or unit end
issecretvalue = function(value) return value == name end
mode("seats")
assert(messages[3]:find("L3 center=player:player up=- right=raid2 down=- left=-", 1, true))
assert(messages[4]:find("R3 center=raid5:raid5 up=- right=- down=- left=-", 1, true))
assert(auras.enabled and auras.filter == "HARMFUL|DISPELLABLE" and card.attrs.unit == "party1")
print = printResult
print("unit-frames proof: passed (mocked API boundary and raid seat inspection)")
