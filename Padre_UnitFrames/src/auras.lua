local _, ns = ...
local auras = {}
ns.auras = auras

local preferences, DebuffMode = ns.preferences, ns.DebuffMode
local mine = "HARMFUL|RAID"
local filters = { [DebuffMode.ALL] = "HARMFUL|DISPELLABLE", [DebuffMode.MINE] = mine }
-- PLAYER includes the player's pet and vehicle. RAID_IN_COMBAT is a Blizzard aura flag, not player combat state.
local combatBuffs = "HELPFUL|PLAYER|RAID_IN_COMBAT"
local otherBuffs = "HELPFUL|PLAYER|!RAID_IN_COMBAT"
local debuffs = {}
local edgeInset = 2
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
end

local function applyMode(container, mode)
    local filter = filters[mode]
    if filter then container:SetAuraGroupFilterString("debuffs", filter) end
    container:SetAuraGroupEnabled("debuffs", filter ~= nil)
    container:SetAuraSlotEnabled("priority", filter ~= nil)
end

function auras.getMode() return preferences.debuffMode end

function auras.setMode(value)
    if not ns.setPreference("debuffMode", value) then return end
    for _, container in ipairs(debuffs) do applyMode(container, value) end
    if ns.refreshSettings then ns.refreshSettings() end
end

local function makeContainer(card, unit, anchor, relativePoint, x, y)
    local container = CreateFrame("AuraContainer", nil, card, "CustomAuraContainerTemplate")
    container:EnableMouse(false)
    container:SetPoint(anchor, card, relativePoint, x, y)
    container:SetUnit(unit)
    container:SetEditModePreviewEnabled(false)
    return container
end

local function makeBuffRow(card, unit, filter, right)
    local corner = right and "TOPRIGHT" or "TOPLEFT"
    local row = makeContainer(card, unit, corner, corner, right and -edgeInset or edgeInset, -edgeInset)
    if right then
        row:SetFlowLayoutAnchorPoint(corner)
        row:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Down)
    end
    row:AddAuraGroup("buffs", filter, {
        maxFrameCount = 2, layout = { elementSpacing = 1 },
        initializeFrame = function(button) initializeIcon(button, 11) end,
    })
    return row
end

function auras.attach(card, unit)
    local debuffSize = 15
    local bottomInset = 6 + edgeInset -- Leave 2 above the 1-unit border and 5-unit mana strip.
    local container = makeContainer(card, unit, "TOPLEFT", "BOTTOMLEFT", edgeInset, bottomInset + debuffSize)
    -- shortcut: Groups and slots cannot share an exclusion for the selected instance on 71427.
    -- Keep all ordinary candidates until native deduplication can remove only the chosen one.
    container:AddAuraSlot("priority", mine, {
        candidateFilters = { isPriorityAura = true }, sortMethod = AuraContainerSortMethod.Default,
        initializeFrame = function(button)
            -- The upper buff rows leave a center lane; the lower row has no room below the name.
            button:SetPoint("CENTER", card, "CENTER", 0, 22)
            initializeIcon(button, 20, true)
        end,
    })
    local _, class = UnitClass("player")
    if not (issecretvalue and issecretvalue(class)) and class == "PRIEST" then
        -- Friendly harmful spell-ID matches require the spell to be NeverSecret in client data.
        container:AddAuraSlot("weakenedSoul", "HARMFUL", {
            candidateFilters = { includeSpellIDs = { [6788] = true } },
            initializeFrame = function(button)
                button:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -edgeInset, bottomInset)
                initializeIcon(button, 12)
                local cooldown = CreateFrame("Cooldown", nil, button)
                cooldown:SetAllPoints()
                cooldown:EnableMouse(false)
                cooldown:SetDrawSwipe(true)
                cooldown:SetReverse(true)
                cooldown:SetHideCountdownNumbers(true)
                button:SetDurationCooldown(cooldown)
            end,
        })
    end
    local mode = preferences.debuffMode
    container:AddAuraGroup("debuffs", filters[mode] or filters[DebuffMode.ALL], {
        maxFrameCount = 3, layout = { elementSpacing = 1 },
        initializeFrame = function(button) initializeIcon(button, debuffSize, true) end,
    })
    applyMode(container, mode)
    debuffs[#debuffs + 1] = container

    local combat = makeBuffRow(card, unit, combatBuffs, true)
    local other = makeBuffRow(card, unit, otherBuffs, false)
    other:SetEnabled(not InCombatLockdown())
    return function(event)
        other:SetEnabled(not InCombatLockdown())
        container:UpdateAllAuras()
        if event ~= "SPELLS_CHANGED" then
            combat:UpdateAllAuras()
            other:UpdateAllAuras()
        end
    end
end
