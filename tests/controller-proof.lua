-- Run from the repo root: lua tests/controller-proof.lua
-- Execute the actual snippets with mocked secure frames; no client or taint simulation.
local compile = loadstring or load
loadstring = compile
local function snippet(args, body)
    assert(not body:match("function") and not body:match("[{}]") and not body:match("UnitIsUnit"))
    return assert(compile("return function(" .. args .. ")\n" .. body .. "\nend"))()
end

-- A driver look only writes on change; a state write can synchronously notify its handler.
function RegisterStateDriver(frame, state, rule)
    assert(not frame.driverLook and frame.template == "SecureHandlerStateTemplate")
    local attribute = "state-" .. state
    local run = snippet("self, stateid, newstate", frame:GetAttribute("_onstate-" .. state))
    local write = frame.SetAttribute
    function frame:SetAttribute(key, value)
        write(self, key, value)
        if key == attribute then run(self, state, value) end
    end
    function frame:driverLook()
        if self:GetAttribute(attribute) ~= rule then self:SetAttribute(attribute, rule) end
    end
    frame:driverLook()
end

local indexes, buttons
C_GamePad = { ButtonBindingToIndex = function(key)
    indexes[key] = #buttons + 1
    buttons[indexes[key]] = false
    return indexes[key] - 1
end }
local mappedReads, previewReads, previewState = 0, 0, nil
function C_GamePad.GetCombinedDeviceID() return 7 end
function C_GamePad.GetDeviceMappedState(id)
    if id == nil then
        previewReads = previewReads + 1
        if previewState then return previewState() end
        return { buttons = buttons }
    end
    assert(id == 7)
    mappedReads = mappedReads + 1
    return { buttons = buttons }
end
function GetGamePadState() return { buttons = buttons } end
local group, missing, combat = "party", nil, false
local selfUnit = "raid3"
function PlayerInGroup() return group end
function UnitExists(unit) return unit ~= missing end
local secondSelf, roster = nil, { "Other One", "Other Two", "Decayed Cain" }
function UnitIsUnit(unit, other) return (unit == selfUnit or unit == secondSelf) and other == "player" end
function IsInRaid() return group == "raid" end
function IsInGroup() return group == "party" or group == "raid" end
function GetNumGroupMembers() assert(not combat); return 10 end
function GetRaidRosterInfo(i) assert(not combat); return roster[i], 0 end
UNKNOWNOBJECT = "Unknown"
function GetTime() return 1 end
function InCombatLockdown() return combat end
format = string.format
SlashCmdList = {}
PartyFrame = setmetatable({}, { __index = function() error("Padre without companion accessed stock party frames") end })

local permanent, temporary, frames, allFrames
local updating
local function notifyVisibility(frame, visible)
    local handler = frame.scripts[visible and "OnShow" or "OnHide"]
    if handler then handler(frame) end
    for _, child in ipairs(frame.children) do
        if child.shown then notifyVisibility(child, visible) end
    end
