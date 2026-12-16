local _, ns = ...
local ui, routing = ns.configUI, ns.routing
local commands, handlers = {}, {}
ns.commands = commands

function commands.registerCommand(name, handler)
    handlers[name] = handler
end

local function showSettings()
    if routing then ui.showSettings(routing.applySettings) end
end

local function showHelp()
    print("Padre: /padre opens spell settings; /padre help lists commands.")
    print("/padre trace on|off controls routing trace; /reload saves it.")
    print("/padre probe on enables the no-cast trace until /reload.")
    print("/padre padwatch on|off reports ordinary Lua L3, R3, and D-up reads in chat.")
end

commands.registerCommand("", showSettings)
commands.registerCommand("settings", showSettings)
commands.registerCommand("help", showHelp)

-- WoW matches SLASH_PADRE1 to the PADRE handler in SlashCmdList.
SLASH_PADRE1 = "/padre"
SlashCmdList.PADRE = function(message)
    local handler = handlers[message] or showHelp
    handler()
end
