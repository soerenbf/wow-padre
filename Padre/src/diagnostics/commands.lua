local _, ns = ...
local commands = ns.commands
local trace, padwatch, probe, routing = ns.trace, ns.padwatch, ns.probe, ns.routing

commands.registerCommand("trace on", function()
    if not routing then return end
    trace.enableTrace()
    print("Padre: recording the last 200 routing events. /reload saves the trace and stops recording.")
end)

commands.registerCommand("trace off", function()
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
