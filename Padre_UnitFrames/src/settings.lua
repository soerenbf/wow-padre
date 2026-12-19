local _, ns = ...
local auras, preferences = ns.auras, ns.preferences
if not auras then return end
local DebuffMode, EmptySeats, HealthColor = ns.DebuffMode, ns.EmptySeats, ns.HealthColor
local debuffModes = { DebuffMode.HARMFUL, DebuffMode.MINE, DebuffMode.OFF }
local emptySeatModes = { EmptySeats.SHOW, EmptySeats.HIDE }
local healthColors = { HealthColor.DEFAULT, HealthColor.CLASS }
local healthColorNames = { [HealthColor.DEFAULT] = "Default", [HealthColor.CLASS] = "Class color" }
auras.modeNames = {
    [DebuffMode.HARMFUL] = "All harmful", [DebuffMode.MINE] = "Only what I can dispel", [DebuffMode.OFF] = "None",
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

local function addSlider(parent, anchor, x, key, title)
    local slider = CreateFrame("Slider", nil, parent, "UISliderTemplateWithLabels")
    slider:SetSize(150, 16)
    slider:SetPoint("TOP", anchor, "BOTTOM", x, -24)
    local limits = ns.geometryLimits[key]
    slider:SetMinMaxValues(limits[1], limits[2])
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    slider.Low:SetText(tostring(limits[1]))
    slider.High:SetText(tostring(limits[2]))

    local function refresh()
        slider:SetValue(preferences[key])
        slider.Text:SetText(title .. ": " .. preferences[key])
    end
    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        if value == preferences[key] or not ns.setPreference(key, value) then return end
        slider.Text:SetText(title .. ": " .. value)
        ns.refreshGeometry()
    end)
    return slider, refresh
end

local function addCheckbox(parent, anchor, x, title, select)
    local checkbox = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    checkbox:SetSize(24, 24)
    checkbox:SetPoint("TOP", anchor, "BOTTOM", x, -12)
    checkbox.Text:SetText(title)
    checkbox:SetScript("OnClick", function(self) select(not not self:GetChecked()) end)
    return checkbox
end

function auras.buildSettings(parent)
    local heading = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOP", 0, -70)
    heading:SetText("Unit Frames")
    local solo = addCheckbox(parent, heading, -160, "Show when solo", function(checked)
        displayPreference("showWhenSolo", checked)
    end)
    local replace = addCheckbox(parent, heading, -30, "Replace Blizzard party frames", function(checked)
        ns.setPreference("replacePartyFrames", checked)
        ns.refreshPartyReplacement()
    end)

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
    local size, refreshSize = addSlider(parent, color, -100, "cardSize", "Card size")
    local _, refreshGap = addSlider(parent, color, 100, "cardGap", "Card spacing")
    function ns.refreshSettings()
        refreshSize()
        refreshGap()
        solo:SetChecked(preferences.showWhenSolo)
        replace:SetChecked(preferences.replacePartyFrames)
        UIDropDownMenu_SetText(empty, emptySeatNames[preferences.emptySeats])
        UIDropDownMenu_SetText(debuffs, auras.modeNames[preferences.debuffMode])
        UIDropDownMenu_SetText(color, healthColorNames[preferences.healthColor])
    end
    parent:SetScript("OnShow", ns.refreshSettings)

    local move = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    move:SetSize(110, 24)
    move:SetPoint("TOP", size, "BOTTOM", 100, -16)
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
