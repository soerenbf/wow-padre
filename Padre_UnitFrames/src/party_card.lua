local _, ns = ...
local auras = ns.auras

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
    card:SetSize(196, 60)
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

local cross, mover, dragging
local events = CreateFrame("Frame")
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
    if InCombatLockdown() then return end
    local x, y = screenOffsets(mover)
    if x then placeCross(x, y) end
    return x, y
end

local function finishMove(save)
    if dragging then
        dragging = false
        mover:StopMovingOrSizing()
        mover:SetScript("OnUpdate", nil)
        if InCombatLockdown() then
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
        else
            local x, y
            if save and not IsInRaid() then x, y = followMover() end
            if x then
                if type(PadreUnitFramesSettings) ~= "table" then PadreUnitFramesSettings = {} end
                PadreUnitFramesSettings.position = { x = x, y = y }
            else
                restorePosition()
            end
        end
    end
    mover:Hide()
end

function ns.beginMove()
    if InCombatLockdown() or not cross or IsInRaid() then return false end
    if not mover:IsShown() then
        local x, y = screenOffsets(cross)
        if not x then return false end
        mover:ClearAllPoints()
        mover:SetPoint("TOP", UIParent, "TOP", x, y)
        mover:Show()
    end
    return true
end

local function makeCross()
    cross = CreateFrame("Frame", nil, UIParent)
    cross:SetSize(612, 279)
    cross:SetClampedToScreen(true)
    restorePosition()
    -- Vertical gaps leave room for the native debuff row beneath each card.
    makeCard(cross, "player", 0, -96)
    makeCard(cross, "party1", 0, 0)
    makeCard(cross, "party2", 208, -96)
    makeCard(cross, "party3", 0, -192)
    makeCard(cross, "party4", -208, -96)

    -- Keep native dragging detached so it can stop immediately when combat locks the cross.
    mover = CreateFrame("Frame", nil, UIParent)
    mover:SetSize(612, 279)
    mover:SetClampedToScreen(true)
    mover:SetMovable(true)
    -- Keep the drag handle above the settings window without closing the editor.
    mover:SetFrameStrata("FULLSCREEN_DIALOG")
    mover:Hide()
    local handle = CreateFrame("Button", nil, mover, "UIPanelButtonTemplate")
    handle:SetSize(112, 24)
    handle:SetPoint("BOTTOMLEFT", mover, "TOP", 106, -92)
    handle:SetText("Drag to move")
    handle:RegisterForDrag("LeftButton")
    handle:RegisterForClicks("RightButtonUp")
    handle:SetScript("OnClick", function() finishMove(false) end)
    handle:SetScript("OnDragStart", function()
        if not InCombatLockdown() and not IsInRaid() and mover:IsShown() and not dragging then
            dragging = true
            mover:StartMoving()
            mover:SetScript("OnUpdate", followMover)
        end
    end)
    handle:SetScript("OnDragStop", function()
        if dragging then finishMove(true) end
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
