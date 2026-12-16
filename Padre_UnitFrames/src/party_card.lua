local _, ns = ...
local auras, preferences = ns.auras, ns.preferences
local cardWidth, cardHeight = 196, 60
local crossWidth, crossHeight = 612, 279
-- Vertical gaps leave room for the native debuff row beneath each card.
local seats = {
    { "player", 0, -96, "•" }, { "party1", 0, 0, "↑" }, { "party2", 208, -96, "→" },
    { "party3", 0, -192, "↓" }, { "party4", -208, -96, "←" },
}
local cross, movers, grid, editing, dragging, playerRule
local cards = {}
local events = CreateFrame("Frame")

local function refreshPlaceholders()
    if not movers then return end
    local party = preferences.emptySeats == ns.EmptySeats.SHOW and IsInGroup() and not IsInRaid()
    for i, placeholder in ipairs(movers[1].placeholders) do
        placeholder:SetShown((editing or party and i ~= 1 or false) and not cards[i]:IsShown())
    end
end

local function makeBar(parent, top, height, r, g, b)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 5, top)
    bar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -5, top)
    bar:SetHeight(height)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(r, g, b)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0.18, 0.18, 0.18, 1)
    return bar
end

local function makeCard(parent, unit, x, y)
    local card = CreateFrame("Button", "PadreUnitFrames" .. unit:gsub("^%l", string.upper), parent,
        "SecureUnitButtonTemplate")
    card:Hide()
    card:SetSize(cardWidth, cardHeight)
    card:SetPoint("TOP", parent, "TOP", x, y)
    card:SetAttribute("unit", unit)
    card:SetAttribute("*type1", "target")
    card:SetAttribute("*type2", "togglemenu")
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local bg = card:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.07, 0.08, 0.10, 0.96)
    local name = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("TOPLEFT", 5, -5)
    name:SetWidth(135)
    name:SetJustifyH("LEFT")
    local target = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    target:SetPoint("TOPRIGHT", -5, -6)
    target:SetTextColor(1, 0.83, 0.34)
    target:SetText("TARGET")
    local state = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    state:SetPoint("BOTTOMLEFT", 5, 4)

    local range = CreateFrame("Frame", nil, card)
    range:SetAllPoints()
    local rangeText = range:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rangeText:SetPoint("BOTTOMRIGHT", -5, 4)
    rangeText:SetTextColor(0.69, 0.80, 0.94)
    rangeText:SetText("Out of range")

    local health = makeBar(card, -22, 19, 0.20, 0.70, 0.35)
    local mana = makeBar(card, -44, 3, 0.25, 0.50, 0.95)
    local manaType = Enum.PowerType.Mana

    local debuffs = auras.attach(card, unit)

    local function hideTooltip()
        if GameTooltip:IsOwned(card) then GameTooltip:Hide() end
    end
    local function updateTooltip()
        if UnitExists(unit) and GameTooltip:SetUnit(unit) then
            GameTooltip:Show()
        else
            hideTooltip()
        end
    end
    card:SetScript("OnEnter", function()
        GameTooltip:SetOwner(card, "ANCHOR_RIGHT")
        updateTooltip()
    end)
    card:SetScript("OnLeave", hideTooltip)
    card:SetScript("OnHide", function()
        hideTooltip()
        refreshPlaceholders()
    end)

    local function updateCard()
        if not card:IsShown() or not UnitExists(unit) then return end
        -- Forward potentially secret values to native display methods without inspecting them.
        local unitName = UnitName(unit)
        name:SetText(unitName)
        health:SetMinMaxValues(0, UnitHealthMax(unit))
        health:SetValue(UnitHealth(unit))
        local usesMana = UnitPowerType(unit) == manaType
        mana:SetShown(usesMana)
        if usesMana then
            mana:SetMinMaxValues(0, UnitPowerMax(unit, manaType))
            mana:SetValue(UnitPower(unit, manaType))
        end
        state:SetText(not UnitIsConnected(unit) and "Offline" or UnitIsDeadOrGhost(unit) and "Dead" or "")
        local isTarget = false
        if UnitExists("target") then isTarget = UnitIsUnit(unit, "target") end
        target:SetAlphaFromBoolean(isTarget, 1, 0)
        local inRange, checked = true, false
        if unit ~= "player" then inRange, checked = UnitInRange(unit) end
        range:SetAlphaFromBoolean(checked, 1, 0)
        rangeText:SetAlphaFromBoolean(inRange, 0, 1)
    end
    card:SetScript("OnShow", function()
        updateCard()
        refreshPlaceholders()
    end)
    local events = CreateFrame("Frame")
    events:SetScript("OnEvent", function(_, event)
        if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
            debuffs:UpdateAllAuras()
            if GameTooltip:IsOwned(card) then updateTooltip() end
        elseif event == "SPELLS_CHANGED" then
            debuffs:UpdateAllAuras()
            return
        end
        updateCard()
    end)
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "SPELLS_CHANGED" }) do
        events:RegisterEvent(event)
    end
    for _, event in ipairs({ "UNIT_NAME_UPDATE", "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE",
        "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_IN_RANGE_UPDATE" }) do
        events:RegisterUnitEvent(event, unit)
    end
    return card
