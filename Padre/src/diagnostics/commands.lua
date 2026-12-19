local _, ns = ...
local commands = ns.commands
if not commands then return end
local trace = ns.trace
local stopPreviewTrace

function trace.setEnabled(enabled)
    if InCombatLockdown() then
        print("Padre: leave combat before changing routing trace.")
        return
    end
    if stopPreviewTrace then stopPreviewTrace(); stopPreviewTrace = nil end
    if not enabled then
        trace.disableTrace()
        print("Padre: recording stopped. /reload saves the trace.")
        return
    end
    if not ns.routing then return end
    trace.enableTrace()
    if PadreSubscribeRecipientPreview then
        local current
        stopPreviewTrace, current = PadreSubscribeRecipientPreview(function(unit)
            trace.record(nil, "recipient", "unit=" .. (unit or "-"))
        end)
        if current then trace.record(nil, "recipient-start", "unit=" .. current) end
    else
        trace.record(nil, "recipient-unavailable", "observer=unavailable")
    end
    print("Padre: recording the last 200 routing events. /reload saves the trace and stops recording.")
end

commands.registerCommand("trace on", function() trace.setEnabled(true) end)
commands.registerCommand("trace off", function() trace.setEnabled(false) end)
