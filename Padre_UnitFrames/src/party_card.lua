local _, ns = ...
local auras, preferences = ns.auras, ns.preferences
local cardSize, gap, pitch, crossSize
local seats = {
    { "player", 0, -1 }, { "party1", 0, 0, "up" }, { "party2", 1, -1, "right" },
    { "party3", 0, -2, "down" }, { "party4", -1, -1, "left" },
}
local white = "Interface\\Buttons\\WHITE8X8"
local predictionEvents = { UNIT_HEAL_PREDICTION = true, UNIT_ABSORB_AMOUNT_CHANGED = true,
    UNIT_HEAL_ABSORB_AMOUNT_CHANGED = true }
local healthEvents = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true, UNIT_CONNECTION = true, UNIT_FLAGS = true,
    GROUP_ROSTER_UPDATE = true, PLAYER_ENTERING_WORLD = true }
local playerCastEnds = { UNIT_SPELLCAST_START = false, UNIT_SPELLCAST_DELAYED = false,
    UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_FAILED_QUIET = true,
    UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_SUCCEEDED = true }
local cross, movers, grid, editing, dragging, playerRule
local rightUsesDefault, hiddenPartyFrame
local hasRecipientPreview, previewUnit
local cards = {}
local events = CreateFrame("Frame")

local function coversParty()
    if not preferences.replacePartyFrames or not playerRule or editing or not IsInGroup() or IsInRaid()
        or IsActiveBattlefieldArena() or not EditModeManagerFrame or EditModeManagerFrame:IsEditModeActive()
        or not UnitExists("player") or not cards[1]:IsVisible() then return false end

    local covered = 0
    for i = 2, #seats do
        if UnitExists(seats[i][1]) then
            if not cards[i]:IsVisible() then return false end
            covered = covered + 1
        end
    end
    return covered > 0 and covered == GetNumSubgroupMembers()
end

function ns.refreshPartyReplacement()
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    -- A hidden HUD would postpone Blizzard's OnShow beyond the aura cleanup below.
    if not UIParent:IsVisible() then return end
    -- Forever 1.60.1.71427: CompactPartyFrame belongs to PartyFrame, not the actual raid container.
    local frame = coversParty() and PartyFrame or nil
    if frame and (not frame.PartyMemberFramePool or not CompactPartyFrame or CompactPartyFrame:GetParent() ~= frame) then
        frame = nil
    end
    if hiddenPartyFrame and hiddenPartyFrame ~= frame then
        local restore = hiddenPartyFrame
        hiddenPartyFrame = nil
        if not restore:IsShown() then
            -- PartyFrame:OnShow replaces these pools; release their old icons first.
            for member in restore.PartyMemberFramePool:EnumerateActive() do
                if member.AuraFramePool then member.AuraFramePool:ReleaseAll() end
                if member.PetFrame.AuraFramePool then member.PetFrame.AuraFramePool:ReleaseAll() end
            end
            restore:Show()
            -- OnShow reassigns pooled legacy frames without updating their role icons.
            for member in restore.PartyMemberFramePool:EnumerateActive() do
                -- Leave secret role comparisons to native events.
                if member:IsVisible() and not C_Secrets.ShouldUnitIdentityBeSecret(member:GetUnit()) then
                    member:UpdateAssignedRoles()
                end
            end
            if EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive() then
                restore:UpdateMagnetismRegistration()
            end
        end
    end
    if frame and frame:IsShown() then
        hiddenPartyFrame = frame
        frame:Hide()
    end
end

local function refreshPlaceholders()
    if not movers then return end
    local party = preferences.emptySeats == ns.EmptySeats.SHOW and IsInGroup() and not IsInRaid()
    for i, placeholder in ipairs(movers[1].placeholders) do
        placeholder:SetShown((editing or party and i ~= 1 or false) and not cards[i]:IsShown())
    end
end

local function makeLabel(parent, fontObject, maxSize)
    local label = parent:CreateFontString(nil, "OVERLAY", fontObject)
    local font, size = label:GetFont()
    label:SetFont(font, maxSize and math.min(size, maxSize) or size, "OUTLINE")
    return label
