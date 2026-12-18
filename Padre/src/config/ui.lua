local _, ns = ...
local bindings, config = ns.bindings, ns.config
if not bindings then return end

local ui = {}
ns.configUI = ui

local function receiveSpell(box, highestRank)
    local kind, id, bookType, spellID = GetCursorInfo()
    if kind ~= "spell" then return end
    -- With a spellbook payload, the second value is a book slot, not a spell ID.
    id = spellID or (not bookType and id)
    if type(id) ~= "number" or id <= 0 then return end
    local value = tostring(id)
    if highestRank then
        local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
        if not name and GetSpellInfo then name = GetSpellInfo(id) end
        if not name or name == "" then return end
        value = name
    end
    box:SetText(value)
    box:ClearFocus()
    ClearCursor()
end

local function addCheckbox(window, y, text)
    local checkbox = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
    checkbox:SetSize(24, 24)
    checkbox:SetPoint("BOTTOMLEFT", 40, y)
    local label = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("LEFT", checkbox, "RIGHT", 4, 0)
    label:SetText(text)
    return checkbox
end

local function buildSpellGrid(window, parent)
    window.boxes, window.harmBoxes = {}, {}
    for column in ipairs(config.layers) do
        local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", 145 + (column - 1) * 165, -78)
        label:SetText(({ "Base", "L2", "R2", "L2 + R2" })[column])
    end
    for row, face in ipairs(bindings.faces) do
        local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", 30, -111 - (row - 1) * 70)
        label:SetText(({ "A", "B", "X", "Y" })[row])
        window.boxes[face], window.harmBoxes[face] = {}, {}
        for kind, boxes in ipairs({ window.boxes, window.harmBoxes }) do
            local kindLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            kindLabel:SetPoint("TOPLEFT", 55, -108 - (row - 1) * 70 - (kind - 1) * 30)
            kindLabel:SetText(kind == 1 and "Help" or "Harm")
            for column, layer in ipairs(config.layers) do
                local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
                box:SetSize(140, 24)
                box:SetPoint("TOPLEFT", 145 + (column - 1) * 165, -102 - (row - 1) * 70 - (kind - 1) * 30)
                box:SetAutoFocus(false)
                box:SetScript("OnReceiveDrag", function(self) receiveSpell(self, window.highestRank:GetChecked()) end)
                box:SetScript("OnEscapePressed", function(self)
                    self:ClearFocus()
                    window:Hide()
                end)
                box:SetScript("OnEnterPressed", box.ClearFocus)
                boxes[face][layer] = box
            end
        end
    end
end

local function readForm(window)
    local settings = { highestRankOnDrop = not not window.highestRank:GetChecked(),
        focusEnabled = not not window.focusEnabled:GetChecked(), harm = {} }
    for _, face in ipairs(bindings.faces) do
        settings[face], settings.harm[face] = {}, {}
        for _, layer in ipairs(config.layers) do
            for _, pair in ipairs({ { window.boxes, settings }, { window.harmBoxes, settings.harm } }) do
                local text = pair[1][face][layer]:GetText():match("^%s*(.-)%s*$")
                if text ~= "" then pair[2][face][layer] = tonumber(text) or text end
            end
        end
    end
    return settings
end

local function refreshForm(window)
    for _, face in ipairs(bindings.faces) do
        for _, layer in ipairs(config.layers) do
            local value = type(PadreSettings) == "table" and type(PadreSettings[face]) == "table" and PadreSettings[face][layer]
            window.boxes[face][layer]:SetText(value and tostring(value) or "")
            local harm = type(PadreSettings) == "table" and type(PadreSettings.harm) == "table"
                and type(PadreSettings.harm[face]) == "table" and PadreSettings.harm[face][layer]
            window.harmBoxes[face][layer]:SetText(harm and tostring(harm) or "")
        end
    end
    window.focusEnabled:SetChecked(type(PadreSettings) == "table" and PadreSettings.focusEnabled == true)
    window.highestRank:SetChecked(type(PadreSettings) ~= "table" or PadreSettings.highestRankOnDrop ~= false)
    window.debugEnabled:SetChecked(config.isDebugEnabled())
end

local function addCloseButton(panel, window)
    local close = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    close:SetSize(110, 24)
    close:SetPoint("BOTTOM", 0, 24)
    close:SetText("Close")
    close:SetScript("OnClick", function() window:Hide() end)
end

