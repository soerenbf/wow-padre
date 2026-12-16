local _, ns = ...
local commands = ns.commands
local trace, padwatch, probe, routing = ns.trace, ns.padwatch, ns.probe, ns.routing
local stopPreviewTrace

commands.registerCommand("trace on", function()
    if not routing then return end
    trace.enableTrace()
    if PadreSubscribeRecipientPreview then
        if stopPreviewTrace then stopPreviewTrace() end
        local current
        stopPreviewTrace, current = PadreSubscribeRecipientPreview(function(unit)
            trace.record(nil, "recipient", "unit=" .. (unit or "-"))
        end)
        if current then trace.record(nil, "recipient-start", "unit=" .. current) end
    else
        trace.record(nil, "recipient-unavailable", "observer=unavailable")
    end
    print("Padre: recording the last 200 routing events. /reload saves the trace and stops recording.")
end)

commands.registerCommand("trace off", function()
    if stopPreviewTrace then stopPreviewTrace(); stopPreviewTrace = nil end
    trace.disableTrace()
    print("Padre: recording stopped. /reload saves the trace.")
end)

if padwatch then
    commands.registerCommand("padwatch on", function() padwatch.setEnabled(true) end)
    commands.registerCommand("padwatch off", function() padwatch.setEnabled(false) end)
end

if routing then
    commands.registerCommand("probe on", function() probe.start(routing.enableNoCastProbe) end)
end
