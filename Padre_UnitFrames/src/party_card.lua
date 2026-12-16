local _, ns = ...
local auras = ns.auras
local cardWidth, cardHeight, selfTop = 196, 60, -96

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
    bg:SetColorTexture(0.08, 0.08, 0.08, 0.95)
    local name = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    name:SetPoint("TOPLEFT", 5, -4)
    name:SetWidth(135)
    name:SetJustifyH("LEFT")
    local target = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    target:SetPoint("TOPRIGHT", -5, -4)
    target:SetText("TARGET")
    local state = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    state:SetPoint("BOTTOMLEFT", 5, 4)

    local range = CreateFrame("Frame", nil, card)
    range:SetAllPoints()
    local rangeText = range:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rangeText:SetPoint("BOTTOMRIGHT", -5, 4)
    rangeText:SetText("Out of range")

    local health = makeBar(card, -18, 16, 0.20, 0.70, 0.35)
    local mana = makeBar(card, -37, 6, 0.25, 0.50, 0.95)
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
    card:SetScript("OnHide", hideTooltip)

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
    card:SetScript("OnShow", updateCard)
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
    RegisterStateDriver(card, "visibility", "[group:raid] hide; [@" .. unit .. ",exists] show; hide")
end

local cross, mover, grab, grid, dragging
local events = CreateFrame("Frame")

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

local function placeCross(x, y)
    cross:ClearAllPoints()
    cross:SetPoint("TOP", UIParent, "TOP", x, y)
end

local function restorePosition()
    local position = type(PadreUnitFramesSettings) == "table" and PadreUnitFramesSettings.position
    local x, y
    if type(position) == "table" then x, y = position.x, position.y end
    if type(x) ~= "number" or type(y) ~= "number" or not (math.abs(x) < math.huge and math.abs(y) < math.huge) then
        x, y = 0, -39
    end
    placeCross(x, y)
end

local function screenOffsets(frame)
    local x, y = frame:GetCenter(), frame:GetTop()
    if x and y then return x - UIParent:GetCenter(), y - UIParent:GetTop() end
end

local function followMover()
    if InCombatLockdown() or IsInRaid() then return end
    local x, y = screenOffsets(mover)
    if x then placeCross(x, y) end
    return x, y
end

local function stopDrag()
    dragging = false
    mover:StopMovingOrSizing()
    mover:SetScript("OnUpdate", nil)
end

local function finishMove(save)
    if dragging then stopDrag() end
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        local x, y
        if save then x, y = followMover() end
        if x then
            if type(PadreUnitFramesSettings) ~= "table" then PadreUnitFramesSettings = {} end
            PadreUnitFramesSettings.position = { x = x, y = y }
        else
            restorePosition()
        end
    end
    mover:Hide()
    grid:Hide()
    if ns.onMoveChanged then ns.onMoveChanged(false) end
end

function ns.cancelMove()
    if mover and mover:IsShown() then finishMove(false) end
end

function ns.toggleMove(settings)
    if InCombatLockdown() or not mover or IsInRaid() then
        ns.cancelMove()
        return false
    end
    if mover:IsShown() then
        finishMove(true)
    else
        local x, y = screenOffsets(cross)
        if not x then return false end
        mover:ClearAllPoints()
        mover:SetPoint("TOP", UIParent, "TOP", x, y)
        -- Let the card be grabbed over the backdrop while keeping Lock and the dropdown above it.
        grab:SetFrameLevel(settings:GetFrameLevel())
        mover:Show()
        grid:Show()
        if ns.onMoveChanged then ns.onMoveChanged(true) end
    end
    return true
end

local function makeCross()
    cross = CreateFrame("Frame", nil, UIParent)
    cross:SetSize(612, 279)
    cross:SetClampedToScreen(true)
    restorePosition()
    -- Vertical gaps leave room for the native debuff row beneath each card.
    makeCard(cross, "player", 0, selfTop)
    makeCard(cross, "party1", 0, 0)
    makeCard(cross, "party2", 208, selfTop)
    makeCard(cross, "party3", 0, -192)
    makeCard(cross, "party4", -208, selfTop)

    -- Keep native dragging detached so it can stop immediately when combat locks the cross.
    mover = CreateFrame("Frame", nil, UIParent)
    mover:SetSize(cross:GetSize())
    mover:SetClampedToScreen(true)
    mover:SetMovable(true)
    mover:SetFrameStrata("DIALOG")
    mover:Hide()
    grid = makeGrid()

    grab = CreateFrame("Frame", nil, mover)
    grab:SetSize(cardWidth, cardHeight)
    grab:SetPoint("TOP", mover, "TOP", 0, selfTop)
    grab:EnableMouse(true)
    local highlight = grab:CreateTexture(nil, "OVERLAY")
    highlight:SetAllPoints()
    highlight:SetColorTexture(0.4, 0.65, 1, 0.18)
    grab:RegisterForDrag("LeftButton")
    grab:SetScript("OnDragStart", function()
        if not InCombatLockdown() and not IsInRaid() and mover:IsShown() and not dragging then
            dragging = true
            mover:StartMoving()
            mover:SetScript("OnUpdate", followMover)
        end
    end)
    grab:SetScript("OnDragStop", function()
        if not dragging then return end
        stopDrag()
        followMover()
    end)
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= "Padre_UnitFrames" then return end
        self:UnregisterEvent("ADDON_LOADED")
        if InCombatLockdown() then self:RegisterEvent("PLAYER_REGEN_ENABLED") else makeCross() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if cross then restorePosition() else makeCross() end
    elseif mover and mover:IsShown() and (event == "PLAYER_REGEN_DISABLED" or InCombatLockdown() or IsInRaid()) then
        finishMove(false)
    end
end)
