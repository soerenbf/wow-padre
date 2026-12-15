local tracing = false
local traceLimit = 200

local function Record(_, event, detail)
    if not tracing then return end
    local trace = PadreProofTrace
    if #trace >= traceLimit then table.remove(trace, 1) end
    trace[#trace + 1] = ("%.3f %s %s %s"):format(GetTime(), InCombatLockdown() and "combat" or "peace", event, detail)
end

local StartProbe, ShowSettings
SLASH_PADRE1 = "/padre"
SlashCmdList.PADRE = function(message)
    if message == "trace on" then
        PadreProofTrace = {}
        tracing = true
        print("Padre: recording the last 200 routing events. /reload saves the trace and stops recording.")
    elseif message == "trace off" then
        tracing = false
        print("Padre: recording stopped. /reload saves the trace.")
    elseif message == "probe on" and StartProbe then
        StartProbe()
    elseif message == "" or message == "settings" then
        if ShowSettings then ShowSettings() end
    else
        print("Padre: /padre opens spell settings.")
        print("/padre trace on|off controls routing trace; /reload saves it.")
        print("/padre probe on enables the no-cast trace until /reload.")
    end
end

local sticks = { "PADLSTICK", "PADRSTICK" }
local triggers = { "PADLTRIGGER", "PADRTRIGGER" }
local directions = { "PADDUP", "PADDRIGHT", "PADDDOWN", "PADDLEFT" }
local faces = { "PAD1", "PAD2", "PAD3", "PAD4" }
-- A trigger may also be a keyboard modifier; keep every stick release reachable.
local prefixes = { "", "SHIFT-", "CTRL-", "ALT-", "CTRL-SHIFT-", "ALT-SHIFT-", "CTRL-ALT-", "CTRL-ALT-SHIFT-" }
local indexes = {}
for _, keys in ipairs({ sticks, triggers, directions }) do
    for _, key in ipairs(keys) do
        local index = C_GamePad and C_GamePad.ButtonBindingToIndex and C_GamePad.ButtonBindingToIndex(key)
        if not index or index < 0 then
            print("Padre: proof disabled; missing gamepad button index for " .. key)
            return
        end
        indexes[key] = index + 1
    end
end

local input = CreateFrame("Button", "PadreProofInput", UIParent, "SecureHandlerClickTemplate")
local held = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
local cast = CreateFrame("Button", "PadreProofCast", UIParent, "SecureActionButtonTemplate")
input:RegisterForClicks("AnyDown", "AnyUp")
cast:RegisterForClicks("AnyDown", "AnyUp")
cast:SetAttribute("useOnKeyDown", true)
input.Record, cast.Record = Record, Record
SecureHandlerSetFrameRef(input, "held", held)
input:SetAttribute("face-target", cast:GetName())
local function SetChordAttributes(frame)
    for key, index in pairs(indexes) do frame:SetAttribute("index-" .. key, index) end
    for i, key in ipairs(directions) do frame:SetAttribute("direction-" .. i, key) end
end
SetChordAttributes(cast)
SetChordAttributes(input)
for i, key in ipairs(faces) do input:SetAttribute("face-" .. i, key) end
for i, prefix in ipairs(prefixes) do input:SetAttribute("prefix-" .. i, prefix) end

local layers = { "base", "L2", "R2", "both" }
local function SafeSpellText(text)
    return type(text) == "string" and text:find("%S") and not text:find("[%c%[%];|/\\!@(),]")
end

local function ResolveSpell(value)
    if not C_Spell or not C_Spell.GetSpellName then return end
    local id = tonumber(value)
    local name, subtext
    if id then
        if not (id >= 1 and id <= 4294967295 and id % 1 == 0) then return end
    elseif type(value) == "string" then
        name, subtext = value:match("^(.-)%((.-)%)$")
        if subtext then
            if not SafeSpellText(name) or not SafeSpellText(subtext) then return end
            id = C_Spell.GetSpellIDForSpellIdentifier and C_Spell.GetSpellIDForSpellIdentifier(value)
        elseif SafeSpellText(value) then
            name = C_Spell.GetSpellName(value)
            if SafeSpellText(name) then return name end
        end
    end
    if not id or not C_Spell.GetSpellSubtext or not C_Spell.GetSpellIDForSpellIdentifier then return end

    name = C_Spell.GetSpellName(id)
    if not SafeSpellText(name) then return end
    local rank = C_Spell.GetSpellSubtext(id)
    if subtext and (not rank or subtext:lower() ~= rank:lower()) then return end
    if rank == "" and C_Spell.IsSpellDataCached and C_Spell.IsSpellDataCached(id) then
        rank = nil
    elseif not SafeSpellText(rank) then
        return
    end
    -- Match the spellbook's macro syntax and reject ambiguous or unavailable ranks.
    local token = rank and (name .. "(" .. rank .. ")") or name
    if C_Spell.GetSpellIDForSpellIdentifier(token) == id then return token end
end

local function ApplySettings(settings)
    if InCombatLockdown() then return false end
    cast:SetAttribute("focus-enabled", settings.focusEnabled == true)
    for _, face in ipairs(faces) do
        for _, layer in ipairs(layers) do
            local value = type(settings[face]) == "table" and settings[face][layer] or nil
            local harm = type(settings.harm) == "table" and type(settings.harm[face]) == "table" and settings.harm[face][layer] or nil
            cast:SetAttribute("spell-" .. face .. "-" .. layer, ResolveSpell(value))
            cast:SetAttribute("harm-spell-" .. face .. "-" .. layer, ResolveSpell(harm))
        end
    end
    return true
end

local function ReceiveSpell(box, highestRank)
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

local settingsWindow
ShowSettings = function()
    if not settingsWindow then
        local window = CreateFrame("Frame", "PadreSettingsWindow", UIParent, "BackdropTemplate")
        settingsWindow = window
        window:SetSize(820, 490)
        window:SetPoint("CENTER")
        window:SetFrameStrata("DIALOG")
        window:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32, insets = { left = 8, right = 8, top = 8, bottom = 8 } })
        window:SetMovable(true)
        window:EnableMouse(true)
        window:RegisterForDrag("LeftButton")
        window:SetScript("OnDragStart", window.StartMoving)
        window:SetScript("OnDragStop", window.StopMovingOrSizing)
        local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -20)
        title:SetText("Bindings")
        local help = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        help:SetPoint("TOP", 0, -48)
        help:SetText("Spell name or ID; blank disables binding. Save outside combat.")
        local focusEnabled = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
        focusEnabled:SetSize(24, 24)
        focusEnabled:SetPoint("BOTTOMLEFT", 40, 90)
        local focusLabel = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        focusLabel:SetPoint("LEFT", focusEnabled, "RIGHT", 4, 0)
        focusLabel:SetText("Enable focus casting")
        window.focusEnabled = focusEnabled
        local highestRank = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
        highestRank:SetSize(24, 24)
        highestRank:SetPoint("BOTTOMLEFT", 40, 62)
        local rankLabel = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        rankLabel:SetPoint("LEFT", highestRank, "RIGHT", 4, 0)
        rankLabel:SetText("Use highest known rank for dropped spells (unchecked: exact rank)")
        window.highestRank = highestRank
        window.boxes, window.harmBoxes = {}, {}
        for column, layer in ipairs(layers) do
            local label = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            label:SetPoint("TOPLEFT", 145 + (column - 1) * 165, -78)
            label:SetText(({ "Base", "L2", "R2", "L2 + R2" })[column])
        end
        for row, face in ipairs(faces) do
            local label = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            label:SetPoint("TOPLEFT", 30, -111 - (row - 1) * 70)
            label:SetText(({ "A", "B", "X", "Y" })[row])
            window.boxes[face], window.harmBoxes[face] = {}, {}
            for kind, boxes in ipairs({ window.boxes, window.harmBoxes }) do
                local kindLabel = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                kindLabel:SetPoint("TOPLEFT", 55, -108 - (row - 1) * 70 - (kind - 1) * 30)
                kindLabel:SetText(kind == 1 and "Help" or "Harm")
                for column, layer in ipairs(layers) do
                    local box = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
                    box:SetSize(140, 24)
                    box:SetPoint("TOPLEFT", 145 + (column - 1) * 165, -102 - (row - 1) * 70 - (kind - 1) * 30)
                    box:SetAutoFocus(false)
                    box:SetScript("OnReceiveDrag", function(self) ReceiveSpell(self, highestRank:GetChecked()) end)
                    box:SetScript("OnEscapePressed", box.ClearFocus)
                    box:SetScript("OnEnterPressed", box.ClearFocus)
                    boxes[face][layer] = box
                end
            end
        end
        local save = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
        save:SetSize(110, 24)
        save:SetPoint("BOTTOM", -65, 24)
        save:SetText("Save")
        save:SetScript("OnClick", function()
            if InCombatLockdown() then
                print("Padre: settings not saved; leave combat first.")
                return
            end
            local settings = { highestRankOnDrop = not not highestRank:GetChecked(),
                focusEnabled = not not focusEnabled:GetChecked(), harm = {} }
            for _, face in ipairs(faces) do
                settings[face], settings.harm[face] = {}, {}
                for _, layer in ipairs(layers) do
                    for _, pair in ipairs({ { window.boxes, settings }, { window.harmBoxes, settings.harm } }) do
                        local text = pair[1][face][layer]:GetText():match("^%s*(.-)%s*$")
                        if text ~= "" then pair[2][face][layer] = tonumber(text) or text end
                    end
                end
            end
            if ApplySettings(settings) then
                PadreSettings = settings
                window:Hide()
                print("Padre: spell bindings saved.")
            end
        end)
        local cancel = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
        cancel:SetSize(110, 24)
        cancel:SetPoint("BOTTOM", 65, 24)
        cancel:SetText("Cancel")
        cancel:SetScript("OnClick", function() window:Hide() end)
    end
    for _, face in ipairs(faces) do
        for _, layer in ipairs(layers) do
            local value = type(PadreSettings) == "table" and type(PadreSettings[face]) == "table" and PadreSettings[face][layer]
            settingsWindow.boxes[face][layer]:SetText(value and tostring(value) or "")
            local harm = type(PadreSettings) == "table" and type(PadreSettings.harm) == "table"
                and type(PadreSettings.harm[face]) == "table" and PadreSettings.harm[face][layer]
            settingsWindow.harmBoxes[face][layer]:SetText(harm and tostring(harm) or "")
        end
    end
    settingsWindow.focusEnabled:SetChecked(type(PadreSettings) == "table" and PadreSettings.focusEnabled == true)
    settingsWindow.highestRank:SetChecked(type(PadreSettings) ~= "table" or PadreSettings.highestRankOnDrop ~= false)
    settingsWindow:Show()