end
function CreateFrame(_, name, parent, template)
    assert(not combat or template ~= "SecureRaidGroupHeaderTemplate", "raid header created during lockdown")
    local frame = { attrs = {}, refs = {}, template = template, parent = parent, scripts = {}, children = {}, shown = true }
    allFrames[#allFrames + 1] = frame
    if parent then parent.children[#parent.children + 1] = frame end
    function frame:SetAttribute(key, value)
        assert(not combat or not updating or not template, "observer touched protected attributes in combat")
        self.attrs[key] = value
    end
    function frame:GetAttribute(key) return self.attrs[key] end
    function frame:GetFrameRef(key) return self.refs[key] end
    function frame:GetName() return name end
    function frame:GetParent() return parent end
    function frame:RegisterForClicks(...) end
    function frame:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    if name == "PadreSettingsWindow" then
        function frame:EnableGamePadButton(value) self.padEnabled = value end
        function frame:SetPropagateKeyboardInput(value) self.propagate = value end
    end
    function frame:SetScript(event, handler)
        assert(not event:match("^OnGamePad") or name == "PadreSettingsWindow", "only settings may capture input")
        if event == "OnUpdate" then assert(not template and not name, "watch must use an ordinary frame") end
        self.scripts[event] = handler
    end
    function frame:SetSize(...) self.size = { ... } end
    function frame:SetNormalTexture(texture) self.icon = texture end
    function frame:SetHighlightTexture(...) end
    function frame:CreateTexture()
        return { SetPoint = function() end, SetSize = function() end,
            SetTexture = function(texture, value) texture.value = value end }
    end
    function frame:SetFrameStrata(...) end
    function frame:SetBackdrop(...) end
    function frame:SetMovable(...) end
    function frame:EnableMouse(...) end
    function frame:RegisterForDrag(...) end
    function frame:SetAutoFocus(...) end
    function frame:ClearFocus() end
    function frame:SetText(text) self.text = text end
    function frame:SetChecked(value) self.checked = value end
    function frame:GetChecked() return self.checked end
    function frame:GetText() return self.text or "" end
    function frame:CreateFontString() return CreateFrame("FontString") end
    if template == "UICheckButtonTemplate" then
        frame.Text = frame:CreateFontString()
    elseif template == "UISliderTemplateWithLabels" then
        frame.Text, frame.Low, frame.High = frame:CreateFontString(), frame:CreateFontString(), frame:CreateFontString()
        function frame:SetMinMaxValues() end
        function frame:SetValueStep() end
        function frame:SetObeyStepOnDrag() end
        function frame:SetValue(value) self.value = value end
    end
    function frame:SetJustifyH() end
    function frame:SetAlpha(alpha) self.alpha = alpha end
    function frame:SetPoint(...) self.point = { ... } end
    function frame:SetAllPoints(...) end
    function frame:IsVisible() return self.shown and (not parent or parent:IsVisible()) end
    function frame:SetShown(value)
        local wasVisible = self:IsVisible()
        self.shown = value
        local visible = self:IsVisible()
        if visible ~= wasVisible then notifyVisibility(self, visible) end
    end
    function frame:Hide() self:SetShown(false) end
    function frame:Show() self:SetShown(true) end
    function frame:SetBindingClick(_, key, target, click) temporary[key] = { target, click } end
    function frame:ClearBindings()
        assert(self == frames.PadreProofInput.refs.held, "clear only the temporary binding owner")
        temporary = {}
    end
    function frame:CallMethod(method, ...) self[method](self, ...) end
    if name then frames[name] = frame end
    return frame
end
UISpecialFrames = {}
tinsert = table.insert

function ClearOverrideBindings(owner)
    assert(not combat, "ordinary binding cleanup during lockdown")
    owner:ClearBindings()
end
function SecureHandlerSetFrameRef(frame, key, ref) frame.refs[key] = ref end
function SecureHandlerExecute(frame, body)
    assert(not combat and frame == frames.PadreProofInput, "snapshot must read outside lockdown")
    snippet("self", body)(frame)
end
function SetOverrideBindingClick(_, _, key, target, click) permanent[key] = { target, click } end
function SecureHandlerWrapScript(frame, _, owner, before, after)
    control = owner
    frame.before = snippet("self, button, down", before)
    frame.after = snippet("self, message, button, down", after)
end

local spells = {
    [139] = { "Renew", "Rank 1" }, [6074] = { "Renew", "Rank 2" },
    [2061] = { "Flash Heal", "Rank 1" }, [9472] = { "Flash Heal", "Rank 2" },
    [2054] = { "Heal", "Rank 1" }, [17] = { "Power Word: Shield", "Rank 1" },
    [7000] = { "Unranked", "" }, [7001] = { "Uncached", "" },
    [7002] = { "Ambiguous", "Rank 1" }, [7003] = { "Ambiguous", "Rank 1" },
}
local function spellToken(spell)
    return spell[1] .. (spell[2] ~= "" and ("(" .. spell[2] .. ")") or "")
end
for i = 1, 4 do
    for j = 1, 4 do
        local id = 1000 + i * 10 + j
        spells[id] = { "Test Spell " .. id, "" }
    end
end
C_Spell = {}
function C_Spell.GetSpellIDForSpellIdentifier(text)
    assert(not combat, "spell resolution must not run in combat")
    local found
    for id, spell in pairs(spells) do
        if text:lower() == spell[1]:lower() or text:lower() == spellToken(spell):lower() then
            if not found or found < id then found = id end
        end
    end
    return found
end
function C_Spell.GetSpellName(id)
    assert(not combat)
    if type(id) == "string" then id = C_Spell.GetSpellIDForSpellIdentifier(id) end
    return spells[id] and spells[id][1]
end
function C_Spell.GetSpellSubtext(id)
    assert(not combat)
    return spells[id] and spells[id][2]
end
function C_Spell.IsSpellDataCached(id) return id ~= 7001 end

-- A disabled native UI must not start either addon's runtime, even with controller APIs present.
do
    InputUtil = { IsGamepadUIEnabled = function() return false end }
    frames, allFrames = {}, {}
    for _, addon in ipairs({ "Padre", "Padre_UnitFrames" }) do
        local namespace = {}
        for line in io.lines(addon .. "/" .. addon .. ".toc") do
            local file = line:match("^(%S+%.lua)$")
            if file then assert(loadfile(addon .. "/" .. file))(addon, namespace) end
        end
    end
    assert(#allFrames == 0 and not PadreUnitFramesAuras and not PadreGetRaidSeatSnapshot)
    assert(not SlashCmdList.PADRE and not SlashCmdList.PADREUNITFRAMES)
    InputUtil.IsGamepadUIEnabled = function() return true end
end

local function loadAddon(savedSettings, savedTrace, extraRoute)
    indexes, buttons = {}, {}
    permanent, temporary, frames, allFrames = {}, {}, {}, {}
    PadreSettings, PadreProofTrace, UISpecialFrames = nil, nil, {}
    PadreSubscribeRecipientPreview = nil
    local namespace = {}
    for line in io.lines("Padre/Padre.toc") do
        local file = line:match("^(%S+%.lua)$")
        if file then assert(loadfile("Padre/" .. file))("Padre", namespace) end
    end
    local input, cast = assert(frames.PadreProofInput), assert(frames.PadreProofCast)
    local function assertDirectionsOff()
        for key in pairs(input.attrs) do
            assert(not key:match("^direction%-route%-"), "unexpected direction route flag: " .. key)
        end
        assert(not input.dispatchDirection, "unexpected direction dispatcher")
    end
    local function fireAddonLoaded(name)
        for _, frame in ipairs(allFrames) do
            if frame.events and frame.events.ADDON_LOADED then
                frame.scripts.OnEvent(frame, "ADDON_LOADED", name)
            end
        end
    end
    local bindings = namespace.bindings
    local register, registered = bindings.register, 0
    bindings.register = function(route)
        registered = registered + 1
        register(route)
        if registered == 1 and extraRoute then register(extraRoute) end
    end
    PadreSettings, PadreProofTrace = savedSettings, savedTrace
    fireAddonLoaded("Unrelated")
    assert(registered == 0, "unrelated addon must not register shortcuts")
    fireAddonLoaded("Padre")
    local debugEnabled = savedSettings and savedSettings.debugEnabled == true
    assert(registered == (debugEnabled and 2 or 0), "only Padre ADDON_LOADED registers enabled shortcuts")
    for _, frame in ipairs(allFrames) do
        assert(not frame.events or not frame.events.ADDON_LOADED, "diagnostic listener must unsubscribe")
    end
    bindings.register = register
    assert(not next(permanent) and not next(temporary), "no overrides before route validation")
    assert(not cast.before and not input.attrs._onclick, "secure dispatch is installed at login")
    assert(type(PadreSubscribeRecipientPreview) == "function", "companion can subscribe before login")
    assertDirectionsOff()
    for _, frame in ipairs(allFrames) do
        if frame.events and frame.events.PLAYER_LOGIN then
            frame.scripts.OnEvent(frame, "PLAYER_LOGIN")
            if not debugEnabled then assertDirectionsOff() end
            local ok, err = pcall(register, { label = "late", stick = "both", key = "PADDLEFT", callback = function() end })
            assert(not ok and err:find("registration is closed", 1, true), tostring(err))
            return input, cast, frame, namespace.commands
        end
    end
    error("missing PLAYER_LOGIN handler")
end
for _, duplicate in ipairs({
    { label = "different callback", stick = "both", key = "PADDUP", callback = function() end },
    { label = "different kind", stick = "both", key = "face", callback = function() end },
}) do
    loadAddon(nil, nil, duplicate) -- Disabled diagnostic routes do not participate in claims.
    local ok, err = pcall(loadAddon, { debugEnabled = true }, nil, duplicate)
    assert(not ok and err:find("duplicate chord claim", 1, true) and err:find(duplicate.label, 1, true), tostring(err))
    assert(not next(permanent) and not next(temporary), "invalid routes must not install bindings")
    local input = frames.PadreProofInput
    assert(not input.attrs._onclick and not frames.PadreProofCast.before and not input.dispatchDirection,
        "invalid routes must not install partial dispatch")
end
local inputFrame, castFrame, events, commands = loadAddon()
local commandRan = false
commands.registerCommand("test command", function() commandRan = true end)
SlashCmdList.PADRE("test command")
assert(commandRan, "registered command should dispatch by exact name")
local originalPrint, helpLines = print, {}
print = function(line) helpLines[#helpLines + 1] = line end
SlashCmdList.PADRE("help")
print = originalPrint
assert(table.concat(helpLines, "\n"):find("see Debug", 1, true))
assert(not frames.PadreSettingsWindow, "help should not open settings")
assert(type(PadreSettings) == "table")
for _, face in ipairs({ "PAD1", "PAD2", "PAD3", "PAD4" }) do
    for _, layer in ipairs({ "base", "L2", "R2", "both" }) do
        assert(castFrame.attrs["spell-" .. face .. "-" .. layer] == nil)
        assert(castFrame.attrs["harm-spell-" .. face .. "-" .. layer] == nil)
    end
end
assert(castFrame.attrs["focus-enabled"] == false)
PadreSettings = { PAD1 = { base = 2061, L2 = 139, R2 = 2054, both = 17 } }
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
local input = snippet("self, button, down", inputFrame.attrs._onclick)
local function edge(key, down, prefix)
    if indexes[key] then buttons[indexes[key]] = down end
    local binding = (prefix or "") .. key
    local route = temporary[binding] or permanent[binding]
    if not route then return nil end
    local frame, click = frames[route[1]], route[2]
    if frame.before then
        local verdict, message = frame.before(frame, click, down)
        if verdict == false then
            assert(not frame.attrs.type and not frame.attrs.macrotext, "veto left a stale action")
            return false
        end
        local macro = frame.attrs.macrotext
        assert(frame.attrs.type == "macro" and frame.attrs.useOnKeyDown and type(macro) == "string")
        if message ~= nil then frame.after(frame, message, click, down) end
        assert(not frame.attrs.type and not frame.attrs.macrotext, "successful route left an armed action")
        return macro
    end
    assert(frame == frames.PadreProofInput)
    return input(frame, click, down)
end

local tip = {}
GameTooltip = tip
function tip:SetOwner(owner) self.owner = owner end
function tip:IsOwned(owner) return self.owner == owner end
function tip:SetText(text) self.text = text end
function tip:AddLine() end
function C_Spell.GetSpellTexture(value)
    local name = C_Spell.GetSpellName(value)
    return name and "icon:" .. name
end

local cursorKind, cursorID, cleared = "spell", 2061, false
function GetCursorInfo() return cursorKind, 4, "spell", cursorID end
function ClearCursor() cleared = true end
local function dropSpell(slot, id)
    cursorID, cleared = id, false
    slot.scripts.OnReceiveDrag(slot)
    assert(cleared)
end
function tip:Show() self.shown = true end
function tip:Hide() self.shown = false end

-- UI saves all 16 shared slots atomically; combat leaves both saved and protected values unchanged.
SlashCmdList.PADRE("")
local window = assert(frames.PadreSettingsWindow)
assert(not frames.PadreUnitFramesDebuffDropdown and not PadreUnitFramesSettings, "standalone Padre keeps the original editor")
local dropField = window.slots.PAD1.base
local harmField = window.harmSlots.PAD1.base
assert(window.highestRank:GetChecked() and not window.focusEnabled:GetChecked())
assert(dropField.spell == 2061 and dropField.spellIcon.value == "icon:Flash Heal")
assert(harmField.spell == nil and harmField.spellIcon.value == nil)
dropField.scripts.OnEnter(dropField)
assert(tip.shown and tip.text == "Flash Heal")
dropField.scripts.OnLeave(dropField)
do
    local debug = window.debugEnabled
    local tabs = {}
    for _, frame in ipairs(allFrames) do
        if frame.parent == window and frame.icon then
            frame.scripts.OnEnter(frame)
            tabs[tip.text] = frame
            frame.scripts.OnLeave(frame)
        end
    end
    assert(tabs.Debug and tabs.Bindings and not debug.parent.shown and not debug:GetChecked())
    local function press(key) edge(key, true); edge(key, false) end
    local reloads = 0
    C_UI = { Reload = function() reloads = reloads + 1 end }
    ReloadUI = function() reloads = reloads + 10 end
    edge("PADLSTICK", true); edge("PADRSTICK", true)
    assert(inputFrame.refs.held:GetAttribute("release-watch-armed"), "second stick arms even with Debug off")
    press("PADDUP"); press("PADDDOWN")
    assert(not PadreProofTrace and reloads == 0, "shortcuts default off")
    edge("PADLSTICK", false); edge("PADRSTICK", false)

    dropSpell(dropField, 139)
    tabs.Debug.scripts.OnClick()
    assert(debug.parent.shown and not dropField.parent.shown)
    combat = true
    debug:SetChecked(true); debug.scripts.OnClick(debug)
    assert(not debug:GetChecked() and PadreSettings.debugEnabled == nil and reloads == 0)
    combat = false
    local primaryReload = C_UI.Reload
    C_UI.Reload, ReloadUI = false, false
    local noReloadMessage
    print = function(line) noReloadMessage = line end
    debug:SetChecked(true); debug.scripts.OnClick(debug)
    print = originalPrint
    assert(not debug:GetChecked() and PadreSettings.debugEnabled == nil and reloads == 0)
    assert(noReloadMessage and noReloadMessage:find("UI reload is unavailable", 1, true))
    C_UI.Reload = function()
        assert(PadreSettings.debugEnabled == true and PadreSettings.PAD1.base == 2061)
        primaryReload()
    end
    ReloadUI = function() reloads = reloads + 10 end
    debug:SetChecked(true); debug.scripts.OnClick(debug)
    assert(reloads == 1 and not inputFrame.dispatchDirection and dropField.spell == "Renew")
    inputFrame, castFrame, events = loadAddon(PadreSettings, PadreProofTrace)
    input = snippet("self, button, down", inputFrame.attrs._onclick)
    assert(inputFrame.attrs["direction-route-PADDUP"] and inputFrame.attrs["direction-route-PADDDOWN"] and inputFrame.dispatchDirection)
    assert(not inputFrame.attrs["direction-route-PADDLEFT"] and not inputFrame.attrs["direction-route-PADDRIGHT"])
    assert(not PadreProofTrace, "saved debug mode does not start tracing")
    SlashCmdList.PADRE("settings")
    window = assert(frames.PadreSettingsWindow)
    debug = window.debugEnabled
    dropField = window.slots.PAD1.base
    assert(debug:GetChecked() and dropField.spell == 2061)
    reloads, C_UI.Reload = 0, primaryReload

    edge("PADDUP", true)
    edge("PADRSTICK", true)
    edge("PADDDOWN", true)
    edge("PADLSTICK", true)
    edge("PADDUP", true); edge("PADDDOWN", true) -- Held before the second stick.
    edge("PADDUP", false); edge("PADDDOWN", false)
    press("PADDLEFT"); press("PADDRIGHT")
    assert(not PadreProofTrace and reloads == 0)
    buttons[indexes.PADRSTICK] = false -- Lost release: tracked both, physical one.
    press("PADDUP"); press("PADDDOWN")
    assert(not PadreProofTrace and reloads == 0)
    edge("PADRSTICK", false); edge("PADRSTICK", true)
    edge("PADDUP", true)
    local capture = assert(PadreProofTrace)
    edge("PADDUP", true); edge("PADDUP", false)
    assert(PadreProofTrace == capture and #capture > 0, "repeat and release do not stop trace")
    combat = true
    SlashCmdList.PADRE("trace on"); SlashCmdList.PADRE("trace off")
    press("PADDUP"); edge("PADDDOWN", true)
    assert(PadreProofTrace == capture and capture[#capture]:find("combat direction", 1, true) and reloads == 0)
    combat = false
    edge("PADDDOWN", true); edge("PADDDOWN", false)
    assert(reloads == 0, "blocked combat shortcut does not queue or fire on repeat")
    edge("PADDDOWN", true); edge("PADDDOWN", true); edge("PADDDOWN", false)
    assert(reloads == 1, "prefer C_UI.Reload and fire once per press")
    C_UI.Reload = true -- Exists but is not callable.
    press("PADDDOWN")
    assert(reloads == 11, "fall back to callable ReloadUI")
    C_UI, ReloadUI = nil, nil
    press("PADDDOWN")
    press("PADDUP")
    local stopped = #capture
    combat = true
    SlashCmdList.PADRE("trace on")
    press("PADDUP")
    combat = false
    press("PADDRIGHT")
    assert(PadreProofTrace == capture and #capture == stopped, "stopping preserves capture")
    press("PADDUP")
    assert(PadreProofTrace ~= capture, "starting replaces capture")
    SlashCmdList.PADRE("trace off")
    edge("PADLSTICK", false); edge("PADRSTICK", false)
    ReloadUI = function()
        assert(PadreSettings.debugEnabled == false and PadreSettings.PAD1.base == 2061)
        reloads = reloads + 10
    end
    debug:SetChecked(false); debug.scripts.OnClick(debug)
    assert(reloads == 21 and inputFrame.attrs["direction-route-PADDUP"], "disable waits for reload")
    inputFrame, castFrame, events = loadAddon(PadreSettings, PadreProofTrace)
    input = snippet("self, button, down", inputFrame.attrs._onclick)
    SlashCmdList.PADRE("settings")
    window = assert(frames.PadreSettingsWindow)
    dropField, harmField = window.slots.PAD1.base, window.harmSlots.PAD1.base
    assert(PadreSettings.debugEnabled == false and not window.debugEnabled:GetChecked())
    local savedTrace = PadreProofTrace
    edge("PADLSTICK", true); edge("PADRSTICK", true)
    assert(temporary.PADDUP and temporary.PADDDOWN, "Debug off does not give up D-pad ownership")
    press("PADDUP"); press("PADDDOWN")
    edge("PADLSTICK", false); edge("PADRSTICK", false)
    assert(PadreProofTrace == savedTrace and reloads == 21)
    PadreProofTrace, ReloadUI = nil, nil
end
cursorKind, cleared = "item", false
local previous = dropField.spell
dropField.scripts.OnReceiveDrag(dropField)
assert(dropField.spell == previous and not cleared)
cursorKind = "spell"
dropSpell(dropField, 2061)
assert(dropField.spell == "Flash Heal" and dropField.spellIcon.value == "icon:Flash Heal", "preview unsaved spell name")
window.highestRank:SetChecked(false)
dropSpell(dropField, 2061)
assert(dropField.spell == 2061, "unchecked drop stores the exact rank ID")
dropSpell(harmField, 2061)
assert(harmField.spell == 2061, "harm accepts exact-rank drops while disabled")
local save
for _, frame in ipairs(allFrames) do if frame.parent == dropField.parent and frame.text == "Save" then save = frame end end
assert(save)
local names = { "PAD1", "PAD2", "PAD3", "PAD4" }
local layerNames = { "base", "L2", "R2", "both" }
for i, face in ipairs(names) do
    for j, layer in ipairs(layerNames) do dropSpell(window.slots[face][layer], 1000 + i * 10 + j) end
end
window.focusEnabled:SetChecked(true)
combat = true
save.scripts.OnClick()
assert(PadreSettings.PAD1.base == 2061 and castFrame.attrs["spell-PAD1-base"] == "Flash Heal(Rank 1)")
assert(PadreSettings.harm == nil and PadreSettings.focusEnabled == nil)
assert(castFrame.attrs["harm-spell-PAD1-base"] == nil and castFrame.attrs["focus-enabled"] == false)
combat = false
window.focusEnabled:SetChecked(false)
save.scripts.OnClick()
assert(PadreSettings.harm.PAD1.base == 2061 and PadreSettings.focusEnabled == false and PadreSettings.debugEnabled == false)
assert(castFrame.attrs["harm-spell-PAD1-base"] == "Flash Heal(Rank 1)" and castFrame.attrs["focus-enabled"] == false)
for i, face in ipairs(names) do
    for j, layer in ipairs(layerNames) do
        local value = 1000 + i * 10 + j
        assert(PadreSettings[face][layer] == value)
        assert(castFrame.attrs["spell-" .. face .. "-" .. layer] == spellToken(spells[value]))
    end
end
-- Clearing a slot persists a blank and clears its protected attribute.
PadreSettings.harm.PAD2 = { L2 = "Renew; /cast Heal" }
SlashCmdList.PADRE("settings")
assert(window.slots.PAD4.both.spell == 1044)
assert(window.harmSlots.PAD1.base.spell == 2061 and not window.focusEnabled:GetChecked())
assert(PadreSettings.highestRankOnDrop == false and not window.highestRank:GetChecked())
assert(window.harmSlots.PAD2.L2.spellIcon.value == "Interface\\Icons\\INV_Misc_QuestionMark")
window.focusEnabled:SetChecked(true)
local clearSlot = window.slots.PAD4.both
clearSlot.scripts.OnClick(clearSlot, "RightButton")
assert(clearSlot.spellIcon.value == nil and PadreSettings.PAD4.both == 1044)
save.scripts.OnClick()
assert(PadreSettings.PAD4.both == nil and castFrame.attrs["spell-PAD4-both"] == nil)
assert(PadreSettings.focusEnabled and castFrame.attrs["focus-enabled"] == true)
assert(PadreSettings.harm.PAD2.L2 == "Renew; /cast Heal" and castFrame.attrs["harm-spell-PAD2-L2"] == nil)
SlashCmdList.PADRE("settings")
assert(window.focusEnabled:GetChecked() and window.harmSlots.PAD2.L2.spell == "Renew; /cast Heal")
harmField.scripts.OnClick(harmField, "RightButton")
save.scripts.OnClick()
assert(PadreSettings.harm.PAD1.base == nil and castFrame.attrs["harm-spell-PAD1-base"] == nil)
-- Reapplying saved settings after combat replaces stale protected values, including cleared slots.
castFrame.attrs["spell-PAD4-both"] = 1044
castFrame.attrs["harm-spell-PAD1-base"] = "stale"
castFrame.attrs["focus-enabled"] = false
combat = true
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(castFrame.attrs["spell-PAD4-both"] == 1044)
assert(castFrame.attrs["harm-spell-PAD1-base"] == "stale" and castFrame.attrs["focus-enabled"] == false)
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(castFrame.attrs["spell-PAD4-both"] == nil)
assert(castFrame.attrs["harm-spell-PAD1-base"] == nil and castFrame.attrs["focus-enabled"] == true)
PadreSettings = { PAD1 = { base = 2061, L2 = 139, R2 = 2054, both = 17 } }
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(not castFrame.attrs["spell-PAD2-base"])

assert(not next(temporary) and not PadreProofTrace)
assert(not inputFrame.refs.group1)
assert(edge("PAD1", true) == nil)
assert(edge("PAD1", false) == nil)
local function castMacro(face, prefix, clause)
    local expected = clause and "/cast " .. clause .. "\n/stopspelltarget"
    local macro = edge(face, true, prefix)
    assert(macro == expected, "unexpected action for " .. (prefix or "") .. face .. ": " .. tostring(macro))
    assert(edge(face, false, prefix) == false, "face release must not cast")
end
local function cast(unit, spell, prefix)
    local token = type(spell) == "number" and spellToken(spells[spell]) or spell
    castMacro("PAD1", prefix, unit and "[@" .. unit .. "] " .. token)
end
local layers = { { false, false, "", 2061 }, { true, false, "SHIFT-", 139 },
    { false, true, "CTRL-", 2054 }, { true, true, "CTRL-SHIFT-", 17 } }
local directions = { false, "PADDUP", "PADDRIGHT", "PADDDOWN", "PADDLEFT" }
local function castLayers(unit)
    for _, layer in ipairs(layers) do
        edge("PADLTRIGGER", layer[1]); edge("PADRTRIGGER", layer[2])
        cast(unit, layer[4], layer[3])
    end
    edge("PADLTRIGGER", false); edge("PADRTRIGGER", false)
end
for _, directionFirst in ipairs({ false, true }) do
    if directionFirst then edge("PADDUP", true) end
    edge("PADLSTICK", true)
    if not directionFirst then edge("PADDUP", true) end
    castLayers("party1")
    edge("PADDUP", false)
    cast("player", 2061)
    edge("PADLSTICK", false)
    assert(not next(temporary))
end
for _, stick in ipairs({ "PADLSTICK", "PADRSTICK" }) do
    edge(stick, true)
    for seat, direction in ipairs(directions) do
        if direction then edge(direction, true) end
        if stick == "PADRSTICK" then cast(false)
        else cast(direction and "party" .. (seat - 1) or "player", 2061)
        end
        if direction then edge(direction, false) end
    end
    edge(stick, false)
end
-- Names stay unranked even when lookup resolves a particular ID. IDs keep their rank.
edge("PADLSTICK", true)
for _, binding in ipairs({
    { "flash heal", "Flash Heal" }, { "renew", "Renew" }, { 139, "Renew(Rank 1)" },
    { "6074", "Renew(Rank 2)" }, { "renew(rank 1)", "Renew(Rank 1)" }, { 7000, "Unranked" },
}) do
    PadreSettings.PAD1.base = binding[1]
    events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
    edge("PADDUP", true)
    cast("party1", binding[2])
    missing = "party1"
    cast(false) -- No fallback to self.
    missing = nil
    edge("PADDUP", false)
    cast("player", binding[2])
end
for _, binding in ipairs({ "Unknown", "Renew(Rank 99)", "Renew; Flash Heal", "[@target] Renew",
    "Renew\n/cast Flash Heal", "Renew\r/run Print()", 0, 139.5, 7001, 7002, {} }) do
    PadreSettings.PAD1.base = binding
    events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
    cast(false)
end
PadreSettings.PAD1.base = "Renew\n/cast Flash Heal"
SlashCmdList.PADRE("settings")
save.scripts.OnClick()
castFrame.attrs.type, castFrame.attrs.macrotext = "macro", "/cast [@player] Renew"
cast(false) -- Invalid saved spell cannot arm or reuse a macro, even after stale state.
PadreSettings = { PAD1 = { base = 2061, L2 = 139, R2 = 2054, both = 17 } }
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
edge("PADLSTICK", false)
assert(not next(temporary) and edge("PAD1", true) == nil)
assert(edge("PAD1", false) == nil)
assert(not PadreProofTrace, "disabled trace must capture nothing")

SlashCmdList.PADRE("trace on")
local tracePrint, traceLines = print, {}
print = function(line) traceLines[#traceLines + 1] = line end
edge("PADLTRIGGER", false); edge("PADRTRIGGER", false)
edge("PADLSTICK", true)
assert(traceLines[1] == "Padre trace: " .. PadreProofTrace[1], "live echo matches saved trace")
print = tracePrint
local mappedStateForTrace = C_GamePad.GetDeviceMappedState
C_GamePad.GetDeviceMappedState = function() error("unreadable diagnostic state") end
edge("PADDUP", true)
assert(PadreProofTrace[#PadreProofTrace - 1]:find("physical L3=unavailable R3=unavailable L2=unavailable", 1, true))
C_GamePad.GetDeviceMappedState = mappedStateForTrace
for _, state in ipairs({
    setmetatable({}, { __index = function() error("unreadable buttons") end }),
    { buttons = setmetatable({}, { __index = function() error("unreadable button") end }) },
}) do
    previewState = function() return state end
    local before = #PadreProofTrace
    edge("PADDUP", true)
    assert(#PadreProofTrace == before + 2)
    assert(PadreProofTrace[before + 1]:find(
        "edge PADDUP down physical L3=unavailable R3=unavailable L2=unavailable tracked L3=down R3=up", 1, true))
    assert(PadreProofTrace[before + 2]:find("direction PADDUP down", 1, true))
end
previewState = nil
local beforeEchoFailure = #PadreProofTrace
print = function() error("unavailable chat sink") end
cast("party1", 2061)
print = tracePrint
assert(PadreProofTrace[beforeEchoFailure + 1]:find("edge PAD1 down", 1, true))
assert(PadreProofTrace[beforeEchoFailure + 2]:find("result=route", 1, true))
edge("PADRSTICK", true)
cast(false)
assert(PadreProofTrace[#PadreProofTrace - 1]:match("result=both%-sticks"))
PadreSettings.focusEnabled = true
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
cast(false)
assert(PadreProofTrace[#PadreProofTrace - 1]:find("result=focus-direction-held", 1, true))
PadreSettings.focusEnabled = nil
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(mappedReads == 0)
edge("PADRSTICK", false)
assert(mappedReads == 0 and PadreProofTrace[#PadreProofTrace]:find(
    "stick PADRSTICK up overrides=on", 1, true))
cast("party1", 2061)
assert(edge("PAD2", true) == false)
assert(PadreProofTrace[#PadreProofTrace]:match("result=blank%-binding"))
edge("PAD2", false)
missing = "party1"
cast(false)
assert(PadreProofTrace[#PadreProofTrace - 1]:match("result=unit%-missing"))
missing = nil
edge("PADDUP", true)
edge("PADDRIGHT", true)
cast(false)
assert(PadreProofTrace[#PadreProofTrace - 1]:match("result=multiple%-directions"))
edge("PADDRIGHT", false)
buttons[indexes.PADDUP] = nil
cast(false)
assert(PadreProofTrace[#PadreProofTrace - 1]:match("result=pad%-state%-unavailable"))
edge("PADDUP", true)
for _ = 1, 210 do cast("party1", 2061) end
assert(#PadreProofTrace == 200 and PadreProofTrace[#PadreProofTrace - 1]:match("result=route"))
for _, bindings in ipairs({ temporary, permanent }) do
    for key in pairs(bindings) do assert(not key:match("SHOULDER") and not key:match("TRIGGER")) end
end
SlashCmdList.PADRE("trace off")
local last, reads = PadreProofTrace[#PadreProofTrace], mappedReads
local previewReadsBefore = previewReads
print = function() error("trace-off must not echo") end
edge("PADLSTICK", false)
print = tracePrint
assert(not next(temporary) and PadreProofTrace[#PadreProofTrace] == last and mappedReads == reads
    and previewReads == previewReadsBefore)
assert(edge("PADDUP", false) == nil and edge("PAD1", true) == nil)
assert(edge("PAD1", false) == nil)

local function update(elapsed)
    updating = true
    for _, frame in ipairs(allFrames) do
        if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, elapsed) end
    end
    updating = false
end

-- A passive preview samples settled state on a frame tick, even during lockdown.
-- No edge delivery or pad snapshot timing at the binding click is assumed.
group = nil
local publications = {}
local function sampled(expected, count)
    update(0.016)
    assert(#publications == count and publications[count] == (expected or false),
        "unexpected preview: " .. tostring(publications[count]))
end
local unsubscribe, current = PadreSubscribeRecipientPreview(function(unit)
    publications[#publications + 1] = unit or false
end)
assert(current == nil)
local readsBeforePreview = previewReads
update(0.016)
assert(previewReads == readsBeforePreview and #publications == 0)
SlashCmdList.PADRE("trace on")
combat = true
edge("PADLSTICK", true)
assert(#publications == 0, "preview must not depend on snapshot timing inside the secure edge")
sampled("player", 1)
assert(PadreProofTrace[#PadreProofTrace]:find("recipient unit=player", 1, true))
sampled("player", 1)
local otherCalls = 0
local stopOther, known = PadreSubscribeRecipientPreview(function() otherCalls = otherCalls + 1 end)
assert(known == "player")
sampled("player", 1)
assert(otherCalls == 0, "subscription does not replay the current value")
stopOther()
combat = false
SlashCmdList.PADRE("trace on")
combat = true
assert(PadreProofTrace[1]:find("recipient-start unit=player", 1, true))
cast("player", 2061)
assert(PadreProofTrace[#PadreProofTrace - 1]:find("unit=player spell=Flash Heal(Rank 1) result=route", 1, true))
assert(edge("PAD2", true) == false and PadreProofTrace[#PadreProofTrace]:find("result=blank-binding", 1, true))
edge("PAD2", false)
sampled("player", 1)
edge("PADDUP", true)
sampled(nil, 2) -- Empty seat solo; never falls back to self.
assert(PadreProofTrace[#PadreProofTrace]:find("recipient unit=-", 1, true))
cast(false)
edge("PADDUP", false)
sampled("player", 3)
edge("PADLSTICK", false)
sampled(nil, 4)

-- D-pad-first and roster changes while held; no face press needed to update.
edge("PADDUP", true)
edge("PADLSTICK", true)
sampled(nil, 4)
group = "party"
sampled("party1", 5)
assert(PadreProofTrace[#PadreProofTrace]:find("recipient unit=party1", 1, true))
cast("party1", 2061)
missing = "party1"
sampled(nil, 6)
cast(false)
missing = nil
sampled("party1", 7)
edge("PADDRIGHT", true)
sampled(nil, 8)
edge("PADDUP", false)
sampled("party2", 9)
edge("PADRSTICK", true)
sampled(nil, 10)
edge("PADLSTICK", false)
sampled(nil, 10) -- R3 only.
edge("PADLSTICK", true)
sampled(nil, 10) -- Both.
edge("PADRSTICK", false)
sampled("party2", 11)
edge("PADDRIGHT", false)
sampled("player", 12)
previewState = function() return nil end
sampled(nil, 13)
previewState = nil
sampled("player", 14)
local secretButton = {}
local oldIsSecret = issecretvalue
issecretvalue = function(value) return value == secretButton end
buttons[indexes.PADDLEFT] = secretButton
sampled(nil, 15)
buttons[indexes.PADDLEFT] = false
issecretvalue = oldIsSecret
sampled("player", 16)
group = "raid"
sampled(nil, 17) -- Even L3 center is unsupported by preview in raid.
group = "party"
sampled("player", 18)
buttons[indexes.PADLSTICK] = false -- Lost secure release; observation clears without cleanup.
sampled(nil, 19)
assert(inputFrame.attrs.PADLSTICK and next(temporary), "preview cannot change protected input state")
assert(edge("PADDUP", false) == false and not next(temporary), "secure recovery remains edge-driven")
sampled(nil, 19)
edge("PADLSTICK", true)
sampled("player", 20)
edge("PADLSTICK", false)
sampled(nil, 21)
unsubscribe()
combat = false
SlashCmdList.PADRE("trace off")
combat = true
readsBeforePreview = previewReads
edge("PADLSTICK", true)
update(0.016)
assert(previewReads == readsBeforePreview and #publications == 21 and otherCalls == 0)
local stopRestarted, initial = PadreSubscribeRecipientPreview(function(unit)
    publications[#publications + 1] = unit or false
end)
assert(initial == nil, "restart must not carry a stale observation")
edge("PADDDOWN", true)
sampled("party3", 22)
edge("PADDDOWN", false)
edge("PADDLEFT", true)
sampled("party4", 23)
stopRestarted()
edge("PADLSTICK", false)
edge("PADDLEFT", false)
combat = false

-- The peace-only watch reads only while active and disarms after recovery.
SlashCmdList.PADRE("trace on")
reads = mappedReads
update(1)
assert(mappedReads == reads)
edge("PADLSTICK", true)
update(0.01)
assert(mappedReads == reads, "do not sample every frame")
update(0.1)
assert(mappedReads == reads + 1 and next(temporary), "L3 still held")
buttons[indexes.PADLSTICK] = false -- Lost secure L3-up.
buttons[indexes.PADRSTICK] = true
update(0.1)
assert(next(temporary) and inputFrame.attrs.PADLSTICK, "R3 still physically held")
buttons[indexes.PADRSTICK] = nil
update(0.1)
assert(next(temporary) and inputFrame.attrs.PADLSTICK, "unknown R3")
buttons[indexes.PADRSTICK] = false
local mappedState = C_GamePad.GetDeviceMappedState
C_GamePad.GetDeviceMappedState = function() return nil end
update(0.1)
assert(next(temporary) and inputFrame.attrs.PADLSTICK, "unknown mapped state")
C_GamePad.GetDeviceMappedState = mappedState
update(0.1)
assert(not next(temporary) and inputFrame.attrs.PADLSTICK == false and inputFrame.attrs.PADRSTICK == false)
assert(PadreProofTrace[#PadreProofTrace]:find("proactive-recovery overrides=off", 1, true))
assert(edge("PAD1", true) == nil, "next face press is not intercepted")
edge("PAD1", false)
reads = mappedReads
update(1)
assert(mappedReads == reads)

-- A watch armed before lockdown must not sample or clear, and resumes on regen.
SlashCmdList.PADRE("trace off")
edge("PADLSTICK", true)
combat = true
buttons[indexes.PADLSTICK] = false
update(1)
assert(mappedReads == reads and next(temporary) and inputFrame.attrs.PADLSTICK)
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
update(0.1)
assert(mappedReads == reads + 1 and not next(temporary), "watch works without tracing")
edge("PADLSTICK", true)
cast("player", 2061)
edge("PADLSTICK", false)
reads = mappedReads
update(1)
assert(mappedReads == reads and not next(temporary), "normal release needs no watch read")

-- In combat, a missed secure release still recovers on intercepted input.
SlashCmdList.PADRE("trace on")
combat = true
for _, recovery in ipairs({ { "PADDUP", true }, { "PADDUP", false }, { "PAD1", true }, { "PAD1", false }, { "PADRSTICK", false } }) do
    edge("PADLSTICK", true)
    edge("PADDUP", true)
    cast("party1", 2061)
    edge("PADDUP", false)
    local key, down = recovery[1], recovery[2]
    if key == "PADRSTICK" then edge(key, true) end
    buttons[indexes.PADLSTICK] = false -- Lost L3-up: no dispatch to the input handler.
    reads = mappedReads
    update(1)
    assert(mappedReads == reads and next(temporary) and inputFrame.attrs.PADLSTICK)
    buttons[indexes.PADRSTICK] = nil
    assert(edge("PAD1", true) == false and next(temporary) and inputFrame.attrs.PADLSTICK)
    local readState = GetGamePadState
    GetGamePadState = nil
    buttons[indexes.PADRSTICK] = false
    assert(edge("PAD1", true) == false and next(temporary) and inputFrame.attrs.PADLSTICK)
    GetGamePadState = readState
    if key == "PADRSTICK" then buttons[indexes.PADRSTICK] = true end
    assert(edge(key, down) == false, "recovery consumes the intercepted edge without casting")
    local entry = PadreProofTrace[#PadreProofTrace - 1]
    assert(entry:find("edge " .. key .. (down and " down" or " up"), 1, true))
    assert(entry:find("physical L3=up R3=up L2=up tracked L3=down", 1, true))
    assert(not next(temporary) and not inputFrame.attrs.PADLSTICK and not inputFrame.attrs.PADRSTICK)
    assert(PadreProofTrace[#PadreProofTrace]:find(
        "recovery " .. key .. " overrides=off", 1, true))
    assert(edge("PADDUP", false) == nil and edge("PAD1", true) == nil)
    edge("PAD1", false)
    edge("PADLSTICK", true, "CTRL-SHIFT-")
    cast("player", 2061)
    edge("PADLSTICK", false, "CTRL-SHIFT-")
    assert(not next(temporary))
end
combat = false
SlashCmdList.PADRE("trace off")

-- Secure watchdog: manual driver looks, not simulated client timing.
do
    SlashCmdList.PADRE("trace on")
    combat = true
    local owner = inputFrame.refs.held
    local state = "state-padre-release"
    local readPad = GetGamePadState
    local samples, nested, unavailable = 0, false, false
    GetGamePadState = function()
        samples = samples + 1
        if nested then
            nested = false
            owner:SetAttribute(state, "idle") -- Forced notification during the sample.
        end
        if not unavailable then return readPad() end
    end
    owner:driverLook()
    assert(samples == 0, "idle watch does not read pad state")

    edge("PADLSTICK", true)
    edge("PAD1", true); edge("PAD1", false)
    local before = samples
    owner:driverLook()
    assert(samples == before and not owner:GetAttribute("release-watch-armed"), "face-only self chord does not arm")
    edge("PADDUP", true); edge("PADDUP", false)
    before = samples
    nested = true
    owner:driverLook()
    assert(samples == before + 1 and next(temporary), "sample once per driver look; L3 is still held")

    buttons[indexes.PADLSTICK] = false -- Lost L3-up after L3+Up.
    buttons[indexes.PADRSTICK] = nil
    owner:driverLook()
    assert(next(temporary) and inputFrame.attrs.PADLSTICK, "unknown R3 is not up")
    buttons[indexes.PADRSTICK] = false
    unavailable = true
    owner:driverLook()
    assert(next(temporary) and inputFrame.attrs.PADLSTICK, "missing snapshot is not a release")
    unavailable = false
    local echo
    print = function(line) echo = line end
    owner:driverLook()
    print = originalPrint
    local entry = PadreProofTrace[#PadreProofTrace]
    assert(entry:find("watchdog-recovery overrides=off", 1, true) and echo == "Padre trace: " .. entry)
    assert(not next(temporary) and not inputFrame.attrs.PADLSTICK and not inputFrame.attrs.PADRSTICK)
    before = samples
    owner:driverLook()
    assert(samples == before and owner:GetAttribute(state) == "idle", "watchdog disarmed")
    edge("PADLTRIGGER", true)
    assert(edge("PAD1", true, "SHIFT-") == nil and edge("PADDUP", true) == nil,
        "watchdog neither replays nor consumes the next input")
    edge("PADLTRIGGER", false); edge("PADDUP", false); edge("PAD1", false)

    edge("PADLSTICK", true); edge("PADRSTICK", true)
    owner:driverLook()
    assert(next(temporary) and inputFrame.attrs.PADLSTICK and inputFrame.attrs.PADRSTICK)
    edge("PADLSTICK", false)
    owner:driverLook()
    assert(next(temporary) and inputFrame.attrs.PADRSTICK, "R3 still held")
    buttons[indexes.PADRSTICK] = false -- Lost final R3-up.
    owner:driverLook()
    assert(not next(temporary) and not inputFrame.attrs.PADRSTICK, "watchdog rearms for a later chord")

    edge("PADLSTICK", true)
    before = samples
    edge("PADLSTICK", false)
    owner:driverLook()
    assert(samples == before and not next(temporary) and owner:GetAttribute(state) == "idle",
        "normal final release clears synchronously without any pad read")
    assert(PadreProofTrace[#PadreProofTrace]:find("stick PADLSTICK up overrides=off", 1, true))

    edge("PADDUP", true)
    edge("PADLSTICK", true)
    assert(owner:GetAttribute("release-watch-armed"), "D-pad already held at stick-down arms the watch")
    edge("PADDUP", false)
    buttons[indexes.PADLSTICK] = false
    assert(edge("PAD1", true) == false and not next(temporary) and owner:GetAttribute(state) == "idle",
        "an intercepted edge before the tick still recovers and disarms the watchdog")
    edge("PAD1", false)
    combat = false
    SlashCmdList.PADRE("trace off")
    edge("PADLSTICK", true)
    buttons[indexes.PADLSTICK] = false
    update(0.1)
    assert(not next(temporary) and owner:GetAttribute(state) == "idle", "peace-only watch also disarms the watchdog")
    GetGamePadState = readPad
end

-- Trigger-first and modifier changes must reach both stick edges, even without telemetry.
inputFrame.CallMethod, castFrame.CallMethod = nil, nil
group = nil
edge("PADLTRIGGER", true); edge("PADRTRIGGER", true)
edge("PADLSTICK", true, "CTRL-SHIFT-")
edge("PADLTRIGGER", false); edge("PADRTRIGGER", false)
cast("player", 2061)
edge("PADDUP", true)
cast(false)
edge("PADDUP", false)
local playerInGroup = PlayerInGroup
PlayerInGroup = nil
cast(false)
PlayerInGroup = playerInGroup
edge("PADLSTICK", false)
assert(not next(temporary))
group = "party"

-- Check macro text, not focus reactions or execution. Raid has no headers yet.
local focusHarm = { base = 6074, L2 = 9472, R2 = 7000, both = 2054 }
PadreSettings.focusEnabled = true
PadreSettings.PAD2 = { base = 139 }
PadreSettings.harm = { PAD1 = focusHarm, PAD3 = { base = 7000 } }
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
combat = true
for _, mode in ipairs({ "solo", "party", "raid" }) do
    group = mode ~= "solo" and mode or nil
    events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
    assert(not inputFrame.refs.group1 and not inputFrame.refs["raid-self"])
    for _, first in ipairs({ "PADLSTICK", "PADRSTICK" }) do
        local second = first == "PADLSTICK" and "PADRSTICK" or "PADLSTICK"
        for i, layer in ipairs(layers) do
            edge("PADLTRIGGER", layer[1]); edge("PADRTRIGGER", layer[2])
            edge(first, true, layer[3]); edge(second, true, layer[3])
            castMacro("PAD1", layer[3], "[@focus,help] " .. spellToken(spells[layer[4]]) ..
                "; [@focus,harm] " .. spellToken(spells[focusHarm[layerNames[i]]]))
            edge(second, false, layer[3]); edge(first, false, layer[3])
            assert(not next(temporary))
        end
    end
end
edge("PADLTRIGGER", false); edge("PADRTRIGGER", false)
combat, group = false, "party"

-- A face may already belong to a native binding when the first stick goes down.
-- Adding or removing sticks must not make a still-held press fresh again.
combat = true
for _, releaseFirst in ipairs({ "PADLSTICK", "PADRSTICK" }) do
    local releaseLast = releaseFirst == "PADLSTICK" and "PADRSTICK" or "PADLSTICK"
    assert(edge("PAD1", true) == nil)
    edge("PADLSTICK", true)
    assert(edge("PAD1", true) == false, "pre-held native face cannot cast on first stick")
    edge("PAD1", false)
    assert(edge("PAD1", true) == "/cast [@player] Flash Heal(Rank 1)\n/stopspelltarget")
    assert(edge("PAD1", true, "SHIFT-") == false, "repeat cannot cast after modifier handoff")
    edge("PADRSTICK", true)
    assert(edge("PAD1", true) == false, "adding second stick does not rearm held face")
    edge("PAD1", false)
    assert(edge("PAD1", true) == "/cast [@focus,help] Flash Heal(Rank 1); [@focus,harm] Renew(Rank 2)\n/stopspelltarget")
    assert(edge("PAD1", true) == false, "focus press cannot repeat")
    edge(releaseFirst, false)
    assert(next(temporary) and edge("PAD1", true) == false, "first stick release cannot rearm held face")
    edge(releaseLast, false)
    assert(not next(temporary) and edge("PAD1", false) == nil, "final release returns face to native binding")
    edge("PADLSTICK", true)
    cast("player", 2061) -- Padre did not receive the face release; install snapshot saw it up.
    edge("PADLSTICK", false)
end
combat = false

local function blockedFocus(face)
    castFrame.attrs.type, castFrame.attrs.macrotext = "macro", "/cast [@focus,help] Renew(Rank 1)"
    castMacro(face or "PAD1", nil, false)
end
for seat = 2, #directions do
    local direction = directions[seat]
    edge(direction, true) -- D-pad first: no overridden direction edge yet.
    edge("PADLSTICK", true); edge("PADRSTICK", true)
    blockedFocus()
    edge(direction, false)
    edge("PADRSTICK", false); edge("PADLSTICK", false)
end
edge("PADLSTICK", true); edge("PADRSTICK", true)
castMacro("PAD2", nil, "[@focus,help] Renew(Rank 1)")
castMacro("PAD3", nil, "[@focus,harm] Unranked")
blockedFocus("PAD4") -- Both slots blank.
for _, stick in ipairs({ "PADLSTICK", "PADRSTICK" }) do
    buttons[indexes[stick]] = false -- Lost release: tracked both, physical one.
    blockedFocus()
    buttons[indexes[stick]] = nil
    blockedFocus()
    buttons[indexes[stick]] = true
    inputFrame.attrs[stick] = false -- Lost press: physical both, tracked one.
    blockedFocus()
    inputFrame.attrs[stick] = true
end
buttons[indexes.PADDUP] = nil
blockedFocus()
buttons[indexes.PADDUP] = false
buttons[indexes.PADLTRIGGER] = nil
blockedFocus()
buttons[indexes.PADLTRIGGER] = false
edge("PADRSTICK", false); edge("PADLSTICK", false)

PadreSettings.focusEnabled = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
edge("PADRSTICK", true); edge("PADLSTICK", true)
blockedFocus() -- Directionless and both spells configured, but opt-in off.
edge("PADLSTICK", false); edge("PADRSTICK", false)
PadreSettings.focusEnabled = true
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")

-- Live raid routing uses secure headers and waits for an unambiguous self header.
local function header(id) return assert(inputFrame.refs[type(id) == "number" and "group" .. id or id]) end
local function mockSlots(id, ...)
    local slots = { ... }
    local h = header(id)
    for i = 1, 5 do
        local key = "child" .. i
        if slots[i] or i == 1 then h.refs[key] = h.refs[key] or CreateFrame("Frame") end
        if h.refs[key] then h.refs[key].attrs.unit = slots[i] end
    end
end
assert(not inputFrame.refs.group1 and not inputFrame.refs["raid-self"])
assert(events.events.GROUP_ROSTER_UPDATE)
group, roster[3] = "raid", nil
events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
for id = 1, 8 do
    local h = header(id)
    assert(h.template == "SecureRaidGroupHeaderTemplate" and h.shown and h.alpha == 0)
    assert(h.attrs.groupFilter == tostring(id) and h.attrs.sortMethod == "INDEX" and h.attrs.showRaid)
    assert(h.attrs.template == "SecureFrameTemplate" and h.attrs.templateType == "Frame")
    mockSlots(id)
end
mockSlots(1, "raid1", "raid4", "raid6", "raid8", "raid10")
mockSlots(2, "raid2", "raid3", "raid5", "raid7", "raid9")
edge("PADRSTICK", true)
cast(false) -- Subgroup buttons cannot route before the self header exists.
combat, roster[3] = true, "Decayed Cain"
events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
assert(not inputFrame.refs["raid-self"])
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
assert(header("raid-self").attrs.nameList == "Decayed Cain")
mockSlots("raid-self", selfUnit)
edge("PADRSTICK", false)
local columns = { { "PADLSTICK", "player", "raid2", "raid5", "raid7", "raid9" },
    { "PADRSTICK", "raid1", "raid4", "raid6", "raid8", "raid10" } }
for _, enabled in ipairs({ true, false }) do
    combat = false
    PadreSettings.focusEnabled = enabled
    events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
    assert(castFrame.attrs["focus-enabled"] == enabled)
    combat = true
    for _, column in ipairs(columns) do
        edge(column[1], true)
        for seat, direction in ipairs(directions) do
            if direction then edge(direction, true) end
            cast(column[seat + 1], 2061)
            if direction then edge(direction, false) end
        end
        edge("PADDUP", true)
        castLayers(column[3])
        edge("PADDUP", false)
        edge(column[1], false)
    end
end

-- Every face/layer resolves identically on either stick; blank never falls back.
combat = false
PadreSettings = {}
for i, face in ipairs(names) do
    PadreSettings[face] = {}
    for j, layer in ipairs(layerNames) do PadreSettings[face][layer] = 1000 + i * 10 + j end
end
PadreSettings.PAD4.both = nil
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
for _, column in ipairs(columns) do
    edge(column[1], true)
    for i, face in ipairs(names) do
        for j, layer in ipairs(layers) do
            edge("PADLTRIGGER", layer[1]); edge("PADRTRIGGER", layer[2])
            local clause = not (i == 4 and j == 4) and "[@" .. column[2] .. "] " .. spellToken(spells[1000 + i * 10 + j])
            castMacro(face, layer[3], clause)
        end
    end
    edge("PADLTRIGGER", false); edge("PADRTRIGGER", false)
    edge(column[1], false)
end
PadreSettings = { PAD1 = { base = 2061, L2 = 139, R2 = 2054, both = 17 } }
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")

-- WoW can refresh the children/move self while the buttons and bindings stay the same.
mockSlots(1, "raid1", "raid2", "raid3")
mockSlots(2, "raid4", "raid5")
edge("PADLSTICK", true)
edge("PADDUP", true)
cast("raid1", 2061)
edge("PADDUP", false)
edge("PADDRIGHT", true)
cast("raid2", 2061)
edge("PADDRIGHT", false)
edge("PADDDOWN", true)
cast(false) -- trailing own slot after excluding self
edge("PADDDOWN", false)
edge("PADLSTICK", false)
edge("PADRSTICK", true)
cast("raid4", 2061)
mockSlots(2, "raid41", "raid5")
cast(false) -- malformed raid token, even if the mock says it exists
edge("PADDUP", true)
cast("raid5", 2061) -- another slot remains usable
edge("PADDUP", false)
mockSlots(2, "raid4", "raid5")
missing = "raid4"
cast(false)
missing = nil
mockSlots(2)
cast(false) -- no other populated subgroup
mockSlots(8, "raid8")
cast("raid8", 2061)
edge("PADDUP", true)
cast(false) -- missing child ref in a short subgroup
edge("PADDUP", false)
mockSlots(2, "raid4")
cast(false) -- two possible other subgroups
mockSlots(8)
header(2).shown = false
cast(false)
header(2).shown = true
mockSlots("raid-self", "raid3", "raid4")
cast(false) -- ambiguous self header
mockSlots("raid-self", "raid3")
mockSlots(2, "raid3", "raid4")
cast(false) -- self cannot occur in two subgroup headers
mockSlots(2, "raid4")
cast("raid4", 2061)
edge("PADRSTICK", false)
assert(not next(temporary))

-- Header availability does not affect the explicitly selected self route.
mockSlots("raid-self")
edge("PADLSTICK", true)
cast("player", 2061)
edge("PADDUP", true)
cast(false)
edge("PADDUP", false)
edge("PADLSTICK", false)
assert(not next(temporary))

-- Login in raid and party-to-raid transitions need no slash command.
for _, scenario in ipairs({ "reload", "join", "combat join" }) do
    combat, group, roster[3] = false, scenario == "reload" and "raid" or "party", "Decayed Cain"
    inputFrame, castFrame, events = loadAddon({ PAD1 = { base = 2061 } })
    input = snippet("self, button, down", inputFrame.attrs._onclick)
    if scenario ~= "reload" then
        assert(not inputFrame.refs.group1)
        group, combat = "raid", scenario == "combat join"
        events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
    end
    if combat then
        assert(not inputFrame.refs.group1 and not inputFrame.refs["raid-self"])
        edge("PADLSTICK", true)
        cast("player", 2061)
        edge("PADDUP", true)
        cast(false)
        edge("PADDUP", false)
        edge("PADLSTICK", false)
        edge("PADRSTICK", true)
        cast(false)
        edge("PADRSTICK", false)
        combat = false
        events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
    end
    assert(header("raid-self").attrs.nameList == "Decayed Cain")
    assert(not PadreProofTrace)
    for id = 1, 8 do mockSlots(id) end
    mockSlots(2, selfUnit, "raid5")
    mockSlots(4, "raid4")
    mockSlots("raid-self", selfUnit)
    edge("PADLSTICK", true)
    edge("PADDUP", true)
    cast("raid5", 2061)
    edge("PADDUP", false)
    edge("PADLSTICK", false)
    edge("PADRSTICK", true)
    cast("raid4", 2061)
    edge("PADRSTICK", false)
end

local selfHeader = header("raid-self")
edge("PADLSTICK", true)
edge("PADDUP", true)
for _, bad in ipairs({ "", "  ", UNKNOWNOBJECT, "Decayed,Cain" }) do
    roster[3] = bad
    events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
    assert(not selfHeader.shown)
    cast(false) -- stale child cannot enable a subgroup cast
end
roster[3], roster[2] = "Decayed Cain", "Decayed Cain"
events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
cast(false)
roster[2], secondSelf = "Other Two", "raid2"
events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
cast(false)
secondSelf, group = nil, "party"
events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
assert(not selfHeader.shown)
cast("party1", 2061)
group, roster[3] = "raid", "Decayed Cain-TestRealm"
events.scripts.OnEvent(events, "GROUP_ROSTER_UPDATE")
assert(header("raid-self") == selfHeader and selfHeader.attrs.nameList == roster[3])
cast("raid5", 2061)
edge("PADDUP", false)
edge("PADLSTICK", false)

-- Seat readback preserves header order and holes, including beside self and before later occupants.
mockSlots(1, "raid6", nil, "raid10", "raid4")
mockSlots(2, "raid8", nil, selfUnit, "raid2")
mockSlots(4)
local snapshot = assert(PadreGetRaidSeatSnapshot())
local expectedSeats = { L3 = { "player", "raid8", false, "raid2", false },
    R3 = { "raid6", false, "raid10", "raid4", false } }
for _, stick in ipairs({ "L3", "R3" }) do
    assert(#snapshot[stick] == 5)
    combat = true
    edge(stick == "L3" and "PADLSTICK" or "PADRSTICK", true)
    for i, direction in ipairs(directions) do
        assert(snapshot[stick][i] == expectedSeats[stick][i])
        if direction then edge(direction, true) end
        cast(snapshot[stick][i], 2061)
        if direction then edge(direction, false) end
    end
    edge(stick == "L3" and "PADLSTICK" or "PADRSTICK", false)
    combat = false
end
snapshot.L3[2] = "raid40"
assert(PadreGetRaidSeatSnapshot().L3[2] == "raid8", "callers must only receive fresh copies")
assert(not next(temporary) and not PadreProofTrace and not castFrame.attrs.type)

local function unavailable(expected)
    local seats, reason = PadreGetRaidSeatSnapshot()
    assert(not seats and reason == expected, tostring(reason))
end
mockSlots(1)
local oneGroup = assert(PadreGetRaidSeatSnapshot())
assert(not oneGroup.R3 and oneGroup.L3[3] == false and oneGroup.L3[4] == "raid2")
mockSlots(1, "raid6")
mockSlots(4, "raid4")
unavailable("unsupported-layout")
mockSlots(4)
header(8).shown = false
unavailable("header-unavailable")
header(8).shown = true
mockSlots("raid-self")
unavailable("own-subgroup-unavailable")
mockSlots("raid-self", selfUnit)
mockSlots(1, "raid41")
unavailable("invalid-unit")
mockSlots(1, "raid6")
missing = "raid6"
unavailable("unit-missing")
missing = nil
assert(PadreGetRaidSeatSnapshot())
local execute = SecureHandlerExecute
SecureHandlerExecute = function() end -- No callback despite a previous successful read.
unavailable("readback-unavailable")
SecureHandlerExecute = function() error("mocked secure execution failed") end
unavailable("readback-unavailable")
SecureHandlerExecute = function() error("must not execute in combat") end
combat = true
unavailable("combat-lockdown")
combat = false
SecureHandlerExecute = execute
group = "party"
unavailable("not-in-raid")

-- Build a fresh editor with the optional companion and exercise the real dropdown callbacks.
local toggleMoveResult, moveRequests, editing = true, 0, false
local companion = {}
function companion.toggleMove()
    moveRequests = moveRequests + 1
    if not toggleMoveResult then return false end
    editing = not editing
    companion.onMoveChanged(editing)
    return true
end
function companion.cancelMove()
    if not editing then return end
    editing = false
    companion.onMoveChanged(false)
end
local visibilityChanges, colorChanges, partyChanges = 0, 0, 0
function companion.refreshVisibility() visibilityChanges = visibilityChanges + 1 end
function companion.refreshPartyReplacement() partyChanges = partyChanges + 1 end
function companion.refreshHealthColors() colorChanges = colorChanges + 1 end
PadreUnitFramesSettings = nil
assert(loadfile("Padre_UnitFrames/src/preferences.lua"))("Padre_UnitFrames", companion)
assert(loadfile("Padre_UnitFrames/src/auras.lua"))("Padre_UnitFrames", companion)
assert(loadfile("Padre_UnitFrames/src/settings.lua"))("Padre_UnitFrames", companion)
companion.loadPreferences()
local uiNamespace = { bindings = { faces = { "PAD1", "PAD2", "PAD3", "PAD4" } } }
assert(loadfile("Padre/src/config/settings.lua"))("Padre", uiNamespace)
assert(loadfile("Padre/src/config/ui.lua"))("Padre", uiNamespace)
local options = {}
function UIDropDownMenu_SetWidth() end
function UIDropDownMenu_SetText(dropdown, text) dropdown.text = text end
function UIDropDownMenu_Initialize(dropdown, initialize) dropdown.initialize = initialize end
function UIDropDownMenu_CreateInfo() return {} end
function UIDropDownMenu_AddButton(info) options[#options + 1] = info end
local bindingSettings = PadreSettings
local applied
uiNamespace.configUI.showSettings(function(settings) applied = settings; return true end)
local tabWindow = frames.PadreSettingsWindow
local dropdown, empty = frames.PadreUnitFramesDebuffDropdown, frames.PadreUnitFramesEmptySeatsDropdown
local healthColor = frames.PadreUnitFramesHealthColorDropdown
local tabs, tabSave, close, move, solo, replace = {}
for _, frame in ipairs(allFrames) do
    if frame.parent == tabWindow and frame.icon then
        local point = frame.point
        assert(frame.size[1] == frame.size[2] and point[1] == "BOTTOMLEFT" and point[2] == tabWindow and point[3] == "TOPLEFT" and point[5] >= 0)
        frame.scripts.OnEnter(frame)
        assert(tip.shown and tip:IsOwned(frame))
        tabs[tip.text] = frame
        frame.scripts.OnLeave(frame)
        assert(not tip.shown)
    end
    if frame.parent and frame.parent.parent == tabWindow and frame.text == "Save" then tabSave = frame end
    if frame.parent == dropdown.parent and frame.text == "Close" then close = frame end
    if frame.parent and frame.parent.parent == tabWindow and frame.text == "Move" then move = frame end
    if frame.parent == dropdown.parent and frame.template == "UICheckButtonTemplate" then
        if frame.Text.text == "Show when solo" then solo = frame end
        if frame.Text.text == "Replace Blizzard party frames" then replace = frame end
    end
end
assert(tabs.Bindings and tabs["Unit Frames"] and tabs.Debug and tabSave and close and move and solo and replace)
local helpDraft, harmDraft = tabWindow.slots.PAD1.base, tabWindow.harmSlots.PAD1.base
local focus = not tabWindow.focusEnabled:GetChecked()
tabWindow.highestRank:SetChecked(false)
dropSpell(helpDraft, 139)
dropSpell(harmDraft, 2061)
tabWindow.focusEnabled:SetChecked(focus)
tabs["Unit Frames"].scripts.OnClick()
assert(dropdown.parent.shown and not tabSave.parent.shown and dropdown.text == "All harmful")
assert(move.parent == dropdown.parent)
move.scripts.OnClick()
assert(moveRequests == 1 and move.text == "Lock" and tabWindow.shown and dropdown.parent.shown, "Move must leave settings open")
tabs.Bindings.scripts.OnClick()
assert(tabSave.parent.shown and helpDraft.spell == 139 and harmDraft.spell == 2061
    and tabWindow.focusEnabled:GetChecked() == focus, "Move must preserve unsaved binding drafts")
assert(not applied and PadreSettings == bindingSettings, "Move must not save bindings")
assert(not editing and move.text == "Move" and moveRequests == 1, "switching tabs must cancel without locking")
tabs["Unit Frames"].scripts.OnClick()
move.scripts.OnClick()
assert(move.text == "Lock")
move.scripts.OnClick()
assert(move.text == "Move" and tabWindow.shown)
move.scripts.OnClick()
assert(move.text == "Lock")
editing = false
companion.onMoveChanged(false) -- Combat or raid interruption arrives without a button click.
assert(move.text == "Move" and tabWindow.shown and dropdown.parent.shown)
toggleMoveResult = false
move.scripts.OnClick()
assert(moveRequests == 5 and move.text == "Move" and tabWindow.shown)
toggleMoveResult = true
assert(helpDraft.spell == 139 and harmDraft.spell == 2061 and tabWindow.focusEnabled:GetChecked() == focus
    and not applied and PadreSettings == bindingSettings, "Lock and interruption must preserve binding drafts")
dropdown.initialize()
assert(#options == 3 and options[1].text == "All harmful" and options[1].checked)
assert(options[2].text == "Only what I can dispel" and options[3].text == "None")
options[2].func()
assert(companion.auras.getMode() == "mine" and dropdown.text == options[2].text and PadreSettings == bindingSettings)
options[1].func()
assert(PadreUnitFramesSettings.debuffMode == "harmful" and dropdown.text == "All harmful")
options[3].func()
assert(PadreUnitFramesSettings.debuffMode == "off" and dropdown.text == "None")
companion.auras.setMode("all")
assert(PadreUnitFramesSettings.debuffMode == "harmful" and dropdown.text == "All harmful", "alias must refresh the selector")
options[3].func()
assert(solo:GetChecked() == false and empty.text == "Show")
assert(replace:GetChecked() == true and PadreUnitFramesSettings.replacePartyFrames == nil)
replace:SetChecked(false)
replace.scripts.OnClick(replace)
assert(partyChanges == 1 and PadreUnitFramesSettings.replacePartyFrames == false and PadreSettings == bindingSettings)
solo:SetChecked(true)
solo.scripts.OnClick(solo)
assert(PadreUnitFramesSettings.showWhenSolo == true)
solo:SetChecked(false)
solo.scripts.OnClick(solo)
assert(PadreUnitFramesSettings.showWhenSolo == false)
options = {}
empty.initialize()
assert(#options == 2 and options[1].text == "Show" and options[1].checked and options[2].text == "Hide" and not options[2].checked)
options[2].func()
assert(PadreUnitFramesSettings.emptySeats == "hide" and empty.text == "Hide" and visibilityChanges == 3)
options = {}
empty.initialize()
assert(not options[1].checked and options[2].checked)
options = {}
healthColor.initialize()
assert(healthColor.text == "Default" and #options == 2 and options[1].text == "Default" and options[1].checked)
assert(options[2].text == "Class color" and not options[2].checked)
options[2].func()
assert(PadreUnitFramesSettings.healthColor == "class" and healthColor.text == "Class color")
assert(colorChanges == 1 and visibilityChanges == 3, "health color must not reconfigure visibility")
local function checkWindowCancels(hideWindow)
    move.scripts.OnClick()
    assert(move.text == "Lock")
    hideWindow()
    assert(not tabWindow.shown and dropdown.parent.shown and not dropdown.parent:IsVisible())
    assert(not editing and move.text == "Move", "hiding the window must cancel the move")
    uiNamespace.configUI.showSettings(function() error("unexpected callback") end)
    assert(dropdown.parent:IsVisible() and not tabSave.parent.shown and move.text == "Move")
end
checkWindowCancels(close.scripts.OnClick)
assert(PadreUnitFramesSettings.debuffMode == "off")
checkWindowCancels(function()
    local specialFrame = UISpecialFrames[#UISpecialFrames]
    assert(tabWindow:GetName() == specialFrame)
    frames[specialFrame]:Hide() -- Simulate native Escape closing the registered window.
end)
assert(tabWindow.padEnabled)
tabWindow.scripts.OnGamePadButtonDown(tabWindow, "PAD1")
assert(tabWindow.propagate and tabWindow.shown)
checkWindowCancels(function()
    tabWindow.scripts.OnGamePadButtonDown(tabWindow, "PAD2")
    assert(not tabWindow.propagate and tabWindow.shown)
    tabWindow.scripts.OnGamePadButtonUp(tabWindow, "PAD2")
    assert(not tabWindow.propagate)
end)
tabs.Bindings.scripts.OnClick()
assert(tabSave.parent.shown and not dropdown.parent.shown)
tabWindow.highestRank:SetChecked(false)
dropSpell(tabWindow.slots.PAD1.base, 139)
local savedPosition = { x = 140, y = -170 }
PadreUnitFramesSettings.position = savedPosition
tabSave.scripts.OnClick()
assert(applied and PadreSettings == applied and PadreSettings.PAD1.base == 139 and not tabWindow.shown)
assert(PadreUnitFramesSettings.debuffMode == "off" and companion.auras.getMode() == "off", "binding save must not overwrite companion settings")
assert(PadreUnitFramesSettings.position == savedPosition and PadreUnitFramesSettings.showWhenSolo == false
    and PadreUnitFramesSettings.emptySeats == "hide" and PadreUnitFramesSettings.healthColor == "class"
    and PadreUnitFramesSettings.replacePartyFrames == false)

print("controller-proof: passed (routing, raid, bindings and companion selectors)")
