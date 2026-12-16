local _, ns = ...
local raid = {}
ns.raid = raid

-- A name-filtered header supplies the player's live raid token; restricted code has no UnitIsUnit.
local function createRaidHeader(filter, value)
    local header = CreateFrame("Frame", nil, UIParent, "SecureRaidGroupHeaderTemplate")
    header:Hide()
    header:SetAttribute("showRaid", true)
    header:SetAttribute(filter, value)
    header:SetAttribute("sortMethod", "INDEX")
    header:SetAttribute("unitsPerColumn", 5)
    header:SetAttribute("template", "SecureFrameTemplate")
    header:SetAttribute("templateType", "Frame")
    header:SetAttribute("initialConfigFunction", "self:SetWidth(1) self:SetHeight(1)")
    -- WoW only refreshes visible headers. No artwork or input surface.
    header:SetAlpha(0)
    header:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT")
    header:Show()
    return header
end

local subgroupHeadersReady, selfHeader
local function raidSelfName()
    if not IsInRaid() then return end
    local count = GetNumGroupMembers()
    local selfIndex
    for i = 1, count do
        if UnitIsUnit("raid" .. i, "player") then
            if selfIndex then return end
            selfIndex = i
        end
    end
    if not selfIndex then return end

    -- Forever matches the full roster string; commas would add another filter entry.
    local name = GetRaidRosterInfo(selfIndex)
    if type(name) ~= "string" or not name:find("%S") or name == UNKNOWNOBJECT or name:find(",", 1, true) then return end
    for i = 1, count do
        if i ~= selfIndex and GetRaidRosterInfo(i) == name then return end
    end
    return name
end

function raid.prepareRaidHeaders(input)
    if InCombatLockdown() then return end
    if not subgroupHeadersReady and not IsInRaid() then return end
    if not subgroupHeadersReady then
        for group = 1, 8 do
            SecureHandlerSetFrameRef(input, "group" .. group, createRaidHeader("groupFilter", tostring(group)))
        end
        subgroupHeadersReady = true
    end
    local name = raidSelfName()
    if not name then
        if selfHeader then selfHeader:Hide() end
    elseif not selfHeader then
        selfHeader = createRaidHeader("nameList", name)
        SecureHandlerSetFrameRef(input, "raid-self", selfHeader)
    else
        if selfHeader:GetAttribute("nameList") ~= name then
            selfHeader:Hide()
            selfHeader:SetAttribute("nameList", name)
        end
        selfHeader:Show()
    end
end

