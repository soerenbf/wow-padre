-- Run from the repo root: lua tests/unit-frames-proof.lua
-- Mock the addon/native API boundary, not secure actions or aura filtering.
local function noop() end
local unpack = table.unpack or unpack
local combat, group, occupied = true, "solo", { player = true }
local eventFrames, buttons = {}, {}
local cross, movers, grid = nil, {}, nil
local settingsPane, sliders, partyCheckbox
local arena, editMode, editCallbacks, subgroupCount
local nameFontSize = 12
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
        SetMaxLines = function(self, lines) self.maxLines = lines end,
        SetBackdrop = function(self, info) self.backdrop = info end,
        SetBackdropBorderColor = function(self, ...) self.borderColor = { ... } end,
        SetAtlas = function(self, atlas) self.atlas = atlas end,
        SetVertexOffset = function(self, index, x, y)
            self.vertices = self.vertices or {}
            self.vertices[index] = { x, y }
        end,
        GetFont = function(self) return "mock font path", self.fontSize, self.fontFlags end,
        SetFont = function(self, font, size, flags)
            assert(font == "mock font path" and size > 0)
            self.fontSize, self.fontFlags = size, flags
        end,
        SetColorTexture = function(self, ...) self.color = { ... } end,
        SetTextColor = function(self, ...) self.textColor = { ... } end,
        SetStatusBarTexture = noop, SetStatusBarColor = function(self, ...) self.barColor = { ... } end, SetTexture = noop,
        SetScript = function(self, key, handler) self.scripts[key] = handler end,
        SetAttribute = function(self, key, value) assert(not combat); self.attrs[key] = value end,
        SetText = function(self, text) self.text = text end,
        SetAlpha = function(self, alpha) self.alpha = alpha end,
        SetIgnoreParentAlpha = function(self, ignore) self.ignoreParentAlpha = ignore end,
        SetAlphaFromBoolean = function(self, value, yes, no) self.alphaInput = { value, yes, no } end,
        IsShown = function(self) return self.shown end,
        IsVisible = function(self) return self.shown and (not self.parent or self.parent:IsVisible()) end,
        GetParent = function(self) return self.parent end,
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
            texture.parent = self
            self.textures[#self.textures + 1] = texture
            return texture
        end,
        CreateFontString = function(self, _, _, fontObject)
            local label = widget()
            label.fontSize = fontObject == "GameFontHighlight" and nameFontSize or 12
            self.labels[#self.labels + 1] = label
            return label
        end,
    }
end
settingsPane = widget()
settingsPane.GetFrameLevel = function() return 5 end
function UIDropDownMenu_SetWidth() end
function UIDropDownMenu_Initialize() end
function UIDropDownMenu_SetText() end
local viewportWidth, viewportHeight, hudVisible = 2400, 768, true
UIParent = { GetCenter = function() return viewportWidth / 2, viewportHeight / 2 end, IsVisible = function() return hudVisible end,
    GetTop = function() return viewportHeight end, GetSize = function() return viewportWidth, viewportHeight end }
Enum = { PowerType = { Mana = 0 }, CustomAuraButtonDispelTypeTextureStyle = { BorderWithIcon = 1 } }
AnchorUtil = { FlowDirection = { Right = "right", Left = "left", Down = "down", Up = "up" },
    FlowLayoutAxis = { Horizontal = 1 } }
AuraContainerSortMethod = { Default = 0 }
SlashCmdList = {}
function InCombatLockdown() return combat end
function IsInRaid() return group == "raid" end
function IsInGroup() return group ~= "solo" end
function IsActiveBattlefieldArena() return arena end
function GetNumSubgroupMembers()
    if subgroupCount then return subgroupCount end
    local count = 0
    for unit in pairs(occupied) do if unit ~= "player" then count = count + 1 end end
    return count
end
EditModeManagerFrame = { IsEditModeActive = function() return editMode end }
EventRegistry = { RegisterCallback = function(_, event, callback) editCallbacks[event] = callback end }
function CreateFrame(kind, name, parent, template)
    local frame = widget()
    frame.parent = parent
    if template == "SecureUnitButtonTemplate" then
        assert(kind == "Button" and not combat and name and not buttons[name])
        assert(parent == cross and cross ~= UIParent)
        buttons[name], frame.secure, parent.protected = frame, true, true
    elseif kind == "AuraContainer" then
        assert(not combat and parent.secure and template == "CustomAuraContainerTemplate")
        parent.auraContainers = parent.auraContainers or {}
        table.insert(parent.auraContainers, frame)
        frame.groups, frame.slots, frame.groupOrder, frame.enabled, frame.refreshes = {}, {}, {}, true, 0
        frame.SetUnit = function(self, unit) self.unit = unit end
        frame.SetEditModePreviewEnabled = function(_, enabled) assert(enabled == false) end
        frame.SetEnabled = function(self, flag) self.enabled = flag end
        frame.SetAuraGroupFilterString = function(self, key, filter) self.groups[key].filter = filter end
        frame.SetAuraGroupEnabled = function(self, key, enabled) self.groups[key].enabled = enabled end
        frame.SetAuraSlotEnabled = function(self, key, enabled) self.slots[key].enabled = enabled end
        frame.SetFlowLayoutAnchorPoint = function(self, anchor) self.flowAnchor = anchor end
        frame.SetFlowLayoutGrowthDirection = function(self, x, y) self.flowDirections = { x, y } end
        frame.SetFlowLayoutAxis = function(self, axis) self.flowAxis = axis end
        frame.SetFlowLayoutMaximumLineSize = function(self, size) self.flowLimit = size end
        frame.UpdateAllAuras = function(self) self.refreshes = self.refreshes + 1 end
        local function display(filter, options, count)
            local icons = {}
            for i = 1, count do
                local button = widget()
                button.auraButton, button.parent = true, frame
                button.SetIcon = function(self, icon) self.icon = icon end
                button.AddDispelTypeTexture = function(self, border, style)
                    assert(border ~= self.icon and style.style == Enum.CustomAuraButtonDispelTypeTextureStyle.BorderWithIcon)
                    self.dispel = border
                end
                button.SetDurationCooldown = function(self, cooldown) self.cooldown = cooldown end
                options.initializeFrame(button)
                assert(button.icon and button.mouse == false, "native icons must not intercept card clicks")
                icons[i] = button
            end
            return { filter = filter, options = options, icons = icons, button = icons[1], enabled = true }
        end
        frame.AddAuraGroup = function(self, key, filter, options)
            assert(not self.groups[key])
            self.groups[key] = display(filter, options, options.maxFrameCount)
            table.insert(self.groupOrder, key)
        end
        frame.AddAuraSlot = function(self, key, filter, options)
            assert(not self.slots[key])
            self.slots[key] = display(filter, options, 1)
            return self.slots[key].button
        end
    elseif kind == "Cooldown" then
        assert(parent.auraButton and template == "CooldownFrameTemplate")
        frame.SetDrawEdge = function(self, flag) self.edge = flag end
        frame.SetDrawBling = function(self, flag) self.bling = flag end
        frame.SetAllPoints = function(self) self.bounds = parent end
        frame.SetDrawSwipe = function(self, flag) self.swipe = flag end
        frame.SetReverse = function(self, flag) self.reverse = flag end
        frame.SetSwipeColor = function(self, ...) self.swipeColor = { ... } end
        frame.SetHideCountdownNumbers = function(self, flag) self.hideNumbers = flag end
    elseif kind == "StatusBar" then
        assert(parent.secure or parent.statusBar)
        frame.statusBar = true
        parent.bars[#parent.bars + 1] = frame
        frame.SetMinMaxValues = function(self, min, max) assert(min == 0); self.max = max end
        frame.SetValue = function(self, value) self.value = value end
    elseif kind == "Frame" and parent == UIParent then
        assert(not combat and not grid)
        if not cross then
            cross, frame.parent = frame, UIParent
        elseif #movers < 2 then movers[#movers + 1] = frame else grid = frame end
    elseif kind == "Frame" and (parent == movers[1] or parent == movers[2]) and parent then
        assert(not combat and not parent.protected)
    elseif parent == settingsPane then
        if kind == "Slider" then
            assert(template == "UISliderTemplateWithLabels")
            sliders[#sliders + 1] = frame
            frame.Low, frame.High, frame.Text = widget(), widget(), widget()
            frame.SetMinMaxValues = function(self, low, high) self.min, self.max = low, high end
            frame.SetValueStep = function(self, step) self.step = step end
            frame.SetObeyStepOnDrag = function(self, flag) self.obey = flag end
            frame.SetValue = function(self, value)
                assert(value >= self.min and value <= self.max)
                if value == self.value then return end
                self.value = value
                self.scripts.OnValueChanged(self, value)
            end
        elseif kind == "CheckButton" then
            frame.Text = widget()
            frame.Text.SetText = function(self, text)
                self.text = text
                if text == "Replace Blizzard party frames" then partyCheckbox = frame end
            end
            frame.SetChecked = function(self, checked) self.checked = checked end
            frame.GetChecked = function(self) return self.checked end
        end
    elseif kind == "Frame" and not parent then
        eventFrames[#eventFrames + 1] = frame
        local registered = {}
        frame.registered = registered
        frame.RegisterEvent = function(_, event) registered[event] = true end
        frame.UnregisterEvent = function(_, event) registered[event] = nil end
        frame.RegisterUnitEvent = function(_, event, unit) registered[event] = unit end
    else
        assert(kind == "Frame" and parent.statusBar)
        if not parent.targetCue then parent.targetCue = frame else parent.range = frame end
    end
    return frame
end

local function opaque()
    local function fail() error("mock restricted value inspected") end
    return setmetatable({}, { __index = fail, __lt = fail, __le = fail, __add = fail, __sub = fail,
        __div = fail, __mul = fail, __concat = fail, __tostring = fail })
end
local seats = { player = { 0, -1 }, party1 = { 0, 0 }, party2 = { 1, -1 },
    party3 = { 0, -2 }, party4 = { -1, -1 } }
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
local directions = { false, "up", "right", "down", "left" }
local function seatAtlas(direction) return "gamepad-actionbar-squareslot-generic-dpad" .. direction .. "-normal" end
C_Texture = { GetAtlasInfo = function(atlas)
    for i = 2, #directions do if atlas == seatAtlas(directions[i]) then return {} end end
    error("Unexpected atlas: " .. atlas)
end }
function GetBindingText() error("placeholder art must not depend on binding glyphs") end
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
    assert(card.point and card.size, "secure cards must be laid out before becoming visible")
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
    eventFrames, buttons, editCallbacks = {}, {}, {}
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
assert(not cross and namespace.auras.getMode() == "harmful")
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
checkPosition(right, 240, -39)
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
    assert(card.attrs["*type1"] == "target" and card.attrs["*type2"] == "togglemenu")
    assert(card.clicks[1] == "LeftButtonUp" and card.clicks[2] == "RightButtonUp" and not card.scripts.OnClick)
    assert(not card.dragButton and not card.scripts.OnDragStart and not card.scripts.OnDragStop)
end
for unit in pairs(seats) do assert(cards[unit], "missing card for " .. unit) end
local units = { "player", "party1", "party2", "party3", "party4" }
local function checkAuraLayout(card, size)
    local debuffRight, debuffLeft, buffRight, buffLeft = unpack(card.auraContainers)
    local health = card.bars[1]
    local manaTop = health.points.BOTTOMRIGHT[5] + health.bars[1].height
    local name = health.labels[1]
    local nameLeft, nameRight = name.points.LEFT, name.points.RIGHT
    assert(nameLeft[2] == health and nameLeft[3] == "LEFT" and nameLeft[4] == 3)
    assert(nameRight[2] == health and nameRight[3] == "RIGHT" and nameRight[4] == -3)
    assert(nameLeft[5] == 2 and nameRight[5] == 2)
    local nameY = size / 2 + nameLeft[5]
    local nameTop, nameBottom = nameY + name.fontSize / 2, nameY - name.fontSize / 2
    local targetEdge = health.targetCue.textures[1] -- Symmetric target trim extends 2 units past each card.
    local directions = AnchorUtil.FlowDirection
    for i, container in ipairs({ debuffRight, debuffLeft }) do
        local corner, x = i == 1 and "BOTTOMRIGHT" or "BOTTOMLEFT", i == 1 and -2 or 2
        local point, row = container.point, container.groups.debuffs
        assert(point[1] == corner and point[2] == card and point[3] == corner and point[4] == x)
        assert(point[5] == manaTop + 2 and math.abs(x) >= -targetEdge.point[4])
        assert(container.flowAnchor == corner and container.flowDirections[2] == directions.Up)
        assert(container.flowDirections[1] == (i == 1 and directions.Left or directions.Right))
        local iconWidth, iconHeight = row.button:GetSize()
        local gap = row.options.layout.elementSpacing
        local columns = math.floor((container.flowLimit + gap) / (row.options.layout.elementWidth + gap))
        assert(row.options.layout.elementWidth == iconWidth and row.options.layout.elementHeight == iconHeight)
        assert(iconWidth == 12 and iconHeight == 12 and columns == 2 and row.options.maxFrameCount == 4)
        assert(gap == 1 and row.options.layout.lineSpacing == 0)
        assert(2 * (math.abs(x) + container.flowLimit) < size, "full debuff corners must not overlap")
        assert(point[5] + 2 * iconHeight + row.options.layout.lineSpacing < nameBottom, "debuffs must clear the name")
    end

    local priority = debuffRight.slots.priority.button
    local center = priority.point
    assert(center[1] == "CENTER" and center[2] == card and center[3] == "CENTER" and center[4] == 0)
    local priorityX, priorityY = priority.size[1] / 2, size / 2 + center[5]
    assert(priority.size[1] == 17 and priority.size[2] == 17)
    assert(priorityY - priority.size[2] / 2 >= nameTop + 1 and priorityY + priority.size[2] / 2 < size)

    local tracked, normal = buffRight.groups.tracked, buffRight.groups.buffs
    assert(buffRight.groupOrder[1] == "tracked" and buffRight.groupOrder[2] == "buffs")
    assert(#tracked.icons == 2 and #normal.icons == 2 and #buffLeft.groupOrder == 1)
    for i, container in ipairs({ buffRight, buffLeft }) do
        local corner, x = i == 1 and "TOPRIGHT" or "TOPLEFT", i == 1 and -2 or 2
        local point = container.point
        assert(point[1] == corner and point[2] == card and point[3] == corner and point[4] == x and point[5] == -2)
        assert(container.flowAnchor == corner and container.flowAxis == AnchorUtil.FlowLayoutAxis.Horizontal)
        assert(container.flowDirections[1] == (i == 1 and directions.Left or directions.Right)
            and container.flowDirections[2] == directions.Down)
        local count = 0
        for _, key in ipairs(container.groupOrder) do
            local row = container.groups[key]
            local layout = row.options.layout
            assert(layout.elementWidth == 12 and layout.elementHeight == 12)
            assert(layout.elementSpacing == 1 and layout.lineSpacing == 1 and not layout.forceNewLine)
            assert(container.flowLimit == 2 * layout.elementWidth + layout.elementSpacing)
            for _, button in ipairs(row.icons) do
                local w, h = button:GetSize()
                assert(w == layout.elementWidth and h == layout.elementHeight)
                count = count + 1
            end
        end
        assert(count == 4, "each buff corner must initialize all four icons")
        assert(size + point[5] - (2 * 12 + 1) > nameTop, "both buff rows must clear the name")
        assert(math.abs(x) + container.flowLimit < size / 2 - priorityX, "buff grids must clear the priority icon")
        assert(math.min(math.abs(x), -point[5]) >= targetEdge.point[5])
    end
    local mixedWidth = tracked.button:GetSize() + normal.button:GetSize()
        + tracked.options.layout.elementSpacing + (normal.options.layout.groupSpacing or 0)
    assert(mixedWidth <= buffRight.flowLimit, "one tracked and one ordinary buff must fit on the same line")

    local range = health.range
    assert(range.bounds == health and range.labels[1].text == "Far" and range.labels[1].textColor)
    for i, cue in ipairs({ health.labels[2], range.labels[1] }) do
        local point = cue.point
        assert(point[1] == "CENTER" and point[2] == (i == 1 and health or range) and point[3] == "BOTTOM")
        assert(point[4] == 0 and point[5] == health.labels[2].point[5])
        assert(cue.width == 16 and cue.fontSize == 9 and cue.maxLines == 1 and not cue.wrap and cue.justify == "CENTER")
        local cueY = health.points.BOTTOMRIGHT[5] + point[5]
        assert(cueY - cue.fontSize / 2 > manaTop and cueY + cue.fontSize / 2 < nameBottom)
        for _, container in ipairs({ debuffRight, debuffLeft }) do
            local innerEdge = math.abs(container.point[4]) + container.flowLimit
            assert(cue.width / 2 < size / 2 - innerEdge, "cue must fit between both full debuff corners")
        end
    end
end
local function checkLayout(size, gap)
    local pitch, span = size + gap, 3 * size + 2 * gap
    for i, unit in ipairs(units) do
        local card, seat = cards[unit], seats[unit]
        assert(card.size[1] == size and card.size[2] == size)
        assert(card.point[4] == seat[1] * pitch and card.point[5] == seat[2] * pitch, "wrong position for " .. unit)
        checkAuraLayout(card, size)
        for _, mover in ipairs(movers) do
            local placeholder, grab = mover.placeholders[i], mover.grabs[i]
            assert(placeholder.point[1] == "TOP" and placeholder.point[2] == mover and placeholder.point[3] == "TOP")
            assert(placeholder.point[4] == card.point[4] and placeholder.point[5] == card.point[5])
            assert(placeholder.size[1] == size and placeholder.size[2] == size and grab.bounds == placeholder)
        end
    end
    assert(cross.size[1] == span and cross.size[2] == span)
    for _, mover in ipairs(movers) do assert(mover.size[1] == span and mover.size[2] == span) end
end
checkLayout(80, 0)
assert(not PadreUnitFramesSettings.cardSize and not PadreUnitFramesSettings.cardGap)
sliders = {}
namespace.auras.buildSettings(settingsPane)
settingsPane.scripts.OnShow(settingsPane)
local sizeSlider, gapSlider = sliders[1], sliders[2]
assert(sizeSlider.min == 72 and sizeSlider.max == 120 and sizeSlider.step == 1 and sizeSlider.obey)
assert(gapSlider.min == 0 and gapSlider.max == 24 and gapSlider.step == 1 and gapSlider.obey)
assert(sizeSlider.value == 80 and sizeSlider.Text.text == "Card size: 80")
assert(gapSlider.value == 0 and gapSlider.Text.text == "Card spacing: 0")
sizeSlider:SetValue(120)
gapSlider:SetValue(24)
checkLayout(120, 24)
checkPosition(cross, 0, -39)
checkPosition(right, 432, -39)
assert(not PadreUnitFramesSettings.position and not PadreUnitFramesSettings.rightPosition)
sizeSlider:SetValue(80)
gapSlider:SetValue(0)

local function checkShown(...)
    local expected = {}
    for _, unit in ipairs({ ... }) do expected[unit] = true end
    for unit, card in pairs(cards) do assert(card.shown == (expected[unit] == true), "wrong visibility for " .. unit) end
end
local function checkTrackedRanks(ids)
    local expected = {
        17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901,
        139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315,
    }
    local count = 0
    for _ in pairs(ids) do count = count + 1 end
    assert(count == #expected, "only Shield and Renew rank IDs belong in the exception set")
    for _, id in ipairs(expected) do assert(ids[id] == true, "missing buff rank " .. id) end
end
local function checkMode(enabled, filter)
    for unit, card in pairs(cards) do
        local debuffRight, debuffLeft, right, left = unpack(card.auraContainers)
        assert(#card.auraContainers == 4)
        for _, container in ipairs(card.auraContainers) do assert(container.unit == unit and container.mouse == false) end
        local rightRow, leftRow = debuffRight.groups.debuffs, debuffLeft.groups.debuffs
        local priority = debuffRight.slots.priority
        assert(debuffRight.enabled and debuffLeft.enabled and priority.enabled == enabled)
        assert(not filter or rightRow.filter == filter)
        assert(leftRow.filter == "HARMFUL|!DISPELLABLE")
        assert(rightRow.button.dispel and not leftRow.button.dispel)
        for _, row in ipairs({ rightRow, leftRow }) do
            assert(row.enabled == enabled and not row.options.candidateFilters, "ordinary rows must use native category filters")
        end
        for _, row in ipairs({ rightRow, leftRow, priority, right.groups.tracked, right.groups.buffs, left.groups.buffs }) do
            for _, button in ipairs(row.icons) do
                local cooldown = button.cooldown
                assert(cooldown.bounds == button and cooldown.swipe and cooldown.reverse and cooldown.hideNumbers
                    and cooldown.edge and cooldown.bling == false and cooldown.mouse == false)
                local r, g, b, alpha = unpack(cooldown.swipeColor)
                assert(r == g and g == b and alpha > 0 and alpha < 1)
            end
        end
        assert(priority.filter == "HARMFUL|RAID" and priority.options.candidateFilters.isPriorityAura == true)
        assert(not priority.options.candidateFilters.includeSpellIDs and not next(debuffLeft.slots))
        assert(next(debuffRight.slots) == "priority" and not next(debuffRight.slots, "priority"))
        assert(priority.options.sortMethod == AuraContainerSortMethod.Default and priority.button.dispel)
        assert(right.enabled and right.groups.buffs.filter == "HELPFUL|PLAYER|RAID_IN_COMBAT")
        assert(left.enabled == not combat and left.groups.buffs.filter == "HELPFUL|PLAYER|!RAID_IN_COMBAT")
        assert(right.groups.buffs.options.candidateFilters.isFromPlayerOrPlayerPet == true)
        assert(left.groups.buffs.options.candidateFilters.isFromPlayerOrPlayerPet == true)
        assert(right.groups.buffs.enabled and left.groups.buffs.enabled)
        local tracked = right.groups.tracked
        assert(tracked.enabled and tracked.filter == "HELPFUL|PLAYER" and not left.groups.tracked)
        assert(tracked.options.candidateFilters.isFromPlayerOrPlayerPet == true)
        checkTrackedRanks(tracked.options.candidateFilters.includeSpellIDs)
        checkTrackedRanks(right.groups.buffs.options.candidateFilters.excludeSpellIDs)
        checkTrackedRanks(left.groups.buffs.options.candidateFilters.excludeSpellIDs)
    end
end
checkShown()
checkMode(true, "HARMFUL|RAID") -- Mode selected before the cards appeared.
combat = true
fire("PLAYER_REGEN_DISABLED")
checkMode(true, "HARMFUL|RAID")
combat = false
fire("PLAYER_REGEN_ENABLED")
checkMode(true, "HARMFUL|RAID")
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
assert((cards.player.alpha or 1) == 1, "no preview export must leave cards at full opacity")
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
for _, mover in ipairs(movers) do
    assert(mover.strata == "DIALOG")
    local upper = mover.grabs[2]
    assert(upper.labels[1] == mover.stick and upper.level == settingsPane:GetFrameLevel(),
        "stick labels must be drawn on the raised drag layer")
    for i, placeholder in ipairs(mover.placeholders) do
        local grab = mover.grabs[i]
        assert(placeholder.mouse == false and not placeholder.dragButton and not placeholder.scripts.OnClick)
        assert(placeholder.backdrop.edgeSize == 1 and placeholder.borderColor[1] < 0.3)
        if directions[i] then
            assert(placeholder.textures[1].atlas == seatAtlas(directions[i]) and #placeholder.labels == 0)
        else
            assert(placeholder.labels[1].text == "+")
        end
        assert(grab.level == settingsPane:GetFrameLevel())
        local surface = grab.textures[1]
        assert(surface and surface.bounds == grab and surface.color[4] > 0 and surface.color[4] < 1,
            "each drag hitbox needs its own visible surface, even over settings or an occupied card")
        assert(grab.mouse and grab.dragButton == "LeftButton")
    end
end
checkEdit(true)
local grab = startDrag(left, 2)
dragTo(left, 93, -122)
checkPosition(cross, 93, -122)
checkPosition(right, 240, -39)
dragTo(left, 140, -170, false) -- Drop reads final native position even without another OnUpdate.
drop(grab)
checkPosition(cross, 140, -170)
grab = startDrag(right, 5)
dragTo(right, 550, -220)
drop(grab)
checkPosition(cross, 140, -170)
checkPosition(right, 550, -220)
sizeSlider:SetValue(72)
checkLayout(72, 0)
gapSlider:SetValue(11)
checkLayout(72, 11)
assert(4 * (grid.textures[2].point[4] - grid.textures[1].point[4]) == 83)
checkPosition(cross, 140, -170)
checkPosition(left, 140, -170)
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
    assert(card.point[2] == cross)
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

combat = true
sizeSlider:SetValue(96)
gapSlider:SetValue(6)
assert(PadreUnitFramesSettings.cardSize == 96 and PadreUnitFramesSettings.cardGap == 6)
assert(sizeSlider.Text.text == "Card size: 96" and gapSlider.Text.text == "Card spacing: 6")
checkLayout(72, 11)
combat = false
fire("PLAYER_REGEN_ENABLED")
checkLayout(96, 6)
checkRestored()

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

-- Keep aura refresh assertions independent of the movement roster changes.
combat = true
fire("PLAYER_REGEN_DISABLED")
checkMode(true, "HARMFUL|RAID")
for _, card in pairs(cards) do
    for _, container in ipairs(card.auraContainers) do container.refreshes = 0 end
end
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
    local name, target = health.labels[1], health.targetCue
    assert(target.bounds == card and #target.textures == 16 and #target.labels == 0)
    local corner = target.textures[1]
    assert(corner.size[2] == 4 and corner.point[4] == -2 and corner.point[5] == 2)
    local rangeFrame, mana = health.range, health.bars[1]
    assert(name.text == unitData.name and target.alphaInput[1] == unitData.compared)
    local range = rangeFrame.labels[1].alphaInput
    local tint = rangeFrame.textures[1].alphaInput
    assert(tint[1] == range[1] and tint[2] == 0 and tint[3] == 1)
    if unit == "player" then
        assert(rangeFrame.alphaInput[1] == false)
    else
        assert(rangeFrame.alphaInput[1] == unitData.checked)
        assert(range[1] == unitData.inRange and range[2] == 0 and range[3] == 1)
    end
    assert(health.max == unitData.maxHP and health.value == unitData.hp)
    assert(mana.shown and mana.max == unitData.maxMP and mana.value == unitData.mp and mana.height == 5)
    assert(mana.points.BOTTOMLEFT[2] == health and mana.points.BOTTOMRIGHT[2] == health)
    local tl, br = health.points.TOPLEFT, health.points.BOTTOMRIGHT
    assert(tl[2] == card and tl[4] == 1 and tl[5] == -1 and br[2] == card and br[4] == -1 and br[5] == 1)
    assert(name.justify == "CENTER" and name.fontFlags == "OUTLINE" and not name.wrap and name.maxLines == 1)
    checkHealthColor(card, 0.20, 0.70, 0.35)
    local debuffRight, debuffLeft, right, left = unpack(card.auraContainers)
    assert(debuffRight.refreshes == 3 and debuffLeft.refreshes == 3 and right.refreshes == 2 and left.refreshes == 2,
        "refresh each aura container once per roster update and both debuff corners again on SPELLS_CHANGED")
    card.scripts.OnEnter(card)
    assert(GameTooltip.shown and GameTooltip.unit == unit)
    card.scripts.OnLeave(card)
    assert(not GameTooltip.shown)
end
-- Unit events update only the card for that token.
local health1, health2 = cards.party1.bars[1], cards.party2.bars[1]
data.party1.dead, data.party2.dead, data.party2.powerType = true, true, 1
fire("UNIT_HEALTH", "party2")
assert(health1.labels[2].text == "" and health2.labels[2].text == "KO" and not health2.bars[1].shown)
assert(health2.range.alphaInput[1] == false, "status takes precedence in the shared cue lane")
data.party2.connected = false
fire("UNIT_CONNECTION", "party2")
assert(health2.labels[2].text == "Off" and health2.range.alphaInput[1] == false)
data.party2.connected, data.party2.dead = true, false
fire("UNIT_CONNECTION", "party2")
assert(health2.labels[2].text == "" and health2.range.alphaInput[1] == data.party2.checked)
hasTarget = false
fire("PLAYER_TARGET_CHANGED")
for _, card in pairs(cards) do assert(card.bars[1].targetCue.alphaInput[1] == false) end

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
assert(cards.party2.point[4] == 102 and cards.party2.attrs.unit == "party2", "changing roster must not reseat cards")

mode("all")
assert(SLASH_PADREUNITFRAMES1 == "/padreuf" and PadreUnitFramesSettings.debuffMode == "harmful")
checkMode(true, "HARMFUL|DISPELLABLE")
mode("harmful")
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
assert(namespace.preferences.cardSize == 96 and namespace.preferences.cardGap == 6 and cross.size[1] == 300)
for _, card in pairs(buttons) do
    local debuffRight, debuffLeft, right, left = unpack(card.auraContainers)
    assert(not debuffRight.groups.debuffs.enabled and not debuffLeft.groups.debuffs.enabled)
    assert(not debuffRight.slots.priority.enabled and right.enabled and left.enabled)
    assert(card.shown == (card.attrs.unit == "player"))
    if card.shown then checkHealthColor(card, 1, 1, 1) end
end
assert(PadreSettings == bindingSettings)

PadreUnitFramesSettings = { debuffMode = "all", preserved = true }
namespace = loadCompanion()
fire("ADDON_LOADED", "Padre_UnitFrames")
assert(namespace.auras.getMode() == "harmful" and PadreUnitFramesSettings.debuffMode == "harmful")
assert(PadreUnitFramesSettings.preserved)
for _, card in pairs(buttons) do
    local debuffRight, debuffLeft = unpack(card.auraContainers)
    assert(debuffRight.groups.debuffs.enabled and debuffRight.groups.debuffs.filter == "HARMFUL|DISPELLABLE")
    assert(debuffLeft.groups.debuffs.enabled and debuffLeft.groups.debuffs.filter == "HARMFUL|!DISPELLABLE")
end

-- Keep both old anchors and unaffected preferences without rewriting storage.
local legacy = { debuffMode = "mine", position = { x = 70, y = -80 }, rightPosition = { x = 628, y = -39 },
    emptySeats = "unknown", showWhenSolo = false, healthColor = "unknown", cardSize = math.huge, cardGap = 2.5 }
local legacyLeft, legacyRight = legacy.position, legacy.rightPosition
PadreUnitFramesSettings = legacy
C_Texture.GetAtlasInfo = function() return nil end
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
assert(namespace.preferences.cardSize == 80 and namespace.preferences.cardGap == 0 and cross.size[1] == 240)
assert(not namespace.setPreference("cardSize", 71) and not namespace.setPreference("cardSize", "80"))
assert(not namespace.setPreference("cardGap", -1) and not namespace.setPreference("cardGap", 0 / 0))
assert(legacy.cardSize == math.huge and legacy.cardGap == 2.5)
local tips = { false, { 1, 3, 11, 0 }, { 3, 4, 0, -11 }, { 2, 4, 11, 0 }, { 1, 2, 0, -11 } }
for _, mover in ipairs(movers) do
    for i, placeholder in ipairs(mover.placeholders) do
        local fill, arrow = placeholder.textures[1], placeholder.textures[2]
        assert(fill.color[4] < 1 and not fill.atlas)
        if tips[i] then
            local tip = tips[i]
            assert(#placeholder.labels == 0 and arrow.color[1] == placeholder.borderColor[1] and arrow.color[1] < fill.color[1])
            assert(arrow.vertices[tip[1]][1] == tip[3] and arrow.vertices[tip[1]][2] == tip[4])
            assert(arrow.vertices[tip[2]][1] == -tip[3] and arrow.vertices[tip[2]][2] == -tip[4])
        else
            assert(placeholder.labels[1].text == "+")
        end
    end
end
legacy.rightPosition = { x = math.huge, y = 0 }
namespace = loadCompanion()
fire("ADDON_LOADED", "Padre_UnitFrames")
checkPosition(cross, 70, -80)
checkPosition(movers[2], 310, -80)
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
checkRightDefault(1366, 768, 377, -230, 137, -230) -- Right-edge legacy L3: R3 fits on the left.
checkRightDefault(700, 768, 0, -39, 230, -279) -- Neither horizontal side fits, so stagger down.
checkRightDefault(700, 350, 5, -48, -230, -110) -- Neither axis has a full gap; take the farther edges.

-- Resize after restore; the old R3 offset overlaps L3 once the client clamps L3.
viewportWidth, viewportHeight = 1920, 768
local widePosition = { x = 620, y = -230 }
PadreUnitFramesSettings = { position = widePosition }
namespace = loadCompanion()
fire("ADDON_LOADED", "Padre_UnitFrames")
checkPosition(movers[2], 380, -230)
viewportWidth = 1366
movers[1].nativeX = UIParent:GetCenter() + 563
assert(namespace.toggleMove(settingsPane))
checkPosition(movers[1], 563, -230)
checkPosition(movers[2], 323, -230)
namespace.cancelMove()
assert(PadreUnitFramesSettings.position == widePosition and not PadreUnitFramesSettings.rightPosition)

-- Growing the default crosses in Move must not lock in overlapping tiles.
viewportWidth, PadreUnitFramesSettings = 2400, {}
namespace = loadCompanion()
fire("ADDON_LOADED", "Padre_UnitFrames")
sliders = {}
namespace.auras.buildSettings(settingsPane)
settingsPane.scripts.OnShow(settingsPane)
assert(toggleMove())
checkPosition(movers[2], 240, -39)
sliders[1]:SetValue(120)
checkPosition(movers[2], 360, -39)
local leftGrab = startDrag(movers[1], 2)
dragTo(movers[1], 40, -80)
leftGrab.scripts.OnDragStop(leftGrab)
sliders[2]:SetValue(8)
checkPosition(movers[2], 424, -80) -- Current L3 draft plus new geometry, not original L3.
assert(not PadreUnitFramesSettings.position and not PadreUnitFramesSettings.rightPosition)
assert(toggleMove())
local lockedRight = PadreUnitFramesSettings.rightPosition
assert(lockedRight.x == 424 and lockedRight.y == -80)
assert(toggleMove())
sliders[2]:SetValue(0)
checkPosition(movers[2], 424, -80)
namespace.cancelMove()
assert(PadreUnitFramesSettings.rightPosition == lockedRight)
-- Rebuild with a taller locale font at minimum size and zero card spacing.
nameFontSize, PadreUnitFramesSettings = 15, { cardSize = 72, cardGap = 0, debuffMode = "harmful" }
namespace = loadCompanion()
fire("ADDON_LOADED", "Padre_UnitFrames")
assert(namespace.auras.getMode() == "harmful" and PadreUnitFramesSettings.debuffMode == "harmful")
for _, card in pairs(buttons) do
    assert(card.bars[1].labels[1].fontSize == 11 and card.size[1] == 72)
    checkAuraLayout(card, 72)
end
-- Stock compact party is a child of PartyFrame; actual raid frames are not.
do
    local stockParty, legacy, second, compact = widget(), widget(), widget(), widget()
    local raidManager, raidContainer = widget(), widget()
    PartyFrame, CompactPartyFrame, CompactRaidFrameManager, CompactRaidFrameContainer = stockParty, compact, raidManager, raidContainer
    PlayerFrame, TargetFrame = widget(), widget()
    for _, untouched in ipairs({ legacy, second, compact, raidManager, raidContainer, PlayerFrame, TargetFrame }) do
        untouched.SetShown = function() error("replacement changed stock frame outside PartyFrame") end
    end
    stockParty.protected, stockParty.parent, compact.parent, raidContainer.parent = true, UIParent, stockParty, raidManager
    compact.shown = false
    local function releasePool(self)
        assert(not combat and not stockParty:IsShown(), "clear stock auras before native OnShow rebuilds the pools")
        self.hasIcon = false
    end
    local roles = { party1 = "TANK", party3 = "HEALER" }
    local members = { [legacy] = true, [second] = true }
    local restrictedUnit
    C_Secrets = { ShouldUnitIdentityBeSecret = function(unit) return unit == restrictedUnit end }
    legacy.unit, second.unit = "party1", "party3"
    for member in pairs(members) do
        member.parent, member.roleIcon = stockParty, roles[member.unit]
        member.AuraFramePool = { ReleaseAll = releasePool }
        member.PetFrame = { AuraFramePool = { ReleaseAll = releasePool } }
        function member:GetUnit() return self.unit end
        function member:UpdateAssignedRoles()
            assert(self:IsVisible(), "refresh only restored legacy members, not hidden compact alternates")
            assert(self.unit ~= restrictedUnit, "addon cannot compare a secret role")
            self.roleIcon = roles[self.unit]
        end
    end
    stockParty.PartyMemberFramePool = { EnumerateActive = function() return next, members end }
    stockParty.scripts.OnShow = function()
        assert(hudVisible, "native OnShow should not fire while the HUD is hidden")
        -- Native OnShow can reassign pooled frames without refreshing their role icons.
        legacy.unit, second.unit = second.unit, legacy.unit
        for member in pairs(members) do
            assert(not member.AuraFramePool.hasIcon and not member.PetFrame.AuraFramePool.hasIcon, "native OnShow would orphan icons")
            member.shown = not compact:IsShown() and UnitExists(member.unit)
        end
    end
    local snapUpdated
    stockParty.UpdateMagnetismRegistration = function(self)
        assert(editMode and self:IsVisible())
        snapUpdated = true
    end
    PadreUnitFramesSettings = {}
    namespace = loadCompanion()
    fire("ADDON_LOADED", "Padre_UnitFrames")
    assert(stockParty.shown, "never claim stock party when solo")
    roster("party", "party1", "party3")
    assert(not stockParty.shown and not legacy:IsVisible() and not second:IsVisible() and raidContainer:IsVisible(),
        "a covered partial party must hide stock party, not raid frames")

    sliders = {}
    namespace.auras.buildSettings(settingsPane)
    settingsPane.scripts.OnShow(settingsPane)
    local function replace(checked)
        partyCheckbox:SetChecked(checked)
        partyCheckbox.scripts.OnClick(partyCheckbox)
        assert(PadreUnitFramesSettings.replacePartyFrames == checked)
    end
    assert(partyCheckbox:GetChecked() == true)
    legacy.AuraFramePool.hasIcon, legacy.PetFrame.AuraFramePool.hasIcon = true, true
    replace(false)
    assert(legacy:IsVisible() and second:IsVisible() and not compact:IsVisible())
    assert(legacy.roleIcon == "HEALER" and second.roleIcon == "TANK", "restored role icons must match new units without a roster event")
    restrictedUnit = "party1"
    replace(true)
    replace(false)
    assert(legacy:IsVisible() and second.roleIcon == "HEALER", "restore even if one role is restricted")
    restrictedUnit = nil
    sliders = {}
    namespace = loadCompanion()
    fire("ADDON_LOADED", "Padre_UnitFrames")
    namespace.auras.buildSettings(settingsPane)
    settingsPane.scripts.OnShow(settingsPane)
    assert(partyCheckbox:GetChecked() == false and legacy:IsVisible(), "saved false must survive reload in party")

    -- Preserve the native party style across both suppression and release.
    legacy.shown, second.shown, compact.shown = false, false, true
    stockParty:Hide()
    replace(true)
    replace(false)
    assert(not stockParty.shown, "do not restore a parent we did not hide")
    stockParty:Show()
    compact.parent = raidManager
    replace(true)
    assert(compact:IsVisible() and stockParty.shown, "do not claim a different compact topology")
    compact.parent = stockParty
    fire("PLAYER_ENTERING_WORLD")
    assert(not compact:IsVisible())
    editMode = true
    editCallbacks["EditMode.Enter"]()
    assert(compact:IsVisible() and not legacy:IsVisible() and snapUpdated)
    editMode = false
    editCallbacks["EditMode.Exit"]()
    assert(not compact:IsVisible())
    assert(toggleMove() and compact:IsVisible(), "grab overlays intercept party clicks while moving")
    namespace.cancelMove()
    assert(not compact:IsVisible())

    subgroupCount = 3 -- One roster member has no usable party token yet.
    fire("GROUP_ROSTER_UPDATE")
    assert(compact:IsVisible())
    subgroupCount = nil
    local third = buttons.PadreUnitFramesParty3
    third:Hide()
    fire("GROUP_ROSTER_UPDATE")
    assert(compact:IsVisible(), "occupied seat with no visible card must fall back")
    applyVisibility(third) -- Native driver can finish after the roster handler.
    assert(not compact:IsVisible())
    arena = true
    fire("UPDATE_ACTIVE_BATTLEFIELD")
    assert(compact:IsVisible())
    arena = false
    fire("UPDATE_ACTIVE_BATTLEFIELD")
    assert(not compact:IsVisible())

    combat = true
    fire("PLAYER_REGEN_DISABLED")
    replace(false)
    assert(not stockParty.shown, "release waits for combat end")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(compact:IsVisible())
    replace(true)
    combat = true
    fire("PLAYER_REGEN_DISABLED")
    roster("raid")
    assert(not stockParty.shown and raidContainer:IsVisible(), "party replacement must not hide actual raid during lockdown")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(stockParty.shown and raidContainer:IsVisible())
    roster("solo")
    combat = true
    fire("PLAYER_REGEN_DISABLED")
    roster("party", "party1")
    assert(stockParty.shown, "acquisition waits for combat end")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(not stockParty.shown)
    roster("solo")
    assert(stockParty.shown and PlayerFrame:IsVisible() and TargetFrame:IsVisible())

    roster("party", "party1")
    hudVisible = false
    roster("solo")
    assert(not stockParty.shown, "restore waits until native OnShow can run")
    legacy.AuraFramePool.hasIcon = true -- Stock can update auras even while hidden.
    hudVisible = true
    cross.scripts.OnShow(cross)
    assert(stockParty.shown)
end
-- Recipient preview follows the core subscription without driving visibility or the target cue.
do
    local current, receive, subscriptions = "player", nil, 0
    local function subscribe(callback)
        subscriptions, receive = subscriptions + 1, callback
        return noop, current
    end
    local function effectiveAlpha(frame)
        return frame and (frame.alpha or 1) * effectiveAlpha(frame.parent) or 1
    end
    local function checkPreview(unit, full)
        assert(effectiveAlpha(cross) == 1, "never dim the cross")
        for _, card in pairs(buttons) do
            if card:IsVisible() then
                local alpha = (full or card.attrs.unit == unit) and 1 or 0.60
                local aura = card.auraContainers[1].slots.priority.button
                assert(effectiveAlpha(card) == alpha and effectiveAlpha(aura.icon) == alpha
                    and effectiveAlpha(aura.dispel) == alpha and effectiveAlpha(aura.cooldown) == alpha)
            end
        end
    end
    PadreUnitFramesSettings = { showWhenSolo = true, replacePartyFrames = false }
    combat = true
    namespace = loadCompanion()
    fire("ADDON_LOADED", "Padre_UnitFrames")
    PadreSubscribeRecipientPreview = subscribe
    fire("PLAYER_ENTERING_WORLD")
    assert(not cross and subscriptions == 0)
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(subscriptions == 1 and buttons.PadreUnitFramesPlayer:IsVisible())
    checkPreview("player") -- Initial snapshot; no callback needed.
    receive(nil)
    checkPreview()
    roster("party", "party1", "party2")
    assert(buttons.PadreUnitFramesParty1:IsVisible())
    checkPreview()
    hasTarget = true
    fire("PLAYER_TARGET_CHANGED")
    local cue = buttons.PadreUnitFramesParty2.bars[1].targetCue
    local targetInput = cue.alphaInput
    receive("party1")
    checkPreview("party1")
    assert(cue.ignoreParentAlpha and cue.alphaInput == targetInput and targetInput[1] == data.party2.compared)
    for _, invalid in ipairs({ "", "target", "party4", false }) do
        receive(invalid)
        checkPreview()
    end
    assert(toggleMove())
    receive("party2")
    checkPreview(nil, true)
    assert(toggleMove()) -- Lock restores the latest input, not the pre-Move input.
    checkPreview("party2")
    assert(toggleMove())
    combat = true
    fire("PLAYER_REGEN_DISABLED") -- Combat cancels Move without delaying card alpha changes.
    checkPreview("party2")
    receive("party1")
    checkPreview("party1")
    receive(nil)
    checkPreview()
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    fire("PLAYER_ENTERING_WORLD")
    assert(subscriptions == 1)

    current = "party1"
    namespace = loadCompanion() -- Simulate reload with the core's export already loaded.
    fire("ADDON_LOADED", "Padre_UnitFrames")
    assert(subscriptions == 2)
    checkPreview("party1")
end
print("unit-frames proof: passed (layout, preferences, aura wiring, recipient preview, raid seat inspection and party replacement)")
