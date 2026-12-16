local _, ns = ...
local auras = {}
ns.auras = auras

local preferences, DebuffMode = ns.preferences, ns.DebuffMode
local filters = { [DebuffMode.ALL] = "HARMFUL|DISPELLABLE", [DebuffMode.MINE] = "HARMFUL|RAID" }
local containers = {}
local iconSize, rowMargin = 12, 2
auras.rowDepth = iconSize + rowMargin
PadreUnitFramesAuras = auras

local function makeDebuffButton(button)
    button:SetSize(iconSize, iconSize)
    button:EnableMouse(false)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    button:SetIcon(icon)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints()
    button:AddDispelTypeTexture(border, { style = Enum.CustomAuraButtonDispelTypeTextureStyle.BorderWithIcon })
end

function auras.getMode() return preferences.debuffMode end

function auras.setMode(value)
    if not ns.setPreference("debuffMode", value) then return end
    for _, container in ipairs(containers) do
        if filters[value] then container:SetAuraGroupFilterString("debuffs", filters[value]) end
        container:SetEnabled(value ~= DebuffMode.OFF)
    end
    if ns.refreshSettings then ns.refreshSettings() end
end

function auras.attach(card, unit)
    local container = CreateFrame("AuraContainer", nil, card, "CustomAuraContainerTemplate")
    container:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 1, -rowMargin)
    container:SetUnit(unit)
    container:SetEditModePreviewEnabled(false)
    -- shortcut: cap the proof at one row so debuffs fit between cards; revisit if more icons are needed.
    local mode = preferences.debuffMode
    container:AddAuraGroup("debuffs", filters[mode] or filters[DebuffMode.ALL], {
        maxFrameCount = 7, initializeFrame = makeDebuffButton, layout = { elementSpacing = 1 },
    })
    container:SetEnabled(mode ~= DebuffMode.OFF)
    containers[#containers + 1] = container
    return container
end