end

local function makeBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(white)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    return bar, track
end

local function isPublic(value, kind)
    return not (issecretvalue and issecretvalue(value)) and type(value) == kind
        and (kind ~= "table" or not canaccesstable or canaccesstable(value))
end

local function refreshRecipientOpacity()
    for i, card in ipairs(cards) do
        -- Card alpha also fades its native aura children; never dim the cross.
        local full = editing or not hasRecipientPreview or previewUnit == seats[i][1]
        card:SetAlpha(full and 1 or 0.60)
    end
end

local function onRecipientPreview(unit)
    previewUnit = isPublic(unit, "string") and unit or nil
    if not editing then refreshRecipientOpacity() end
end

local function attachManaPrediction(mana, manaType)
    if not (issecretvalue and UnitCastingInfo and C_Spell and C_Spell.GetSpellPowerCost) then return end

    local foreground = CreateFrame("StatusBar", nil, mana)
    foreground:SetAllPoints(mana)
    foreground:EnableMouse(false)
    foreground:SetStatusBarTexture(white)
    foreground:SetStatusBarColor(0.25, 0.50, 0.95)
    mana:SetStatusBarColor(0.65, 0.84, 1)

    local finishedCast
    local function predictedRange(maxMana, endedCast)
        local _, _, _, startTime, endTime, _, castID, _, spellID = UnitCastingInfo("player")
        if issecretvalue(castID) then return end
        if castID ~= finishedCast then finishedCast = nil end
        -- A terminal event can arrive before the query drops that cast; an instant has a different ID.
        if castID and not issecretvalue(endedCast) and castID == endedCast then finishedCast = castID end
        if finishedCast or not (isPublic(startTime, "number") and startTime >= 0
            and isPublic(endTime, "number") and endTime > startTime and endTime < math.huge
            and isPublic(spellID, "number") and spellID > 0 and spellID < math.huge
            and isPublic(maxMana, "number") and maxMana > 0 and maxMana < math.huge) then return end

        local costs = C_Spell.GetSpellPowerCost(spellID)
        if not isPublic(costs, "table") then return end
        for _, row in ipairs(costs) do
            if not (isPublic(row, "table") and isPublic(row.type, "number")) then return end
            if row.type == manaType then
                local cost = row.cost
                if not (isPublic(cost, "number") and cost > 0 and cost < math.huge) then return end
                local upper = maxMana + cost
                if upper > cost and upper < math.huge then return cost, upper end
                return
            end
        end
    end

    return function(maxMana, currentMana, endedCast)
        local cost, upper = predictedRange(maxMana, endedCast)
        -- Native clamping draws current minus cost without inspecting possibly secret current mana.
        foreground:SetMinMaxValues(cost or 0, upper or maxMana)
        foreground:SetValue(currentMana)
    end, function()
        mana:SetValue(0)
        foreground:SetValue(0)
    end
end

local function makeTargetCue(parent, card)
    local cue = CreateFrame("Frame", nil, parent)
    cue:SetIgnoreParentAlpha(true)
    cue:SetAllPoints(card)
    for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local x = corner:find("LEFT", 1, true) and 1 or -1
        local y = corner:find("TOP", 1, true) and -1 or 1
        for _, vertical in ipairs({ false, true }) do
            local edge = cue:CreateTexture(nil, "ARTWORK")
            edge:SetPoint(corner, cue, corner, -2 * x, -2 * y)
            edge:SetSize(vertical and 4 or 14, vertical and 14 or 4)
            edge:SetColorTexture(0.10, 0.10, 0.10, 1)
            local stroke = cue:CreateTexture(nil, "OVERLAY")
            stroke:SetPoint(corner, edge, corner, x, y)
            stroke:SetSize(vertical and 2 or 12, vertical and 12 or 2)
            stroke:SetColorTexture(1, 1, 1, 1)
        end
    end
    cue:SetAlphaFromBoolean(false, 1, 0)
    return cue
end