end

local releaseWatch = CreateFrame("Frame")
local function SticksActive()
    return input:GetAttribute("PADLSTICK") or input:GetAttribute("PADRSTICK")
end

local function CheckRelease(self, elapsed)
    if InCombatLockdown() or not SticksActive() then
        self:SetScript("OnUpdate", nil)
        return
    end
    self.elapsed = self.elapsed + elapsed
    if self.elapsed < 0.1 then return end
    self.elapsed = 0
    local id = C_GamePad.GetCombinedDeviceID()
    local state = id and C_GamePad.GetDeviceMappedState(id)
    local buttons = state and state.buttons
    if not buttons or buttons[indexes.PADLSTICK] ~= false or buttons[indexes.PADRSTICK] ~= false then return end

    -- Restricted ClearBindings uses ClearOverrideBindings on the same owner.
    ClearOverrideBindings(held)
    input:SetAttribute("PADLSTICK", false)
    input:SetAttribute("PADRSTICK", false)
    self:SetScript("OnUpdate", nil)
    Record(nil, "proactive-recovery", "overrides=off")
end

input.StartReleaseWatch = function()
    if InCombatLockdown() or not SticksActive() or not ClearOverrideBindings
        or not C_GamePad.GetCombinedDeviceID or not C_GamePad.GetDeviceMappedState then return end
    releaseWatch.elapsed = 0
    releaseWatch:SetScript("OnUpdate", CheckRelease)
