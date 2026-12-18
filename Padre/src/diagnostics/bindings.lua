local addonName, ns = ...
local bindings = ns.bindings
if not bindings then return end

local config, trace = ns.config, ns.trace
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")
    if not config.isDebugEnabled() then return end

    bindings.register({ label = "toggle trace", stick = "both", key = "PADDUP", callback = function()
        trace.setEnabled(not trace.isEnabled())
    end })
    bindings.register({ label = "reload UI", stick = "both", key = "PADDDOWN", callback = function()
        local reload = config.getReload()
        if reload then reload() end
    end })
end)