local function healthColor(unit)
    if preferences.healthColor == ns.HealthColor.CLASS and RAID_CLASS_COLORS then
        local _, class = UnitClass(unit)
        if not (issecretvalue and issecretvalue(class)) and type(class) == "string" then
            local color = RAID_CLASS_COLORS[class]
            if color then return color.r, color.g, color.b end
        end
    end
    return 0.20, 0.70, 0.35
end

function ns.refreshHealthColors()
    for _, card in ipairs(cards) do card:UpdateHealthColor() end
end

local function makeCard(parent, unit)
    local card = CreateFrame("Button", "PadreUnitFrames" .. unit:gsub("^%l", string.upper), parent,
        "SecureUnitButtonTemplate")
    card:Hide()
    card:SetAttribute("unit", unit)
    card:SetAttribute("*type1", "target")
    card:SetAttribute("*type2", "togglemenu")
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local border = card:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.18, 0.18, 0.18, 1)
    local health, depleted = makeBar(card)
    health:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    health:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -1, 1)
    local refreshPrediction, sizePrediction = ns.attachHealthPrediction(card, health, border, depleted)
    function card:UpdateHealthColor()
        if not self:IsShown() then return end
        local r, g, b = healthColor(unit)
        health:SetStatusBarColor(r, g, b)
        depleted:SetColorTexture(0.14 + 0.16 * r, 0.14 + 0.16 * g, 0.14 + 0.16 * b, 1)
    end

    local mana, manaTrack = makeBar(health)
    mana:SetPoint("BOTTOMLEFT", health, "BOTTOMLEFT")
    mana:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT")
    mana:SetHeight(5)
    mana:SetStatusBarColor(0.25, 0.50, 0.95)
    manaTrack:SetColorTexture(0.16, 0.19, 0.25, 1)
    local manaType = Enum.PowerType.Mana
    local refreshManaPrediction, clearManaPrediction
    if unit == "player" then refreshManaPrediction, clearManaPrediction = attachManaPrediction(mana, manaType) end
    local function updateMana(endedCast)
        local powerType = UnitPowerType(unit)
        local usesMana = isPublic(powerType, "number") and powerType == manaType
        mana:SetShown(usesMana)
        if not usesMana then return end
        local maxMana, currentMana = UnitPowerMax(unit, manaType), UnitPower(unit, manaType)
        mana:SetMinMaxValues(0, maxMana)
        mana:SetValue(currentMana)
        if refreshManaPrediction and card:IsVisible() then refreshManaPrediction(maxMana, currentMana, endedCast) end
    end

    local name = makeLabel(health, "GameFontHighlight")
    name:SetPoint("LEFT", health, "LEFT", 3, 2)
    name:SetPoint("RIGHT", health, "RIGHT", -3, 2)
    local nameFont, nameSize, nameFlags = name:GetFont()
    function card:LayoutContent(size)
        -- At small sizes, keep the line above both full debuff grids.
        name:SetFont(nameFont, math.min(nameSize, size - 61), nameFlags)
        if sizePrediction then sizePrediction(size - 2) end
    end
    name:SetJustifyH("CENTER")
    name:SetWordWrap(false)
    name:SetMaxLines(1)
    local target = makeTargetCue(health, card)
    -- Three short cues share the 18-unit channel between full debuff corners at minimum size.
    local state = makeLabel(health, "GameFontHighlightSmall", 9)
    state:SetPoint("CENTER", health, "BOTTOM", 0, 19)
    state:SetWidth(16)
    state:SetJustifyH("CENTER")
    state:SetWordWrap(false)
    state:SetMaxLines(1)

    local range = CreateFrame("Frame", nil, health)
    range:SetAllPoints(health)
    local rangeTint = range:CreateTexture(nil, "ARTWORK")
    rangeTint:SetAllPoints()
    rangeTint:SetColorTexture(1, 0.05, 0.05, 0.38)
    local rangeText = makeLabel(range, "GameFontHighlightSmall", 9)
    rangeText:SetPoint("CENTER", range, "BOTTOM", 0, 19)
    rangeText:SetWidth(16)
    rangeText:SetJustifyH("CENTER")
    rangeText:SetWordWrap(false)
    rangeText:SetMaxLines(1)
    rangeText:SetTextColor(0.69, 0.80, 0.94)
    rangeText:SetText("Far")

    local refreshAuras = auras.attach(card, unit)

    local function hideTooltip()
        if GameTooltip:IsOwned(card) then GameTooltip:Hide() end
    end
    local function updateTooltip()
        if UnitExists(unit) and GameTooltip:SetUnit(unit) then
            GameTooltip:Show()
        else
            hideTooltip()
        end
    end
    card:SetScript("OnEnter", function()
        GameTooltip:SetOwner(card, "ANCHOR_RIGHT")
        updateTooltip()
    end)
    card:SetScript("OnLeave", hideTooltip)
    card:SetScript("OnHide", function()
        if refreshPrediction then refreshPrediction() end
        if clearManaPrediction then clearManaPrediction() end
        hideTooltip()
        refreshPlaceholders()
        ns.refreshPartyReplacement()
    end)

    local function updateCard(event)
        if not card:IsShown() then return end
        if not UnitExists(unit) then
            if refreshPrediction then refreshPrediction() end
            if clearManaPrediction then clearManaPrediction() end
            return
        end
        -- Forward potentially secret values to native display methods without inspecting them.
        local maxHealth = UnitHealthMax(unit)
        health:SetMinMaxValues(0, maxHealth)
        health:SetValue(UnitHealth(unit))
        if refreshPrediction and (not event or healthEvents[event] or predictionEvents[event]) then
            refreshPrediction(unit, maxHealth)
        end
        if predictionEvents[event] then return end
        local unitName = UnitName(unit)
        name:SetText(unitName)
        card:UpdateHealthColor()
        updateMana()
        local status = not UnitIsConnected(unit) and "Off" or UnitIsDeadOrGhost(unit) and "KO" or ""
        state:SetText(status)
        local isTarget = false
        if UnitExists("target") then isTarget = UnitIsUnit(unit, "target") end
        target:SetAlphaFromBoolean(isTarget, 1, 0)
        local inRange, checked = true, false
        if unit ~= "player" and status == "" then inRange, checked = UnitInRange(unit) end
        range:SetAlphaFromBoolean(checked, 1, 0)
        rangeTint:SetAlphaFromBoolean(inRange, 0, 1)
        rangeText:SetAlphaFromBoolean(inRange, 0, 1)
    end
    card:SetScript("OnShow", function()
        updateCard()
        refreshPlaceholders()
        ns.refreshPartyReplacement()
    end)
    local events = CreateFrame("Frame")
    events:SetScript("OnEvent", function(_, event, _unit, castGUID)
        local castEnds = playerCastEnds[event]
        if castEnds ~= nil then
            if card:IsVisible() and UnitExists(unit) then updateMana(castEnds and castGUID) end
            return
        end
        if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
            refreshAuras(event)
            if GameTooltip:IsOwned(card) then updateTooltip() end
        elseif event == "SPELLS_CHANGED" or event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
            refreshAuras(event)
            if refreshManaPrediction and card:IsVisible() and UnitExists(unit) then updateMana() end
            return
        end
        updateCard(event)
    end)
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "SPELLS_CHANGED",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        events:RegisterEvent(event)
    end
    for _, event in ipairs({ "UNIT_NAME_UPDATE", "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE",
        "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_IN_RANGE_UPDATE" }) do
        events:RegisterUnitEvent(event, unit)
    end
    if refreshPrediction then
        for event in pairs(predictionEvents) do events:RegisterUnitEvent(event, unit) end
    end
    if refreshManaPrediction then
        for event in pairs(playerCastEnds) do events:RegisterUnitEvent(event, unit) end
    end
    return card
