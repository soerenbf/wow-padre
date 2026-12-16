local _, ns = ...
local auras, seats = ns.auras, ns.seats
local modeNames = { all = "All dispellable", mine = "Only what I can dispel", off = "Off" }

SLASH_PADREUNITFRAMES1 = "/padreuf"
SlashCmdList.PADREUNITFRAMES = function(message)
    local mode = message:match("^%s*(%a+)%s*$")
    mode = mode and mode:lower()
    if mode == "seats" then return seats.inspect() end
    if not modeNames[mode] then
        print("Padre Unit Frames: /padreuf all|mine|off|seats")
        return
    end
    auras.setMode(mode)
    print("Padre Unit Frames: " .. modeNames[mode])
end
