local _, ns = ...
local seats = {}
ns.seats = seats

function seats.inspect()
    local snapshot, reason
    if PadreGetRaidSeatSnapshot then snapshot, reason = PadreGetRaidSeatSnapshot() end
    if not snapshot then
        print("Padre Unit Frames: no raid seat snapshot (" .. (reason or "readback-unavailable") .. ").")
        return
    end
    for _, stick in ipairs({ "L3", "R3" }) do
        local seats = snapshot[stick]
        if seats then
            local labels = {}
            for i, direction in ipairs({ "center", "up", "right", "down", "left" }) do
                local token = seats[i]
                local name = token and UnitName(token)
                if issecretvalue and issecretvalue(name) then name = nil end
                labels[i] = direction .. "=" .. (token or "-") .. (name and ":" .. name or "")
            end
            print("Padre Unit Frames: " .. stick .. " " .. table.concat(labels, " "))
        else
            print("Padre Unit Frames: " .. stick .. " has no subgroup.")
        end
    end
end
