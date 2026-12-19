local _, ns = ...

-- Snapshot the native UI mode at load, independently of controller input or connection.
local gamepadUI = InputUtil and InputUtil.IsGamepadUIEnabled
local getCVar = C_CVar and C_CVar.GetCVar or GetCVar
local gamepadStyle = Enum and Enum.InputDeviceInterfaceType and Enum.InputDeviceInterfaceType.Gamepad
if gamepadUI then
    PadreGamepadUIDisabled = not gamepadUI()
elseif getCVar and gamepadStyle then
    local style = getCVar("InputDeviceInterfaceStyle")
    PadreGamepadUIDisabled = style ~= nil and tonumber(style) ~= gamepadStyle
else
    PadreGamepadUIDisabled = false
end
if PadreGamepadUIDisabled then return end

local sticks = { "PADLSTICK", "PADRSTICK" }
local triggers = { "PADLTRIGGER", "PADRTRIGGER" }
local directions = { "PADDUP", "PADDRIGHT", "PADDDOWN", "PADDLEFT" }
local faces = {
    "PAD1", -- A / Cross (bottom)
    "PAD2", -- B / Circle (right)
    "PAD3", -- X / Square (left)
    "PAD4", -- Y / Triangle (top)
}
-- If L2 acts as Shift, an L3 release can arrive as SHIFT-PADLSTICK.
local modifierPrefixes = { "", "SHIFT-", "CTRL-", "ALT-", "CTRL-SHIFT-", "ALT-SHIFT-", "CTRL-ALT-", "CTRL-ALT-SHIFT-" }
local indexes = {}
for _, keys in ipairs({ sticks, triggers, directions }) do
    for _, key in ipairs(keys) do
        local index = C_GamePad.ButtonBindingToIndex(key)
        if not index or index < 0 then
            print("Padre: proof disabled; missing gamepad button index for " .. key)
            return
        end
        indexes[key] = index + 1
    end
end

local bindings = { sticks = sticks, directions = directions, faces = faces, modifierPrefixes = modifierPrefixes, indexes = indexes }
ns.bindings = bindings
bindings.routes = {}

function bindings.register(route)
    local routes = assert(bindings.routes, "Padre: chord registration is closed")
    assert(type(route) == "table", "Padre: invalid chord claim")
    routes[#routes + 1] = route
end

function bindings.attachReleaseWatch(input, held, record)
    local releaseWatch = CreateFrame("Frame")
    local function sticksActive()
        return input:GetAttribute("PADLSTICK") or input:GetAttribute("PADRSTICK")
    end

    local function checkRelease(self, elapsed)
        if InCombatLockdown() or not sticksActive() then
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

        held:SetAttribute("release-watch-armed", nil)
        held:SetAttribute("state-padre-release", "idle")
        -- Restricted ClearBindings uses ClearOverrideBindings on the same owner.
        ClearOverrideBindings(held)
        input:SetAttribute("PADLSTICK", false)
        input:SetAttribute("PADRSTICK", false)
        self:SetScript("OnUpdate", nil)
        record(nil, "proactive-recovery", "overrides=off")
    end

    input.startReleaseWatch = function()
        if InCombatLockdown() or not sticksActive() then return end
        releaseWatch.elapsed = 0
        releaseWatch:SetScript("OnUpdate", checkRelease)
    end
end
