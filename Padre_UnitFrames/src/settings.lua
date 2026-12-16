local _, ns = ...
local auras, preferences = ns.auras, ns.preferences
local DebuffMode, EmptySeats, HealthColor = ns.DebuffMode, ns.EmptySeats, ns.HealthColor
local debuffModes = { DebuffMode.ALL, DebuffMode.MINE, DebuffMode.OFF }
local emptySeatModes = { EmptySeats.SHOW, EmptySeats.HIDE }
local healthColors = { HealthColor.DEFAULT, HealthColor.CLASS }
local healthColorNames = { [HealthColor.DEFAULT] = "Default", [HealthColor.CLASS] = "Class color" }
auras.modeNames = {
    [DebuffMode.ALL] = "All dispellable", [DebuffMode.MINE] = "Only what I can dispel", [DebuffMode.OFF] = "None",
}
local emptySeatNames = { [EmptySeats.SHOW] = "Show", [EmptySeats.HIDE] = "Hide" }

local function addDropdown(parent, name, anchor, key, values, names, select)
    local dropdown = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOP", anchor, "BOTTOM", 0, -6)
    UIDropDownMenu_SetWidth(dropdown, 200)
    UIDropDownMenu_Initialize(dropdown, function()
        for _, value in ipairs(values) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = names[value]
            info.checked = preferences[key] == value
            info.func = function() select(value) end
            UIDropDownMenu_AddButton(info)
        end
    end)
    return dropdown
end

local function displayPreference(key, value)
    ns.setPreference(key, value)
    ns.refreshVisibility()
    ns.refreshSettings()
end

function auras.buildSettings(parent)
    local heading = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOP", 0, -70)
    heading:SetText("Unit Frames")
    local solo = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    solo:SetSize(24, 24)
    solo:SetPoint("TOP", heading, "BOTTOM", -45, -12)
    solo:SetScript("OnClick", function(self) displayPreference("showWhenSolo", not not self:GetChecked()) end)
    local soloLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    soloLabel:SetPoint("LEFT", solo, "RIGHT", 4, 0)
    soloLabel:SetText("Show when solo")

    local emptyLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyLabel:SetPoint("TOP", heading, "BOTTOM", 0, -46)
    emptyLabel:SetText("Empty seats")
    local empty = addDropdown(parent, "PadreUnitFramesEmptySeatsDropdown", emptyLabel, "emptySeats",
        emptySeatModes, emptySeatNames, function(value) displayPreference("emptySeats", value) end)
    local debuffLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    debuffLabel:SetPoint("TOP", empty, "BOTTOM", 0, -14)
    debuffLabel:SetText("Debuffs")
    local debuffs = addDropdown(parent, "PadreUnitFramesDebuffDropdown", debuffLabel, "debuffMode",
        debuffModes, auras.modeNames, auras.setMode)
    local colorLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    colorLabel:SetPoint("TOP", debuffs, "BOTTOM", 0, -14)
    colorLabel:SetText("Health color")
    local color = addDropdown(parent, "PadreUnitFramesHealthColorDropdown", colorLabel, "healthColor",
        healthColors, healthColorNames, function(value)
            if not ns.setPreference("healthColor", value) then return end
            ns.refreshHealthColors()
            ns.refreshSettings()
        end)
    function ns.refreshSettings()
        solo:SetChecked(preferences.showWhenSolo)
        UIDropDownMenu_SetText(empty, emptySeatNames[preferences.emptySeats])
        UIDropDownMenu_SetText(debuffs, auras.modeNames[preferences.debuffMode])
        UIDropDownMenu_SetText(color, healthColorNames[preferences.healthColor])
    end
    parent:SetScript("OnShow", ns.refreshSettings)

    local move = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    move:SetSize(110, 24)
    move:SetPoint("TOP", color, "BOTTOM", 0, -16)
    move:SetText("Move")
    move:SetScript("OnClick", function()
        if not ns.toggleMove(parent) then
            print("Padre Unit Frames: move is available outside combat.")
        end
    end)
    local moveHelp = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    moveHelp:SetPoint("TOP", move, "BOTTOM", 0, -8)
    moveHelp:SetText("Drag either cross by a card, then click Lock.")
    moveHelp:Hide()
    ns.onMoveChanged = function(editing)
        move:SetText(editing and "Lock" or "Move")
        moveHelp:SetShown(editing)
    end
    parent:SetScript("OnHide", function() ns.cancelMove() end)
end