end

local function makeGrid()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetAllPoints(UIParent)
    frame:SetFrameStrata("BACKGROUND")
    frame:EnableMouse(false)
    frame:Hide()
    local lines = {}
    function frame:Layout(width, height)
        if not self:IsShown() then return end
        local spacing, count = pitch / 4, 0
        for axis = 1, 2 do
            local extent = math.floor((axis == 1 and width or height) / (2 * spacing))
            for i = -extent, extent do
                count = count + 1
                local line = lines[count] or self:CreateTexture(nil, "ARTWORK")
                lines[count] = line
                if axis == 1 then
                    line:SetPoint("CENTER", self, "CENTER", i * spacing, 0)
                    line:SetSize(1, height)
                else
                    line:SetPoint("CENTER", self, "CENTER", 0, i * spacing)
                    line:SetSize(width, 1)
                end
                line:SetColorTexture(1, 1, 1, i == 0 and 0.23 or 0.11)
                line:Show()
            end
        end
        for i = count + 1, #lines do lines[i]:Hide() end
    end
    frame:SetScript("OnSizeChanged", frame.Layout)
    frame:SetScript("OnShow", function(self) self:Layout(self:GetSize()) end)
    return frame
end

local function place(frame, x, y)
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, "TOP", x, y)
end

local function savedPosition(key)
    local position = type(PadreUnitFramesSettings) == "table" and PadreUnitFramesSettings[key]
    if type(position) ~= "table" then return end
    local x, y = position.x, position.y
    if type(x) == "number" and type(y) == "number" and math.abs(x) < math.huge and math.abs(y) < math.huge then
        return x, y
    end
