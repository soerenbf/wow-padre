local _, ns = ...
local auras, seats = ns.auras, ns.seats
if not auras then return end
local modeNames = auras.modeNames

SLASH_PADREUNITFRAMES1 = "/padreuf"
SlashCmdList.PADREUNITFRAMES = function(message)
    local mode = message:match("^%s*(%a+)%s*$")
    mode = mode and mode:lower()
    if mode == "seats" then return seats.inspect() end
    mode = auras.setMode(mode)
    if not mode then
        print("Padre Unit Frames: /padreuf harmful|mine|off|seats (all is an alias for harmful)")
        return
    end
    print("Padre Unit Frames: " .. modeNames[mode])
end
