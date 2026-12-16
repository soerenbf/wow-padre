local _, ns = ...
local white = "Interface\\Buttons\\WHITE8X8"

local function segment(card, previousFill, r, g, b)
    local bar = CreateFrame("StatusBar", nil, card)
    bar:SetFrameLevel(card:GetFrameLevel())
    bar:EnableMouse(false)
    bar:SetStatusBarTexture(white)
    bar:SetStatusBarColor(r, g, b)
    -- Native anchors follow the fill without exposing its possibly secret coordinates to Lua.
    bar:SetPoint("TOPLEFT", previousFill, "TOPRIGHT")
    bar:SetPoint("BOTTOMLEFT", previousFill, "BOTTOMRIGHT")
    bar:SetValue(0)
    return bar
end

function ns.attachHealthPrediction(card, health, border, depleted)
    local incomingClamp, absorbClamp = Enum.UnitIncomingHealClampMode, Enum.UnitDamageAbsorbClampMode
    local healAbsorbMode, maxHealthMode = Enum.UnitHealAbsorbMode, Enum.UnitMaximumHealthMode
    if not CreateUnitHealPredictionCalculator or not UnitGetDetailedHealPrediction
        or not (incomingClamp and incomingClamp.MissingHealth and absorbClamp and absorbClamp.MissingHealth
            and healAbsorbMode and healAbsorbMode.ReducedByIncomingHeals and maxHealthMode and maxHealthMode.Default) then return end

    local calculator = CreateUnitHealPredictionCalculator()
    calculator:SetIncomingHealClampMode(incomingClamp.MissingHealth)
    calculator:SetIncomingHealOverflowPercent(1)
    calculator:SetDamageAbsorbClampMode(absorbClamp.MissingHealth)
    calculator:SetHealAbsorbMode(healAbsorbMode.ReducedByIncomingHeals)
    calculator:SetMaximumHealthMode(maxHealthMode.Default)

    -- Keep prediction below health, names, mana and auras without changing their levels.
    local backdrop = CreateFrame("Frame", nil, card)
    backdrop:SetAllPoints(card)
    backdrop:SetFrameLevel(card:GetFrameLevel() - 1)
    backdrop:EnableMouse(false)
    border:SetParent(backdrop)
    border:SetAllPoints(card)
    depleted:SetParent(backdrop)
    depleted:SetAllPoints(health)
    depleted:SetDrawLayer("BORDER")
    local incoming = segment(card, health:GetStatusBarTexture(), 0.62, 0.92, 0.55)
    local absorb = segment(card, incoming:GetStatusBarTexture(), 0.29, 0.66, 0.96)
    local overflow = health:CreateTexture(nil, "OVERLAY", nil, -1)
    overflow:SetPoint("TOPRIGHT", health, "TOPRIGHT")
    overflow:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT")
    overflow:SetWidth(3)
    overflow:SetColorTexture(0.52, 0.80, 1, 1)
    overflow:SetAlphaFromBoolean(false, 1, 0)

    local function refresh(unit, maxHealth)
        if not unit then
            incoming:SetValue(0)
            absorb:SetValue(0)
            overflow:SetAlphaFromBoolean(false, 1, 0)
            return
        end
        UnitGetDetailedHealPrediction(unit, nil, calculator)
        local incomingAmount = calculator:GetIncomingHeals()
        local absorbAmount, clamped = calculator:GetDamageAbsorbs()
        incoming:SetMinMaxValues(0, maxHealth)
        absorb:SetMinMaxValues(0, maxHealth)
        incoming:SetValue(incomingAmount)
        absorb:SetValue(absorbAmount)
        overflow:SetAlphaFromBoolean(clamped, 1, 0)
    end
    return refresh, function(width)
        -- Both bars use the full inner health width as their scale, not the remaining space.
        incoming:SetWidth(width)
        absorb:SetWidth(width)
    end
end