end

local function defaultRight(x, y)
    local width, height = UIParent:GetSize()
    local edge, bottom = math.max(0, (width - crossSize) / 2), math.min(0, crossSize - height)
    -- Compare against L3's visible bounds without changing its saved anchor.
    x, y = math.max(-edge, math.min(edge, x)), math.max(bottom, math.min(0, y))
    local step = crossSize + gap
    if x + step <= edge then return x + step, y end
    if x - step >= -edge then return x - step, y end

    if y - step >= bottom then return edge, y - step end
    if y + step <= 0 then return edge, y + step end
    return x > 0 and -edge or edge, y - bottom > -y and bottom or 0
end

local function restorePositions()
    local lx, ly = savedPosition("position")
    if not lx then lx, ly = 0, -39 end
    local rx, ry = savedPosition("rightPosition")
    if not rx then rx, ry = defaultRight(lx, ly) end
    place(cross, lx, ly)
    place(movers[1], lx, ly)
    place(movers[2], rx, ry)
end

local function screenOffsets(frame)
    local x, y = frame:GetCenter(), frame:GetTop()
    if x and y then return x - UIParent:GetCenter(), y - UIParent:GetTop() end
end

local function placeDefaultRight()
    local lx, ly = screenOffsets(movers[1])
    if lx then place(movers[2], defaultRight(lx, ly)) end
end

local function layoutSeat(frame, parent, seat)
    frame:SetSize(cardSize, cardSize)
    frame:ClearAllPoints()
    frame:SetPoint("TOP", parent, "TOP", seat[2] * pitch, seat[3] * pitch)
end

function ns.refreshGeometry()
    if not movers then return end
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if cardSize ~= preferences.cardSize or gap ~= preferences.cardGap then
        cardSize, gap = preferences.cardSize, preferences.cardGap
        pitch = cardSize + gap
        crossSize = cardSize + 2 * pitch
        cross:SetSize(crossSize, crossSize)
        for _, mover in ipairs(movers) do mover:SetSize(crossSize, crossSize) end
        for i, seat in ipairs(seats) do
            layoutSeat(cards[i], cross, seat)
            cards[i]:LayoutContent(cardSize)
            for _, mover in ipairs(movers) do layoutSeat(mover.placeholders[i], mover, seat) end
        end
        if editing and rightUsesDefault then placeDefaultRight() end
        grid:Layout(grid:GetSize())
    end
    if not editing then restorePositions() end
end