local function createWindow(applySettings)
    local window = CreateFrame("Frame", "PadreSettingsWindow", UIParent, "BackdropTemplate")
    window:SetSize(820, 490)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32, insets = { left = 8, right = 8, top = 8, bottom = 8 } })
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    tinsert(UISpecialFrames, window:GetName())
    if window.EnableGamePadButton and window.SetPropagateKeyboardInput then
        window:SetScript("OnGamePadButtonDown", function(self, button)
            self:SetPropagateKeyboardInput(button ~= "PAD2")
        end)
        window:SetScript("OnGamePadButtonUp", function(self, button)
            self:SetPropagateKeyboardInput(button ~= "PAD2")
            if button == "PAD2" then self:Hide() end
        end)
        window:EnableGamePadButton(true)
    end
    local body = CreateFrame("Frame", nil, window)
    local debugPanel = CreateFrame("Frame", nil, window)
    local tabs = { { "Bindings", "INV_Misc_Book_09", body } }
    if PadreUnitFramesAuras then
        local unitFrames = CreateFrame("Frame", nil, window)
        unitFrames:Hide()
        PadreUnitFramesAuras.buildSettings(unitFrames)
        addCloseButton(unitFrames, window)
        tabs[#tabs + 1] = { "Unit Frames", "Spell_Holy_Heal", unitFrames }
    end
    tabs[#tabs + 1] = { "Debug", "INV_Misc_Wrench_01", debugPanel }
    local function hideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    for index, entry in ipairs(tabs) do
        local name, icon, panel = entry[1], entry[2], entry[3]
        panel:SetAllPoints(window)
        panel:SetShown(index == 1)
        local tab = CreateFrame("Button", nil, window)
        tab:SetSize(36, 36)
        tab:SetPoint("BOTTOMLEFT", window, "TOPLEFT", 15 + (index - 1) * 40, 0)
        tab:SetNormalTexture("Interface\\Icons\\" .. icon)
        tab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        tab:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(name)
            GameTooltip:Show()
        end)
        tab:SetScript("OnLeave", hideTooltip)
        tab:SetScript("OnHide", hideTooltip)
        tab:SetScript("OnClick", function()
            for i, other in ipairs(tabs) do other[3]:SetShown(i == index) end
        end)
    end
    local debugTitle = debugPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    debugTitle:SetPoint("TOP", 0, -20)
    debugTitle:SetText("Debug")
    window.debugEnabled = addCheckbox(debugPanel, 380, "Enable controller debug shortcuts (account-wide)")
    window.debugEnabled:SetScript("OnClick", function(self)
        local ok, reason = config.setDebugEnabled(self:GetChecked())
        if not ok then
            self:SetChecked(config.isDebugEnabled())
            print("Padre: " .. reason)
        end
    end)
    local shortcuts = debugPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    shortcuts:SetPoint("TOPLEFT", 40, -130)
    shortcuts:SetJustifyH("LEFT")
    shortcuts:SetText("Changing this setting reloads the UI. Unsaved binding drafts won't be kept.\n\nWhen enabled, hold both stick clicks outside combat, then press:\n\nD-pad Up: start a new routing trace or stop and keep it.\nD-pad Down: reload the UI (saves the trace).\nD-pad Left / Right: unassigned.")
    addCloseButton(debugPanel, window)
    local title = body:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -20)
    title:SetText("Bindings")
    local help = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    help:SetPoint("TOP", 0, -48)
    help:SetText("Spell name or ID; blank disables binding. Save outside combat.")
    window.focusEnabled = addCheckbox(body, 90, "Enable focus casting")
    window.highestRank = addCheckbox(body, 62, "Use highest known rank for dropped spells (unchecked: exact rank)")
    buildSpellGrid(window, body)
    local save = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    save:SetSize(110, 24)
    save:SetPoint("BOTTOM", -65, 24)
    save:SetText("Save")
    save:SetScript("OnClick", function()
        if InCombatLockdown() then
            print("Padre: settings not saved; leave combat first.")
            return
        end
        if config.saveSettings(readForm(window), applySettings) then
            window:Hide()
            print("Padre: spell bindings saved.")
        end
    end)
    local cancel = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    cancel:SetSize(110, 24)
    cancel:SetPoint("BOTTOM", 65, 24)
    cancel:SetText("Cancel")
    cancel:SetScript("OnClick", function() window:Hide() end)
    return window
end

local settingsWindow
function ui.showSettings(applySettings)
    if not settingsWindow then settingsWindow = createWindow(applySettings) end
    refreshForm(settingsWindow)
    settingsWindow:Show()
end
