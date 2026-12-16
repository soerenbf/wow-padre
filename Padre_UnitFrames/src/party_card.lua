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

local function makeCard(unit, x, y)
    local card = CreateFrame("Button", "PadreUnitFrames" .. unit:gsub("^%l", string.upper), UIParent,
        "SecureUnitButtonTemplate")
    card:Hide()
    card:SetSize(196, 60)
    card:SetPoint("TOP", UIParent, "TOP", x, y)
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

local function makeCross()
    -- Vertical gaps leave room for the native debuff row beneath each card.
    makeCard("player", 0, -135)
    makeCard("party1", 0, -39)
    makeCard("party2", 208, -135)
    makeCard("party3", 0, -231)
    makeCard("party4", -208, -135)
end

if InCombatLockdown() then
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        makeCross()
    end)
else
    makeCross()
end