function ns.refreshVisibility()
    if not movers then return end
    local solo = preferences.showWhenSolo and "show" or editing and "[combat] hide; show" or "hide"
    local rule = "[group:raid] hide; [group:party] show; " .. solo
    if playerRule ~= rule then
        if InCombatLockdown() then
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
        else
            RegisterStateDriver(cards[1], "visibility", rule)
            playerRule = rule
        end
    end
    refreshPlaceholders()
    ns.refreshPartyReplacement()
end

local function followLeft(mover)
    if InCombatLockdown() then return end
    local x, y = screenOffsets(mover)
    if x then place(cross, x, y) end
end

local function stopDrag()
    local mover = dragging
    dragging = nil
    mover:StopMovingOrSizing()
    mover:SetScript("OnUpdate", nil)
end

local function finishMove(save)
    if dragging then stopDrag() end
    editing = false
    refreshRecipientOpacity()
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        if save then
            local lx, ly = screenOffsets(movers[1])
            local rx, ry = screenOffsets(movers[2])
            if lx and rx then
                if type(PadreUnitFramesSettings) ~= "table" then PadreUnitFramesSettings = {} end
                PadreUnitFramesSettings.position = { x = lx, y = ly }
                PadreUnitFramesSettings.rightPosition = { x = rx, y = ry }
            end
        end
        restorePositions()
    end
    movers[2]:Hide()
    for _, mover in ipairs(movers) do
        mover:SetFrameStrata("MEDIUM")
        mover.stick:Hide()
        for _, grab in ipairs(mover.grabs) do grab:Hide() end
    end
    grid:Hide()
    ns.refreshVisibility()
    if ns.onMoveChanged then ns.onMoveChanged(false) end
end

function ns.cancelMove()
    if editing then finishMove(false) end
end

function ns.toggleMove(settings)
    if InCombatLockdown() or not movers then
        ns.cancelMove()
        return false
    end
    if editing then
        finishMove(true)
    else
        rightUsesDefault = not savedPosition("rightPosition")
        if rightUsesDefault then placeDefaultRight() end
        editing = true
        refreshRecipientOpacity()
        for _, mover in ipairs(movers) do
            mover:SetFrameStrata("DIALOG")
            mover.stick:Show()
            for i, grab in ipairs(mover.grabs) do
                -- Match the pane level: above the window backdrop, below its child controls (including Lock).
                grab:SetFrameLevel(settings:GetFrameLevel())
                mover.placeholders[i]:SetFrameLevel(settings:GetFrameLevel())
                grab:Show()
            end
        end
        movers[2]:Show()
        grid:Show()
        ns.refreshVisibility()
        if ns.onMoveChanged then ns.onMoveChanged(true) end
    end
    return true
end

local function makePlaceholder(mover, seat)
    local placeholder = CreateFrame("Frame", nil, mover, "BackdropTemplate")
    placeholder:EnableMouse(false)
    placeholder:SetBackdrop({ edgeFile = white, edgeSize = 1 })
    placeholder:SetBackdropBorderColor(0.15, 0.15, 0.15, 0.9)
    local fill = placeholder:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", placeholder, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", placeholder, "BOTTOMRIGHT", -1, 1)
    local direction = seat[4]
    -- Blizzard_GamepadActionBars uses these atlases for empty square slots, not binding keycaps.
    local atlas = direction and "gamepad-actionbar-squareslot-generic-dpad" .. direction .. "-normal"
    if atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        fill:SetAtlas(atlas)
    else
        fill:SetColorTexture(0.5, 0.5, 0.5, 0.45)
        if direction then
            local arrow = placeholder:CreateTexture(nil, "OVERLAY")
            arrow:SetPoint("CENTER")
            arrow:SetColorTexture(0.15, 0.15, 0.15, 0.9)
            -- Collapse the tipward edge of a solid texture into a triangle; vertex order is UL, LL, UR, LR.
            if seat[2] == 0 then
                arrow:SetSize(22, 16)
                local tip = direction == "up" and 1 or 2
                arrow:SetVertexOffset(tip, 11, 0)
                arrow:SetVertexOffset(tip + 2, -11, 0)
            else
                arrow:SetSize(16, 22)
                local tip = direction == "left" and 1 or 3
                arrow:SetVertexOffset(tip, 0, -11)
                arrow:SetVertexOffset(tip + 1, 0, 11)
            end
        else
            local marker = placeholder:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
            marker:SetPoint("CENTER")
            marker:SetText("+")
            marker:SetTextColor(0.72, 0.72, 0.72)
        end
    end
    return placeholder
