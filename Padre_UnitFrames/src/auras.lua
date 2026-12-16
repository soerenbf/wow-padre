local _, ns = ...
local auras = {}
ns.auras = auras

local filters = { all = "HARMFUL|DISPELLABLE", mine = "HARMFUL|RAID" }
local mode, containers = "all", {}
PadreUnitFramesAuras = auras

local function makeDebuffButton(button)
    button:SetSize(24, 24)
    button:EnableMouse(false)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    button:SetIcon(icon)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints()
    button:AddDispelTypeTexture(border, { style = Enum.CustomAuraButtonDispelTypeTextureStyle.BorderWithIcon })
end

function auras.getMode() return mode end

function auras.setMode(value)
    if value ~= "all" and value ~= "mine" and value ~= "off" then return end
    mode = value
    if type(PadreUnitFramesSettings) ~= "table" then PadreUnitFramesSettings = {} end
    PadreUnitFramesSettings.debuffMode = mode
    if auras.onModeChanged then auras.onModeChanged() end
    for _, container in ipairs(containers) do
        if filters[mode] then container:SetAuraGroupFilterString("debuffs", filters[mode]) end
        container:SetEnabled(mode ~= "off")
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, addon)
    if addon ~= "Padre_UnitFrames" then return end
    self:UnregisterEvent("ADDON_LOADED")
    local saved = type(PadreUnitFramesSettings) == "table" and PadreUnitFramesSettings.debuffMode
    auras.setMode(filters[saved] and saved or saved == "off" and "off" or "all")
end)

function auras.attach(card, unit)
    local container = CreateFrame("AuraContainer", nil, card, "CustomAuraContainerTemplate")
    container:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -3)
    container:SetUnit(unit)
    container:SetEditModePreviewEnabled(false)
    -- shortcut: cap the proof at one row so debuffs fit between cards; revisit if more icons are needed.
    container:AddAuraGroup("debuffs", filters[mode] or filters.all, {
        maxFrameCount = 7, initializeFrame = makeDebuffButton, layout = { elementSpacing = 3 },
    })
    container:SetEnabled(mode ~= "off")
    containers[#containers + 1] = container
    return container
end
