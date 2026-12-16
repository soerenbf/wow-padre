-- Run from the repo root: lua tests/unit-frames-proof.lua
-- Mock the addon/native API boundary, not secure actions or aura filtering.
local function noop() end
local combat, group, occupied = true, "solo", { player = true }
local eventFrames, buttons = {}, {}
local cross, movers, grid = nil, {}, nil
local settingsPane = { GetFrameLevel = function() return 5 end }
local function unprotected(self) assert(not combat or not (self.secure or self.protected), "protected mutation in combat") end
local function widget()
    return {
        scripts = {}, attrs = {}, labels = {}, bars = {}, textures = {}, points = {}, shown = true,
        SetPoint = function(self, anchor, ...) unprotected(self); self.point = { anchor, ... }; self.points[anchor] = self.point end,
        ClearAllPoints = function(self) unprotected(self); self.point, self.nativeX, self.nativeY, self.points = nil, nil, nil, {} end,
        SetSize = function(self, ...) unprotected(self); self.size = { ... } end,
        GetSize = function(self)
            if self.bounds then return self.bounds:GetSize() end
            return self.size[1], self.size[2]
        end,
        SetClampedToScreen = function(self, flag) unprotected(self); self.clamped = flag end,
        SetMovable = function(self, flag) self.movable = flag end,
        SetFrameStrata = function(self, strata) unprotected(self); self.strata = strata end,
        SetFrameLevel = function(self, level) self.level = level end,
        EnableMouse = function(self, flag) self.mouse = flag end,
        GetCenter = function(self) return self.nativeX or self.point[2]:GetCenter() + self.point[4] end,
        GetTop = function(self) return self.nativeY or self.point[2]:GetTop() + self.point[5] end,
        StartMoving = function(self) unprotected(self); assert(self.movable and not self.moving); self.moving = true end,
        StopMovingOrSizing = function(self) unprotected(self); assert(self.moving); self.moving = false end,
        SetAllPoints = function(self, frame) self.bounds = frame end,
        SetHeight = function(self, height) self.height = height end,
        SetWidth = function(self, width) self.width = width end,
        SetJustifyH = function(self, justify) self.justify = justify end,
        SetWordWrap = function(self, wrap) self.wrap = wrap end,
        GetFont = function() return "mock font path", 12 end,
        SetFont = function(self, font, size, flags) assert(font == "mock font path" and size == 12); self.fontFlags = flags end,
        SetColorTexture = function(self, ...) self.color = { ... } end,
        SetTextColor = function(self, ...) self.textColor = { ... } end,
        SetStatusBarTexture = noop, SetStatusBarColor = function(self, ...) self.barColor = { ... } end, SetTexture = noop,
        SetScript = function(self, key, handler) self.scripts[key] = handler end,
        SetAttribute = function(self, key, value) assert(not combat); self.attrs[key] = value end,
        SetText = function(self, text) self.text = text end,
        SetAlphaFromBoolean = function(self, value, yes, no) self.alphaInput = { value, yes, no } end,
        IsShown = function(self) return self.shown end,
        SetShown = function(self, flag)
            unprotected(self)
            if flag == self.shown then return end
            self.shown = flag
            local handler = self.scripts[flag and "OnShow" or "OnHide"]
            if handler then handler(self) end
        end,
        Hide = function(self) self:SetShown(false) end,
        Show = function(self) self:SetShown(true) end,
        RegisterForClicks = function(self, ...) unprotected(self); self.clicks = { ... } end,
        RegisterForDrag = function(self, button) assert(not self.secure); self.dragButton = button end,
        CreateTexture = function(self)
            local texture = widget()
            self.textures[#self.textures + 1] = texture
            return texture
        end,
        CreateFontString = function(self)
            local label = widget()
            self.labels[#self.labels + 1] = label
            return label
        end,
    }
end
local viewportWidth, viewportHeight = 2400, 768
UIParent = { GetCenter = function() return viewportWidth / 2, viewportHeight / 2 end,
    GetTop = function() return viewportHeight end, GetSize = function() return viewportWidth, viewportHeight end }
Enum = { PowerType = { Mana = 0 }, CustomAuraButtonDispelTypeTextureStyle = { BorderWithIcon = 1 } }
SlashCmdList = {}
function InCombatLockdown() return combat end
function IsInRaid() return group == "raid" end
function IsInGroup() return group ~= "solo" end
function CreateFrame(kind, name, parent, template)
    local frame = widget()
    if template == "SecureUnitButtonTemplate" then
        assert(kind == "Button" and not combat and name and not buttons[name])
        assert(parent == cross and cross ~= UIParent)
        buttons[name], frame.secure, parent.protected = frame, true, true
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
            assert(options.maxFrameCount == 7)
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
        assert(parent.secure or parent.statusBar)
        frame.statusBar = true
        parent.bars[#parent.bars + 1] = frame
        frame.SetMinMaxValues = function(self, min, max) assert(min == 0); self.max = max end
        frame.SetValue = function(self, value) self.value = value end
    elseif kind == "Frame" and parent == UIParent then
        assert(not combat and not grid)
        if not cross then cross = frame elseif #movers < 2 then movers[#movers + 1] = frame else grid = frame end
    elseif kind == "Frame" and (parent == movers[1] or parent == movers[2]) and parent then
        assert(not combat and not parent.protected)
    elseif kind == "Frame" and not parent then
        eventFrames[#eventFrames + 1] = frame
        local registered = {}
        frame.registered = registered
        frame.RegisterEvent = function(_, event) registered[event] = true end
        frame.UnregisterEvent = function(_, event) registered[event] = nil end
        frame.RegisterUnitEvent = function(_, event, unit) registered[event] = unit end
    else
        assert(kind == "Frame" and parent.statusBar)
        parent.range = frame
    end
    return frame
end

local function opaque()
    local function fail() error("mock restricted value inspected") end
    return setmetatable({}, { __index = fail, __lt = fail, __le = fail, __add = fail, __sub = fail,
        __div = fail, __mul = fail, __concat = fail, __tostring = fail })
end
local seats = { player = { 0, -108 }, party1 = { 0, 0 }, party2 = { 108, -108 },
    party3 = { 0, -216 }, party4 = { -108, -108 } }
local data = {}
for unit in pairs(seats) do
    data[unit] = { name = opaque(), hp = opaque(), maxHP = opaque(), mp = opaque(), maxMP = opaque(),
        compared = opaque(), inRange = opaque(), checked = opaque(), connected = true, powerType = Enum.PowerType.Mana }
end
local hasTarget = true
local secretClass, secretName = "SECRET_CLASS", opaque()
RAID_CLASS_COLORS = setmetatable({ PRIEST = { r = 1, g = 1, b = 1 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 } }, {
    __index = function(_, class) assert(class ~= secretClass, "looked up a secret class token") end,
})
data.player.class, data.party1.class, data.party2.class, data.party3.class = "PRIEST", "MAGE", secretClass, "UNKNOWN"
function issecretvalue(value) return value == secretClass or value == secretName end
function UnitClass(unit) return nil, data[unit].class end
local glyphs = { PADDUP = "|A:MockDPadUp:18:18|a", PADDRIGHT = "|TMockDPadRight:18:18|t", PADDDOWN = "PADDDOWN" }
function GetBindingText(key, mode)
    assert(mode == 1 and (glyphs[key] or key == "PADDLEFT"), "use only the fixed D-pad labels")
    return glyphs[key]
end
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
    local shown = group ~= "raid" and UnitExists(card.attrs.unit)
    if card.attrs.unit == "player" and group == "solo" then
        shown = card.soloRule == "show" or card.soloRule == "[combat] hide; show" and not combat
    end
    if shown == card.shown then return end
    card.shown = shown
    card.scripts[shown and "OnShow" or "OnHide"](card)
end
function RegisterStateDriver(card, state, rule)
    assert(not combat and card.secure and state == "visibility")
    if card.attrs.unit == "player" then
        card.soloRule = rule:match("^%[group:raid%] hide; %[group:party%] show; (.+)$")
        assert(card.soloRule == "hide" or card.soloRule == "show" or card.soloRule == "[combat] hide; show")
    else
        local unit = rule:match("^%[group:raid%] hide; %[@(%w+),exists%] show; hide$")
        assert(seats[unit] and unit == card.attrs.unit, "visibility must follow the button's fixed unit")
    end
    applyVisibility(card)
end
local function fire(event, arg)
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        for _, card in pairs(buttons) do applyVisibility(card) end
    end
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

local function loadCompanion()
    local namespace = {}
    eventFrames, buttons = {}, {}
    cross, movers, grid = nil, {}, nil
    for line in io.lines("Padre_UnitFrames/Padre_UnitFrames.toc") do
        local file = line:match("^(%S+%.lua)$")
        if file then assert(loadfile("Padre_UnitFrames/" .. file))("Padre_UnitFrames", namespace) end
    end
    return namespace
end
PadreUnitFramesSettings = nil
local namespace = loadCompanion()
assert(not cross and not PadreUnitFramesSettings, "wait for SavedVariables")
PadreUnitFramesSettings = { debuffMode = "off", preserved = true }
fire("ADDON_LOADED", "Unrelated")
assert(not cross and namespace.auras.getMode() == "all")
fire("ADDON_LOADED", "Padre_UnitFrames")
assert(not cross and not next(buttons), "defer secure setup during lockdown")
assert(not namespace.toggleMove(settingsPane))
local mode = SlashCmdList.PADREUNITFRAMES
mode("mine")
assert(not next(buttons), "selecting a mode must not force card creation in combat")
combat = false
fire("PLAYER_REGEN_ENABLED")
local left, right = movers[1], movers[2]
local function checkPosition(frame, x, y)
    assert(frame.point[1] == "TOP" and frame.point[2] == UIParent and frame.point[3] == "TOP")
    assert(frame:GetCenter() - UIParent:GetCenter() == x and frame:GetTop() - UIParent:GetTop() == y)
end
checkPosition(cross, 0, -39)
checkPosition(left, 0, -39)
checkPosition(right, 324, -39)
assert(cross.clamped and left.clamped and right.clamped and not right.shown and not grid.shown)
assert(not PadreUnitFramesSettings.position and not PadreUnitFramesSettings.rightPosition)

local cards = {}
for _, card in pairs(buttons) do
    local unit = card.attrs.unit
    local seat = seats[unit]
    assert(seat and not cards[unit], "one card per fixed unit")
    cards[unit] = card
    local point = card.point
    assert(point[1] == "TOP" and point[2] == cross and point[3] == "TOP")
    assert(point[4] == seat[1] and point[5] == seat[2], "wrong position for " .. unit)
    assert(card.attrs["*type1"] == "target" and card.attrs["*type2"] == "togglemenu")
    assert(card.clicks[1] == "LeftButtonUp" and card.clicks[2] == "RightButtonUp" and not card.scripts.OnClick)
    assert(not card.dragButton and not card.scripts.OnDragStart and not card.scripts.OnDragStop)
    assert(card.size[1] == 92 and card.size[2] == card.size[1])
    local debuffs = card.debuffs
    assert(debuffs.point[1] == "TOPLEFT" and debuffs.point[2] == card and debuffs.point[3] == "BOTTOMLEFT")
    assert(debuffs.unit == unit and debuffs.rowWidth + debuffs.point[4] <= card.size[1])
end
for unit in pairs(seats) do assert(cards[unit], "missing card for " .. unit) end
local gap = cards.party2.point[4] - cards.player.size[1]
assert(gap == 16 and -cards.party4.point[4] - cards.player.size[1] == gap)
local function checkVerticalGap(above, below)
    assert(above.point[5] - above.size[2] - below.point[5] == gap)
    assert(gap > above.debuffs.rowHeight - above.debuffs.point[5], "debuff row overlaps the card below")
end
checkVerticalGap(cards.party1, cards.player)
checkVerticalGap(cards.player, cards.party3)
local bottom = cards.party3
assert(cross.size[1] == 3 * bottom.size[1] + 2 * gap)
assert(cross.size[2] == -bottom.point[5] + bottom.size[2] + bottom.debuffs.rowHeight - bottom.debuffs.point[5])
for _, mover in ipairs(movers) do assert(mover.size[1] == cross.size[1] and mover.size[2] == cross.size[2]) end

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
checkShown()
checkMode(true, "HARMFUL|RAID") -- Mode selected before the cards appeared.
assert(PadreUnitFramesSettings.preserved)

local bindingSettings = { unchanged = true }
PadreSettings = bindingSettings
local editing
namespace.onMoveChanged = function(active) editing = active end
local function toggleMove()
    return namespace.toggleMove(settingsPane)
end
local function checkEdit(active)
    assert(right.shown == active and grid.shown == active and editing == active)
    for i, mover in ipairs(movers) do
        assert(mover.stick.shown == active and mover.stick.text == (i == 1 and "L3" or "R3"))
        assert(not mover.moving and not mover.scripts.OnUpdate and mover.mouse == false)
        for _, grab in ipairs(mover.grabs) do assert(grab.shown == active) end
    end
end
local units = { "player", "party1", "party2", "party3", "party4" }
local function checkEmpty(mover, ...)
    local expected = {}
    for _, i in ipairs({ ... }) do expected[i] = true end
    for i, placeholder in ipairs(mover.placeholders) do
        assert((mover.shown and placeholder.shown) == (expected[i] == true), "wrong placeholder visibility for " .. units[i])
    end
end
local function choose(key, value)
    assert(namespace.setPreference(key, value))
    namespace.refreshVisibility()
end
local function startDrag(mover, seat)
    local grab = mover.grabs[seat]
    grab.scripts.OnDragStart(grab)
    assert(mover.moving)
    return grab
end
local function dragTo(mover, x, y, update)
    assert(mover.moving)
    mover.nativeX, mover.nativeY = UIParent:GetCenter() + x, UIParent:GetTop() + y
    if update ~= false and mover.scripts.OnUpdate then mover.scripts.OnUpdate(mover) end
end
local function drop(grab)
    grab.scripts.OnDragStop(grab)
    checkEdit(true)
end

checkEmpty(left)
checkEmpty(right)
choose("showWhenSolo", true)
checkShown("player")
checkEmpty(left)
choose("showWhenSolo", false)
choose("emptySeats", "hide")
checkShown()
assert(toggleMove())
checkEdit(true)
checkShown("player")
checkEmpty(left, 2, 3, 4, 5)
checkEmpty(right, 1, 2, 3, 4, 5)
assert(grid.bounds == UIParent and grid.mouse == false and grid.strata == "BACKGROUND")
local lineCount = #grid.textures
assert(lineCount > 2 and grid.textures[1].size[2] == 768 and grid.textures[lineCount].size[1] == 2400)
assert(4 * (grid.textures[2].point[4] - grid.textures[1].point[4]) == cards.party2.point[4])
grid.scripts.OnSizeChanged(grid, 800, 600)
assert(grid.textures[1].size[2] == 600 and not grid.textures[lineCount].shown)
grid.scripts.OnSizeChanged(grid, 2400, 768)
assert(#grid.textures == lineCount and grid.textures[lineCount].shown, "resize reuses grid lines")
local symbols = { "+", glyphs.PADDUP, glyphs.PADDRIGHT, "Down", "Left" }
for _, mover in ipairs(movers) do
    assert(mover.strata == "DIALOG")
    local upper = mover.grabs[2]
    assert(upper.labels[1] == mover.stick and upper.level == settingsPane:GetFrameLevel(),
        "stick labels must be drawn on the raised drag layer")
    for i, unit in ipairs(units) do
        local placeholder, grab, card = mover.placeholders[i], mover.grabs[i], cards[unit]
        assert(placeholder.mouse == false and not placeholder.dragButton and not placeholder.scripts.OnClick)
        assert(placeholder.point[1] == "TOP" and placeholder.point[2] == mover and placeholder.point[3] == "TOP")
        assert(placeholder.point[4] == card.point[4] and placeholder.point[5] == card.point[5])
        assert(placeholder.size[1] == card.size[1] and placeholder.size[2] == card.size[2])
        assert(placeholder.labels[1].text == symbols[i])
        local color = placeholder.textures[1].color
        assert(color[1] == color[2] and color[2] == color[3] and color[4] > 0 and color[4] < 1)
        assert(grab.bounds == placeholder and grab.level == settingsPane:GetFrameLevel())
        local surface = grab.textures[1]
        assert(surface and surface.bounds == grab and surface.color[4] > 0 and surface.color[4] < 1,
            "each drag hitbox needs its own visible surface, even over settings or an occupied card")
        assert(grab.mouse and grab.dragButton == "LeftButton")
    end
end
glyphs.PADDDOWN = "|A:MockDPadDown:18:18|a"
fire("GAME_PAD_ACTIVE_CHANGED")
assert(left.placeholders[4].labels[1].text == glyphs.PADDDOWN and right.placeholders[4].labels[1].text == glyphs.PADDDOWN)
checkEdit(true)
local grab = startDrag(left, 2)
dragTo(left, 93, -122)
checkPosition(cross, 93, -122)
checkPosition(right, 324, -39)
dragTo(left, 140, -170, false) -- Drop reads final native position even without another OnUpdate.
drop(grab)
checkPosition(cross, 140, -170)
grab = startDrag(right, 5)
dragTo(right, 550, -220)
drop(grab)
checkPosition(cross, 140, -170)
checkPosition(right, 550, -220)
assert(not PadreUnitFramesSettings.position and not PadreUnitFramesSettings.rightPosition, "drops must not save")
assert(toggleMove())
checkEdit(false)
checkShown()
checkEmpty(left)
local saved, savedRight = PadreUnitFramesSettings.position, PadreUnitFramesSettings.rightPosition
assert(saved.x == 140 and saved.y == -170 and savedRight.x == 550 and savedRight.y == -220)
local function checkSaved()
    assert(PadreUnitFramesSettings.position == saved and PadreUnitFramesSettings.rightPosition == savedRight)
    assert(PadreUnitFramesSettings.showWhenSolo == false and PadreUnitFramesSettings.emptySeats == "hide"
        and PadreUnitFramesSettings.debuffMode == "mine" and PadreUnitFramesSettings.preserved and PadreSettings == bindingSettings)
end
local function checkRestored()
    checkPosition(cross, saved.x, saved.y)
    checkPosition(left, saved.x, saved.y)
    checkPosition(right, savedRight.x, savedRight.y)
    checkSaved()
end
checkRestored()
grab.scripts.OnDragStart(grab)
assert(not right.moving, "locked cards must not start a drag")
for unit, card in pairs(cards) do
    assert(card.point[2] == cross and card.point[4] == seats[unit][1] and card.point[5] == seats[unit][2])
    assert(card.attrs.unit == unit and card.attrs["*type1"] == "target" and card.attrs["*type2"] == "togglemenu")
end

assert(toggleMove())
grab = startDrag(left, 3)
dragTo(left, 160, -190)
drop(grab)
grab = startDrag(right, 1)
dragTo(right, 520, -180)
namespace.cancelMove()
grab.scripts.OnDragStop(grab) -- A late mouse release must not reapply the cancelled draft.
checkEdit(false)
checkShown()
checkRestored()

assert(toggleMove())
grab = startDrag(right, 4)
dragTo(right, 520, -180)
drop(grab)
grab = startDrag(left, 1)
dragTo(left, 180, -200)
combat = true
dragTo(left, 200, -220) -- Lockdown may start before its event reaches the mover.
checkPosition(cross, 180, -200)
fire("PLAYER_REGEN_DISABLED")
checkEdit(false)
checkShown()
checkEmpty(left)
assert(not toggleMove())
grab.scripts.OnDragStop(grab)
checkPosition(cross, 180, -200)
checkSaved()
combat = false
fire("PLAYER_REGEN_ENABLED")
checkRestored()
checkEdit(false)

roster("party", "party1", "party2")
checkShown("player", "party1", "party2")
checkEmpty(left)
assert(toggleMove())
checkEmpty(left, 4, 5)
checkEmpty(right, 1, 2, 3, 4, 5)
roster("raid")
checkShown()
checkEmpty(left, 1, 2, 3, 4, 5)
namespace.cancelMove()
checkEdit(false)
checkEmpty(left)
checkEmpty(right)
checkRestored()
choose("emptySeats", "show")
roster("solo")
checkEmpty(left)

-- Keep the existing aura refresh assertions independent of the movement roster changes.
for _, card in pairs(cards) do card.debuffs.refreshes = 0 end
combat = true
roster("party", "party1", "party2")
checkShown("player", "party1", "party2")
checkEmpty(left, 4, 5)
roster("party", "party1", "party2", "party3", "party4")
checkShown("player", "party1", "party2", "party3", "party4")
checkEmpty(left)
fire("SPELLS_CHANGED")
local function checkHealthColor(card, r, g, b)
    local health = card.bars[1]
    local fill, depleted = health.barColor, health.textures[1].color
    assert(fill[1] == r and fill[2] == g and fill[3] == b)
    assert(depleted[1] > 0 and depleted[2] > 0 and depleted[3] > 0)
end
for unit, card in pairs(cards) do
    local unitData = data[unit]
    local health = card.bars[1]
    local name, target = health.labels[1], health.labels[2]
    local rangeFrame, mana = health.range, health.bars[1]
    assert(name.text == unitData.name and target.alphaInput[1] == unitData.compared)
    local range = rangeFrame.labels[1].alphaInput
    if unit == "player" then
        assert(rangeFrame.alphaInput[1] == false)
    else
        assert(rangeFrame.alphaInput[1] == unitData.checked)
        assert(range[1] == unitData.inRange and range[2] == 0 and range[3] == 1)
    end
    assert(health.max == unitData.maxHP and health.value == unitData.hp)
    assert(mana.shown and mana.max == unitData.maxMP and mana.value == unitData.mp and mana.height == 3)
    assert(mana.points.BOTTOMLEFT[2] == health and mana.points.BOTTOMRIGHT[2] == health)
    local tl, br = health.points.TOPLEFT, health.points.BOTTOMRIGHT
    assert(tl[2] == card and tl[4] == 1 and tl[5] == -1 and br[2] == card and br[4] == -1 and br[5] == 1)
    assert(name.point[1] == "CENTER" and name.justify == "CENTER" and name.fontFlags == "OUTLINE" and not name.wrap
        and name.width < card.size[1])
    assert(target.textColor[1] > rangeFrame.labels[1].textColor[1])
    checkHealthColor(card, 0.20, 0.70, 0.35)
    assert(card.debuffs.refreshes == 3, "refresh each aura container once per roster or spell event")
    card.scripts.OnEnter(card)
    assert(GameTooltip.shown and GameTooltip.unit == unit)
    card.scripts.OnLeave(card)
    assert(not GameTooltip.shown)
end
-- Unit events update only the card for that token.
local health1, health2 = cards.party1.bars[1], cards.party2.bars[1]
data.party1.dead, data.party2.dead, data.party2.powerType = true, true, 1
fire("UNIT_HEALTH", "party2")
assert(health1.labels[3].text == "" and health2.labels[3].text == "Dead" and not health2.bars[1].shown)
data.party2.connected = false
fire("UNIT_CONNECTION", "party2")
assert(health2.labels[3].text == "Offline")
hasTarget = false
fire("PLAYER_TARGET_CHANGED")
for _, card in pairs(cards) do assert(card.bars[1].labels[2].alphaInput[1] == false) end

assert(combat and namespace.setPreference("healthColor", "class"))
namespace.refreshHealthColors()
checkHealthColor(cards.player, 1, 1, 1)
checkHealthColor(cards.party1, 0.25, 0.78, 0.92)
for _, unit in ipairs({ "party2", "party3", "party4" }) do checkHealthColor(cards[unit], 0.20, 0.70, 0.35) end
assert(namespace.setPreference("healthColor", "default"))
namespace.refreshHealthColors()
checkHealthColor(cards.party1, 0.20, 0.70, 0.35)
assert(namespace.setPreference("healthColor", "class"))
namespace.refreshHealthColors()
data.party1.class = secretClass
fire("UNIT_NAME_UPDATE", "party1")
checkHealthColor(cards.party1, 0.20, 0.70, 0.35)

roster("party", "party2", "party4")
checkShown("player", "party2", "party4")
checkEmpty(left, 2, 4)
cards.party2.scripts.OnEnter(cards.party2)
roster("raid", "party1", "party2", "party3", "party4")
checkShown()
assert(not GameTooltip.shown)
checkEmpty(left)
roster("solo")
checkShown()
checkEmpty(left)
assert(cards.party2.point[4] == seats.party2[1] and cards.party2.attrs.unit == "party2", "changing roster must not reseat cards")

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
UnitName = function(unit) return unit == "raid2" and secretName or unit end
mode("seats")
assert(messages[3]:find("L3 center=player:player up=- right=raid2 down=- left=-", 1, true))
assert(messages[4]:find("R3 center=raid5:raid5 up=- right=- down=- left=-", 1, true))
checkMode(true, "HARMFUL|DISPELLABLE")
checkShown()
print = printResult

-- A secure solo visibility change waits until lockdown ends; saved checkbox is effective on reload.
choose("showWhenSolo", true)
checkShown()
combat = false
fire("PLAYER_REGEN_ENABLED")
checkShown("player")
choose("emptySeats", "hide")
mode("off")
local persisted = PadreUnitFramesSettings
PadreUnitFramesSettings = nil
namespace = loadCompanion()
assert(not cross and not PadreUnitFramesSettings)
PadreUnitFramesSettings = persisted
fire("ADDON_LOADED", "Padre_UnitFrames")
checkPosition(cross, 140, -170)
checkPosition(movers[2], 550, -220)
assert(not movers[2].shown and not grid.shown and namespace.auras.getMode() == "off")
assert(namespace.preferences.showWhenSolo and namespace.preferences.emptySeats == "hide" and persisted.preserved)
assert(namespace.preferences.healthColor == namespace.HealthColor.CLASS)
for _, card in pairs(buttons) do
    assert(not card.debuffs.enabled and card.shown == (card.attrs.unit == "player"))
    if card.shown then checkHealthColor(card, 1, 1, 1) end
end
assert(PadreSettings == bindingSettings)

-- Keep both old anchors and aura values without rewriting storage.
local legacy = { debuffMode = "mine", position = { x = 70, y = -80 }, rightPosition = { x = 628, y = -39 },
    emptySeats = "unknown", showWhenSolo = false, healthColor = "unknown" }
local legacyLeft, legacyRight = legacy.position, legacy.rightPosition
PadreUnitFramesSettings = legacy
GetBindingText = nil
namespace = loadCompanion()
fire("ADDON_LOADED", "Padre_UnitFrames")
checkPosition(cross, 70, -80)
checkPosition(movers[2], 628, -39)
assert(legacy.position == legacyLeft and legacy.rightPosition == legacyRight)
assert(namespace.auras.getMode() == "mine" and namespace.preferences.emptySeats == "show"
    and namespace.preferences.showWhenSolo == false and legacy.emptySeats == "unknown" and legacy.showWhenSolo == false)
assert(namespace.preferences.healthColor == namespace.HealthColor.DEFAULT and legacy.healthColor == "unknown")
assert(not namespace.setPreference("healthColor", "unknown") and not namespace.setPreference("showWhenSolo", "true")
    and not namespace.setPreference("debuffMode", "unknown"))
local ascii = { "+", "Up", "Right", "Down", "Left" }
for _, mover in ipairs(movers) do
    for i, placeholder in ipairs(mover.placeholders) do assert(placeholder.labels[1].text == ascii[i]) end
end
legacy.rightPosition = { x = math.huge, y = 0 }
namespace = loadCompanion()
fire("ADDON_LOADED", "Padre_UnitFrames")
checkPosition(cross, 70, -80)
checkPosition(movers[2], 394, -80)
for _, card in pairs(buttons) do assert(not card.shown) end

local function checkRightDefault(width, height, x, y, rx, ry)
    viewportWidth, viewportHeight = width, height
    local position = { x = x, y = y }
    PadreUnitFramesSettings = { position = position }
    namespace = loadCompanion()
    fire("ADDON_LOADED", "Padre_UnitFrames")
    assert(namespace.toggleMove(settingsPane))
    checkPosition(cross, x, y)
    checkPosition(movers[2], rx, ry)
    namespace.cancelMove()
    assert(PadreUnitFramesSettings.position == position and not PadreUnitFramesSettings.rightPosition)
end
checkRightDefault(1366, 768, 377, -230, 53, -230) -- Right-edge legacy L3: R3 fits on the left.
checkRightDefault(768, 768, 0, -39, 230, -377) -- Neither horizontal side fits, so stagger down.
checkRightDefault(768, 550, 80, -100, -230, -228) -- Neither axis has a full gap; take the farther edges.

-- Resize after restore; the old R3 offset overlaps L3 once the client clamps L3.
viewportWidth, viewportHeight = 1920, 768
local widePosition = { x = 620, y = -230 }
PadreUnitFramesSettings = { position = widePosition }
namespace = loadCompanion()
fire("ADDON_LOADED", "Padre_UnitFrames")
checkPosition(movers[2], 296, -230)
viewportWidth = 1366
movers[1].nativeX = UIParent:GetCenter() + 529
assert(namespace.toggleMove(settingsPane))
checkPosition(movers[1], 529, -230)
checkPosition(movers[2], 205, -230)
namespace.cancelMove()
assert(PadreUnitFramesSettings.position == widePosition and not PadreUnitFramesSettings.rightPosition)
print("unit-frames proof: passed (two-cross layout, preferences, mocked API boundary and raid seat inspection)")
