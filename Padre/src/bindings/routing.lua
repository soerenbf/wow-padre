local _, ns = ...
local bindings = ns.bindings
if not bindings then return end

local config, trace, raid = ns.config, ns.trace, ns.raid
local routing = {}
ns.routing = routing

local input = CreateFrame("Button", "PadreProofInput", UIParent, "SecureHandlerClickTemplate")
local held = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
local cast = CreateFrame("Button", "PadreProofCast", UIParent, "SecureActionButtonTemplate")
input:RegisterForClicks("AnyDown", "AnyUp")
cast:RegisterForClicks("AnyDown", "AnyUp")
cast:SetAttribute("useOnKeyDown", true)
input.record, cast.record = trace.record, trace.record
input.recordEdge, cast.recordEdge = trace.edge, trace.edge
SecureHandlerSetFrameRef(input, "held", held)
input:SetAttribute("face-target", cast:GetName())
local function setChordAttributes(frame)
    for key, index in pairs(bindings.indexes) do frame:SetAttribute("index-" .. key, index) end
    for i, key in ipairs(bindings.directions) do frame:SetAttribute("direction-" .. i, key) end
end
setChordAttributes(cast)
setChordAttributes(input)
for i, key in ipairs(bindings.faces) do input:SetAttribute("face-" .. i, key) end
for i, prefix in ipairs(bindings.modifierPrefixes) do input:SetAttribute("prefix-" .. i, prefix) end

bindings.attachReleaseWatch(input, held, trace.record)

function routing.applySettings(settings)
    return config.applySettings(cast, settings)
end

function PadreGetRaidSeatSnapshot()
    return raid.getSeatSnapshot(input)
end

local readPad = [=[
    local state = GetGamePadState and GetGamePadState()
    local pad = state and state.buttons
]=]
local bothSticksUp = [=[pad and pad[inputOwner:GetAttribute("index-PADLSTICK")] == false
        and pad[inputOwner:GetAttribute("index-PADRSTICK")] == false]=]
local armWatchdog = [=[
        if not owner:GetAttribute("release-watch-armed") then
            owner:SetAttribute("release-watch-armed", true)
            owner:SetAttribute("state-padre-release", "tick")
        end
]=]
local disarmWatchdog = [=[
        owner:SetAttribute("release-watch-armed", nil)
        owner:SetAttribute("state-padre-release", "idle")
]=]
local clearOverrides = [=[
        local owner = inputOwner:GetFrameRef("held")
]=] .. disarmWatchdog .. [=[
        inputOwner:SetAttribute("PADLSTICK", false)
        inputOwner:SetAttribute("PADRSTICK", false)
        owner:ClearBindings()
]=]
local recoverOverrides = [=[
    if (inputOwner:GetAttribute("PADLSTICK") or inputOwner:GetAttribute("PADRSTICK")) and
        ]=] .. bothSticksUp .. [=[ then
    ]=] .. clearOverrides .. [=[
        if inputOwner.CallMethod then inputOwner:CallMethod("record", "recovery", button .. " overrides=off") end
        return false
    end
]=]

-- shortcut: cleanup waits for the next secure state-driver callback if the release is lost.
SecureHandlerSetFrameRef(held, "input", input)
held:SetAttribute("_onstate-padre-release", [=[
    if newstate ~= "idle" or not self:GetAttribute("release-watch-armed") then return end
    -- Consume the arm before sampling so a nested idle notification cannot sample again.
    self:SetAttribute("release-watch-armed", nil)
    local inputOwner = self:GetFrameRef("input")
    if not (inputOwner:GetAttribute("PADLSTICK") or inputOwner:GetAttribute("PADRSTICK")) then return end
]=] .. readPad .. [=[
    if ]=] .. bothSticksUp .. [=[ then
    ]=] .. clearOverrides .. [=[
        if inputOwner.CallMethod then inputOwner:CallMethod("record", "watchdog-recovery", "overrides=off") end
        return
    end
    self:SetAttribute("state-padre-release", "tick")
    self:SetAttribute("release-watch-armed", true)
]=])
if RegisterStateDriver then RegisterStateDriver(held, "padre-release", "idle") end

input:SetAttribute("_onclick", [=[
    local edge = down and "down" or "up"
    local isStick = button == "PADLSTICK" or button == "PADRSTICK"
    if self.CallMethod then
        self:CallMethod("recordEdge", button, down, self:GetAttribute("PADLSTICK") and true or false,
            self:GetAttribute("PADRSTICK") and true or false)
    end
    -- Keep normal stick presses and final releases on the edge-driven path.
    if not isStick or (not down and self:GetAttribute(button == "PADLSTICK" and "PADRSTICK" or "PADLSTICK")) then
        local inputOwner = self
    ]=] .. readPad .. recoverOverrides .. [=[
    end
    if not isStick then
        if self:GetAttribute("PADLSTICK") or self:GetAttribute("PADRSTICK") then
            local owner = self:GetFrameRef("held")
        ]=] .. armWatchdog .. [=[
        end
        if self.CallMethod then self:CallMethod("record", "direction", button .. " " .. edge) end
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
            -- A direction pressed before the stick may not send another edge to Padre.
        ]=] .. readPad .. [=[
            if pad then
                for i = 1, 4 do
                    local direction = self:GetAttribute("direction-" .. i)
                    if pad[self:GetAttribute("index-" .. direction)] == true then
                    ]=] .. armWatchdog .. [=[
                        break
                    end
                end
            end
            if self.CallMethod then self:CallMethod("startReleaseWatch") end
        else
        ]=] .. disarmWatchdog .. [=[
            owner:ClearBindings()
        end
    elseif down and self:GetAttribute("PADLSTICK") and self:GetAttribute("PADRSTICK") then
        local owner = self:GetFrameRef("held")
    ]=] .. armWatchdog .. [=[
    end
    if self.CallMethod then
        self:CallMethod("record", "stick", button .. " " .. edge .. (isHeld and " overrides=on" or " overrides=off"))
    end
]=])