end

local readPad = [=[
    local state = GetGamePadState and GetGamePadState()
    local pad = state and state.buttons
]=]
local recoverOverrides = [=[
    if (inputOwner:GetAttribute("PADLSTICK") or inputOwner:GetAttribute("PADRSTICK")) and pad
        and pad[inputOwner:GetAttribute("index-PADLSTICK")] == false
        and pad[inputOwner:GetAttribute("index-PADRSTICK")] == false then
        inputOwner:SetAttribute("PADLSTICK", false)
        inputOwner:SetAttribute("PADRSTICK", false)
        inputOwner:GetFrameRef("held"):ClearBindings()
        if inputOwner.CallMethod then inputOwner:CallMethod("Record", "recovery", button .. " overrides=off") end
        return false
    end
]=]

input:SetAttribute("_onclick", [=[
    local edge = down and "down" or "up"
    local isStick = button == "PADLSTICK" or button == "PADRSTICK"
    -- Keep normal stick presses and final releases on the edge-driven path.
    if not isStick or (not down and self:GetAttribute(button == "PADLSTICK" and "PADRSTICK" or "PADLSTICK")) then
        local inputOwner = self
    ]=] .. readPad .. recoverOverrides .. [=[
    end
    if not isStick then
        if self.CallMethod then self:CallMethod("Record", "direction", button .. " " .. edge) end
        return
    end

    local wasHeld = self:GetAttribute("PADLSTICK") or self:GetAttribute("PADRSTICK") or false
    self:SetAttribute(button, down and true or false)
    local isHeld = self:GetAttribute("PADLSTICK") or self:GetAttribute("PADRSTICK") or false
    if wasHeld ~= isHeld then
        local owner = self:GetFrameRef("held")
        if isHeld then
            local faceTarget = self:GetAttribute("face-target")
            for i = 1, 8 do
                local prefix = self:GetAttribute("prefix-" .. i)
                for j = 1, 4 do
                    local direction = self:GetAttribute("direction-" .. j)
                    local face = self:GetAttribute("face-" .. j)
                    owner:SetBindingClick(true, prefix .. direction, "PadreProofInput", direction)
                    owner:SetBindingClick(true, prefix .. face, faceTarget, face)
                end
            end
            if self.CallMethod then self:CallMethod("StartReleaseWatch") end
        else
            owner:ClearBindings()
        end
    end
    if self.CallMethod then
        self:CallMethod("Record", "stick", button .. " " .. edge .. (isHeld and " overrides=on" or " overrides=off"))
    end
]=])

