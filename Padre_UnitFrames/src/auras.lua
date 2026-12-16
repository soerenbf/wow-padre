local _, ns = ...
local auras = {}
ns.auras = auras

local preferences, DebuffMode = ns.preferences, ns.DebuffMode
local mine = "HARMFUL|RAID"
local dispellable = "HARMFUL|DISPELLABLE"
local filters = { [DebuffMode.HARMFUL] = dispellable, [DebuffMode.MINE] = mine }
-- PLAYER includes the player's pet and vehicle. RAID_IN_COMBAT is a Blizzard aura flag, not player combat state.
local playerBuffs = "HELPFUL|PLAYER"
local combatBuffs = playerBuffs .. "|RAID_IN_COMBAT"
local otherBuffs = playerBuffs .. "|!RAID_IN_COMBAT"
-- Forever rank IDs verified against Grid2 4.1.17's GridPlayerSpellsForever.lua.
local trackedBuffs = {
    -- Power Word: Shield
    [17] = true, [592] = true, [600] = true, [3747] = true, [6065] = true,
    [6066] = true, [10898] = true, [10899] = true, [10900] = true, [10901] = true,
    -- Renew (not Lightwell Renew)
    [139] = true, [6074] = true, [6075] = true, [6076] = true, [6077] = true,
    [6078] = true, [10927] = true, [10928] = true, [10929] = true, [25315] = true,
}
local debuffs = {}
local edgeInset, iconSize = 2, 12
PadreUnitFramesAuras = auras

local function initializeIcon(button, size, showDispelType)
    button:SetSize(size, size)
    button:EnableMouse(false)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    button:SetIcon(icon)
    if showDispelType then
        local border = button:CreateTexture(nil, "OVERLAY")
        border:SetAllPoints()
        button:AddDispelTypeTexture(border, { style = Enum.CustomAuraButtonDispelTypeTextureStyle.BorderWithIcon })
    end
    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetAllPoints()
    cooldown:EnableMouse(false)
    cooldown:SetDrawSwipe(true)
    cooldown:SetDrawEdge(true)
    cooldown:SetDrawBling(false)
    cooldown:SetReverse(true)
    cooldown:SetSwipeColor(0.20, 0.20, 0.20, 0.55)
    cooldown:SetHideCountdownNumbers(true)
    button:SetDurationCooldown(cooldown)
end

local function applyMode(corners, mode)
    local right, left = corners[1], corners[2]
    local filter = filters[mode]
    if filter then right:SetAuraGroupFilterString("debuffs", filter) end
    right:SetAuraGroupEnabled("debuffs", filter ~= nil)
    right:SetAuraSlotEnabled("priority", filter ~= nil)
    left:SetAuraGroupEnabled("debuffs", filter ~= nil)
end

function auras.getMode() return preferences.debuffMode end

function auras.setMode(value)
    if value == "all" then value = DebuffMode.HARMFUL end
    if not ns.setPreference("debuffMode", value) then return end
    for _, corners in ipairs(debuffs) do applyMode(corners, value) end
    if ns.refreshSettings then ns.refreshSettings() end
    return value
end

local function makeContainer(card, unit, corner, x, y)
    local container = CreateFrame("AuraContainer", nil, card, "CustomAuraContainerTemplate")
    container:EnableMouse(false)
    container:SetPoint(corner, card, corner, x, y)
    container:SetUnit(unit)
    container:SetEditModePreviewEnabled(false)
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    return container
end

local function makeBuffRow(card, unit, filter, right)
    local corner = right and "TOPRIGHT" or "TOPLEFT"
    local row = makeContainer(card, unit, corner, right and -edgeInset or edgeInset, -edgeInset)
    local function initializeBuff(button) initializeIcon(button, iconSize) end
    -- Wrap using the intended icon size, not the native button's measured size.
    local layout = { elementWidth = iconSize, elementHeight = iconSize, elementSpacing = 1, lineSpacing = 1 }
    -- PLAYER alone can admit ambient buffs on Forever.
    if right then
        row:SetFlowLayoutAnchorPoint(corner)
        row:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Down)
        -- Wrap a full corner to leave the center clear for the priority icon.
        row:SetFlowLayoutMaximumLineSize(2 * iconSize + 1)
        row:AddAuraGroup("tracked", playerBuffs, {
            candidateFilters = { isFromPlayerOrPlayerPet = true, includeSpellIDs = trackedBuffs },
            maxFrameCount = 2, layout = layout, initializeFrame = initializeBuff,
        })
    end
    row:AddAuraGroup("buffs", filter, {
        candidateFilters = { isFromPlayerOrPlayerPet = true, excludeSpellIDs = trackedBuffs },
        -- The previous group already leaves its element spacing before this one.
        maxFrameCount = 2, layout = layout,
        initializeFrame = initializeBuff,
    })
    return row
end

local function makeDebuffCorner(card, unit, filter, right)
    local corner = right and "BOTTOMRIGHT" or "BOTTOMLEFT"
    local bottomInset = 6 + edgeInset -- Leave 2 above the 1-unit border and 5-unit mana strip.
    local container = makeContainer(card, unit, corner, right and -edgeInset or edgeInset, bottomInset)
    local directions = AnchorUtil.FlowDirection
    container:SetFlowLayoutAnchorPoint(corner)
    container:SetFlowLayoutGrowthDirection(right and directions.Left or directions.Right, directions.Up)
    container:SetFlowLayoutMaximumLineSize(2 * iconSize + 1)
    container:AddAuraGroup("debuffs", filter, {
        maxFrameCount = 4, layout = { elementSpacing = 1, lineSpacing = 0 },
        initializeFrame = function(button) initializeIcon(button, iconSize, right) end,
    })
    return container
end

function auras.attach(card, unit)
    local mode = preferences.debuffMode
    local right = makeDebuffCorner(card, unit, filters[mode] or dispellable, true)
    local left = makeDebuffCorner(card, unit, "HARMFUL|!DISPELLABLE", false)
    -- shortcut: A priority aura can also appear in the right corner until native slot/group deduplication is available.
    right:AddAuraSlot("priority", mine, {
        candidateFilters = { isPriorityAura = true }, sortMethod = AuraContainerSortMethod.Default,
        initializeFrame = function(button)
            button:SetPoint("CENTER", card, "CENTER", 0, 21)
            initializeIcon(button, 17, true)
        end,
    })
    local corners = { right, left }
    applyMode(corners, mode)
    debuffs[#debuffs + 1] = corners

    local combat = makeBuffRow(card, unit, combatBuffs, true)
    local other = makeBuffRow(card, unit, otherBuffs, false)
    other:SetEnabled(not InCombatLockdown())
    return function(event)
        other:SetEnabled(not InCombatLockdown())
        right:UpdateAllAuras()
        left:UpdateAllAuras()
        if event ~= "SPELLS_CHANGED" then
            combat:UpdateAllAuras()
            other:UpdateAllAuras()
        end
    end
end
