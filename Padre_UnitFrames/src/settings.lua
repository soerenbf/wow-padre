local _, ns = ...
local auras = ns.auras
local choices = { { "all", "All dispellable" }, { "mine", "Only what I can dispel" }, { "off", "None" } }
auras.modeNames = {}
for _, choice in ipairs(choices) do auras.modeNames[choice[1]] = choice[2] end

function auras.buildSettings(parent)
    local heading = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOP", 0, -70)
    heading:SetText("Unit Frames")
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("TOP", heading, "BOTTOM", 0, -14)
    label:SetText("Choose which debuffs appear on unit frames.")
    local dropdown = CreateFrame("Frame", "PadreUnitFramesDebuffDropdown", parent, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOP", label, "BOTTOM", 0, -6)
    local function refreshDropdown()
        UIDropDownMenu_SetText(dropdown, auras.modeNames[auras.getMode()])
    end
    UIDropDownMenu_SetWidth(dropdown, 200)
    UIDropDownMenu_Initialize(dropdown, function()
        for _, choice in ipairs(choices) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = choice[2]
            info.checked = auras.getMode() == choice[1]
            info.func = function() auras.setMode(choice[1]) end
            UIDropDownMenu_AddButton(info)
        end
    end)
    auras.onModeChanged = refreshDropdown
    parent:SetScript("OnShow", refreshDropdown)
end