end

local function makeGrid()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetAllPoints(UIParent)
    frame:SetFrameStrata("BACKGROUND")
    frame:EnableMouse(false)
    frame:Hide()
    local lines = {}
    local function layout(self, width, height)
        if not self:IsShown() then return end
        local spacing, count = 32, 0
        for axis = 1, 2 do
            local extent = math.floor((axis == 1 and width or height) / (2 * spacing))
            for i = -extent, extent do
                count = count + 1
                local line = lines[count] or self:CreateTexture(nil, "ARTWORK")
                lines[count] = line
                if axis == 1 then
                    line:SetPoint("CENTER", self, "CENTER", i * spacing, 0)
                    line:SetSize(1, height)
                else
                    line:SetPoint("CENTER", self, "CENTER", 0, i * spacing)
                    line:SetSize(width, 1)
                end
                line:SetColorTexture(1, 1, 1, i == 0 and 0.23 or 0.11)
                line:Show()
            end
        end
        for i = count + 1, #lines do lines[i]:Hide() end
    end
    frame:SetScript("OnSizeChanged", layout)
    frame:SetScript("OnShow", function(self) layout(self, self:GetSize()) end)
    return frame
end

local function place(frame, x, y)
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, "TOP", x, y)
end

local function savedPosition(key)
    local position = type(PadreUnitFramesSettings) == "table" and PadreUnitFramesSettings[key]
    if type(position) ~= "table" then return end
    local x, y = position.x, position.y
    if type(x) == "number" and type(y) == "number" and math.abs(x) < math.huge and math.abs(y) < math.huge then
        return x, y
    end
end

local function defaultRight(x, y)
    local width, height = UIParent:GetSize()
    local edge, bottom = math.max(0, (width - crossWidth) / 2), math.min(0, crossHeight - height)
    -- Compare against L3's visible bounds without changing its saved anchor.
    x, y = math.max(-edge, math.min(edge, x)), math.max(bottom, math.min(0, y))
    local step = crossWidth + 16
    if x + step <= edge then return x + step, y end
    if x - step >= -edge then return x - step, y end

    step = crossHeight + 16
    if y - step >= bottom then return edge, y - step end
    if y + step <= 0 then return edge, y + step end
    return x > 0 and -edge or edge, y - bottom > -y and bottom or 0
end

local function restorePositions()
    local lx, ly = savedPosition("position")
    if not lx then lx, ly = 0, -39 end
    local rx, ry = savedPosition("rightPosition")
    if not rx then rx, ry = defaultRight(lx, ly) end
    place(cross, lx, ly)
    place(movers[1], lx, ly)
    place(movers[2], rx, ry)
end

local function screenOffsets(frame)
    local x, y = frame:GetCenter(), frame:GetTop()
    if x and y then return x - UIParent:GetCenter(), y - UIParent:GetTop() end
end

function ns.refreshVisibility()
    if not movers then return end
    local solo = preferences.showWhenSolo and "show" or editing and "[combat] hide; show" or "hide"
    local rule = "[group:raid] hide; [group:party] show; " .. solo
    if playerRule ~= rule then
        if InCombatLockdown() then
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
        else
            RegisterStateDriver(cards[1], "visibility", rule)
            playerRule = rule
        end
    end
    refreshPlaceholders()
end

local function followLeft(mover)
    if InCombatLockdown() then return end
    local x, y = screenOffsets(mover)
    if x then place(cross, x, y) end
end

local function stopDrag()
    local mover = dragging
    dragging = nil
    mover:StopMovingOrSizing()
    mover:SetScript("OnUpdate", nil)
end

local function finishMove(save)
    if dragging then stopDrag() end
    editing = false
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    elseif save then
        local lx, ly = screenOffsets(movers[1])
        local rx, ry = screenOffsets(movers[2])
        if lx and rx then
            if type(PadreUnitFramesSettings) ~= "table" then PadreUnitFramesSettings = {} end
            PadreUnitFramesSettings.position = { x = lx, y = ly }
            PadreUnitFramesSettings.rightPosition = { x = rx, y = ry }
            place(cross, lx, ly)
        else
            restorePositions()
        end
    else
        restorePositions()
    end
    movers[2]:Hide()
    for _, mover in ipairs(movers) do
        mover:SetFrameStrata("MEDIUM")
        mover.stick:Hide()
        for _, grab in ipairs(mover.grabs) do grab:Hide() end
    end
    grid:Hide()
    ns.refreshVisibility()
    if ns.onMoveChanged then ns.onMoveChanged(false) end
