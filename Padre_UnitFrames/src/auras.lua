local _, ns = ...
local auras = {}
ns.auras = auras

local filters = { all = "HARMFUL|DISPELLABLE", mine = "HARMFUL|RAID" }
local mode, container = "all", nil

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

function auras.setMode(value)
    mode = value
    if not container then return end
    if filters[mode] then container:SetAuraGroupFilterString("debuffs", filters[mode]) end
    container:SetEnabled(mode ~= "off")
end

function auras.attach(card, unit)
    container = CreateFrame("AuraContainer", nil, card, "CustomAuraContainerTemplate")
    container:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -3)
    container:SetUnit(unit)
    container:SetEditModePreviewEnabled(false)
    -- shortcut: one row of seven debuffs for the proof, revisit overflow with the full layout.
    container:AddAuraGroup("debuffs", filters[mode] or filters.all, {
        maxFrameCount = 7, initializeFrame = makeDebuffButton, layout = { elementSpacing = 3 },
    })
    container:SetEnabled(mode ~= "off")
end

function auras.refresh()
    container:UpdateAllAuras()
end