-- Physical state, not the direction binding's edges, covers D-pad-first chords.
local keyDown = "if not down then return false end\n"
local readChord = [=[
    if not pad then
        if self.CallMethod then self:CallMethod("Record", event, button .. " result=pad-state-unavailable") end
        return false
    end

    local l3 = pad[self:GetAttribute("index-PADLSTICK")]
    local r3 = pad[self:GetAttribute("index-PADRSTICK")]
    local l2 = pad[self:GetAttribute("index-PADLTRIGGER")]
    local r2 = pad[self:GetAttribute("index-PADRTRIGGER")]
    local stick = l3 and (r3 and "both" or "L3") or (r3 and "R3" or "none")
    local layer = l2 and (r2 and "both" or "L2") or (r2 and "R2" or "base")
    if l2 == nil or r2 == nil then layer = "unknown" end
    local direction, directionIndex, result
    for i = 1, 4 do
        local key = self:GetAttribute("direction-" .. i)
        local pressed = pad[self:GetAttribute("index-" .. key)]
        if pressed == nil then
            result = "pad-state-unavailable"
            break
        elseif pressed then
            if direction then
                direction, result = "multiple", "multiple-directions"
                break
            end
            direction, directionIndex = key, i
        end
    end

    if l3 == nil or r3 == nil or layer == "unknown" then
        result = "pad-state-unavailable"
    elseif stick == "both" then
        if event ~= "face" or not self:GetAttribute("focus-enabled") then
            result = "both-sticks"
        elseif not inputOwner:GetAttribute("PADLSTICK") or not inputOwner:GetAttribute("PADRSTICK") then
            result = "stick-state-mismatch"
        elseif not result and direction then
            result = "focus-direction-held"
        end
    elseif stick == "none" then
        result = "no-stick"
    elseif not inputOwner:GetAttribute(l3 and "PADLSTICK" or "PADRSTICK")
        or inputOwner:GetAttribute(l3 and "PADRSTICK" or "PADLSTICK") then
        result = "stick-state-mismatch"
    end
]=]

-- A name-filtered header supplies the player's live raid token; restricted code has no UnitIsUnit.
local function CreateRaidHeader(filter, value)
    local header = CreateFrame("Frame", nil, UIParent, "SecureRaidGroupHeaderTemplate")
    header:Hide()
    header:SetAttribute("showRaid", true)
    header:SetAttribute(filter, value)
    header:SetAttribute("sortMethod", "INDEX")
    header:SetAttribute("unitsPerColumn", 5)
    header:SetAttribute("template", "SecureFrameTemplate")
    header:SetAttribute("templateType", "Frame")
    header:SetAttribute("initialConfigFunction", "self:SetWidth(1) self:SetHeight(1)")
    -- WoW only refreshes visible headers. No artwork or input surface.
    header:SetAlpha(0)
    header:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT")
    header:Show()
    return header
