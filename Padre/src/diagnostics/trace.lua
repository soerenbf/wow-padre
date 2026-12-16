local _, ns = ...
local trace = {}
ns.trace = trace

local tracing = false
local traceLimit = 200

local function record(_, event, detail)
    if not tracing then return end
    local trace = PadreProofTrace
    if #trace >= traceLimit then table.remove(trace, 1) end
    trace[#trace + 1] = ("%.3f %s %s %s"):format(GetTime(), InCombatLockdown() and "combat" or "peace", event, detail)
end

trace.record = record
function trace.enableTrace() PadreProofTrace, tracing = {}, true end
function trace.disableTrace() tracing = false end
function trace.isEnabled() return tracing end
