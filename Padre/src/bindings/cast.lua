local _, ns = ...
local bindings = ns.bindings
if not bindings then return end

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

ns.castPreview = [=[
    if result or stick == "both" then return end
    local unit
]=] .. readPartySeat .. checkRecipient .. [=[
    if not result then return unit end
]=]

bindings.register({ label = "focus cast", stick = "both", key = "face", secure = [=[
        if not chordUnavailable then
            if not self:GetAttribute("focus-enabled") then
                result = "both-sticks"
            elseif not result and direction then
                result = "focus-direction-held"
            end
        end
        local binding = not result and fresh and (button .. "-" .. layer)
        spell = binding and self:GetAttribute("spell-" .. binding)
        if binding then
            local harm = self:GetAttribute("harm-spell-" .. binding)
            if spell then clause = "[@focus,help] " .. spell end
            if harm then clause = (clause and clause .. "; " or "") .. "[@focus,harm] " .. harm end
            unit, result = "focus", clause and "route" or "blank-binding"
        end
]=] })
bindings.register({ label = "recipient cast", stick = "one", key = "face", secure = [=[
        local binding = not result and fresh and (button .. "-" .. layer)
        spell = binding and self:GetAttribute("spell-" .. binding)
        if binding and not spell then
            result = "blank-binding"
        elseif binding then
            local groupMode = PlayerInGroup and (PlayerInGroup() or "solo")
            if groupMode == "raid" and l3 and not directionIndex then
                unit = "player"
            elseif groupMode == "raid" then
                local group, slot, selfUnit
            ]=] .. ns.raid.readRaid .. [=[
            elseif groupMode == "solo" or groupMode == "party" then
            ]=] .. readPartySeat .. [=[
            else
                result = "group-state-unavailable"
            end
        ]=] .. checkRecipient .. [=[
            if not result then clause, result = "[@" .. unit .. "] " .. spell, "route" end
        end
]=] })