end

local subgroupHeadersReady, selfHeader
local function RaidSelfName()
    if not IsInRaid() then return end
    local count = GetNumGroupMembers()
    local selfIndex
    for i = 1, count do
        if UnitIsUnit("raid" .. i, "player") then
            if selfIndex then return end
            selfIndex = i
        end
    end
    if not selfIndex then return end

    -- Forever matches the full roster string; commas would add another filter entry.
    local name = GetRaidRosterInfo(selfIndex)
    if type(name) ~= "string" or not name:find("%S") or name == UNKNOWNOBJECT or name:find(",", 1, true) then return end
    for i = 1, count do
        if i ~= selfIndex and GetRaidRosterInfo(i) == name then return end
    end
    return name
end

local function PrepareRaidHeaders()
    if InCombatLockdown() then return end
    if not subgroupHeadersReady and not IsInRaid() then return end
    if not subgroupHeadersReady then
        for group = 1, 8 do
            SecureHandlerSetFrameRef(input, "group" .. group, CreateRaidHeader("groupFilter", tostring(group)))
        end
        subgroupHeadersReady = true
    end
    local name = RaidSelfName()
    if not name then
        if selfHeader then selfHeader:Hide() end
    elseif not selfHeader then
        selfHeader = CreateRaidHeader("nameList", name)
        SecureHandlerSetFrameRef(input, "raid-self", selfHeader)
    else
        if selfHeader:GetAttribute("nameList") ~= name then
            selfHeader:Hide()
            selfHeader:SetAttribute("nameList", name)
        end
        selfHeader:Show()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:SetScript("OnEvent", function(_, event)
    if event ~= "GROUP_ROSTER_UPDATE" then
        input:StartReleaseWatch()
        if type(PadreSettings) ~= "table" then PadreSettings = {} end
        ApplySettings(PadreSettings)
    end
    PrepareRaidHeaders()
end)

-- Shared by the action, no-cast probe, and seat readback. No readback feeds routing.
local checkRaidToken = [=[
    local index = type(token) == "string" and tonumber(token:match("^raid([1-9]%d?)$"))
    local status
    if not child then status = "no-child-ref"
    elseif token == nil then status = "empty"
    elseif not index or index > 40 then status = "invalid-unit"
    elseif not UnitExists(token) then status = "unit-missing"
    end
]=]
local readRaidLayout = [=[
    local ownHeader = inputOwner:GetFrameRef("raid-self")
    local selfHeaderStatus = ownHeader and "hidden" or "no-header-ref"
    if ownHeader and ownHeader:IsVisible() then
        local child = ownHeader:GetFrameRef("child1")
        local token = child and child:GetAttribute("unit")
    ]=] .. checkRaidToken .. [=[
        local second = ownHeader:GetFrameRef("child2")
        selfHeaderStatus = status or (second and second:GetAttribute("unit") ~= nil and "multiple-units")
        if not selfHeaderStatus then selfUnit, selfHeaderStatus = token, "ok" end
    end

    local own, selfSlot, selfCount, other, populated, incomplete = nil, nil, 0, nil, 0, false
    for id = 1, 8 do
        local header = inputOwner:GetFrameRef("group" .. id)
        if not header or not header:IsVisible() or not header:GetFrameRef("child1") then
            incomplete = true
            if snapshot then snapshot = snapshot .. "header-unavailable;" end
        else
            local occupied, hasSelf = false, false
            for i = 1, 5 do
                local child = header:GetFrameRef("child" .. i)
                local token = child and child:GetAttribute("unit")
                if token ~= nil then
                    occupied = true
                    if token == selfUnit then
                        own, selfSlot, selfCount, hasSelf = id, i, selfCount + 1, true
                    end
                end
                if snapshot then
                ]=] .. checkRaidToken .. [=[
                    local label = status == "unit-missing" and "!" .. token or status or token
                    snapshot = snapshot .. label .. ","
                end
            end
            if occupied then
                populated = populated + 1
                if not hasSelf then other = id end
            end
            if snapshot then snapshot = snapshot .. ";" end
        end
    end

    local layoutStatus
    if incomplete then
        layoutStatus = "header-unavailable"
    elseif selfCount ~= 1 then
        layoutStatus = "own-subgroup-unavailable"
    elseif populated > 2 then
        layoutStatus = "unsupported-layout"
    end
]=]
local readRaidSeat = [=[
    if l3 and not directionIndex then
        unit = "player"
    elseif layoutStatus then
        result = layoutStatus
    elseif l3 then
        group, slot = own, directionIndex
        if slot >= selfSlot then slot = slot + 1 end
    elseif other then
        group, slot = other, (directionIndex or 0) + 1
    else
        result = "other-subgroup-unavailable"
    end
    if slot then
        local child = inputOwner:GetFrameRef("group" .. group):GetFrameRef("child" .. slot)
        local token = child and child:GetAttribute("unit")
    ]=] .. checkRaidToken .. [=[
        if not status or status == "unit-missing" then unit = token end
        result = status
    end
]=]

