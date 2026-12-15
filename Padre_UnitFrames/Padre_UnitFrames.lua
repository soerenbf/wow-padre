local unit = "party1"
local filters = { all = "HARMFUL|DISPELLABLE", mine = "HARMFUL|RAID" }
local modeNames = { all = "All dispellable", mine = "Only what I can dispel", off = "Off" }

local function MakeBar(parent, top, height, r, g, b)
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

local function MakeDebuffButton(button)
    button:SetSize(24, 24)
    button:EnableMouse(false)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    button:SetIcon(icon)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints()
    button:AddDispelTypeTexture(border, { style = Enum.CustomAuraButtonDispelTypeTextureStyle.BorderWithIcon })
end

local function InspectRaidSeats()
    local snapshot, reason
    if PadreGetRaidSeatSnapshot then snapshot, reason = PadreGetRaidSeatSnapshot() end
    if not snapshot then
        print("Padre Unit Frames: no raid seat snapshot (" .. (reason or "readback-unavailable") .. ").")
        return
    end
    for _, stick in ipairs({ "L3", "R3" }) do
        local seats = snapshot[stick]
        if seats then
            local labels = {}
            for i, direction in ipairs({ "center", "up", "right", "down", "left" }) do
                local token = seats[i]
                local name = token and UnitName(token)
                if issecretvalue and issecretvalue(name) then name = nil end
                labels[i] = direction .. "=" .. (token or "-") .. (name and ":" .. name or "")
            end
            print("Padre Unit Frames: " .. stick .. " " .. table.concat(labels, " "))
        else
            print("Padre Unit Frames: " .. stick .. " has no subgroup.")
        end
    end
end

local function MakeCard(events)
    local card = CreateFrame("Button", "PadreUnitFramesParty1", UIParent, "SecureUnitButtonTemplate")
    card:Hide()
    card:SetSize(196, 60)
    card:SetPoint("TOP", UIParent, "TOP", 0, -135)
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

    local health = MakeBar(card, -18, 16, 0.20, 0.70, 0.35)
    local mana = MakeBar(card, -37, 6, 0.25, 0.50, 0.95)
    local manaType = Enum.PowerType.Mana

    local auras = CreateFrame("AuraContainer", nil, card, "CustomAuraContainerTemplate")
    auras:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -3)
    auras:SetUnit(unit)
    auras:SetEditModePreviewEnabled(false)
    -- shortcut: one row of seven debuffs for the proof, revisit overflow with the full layout.
    auras:AddAuraGroup("debuffs", filters.all, {
        maxFrameCount = 7, initializeFrame = MakeDebuffButton, layout = { elementSpacing = 3 },
    })
    auras:SetEnabled(true)

    SLASH_PADREUNITFRAMES1 = "/padreuf"
    SlashCmdList.PADREUNITFRAMES = function(message)
        local mode = message:match("^%s*(%a+)%s*$")
        mode = mode and mode:lower()
        if mode == "seats" then return InspectRaidSeats() end
        if not modeNames[mode] then
            print("Padre Unit Frames: /padreuf all|mine|off|seats")
            return
        end
        if filters[mode] then auras:SetAuraGroupFilterString("debuffs", filters[mode]) end
        auras:SetEnabled(mode ~= "off")
        print("Padre Unit Frames: " .. modeNames[mode])
    end

    local function HideTooltip()
        if GameTooltip:IsOwned(card) then GameTooltip:Hide() end
    end
    local function UpdateTooltip()
        if UnitExists(unit) and GameTooltip:SetUnit(unit) then
            GameTooltip:Show()
        else
            HideTooltip()
        end
    end
    card:SetScript("OnEnter", function()
        GameTooltip:SetOwner(card, "ANCHOR_RIGHT")
        UpdateTooltip()
    end)
    card:SetScript("OnLeave", HideTooltip)
    card:SetScript("OnHide", HideTooltip)

    local function UpdateCard()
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
        local inRange, checked = UnitInRange(unit)
        range:SetAlphaFromBoolean(checked, 1, 0)
        rangeText:SetAlphaFromBoolean(inRange, 0, 1)
    end
    card:SetScript("OnShow", UpdateCard)
    events:SetScript("OnEvent", function(_, event)
        if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
            auras:UpdateAllAuras()
            if GameTooltip:IsOwned(card) then UpdateTooltip() end
        elseif event == "SPELLS_CHANGED" then
            auras:UpdateAllAuras()
            return
        end
        UpdateCard()
    end)
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "SPELLS_CHANGED" }) do
        events:RegisterEvent(event)
    end
    for _, event in ipairs({ "UNIT_NAME_UPDATE", "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE",
        "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_IN_RANGE_UPDATE" }) do
        events:RegisterUnitEvent(event, unit)
    end
    RegisterStateDriver(card, "visibility", "[group:raid] hide; [@party1,exists] show; hide")
end

local events = CreateFrame("Frame")
if InCombatLockdown() then
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        MakeCard(self)
    end)
else
    MakeCard(events)
end