end

local function makeMover(stick, onMove)
    -- Detached from secure cards, so it can stop and hide edit overlays during lockdown.
    local mover = CreateFrame("Frame", nil, UIParent)
    mover:SetClampedToScreen(true)
    mover:SetMovable(true)
    mover:EnableMouse(false)
    mover.placeholders, mover.grabs = {}, {}
    for i, seat in ipairs(seats) do
        local placeholder = makePlaceholder(mover, seat)
        mover.placeholders[i] = placeholder

        local grab = CreateFrame("Frame", nil, mover)
        grab:SetAllPoints(placeholder)
        local surface = grab:CreateTexture(nil, "BACKGROUND")
        surface:SetAllPoints(grab)
        surface:SetColorTexture(0.50, 0.50, 0.50, 0.20)
        grab:EnableMouse(true)
        grab:Hide()
        grab:RegisterForDrag("LeftButton")
        grab:SetScript("OnDragStart", function()
            if not editing or dragging or InCombatLockdown() then return end
            if mover == movers[2] then rightUsesDefault = false end
            dragging = mover
            mover:StartMoving()
            mover:SetScript("OnUpdate", onMove)
        end)
        grab:SetScript("OnDragStop", function()
            if dragging ~= mover then return end
            stopDrag()
            if InCombatLockdown() then return end
            local x, y = screenOffsets(mover)
            if x then place(mover, x, y) end
            if onMove then onMove(mover) end
        end)
        mover.grabs[i] = grab
    end
    local upper = mover.grabs[2]
    mover.stick = upper:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    if stick == "L3" then
        mover.stick:SetPoint("TOPRIGHT", upper, "TOPLEFT", -10, -6)
    else
        mover.stick:SetPoint("TOPLEFT", upper, "TOPRIGHT", 10, -6)
    end
    mover.stick:SetText(stick)
    mover.stick:Hide()
    return mover
end

local function makeCross()
    cross = CreateFrame("Frame", nil, UIParent)
    cross:SetClampedToScreen(true)
    cross:SetScript("OnShow", ns.refreshPartyReplacement)
    for i, seat in ipairs(seats) do cards[i] = makeCard(cross, seat[1]) end
    movers = { makeMover("L3", followLeft), makeMover("R3") }
    movers[2]:Hide()
    grid = makeGrid()
    ns.refreshGeometry()
    -- Padre loads first. Subscribe once after deferred setup, before cards can show.
    if type(PadreSubscribeRecipientPreview) == "function" then
        hasRecipientPreview = true
        local _, current = PadreSubscribeRecipientPreview(onRecipientPreview)
        onRecipientPreview(current)
    end
    for i = 2, #seats do
        RegisterStateDriver(cards[i], "visibility", "[group:raid] hide; [@" .. seats[i][1] .. ",exists] show; hide")
    end
    ns.refreshVisibility()
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("UPDATE_ACTIVE_BATTLEFIELD")
EventRegistry:RegisterCallback("EditMode.Enter", ns.refreshPartyReplacement, events)
EventRegistry:RegisterCallback("EditMode.Exit", ns.refreshPartyReplacement, events)
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= "Padre_UnitFrames" then return end
        self:UnregisterEvent("ADDON_LOADED")
        ns.loadPreferences()
        if InCombatLockdown() then self:RegisterEvent("PLAYER_REGEN_ENABLED") else makeCross() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if not cross then makeCross(); return end
        ns.refreshGeometry()
        ns.refreshVisibility()
    else
        if event == "PLAYER_REGEN_DISABLED" or InCombatLockdown() then ns.cancelMove() end
        refreshPlaceholders()
        if event ~= "PLAYER_REGEN_DISABLED" then ns.refreshPartyReplacement() end
    end
end)