-- Shared by the action, no-cast probe, and seat readback. No readback feeds routing.
local checkRaidToken = [=[
    local index = type(token) == "string" and tonumber(token:match("^raid([1-9]%d?)$"))
    local status
    if not child then status = "no-child-ref"
    elseif token == nil then status = "empty"
    elseif not index or index > 40 then status = "invalid-unit"
    elseif not UnitExists(token) then status = "unit-missing"
    end
]=]
local readRaidLayout = [=[
    local ownHeader = inputOwner:GetFrameRef("raid-self")
    local selfHeaderStatus = ownHeader and "hidden" or "no-header-ref"
    if ownHeader and ownHeader:IsVisible() then
        local child = ownHeader:GetFrameRef("child1")
        local token = child and child:GetAttribute("unit")
    ]=] .. checkRaidToken .. [=[
        local second = ownHeader:GetFrameRef("child2")
        selfHeaderStatus = status or (second and second:GetAttribute("unit") ~= nil and "multiple-units")
        if not selfHeaderStatus then selfUnit, selfHeaderStatus = token, "ok" end
    end

    local own, selfSlot, selfCount, other, populated, incomplete = nil, nil, 0, nil, 0, false
    for id = 1, 8 do
        local header = inputOwner:GetFrameRef("group" .. id)
        if not header or not header:IsVisible() or not header:GetFrameRef("child1") then
            incomplete = true
            if snapshot then snapshot = snapshot .. "header-unavailable;" end
        else
            local occupied, hasSelf = false, false
            for i = 1, 5 do
                local child = header:GetFrameRef("child" .. i)
                local token = child and child:GetAttribute("unit")
                if token ~= nil then
                    occupied = true
                    if token == selfUnit then
                        own, selfSlot, selfCount, hasSelf = id, i, selfCount + 1, true
                    end
                end
                if snapshot then
                ]=] .. checkRaidToken .. [=[
                    local label = status == "unit-missing" and "!" .. token or status or token
                    snapshot = snapshot .. label .. ","
                end
            end
            if occupied then
                populated = populated + 1
                if not hasSelf then other = id end
            end
            if snapshot then snapshot = snapshot .. ";" end
        end
    end

    local layoutStatus
    if incomplete then
        layoutStatus = "header-unavailable"
    elseif selfCount ~= 1 then
        layoutStatus = "own-subgroup-unavailable"
    elseif populated > 2 then
        layoutStatus = "unsupported-layout"
    end
]=]
local readRaidSeat = [=[
    if l3 and not directionIndex then
        unit = "player"
    elseif layoutStatus then
        result = layoutStatus
    elseif l3 then
        group, slot = own, directionIndex
        if slot >= selfSlot then slot = slot + 1 end
    elseif other then
        group, slot = other, (directionIndex or 0) + 1
    else
        result = "other-subgroup-unavailable"
    end
    if slot then
        local child = inputOwner:GetFrameRef("group" .. group):GetFrameRef("child" .. slot)
        local token = child and child:GetAttribute("unit")
    ]=] .. checkRaidToken .. [=[
        if not status or status == "unit-missing" then unit = token end
        result = status
    end
]=]

-- Cast/probe supply inputOwner, l3, directionIndex, and locals for unit/result/group/slot/selfUnit.
-- An initialized snapshot enables layout tracing; the probe also reads selfHeaderStatus.
raid.readRaid = readRaidLayout .. readRaidSeat
local readRaidSeats = [=[
    if not self.CallMethod then return end
    if not PlayerInGroup or PlayerInGroup() ~= "raid" then
        self:CallMethod("receiveRaidSeats", PlayerInGroup and "not-in-raid" or "group-state-unavailable")
        return
    end
    local inputOwner, selfUnit, snapshot = self
]=] .. readRaidLayout .. [=[
    if layoutStatus then
        self:CallMethod("receiveRaidSeats", layoutStatus)
        return
    end

    local seats = ""
    for side = 1, (other and 2 or 1) do
        local l3 = side == 1
        for seat = 0, 4 do
            local directionIndex = seat ~= 0 and seat or nil
            local unit, result, group, slot
        ]=] .. readRaidSeat .. [=[
            if result and result ~= "empty" and result ~= "no-child-ref" then
                self:CallMethod("receiveRaidSeats", result)
                return
            end
            seats = seats .. (unit or "-") .. ","
        end
        if l3 then seats = seats .. ";" end
    end
    self:CallMethod("receiveRaidSeats", seats)
]=]

local function decodeRaidSeats(row)
    local seats = {}
    for unit in row:gmatch("[^,]+") do seats[#seats + 1] = unit ~= "-" and unit end
    return seats
end

-- Fresh copy in center/up/right/down/left order; false is a hole, nil R3 means no other subgroup.
-- A failed read returns nil and a reason, never a partial or cached layout.
function raid.getSeatSnapshot(input)
    if InCombatLockdown() then return nil, "combat-lockdown" end
    if not SecureHandlerExecute then return nil, "readback-unavailable" end
    local seats
    input.receiveRaidSeats = function(_, value) seats = value end
    local ok = pcall(SecureHandlerExecute, input, readRaidSeats)
    input.receiveRaidSeats = nil
    if not ok or (issecretvalue and issecretvalue(seats)) or type(seats) ~= "string" then
        return nil, "readback-unavailable"
    end
    local l3, r3 = seats:match("^([^;]+);([^;]*)$")
    if not l3 then return nil, seats end
    return { L3 = decodeRaidSeats(l3), R3 = r3 ~= "" and decodeRaidSeats(r3) or nil }
end
