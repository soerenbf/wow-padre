local _, ns = ...
local trace = ns.trace
local probe = {}
ns.probe = probe

-- Label the secure snapshot for comparison only; UnitIsUnit is not used for routing.
local function recordProbe(self, detail, snapshot)
    if not trace.isEnabled() then return end
    local rows = {}
    for row in snapshot:gmatch("[^;]+") do
        local labels = {}
        for token in row:gmatch("[^,]+") do
            local label = token
            if token:match("^raid%d+$") then
                if UnitIsUnit(token, "player") then label = label .. "(self)" end
                label = label .. ":" .. (UnitName(token) or "?")
            end
            labels[#labels + 1] = label
        end
        rows[#rows + 1] = ("g%d=[%s]"):format(#rows + 1, table.concat(labels, ","))
    end
    trace.record(self, "probe", detail .. " " .. table.concat(rows, " "))
end

function probe.start(enableNoCastProbe)
    if enableNoCastProbe(recordProbe) then
        trace.enableTrace()
        print("Padre: no-cast raid header probe active. /reload saves the trace and restores normal mode.")
    end
end