local readRaid = readRaidLayout .. readRaidSeat
local readRaidSeats = [=[
    if not self.CallMethod then return end
    if not PlayerInGroup or PlayerInGroup() ~= "raid" then
        self:CallMethod("ReceiveRaidSeats", PlayerInGroup and "not-in-raid" or "group-state-unavailable")
        return
    end
    local inputOwner, selfUnit, snapshot = self
]=] .. readRaidLayout .. [=[
    if layoutStatus then
        self:CallMethod("ReceiveRaidSeats", layoutStatus)
        return
    end

    local seats = ""
    for side = 1, (other and 2 or 1) do
        local l3 = side == 1
        for seat = 0, 4 do
            local directionIndex = seat ~= 0 and seat or nil
            local unit, result, group, slot
        ]=] .. readRaidSeat .. [=[
            if result and result ~= "empty" and result ~= "no-child-ref" then
                self:CallMethod("ReceiveRaidSeats", result)
                return
            end
            seats = seats .. (unit or "-") .. ","
        end
        if l3 then seats = seats .. ";" end
    end
    self:CallMethod("ReceiveRaidSeats", seats)
]=]

local function DecodeRaidSeats(row)
    local seats = {}
    for unit in row:gmatch("[^,]+") do seats[#seats + 1] = unit ~= "-" and unit end
    return seats
end

-- Fresh copy in center/up/right/down/left order; false is a hole, nil R3 means no other subgroup.
-- A failed read returns nil and a reason, never a partial or cached layout.
function PadreGetRaidSeatSnapshot()
    if InCombatLockdown() then return nil, "combat-lockdown" end
    if not SecureHandlerExecute then return nil, "readback-unavailable" end
    local seats
    input.ReceiveRaidSeats = function(_, value) seats = value end
    local ok = pcall(SecureHandlerExecute, input, readRaidSeats)
    input.ReceiveRaidSeats = nil
    if not ok or (issecretvalue and issecretvalue(seats)) or type(seats) ~= "string" then
        return nil, "readback-unavailable"
    end
    local l3, r3 = seats:match("^([^;]+);([^;]*)$")
    if not l3 then return nil, seats end
    return { L3 = DecodeRaidSeats(l3), R3 = r3 ~= "" and DecodeRaidSeats(r3) or nil }
end

SecureHandlerWrapScript(cast, "OnClick", input, [=[
    self:SetAttribute("type", nil)
    self:SetAttribute("macrotext", nil)
    local inputOwner, event = control, "face"
    if inputOwner:GetAttribute("face-target") ~= self:GetName() then return false end
]=] .. readPad .. recoverOverrides .. keyDown .. readChord .. [=[
    local unit, spell, clause
    if not result then
        local binding = button .. "-" .. layer
        spell = self:GetAttribute("spell-" .. binding)
        if stick == "both" then
            local harm = self:GetAttribute("harm-spell-" .. binding)
            if spell then clause = "[@focus,help] " .. spell end
            if harm then clause = (clause and clause .. "; " or "") .. "[@focus,harm] " .. harm end
            unit, result = "focus", clause and "route" or "blank-binding"
        elseif not spell then
            result = "blank-binding"
        else
            local groupMode = PlayerInGroup and (PlayerInGroup() or "solo")
            if groupMode == "raid" then
                if l3 and not directionIndex then
                    unit = "player"
                else
                    local group, slot, snapshot, selfUnit
                ]=] .. readRaid .. [=[
                end
            elseif groupMode == "solo" or groupMode == "party" then
                if l3 and not directionIndex then
                    unit = "player"
                elseif l3 and groupMode == "party" then
                    unit = "party" .. directionIndex
                end
            else
                result = "group-state-unavailable"
            end
            if not result then
                if not unit then result = "no-recipient"
                elseif not UnitExists(unit) then result = "unit-missing"
                else clause, result = "[@" .. unit .. "] " .. spell, "route"
                end
            end
        end
    end
    if self.CallMethod then
        self:CallMethod("Record", "face", format("%s stick=%s direction=%s layer=%s unit=%s spell=%s result=%s",
            button, stick, direction or "none", layer, unit or "-", (stick == "both" and clause or spell) or "-", result))
    end
    if result ~= "route" then return false end
    self:SetAttribute("macrotext", "/cast " .. clause .. "\n/stopspelltarget")
    self:SetAttribute("type", "macro")
    return nil, true
]=], [=[
    self:SetAttribute("type", nil)
    self:SetAttribute("macrotext", nil)
]=])

-- Label the secure snapshot for comparison only; UnitIsUnit is not used for routing.
local function RecordProbe(self, detail, snapshot)
    if not tracing then return end
    local rows = {}
    for row in snapshot:gmatch("[^;]+") do
        local labels = {}
        for token in row:gmatch("[^,]+") do
            local label = token
            if token:match("^raid%d+$") then
                if UnitIsUnit(token, "player") then label = label .. "(self)" end
                label = label .. ":" .. (UnitName(token) or "?")
            end
            labels[#labels + 1] = label
        end
        rows[#rows + 1] = ("g%d=[%s]"):format(#rows + 1, table.concat(labels, ","))
    end
    Record(self, "probe", detail .. " " .. table.concat(rows, " "))
end

StartProbe = function()
    if input:GetAttribute("face-target") == "PadreHeaderProbe" then
        print("Padre: no-cast probe already active until /reload.")
        return
    end
    if InCombatLockdown() or input:GetAttribute("PADLSTICK") or input:GetAttribute("PADRSTICK") then
        print("Padre: leave combat and release both sticks before enabling the probe.")
        return
    end

    -- Deliberately no SecureActionButtonTemplate: even a snippet error has no action to run.
    local probe = CreateFrame("Button", "PadreHeaderProbe", UIParent, "SecureHandlerClickTemplate")
    probe:RegisterForClicks("AnyDown", "AnyUp")
    probe.Record, probe.RecordProbe = Record, RecordProbe
    SetChordAttributes(probe)
    SecureHandlerSetFrameRef(probe, "input", input)
    probe:SetAttribute("_onclick", [=[
        local inputOwner, event = self:GetFrameRef("input"), "probe"
    ]=] .. readPad .. recoverOverrides .. keyDown .. [=[
        if not self.CallMethod then return end
        self:CallMethod("Record", "probe-start", button)
    ]=] .. readChord .. [=[
        local seat = (directionIndex or 0) + 1
        local detail = format("%s stick=%s direction=%s layer=%s seat=%s", button, stick,
            direction or "none", layer, result and "-" or seat)
        if not result and (not PlayerInGroup or PlayerInGroup() ~= "raid") then result = "not-in-raid" end
        if result then
            self:CallMethod("Record", "probe", detail .. " unit=- result=" .. result)
            return
        end

        local unit, group, slot, selfUnit, snapshot = nil, nil, nil, nil, ""
    ]=] .. readRaid .. [=[
        detail = detail .. format(" group=%s slot=%s unit=%s result=%s self-header=%s self-header-status=%s",
            group or "-", slot or "-", unit or "-", result or (unit == "player" and "self" or "read"),
            selfUnit or "-", selfHeaderStatus)
        self:CallMethod("Record", "probe-read", detail .. " groups=" .. snapshot)
        self:CallMethod("RecordProbe", detail, snapshot)
    ]=])

    PrepareRaidHeaders()
    input:SetAttribute("face-target", probe:GetName())
    PadreProofTrace, tracing = {}, true
    print("Padre: no-cast raid header probe active. /reload saves the trace and restores normal mode.")
end

-- A separate owner lets secure cleanup leave the permanent stick edges alone.
for _, prefix in ipairs(prefixes) do
    for _, key in ipairs(sticks) do
        SetOverrideBindingClick(input, true, prefix .. key, input:GetName(), key)
    end
end
