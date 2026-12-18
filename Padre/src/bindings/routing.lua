local _, ns = ...
local bindings = ns.bindings
if not bindings then return end

local config, trace, raid = ns.config, ns.trace, ns.raid
local function closeRegistration()
    local routes = bindings.routes
    bindings.routes = nil
    local claims = { one = {}, both = {} }
    local directions = {}
    for _, key in ipairs(bindings.directions) do directions[key] = true end
    for _, route in ipairs(routes) do
        local mode, key, label = claims[route.stick], route.key, route.label
        assert(mode and (key == "face" or directions[key]), "Padre: invalid chord claim")
        assert(type(label) == "string" and label ~= "", "Padre: missing route label")
        local previous = mode[key]
        if previous then
            error("Padre: duplicate chord claim: " .. route.stick .. "/" .. key
                .. " (" .. previous.label .. ", " .. label .. ")")
        end
        mode[key] = route
    end
    for _, route in ipairs(routes) do
        if route.key == "face" then
            assert(type(route.secure) == "string" and route.secure ~= "" and not route.callback,
                "Padre: invalid secure route: " .. route.label)
        else
            assert(route.stick == "both" and type(route.callback) == "function" and not route.secure,
                "Padre: invalid direction route: " .. route.label)
        end
    end
    for stick, mode in pairs(claims) do
        assert(mode.face, "Padre: missing " .. stick .. " stick face route")
    end
    return claims
end

local events = CreateFrame("Frame")
local installRoutes
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    local claims = closeRegistration()
    if installRoutes then installRoutes(claims) end
end)

local faceIndexes = {}
for _, key in ipairs(bindings.faces) do
    local index = C_GamePad.ButtonBindingToIndex(key)
    if not index or index < 0 then
        print("Padre: proof disabled; missing gamepad button index for " .. key)
        return
    end
    faceIndexes[key] = index + 1
end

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

local function setChordAttributes(frame)
    for key, index in pairs(bindings.indexes) do frame:SetAttribute("index-" .. key, index) end
    for i, key in ipairs(bindings.directions) do frame:SetAttribute("direction-" .. i, key) end
end
setChordAttributes(cast)
setChordAttributes(input)
for i, key in ipairs(bindings.faces) do
    input:SetAttribute("face-" .. i, key)
    input:SetAttribute("index-" .. key, faceIndexes[key])
end
for i, prefix in ipairs(bindings.modifierPrefixes) do input:SetAttribute("prefix-" .. i, prefix) end

bindings.attachReleaseWatch(input, held, trace.record)

function routing.applySettings(settings)
    return config.applySettings(cast, settings)
end

function PadreGetRaidSeatSnapshot()
    return raid.getSeatSnapshot(input)
end

local samplePad = [=[
    local state = GetGamePadState and GetGamePadState()
    pad = state and state.buttons
]=]
local readPad = "local pad\n" .. samplePad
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

-- A down consumes readiness even if later chord checks or lockdown veto it.
-- shortcut: a missed up during stable overrides needs a delivered up or the next stick transition; recover sooner only with trusted up observation.
local freshPress = [=[
    local attr = "ready-" .. button
    local ready = inputOwner:GetAttribute(attr)
    local pressed = pad and pad[inputOwner:GetAttribute("index-" .. button)]
    inputOwner:SetAttribute(attr, not down)
    local fresh = down and ready and pressed == true
]=]

