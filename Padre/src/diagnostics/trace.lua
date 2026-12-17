local _, ns = ...
local trace = {}
ns.trace = trace

local tracing = false
local traceLimit = 200

local function record(_, event, detail)
    if not tracing then return end
    local trace = PadreProofTrace
    if #trace >= traceLimit then table.remove(trace, 1) end
    local line = ("%.3f %s %s %s"):format(GetTime(), InCombatLockdown() and "combat" or "peace", event, detail)
    trace[#trace + 1] = line
    pcall(print, "Padre trace: " .. line)
end

function trace.edge(_, button, down, left, right)
    if not tracing then return end
    pcall(function()
        local function status(value)
            if (issecretvalue and issecretvalue(value)) or type(value) ~= "boolean" then return "unavailable" end
            return value and "down" or "up"
        end
        local ok, l3, r3, l2 = pcall(function()
            local state = C_GamePad.GetDeviceMappedState()
            local pad = state and state.buttons
            local indexes = ns.bindings.indexes
            if not pad then return "unavailable", "unavailable", "unavailable" end
            return status(pad[indexes.PADLSTICK]), status(pad[indexes.PADRSTICK]), status(pad[indexes.PADLTRIGGER])
        end)
        if not ok then l3, r3, l2 = "unavailable", "unavailable", "unavailable" end
        record(nil, "edge", format("%s %s physical L3=%s R3=%s L2=%s tracked L3=%s R3=%s",
            button, down and "down" or "up", l3, r3, l2, status(left), status(right)))
    end)
end

trace.record = record
function trace.enableTrace() PadreProofTrace, tracing = {}, true end
function trace.disableTrace() tracing = false end
function trace.isEnabled() return tracing end
