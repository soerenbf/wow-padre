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

    local move = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    move:SetSize(110, 24)
    move:SetPoint("TOP", dropdown, "BOTTOM", 0, -16)
    move:SetText("Move")
    move:SetScript("OnClick", function()
        if not ns.toggleMove(parent) then
            print("Padre Unit Frames: move is available solo or in a party, outside combat.")
        end
    end)
    local moveHelp = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    moveHelp:SetPoint("TOP", move, "BOTTOM", 0, -8)
    moveHelp:SetText("Drag your own card, then click Lock.")
    moveHelp:Hide()
    ns.onMoveChanged = function(editing)
        move:SetText(editing and "Lock" or "Move")
        moveHelp:SetShown(editing)
    end
    parent:SetScript("OnHide", ns.cancelMove)
end
