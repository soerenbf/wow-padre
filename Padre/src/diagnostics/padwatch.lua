local _, ns = ...
local bindings = ns.bindings
if not bindings then return end

local padwatch = {}
ns.padwatch = padwatch

-- Temporary diagnostic: observe physical state without changing bindings.
local padWatch = CreateFrame("Frame")
local function padButtonStatus(buttons, key)
    local value = buttons and buttons[bindings.indexes[key]]
    if (issecretvalue and issecretvalue(value)) or type(value) ~= "boolean" then return "unavailable" end
    return value and "down" or "up"
end

local function readPadWatch()
    local id = C_GamePad.GetCombinedDeviceID()
    local state = id and C_GamePad.GetDeviceMappedState(id)
    local buttons = state and state.buttons
    return "L3=" .. padButtonStatus(buttons, "PADLSTICK")
        .. " R3=" .. padButtonStatus(buttons, "PADRSTICK")
        .. " D-up=" .. padButtonStatus(buttons, "PADDUP")
end

local function updatePadWatch(self, elapsed)
    self.elapsed = self.elapsed + elapsed
    if self.elapsed < 0.1 then return end
    self.elapsed = 0
    local ok, sample = pcall(readPadWatch)
    local line = (InCombatLockdown() and "combat " or "peace ") .. (ok and sample or "read error: " .. tostring(sample))
    if line ~= self.last then
        self.last = line
        print("Padre padwatch: " .. line)
    end
end

function padwatch.setEnabled(enabled)
    padWatch.elapsed, padWatch.last = 0, nil
    padWatch:SetScript("OnUpdate", enabled and updatePadWatch or nil)
    print("Padre padwatch: " .. (enabled and "on" or "off"))
end
