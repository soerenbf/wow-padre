local tracing = false
local traceLimit = 200

local function Record(_, event, detail)
    if not tracing then return end
    local trace = PadreProofTrace
    if #trace >= traceLimit then table.remove(trace, 1) end
    trace[#trace + 1] = ("%.3f %s %s %s"):format(GetTime(), InCombatLockdown() and "combat" or "peace", event, detail)
end

SLASH_PADRE1 = "/padre"
SlashCmdList.PADRE = function(message)
    if message == "trace on" then
        PadreProofTrace = {}
        tracing = true
        print("Padre: recording the last 200 routing events. /reload saves the trace and stops recording.")
    elseif message == "trace off" then
        tracing = false
        print("Padre: recording stopped. /reload saves the trace.")
    else
        print("Padre proof: A only. L3 alone: self. Non-raid party: L3+Up: party1, R3+Up: party2. Other slots are empty.")
        print("A layers (base/L2/R2/both): Flash Heal/Renew/Heal/Power Word: Shield (Priest rank 1).")
        print("/padre trace on starts a fresh trace; /padre trace off stops it; /reload saves it.")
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
for key, index in pairs(indexes) do cast:SetAttribute("index-" .. key, index) end
for i, key in ipairs(directions) do
    input:SetAttribute("direction-" .. i, key)
    cast:SetAttribute("direction-" .. i, key)
end
for i, key in ipairs(faces) do input:SetAttribute("face-" .. i, key) end
for i, prefix in ipairs(prefixes) do input:SetAttribute("prefix-" .. i, prefix) end

-- shortcut: fixed Priest rank-1 IDs on A only, replaced by Group 3 settings.
cast:SetAttribute("proof-spell-base", 2061) -- Flash Heal
cast:SetAttribute("proof-spell-L2", 139) -- Renew
cast:SetAttribute("proof-spell-R2", 2054) -- Heal
cast:SetAttribute("proof-spell-both", 17) -- Power Word: Shield

input:SetAttribute("_onclick", [=[
    local edge = down and "down" or "up"
    if button ~= "PADLSTICK" and button ~= "PADRSTICK" then
        if self.CallMethod then self:CallMethod("Record", "direction", button .. " " .. edge) end
        return
    end

    local wasHeld = self:GetAttribute("PADLSTICK") or self:GetAttribute("PADRSTICK") or false
    self:SetAttribute(button, down and true or false)
    local isHeld = self:GetAttribute("PADLSTICK") or self:GetAttribute("PADRSTICK") or false
    if wasHeld ~= isHeld then
        local owner = self:GetFrameRef("held")
        if isHeld then
            for i = 1, 8 do
                local prefix = self:GetAttribute("prefix-" .. i)
                for j = 1, 4 do
                    local direction = self:GetAttribute("direction-" .. j)
                    local face = self:GetAttribute("face-" .. j)
                    owner:SetBindingClick(true, prefix .. direction, "PadreProofInput", direction)
                    owner:SetBindingClick(true, prefix .. face, "PadreProofCast", face)
                end
            end
        else
            owner:ClearBindings()
        end
    end
    if self.CallMethod then
        self:CallMethod("Record", "stick", button .. " " .. edge .. (isHeld and " overrides=on" or " overrides=off"))
    end
]=])

-- Physical state, not the direction binding's edges, covers D-pad-first chords.
SecureHandlerWrapScript(cast, "OnClick", input, [=[
    if not down then return false end
    local state = GetGamePadState and GetGamePadState()
    local pad = state and state.buttons
    if not pad then
        if self.CallMethod then self:CallMethod("Record", "face", button .. " result=pad-state-unavailable") end
        return false
    end

    local l3 = pad[self:GetAttribute("index-PADLSTICK")]
    local r3 = pad[self:GetAttribute("index-PADRSTICK")]
    local l2 = pad[self:GetAttribute("index-PADLTRIGGER")]
    local r2 = pad[self:GetAttribute("index-PADRTRIGGER")]
    local stick = l3 and (r3 and "both" or "L3") or (r3 and "R3" or "none")
    local layer = l2 and (r2 and "both" or "L2") or (r2 and "R2" or "base")
    if l2 == nil or r2 == nil then layer = "unknown" end
    local direction, result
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
            direction = key
        end
    end

    local unit, spell
    if l3 == nil or r3 == nil or layer == "unknown" then
        result = "pad-state-unavailable"
    elseif stick == "both" then
        result = "both-sticks"
    elseif stick == "none" then
        result = "no-stick"
    elseif not control:GetAttribute(l3 and "PADLSTICK" or "PADRSTICK")
        or control:GetAttribute(l3 and "PADRSTICK" or "PADLSTICK") then
        result = "stick-state-mismatch"
    elseif not result then
        -- shortcut: explicit proof tokens, never infer subgroup slots before Group 2.
        if l3 and not direction then
            unit = "player"
        elseif direction == "PADDUP" and PlayerInGroup and PlayerInGroup() == "party" then
            unit = l3 and "party1" or "party2"
        end
        if button == "PAD1" then spell = self:GetAttribute("proof-spell-" .. layer) end
        if not spell then
            result = "blank-binding"
        elseif not unit then
            result = "no-proof-recipient"
        elseif not UnitExists(unit) then
            result = "unit-missing"
        else
            self:SetAttribute("unit", unit)
            self:SetAttribute("spell", spell)
            self:SetAttribute("type", "spell")
            result = "route"
        end
    end
    if self.CallMethod then
        self:CallMethod("Record", "face", format("%s stick=%s direction=%s layer=%s unit=%s spell=%s result=%s",
            button, stick, direction or "none", layer, unit or "-", spell or "-", result))
    end
    if result ~= "route" then return false end
    return nil, true
]=], [=[
    self:SetAttribute("type", nil)
]=])

-- A separate owner lets secure cleanup leave the permanent stick edges alone.
for _, prefix in ipairs(prefixes) do
    for _, key in ipairs(sticks) do
        SetOverrideBindingClick(input, true, prefix .. key, input:GetName(), key)
    end
end
