-- Run from the repo root: lua tests/controller-proof.lua
-- Execute the actual snippets with mocked secure frames; no client or taint simulation.
local compile = loadstring or load
local function snippet(args, body)
    assert(not body:match("function") and not body:match("[{}]"))
    return assert(compile("return function(" .. args .. ")\n" .. body .. "\nend"))()
end

local indexes, buttons = {}, {}
C_GamePad = { ButtonBindingToIndex = function(key)
    indexes[key] = #buttons + 1
    buttons[indexes[key]] = false
    return indexes[key] - 1
end }
function GetGamePadState() return { buttons = buttons } end
local group, missing = "party", nil
function PlayerInGroup() return group end
function UnitExists(unit) return unit ~= missing end
function GetTime() return 1 end
function InCombatLockdown() return false end
format = string.format
SlashCmdList = {}

local permanent, temporary, frames = {}, {}, {}
function CreateFrame(_, name)
    local frame = { attrs = {}, refs = {} }
    function frame:SetAttribute(key, value) self.attrs[key] = value end
    function frame:GetAttribute(key) return self.attrs[key] end
    function frame:GetFrameRef(key) return self.refs[key] end
    function frame:GetName() return name end
    function frame:RegisterForClicks(...) end
    function frame:SetBindingClick(_, key, target, click) temporary[key] = { target, click } end
    function frame:ClearBindings() temporary = {} end
    function frame:CallMethod(method, ...) self[method](self, ...) end
    if name then frames[name] = frame end
    return frame
end
function SecureHandlerSetFrameRef(frame, key, ref) frame.refs[key] = ref end
function SetOverrideBindingClick(_, _, key, target, click) permanent[key] = { target, click } end
function SecureHandlerWrapScript(frame, _, owner, before, after)
    control = owner
    frame.before = snippet("self, button, down", before)
    frame.after = snippet("self, message, button, down", after)
end

dofile("Padre/Padre.lua")
local input = snippet("self, button, down", frames.PadreProofInput.attrs._onclick)
local function edge(key, down, prefix)
    if indexes[key] then buttons[indexes[key]] = down end
    local binding = (prefix or "") .. key
    local route = temporary[binding] or permanent[binding]
    if not route then return nil end
    local frame, click = frames[route[1]], route[2]
    if frame.before then
        local verdict, message = frame.before(frame, click, down)
        if verdict == false then
            assert(not frame.attrs.type, "veto left a stale action")
            return false
        end
        assert(frame.attrs.type == "spell" and frame.attrs.useOnKeyDown)
        local unit, spell = frame.attrs.unit, frame.attrs.spell
        if message ~= nil then frame.after(frame, message, click, down) end
        assert(not frame.attrs.type, "successful route left an armed action")
        return unit, spell
    end
    input(frame, click, down)
end

assert(not next(temporary) and not PadreProofTrace)
assert(edge("PAD1", true) == nil)
local function cast(unit, spell, prefix)
    local routedUnit, routedSpell = edge("PAD1", true, prefix)
    assert(routedUnit == unit and routedSpell == spell)
    assert(edge("PAD1", false, prefix) == false, "face release must not cast")
end
local layers = { { false, false, "", 2061 }, { true, false, "SHIFT-", 139 },
    { false, true, "CTRL-", 2054 }, { true, true, "CTRL-SHIFT-", 17 } }
for _, chord in ipairs({ { "PADLSTICK", "party1", "player" }, { "PADRSTICK", "party2", false } }) do
    local stick, recipient, neutral = chord[1], chord[2], chord[3]
    for _, directionFirst in ipairs({ false, true }) do
        if directionFirst then edge("PADDUP", true) end
        edge(stick, true)
        if not directionFirst then edge("PADDUP", true) end
        for _, layer in ipairs(layers) do
            edge("PADLTRIGGER", layer[1]); edge("PADRTRIGGER", layer[2])
            cast(recipient, layer[4], layer[3])
        end
        edge("PADDUP", false, "CTRL-SHIFT-")
        cast(neutral, neutral and 17 or nil, "CTRL-SHIFT-")
        edge(stick, false, "CTRL-SHIFT-")
        assert(not next(temporary))
    end
end
assert(not PadreProofTrace, "disabled trace must capture nothing")

SlashCmdList.PADRE("trace on")
edge("PADLTRIGGER", false); edge("PADRTRIGGER", false)
edge("PADLSTICK", true)
edge("PADDUP", true)
edge("PADRSTICK", true)
cast(false)
assert(PadreProofTrace[#PadreProofTrace]:match("result=both%-sticks"))
edge("PADLSTICK", false)
cast("party2", 2061)
assert(edge("PAD2", true) == false)
assert(PadreProofTrace[#PadreProofTrace]:match("result=blank%-binding"))
missing = "party2"
cast(false)
assert(PadreProofTrace[#PadreProofTrace]:match("result=unit%-missing"))
missing, group = nil, "raid"
cast(false)
assert(PadreProofTrace[#PadreProofTrace]:match("result=no%-proof%-recipient"))
group = "party"
edge("PADDRIGHT", true)
cast(false)
assert(PadreProofTrace[#PadreProofTrace]:match("result=multiple%-directions"))
edge("PADDRIGHT", false)
buttons[indexes.PADDUP] = nil
cast(false)
assert(PadreProofTrace[#PadreProofTrace]:match("result=pad%-state%-unavailable"))
edge("PADDUP", true)
for _ = 1, 210 do cast("party2", 2061) end
assert(#PadreProofTrace == 200 and PadreProofTrace[1]:match("result=route"))
for _, bindings in ipairs({ temporary, permanent }) do
    for key in pairs(bindings) do assert(not key:match("SHOULDER") and not key:match("TRIGGER")) end
end
SlashCmdList.PADRE("trace off")
local last = PadreProofTrace[#PadreProofTrace]
edge("PADRSTICK", false)
assert(not next(temporary) and PadreProofTrace[#PadreProofTrace] == last)
assert(edge("PADDUP", false) == nil and edge("PAD1", true) == nil)

-- Trigger-first and modifier changes must reach both stick edges, even without telemetry.
frames.PadreProofInput.CallMethod, frames.PadreProofCast.CallMethod = nil, nil
edge("PADLTRIGGER", true); edge("PADRTRIGGER", true)
edge("PADLSTICK", true, "CTRL-SHIFT-")
edge("PADLTRIGGER", false); edge("PADRTRIGGER", false)
cast("player", 2061)
edge("PADLSTICK", false)
assert(not next(temporary))
print("controller-proof: passed (mocked bindings, routing, trace)")
