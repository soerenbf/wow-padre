local _, ns = ...
if PadreGamepadUIDisabled then return end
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
    print("Padre: /padre opens settings; see Debug for controller shortcuts.")
    print("/padre trace on|off controls routing trace outside combat; /reload saves it.")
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