end

function ns.cancelMove()
    if editing then finishMove(false) end
end

function ns.toggleMove(settings)
    if InCombatLockdown() or not movers then
        ns.cancelMove()
        return false
    end
    if editing then
        finishMove(true)
    else
        if not savedPosition("rightPosition") then
            local lx, ly = screenOffsets(movers[1])
            if lx then place(movers[2], defaultRight(lx, ly)) end
        end
        editing = true
        for _, mover in ipairs(movers) do
            mover:SetFrameStrata("DIALOG")
            mover.stick:Show()
            for i, grab in ipairs(mover.grabs) do
                -- Match the pane level: above the window backdrop, below its child controls (including Lock).
                grab:SetFrameLevel(settings:GetFrameLevel())
                mover.placeholders[i]:SetFrameLevel(settings:GetFrameLevel())
                grab:Show()
            end
        end
        movers[2]:Show()
        grid:Show()
        ns.refreshVisibility()
        if ns.onMoveChanged then ns.onMoveChanged(true) end
    end
    return true
end

local function makeMover(stick, onMove)
    -- Detached from secure cards, so it can stop and hide edit overlays during lockdown.
    local mover = CreateFrame("Frame", nil, UIParent)
    mover:SetSize(crossWidth, crossHeight)
    mover:SetClampedToScreen(true)
    mover:SetMovable(true)
    mover:EnableMouse(false)
    mover.placeholders, mover.grabs = {}, {}
    for i, seat in ipairs(seats) do
        local placeholder = CreateFrame("Frame", nil, mover)
        placeholder:SetSize(cardWidth, cardHeight)
        placeholder:SetPoint("TOP", mover, "TOP", seat[2], seat[3])
        placeholder:EnableMouse(false)
        local bg = placeholder:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.35, 0.35, 0.35, 0.47)
        local symbol = placeholder:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        symbol:SetPoint("CENTER")
        symbol:SetText(seat[4])
        mover.placeholders[i] = placeholder

        local grab = CreateFrame("Frame", nil, mover)
        grab:SetAllPoints(placeholder)
        local surface = grab:CreateTexture(nil, "BACKGROUND")
        surface:SetAllPoints(grab)
        surface:SetColorTexture(0.55, 0.55, 0.55, 0.36)
        grab:EnableMouse(true)
        grab:Hide()
        grab:RegisterForDrag("LeftButton")
        grab:SetScript("OnDragStart", function()
            if not editing or dragging or InCombatLockdown() then return end
            dragging = mover
            mover:StartMoving()
            mover:SetScript("OnUpdate", onMove)
        end)
        grab:SetScript("OnDragStop", function()
            if dragging ~= mover then return end
            stopDrag()
            if onMove then onMove(mover) end
        end)
        mover.grabs[i] = grab
    end
    local upper = mover.grabs[2]
    mover.stick = upper:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    if stick == "L3" then
        mover.stick:SetPoint("TOPRIGHT", upper, "TOPLEFT", -10, -6)
    else
        mover.stick:SetPoint("TOPLEFT", upper, "TOPRIGHT", 10, -6)
    end
    mover.stick:SetText(stick)
    mover.stick:Hide()
    return mover
end

local function makeCross()
    cross = CreateFrame("Frame", nil, UIParent)
    cross:SetSize(crossWidth, crossHeight)
    cross:SetClampedToScreen(true)
    for i, seat in ipairs(seats) do
        local unit = seat[1]
        local card = makeCard(cross, unit, seat[2], seat[3])
        cards[i] = card
        if i ~= 1 then RegisterStateDriver(card, "visibility", "[group:raid] hide; [@" .. unit .. ",exists] show; hide") end
    end
    movers = { makeMover("L3", followLeft), makeMover("R3") }
    movers[2]:Hide()
    grid = makeGrid()
    restorePositions()
    ns.refreshVisibility()
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= "Padre_UnitFrames" then return end
        self:UnregisterEvent("ADDON_LOADED")
        ns.loadPreferences()
        if InCombatLockdown() then self:RegisterEvent("PLAYER_REGEN_ENABLED") else makeCross() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if not cross then makeCross(); return end
        restorePositions()
        ns.refreshVisibility()
    else
        if event == "PLAYER_REGEN_DISABLED" or InCombatLockdown() then ns.cancelMove() end
        refreshPlaceholders()
    end
end)