-- Physical state, not the direction binding's edges, covers D-pad-first chords.
local keyDown = "if not down then return false end\n"
local requirePad = [=[
    if not pad then
        if self.CallMethod then self:CallMethod("record", event, button .. " result=pad-state-unavailable") end
        return false
    end
]=]
local readChord = [=[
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

local readPartySeat = [=[
    if l3 and not directionIndex then
        unit = "player"
    elseif l3 and groupMode == "party" then
        unit = "party" .. directionIndex
    end
]=]
local checkRecipient = [=[
    if not result then
        if not unit then result = "no-recipient"
        elseif not UnitExists(unit) then result = "unit-missing" end
    end
]=]

SecureHandlerWrapScript(cast, "OnClick", input, [=[
    self:SetAttribute("type", nil)
    self:SetAttribute("macrotext", nil)
    local inputOwner, event = control, "face"
    if inputOwner:GetAttribute("face-target") ~= self:GetName() then return false end
    if self.CallMethod then
        self:CallMethod("recordEdge", button, down, inputOwner:GetAttribute("PADLSTICK") and true or false,
            inputOwner:GetAttribute("PADRSTICK") and true or false)
    end
]=] .. readPad .. recoverOverrides .. keyDown .. requirePad .. readChord .. [=[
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
                ]=] .. raid.readRaid .. [=[
                end
            elseif groupMode == "solo" or groupMode == "party" then
            ]=] .. readPartySeat .. [=[
            else
                result = "group-state-unavailable"
            end
        ]=] .. checkRecipient .. [=[
            if not result then clause, result = "[@" .. unit .. "] " .. spell, "route" end
        end
    end
    if self.CallMethod then
        self:CallMethod("record", "face", format("%s stick=%s direction=%s layer=%s unit=%s spell=%s result=%s",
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

ns.attachRecipientPreview(input, [=[
    local inputOwner, event = self, "preview"
]=] .. readChord .. [=[
    if result then return end
    local unit
]=] .. readPartySeat .. checkRecipient .. [=[
    if not result then return unit end
]=])

function routing.enableNoCastProbe(recordProbe)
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
    probe.record, probe.recordProbe, probe.recordEdge = trace.record, recordProbe, trace.edge
    setChordAttributes(probe)
    SecureHandlerSetFrameRef(probe, "input", input)
    probe:SetAttribute("_onclick", [=[
        local inputOwner, event = self:GetFrameRef("input"), "probe"
        if self.CallMethod then
            self:CallMethod("recordEdge", button, down, inputOwner:GetAttribute("PADLSTICK") and true or false,
                inputOwner:GetAttribute("PADRSTICK") and true or false)
        end
    ]=] .. readPad .. recoverOverrides .. keyDown .. [=[
        if not self.CallMethod then return end
        self:CallMethod("record", "probe-start", button)
    ]=] .. requirePad .. readChord .. [=[
        local seat = (directionIndex or 0) + 1
        local detail = format("%s stick=%s direction=%s layer=%s seat=%s", button, stick,
            direction or "none", layer, result and "-" or seat)
        if not result and (not PlayerInGroup or PlayerInGroup() ~= "raid") then result = "not-in-raid" end
        if result then
            self:CallMethod("record", "probe", detail .. " unit=- result=" .. result)
            return
        end

        local unit, group, slot, selfUnit, snapshot = nil, nil, nil, nil, ""
    ]=] .. raid.readRaid .. [=[
        detail = detail .. format(" group=%s slot=%s unit=%s result=%s self-header=%s self-header-status=%s",
            group or "-", slot or "-", unit or "-", result or (unit == "player" and "self" or "read"),
            selfUnit or "-", selfHeaderStatus)
        self:CallMethod("record", "probe-read", detail .. " groups=" .. snapshot)
        self:CallMethod("recordProbe", detail, snapshot)
    ]=])

    raid.prepareRaidHeaders(input)
    input:SetAttribute("face-target", probe:GetName())
    return true
end

-- A separate owner lets secure cleanup leave the permanent stick edges alone.
for _, prefix in ipairs(bindings.modifierPrefixes) do
    for _, key in ipairs(bindings.sticks) do
        SetOverrideBindingClick(input, true, prefix .. key, input:GetName(), key)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:SetScript("OnEvent", function(_, event)
    if event ~= "GROUP_ROSTER_UPDATE" then
        input:startReleaseWatch()
        if type(PadreSettings) ~= "table" then PadreSettings = {} end
        routing.applySettings(PadreSettings)
    end
    raid.prepareRaidHeaders(input)
end)
