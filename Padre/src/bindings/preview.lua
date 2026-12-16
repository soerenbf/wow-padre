local _, ns = ...
local bindings = ns.bindings
if not bindings then return end

local function readableTable(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "table"
        and (not canaccesstable or canaccesstable(value))
end

function ns.attachRecipientPreview(input, resolverBody)
    -- Compile only Padre's static routing code; observation never runs a secure handler.
    if not loadstring or not C_GamePad.GetDeviceMappedState then return end
    local ok, factory = pcall(loadstring, "return function(self, pad, groupMode)\n" .. resolverBody .. "\nend",
        "PadreRecipientPreview")
    if not ok or not factory then return end
    local resolve = factory()
    local observer = CreateFrame("Frame")
    local subscribers, recipient = {}, nil

    local function sample()
        local left, right = input:GetAttribute("PADLSTICK"), input:GetAttribute("PADRSTICK")
        if issecretvalue and (issecretvalue(left) or issecretvalue(right)) then return end
        if not left and not right then return end
        if IsInRaid() then return end
        -- Restricted GetGamePadState uses this same no-argument snapshot.
        local state = C_GamePad.GetDeviceMappedState()
        if not readableTable(state) then return end
        local pad = state.buttons
        if not readableTable(pad) then return end
        for _, index in pairs(bindings.indexes) do
            local button = pad[index]
            if (issecretvalue and issecretvalue(button)) or type(button) ~= "boolean" then return end
        end
        return resolve(input, pad, IsInGroup() and "party" or "solo")
    end

    local function update()
        local ok, unit = pcall(sample)
        if not ok then unit = nil end
        if unit == recipient then return end
        recipient = unit
        local pending = {}
        for subscription in pairs(subscribers) do pending[#pending + 1] = subscription end
        for _, subscription in ipairs(pending) do
            local callback = subscribers[subscription]
            if callback then pcall(callback, unit) end
        end
    end

    -- Callbacks receive changes only; return the last observation separately for initialization.
    function PadreSubscribeRecipientPreview(callback)
        assert(type(callback) == "function", "recipient preview callback must be a function")
        local subscription = {}
        subscribers[subscription] = callback
        observer:SetScript("OnUpdate", update)
        return function()
            subscribers[subscription] = nil
            if not next(subscribers) then
                observer:SetScript("OnUpdate", nil)
                recipient = nil
            end
        end, recipient
    end
end