local onClick = [=[
    local edge = down and "down" or "up"
    local isStick = button == "PADLSTICK" or button == "PADRSTICK"
    if self.CallMethod then
        self:CallMethod("recordEdge", button, down, self:GetAttribute("PADLSTICK") and true or false,
            self:GetAttribute("PADRSTICK") and true or false)
    end
    local inputOwner = self
    if not isStick then
    ]=] .. readPad .. recoverOverrides .. freshPress .. [=[
        local left, right = self:GetAttribute("PADLSTICK"), self:GetAttribute("PADRSTICK")
        if left or right then
            local owner = self:GetFrameRef("held")
        ]=] .. armWatchdog .. [=[
        end
        if self.CallMethod then self:CallMethod("record", "direction", button .. " " .. edge) end
        if fresh and left and right and self:GetAttribute("direction-route-" .. button) and self.CallMethod
            and pad[self:GetAttribute("index-PADLSTICK")] == true
            and pad[self:GetAttribute("index-PADRSTICK")] == true then
            self:CallMethod("dispatchDirection", button)
        end
        return
    end

    local wasHeld = self:GetAttribute("PADLSTICK") or self:GetAttribute("PADRSTICK") or false
    local otherHeld = self:GetAttribute(button == "PADLSTICK" and "PADRSTICK" or "PADLSTICK")
    local changed = (self:GetAttribute(button) and true or false) ~= (down and true or false)
    local isHeld = down or otherHeld or false
    local pad
    if isHeld and (changed or not down) then
    ]=] .. samplePad .. [=[
        if not down then
        ]=] .. recoverOverrides .. [=[
        end
        if changed then
            -- Native bindings may own earlier edges. Seed only from known-up buttons.
            for i = 1, 4 do
                local direction, face = self:GetAttribute("direction-" .. i), self:GetAttribute("face-" .. i)
                self:SetAttribute("ready-" .. direction, pad and pad[self:GetAttribute("index-" .. direction)] == false)
                self:SetAttribute("ready-" .. face, pad and pad[self:GetAttribute("index-" .. face)] == false)
            end
        end
    end
    self:SetAttribute(button, down and true or false)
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
            -- A direction pressed before the stick may not send another edge to Padre.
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
]=]

-- Physical state, not the direction binding's edges, covers D-pad-first chords.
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

    local chordUnavailable = l3 == nil or r3 == nil or layer == "unknown"
    if chordUnavailable then
        result = "pad-state-unavailable"
    elseif stick == "both" then
        if not inputOwner:GetAttribute("PADLSTICK") or not inputOwner:GetAttribute("PADRSTICK") then
            result = "stick-state-mismatch"
        end
    elseif stick == "none" then
        result = "no-stick"
    elseif not inputOwner:GetAttribute(l3 and "PADLSTICK" or "PADRSTICK")
        or inputOwner:GetAttribute(l3 and "PADRSTICK" or "PADLSTICK") then
        result = "stick-state-mismatch"
    end
]=]

local function wrapCast(claims)
    -- Inline the registered snippets; no ordinary Lua selects secure actions.
    SecureHandlerWrapScript(cast, "OnClick", input, [=[
    self:SetAttribute("type", nil)
    self:SetAttribute("macrotext", nil)
    local inputOwner = control
    if self.CallMethod then
        self:CallMethod("recordEdge", button, down, inputOwner:GetAttribute("PADLSTICK") and true or false,
            inputOwner:GetAttribute("PADRSTICK") and true or false)
    end
]=] .. readPad .. recoverOverrides .. freshPress .. [=[
    if not down then return false end
    if not pad then
        if self.CallMethod then self:CallMethod("record", "face", button .. " result=pad-state-unavailable") end
        return false
    end
]=] .. readChord .. [=[
    local unit, clause, spell
    if stick == "both" then
    ]=] .. claims.both.face.secure .. [=[
    elseif not result then
    ]=] .. claims.one.face.secure .. [=[
    end
    result = result or (pressed == nil and "pad-state-unavailable" or "not-fresh-press")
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
end

-- The companion subscribes during its ADDON_LOADED, before PLAYER_LOGIN.
ns.attachRecipientPreview(input, "local inputOwner = self\n" .. readChord .. ns.castPreview)

local function refresh(_, event)
    if event ~= "GROUP_ROSTER_UPDATE" then
        input:startReleaseWatch()
        if type(PadreSettings) ~= "table" then PadreSettings = {} end
        routing.applySettings(PadreSettings)
    end
    raid.prepareRaidHeaders(input)
end

installRoutes = function(claims)
    wrapCast(claims)
    input:SetAttribute("_onclick", onClick)
    local hasDirectionRoute
    for _, key in ipairs(bindings.directions) do
        if claims.both[key] then
            input:SetAttribute("direction-route-" .. key, true)
            hasDirectionRoute = true
        end
    end
    if hasDirectionRoute then
        function input:dispatchDirection(direction)
            if InCombatLockdown() then return end
            local route = claims.both[direction]
            if route and route.callback then route.callback() end
        end
    end
    -- A separate owner lets secure cleanup leave the permanent stick edges alone.
    for _, prefix in ipairs(bindings.modifierPrefixes) do
        for _, key in ipairs(bindings.sticks) do
            SetOverrideBindingClick(input, true, prefix .. key, input:GetName(), key)
        end
    end
    events:SetScript("OnEvent", refresh)
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    refresh(events, "PLAYER_LOGIN")
end
